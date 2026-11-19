-- Level and XP arithmetic (Config/Progression). Pure functions.
-- A player's progress is (level, xp), where xp counts toward the next level only.
-- At the maximum level xp stays 0 and further XP is discarded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Progression = require(ReplicatedStorage.Shared.Config.Progression)
local StepCurve = require(script.Parent.StepCurve)

local curve = StepCurve.build(Progression.Xp.Anchors)

local LevelMath = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- XP needed to go from `level` to the next one; 0 at the maximum level.
function LevelMath.xpToNext(level: number): number
	if level >= Progression.MaxLevel then
		return 0
	end
	return StepCurve.need(curve, level)
end

-- The stage entry ({ id, name, minLevel }) a level belongs to.
function LevelMath.stageOf(level: number)
	local stage = Progression.Stages[1]
	for _, candidate in Progression.Stages do
		if level >= candidate.minLevel then
			stage = candidate
		end
	end
	return stage
end

-- Whatever was stored -> a valid (level, xp).
function LevelMath.sanitize(level: any, xp: any): (number, number)
	local cleanLevel = if isFinite(level) then math.clamp(math.floor(level), 1, Progression.MaxLevel) else 1
	local needed = LevelMath.xpToNext(cleanLevel)
	local cleanXp = if isFinite(xp) and needed > 0 then math.clamp(math.floor(xp), 0, needed - 1) else 0
	return cleanLevel, cleanXp
end

-- A whole, positive amount of XP, or nil if `amount` is not usable.
function LevelMath.toXp(amount: any): number?
	if not isFinite(amount) or amount < 1 then
		return nil
	end
	return math.floor(amount)
end

-- Adds XP, carrying the excess through as many levels as it pays for.
-- Returns (level, xp, levelsGained).
function LevelMath.add(level: number, xp: number, amount: number): (number, number, number)
	local gained = 0
	xp += amount
	while level < Progression.MaxLevel and xp >= LevelMath.xpToNext(level) do
		xp -= LevelMath.xpToNext(level)
		level += 1
		gained += 1
	end
	if level >= Progression.MaxLevel then
		xp = 0
	end
	return level, xp, gained
end

return LevelMath
