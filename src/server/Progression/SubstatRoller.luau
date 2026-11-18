-- Draws the substats of one skill (Game Design V2 §4.1). Pure: no services, no
-- state; the caller passes the random generator, so only the server rolls and
-- the tests can fix the seed. Values and odds: Config/Substats.
--
-- Roll = { v = rule version, stats = { { stat = <Config/PlayerStats.Order name>, q = quality }, ... } }
-- How many substats follows the weights of the rarity; the stats are distinct
-- (drawn without repetition among those that have a base value); each quality is
-- a whole number drawn uniformly in [Quality.Min, Quality.Max]. The value is
-- never part of the roll: SubstatMath computes it from the current config.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerStats = require(ReplicatedStorage.Shared.Config.PlayerStats)

export type Entry = { stat: string, q: number }
export type Roll = { v: number, stats: { Entry } }

local SubstatRoller = {}

-- Number of substats for a rarity rule, drawn from its weights.
local function drawCount(rng: Random, counts: { { count: number, weight: number } }): number
	local total = 0
	for _, option in counts do
		total += option.weight
	end
	local pick = rng:NextInteger(1, total)
	for _, option in counts do
		pick -= option.weight
		if pick <= 0 then
			return option.count
		end
	end
	return counts[#counts].count
end

-- A new roll for a skill of `rarity`, or nil if the rarity has no rule.
function SubstatRoller.roll(rng: Random, rarity: string, config: any): Roll?
	local rule = config.Rarities[rarity]
	if not rule then
		return nil
	end
	local pool = {}
	for _, stat in PlayerStats.Order do
		if config.Base[stat] then
			table.insert(pool, stat)
		end
	end
	local count = math.min(drawCount(rng, rule.counts), #pool)
	local stats = {}
	for index = 1, count do -- partial Fisher-Yates: each pick leaves the pool
		local chosen = rng:NextInteger(index, #pool)
		pool[index], pool[chosen] = pool[chosen], pool[index]
		table.insert(stats, { stat = pool[index], q = rng:NextInteger(config.Quality.Min, config.Quality.Max) })
	end
	return { v = config.RuleVersion, stats = stats }
end

return SubstatRoller
