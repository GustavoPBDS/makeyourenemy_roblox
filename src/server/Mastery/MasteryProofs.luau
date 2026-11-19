--!strict
-- Proofs of mastery (Phase 2 contract section 6) over one catalog
-- (Config/Mastery.Proofs or TestProofs): validation, availability and progress.
-- Objectives reuse the behaviours of Quests/ObjectiveTypes and the rules of
-- Quests/QuestLogic; only where progress is kept depends on `scope`:
--   cumulative  entry.counters (one QuestLogic state per element), for every
--               proof of the catalog, since the activation of the track
--   open        entry.trial (QuestLogic state + id), only for the open proof
--   encounter   memory per encounter (not saved); reaching the target inside one
--               encounter latches the objective into entry.trial
-- Objective ids inside those states are "<proofId>/<objectiveId>".
-- Nothing here completes a proof that is unavailable.
--
-- A proof has two kinds of condition:
--   requires      { tag }: content tags of Config/Mastery.Content or combat
--                 capabilities of Combat/CombatFacts.Capabilities. One that is
--                 off makes the proof UNAVAILABLE for everyone (contract 6.4).
--   requirements  a Quests/Requirements table (level, abilities, equipped,
--                 quests, mastery): conditions of the player, checked when the
--                 proof would complete. The validator refuses cycles between
--                 proofs and the Mastery a skill asks for (contract 6.3).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local Mastery = require(Config.Mastery)
local ObjectiveTypes = require(script.Parent.Parent.Quests.ObjectiveTypes)
local QuestLogic = require(script.Parent.Parent.Quests.QuestLogic)
local Requirements = require(script.Parent.Parent.Quests.Requirements)
local CombatFacts = require(script.Parent.Parent.Combat.CombatFacts)
local GameEvents = require(script.Parent.Parent.GameEvents)

local Types = ObjectiveTypes.Types

local MasteryProofs = {}

local SCOPES = { cumulative = true, open = true, encounter = true }

---------------------------------------------------------------- requirement "mastery"
-- requirements.mastery = { [element] = level }: the player's level in each
-- element (running track) is at least that. The level comes from MasteryService
-- (setLevelReader); without it every level reads 0.
local levelReader: ((player: Player, element: string) -> number)? = nil
function MasteryProofs.setLevelReader(reader: (player: Player, element: string) -> number)
	levelReader = reader
end

local function validateMasteryLevels(value: any): string?
	if type(value) ~= "table" or next(value) == nil then
		return "must be { [element] = level }"
	end
	for element, level in value do
		if not table.find(Mastery.Elements, element) then
			return `unknown element {tostring(element)}`
		elseif type(level) ~= "number" or level % 1 ~= 0 or level < 1 or level > Mastery.MaxLevel then
			return `{element} must be a whole level from 1 to {Mastery.MaxLevel}`
		end
	end
	return nil
end

Requirements.register("mastery", {
	validate = validateMasteryLevels,
	list = function(player, value)
		local elements = {}
		for element in value do
			table.insert(elements, element)
		end
		table.sort(elements)
		local items = {}
		for _, element in elements do
			local level = if levelReader then levelReader(player, element) else 0
			table.insert(items, { text = `Reach {element} Mastery {value[element]}`, met = level >= value[element] })
		end
		return items
	end,
})

local function isTag(tag: any): boolean
	return Mastery.Content[tag] ~= nil or CombatFacts.Capabilities[tag] ~= nil
end

local function objectivesOf(proof: any): { any }
	return if type(proof) == "table" and type(proof.objectives) == "table" then proof.objectives else {}
end

-- Problems of a catalog ({ [element] = { [milestone] = proof } }), as text.
function MasteryProofs.validate(catalog: any, abilities: any?): { string }
	local problems = {}
	local function bad(text: string)
		table.insert(problems, text)
	end
	if type(catalog) ~= "table" then
		return { "catalog must be a table" }
	end
	local ids = {}
	for element, proofs in catalog do
		if not table.find(Mastery.Elements, element) then
			bad(`unknown element {tostring(element)}`)
			continue
		end
		if type(proofs) ~= "table" then
			bad(`{element}: proofs must be a table`)
			continue
		end
		for milestone, proof in proofs do
			local where = `{element}[{tostring(milestone)}]`
			if type(milestone) ~= "number" or milestone % Mastery.Step ~= 0 or milestone < Mastery.Step or milestone > Mastery.MaxLevel then
				bad(`{where}: milestone must be a multiple of {Mastery.Step} up to {Mastery.MaxLevel}`)
				continue
			end
			if type(proof) ~= "table" or type(proof.id) ~= "string" or proof.id == "" or string.find(proof.id, "/", 1, true) then
				bad(`{where}: id must be a non-empty string without "/"`)
				continue
			end
			if ids[proof.id] then
				bad(`{where}: id {proof.id} repeated`)
			end
			ids[proof.id] = true
			if type(proof.name) ~= "string" or proof.name == "" then
				bad(`{where}: name missing`)
			end
			if (proof.supreme == true) ~= (milestone == Mastery.MaxLevel) then
				bad(`{where}: only milestone {Mastery.MaxLevel} is the supreme proof`)
			end
			if proof.solo == false and type(proof.soloReason) ~= "string" then
				bad(`{where}: a proof that cannot be done alone needs soloReason`)
			end
			for _, tag in proof.requires or {} do
				if not isTag(tag) then
					bad(`{where}: unknown content or capability {tostring(tag)}`)
				end
			end
			local problem = Requirements.validate(proof.requirements, "requirements")
			if problem then
				bad(`{where}: {problem}`)
			end
			local objectives = objectivesOf(proof)
			if #objectives == 0 then
				bad(`{where}: needs objectives`)
			end
			local seen = {}
			for index, objective in objectives do
				local kind = type(objective) == "table" and Types[objective.type]
				if not kind then
					bad(`{where} objective {index}: unknown type`)
				elseif kind.kind == "Live" then
					bad(`{where} objective {index}: Live types are not proofs (use requires)`)
				elseif type(objective.id) ~= "string" or objective.id == "" or seen[objective.id] then
					bad(`{where} objective {index}: id missing or repeated`)
				elseif not SCOPES[objective.scope] then
					bad(`{where} objective {index}: scope must be cumulative, open or encounter`)
				else
					seen[objective.id] = true
					local problem = kind.validate and kind.validate(objective)
					if problem then
						bad(`{where} objective {objective.id}: {problem}`)
					end
				end
			end
		end
	end
	if #problems == 0 then
		for _, problem in MasteryProofs.cycles(catalog, abilities or Abilities) do
			bad(problem)
		end
	end
	return problems
end

-- Cycles between proofs and the Mastery that skills ask for (contract 6.3).
-- Node "E[G]" = the proof of milestone G of element E. It depends on:
--   E[G - Step]                  (it only opens after the previous one);
--   E2[m] for requirements.mastery { E2 = L }, m = the last milestone <= L
--                                (reaching L needs every proof up to m);
--   the same for the requirements.mastery of each skill in
--   requirements.abilities or requirements.equipped (Abilities[id]).
-- So a proof of milestone G of E may ask for a skill whose Mastery of E is < G.
function MasteryProofs.cycles(catalog: any, abilities: any): { string }
	local function node(element: string, milestone: number): string
		return `{element}[{milestone}]`
	end
	local function addMastery(out: { string }, levels: any)
		if type(levels) ~= "table" then
			return
		end
		for element, level in levels do
			if type(level) == "number" and level >= Mastery.Step then
				table.insert(out, node(element, level - level % Mastery.Step))
			end
		end
	end
	local function depsOf(element: string, milestone: number): { string }
		local out = {}
		if milestone > Mastery.Step then
			table.insert(out, node(element, milestone - Mastery.Step))
		end
		local proof = catalog[element] and catalog[element][milestone]
		local requirements = type(proof) == "table" and proof.requirements
		if type(requirements) == "table" then
			addMastery(out, requirements.mastery)
			for _, key in { "abilities", "equipped" } do
				for _, abilityId in (type(requirements[key]) == "table" and requirements[key]) or {} do
					local definition = abilities[abilityId]
					addMastery(out, definition and definition.requirements and definition.requirements.mastery)
				end
			end
		end
		table.sort(out)
		return out
	end
	local problems, color, path = {}, {}, {}
	local function visit(id: string, element: string, milestone: number)
		color[id] = 1 -- on the current path
		table.insert(path, id)
		for _, dep in depsOf(element, milestone) do
			if color[dep] == 1 then
				local from = table.find(path, dep) :: number
				table.insert(problems, `cycle: {table.concat(path, " -> ", from)} -> {dep}`)
			elseif color[dep] == nil then
				local depElement, depMilestone = string.match(dep, "^(.-)%[(%d+)%]$")
				visit(dep, depElement :: string, tonumber(depMilestone) :: number)
			end
		end
		table.remove(path)
		color[id] = 2 -- done
	end
	local roots = {}
	for element, proofs in catalog do
		for milestone in proofs do
			table.insert(roots, { element, milestone })
		end
	end
	table.sort(roots, function(a, b)
		return if a[1] == b[1] then a[2] < b[2] else a[1] < b[1]
	end)
	for _, root in roots do
		local id = node(root[1], root[2])
		if color[id] == nil then
			visit(id, root[1], root[2])
		end
	end
	return problems
end

export type Index = {
	byElement: { [string]: { [number]: any } }, -- [element][milestone] = proof
	byEvent: { [string]: { { element: string, proof: any, objective: any } } },
}

-- Catalog -> index with state ids "<proofId>/<objectiveId>". Assumes validate passed.
function MasteryProofs.index(catalog: any): Index
	local index: Index = { byElement = {}, byEvent = {} }
	for element, proofs in catalog or {} do
		index.byElement[element] = {}
		for milestone, proof in proofs do
			local copy = table.clone(proof)
			copy.milestone = milestone
			copy.objectives = {}
			for _, objective in objectivesOf(proof) do
				local stateObjective = table.clone(objective)
				stateObjective.id = `{proof.id}/{objective.id}`
				table.insert(copy.objectives, stateObjective)
				for _, eventName in Types[objective.type].events or {} do
					index.byEvent[eventName] = index.byEvent[eventName] or {}
					table.insert(index.byEvent[eventName], { element = element, proof = copy, objective = stateObjective })
				end
			end
			index.byElement[element][milestone] = copy
		end
	end
	return index
end

-- (true) or (false, reason): "NotDefined", "Content:<tag>", "Capability:<name>",
-- "Event:<name>". The player's `requirements` are not part of it.
function MasteryProofs.availability(proof: any?): (boolean, string?)
	if not proof then
		return false, "NotDefined"
	end
	for _, tag in proof.requires or {} do
		if Mastery.Content[tag] ~= nil then
			if Mastery.Content[tag] ~= true then
				return false, `Content:{tag}`
			end
		elseif CombatFacts.Capabilities[tag] ~= true then
			return false, `Capability:{tag}`
		end
	end
	for _, objective in proof.objectives do
		for _, eventName in Types[objective.type].events or {} do
			if not GameEvents.Names[eventName] then
				return false, `Event:{eventName}`
			end
		end
	end
	return true, nil
end

-- Memory of encounter-scope progress of one player: [stateId] = { key, state }.
export type EncounterMemory = { [string]: { key: any, state: any } }

-- The open proof's trial state for `entry` (created when missing or stale).
local function trialOf(entry: any, proof: any): any
	if type(entry.trial) ~= "table" or entry.trial.id ~= proof.id then
		entry.trial = { id = proof.id }
	end
	return entry.trial
end

-- Applies one event to the catalog for one player's track. `entries[element]`
-- returns the (mutable) entry; `openOf(entry)` gives the open milestone.
-- Returns the set of elements whose saved progress changed.
function MasteryProofs.apply(index: Index, eventName: string, payload: any, getEntry: (element: string) -> any, openOf: (entry: any) -> number?, memory: EncounterMemory): { [string]: boolean }
	local changed = {}
	for _, item in index.byEvent[eventName] or {} do
		local entry = getEntry(item.element)
		local objective = item.objective
		if objective.scope == "cumulative" then
			local state = QuestLogic.readState(entry.counters)
			if QuestLogic.apply(objective, state, payload) then
				entry.counters = QuestLogic.writeState(state)
				changed[item.element] = true
			end
		elseif openOf(entry) == item.proof.milestone and MasteryProofs.availability(item.proof) then
			local trial = trialOf(entry, item.proof)
			local state = QuestLogic.readState(trial)
			if not QuestLogic.isDone(objective, state) then
				if objective.scope == "open" then
					if QuestLogic.apply(objective, state, payload) then
						trial.progress, trial.found = QuestLogic.writeState(state).progress, QuestLogic.writeState(state).found
						changed[item.element] = true
					end
				elseif payload and payload.encounterKey ~= nil then -- encounter
					local slot = memory[objective.id]
					if not slot or slot.key ~= payload.encounterKey then
						slot = { key = payload.encounterKey, state = QuestLogic.readState(nil) }
						memory[objective.id] = slot
					end
					if QuestLogic.apply(objective, slot.state, payload) and QuestLogic.isDone(objective, slot.state) then
						QuestLogic.fill(objective, state)
						local written = QuestLogic.writeState(state)
						trial.progress, trial.found = written.progress, written.found
						changed[item.element] = true
					end
				end
			end
		end
	end
	return changed
end

-- True when every objective of the open proof is done (and it is available).
function MasteryProofs.isComplete(proof: any?, entry: any): boolean
	if not proof or not MasteryProofs.availability(proof) then
		return false
	end
	local counters = QuestLogic.readState(entry.counters)
	local trial = QuestLogic.readState(if type(entry.trial) == "table" and entry.trial.id == proof.id then entry.trial else nil)
	for _, objective in proof.objectives do
		local state = if objective.scope == "cumulative" then counters else trial
		if not QuestLogic.isDone(objective, state) then
			return false
		end
	end
	return true
end

-- Progress of one proof for display: { [objectiveId] = { value, target, format } }.
-- `format` tells the client how to show the numbers, never inferred from them:
-- "percent" (normalized damage: a share of the boss's solo health, 1 = 100%) or
-- "count" (whole things: hits, final blows, bosses...).
function MasteryProofs.progress(proof: any, entry: any): { [string]: { value: number, target: number, format: string } }
	local counters = QuestLogic.readState(entry.counters)
	local trial = QuestLogic.readState(if type(entry.trial) == "table" and entry.trial.id == proof.id then entry.trial else nil)
	local out = {}
	for _, objective in proof.objectives do
		local state = if objective.scope == "cumulative" then counters else trial
		local shortId = string.sub(objective.id, #proof.id + 2)
		out[shortId] = { value = QuestLogic.value(objective, state), target = QuestLogic.target(objective), format = if objective.normalized == true then "percent" else "count" }
	end
	return out
end

return MasteryProofs
