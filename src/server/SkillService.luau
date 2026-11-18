-- The two skill loadouts (Game Design V2 §21, contract docs/design-v2/PHASE1_CONTRACT.md §8):
--   active  = the four slots Z, X, C, V (GameConfig.Skills.SlotLevels):
--             abilities.loadout = { s1..s4 = id }
--   passive = the Passive Loadout, up to 20 slots (GameConfig.Skills.PassiveSlotLevels):
--             abilities.passives = { p1..p20 = id }, chosen by the player
-- Both saved through PlayerDataService. What is stored is never trusted as is:
-- getLoadout returns only skills that exist, that the player still has, without
-- repeats, in slots open at the player's level; a passive gives something only
-- while it is eligible and its slot is open. This module keeps no loadout in memory.
--
-- A skill is never active and passive at once: putting it in one loadout takes
-- it out of the other in the same update (P1), and no skill ever leaves the
-- collection here. Changes are refused during an active encounter (P2).
--
-- It also owns the "Substats" source of PlayerStatsService, because it is the
-- one that knows the roles: each rolled skill (ProgressionService) gives 100% of
-- its substats while active, Config/Substats.PassiveShare while passive in an open
-- slot, and nothing otherwise. Rebuilt (replaced, never added to) right after
-- every accepted change, on load, level change and every change of the collection.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local GameConfig = require(Config.GameConfig)
local Substats = require(Config.Substats)
local ArenaService = require(script.Parent.ArenaService)
local Log = require(ReplicatedStorage.Shared.Log)
local GameEvents = require(script.Parent.GameEvents)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local ProgressionService = require(script.Parent.ProgressionService)
local SubstatMath = require(script.Parent.Progression.SubstatMath)

local Rules = GameConfig.Skills
local SLOT_COUNT = #Rules.SlotLevels
local PASSIVE_SLOT_COUNT = #Rules.PassiveSlotLevels -- = ProfileSchema.PASSIVE_SLOTS_MAX (Config.spec)
local LOADOUT_ATTRIBUTE = "Loadout" -- "id;id;;" one field per slot (read by the client UI)
local PASSIVES_ATTRIBUTE = "Passives" -- same format, one field per passive slot, only those that give something
local SUBSTATS_SOURCE = "Substats"
local ACTIVE_SHARE = 1
local MAX_ID_LENGTH = 100
local MODULE = "SkillService"

local SkillService = {}
SkillService.PASSIVE_SLOT_COUNT = PASSIVE_SLOT_COUNT
local lastChange: { [Player]: number } = {}

local function slotKey(slot: number): string
	return "s" .. slot
end

local function isSlot(value: any): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 1 and value <= SLOT_COUNT
end

local function passiveKey(slot: number): string
	return "p" .. slot
end

local function isPassiveSlot(value: any): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 1 and value <= PASSIVE_SLOT_COUNT
end

-- The rate limit shared by both loadouts: true if the change may go on.
local function takeTurn(player: Player): boolean
	local now = os.clock()
	if now - (lastChange[player] or 0) < Rules.EquipCooldown then
		return false
	end
	lastChange[player] = now
	return true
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

-- True if the passive slot exists and the player's level has opened it.
function SkillService.isPassiveSlotAvailable(player: Player, slot: any): boolean
	return isPassiveSlot(slot) and ProgressionService.meetsLevel(player, Rules.PassiveSlotLevels[slot])
end

-- How many passive slots the player's level has opened.
function SkillService.getAvailablePassiveSlots(player: Player): number
	local count = 0
	for slot = 1, PASSIVE_SLOT_COUNT do
		if SkillService.isPassiveSlotAvailable(player, slot) then
			count += 1
		end
	end
	return count
end

-- { [slot] = abilityId }: the passives as saved, whether they give something or not
-- (a closed slot, a skill no longer eligible, a test skill without DevMode stay saved).
function SkillService.getPassives(player: Player): { [number]: string }
	local section = PlayerDataService.getSection(player, "abilities")
	local stored = section and section.passives
	local passives = {}
	if type(stored) == "table" then
		for slot = 1, PASSIVE_SLOT_COUNT do
			local abilityId = stored[passiveKey(slot)]
			if type(abilityId) == "string" then
				passives[slot] = abilityId
			end
		end
	end
	return passives
end

-- Ids that may be passive right now: owned, eligible, with a roll, system on
-- (ProgressionService.getRolledSkills: never a starter skill or Energy Blast;
-- Test<Rarity> only with DevMode).
local function eligibleSet(player: Player): { [string]: boolean }
	local set = {}
	for _, skill in ProgressionService.getRolledSkills(player) do
		set[skill.id] = true
	end
	return set
end

-- The skill the player may use from this slot, or nil.
function SkillService.getEquipped(player: Player, slot: any): string?
	return if isSlot(slot) then SkillService.getLoadout(player)[slot] else nil
end

-- Role of every skill that gives substats right now: "active" (usable loadout)
-- or "passive" (eligible, in an open passive slot, not active). Others: none.
local function getRoles(player: Player): { [string]: string }
	local roles = {}
	for _, abilityId in SkillService.getLoadout(player) do
		roles[abilityId] = "active"
	end
	local eligible = eligibleSet(player)
	for slot, abilityId in SkillService.getPassives(player) do
		if not roles[abilityId] and eligible[abilityId] and SkillService.isPassiveSlotAvailable(player, slot) then
			roles[abilityId] = "passive"
		end
	end
	return roles
end

local function setAttribute(player: Player, name: string, fields: { string })
	local value = table.concat(fields, ";")
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

-- Client attributes: the usable active loadout and the passives that give something.
local function publish(player: Player, roles: { [string]: string })
	local loadout, fields = SkillService.getLoadout(player), {}
	for slot = 1, SLOT_COUNT do
		fields[slot] = loadout[slot] or ""
	end
	setAttribute(player, LOADOUT_ATTRIBUTE, fields)
	local passives, passiveFields = SkillService.getPassives(player), {}
	for slot = 1, PASSIVE_SLOT_COUNT do
		local abilityId = passives[slot]
		passiveFields[slot] = if abilityId and roles[abilityId] == "passive" then abilityId else ""
	end
	setAttribute(player, PASSIVES_ATTRIBUTE, passiveFields)
end

-- Rebuilds the Substats source: active x1, passive x PassiveShare, others 0.
local function refreshSubstats(player: Player, roles: { [string]: string })
	local modifiers = {}
	for _, skill in ProgressionService.getRolledSkills(player) do
		local role = roles[skill.id]
		local share = if role == "active" then ACTIVE_SHARE elseif role == "passive" then Substats.PassiveShare else nil
		if share then
			for _, modifier in SubstatMath.rollModifiers(skill.roll, skill.rarity, share, Substats) do
				table.insert(modifiers, modifier)
			end
		end
	end
	PlayerStatsService.setSource(player, SUBSTATS_SOURCE, modifiers)
end

-- Everything that follows the loadouts: client attributes and the Substats source.
local function refresh(player: Player)
	if not player:IsDescendantOf(Players) or not PlayerDataService.isReady(player) then
		return
	end
	local roles = getRoles(player)
	publish(player, roles)
	refreshSubstats(player, roles)
end

-- The role of every skill that has one now: { [id] = "active" | "passive" }
-- (the same rule the Substats source uses; read by SkillDetailsService).
function SkillService.getRoles(player: Player): { [string]: string }
	return getRoles(player)
end

-- Rebuilds everything above right away (RerollService, after a roll changed).
function SkillService.refresh(player: Player)
	refresh(player)
end

---------------------------------------------------------------- changes
-- Puts a skill in a slot (replacing what was there), or empties the slot when
-- `abilityId` is nil. A skill already in another slot is moved, so it is never
-- in two slots, and a passive skill leaves the passives (same update). Arguments
-- are untrusted. Returns (true) or (false, reason): "TooFast", "NotReady",
-- "InvalidSlot", "SlotLocked", "InCombat", "UnknownSkill", "NotOwned".
-- Cooldowns belong to the skill, not to the slot (AbilityService), so changing
-- the loadout never resets one.
function SkillService.equip(player: Player, slot: any, abilityId: any): (boolean, string?)
	if not takeTurn(player) then
		return false, "TooFast"
	end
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
		if abilityId ~= nil and type(section.passives) == "table" then
			for key, passiveId in section.passives do
				if passiveId == abilityId then
					section.passives[key] = nil
				end
			end
		end
	end)
	if not ok then
		return false, "NotReady"
	end
	refresh(player)
	return true, nil
end

local function refuse(player: Player, reason: string): (boolean, string?)
	Log.debug("SKILL_PASSIVE_REFUSED", MODULE, { userId = player.UserId, reason = reason })
	return false, reason
end

-- Puts an eligible skill in a passive slot, or empties the slot when `abilityId`
-- is nil. In one update: the skill leaves the passive or active slot it was in,
-- and whatever held `slot` stays owned, without a slot. Arguments are untrusted.
-- Returns (true) or (false, reason): "TooFast", "NotReady", "SystemOff",
-- "InvalidSlot", "SlotLocked", "InCombat", "NotOwned" (also an id that is not a
-- skill), "NotEligible" (starter skill, Energy Blast, no roll). The Substats
-- source is rebuilt before it returns. Saved with priority.
-- Server API: no rate limit here (requestPassive is the client's entry).
function SkillService.setPassive(player: Player, slot: any, abilityId: any): (boolean, string?)
	if not PlayerDataService.isReady(player) then
		return refuse(player, "NotReady")
	elseif not ProgressionService.isSubstatSystemOn() then
		return refuse(player, "SystemOff")
	elseif not isPassiveSlot(slot) then
		return refuse(player, "InvalidSlot")
	elseif not SkillService.isPassiveSlotAvailable(player, slot) then
		return refuse(player, "SlotLocked")
	elseif ArenaService.getBossFor(player) then
		return refuse(player, "InCombat") -- taking part in an active encounter (P2)
	end
	if abilityId ~= nil then
		if type(abilityId) ~= "string" or abilityId == "" or #abilityId > MAX_ID_LENGTH or not Abilities[abilityId] then
			return refuse(player, "NotOwned")
		elseif not ProgressionService.hasAbility(player, abilityId) then
			return refuse(player, "NotOwned")
		elseif not eligibleSet(player)[abilityId] then
			return refuse(player, "NotEligible")
		end
	end
	local ok = PlayerDataService.update(player, "abilities", function(section)
		if type(section.passives) ~= "table" then
			section.passives = {}
		end
		if abilityId ~= nil then
			for key, passiveId in section.passives do
				if passiveId == abilityId then
					section.passives[key] = nil
				end
			end
			if type(section.loadout) == "table" then
				for key, activeId in section.loadout do
					if activeId == abilityId then
						section.loadout[key] = nil
					end
				end
			end
		end
		section.passives[passiveKey(slot)] = abilityId
	end, true)
	if not ok then
		return refuse(player, "NotReady")
	end
	refresh(player)
	return true, nil
end

-- The SetPassive remote's entry: setPassive behind the rate limit shared with
-- equip (one loadout change per GameConfig.Skills.EquipCooldown, either kind).
function SkillService.requestPassive(player: Player, slot: any, abilityId: any): (boolean, string?)
	if not takeTurn(player) then
		return refuse(player, "TooFast")
	end
	return SkillService.setPassive(player, slot, abilityId)
end

-- ADMINISTRATION ONLY: called by AdminService after it authorized the owner.
-- Empties every passive slot (the skills stay owned). True if the profile is
-- ready. Saved with priority. Does not yield.
function SkillService.clearPassivesAsAdmin(player: Player): boolean
	if not PlayerDataService.isReady(player) then
		return false
	end
	local ok = PlayerDataService.update(player, "abilities", function(section)
		section.passives = nil
	end, true)
	if ok then
		Log.info("SKILL_PASSIVES_CLEARED", MODULE, { userId = player.UserId })
		refresh(player)
	end
	return ok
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
	-- Passive slots open and close the same way: a passive in a closed slot gives 0
	-- and comes back when the slot opens again.
	ProgressionService.onLevelChanged(refresh)
	ProgressionService.onCollectionChanged(refresh)
	-- A skill taken out of the collection leaves both loadouts for good, so getting
	-- it again later does not put it back in a slot by itself.
	GameEvents.on("SkillRemoved", function(player, removed)
		PlayerDataService.update(player, "abilities", function(section)
			for _, field in { "loadout", "passives" } do
				if type(section[field]) == "table" then
					for key, abilityId in section[field] do
						if abilityId == removed.abilityId then
							section[field][key] = nil
						end
					end
				end
			end
		end, true)
		refresh(player)
	end)
end

return SkillService
