-- Glue of the stage E simulation. It owns NO substat value and NO formula: rolls
-- are drawn by the runtime's server/Progression/SubstatRoller, modifiers come
-- from server/Progression/SubstatMath with Config/Substats, final stats from
-- server/Progression/StatFormulas with Config/PlayerStats. They arrive in `rt`
-- (loaded by substats.luau through the test harness), so this file needs no
-- require and tests/specs/Simulation.spec.luau can load it the same way and
-- compare its output with the running game.
--
--   rt = { Roller, Math, Formulas, Config (= Config/Substats), PlayerStats, GameConfig }
--
-- What IS defined here (and labelled in the report): how a simulated player
-- assigns skills (random, overall power, a goal), how it decides to keep a
-- reroll, and HYPOTHETICAL alternatives, expressed only as (a) a copy of the
-- runtime config with some values changed (Model.withConfig: the real roller
-- and formulas then run on it), (b) the share passed to SubstatMath, or (c) the
-- pre-§21 rule where every unequipped skill gives a share (system "unequipped").
local Model = {}

-- Reproducible PRNG (xorshift32) with the Random interface the roller uses.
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
	function self:NextInteger(min: number, max: number): number
		return min + math.floor(self.next() * (max - min + 1))
	end
	return self
end

function Model.hash(...: number): number
	local h = 2166136261
	for _, value in { ... } do
		h = bit32.bxor(h, value % 4294967296)
		h = (h * 16777619) % 4294967296
	end
	return h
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

-- `size` acquired skills: { { rarity, roll } }, each roll by the real roller.
function Model.collection(rt: any, rng: any, size: number, weights: { number }, rarities: { string }): { any }
	local skills = table.create(size)
	for index = 1, size do
		local rarity = rarities[pickWeighted(rng, weights)]
		skills[index] = { rarity = rarity, roll = rt.Roller.roll(rng, rarity, rt.Config) }
	end
	return skills
end

function Model.cloneSkills(skills: { any }): { any }
	local copy = table.create(#skills)
	for index, skill in skills do
		copy[index] = { rarity = skill.rarity, roll = skill.roll, mods = skill.mods }
	end
	return copy
end

-- A runtime whose Config/Substats is a deep copy with `overrides` (top-level
-- keys replaced): the real roller and formulas run on hypothetical values. The
-- runtime's own table is never changed.
local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end
function Model.withConfig(rt: any, overrides: { [string]: any }?): any
	if not overrides then
		return rt
	end
	local config = deepCopy(rt.Config)
	for key, value in overrides do
		config[key] = deepCopy(value)
	end
	local copy = table.clone(rt)
	copy.Config = config
	return copy
end

-- Active and passive slots open at `level`, from GameConfig.Skills (runtime).
function Model.slotsAt(rt: any, level: number): (number, number)
	local function open(levels: { number }): number
		local count = 0
		for _, needed in levels do
			if level >= needed then
				count += 1
			end
		end
		return count
	end
	return open(rt.GameConfig.Skills.SlotLevels), open(rt.GameConfig.Skills.PassiveSlotLevels)
end

-- SubstatMath.rollModifiers of a skill at a share, remembered per roll and per
-- config table (the simulation asks for the same few shares many times).
local function modsAt(rt: any, skill: any, share: number): { any }
	local byConfig = skill.mods
	if not byConfig then
		byConfig = {}
		skill.mods = byConfig
	end
	local byShare = byConfig[rt.Config]
	if not byShare then
		byShare = {}
		byConfig[rt.Config] = byShare
	end
	local modifiers = byShare[share]
	if not modifiers then
		modifiers = rt.Math.rollModifiers(skill.roll, skill.rarity, share, rt.Config)
		byShare[share] = modifiers
	end
	return modifiers
end
Model.modsAt = modsAt

-- Adds modifiers into one entry per (stat, kind): StatFormulas sums them the
-- same way, so the result is unchanged and compute() gets 7 entries, not 3000.
local function add(sums: { [string]: any }, items: { any })
	for _, item in items do
		local key = item.stat .. "|" .. item.kind
		local entry = sums[key]
		if entry then
			entry.value += item.value
		else
			sums[key] = { stat = item.stat, kind = item.kind, value = item.value }
		end
	end
end

local function list(sums: { [string]: any }): { any }
	local result = {}
	for _, entry in sums do
		table.insert(result, entry)
	end
	return result
end

-- Sources for StatFormulas.compute. `assignment[i]` is "active", "passive" or nil.
-- opts.system "passive" (the runtime rule, Game Design V2 §21): active 100%,
--   "passive" opts.share (runtime: Config/Substats.PassiveShare), others 0.
-- opts.system "unequipped" (HYPOTHESIS: the rule before §21): active 100%, every
--   other owned skill opts.share.
-- opts.milestoneScale (HYPOTHESIS, 1 = runtime) scales the milestone modifiers.
-- opts.starters: owned starter skills per rarity (count for milestones only).
-- opts.mastery = { level, table } (PROJECTION).
function Model.sources(rt: any, skills: { any }, assignment: { [number]: string }, opts: any): { [string]: { any } }
	local active, inactive = {}, {}
	local counts = {}
	for rarity, count in opts.starters or {} do
		counts[rarity] = count
	end
	for index, skill in skills do
		counts[skill.rarity] = (counts[skill.rarity] or 0) + 1
		local role = assignment[index]
		if role == "active" then
			add(active, modsAt(rt, skill, 1))
		elseif opts.system == "unequipped" or role == "passive" then
			add(inactive, modsAt(rt, skill, opts.share))
		end
	end
	local milestones = rt.Math.milestoneModifiers(counts, rt.Config, rt.PlayerStats.Order)
	local scale = opts.milestoneScale or 1
	if scale ~= 1 then
		for _, modifier in milestones do
			modifier.value *= scale
		end
	end
	local mastery = {}
	local steps = opts.mastery and math.floor(opts.mastery.level / 5) or 0
	if steps > 0 then
		for _, bonus in opts.mastery.table do
			table.insert(mastery, { stat = bonus.stat, kind = bonus.kind, value = bonus.value * steps })
		end
	end
	return { Active = list(active), Inactive = list(inactive), Milestones = milestones, Mastery = mastery }
end

-- Weight of one unit of each stat's modifier for a goal: the first-order change
-- of the goal's logarithm at `stats` (0 for a stat already at its limit).
--   damage: (1 + Damage)(1 + CritChance * CritDamage)   crit: (1 + CC * CD)
--   survival: effective HP = MaxHealth / (1 - DR)       speed: Speed
--   power: every stat in units of its Common base value (overall power)
function Model.weights(rt: any, stats: any, goal: string): { [string]: number }
	local limits = rt.PlayerStats.Limits
	local function open(stat: string): number
		local limit = limits[stat]
		return if limit and stats[stat] >= limit.max then 0 else 1
	end
	local w = {}
	if goal == "power" then
		for stat, base in rt.Config.Base do
			w[stat] = 1 / base.value
		end
	elseif goal == "damage" or goal == "crit" then
		local crit = 1 + stats.CritChance * stats.CritDamage
		if goal == "damage" then
			w.Damage = 1 / (1 + stats.Damage)
		end
		w.CritChance = open("CritChance") * stats.CritDamage / crit
		w.CritDamage = stats.CritChance / crit
	elseif goal == "survival" then
		w.MaxHealth = rt.PlayerStats.Base.MaxHealth / stats.MaxHealth -- percent kind: share of the base
		w.DamageReduction = open("DamageReduction") / (1 - stats.DamageReduction)
	elseif goal == "speed" then
		w.Speed = open("Speed")
	end
	return w
end

local POWER_TIE = 1e-6 -- ties (e.g. a capped goal) broken by overall power

function Model.score(rt: any, skill: any, weights: { [string]: number }): number
	local total = 0
	for _, modifier in modsAt(rt, skill, 1) do
		total += (weights[modifier.stat] or 0) * modifier.value + POWER_TIE * modifier.value / rt.Config.Base[modifier.stat].value
	end
	return total
end

local function assign(order: { number }, actives: number, passives: number): { [number]: string }
	local assignment = {}
	for position, index in order do
		if position <= actives then
			assignment[index] = "active"
		elseif position <= actives + passives then
			assignment[index] = "passive"
		else
			break
		end
	end
	return assignment
end

local function ranked(rt: any, skills: { any }, weights: { [string]: number }): { number }
	local order, cache = table.create(#skills), table.create(#skills)
	for index, skill in skills do
		order[index] = index
		cache[index] = Model.score(rt, skill, weights)
	end
	table.sort(order, function(a, b)
		return cache[a] > cache[b]
	end)
	return order
end

-- Which skills are active / passive. method: "random", "power" or a goal of
-- Model.weights. A goal is chosen in two passes: weights at the stats without
-- any choice, then again at the stats of the first choice (heuristic, not an
-- exact optimizer). Returns the assignment and the weights used.
function Model.select(rt: any, rng: any, skills: { any }, actives: number, passives: number, method: string, opts: any): ({ [number]: string }, { [string]: number }?)
	if method == "random" then
		local order = table.create(#skills)
		for index in skills do
			order[index] = index
		end
		for index = #order, 2, -1 do
			local other = rng:NextInteger(1, index)
			order[index], order[other] = order[other], order[index]
		end
		return assign(order, actives, passives), nil
	end
	if method == "power" then
		local weights = Model.weights(rt, {}, "power")
		return assign(ranked(rt, skills, weights), actives, passives), weights
	end
	local stats = rt.Formulas.compute(Model.sources(rt, skills, {}, opts))
	local weights = Model.weights(rt, stats, method)
	local assignment = assign(ranked(rt, skills, weights), actives, passives)
	stats = rt.Formulas.compute(Model.sources(rt, skills, assignment, opts))
	weights = Model.weights(rt, stats, method)
	return assign(ranked(rt, skills, weights), actives, passives), weights
end

-- Cost of one reroll attempt, from the runtime (Config/Substats.Reroll, D3):
-- coins by rarity and crystals, the same table RerollService charges.
function Model.rerollCosts(rt: any): any
	return { coins = rt.Config.Reroll.Coins, crystals = rt.Config.Reroll.Crystals }
end

-- Rerolls `attempts` times each skill whose role is in `roles`, keeping the
-- better package by `weights` (the player sees old vs new and keeps one: the
-- approved rule). Mutates `skills` (pass a clone). Returns coins and crystals.
function Model.reroll(rt: any, rng: any, skills: { any }, assignment: { [number]: string }, roles: { [string]: boolean }, attempts: number, weights: { [string]: number }, costs: any): (number, number)
	local coins, crystals = 0, 0
	for index, role in assignment do
		if roles[role] then
			local skill = skills[index]
			local current = Model.score(rt, skill, weights)
			for _ = 1, attempts do
				local candidate = { rarity = skill.rarity, roll = rt.Roller.roll(rng, skill.rarity, rt.Config) }
				coins += costs.coins[skill.rarity]
				crystals += costs.crystals
				local score = Model.score(rt, candidate, weights)
				if score > current then
					skill.roll, skill.mods, current = candidate.roll, candidate.mods, score
				end
			end
		end
	end
	return coins, crystals
end

-- Raw sum of one source's modifiers for one stat (modifiers are additive per kind).
function Model.contribution(source: { any }, stat: string): number
	local total = 0
	for _, modifier in source do
		if modifier.stat == stat then
			total += modifier.value
		end
	end
	return total
end

-- Size of a source in units of the Common base value of each stat (to compare
-- sources across stats; a reporting convention, not a game formula).
function Model.units(rt: any, source: { any }): number
	local total = 0
	for _, modifier in source do
		total += modifier.value / rt.Config.Base[modifier.stat].value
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
