-- The quests of Config/Quests, checked once when the server starts and indexed
-- for the lookups QuestService makes on every event. A quest with a mistake in
-- its configuration is reported (QUEST_CONFIG_INVALID) and left out, instead of
-- failing later in the middle of someone's progress.
-- Test content (`provisional`) only exists while GameConfig.DevMode is on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local GameConfig = require(Config.GameConfig)
local Quests = require(Config.Quests)
local Resources = require(Config.Resources)
local Log = require(ReplicatedStorage.Shared.Log)
local ObjectiveTypes = require(script.Parent.ObjectiveTypes)
local Requirements = require(script.Parent.Requirements)

local MODULE = "QuestCatalog"
local MAX_ID_LENGTH = 100
local Types = ObjectiveTypes.Types

local function isId(value: any): boolean
	return type(value) == "string" and value ~= "" and #value <= MAX_ID_LENGTH
end

local function isText(value: any): boolean
	return type(value) == "string" and value ~= ""
end

local function isReward(value: any): boolean
	return value == nil or (type(value) == "number" and value >= 1 and value % 1 == 0)
end

local function oneOf(value: any, options: { string }): boolean
	return value == nil or table.find(options, value) ~= nil
end

-- Problem with a quest definition, or nil.
local function validate(questId: any, quest: any): string?
	if not isId(questId) or type(quest) ~= "table" then
		return "the id must be a string and the quest a table"
	elseif not isText(quest.name) or not isText(quest.description) then
		return "name and description are required"
	elseif not GameConfig.Quests.Categories[quest.category or "Skill"] then
		return `unknown category {tostring(quest.category)}`
	elseif not oneOf(quest.activation, { "Auto", "Manual" }) then
		return "activation must be Auto or Manual"
	elseif not oneOf(quest.claim, { "Manual", "Auto" }) then
		return "claim must be Manual or Auto"
	elseif quest.activationObject ~= nil and not (isId(quest.activationObject) and quest.activation == "Manual") then
		return "activationObject needs an object id and activation = Manual"
	elseif type(quest.steps) ~= "table" or #quest.steps == 0 then
		return "steps must have at least one step"
	end
	local problem = Requirements.validate(quest.prerequisites, "prerequisites") or Requirements.validate(quest.reveal, "reveal")
	if problem then
		return problem
	end

	local seen = {}
	for stepIndex, step in quest.steps do
		if type(step) ~= "table" or not isText(step.description) then
			return `step {stepIndex} needs a description`
		elseif type(step.objectives) ~= "table" or #step.objectives == 0 then
			return `step {stepIndex} needs at least one objective`
		end
		for _, objective in step.objectives do
			if type(objective) ~= "table" or not isId(objective.id) then
				return `step {stepIndex} has an objective without an id`
			elseif seen[objective.id] then
				return `objective id {objective.id} is used twice`
			end
			seen[objective.id] = true
			local kind = Types[objective.type]
			if not kind then
				return `objective {objective.id} has an unknown type {tostring(objective.type)}`
			elseif not isText(objective.description) then
				return `objective {objective.id} needs a description`
			end
			problem = kind.validate(objective)
			if not problem and objective.requires ~= nil then
				problem = if kind.kind == "Live" then "requires does not apply to this type" else Requirements.validate(objective.requires, "requires")
			end
			if problem then
				return `objective {objective.id}: {problem}`
			end
		end
	end

	local rewards = quest.rewards
	if rewards ~= nil then
		if type(rewards) ~= "table" then
			return "rewards must be a table"
		elseif not isReward(rewards.coins) or not isReward(rewards.xp) then
			return "reward coins and xp must be whole numbers >= 1"
		end
		for key in rewards do
			if key ~= "abilities" and key ~= "coins" and key ~= "xp" and key ~= "resources" then
				return `unknown reward {tostring(key)}`
			end
		end
		if rewards.resources ~= nil then
			if type(rewards.resources) ~= "table" or next(rewards.resources) == nil then
				return "reward resources must be a table of resource id -> amount"
			end
			for resourceId, amount in rewards.resources do
				if type(resourceId) ~= "string" or not Resources.Definitions[resourceId] then
					return `unknown reward resource {tostring(resourceId)}`
				elseif not isReward(amount) then
					return `reward resource {resourceId} must be a whole number >= 1`
				end
			end
		end
		if rewards.abilities ~= nil then
			problem = Requirements.skillList(rewards.abilities)
			if problem then
				return "reward abilities " .. problem
			end
			for _, abilityId in rewards.abilities do
				if Abilities[abilityId].provisional and not quest.provisional then
					return `reward {abilityId} is test content`
				end
			end
		end
	end
	return nil
end

local QuestCatalog = {}
QuestCatalog.quests = {} :: { [string]: any } -- id -> definition (with `id` added)
QuestCatalog.order = {} :: { string } -- ids, sorted
QuestCatalog.byEvent = {} :: { [string]: { any } } -- event name -> quests with an objective that listens to it
QuestCatalog.live = {} :: { any } -- quests with a Live objective
QuestCatalog.byActivationObject = {} :: { [string]: { any } }
QuestCatalog.problems = {} :: { string } -- "questId: problem"

local function reject(questId: any, problem: string)
	table.insert(QuestCatalog.problems, `{tostring(questId)}: {problem}`)
	Log.error("QUEST_CONFIG_INVALID", MODULE, { quest = tostring(questId), problem = problem })
end

for questId, definition in Quests do
	if type(definition) == "table" and definition.provisional and not GameConfig.DevMode then
		continue
	end
	local problem = validate(questId, definition)
	if problem then
		reject(questId, problem)
	else
		local quest = table.clone(definition)
		quest.id = questId
		QuestCatalog.quests[questId] = quest
	end
end

-- A prerequisite must be a quest that exists (checked after all are known).
for questId, quest in table.clone(QuestCatalog.quests) do
	for _, requirements in { quest.prerequisites, quest.reveal } do
		for _, requiredId in (requirements and requirements.quests) or {} do
			if requiredId == questId or not QuestCatalog.quests[requiredId] then
				reject(questId, `requires the quest {tostring(requiredId)}, which is not available`)
				QuestCatalog.quests[questId] = nil
			end
		end
	end
end

for questId in QuestCatalog.quests do
	table.insert(QuestCatalog.order, questId)
end
table.sort(QuestCatalog.order)

for _, questId in QuestCatalog.order do
	local quest = QuestCatalog.quests[questId]
	local events, hasLive = {}, false
	for _, step in quest.steps do
		for _, objective in step.objectives do
			local kind = Types[objective.type]
			hasLive = hasLive or kind.kind == "Live"
			for _, eventName in kind.events or {} do
				events[eventName] = true
			end
		end
	end
	for eventName in events do
		QuestCatalog.byEvent[eventName] = QuestCatalog.byEvent[eventName] or {}
		table.insert(QuestCatalog.byEvent[eventName], quest)
	end
	if hasLive then
		table.insert(QuestCatalog.live, quest)
	end
	if quest.activationObject then
		QuestCatalog.byActivationObject[quest.activationObject] = QuestCatalog.byActivationObject[quest.activationObject] or {}
		table.insert(QuestCatalog.byActivationObject[quest.activationObject], quest)
	end
end

-- The quest, or nil for anything that is not the id of a usable quest.
function QuestCatalog.get(questId: any): any
	return if isId(questId) then QuestCatalog.quests[questId] else nil
end

return QuestCatalog
