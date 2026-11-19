--!strict
-- A level curve given by anchors: the cumulative amount needed to reach some
-- levels, { { level = a, total = T }, ... } (player XP: Config/Progression;
-- Mastery XP: Config/Mastery). Between two anchors every level costs the same,
-- floor(segment / levels), and the remainder goes to the last level of the
-- segment, so every anchor total is met exactly ("Step" shape). Pure.
local StepCurve = {}

export type Curve = {
	first: number, -- level of the first anchor
	last: number, -- level of the last anchor (the maximum)
	need: { [number]: number }, -- [level] = amount to go from level to level + 1
	cum: { [number]: number }, -- [level] = amount from `first` to reach level
}

local function isWhole(value: any, min: number): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value % 1 == 0 and value >= min
end

-- nil if the anchors describe a usable curve, else what is wrong.
function StepCurve.validate(anchors: any): string?
	if type(anchors) ~= "table" or #anchors < 2 then
		return "anchors must be a list of at least two { level, total }"
	end
	for index, anchor in anchors do
		if type(anchor) ~= "table" or not isWhole(anchor.level, 0) or not isWhole(anchor.total, 0) then
			return `anchor {index} must be a level and a total, whole numbers >= 0`
		end
		local previous = anchors[index - 1]
		if index == 1 and anchor.total ~= 0 then
			return "the first anchor total must be 0"
		elseif previous and (anchor.level <= previous.level or anchor.total <= previous.total) then
			return `anchor {index} must be above anchor {index - 1} in level and total`
		elseif previous and anchor.total - previous.total < anchor.level - previous.level then
			return `segment before anchor {index} must cost at least 1 per level`
		end
	end
	return nil
end

function StepCurve.build(anchors: any): Curve
	local problem = StepCurve.validate(anchors)
	assert(problem == nil, problem)
	local need, cum = {}, {}
	local first, last = anchors[1].level, anchors[#anchors].level
	cum[first] = 0
	for index = 2, #anchors do
		local a, b = anchors[index - 1], anchors[index]
		local levels, segment = b.level - a.level, b.total - a.total
		local each = math.floor(segment / levels)
		for level = a.level, b.level - 1 do
			need[level] = if level == b.level - 1 then segment - each * (levels - 1) else each
			cum[level + 1] = cum[level] + need[level]
		end
	end
	need[last] = 0
	return { first = first, last = last, need = need, cum = cum }
end

-- Amount to go from `level` to the next one; 0 at or past the maximum.
function StepCurve.need(curve: Curve, level: number): number
	if level >= curve.last then
		return 0
	end
	return curve.need[math.max(curve.first, level)]
end

-- Amount from the first level to reach `level` (clamped to the curve).
function StepCurve.cum(curve: Curve, level: number): number
	return curve.cum[math.clamp(level, curve.first, curve.last)]
end

return StepCurve
