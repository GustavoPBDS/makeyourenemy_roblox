-- Formulas of substats and collection milestones (Game Design V2 §4, §6). Pure:
-- no services, no state; they turn a saved roll or a count of owned skills into
-- modifiers for PlayerStatsService. Values: Config/Substats.
--
-- A saved roll is read defensively: an entry with an unknown stat, a repeated
-- stat or a quality that is not a number gives nothing, and a quality outside
-- the range is clamped. Nothing here writes data.
local SubstatMath = {}

export type Modifier = { stat: string, kind: string, value: number }

local function quality(value: any, config: any): number?
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	return math.clamp(math.round(value), config.Quality.Min, config.Quality.Max)
end

-- Modifiers given by one roll of a skill of `rarity`; `share` is 1 when the skill
-- is equipped and config.UnequippedShare when it is only owned.
function SubstatMath.rollModifiers(roll: any, rarity: string, share: number, config: any): { Modifier }
	local rule = config.Rarities[rarity]
	local modifiers = {}
	if not rule or type(roll) ~= "table" or type(roll.stats) ~= "table" then
		return modifiers
	end
	local seen = {}
	for _, entry in roll.stats do
		local base = type(entry) == "table" and config.Base[entry.stat]
		local q = base and not seen[entry.stat] and quality(entry.q, config)
		if q then
			seen[entry.stat] = true
			table.insert(modifiers, { stat = entry.stat, kind = base.kind, value = base.value * rule.multiplier * q / config.Quality.One * share })
		end
	end
	return modifiers
end

-- sum of floor(counts[r] / MilestoneStep) * multiplier[r] over the rarities.
function SubstatMath.milestoneWeight(counts: { [string]: number }, config: any): number
	local weight = 0
	for rarity, rule in config.Rarities do
		weight += math.floor((counts[rarity] or 0) / config.MilestoneStep) * rule.multiplier
	end
	return weight
end

-- Modifiers of every milestone reached: the base vector times the weight, on
-- all seven stats, no randomness. Empty while no milestone is reached.
function SubstatMath.milestoneModifiers(counts: { [string]: number }, config: any, order: { string }): { Modifier }
	local weight = SubstatMath.milestoneWeight(counts, config)
	local modifiers = {}
	if weight <= 0 then
		return modifiers
	end
	for _, stat in order do
		local base = config.Base[stat]
		if base then
			table.insert(modifiers, { stat = stat, kind = base.kind, value = base.value * weight })
		end
	end
	return modifiers
end

return SubstatMath
