-- PRELIMINARY model of the Phase 1 substat rules, for the stage E simulation only.
-- It turns rolls into modifier lists; the final stats are computed by the REAL
-- server/Progression/StatFormulas (loaded by substats.luau). The game's own
-- roller and aggregator belong to stage B (Desktop). After stage B is
-- integrated, substats.luau must use them, or check this model against them,
-- and this file stops being a source of truth. Rules followed (contract section
-- 2 and 4, docs/design-v2/PHASE1_CONTRACT.md):
--   value of a substat = base[stat] * mult[rarity] * q / 10000 * (1 equipped | 0.2 unequipped)
--   milestones: weight = sum(floor(owned[r] / 10) * mult[r]); every stat gets base * weight
local Model = {}

-- Reproducible PRNG (xorshift32); the simulation never uses the engine's Random.
function Model.rng(seed: number)
	local state = bit32.bxor(seed, 0x9E3779B9)
	if state == 0 then
		state = 1
	end
	local self = {}
	function self.next(): number -- [0, 1)
		state = bit32.bxor(state, bit32.lshift(state, 13))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5))
		return state / 4294967296
	end
	function self.int(min: number, max: number): number
		return min + math.floor(self.next() * (max - min + 1))
	end
	return self
end

local function pickWeighted(rng: any, weights: { number }): number
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local roll = rng.next() * total
	for index, weight in weights do
		roll -= weight
		if roll < 0 then
			return index
		end
	end
	return #weights
end

-- One roll: { { stat, q } } (count by the rarity table, distinct stats, uniform whole q).
function Model.roll(rng: any, P: any, statOrder: { string }, rarity: string): { any }
	local counts = P.Rarity[rarity].counts
	local weights = {}
	for index, entry in counts do
		weights[index] = entry[2]
	end
	local count = counts[pickWeighted(rng, weights)][1]
	local pool = table.clone(statOrder)
	local stats = {}
	for _ = 1, count do
		local index = rng.int(1, #pool)
		table.insert(stats, { stat = pool[index], q = rng.int(P.QualityMin, P.QualityMax) })
		table.remove(pool, index)
	end
	return stats
end

-- A collection of `size` acquired skills: { { rarity, stats } }.
function Model.collection(rng: any, P: any, statOrder: { string }, size: number, weights: { number }): { any }
	local skills = table.create(size)
	for index = 1, size do
		local rarity = P.Rarities[pickWeighted(rng, weights)]
		skills[index] = { rarity = rarity, stats = Model.roll(rng, P, statOrder, rarity) }
	end
	return skills
end

-- Modifier of one substat at a share (1 equipped, UnequippedShare otherwise).
local function substat(P: any, rarity: string, entry: any, share: number): any
	local base = P.BaseCommon[entry.stat]
	return { stat = entry.stat, kind = base.kind, value = base.value * P.Rarity[rarity].mult * entry.q / P.QualityOne * share }
end

-- Sources as StatFormulas.compute expects them: { [sourceName] = { Modifier } }.
-- `equipped` = set of indexes into `skills`. The unequipped substats of the
-- equipped skills are replaced, never added (approved rule).
function Model.sources(P: any, statOrder: { string }, skills: { any }, equipped: { [number]: boolean }, masteryLevel: number): { [string]: { any } }
	local on, off = {}, {}
	local owned = {}
	for rarity, count in P.Starters do
		owned[rarity] = count
	end
	for index, skill in skills do
		owned[skill.rarity] = (owned[skill.rarity] or 0) + 1
		local list, share = if equipped[index] then on else off, if equipped[index] then 1 else P.UnequippedShare
		for _, entry in skill.stats do
			table.insert(list, substat(P, skill.rarity, entry, share))
		end
	end
	local weight = 0
	for rarity, count in owned do
		weight += math.floor(count / P.MilestoneStep) * P.Rarity[rarity].mult
	end
	local milestones = {}
	if weight > 0 then
		for _, stat in statOrder do
			local base = P.BaseCommon[stat]
			table.insert(milestones, { stat = stat, kind = base.kind, value = base.value * weight })
		end
	end
	local mastery = {}
	local steps = math.floor(masteryLevel / 5)
	if steps > 0 then
		for _, bonus in P.Mastery do
			table.insert(mastery, { stat = bonus.stat, kind = bonus.kind, value = bonus.value * steps })
		end
	end
	return { SubstatsEquipped = on, SubstatsUnequipped = off, CollectionMilestones = milestones, Mastery = mastery }
end

-- Build heuristics (linear proxies, labelled as such in the report):
--   damage: Damage + CritChance * 1 (base CritDamage) + CritDamage * 0.05 (base CritChance), relative units
--   survival: MaxHealth% + DamageReduction (first-order change of ln(EHP))
local function score(P: any, rarity: string, stats: { any }, goal: string): number
	local total = 0
	for _, entry in stats do
		local value = P.BaseCommon[entry.stat].value * P.Rarity[rarity].mult * entry.q / P.QualityOne
		if goal == "damage" then
			if entry.stat == "Damage" then
				total += value
			elseif entry.stat == "CritChance" then
				total += value * 1
			elseif entry.stat == "CritDamage" then
				total += value * 0.05
			end
		elseif goal == "survival" then
			if entry.stat == "MaxHealth" or entry.stat == "DamageReduction" then
				total += value
			end
		end
	end
	return total
end
Model.score = score

-- Indexes of the `slots` skills to equip: "naive" (random) or best by a goal.
function Model.pick(rng: any, P: any, skills: { any }, slots: number, strategy: string): { [number]: boolean }
	local order = {}
	for index in skills do
		order[index] = index
	end
	if strategy == "naive" then
		for index = #order, 2, -1 do
			local other = rng.int(1, index)
			order[index], order[other] = order[other], order[index]
		end
	else
		local cache = {}
		for index, skill in skills do
			cache[index] = score(P, skill.rarity, skill.stats, strategy)
		end
		table.sort(order, function(a, b)
			return cache[a] > cache[b]
		end)
	end
	local chosen = {}
	for index = 1, math.min(slots, #order) do
		chosen[order[index]] = true
	end
	return chosen
end

-- Rerolls each equipped skill `attempts` times, keeping the better package by
-- the goal score (the player sees old vs new and keeps one: approved rule).
-- Returns the coins and crystals spent.
function Model.reroll(rng: any, P: any, statOrder: { string }, skills: { any }, equipped: { [number]: boolean }, attempts: number, goal: string): (number, number)
	local coins, crystals = 0, 0
	for index in equipped do
		local skill = skills[index]
		for _ = 1, attempts do
			local candidate = Model.roll(rng, P, statOrder, skill.rarity)
			coins += P.RerollCoins[skill.rarity]
			crystals += P.RerollCrystals
			if score(P, skill.rarity, candidate, goal) > score(P, skill.rarity, skill.stats, goal) then
				skill.stats = candidate
			end
		end
	end
	return coins, crystals
end

-- Sum of the modifier values of one source for one stat (its raw contribution,
-- in the unit of that stat's kind). Not a formula: the modifiers are additive.
function Model.contribution(source: { any }, stat: string): number
	local total = 0
	for _, modifier in source do
		if modifier.stat == stat then
			total += modifier.value
		end
	end
	return total
end

function Model.percentiles(values: { number }): any
	local sorted = table.clone(values)
	table.sort(sorted)
	local function at(p: number): number
		if #sorted == 0 then
			return 0
		end
		local position = 1 + (#sorted - 1) * p
		local low = math.floor(position)
		local high = math.min(low + 1, #sorted)
		return sorted[low] + (sorted[high] - sorted[low]) * (position - low)
	end
	local sum = 0
	for _, value in sorted do
		sum += value
	end
	return { mean = sum / math.max(#sorted, 1), p10 = at(0.1), p50 = at(0.5), p90 = at(0.9), p99 = at(0.99), max = sorted[#sorted] or 0 }
end

return Model
