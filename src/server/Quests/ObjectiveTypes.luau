-- The reusable objective behaviours of quests. A quest only configures them
-- (Config/Quests); a new behaviour is a new entry here, never a script per quest.
--
-- Four kinds, handled generically by QuestLogic:
--   Counter   amount(objective, payload) -> how much one event adds (0 = no match)
--   Unique    key(objective, payload) -> the id found; each id of `targets` counts once
--   Sequence  key(objective, payload) -> the id; must follow `sequence` in order
--   Live      current(objective, player) -> value read from what the player has now
-- `events` are the GameEvents a Counter / Unique / Sequence type listens to.
-- `target(objective)` is the value that completes it (default: `count` or 1).
-- `validate(objective)` returns a problem with the configuration, or nil.
--
-- Everything read here comes from server events and server state. Nothing is
-- reported by a client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local BodyFamilies = require(Config.BodyFamilies)
local Elements = require(Config.Elements)
local GameConfig = require(Config.GameConfig)
local Items = require(Config.Items)
local ProgressionService = require(script.Parent.Parent.ProgressionService)

local DASH_ID = "Dash"

-- Skill definition -> its id (events carry the definition used for the hit).
local abilityIds: { [any]: string } = { [GameConfig.Combat.Dash] = DASH_ID }
for abilityId, definition in Abilities do
	abilityIds[definition] = abilityId
end

local function isCount(value: any): boolean
	return type(value) == "number" and value >= 1 and value == value and value ~= math.huge
end

local function idList(value: any, known: ((id: string) -> boolean)?): string?
	if type(value) ~= "table" or #value == 0 then
		return "must be a list of ids"
	end
	local seen = {}
	for _, id in value do
		if type(id) ~= "string" or id == "" then
			return "must be a list of ids"
		elseif seen[id] then
			return `repeats {id}`
		elseif known and not known(id) then
			return `unknown id {id}`
		end
		seen[id] = true
	end
	return nil
end

local function isSkill(id: string): boolean
	return Abilities[id] ~= nil or id == DASH_ID
end

local function optionalCount(objective: any): string?
	return if objective.count == nil or isCount(objective.count) then nil else "count must be a number >= 1"
end

local function optionalElement(objective: any): string?
	return if objective.element == nil or Elements[objective.element] then nil else `unknown element {tostring(objective.element)}`
end

local function optionalSkills(objective: any): string?
	if objective.skills == nil then
		return nil
	end
	local problem = idList(objective.skills, isSkill)
	return problem and ("skills " .. problem)
end

-- True if the skill behind a combat event passes the `skills` / `element` filters.
local function skillMatches(objective: any, definition: any): boolean
	local abilityId = definition and abilityIds[definition]
	if objective.skills and not (abilityId and table.find(objective.skills, abilityId)) then
		return false
	end
	if objective.element and not (definition and definition.element == objective.element) then
		return false
	end
	return true
end

local Types: { [string]: any } = {}

---------------------------------------------------------------- combat
-- Fired once per rewarded player, so the arena's participation and 5% rules
-- already apply.
Types.DefeatBoss = {
	kind = "Counter",
	events = { "BossDefeated" },
	amount = function(objective, fight): number
		if objective.element and not fight.elements[objective.element] then
			return 0
		elseif objective.family and fight.familyId ~= objective.family then
			return 0
		elseif objective.category and fight.category ~= objective.category then
			return 0
		elseif objective.minItems and #fight.itemIds < objective.minItems then
			return 0
		elseif objective.noDeath and fight.died then
			return 0
		elseif objective.noDamage and fight.damageTaken > 0 then
			return 0
		elseif objective.maxTime and fight.duration > objective.maxTime then
			return 0
		end
		for _, itemId in objective.items or {} do
			if not table.find(fight.itemIds, itemId) then
				return 0
			end
		end
		return 1
	end,
	validate = function(objective): string?
		if objective.items ~= nil then
			local problem = idList(objective.items, function(id)
				return Items[id] ~= nil
			end)
			if problem then
				return "items " .. problem
			end
		end
		if objective.family ~= nil and not BodyFamilies[objective.family] then
			return `unknown family {tostring(objective.family)}`
		elseif objective.category ~= nil and type(objective.category) ~= "string" then
			return "category must be a string"
		elseif objective.minItems ~= nil and not isCount(objective.minItems) then
			return "minItems must be a number >= 1"
		elseif objective.maxTime ~= nil and not (type(objective.maxTime) == "number" and objective.maxTime > 0) then
			return "maxTime must be seconds > 0"
		end
		return optionalElement(objective) or optionalCount(objective)
	end,
}

-- `count` is the total damage. Health actually removed from the boss, after the
-- player's stats; overkill is not counted.
-- Optional (combat facts, Phase 2 contract section 3): `normalized = true` counts
-- the hit's `normalized` share (1.0 = the health the boss would have against the
-- author alone; `count` may then be a fraction > 0); `delivery` ("Hit", "Area",
-- "Status") and `status` (status id, e.g. "Burn") filter the hit. A hit without
-- those fields (before the facts exist) does not match them.
local DELIVERIES = { Hit = true, Area = true, Status = true }

Types.DealDamage = {
	kind = "Counter",
	events = { "DamageDealt" },
	amount = function(objective, hit): number
		if objective.basic and hit.ability ~= nil then
			return 0
		elseif objective.delivery and hit.delivery ~= objective.delivery then
			return 0
		elseif objective.status and hit.statusId ~= objective.status then
			return 0
		elseif not skillMatches(objective, hit.ability) then
			return 0
		end
		if objective.normalized then
			local share = hit.normalized
			return if type(share) == "number" and share > 0 and share ~= math.huge then share else 0
		end
		return hit.amount
	end,
	validate = function(objective): string?
		if objective.basic and (objective.skills or objective.element) then
			return "basic cannot be combined with skills or element"
		elseif objective.delivery ~= nil and not DELIVERIES[objective.delivery] then
			return `unknown delivery {tostring(objective.delivery)}`
		elseif objective.status ~= nil and (type(objective.status) ~= "string" or objective.status == "") then
			return "status must be a status id"
		elseif objective.normalized ~= nil and objective.normalized ~= true then
			return "normalized must be true or absent"
		end
		if objective.normalized then
			local count = objective.count
			if count ~= nil and not (type(count) == "number" and count > 0 and count ~= math.huge) then
				return "count must be a share > 0"
			end
			return optionalSkills(objective) or optionalElement(objective)
		end
		return optionalSkills(objective) or optionalElement(objective) or optionalCount(objective)
	end,
}

-- Killing blows: the hit that brought the boss down (`killing` in DamageDealt,
-- Phase 2 contract section 3). Filters: `skills`, `element`.
Types.FinalBlow = {
	kind = "Counter",
	events = { "DamageDealt" },
	amount = function(objective, hit): number
		return if hit.killing == true and skillMatches(objective, hit.ability) then 1 else 0
	end,
	validate = function(objective): string?
		return optionalSkills(objective) or optionalElement(objective) or optionalCount(objective)
	end,
}

-- The fixed Dash is not a skill: it only counts when listed in `skills`.
Types.UseSkill = {
	kind = "Counter",
	events = { "SkillUsed" },
	amount = function(objective, use): number
		if use.abilityId == DASH_ID and not (objective.skills and table.find(objective.skills, DASH_ID)) then
			return 0
		end
		return if skillMatches(objective, use.ability) then 1 else 0
	end,
	validate = function(objective): string?
		return optionalSkills(objective) or optionalElement(objective) or optionalCount(objective)
	end,
}

---------------------------------------------------------------- the player now
Types.ReachLevel = {
	kind = "Live",
	current = function(_, player): number
		return ProgressionService.getLevel(player)
	end,
	target = function(objective): number
		return objective.level
	end,
	validate = function(objective): string?
		return if isCount(objective.level) then nil else "level must be a number >= 1"
	end,
}

Types.UnlockSkills = {
	kind = "Live",
	current = function(objective, player): number
		local owned = 0
		for _, abilityId in objective.skills do
			if ProgressionService.hasAbility(player, abilityId) then
				owned += 1
			end
		end
		return owned
	end,
	target = function(objective): number
		return #objective.skills
	end,
	validate = function(objective): string?
		local problem = idList(objective.skills, function(id)
			return Abilities[id] ~= nil
		end)
		return problem and ("skills " .. problem)
	end,
}

Types.OwnSkills = {
	kind = "Live",
	current = function(_, player): number
		return #ProgressionService.getUnlockedAbilities(player)
	end,
	validate = function(objective): string?
		return if isCount(objective.count) then nil else "count must be a number >= 1"
	end,
}

---------------------------------------------------------------- the world
-- Object and region ids are the attributes of tagged instances of the map
-- (WorldInteractionService), so they cannot be checked against a list here.
local function targetsProblem(objective): string?
	local problem = idList(objective.targets)
	if problem then
		return "targets " .. problem
	elseif objective.count ~= nil and not (isCount(objective.count) and objective.count <= #objective.targets) then
		return "count must be between 1 and the number of targets"
	end
	return nil
end

local function uniqueTarget(objective): number
	return objective.count or #objective.targets
end

-- Find / interact with distinct objects: fragments, inscriptions, altars, NPCs,
-- mechanisms. Each object counts once.
Types.Interact = {
	kind = "Unique",
	events = { "WorldInteraction" },
	key = function(_, interaction): string?
		return interaction.objectId
	end,
	target = uniqueTarget,
	validate = targetsProblem,
}

-- The same object several times.
Types.InteractRepeat = {
	kind = "Counter",
	events = { "WorldInteraction" },
	amount = function(objective, interaction): number
		return if interaction.objectId == objective.object then 1 else 0
	end,
	validate = function(objective): string?
		if type(objective.object) ~= "string" or objective.object == "" then
			return "object must be an object id"
		end
		return optionalCount(objective)
	end,
}

-- Objects in an exact order (puzzles, mechanisms).
Types.InteractSequence = {
	kind = "Sequence",
	events = { "WorldInteraction" },
	key = function(_, interaction): string?
		return interaction.objectId
	end,
	target = function(objective): number
		return #objective.sequence
	end,
	validate = function(objective): string?
		if type(objective.sequence) ~= "table" or #objective.sequence < 2 then
			return "sequence must list at least two object ids"
		end
		for _, id in objective.sequence do
			if type(id) ~= "string" or id == "" then
				return "sequence must list object ids"
			end
		end
		return nil
	end,
}

-- Discover regions / reach places. Each region counts once.
Types.Discover = {
	kind = "Unique",
	events = { "RegionEntered" },
	key = function(_, entry): string?
		return entry.regionId
	end,
	target = uniqueTarget,
	validate = targetsProblem,
}

local ObjectiveTypes = {}
ObjectiveTypes.Types = Types
-- Events that arrive many times per second: their progress reaches the client
-- in batches (GameConfig.Quests.NotifyDelay) and is saved by the autosave.
ObjectiveTypes.Frequent = { DamageDealt = true, SkillUsed = true }
-- Events after which Live objectives are read again.
ObjectiveTypes.RefreshEvents = { "LevelChanged", "SkillUnlocked", "SkillRemoved" }

return ObjectiveTypes
