-- Player progression: level, XP, stage, and the skill collection with the
-- permanent stat bonuses it gives.
--
-- Saved (through PlayerDataService only, never the DataStore):
--   progression = { level, xp }                 xp counts toward the next level
--   abilities   = { unlocked = { [id] = true }, loadout = ... }   (loadout: SkillService)
-- Nothing derived is saved: stage, XP needed and stat bonuses are computed from
-- those. This module keeps no per-player state of its own.
--
-- unlockAbility is the ONLY way a skill enters a collection. Quests, boss and
-- guardian drops, daily rewards, contracts and events must all call it: it is
-- where duplicates are refused, the bonus is applied and the unlock is saved.
--
-- Collection bonus: every unlocked skill adds the `bonuses` of its definition in
-- Config/Abilities to the "Collection" source of PlayerStatsService. The source
-- is rebuilt from the set of ids, so a skill counts once, equipped or not.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local GameConfig = require(Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local GameEvents = require(script.Parent.GameEvents)
local LevelMath = require(script.Parent.Progression.LevelMath)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)

local MODULE = "ProgressionService"
local COLLECTION_SOURCE = "Collection"
local MAX_ID_LENGTH = 100
local ADMIN_SOURCE = "Admin" -- label in logs and events; not one of the six ways of obtaining a skill
local SKILLS_ATTRIBUTE = "Skills" -- ids the player may equip, "a;b;c" (read by the client UI)

export type XpResult = {
	xp: number, -- XP actually added (0 at the maximum level)
	level: number,
	levelsGained: number,
	stage: string, -- stage id after the grant
	stageChanged: boolean,
}

local ProgressionService = {}
local levelListeners: { (player: Player, oldLevel: number, newLevel: number, stageChanged: boolean) -> () } = {}

---------------------------------------------------------------- level and XP
-- (level, xp) of a ready player; (1, 0) otherwise.
local function read(player: Player): (number, number)
	local section = PlayerDataService.getSection(player, "progression")
	if not section then
		return 1, 0
	end
	return LevelMath.sanitize(section.level, section.xp)
end

-- Player attributes read by the client UI.
local function publish(player: Player)
	local level, xp = read(player)
	local values = { Level = level, Xp = xp, XpNeeded = LevelMath.xpToNext(level), Stage = LevelMath.stageOf(level).name }
	for name, value in values do
		if player:GetAttribute(name) ~= value then
			player:SetAttribute(name, value)
		end
	end
end

function ProgressionService.getLevel(player: Player): number
	return (read(player))
end

-- XP accumulated toward the next level.
function ProgressionService.getXp(player: Player): number
	local _, xp = read(player)
	return xp
end

-- XP still required for the next level (0 at the maximum level).
function ProgressionService.getXpToNext(player: Player): number
	local level, xp = read(player)
	return math.max(0, LevelMath.xpToNext(level) - xp)
end

-- Stage id: "Early", "Mid" or "End" (Config/Progression).
function ProgressionService.getStage(player: Player): string
	return LevelMath.stageOf((read(player))).id
end

function ProgressionService.meetsLevel(player: Player, requiredLevel: number): boolean
	return PlayerDataService.isReady(player) and (read(player)) >= requiredLevel
end

-- callback(player, oldLevel, newLevel, stageChanged) after every level change
-- (a gain, or a level set by the owner's administration, which may be lower).
function ProgressionService.onLevelChanged(callback: (player: Player, oldLevel: number, newLevel: number, stageChanged: boolean) -> ())
	table.insert(levelListeners, callback)
end

-- Adds XP. Several levels may be gained at once; the excess carries over.
-- Does not yield. Returns nil (and changes nothing) for a player without a
-- loaded profile or an amount that is not a finite number >= 1.
-- A level gain is saved with priority.
function ProgressionService.grantXp(player: Player, amount: number): XpResult?
	local whole = LevelMath.toXp(amount)
	if not whole or not PlayerDataService.isReady(player) then
		return nil
	end
	local oldLevel, oldXp = read(player)
	local level, xp, gained = LevelMath.add(oldLevel, oldXp, whole)
	local oldStage, stage = LevelMath.stageOf(oldLevel), LevelMath.stageOf(level)
	local atMax = LevelMath.xpToNext(oldLevel) == 0
	if not atMax then
		local ok = PlayerDataService.update(player, "progression", function(section)
			section.level, section.xp = level, xp
		end, gained > 0)
		if not ok then
			return nil
		end
		publish(player)
	end
	if gained > 0 then
		Log.info("PROGRESSION_LEVEL_UP", MODULE, { userId = player.UserId, from = oldLevel, to = level, stage = stage.id })
		for _, listener in levelListeners do
			task.spawn(listener, player, oldLevel, level, stage ~= oldStage)
		end
		GameEvents.fire("LevelChanged", player, { level = level })
	end
	return { xp = if atMax then 0 else whole, level = level, levelsGained = gained, stage = stage.id, stageChanged = stage ~= oldStage }
end

-- ADMINISTRATION ONLY: called by AdminService after it authorized the owner.
-- Sets the level and the XP toward the next one (both sanitized: 1..MaxLevel,
-- XP below what the level needs). The level may go down; everything that
-- depends on it (slots, stage, quests) hears the same level-changed
-- announcement a normal gain makes. Saved with priority. Does not yield.
function ProgressionService.setProgress(player: Player, level: number, xp: number): (boolean, string?)
	if not PlayerDataService.isReady(player) then
		return false, "NotReady"
	end
	local oldLevel = read(player)
	local newLevel, newXp = LevelMath.sanitize(level, xp)
	local ok = PlayerDataService.update(player, "progression", function(section)
		section.level, section.xp = newLevel, newXp
	end, true)
	if not ok then
		return false, "NotReady"
	end
	publish(player)
	if newLevel ~= oldLevel then
		local stageChanged = LevelMath.stageOf(oldLevel) ~= LevelMath.stageOf(newLevel)
		Log.info("PROGRESSION_LEVEL_SET", MODULE, { userId = player.UserId, from = oldLevel, to = newLevel })
		for _, listener in levelListeners do
			task.spawn(listener, player, oldLevel, newLevel, stageChanged)
		end
		GameEvents.fire("LevelChanged", player, { level = newLevel })
	end
	return true, nil
end

---------------------------------------------------------------- skill collection
local function getUnlocked(player: Player): { [string]: boolean }
	local section = PlayerDataService.getSection(player, "abilities")
	local unlocked = section and section.unlocked
	return if type(unlocked) == "table" then unlocked else {}
end

-- Test content: usable by everyone while DevMode is on, never part of a saved collection.
local function isTestSkill(abilityId: string): boolean
	local definition = Abilities[abilityId]
	return GameConfig.DevMode and definition ~= nil and definition.provisional == true
end

-- Starter skill: every player has it, new or old profile, with nothing saved
-- and nothing to grant. It is not part of the collection and gives no bonus.
local function isStarterSkill(abilityId: string): boolean
	local definition = Abilities[abilityId]
	return definition ~= nil and definition.starter == true and not definition.provisional
end

-- Rebuilds the Collection source from the skills the player unlocked.
local function refreshCollection(player: Player)
	local ids = {}
	for abilityId in getUnlocked(player) do
		table.insert(ids, abilityId)
	end
	table.sort(ids)
	local modifiers = {}
	for _, abilityId in ids do
		local definition = Abilities[abilityId] -- an id this version does not know gives nothing
		for _, bonus in (definition and not definition.starter and definition.bonuses) or {} do
			table.insert(modifiers, bonus)
		end
	end
	PlayerStatsService.setSource(player, COLLECTION_SOURCE, modifiers)
end

-- True if the player may equip and use the skill.
function ProgressionService.hasAbility(player: Player, abilityId: string): boolean
	if not PlayerDataService.isReady(player) or type(abilityId) ~= "string" then
		return false
	end
	return getUnlocked(player)[abilityId] == true or isStarterSkill(abilityId) or isTestSkill(abilityId)
end

-- Ids in the player's saved collection, sorted.
function ProgressionService.getUnlockedAbilities(player: Player): { string }
	local ids = {}
	for abilityId in getUnlocked(player) do
		table.insert(ids, abilityId)
	end
	table.sort(ids)
	return ids
end

-- Every skill of the catalog with whether this player has it, sorted by id.
-- Test content is listed only while DevMode is on.
function ProgressionService.getCollection(player: Player): { { id: string, owned: boolean } }
	local list = {}
	for abilityId, definition in Abilities do
		if not definition.provisional or GameConfig.DevMode then
			table.insert(list, { id = abilityId, owned = ProgressionService.hasAbility(player, abilityId) })
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

local function publishSkills(player: Player)
	local ids = {}
	for _, entry in ProgressionService.getCollection(player) do
		if entry.owned then
			table.insert(ids, entry.id)
		end
	end
	local value = table.concat(ids, ";")
	if player:GetAttribute(SKILLS_ATTRIBUTE) ~= value then
		player:SetAttribute(SKILLS_ATTRIBUTE, value)
	end
end

-- Writes the skill into the collection: bonus, client attribute, announcement,
-- priority save. Callers have already decided that it may be added.
local function addToCollection(player: Player, abilityId: string, source: string): (boolean, string?)
	local ok = PlayerDataService.update(player, "abilities", function(section)
		if type(section.unlocked) ~= "table" then
			section.unlocked = {}
		end
		section.unlocked[abilityId] = true
	end, true)
	if not ok then
		return false, "NotReady"
	end
	Log.info("PROGRESSION_ABILITY_UNLOCKED", MODULE, { userId = player.UserId, abilityId = abilityId, source = source })
	refreshCollection(player)
	publishSkills(player)
	GameEvents.fire("SkillUnlocked", player, { abilityId = abilityId, source = source })
	return true, nil
end

-- Whether unlockAbility would add the skill right now: (true) or (false, reason),
-- with the reasons listed there. Changes nothing. For systems that must know
-- before they commit to a reward.
function ProgressionService.canUnlockAbility(player: Player, abilityId: string, source: string): (boolean, string?)
	local definition = if type(abilityId) == "string" and abilityId ~= "" and #abilityId <= MAX_ID_LENGTH then Abilities[abilityId] else nil
	if not definition then
		return false, "UnknownSkill"
	elseif type(source) ~= "string" or not GameConfig.Skills.Sources[source] then
		return false, "UnknownSource"
	elseif definition.provisional then
		return false, "Provisional"
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady"
	elseif getUnlocked(player)[abilityId] or definition.starter then -- a starter skill is already everyone's
		return false, "AlreadyUnlocked"
	elseif definition.requirements and definition.requirements.level and not ProgressionService.meetsLevel(player, definition.requirements.level) then
		return false, "RequirementNotMet"
	end
	return true, nil
end

-- Adds a skill to the player's collection. The single entry point for every
-- way of obtaining skills; `source` is one of GameConfig.Skills.Sources and
-- says which one is granting it.
-- Returns (true) only the first time. Otherwise (false, reason) and nothing
-- changes: "UnknownSkill", "UnknownSource", "Provisional" (test content is
-- never collected), "NotReady", "RequirementNotMet", "AlreadyUnlocked" (also
-- for a starter skill: everyone has it, and it is never saved).
-- Saved with priority. Does not yield.
function ProgressionService.unlockAbility(player: Player, abilityId: string, source: string): (boolean, string?)
	local allowed, reason = ProgressionService.canUnlockAbility(player, abilityId, source)
	if not allowed then
		return false, reason
	end
	return addToCollection(player, abilityId, source)
end

-- ADMINISTRATION ONLY: called by AdminService after it authorized the owner.
-- Same guarantees as unlockAbility (the skill must exist, test content is never
-- collected, a skill is never in the collection twice, one bonus) but it does
-- not ask for a source or for the requirements of the skill.
function ProgressionService.grantAbilityAsAdmin(player: Player, abilityId: string): (boolean, string?)
	local definition = if type(abilityId) == "string" and abilityId ~= "" and #abilityId <= MAX_ID_LENGTH then Abilities[abilityId] else nil
	if not definition then
		return false, "UnknownSkill"
	elseif definition.provisional then
		return false, "Provisional"
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady"
	elseif getUnlocked(player)[abilityId] or definition.starter then
		return false, "AlreadyUnlocked"
	end
	return addToCollection(player, abilityId, ADMIN_SOURCE)
end

-- ADMINISTRATION ONLY: takes a skill out of the collection. Its permanent bonus
-- goes with it (the Collection source is rebuilt), and whoever keeps something
-- about the skill hears SkillRemoved (SkillService empties its slot).
-- Quests are not touched. Saved with priority. Does not yield.
function ProgressionService.removeAbility(player: Player, abilityId: string): (boolean, string?)
	if type(abilityId) ~= "string" or abilityId == "" or #abilityId > MAX_ID_LENGTH then
		return false, "UnknownSkill"
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady"
	elseif not getUnlocked(player)[abilityId] then
		return false, "NotOwned"
	end
	local ok = PlayerDataService.update(player, "abilities", function(section)
		section.unlocked[abilityId] = nil
	end, true)
	if not ok then
		return false, "NotReady"
	end
	Log.info("PROGRESSION_ABILITY_REMOVED", MODULE, { userId = player.UserId, abilityId = abilityId })
	refreshCollection(player)
	publishSkills(player)
	GameEvents.fire("SkillRemoved", player, { abilityId = abilityId })
	return true, nil
end

---------------------------------------------------------------- lifecycle
local function onPlayerAdded(player: Player)
	if PlayerDataService.waitUntilReady(player) then -- yields until the profile is loaded
		publish(player)
		refreshCollection(player)
		publishSkills(player)
	end
end

function ProgressionService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return ProgressionService
