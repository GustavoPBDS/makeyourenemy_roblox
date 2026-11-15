-- Conditions a player must meet "right now": quest prerequisites, what reveals
-- a secret quest, and the special condition of an objective (`requires`).
-- A requirements table may combine any of the keys below; all must hold.
--
--   level = n                 current level >= n
--   abilities = { skillId }   every one in the collection
--   equipped = { skillId }    every one in the loadout
--   quests = { questId }      every one completed (registered by QuestService)
--
-- A future system (mastery, relics, day and night, events...) adds its own key
-- with Requirements.register; nothing else changes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local ProgressionService = require(script.Parent.Parent.ProgressionService)
local SkillService = require(script.Parent.Parent.SkillService)

export type Item = { text: string, met: boolean }
type Checker = {
	validate: (value: any) -> string?, -- problem with a configured value, or nil
	list: (player: Player, value: any) -> { Item },
}

local Requirements = {}
local checkers: { [string]: Checker } = {}

function Requirements.register(key: string, checker: Checker)
	checkers[key] = checker
end

local function skillList(value: any): string?
	if type(value) ~= "table" or #value == 0 then
		return "must be a list of skill ids"
	end
	for _, abilityId in value do
		if type(abilityId) ~= "string" or not Abilities[abilityId] then
			return `unknown skill {tostring(abilityId)}`
		end
	end
	return nil
end
Requirements.skillList = skillList

Requirements.register("level", {
	validate = function(value)
		return if type(value) == "number" and value >= 1 and value % 1 == 0 then nil else "must be a whole level"
	end,
	list = function(player, value)
		return { { text = `Reach level {value}`, met = ProgressionService.meetsLevel(player, value) } }
	end,
})

Requirements.register("abilities", {
	validate = skillList,
	list = function(player, value)
		local items = {}
		for _, abilityId in value do
			table.insert(items, { text = `Own the skill {Abilities[abilityId].name}`, met = ProgressionService.hasAbility(player, abilityId) })
		end
		return items
	end,
})

Requirements.register("equipped", {
	validate = skillList,
	list = function(player, value)
		local equipped = {}
		for _, abilityId in SkillService.getLoadout(player) do
			equipped[abilityId] = true
		end
		local items = {}
		for _, abilityId in value do
			table.insert(items, { text = `Equip the skill {Abilities[abilityId].name}`, met = equipped[abilityId] == true })
		end
		return items
	end,
})

-- Problem with a configured requirements table, or nil. `where` names it in the message.
function Requirements.validate(requirements: any, where: string): string?
	if requirements == nil then
		return nil
	elseif type(requirements) ~= "table" then
		return where .. " must be a table"
	end
	for key, value in requirements do
		local checker = checkers[key]
		if not checker then
			return `{where}.{tostring(key)} is not a known requirement`
		end
		local problem = checker.validate(value)
		if problem then
			return `{where}.{key} {problem}`
		end
	end
	return nil
end

-- Every condition with whether the player meets it, in a stable order.
function Requirements.list(player: Player, requirements: any): { Item }
	local items = {}
	if type(requirements) ~= "table" then
		return items
	end
	local keys = {}
	for key in requirements do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		local checker = checkers[key]
		if checker then
			for _, item in checker.list(player, requirements[key]) do
				table.insert(items, item)
			end
		else
			table.insert(items, { text = "Unknown requirement", met = false }) -- never passes
		end
	end
	return items
end

-- True if the player meets all of them (nil = no requirement).
function Requirements.check(player: Player, requirements: any): boolean
	if requirements == nil then
		return true
	end
	for _, item in Requirements.list(player, requirements) do
		if not item.met then
			return false
		end
	end
	return true
end

return Requirements
