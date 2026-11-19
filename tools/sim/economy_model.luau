-- Formulas of the Phase 3 economy simulation. It owns NO game value: the runtime
-- arrives in `rt` (see economy.luau), fight hypotheses in `ph`
-- (progression_params), economy hypotheses in `eh` (economy_params) and the
-- Phase 2 fight model in `pm` (progression_model).
local Model = {}

-- Coins the runtime gives today for a win over a boss of these items
-- (RewardService.computeCoins, fed by the real BossBuilder).
function Model.currentCoins(rt: any, itemIds: { string }): number
	local config = assert(rt.BossBuilder.buildConfig(rt.Game.DefaultFamily, itemIds))
	local rules = rt.Reward.Coins
	local coins = rules.Base + config.maxHealth * rules.PerHealth
	for _, id in itemIds do
		coins += rules.PerItemRarity[rt.Items[id].rarity] or 0
	end
	return math.floor(coins)
end

-- Coins per win under the proposal (or today's, when `proposal` is nil).
function Model.coinsPerWin(rt: any, eh: any, stage: string, category: string, proposal: boolean): number
	local base = Model.currentCoins(rt, eh.Composition[stage])
	if not proposal then
		return base -- today: no category factor
	end
	return math.floor(base * eh.CoinProposal.Scale * eh.CoinProposal.CategoryMult[category])
end

-- Wins per hour of `category` for a fight profile at relative strength s.
function Model.winsPerHour(rt: any, ph: any, pm: any, category: string, profile: any, s: number): number
	local r = pm.rates(rt, ph, category, profile, s, nil)
	return 3600 * r.p / r.attempt
end

-- Boss coins per hour of a stage's category mix.
function Model.stageCoins(rt: any, ph: any, eh: any, pm: any, stage: string, profile: any, proposal: boolean): number
	local total = 0
	for category, share in ph.StageMix[stage] do
		total += share * Model.winsPerHour(rt, ph, pm, category, profile, 1) * Model.coinsPerWin(rt, eh, stage, category, proposal)
	end
	return total
end

-- Rounds to a friendly step.
function Model.round(value: number): number
	local step = if value >= 1000 then 50 elseif value >= 100 then 10 else 5
	return math.max(step, math.floor(value / step + 0.5) * step)
end

-- Daily reward amounts of a stage from the efficient income per hour.
function Model.dailyRewards(eh: any, coinsPerHour: number, xpPerHour: number): any
	local d = eh.Daily
	return {
		missionCoins = Model.round(coinsPerHour * d.MissionMinutes / 60),
		missionXp = Model.round(xpPerHour * d.MissionMinutes / 60),
		bonusCoins = Model.round(coinsPerHour * d.DayBonusMinutes / 60),
		bonusXp = Model.round(xpPerHour * d.DayBonusMinutes / 60),
	}
end

-- Deterministic generator (no dependency on the engine's Random).
local function lcg(seed: number)
	local state = seed % 2147483647
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

-- Daily cycle under the approved rule, over `days` days with a play chance per day:
-- { cycles completed, resets, crystals per 30 days, mean days to a crystal }.
-- A missed day only counts after the cycle started (first completed day).
function Model.cycle(eh: any, dayChance: number, days: number, seed: number): any
	local rand = lcg(seed)
	local d = eh.Daily
	local done, missed, cycles, resets = 0, 0, 0, 0
	for _ = 1, days do
		if rand() < dayChance then
			done += 1
			if done == d.CycleLength then
				cycles += 1
				done, missed = 0, 0
			end
		elseif done > 0 then
			missed += 1
			if missed > d.MaxMissed then
				resets += 1
				done, missed = 0, 0
			end
		end
	end
	return { cycles = cycles, resets = resets, per30 = cycles * 30 / days, daysPerCrystal = if cycles > 0 then days / cycles else math.huge }
end

-- One play day of frequent potion use (eh.Policy) for a profile playing `hours`:
-- per type the best dose available covers the time first (superior caught at the
-- traveling merchant, then the 2 advanced, then basic). `maxTier` = best tier the
-- player buys (a stage buys tiers up to its own: Early 1, Mid 2, End 3):
-- { bonus = { [kind] = average bonus over the play time }, spend = coins per day }.
function Model.potionDay(eh: any, profileId: string, hours: number, maxTier: number): any
	local policy = eh.Policy[profileId]
	local minutes = hours * 60
	local dose = eh.PotionMinutes
	local offered = math.min(1, eh.TravelingOffers / eh.SuperiorKinds)
	local bonus, spend = {}, 0
	for _, kind in policy.types do
		local left = minutes
		local superior = if maxTier >= 3 then math.min(left, policy.windows * offered * dose) else 0
		left -= superior
		local advanced = if policy.advanced and maxTier >= 2 then math.min(left, eh.AdvancedPerDay * dose) else 0
		left -= advanced
		local basic = left
		local b, prices = eh.Potions[kind], eh.Prices[kind]
		bonus[kind] = (superior * b[3] + advanced * b[2] + basic * b[1]) / minutes
		spend += superior / dose * prices[3] + advanced / dose * prices[2] + math.ceil(basic / dose) * prices[1]
	end
	return { bonus = bonus, spend = spend }
end

return Model
