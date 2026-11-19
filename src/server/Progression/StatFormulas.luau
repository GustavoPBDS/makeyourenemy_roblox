-- Every formula about player attributes lives here: how modifiers compose into
-- the seven final stats, and how those stats change damage dealt and received.
-- Pure functions (no services, no state). Rules and meanings: Config/PlayerStats.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerStats = require(ReplicatedStorage.Shared.Config.PlayerStats)

local StatFormulas = {}

export type Modifier = { stat: string, kind: string, value: number }
export type Stats = { [string]: number }

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- nil if the modifier is valid, else what is wrong with it.
function StatFormulas.checkModifier(modifier: any): string?
	if type(modifier) ~= "table" then
		return "not a table"
	end
	local kinds = PlayerStats.Kinds[modifier.stat]
	if not kinds then
		return `unknown stat {tostring(modifier.stat)}`
	elseif not table.find(kinds, modifier.kind) then
		return `{modifier.stat} does not accept kind {tostring(modifier.kind)}`
	elseif not isFinite(modifier.value) then
		return `{modifier.stat} value is not a finite number`
	elseif modifier.kind == "multiplier" and modifier.value < 0 then
		return `{modifier.stat} multiplier is negative`
	end
	return nil
end

-- sources = { [sourceId] = { Modifier } }. One entry per origin, so the same
-- origin can never be counted twice. Returns the final stats (frozen) and a
-- list describing every modifier that was ignored for being invalid.
function StatFormulas.compute(sources: { [string]: { Modifier } }): (Stats, { string })
	local flat, percent, multiplier, rejected = {}, {}, {}, {}
	for _, stat in PlayerStats.Order do
		flat[stat], percent[stat], multiplier[stat] = 0, 0, 1
	end
	local sourceIds = {}
	for sourceId in sources do
		table.insert(sourceIds, sourceId)
	end
	table.sort(sourceIds)
	for _, sourceId in sourceIds do
		for index, modifier in sources[sourceId] do
			local problem = StatFormulas.checkModifier(modifier)
			if problem then
				table.insert(rejected, `{sourceId}[{index}]: {problem}`)
			elseif modifier.kind == "flat" then
				flat[modifier.stat] += modifier.value
			elseif modifier.kind == "percent" then
				percent[modifier.stat] += modifier.value
			else
				multiplier[modifier.stat] *= modifier.value
			end
		end
	end

	local stats: Stats = {}
	for _, stat in PlayerStats.Order do
		local base, limits = PlayerStats.Base[stat], PlayerStats.Limits[stat]
		local value = (base + flat[stat]) * (1 + percent[stat]) * multiplier[stat]
		if not isFinite(value) then
			value = base
		end
		stats[stat] = math.clamp(value, limits.min, limits.max)
	end
	return table.freeze(stats), rejected
end

-- Damage a player deals. `critRoll` is a random number in [0, 1).
--   normal   = base * (1 + Damage)
--   critical = normal * (1 + CritDamage)   when critRoll < CritChance
-- Exceptions an ability may declare in its definition:
--   ignoreDamageBonus = true   the Damage stat does not apply
--   canCrit = false            never critical
-- Returns (damage, isCritical). Invalid input deals 0.
function StatFormulas.outgoingDamage(base: number, stats: Stats, critRoll: number, exceptions: any?): (number, boolean)
	if not isFinite(base) or base <= 0 then
		return 0, false
	end
	local damage = base
	if not (exceptions and exceptions.ignoreDamageBonus) then
		damage *= 1 + stats.Damage
	end
	local critical = not (exceptions and exceptions.canCrit == false) and critRoll < stats.CritChance
	if critical then
		damage *= 1 + stats.CritDamage
	end
	return math.max(damage, 0), critical
end

-- Damage a player takes: amount * (1 - DamageReduction).
function StatFormulas.incomingDamage(amount: number, stats: Stats): number
	if not isFinite(amount) or amount <= 0 then
		return 0
	end
	return amount * (1 - stats.DamageReduction)
end

-- Average damage multiplier over many hits: (1 + Damage) * (1 + CritChance * CritDamage).
function StatFormulas.expectedDamageMultiplier(stats: Stats): number
	return (1 + stats.Damage) * (1 + stats.CritChance * stats.CritDamage)
end

-- Damage needed to bring the player down: MaxHealth / (1 - DamageReduction).
function StatFormulas.effectiveHealth(stats: Stats): number
	return stats.MaxHealth / (1 - stats.DamageReduction)
end


-- Damage a hit owes to temporary modifiers that someone applied (buffs on the
-- attacker, debuffs on the target). `removed` is the health the hit actually
-- removed; `modifiers` = { { userId, kind = "buff" | "debuff", mult } }, where
-- `mult` is the EXPECTED damage multiplier of that modifier (a crit modifier
-- counts by its expectation, never by whether this hit was critical).
--   attributable = removed * (1 - 1 / M),  M = product of every valid mult
--   each author's part is proportional to ln(mult)
-- The total never exceeds `removed`. Modifiers the attacker applied to
-- themselves count in M (they did raise the hit) but earn no support credit.
-- Invalid or non-increasing multipliers (not finite, <= 1) are ignored.
-- Returns { { userId, kind, amount } }, one entry per (author, kind).
function StatFormulas.attributeDamage(removed: number, modifiers: { any }?, attackerUserId: number?): { { userId: number, kind: string, amount: number } }
	local result = {}
	if not isFinite(removed) or removed <= 0 or type(modifiers) ~= "table" then
		return result
	end
	local valid, logSum = {}, 0
	for _, modifier in modifiers do
		if type(modifier) == "table" and isFinite(modifier.mult) and modifier.mult > 1
			and type(modifier.userId) == "number" and (modifier.kind == "buff" or modifier.kind == "debuff")
		then
			local weight = math.log(modifier.mult)
			logSum += weight
			table.insert(valid, { userId = modifier.userId, kind = modifier.kind, weight = weight })
		end
	end
	if logSum <= 0 then
		return result
	end
	local attributable = removed * (1 - math.exp(-logSum)) -- 1 - 1/M
	local index: { [string]: any } = {}
	for _, entry in valid do
		if entry.userId ~= attackerUserId then
			local key = `{entry.userId}:{entry.kind}`
			local slot = index[key]
			if not slot then
				slot = { userId = entry.userId, kind = entry.kind, amount = 0 }
				index[key] = slot
				table.insert(result, slot)
			end
			slot.amount += attributable * entry.weight / logSum
		end
	end
	return result
end

return StatFormulas
