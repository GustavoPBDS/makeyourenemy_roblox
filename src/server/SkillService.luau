-- Skill loadout: which skill of the collection sits in each of the four slots
-- (keys Z, X, C, V). Slots open with the player's level (GameConfig.Skills).
--
-- Saved in the `abilities` section as loadout = { s1 = id, s2 = id, ... },
-- through PlayerDataService. What is stored is never trusted as is: getLoadout
-- returns only skills that exist, that the player still has, without repeats,
-- in slots open at the player's level. This module keeps no loadout in memory.
--
-- It also owns the "Substats" source of PlayerStatsService, because it is the
-- one that knows what is equipped: each rolled skill (ProgressionService) gives
-- 100% of its substats while it is in the usable loadout and
-- Config/Substats.UnequippedShare otherwise, never both. Rebuilt (replaced, never
-- added to) on load, equip, level change, and every change of the collection.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local GameConfig = require(Config.GameConfig)
local Substats = require(Config.Substats)
local ArenaService = require(script.Parent.ArenaService)
local GameEvents = require(script.Parent.GameEvents)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local ProgressionService = require(script.Parent.ProgressionService)
local SubstatMath = require(script.Parent.Progression.SubstatMath)

local Rules = GameConfig.Skills
local SLOT_COUNT = #Rules.SlotLevels
local LOADOUT_ATTRIBUTE = "Loadout" -- "id;id;;" one field per slot (read by the client UI)
local SUBSTATS_SOURCE = "Substats"
local EQUIPPED_SHARE = 1

local SkillService = {}
local lastChange: { [Player]: number } = {}

local function slotKey(slot: number): string
	return "s" .. slot
end

local function isSlot(value: any): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 1 and value <= SLOT_COUNT
end

---------------------------------------------------------------- queries
-- True if the slot exists and the player's level has opened it.
function SkillService.isSlotAvailable(player: Player, slot: any): boolean
	return isSlot(slot) and ProgressionService.meetsLevel(player, Rules.SlotLevels[slot])
end

-- How many slots the player's level has opened.
function SkillService.getAvailableSlots(player: Player): number
	local count = 0
	for slot = 1, SLOT_COUNT do
		if SkillService.isSlotAvailable(player, slot) then
			count += 1
		end
	end
	return count
end

-- { [slot] = abilityId } with only what is usable right now.
-- Also the data a future power estimate needs (which skills a player fights with).
function SkillService.getLoadout(player: Player): { [number]: string }
	local section = PlayerDataService.getSection(player, "abilities")
	local stored = section and section.loadout
	local loadout, used = {}, {}
	if type(stored) == "table" then
		for slot = 1, SLOT_COUNT do
			local abilityId = stored[slotKey(slot)]
			if type(abilityId) == "string" and not used[abilityId] and Abilities[abilityId] and SkillService.isSlotAvailable(player, slot) and ProgressionService.hasAbility(player, abilityId) then
				loadout[slot] = abilityId
				used[abilityId] = true
			end
		end
	end
	return loadout
end

-- The skill the player may use from this slot, or nil.
function SkillService.getEquipped(player: Player, slot: any): string?
	return if isSlot(slot) then SkillService.getLoadout(player)[slot] else nil
end

local function publish(player: Player)
	local loadout, fields = SkillService.getLoadout(player), {}
	for slot = 1, SLOT_COUNT do
		fields[slot] = loadout[slot] or ""
	end
	local value = table.concat(fields, ";")
	if player:GetAttribute(LOADOUT_ATTRIBUTE) ~= value then
		player:SetAttribute(LOADOUT_ATTRIBUTE, value)
	end
end

-- Rebuilds the Substats source from the rolls and the usable loadout.
local function refreshSubstats(player: Player)
	if not player:IsDescendantOf(Players) then
		return
	end
	local equipped = {}
	for _, abilityId in SkillService.getLoadout(player) do
		equipped[abilityId] = true
	end
	local modifiers = {}
	for _, skill in ProgressionService.getRolledSkills(player) do
		local share = if equipped[skill.id] then EQUIPPED_SHARE else Substats.UnequippedShare
		for _, modifier in SubstatMath.rollModifiers(skill.roll, skill.rarity, share, Substats) do
			table.insert(modifiers, modifier)
		end
	end
	PlayerStatsService.setSource(player, SUBSTATS_SOURCE, modifiers)
end

-- Loadout attribute and Substats source: everything that follows the loadout.
local function refresh(player: Player)
	publish(player)
	refreshSubstats(player)
end

---------------------------------------------------------------- changes
-- Puts a skill in a slot (replacing what was there), or empties the slot when
-- `abilityId` is nil. A skill already in another slot is moved, so it is never
-- in two slots. Arguments are untrusted. Returns (true) or (false, reason):
-- "TooFast", "NotReady", "InvalidSlot", "SlotLocked", "InCombat",
-- "UnknownSkill", "NotOwned".
-- Cooldowns belong to the skill, not to the slot (AbilityService), so changing
-- the loadout never resets one.
function SkillService.equip(player: Player, slot: any, abilityId: any): (boolean, string?)
	local now = os.clock()
	if now - (lastChange[player] or 0) < Rules.EquipCooldown then
		return false, "TooFast"
	end
	lastChange[player] = now
	if not PlayerDataService.isReady(player) then
		return false, "NotReady"
	elseif not isSlot(slot) then
		return false, "InvalidSlot"
	elseif not SkillService.isSlotAvailable(player, slot) then
		return false, "SlotLocked"
	elseif ArenaService.getBossFor(player) then
		return false, "InCombat" -- taking part in an active encounter
	end
	if abilityId ~= nil then
		if type(abilityId) ~= "string" or not Abilities[abilityId] then
			return false, "UnknownSkill"
		elseif not ProgressionService.hasAbility(player, abilityId) then
			return false, "NotOwned"
		end
	end
	local ok = PlayerDataService.update(player, "abilities", function(section)
		if type(section.loadout) ~= "table" then
			section.loadout = {}
		end
		for other = 1, SLOT_COUNT do
			if abilityId ~= nil and section.loadout[slotKey(other)] == abilityId then
				section.loadout[slotKey(other)] = nil
			end
		end
		section.loadout[slotKey(slot)] = abilityId
	end)
	if not ok then
		return false, "NotReady"
	end
	refresh(player)
	return true, nil
end

---------------------------------------------------------------- lifecycle
local function onPlayerAdded(player: Player)
	if PlayerDataService.waitUntilReady(player) then
		refresh(player)
	end
end

function SkillService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastChange[player] = nil
	end)
	-- A new level may open a slot that already holds a saved skill (and a level
	-- lowered by the administration closes one: its skill stays saved, unusable).
	-- An opened or closed slot also moves its skill between 100% and the unequipped share.
	ProgressionService.onLevelChanged(refresh)
	ProgressionService.onCollectionChanged(refreshSubstats)
	-- A skill taken out of the collection leaves the loadout for good, so getting
	-- it again later does not put it back in a slot by itself.
	GameEvents.on("SkillRemoved", function(player, removed)
		PlayerDataService.update(player, "abilities", function(section)
			if type(section.loadout) == "table" then
				for key, abilityId in section.loadout do
					if abilityId == removed.abilityId then
						section.loadout[key] = nil
					end
				end
			end
		end, true)
		refresh(player)
	end)
end

return SkillService
