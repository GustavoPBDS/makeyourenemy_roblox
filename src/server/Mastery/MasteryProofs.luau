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
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local ObjectiveTypes = require(script.Parent.Parent.Quests.ObjectiveTypes)
local QuestLogic = require(script.Parent.Parent.Quests.QuestLogic)
local GameEvents = require(script.Parent.Parent.GameEvents)

local Types = ObjectiveTypes.Types

local MasteryProofs = {}

local SCOPES = { cumulative = true, open = true, encounter = true }

local function objectivesOf(proof: any): { any }
	return if type(proof) == "table" and type(proof.objectives) == "table" then proof.objectives else {}
end

-- Problems of a catalog ({ [element] = { [milestone] = proof } }), as text.
function MasteryProofs.validate(catalog: any): { string }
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
				if Mastery.Content[tag] == nil then
					bad(`{where}: unknown content {tostring(tag)}`)
				end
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

-- (true) or (false, reason): "NotDefined", "Content:<tag>", "Event:<name>".
function MasteryProofs.availability(proof: any?): (boolean, string?)
	if not proof then
		return false, "NotDefined"
	end
	for _, tag in proof.requires or {} do
		if Mastery.Content[tag] ~= true then
			return false, `Content:{tag}`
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

-- Progress of one proof for display: { [objectiveId] = { value, target } }.
function MasteryProofs.progress(proof: any, entry: any): { [string]: { value: number, target: number } }
	local counters = QuestLogic.readState(entry.counters)
	local trial = QuestLogic.readState(if type(entry.trial) == "table" and entry.trial.id == proof.id then entry.trial else nil)
	local out = {}
	for _, objective in proof.objectives do
		local state = if objective.scope == "cumulative" then counters else trial
		local shortId = string.sub(objective.id, #proof.id + 2)
		out[shortId] = { value = QuestLogic.value(objective, state), target = QuestLogic.target(objective) }
	end
	return out
end

return MasteryProofs
