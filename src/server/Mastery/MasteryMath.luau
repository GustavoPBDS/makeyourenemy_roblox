--!strict
-- Mastery level arithmetic (Phase 2 contract 4.2). Pure functions over one
-- element's entry { level, xp, gate, trial?, counters? }:
--   level  0..MaxLevel
--   xp     MXP above cum(level), including the reserve
--   gate   highest milestone (multiple of Step) whose proof is done
-- Blocking milestone B = gate + Step (none at MaxLevel). The level never passes
-- B - 1 until the proof of B is done. While blocked, extra MXP is kept as a
-- reserve, up to what goes from B to the next milestone (B + Step); more is
-- discarded. Completing the proof of B applies the reserve at once, which by
-- that limit stops at B + Step - 1 at most (blocked again, nothing left over).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local StepCurve = require(script.Parent.Parent.Progression.StepCurve)

local MasteryMath = {}

local MAX, STEP = Mastery.MaxLevel, Mastery.Step
local curve = StepCurve.build(Mastery.Curve.Anchors)

export type Entry = { level: number, xp: number, gate: number, trial: any?, counters: any? }

local function isWhole(value: any, min: number): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value % 1 == 0 and value >= min
end

function MasteryMath.need(level: number): number
	return StepCurve.need(curve, level)
end

function MasteryMath.cum(level: number): number
	return StepCurve.cum(curve, level)
end

function MasteryMath.newEntry(): Entry
	return { level = 0, xp = 0, gate = 0 }
end

-- The milestone whose proof blocks the way, or nil once every proof is done.
function MasteryMath.blocking(gate: number): number?
	return if gate < MAX then gate + STEP else nil
end

-- Highest level reachable with the proofs done so far.
function MasteryMath.maxLevel(gate: number): number
	local blocking = MasteryMath.blocking(gate)
	return if blocking then math.min(MAX, blocking - 1) else MAX
end

-- Most MXP the entry may hold at `level` (bar + reserve).
function MasteryMath.capXp(level: number, gate: number): number
	if level >= MAX then
		return 0
	end
	local blocking = MasteryMath.blocking(gate) or MAX
	return MasteryMath.cum(math.min(blocking + STEP, MAX)) - MasteryMath.cum(level)
end

-- MXP held beyond the full bar while the level waits for a proof.
function MasteryMath.reserve(entry: Entry): number
	local blocking = MasteryMath.blocking(entry.gate)
	if blocking and entry.level == blocking - 1 then
		return math.max(0, entry.xp - MasteryMath.need(entry.level))
	end
	return 0
end

-- The milestone whose proof is open now (one per element), or nil.
function MasteryMath.openMilestone(entry: Entry): number?
	local blocking = MasteryMath.blocking(entry.gate)
	return if blocking and entry.level >= blocking - STEP then blocking else nil
end

-- Most MXP the reserve may hold while the proof of the blocking milestone B is
-- missing: what goes from B to B + Step (0 at the last milestone or with no gate).
function MasteryMath.reserveCap(gate: number): number
	local blocking = MasteryMath.blocking(gate)
	if not blocking then
		return 0
	end
	return MasteryMath.cum(math.min(blocking + STEP, MAX)) - MasteryMath.cum(blocking)
end

-- Stage name of a level (Config/Mastery.Stages).
function MasteryMath.stage(level: number): string
	for _, stage in Mastery.Stages do
		if level <= stage.upTo then
			return stage.name
		end
	end
	return Mastery.Stages[#Mastery.Stages].name
end

-- Milestones reached (each gives the element's bonus once).
function MasteryMath.milestones(level: number): number
	return math.floor(level / STEP)
end

-- Levels the stored MXP pays for, up to the current limit; then the cap.
local function settle(entry: Entry): (number, number)
	local gained = 0
	local limit = MasteryMath.maxLevel(entry.gate)
	while entry.level < limit and entry.xp >= MasteryMath.need(entry.level) do
		entry.xp -= MasteryMath.need(entry.level)
		entry.level += 1
		gained += 1
	end
	local cap = MasteryMath.capXp(entry.level, entry.gate)
	local discarded = math.max(0, entry.xp - cap)
	entry.xp -= discarded
	return gained, discarded
end

-- Adds whole MXP. Returns (levelsGained, discarded).
function MasteryMath.grant(entry: Entry, amount: number): (number, number)
	assert(isWhole(amount, 1), "MXP must be a whole number >= 1")
	entry.xp += amount
	return settle(entry)
end

-- The proof of `milestone` was done. Only the open one counts (returns false
-- otherwise). Applies the reserve. Returns (true, levelsGained).
function MasteryMath.completeProof(entry: Entry, milestone: number): (boolean, number)
	if MasteryMath.openMilestone(entry) ~= milestone then
		return false, 0
	end
	entry.gate = milestone
	local gained = settle(entry)
	return true, gained
end

-- Whatever was stored -> a usable entry (contract section 5). Repairs are
-- reported; the level is never lowered by a bad gate (the level proves the
-- proofs below it).
function MasteryMath.normalizeEntry(raw: any, where: string, repairs: { string }): Entry
	local entry = MasteryMath.newEntry()
	if type(raw) ~= "table" then
		table.insert(repairs, `{where} unreadable -> level 0`)
		return entry
	end
	local level = raw.level
	if isWhole(level, 0) and level <= MAX then
		entry.level = level
	elseif level ~= nil then
		local fixed = if type(level) == "number" and level == level then math.clamp(math.floor(level), 0, MAX) else 0
		table.insert(repairs, `{where}.level {tostring(level)} -> {fixed}`)
		entry.level = fixed
	end
	local base = MasteryMath.milestones(entry.level) * STEP
	local highest = math.min(base + STEP, MAX)
	local gate = raw.gate
	if isWhole(gate, 0) and gate % STEP == 0 and gate >= base and gate <= highest then
		entry.gate = gate
	else
		local fixed = if isWhole(gate, 0) and gate % STEP == 0 and gate > highest then highest else base
		if gate ~= nil or fixed ~= 0 then
			table.insert(repairs, `{where}.gate {tostring(gate)} -> {fixed}`)
		end
		entry.gate = fixed
	end
	local xp = raw.xp
	if xp ~= nil and not isWhole(xp, 0) then
		table.insert(repairs, `{where}.xp {tostring(xp)} -> 0`)
		xp = 0
	end
	entry.xp = xp or 0
	local cap = MasteryMath.capXp(entry.level, entry.gate)
	if entry.xp > cap then
		table.insert(repairs, `{where}.xp {entry.xp} -> {cap}`)
		entry.xp = cap
	end
	if type(raw.trial) == "table" and type(raw.trial.id) == "string" then
		entry.trial = raw.trial
	elseif raw.trial ~= nil then
		table.insert(repairs, `{where}.trial dropped`)
	end
	if type(raw.counters) == "table" then
		entry.counters = raw.counters
	elseif raw.counters ~= nil then
		table.insert(repairs, `{where}.counters dropped`)
	end
	return entry
end

-- A track { activatedAt?, elements = { [element] = Entry } }, in place.
-- Unknown elements are kept as they are (content of a newer version).
function MasteryMath.normalizeTrack(track: any, where: string, repairs: { string })
	local at = track.activatedAt
	if at ~= nil and not (type(at) == "number" and at == at and at ~= math.huge and at >= 0) then
		table.insert(repairs, `{where}.activatedAt dropped`)
		track.activatedAt = nil
	end
	if track.elements == nil then
		return
	elseif type(track.elements) ~= "table" then
		table.insert(repairs, `{where}.elements dropped`)
		track.elements = nil
		return
	end
	for _, element in Mastery.Elements do
		local raw = track.elements[element]
		if raw ~= nil then
			track.elements[element] = MasteryMath.normalizeEntry(raw, `{where}.{element}`, repairs)
		end
	end
end

return MasteryMath
