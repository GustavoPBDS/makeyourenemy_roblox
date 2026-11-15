-- The rules of quest progress over one quest definition and one saved state.
-- No services, no yields, nothing per player kept here.
--
-- Saved state of a quest (inside the `quests` section, see QuestService):
--   progress   { [objectiveId] = number }             counters, sequence position,
--                                                      and Live objectives once met
--   found      { [objectiveId] = { [key] = true } }   unique discoveries
--   activated  true once a Manual quest was started
--   completed  true once every step was done (never undone)
--   claimed    true once the rewards were granted
-- Only what the definition still names is read; anything else is ignored.
local ObjectiveTypes = require(script.Parent.ObjectiveTypes)

local Types = ObjectiveTypes.Types

export type State = {
	progress: { [string]: number },
	found: { [string]: { [string]: boolean } },
	activated: boolean,
	completed: boolean,
	claimed: boolean,
}

local QuestLogic = {}

local function isAmount(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value ~= math.huge
end

-- Stored value -> usable state. Never trusts the shape of what was saved.
function QuestLogic.readState(raw: any): State
	local state: State = { progress = {}, found = {}, activated = false, completed = false, claimed = false }
	if type(raw) ~= "table" then
		return state
	end
	if type(raw.progress) == "table" then
		for objectiveId, value in raw.progress do
			if type(objectiveId) == "string" and isAmount(value) then
				state.progress[objectiveId] = value
			end
		end
	end
	if type(raw.found) == "table" then
		for objectiveId, keys in raw.found do
			if type(objectiveId) == "string" and type(keys) == "table" then
				local clean = {}
				for key, value in keys do
					if type(key) == "string" and value == true then
						clean[key] = true
					end
				end
				state.found[objectiveId] = clean
			end
		end
	end
	state.activated = raw.activated == true
	state.completed = raw.completed == true
	state.claimed = raw.claimed == true
	return state
end

-- State -> what is saved (no empty or false fields).
function QuestLogic.writeState(state: State): any
	return {
		progress = if next(state.progress) then state.progress else nil,
		found = if next(state.found) then state.found else nil,
		activated = state.activated or nil,
		completed = state.completed or nil,
		claimed = state.claimed or nil,
	}
end

-- The value that completes the objective.
function QuestLogic.target(objective: any): number
	local kind = Types[objective.type]
	if kind.target then
		return kind.target(objective)
	end
	return objective.count or 1
end

-- Saved progress of the objective, never above its target.
function QuestLogic.value(objective: any, state: State): number
	local value
	if Types[objective.type].kind == "Unique" then
		value = 0
		local found = state.found[objective.id]
		if found then
			for _, key in objective.targets do -- only targets the definition still has
				if found[key] then
					value += 1
				end
			end
		end
	else
		value = state.progress[objective.id] or 0
	end
	return math.min(value, QuestLogic.target(objective))
end

function QuestLogic.isDone(objective: any, state: State): boolean
	return QuestLogic.value(objective, state) >= QuestLogic.target(objective)
end

function QuestLogic.stepDone(step: any, state: State): boolean
	for _, objective in step.objectives do
		if not QuestLogic.isDone(objective, state) then
			return false
		end
	end
	return true
end

function QuestLogic.allDone(quest: any, state: State): boolean
	for _, step in quest.steps do
		if not QuestLogic.stepDone(step, state) then
			return false
		end
	end
	return true
end

-- { [stepIndex] = true } for the steps that count right now: in a sequential
-- quest only the first unfinished one, otherwise every unfinished one.
function QuestLogic.activeSteps(quest: any, state: State): { [number]: boolean }
	local active = {}
	if state.completed then
		return active
	end
	for index, step in quest.steps do
		if not QuestLogic.stepDone(step, state) then
			active[index] = true
			if quest.sequential then
				break
			end
		end
	end
	return active
end

-- Unfinished objectives of the active steps.
function QuestLogic.activeObjectives(quest: any, state: State): { any }
	local list = {}
	local active = QuestLogic.activeSteps(quest, state)
	for index, step in quest.steps do
		if active[index] then
			for _, objective in step.objectives do
				if not QuestLogic.isDone(objective, state) then
					table.insert(list, objective)
				end
			end
		end
	end
	return list
end

-- True once the player did anything in the quest (what reveals a secret quest).
function QuestLogic.hasProgress(state: State): boolean
	if state.activated or state.completed or state.claimed or next(state.progress) then
		return true
	end
	for _, keys in state.found do
		if next(keys) then
			return true
		end
	end
	return false
end

-- Applies one event to one objective (Counter, Unique or Sequence).
-- Returns true if the state changed.
function QuestLogic.apply(objective: any, state: State, payload: any): boolean
	local kind = Types[objective.type]
	local id = objective.id
	if kind.kind == "Counter" then
		local amount = kind.amount(objective, payload)
		if not isAmount(amount) then
			return false
		end
		state.progress[id] = math.min(QuestLogic.target(objective), (state.progress[id] or 0) + amount)
		return true
	elseif kind.kind == "Unique" then
		local key = kind.key(objective, payload)
		if type(key) ~= "string" or not table.find(objective.targets, key) then
			return false
		end
		local found = state.found[id]
		if not found then
			found = {}
			state.found[id] = found
		end
		if found[key] then
			return false -- the same discovery never counts twice
		end
		found[key] = true
		return true
	elseif kind.kind == "Sequence" then
		local key = kind.key(objective, payload)
		local sequence = objective.sequence
		if type(key) ~= "string" or not table.find(sequence, key) then
			return false -- objects outside the sequence do not disturb it
		end
		local position = state.progress[id] or 0
		local nextPosition
		if sequence[position + 1] == key then
			nextPosition = position + 1
		else
			nextPosition = if sequence[1] == key then 1 else 0 -- wrong order: start over
		end
		if nextPosition == position then
			return false
		end
		state.progress[id] = if nextPosition > 0 then nextPosition else nil
		return true
	end
	return false
end

-- Puts the objective at its target, as if it had been done (administration).
function QuestLogic.fill(objective: any, state: State)
	local target = QuestLogic.target(objective)
	if Types[objective.type].kind == "Unique" then
		local found = state.found[objective.id] or {}
		state.found[objective.id] = found
		for _, key in objective.targets do
			if QuestLogic.value(objective, state) >= target then
				break
			end
			found[key] = true
		end
	else
		state.progress[objective.id] = target
	end
end

-- A Live objective is met for good the first time its condition holds while it
-- is active. Returns true if that just happened.
function QuestLogic.latch(objective: any, state: State, current: number): boolean
	local target = QuestLogic.target(objective)
	if isAmount(current) and current >= target and not QuestLogic.isDone(objective, state) then
		state.progress[objective.id] = target
		return true
	end
	return false
end

return QuestLogic
