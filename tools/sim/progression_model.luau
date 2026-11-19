-- Formulas of the Phase 2 progression simulation. It owns NO game value: the
-- runtime arrives in `rt` (loaded by progression.luau and by
-- tests/specs/Simulation.spec.luau through the test harness):
--   rt = { LevelMath, MasteryMath, MasterySources, Mastery (Config/Mastery),
--          Progression (Config/Progression), Reward (RewardConfig), scale (EncounterScaling.compute) }
-- Hypotheses arrive in `h` (progression_params.luau).
local Model = {}

-- XP the runtime gives for a win of `category` (RewardService formula inputs).
function Model.xpPerWin(rt: any, category: string): number
	return math.floor(rt.Reward.Xp.Base * (rt.Reward.Xp.CategoryMult[category] or 1))
end

-- Mastery XP of one fight for frequent use of `element`, through the runtime's
-- own source rules (a synthetic fact per fight: the element's share of a solo
-- boss's health; the final blow on a share of the wins).
function Model.mxpPerFight(rt: any, h: any, category: string, won: boolean, element: string): number
	local share = h.ElementShare * (if won then 1 else h.LossDamage)
	local _, damage = rt.MasterySources.fromDamage({ element = element, amount = 1, normalized = share, category = category }, {}, 0)
	local bonus = 0
	if won then
		local _, withBlow = rt.MasterySources.fromDamage({ element = element, amount = 1, normalized = share, category = category, killing = true }, {}, 0)
		bonus = (withBlow - damage) * h.FinalBlowShare
	end
	return damage + bonus
end

-- One category for one profile at relative strength s:
-- { p, seconds per attempt, xpPerHour, mxpPerHour }.
function Model.rates(rt: any, h: any, category: string, profile: any, s: number, element: string?): any
	local ref = h.Categories[category]
	local p = math.clamp(ref.p + profile.p + h.SlopeP * math.log(s), h.WinRateBounds.min, h.WinRateBounds.max)
	local win = ref.win * profile.win / s
	local attempt = p * win + (1 - p) * ref.loss + ref.fixed * profile.fixed
	local xp = 3600 * p * Model.xpPerWin(rt, category) / attempt
	local mxp = 0
	if element then
		mxp = 3600 * (p * Model.mxpPerFight(rt, h, category, true, element) + (1 - p) * Model.mxpPerFight(rt, h, category, false, element)) / attempt
	end
	return { p = p, attempt = attempt, xpPerHour = xp, mxpPerHour = mxp }
end

-- Rate of a stage: the mix of categories by share of play time.
function Model.stageRate(rt: any, h: any, stage: string, profile: any, key: string, element: string?): number
	local total = 0
	for category, share in h.StageMix[stage] do
		total += share * Model.rates(rt, h, category, profile, 1, element)[key]
	end
	return total
end

-- Hours to reach `level` from level 1 with an XP/h per stage id.
function Model.hoursToLevel(rt: any, level: number, rateOfStage: (stageId: string) -> number): number
	local hours = 0
	for current = 1, level - 1 do
		hours += rt.LevelMath.xpToNext(current) / rateOfStage(rt.LevelMath.stageOf(current).id)
	end
	return hours
end

-- Hours of frequent use to reach Mastery `level` at a constant MXP/h.
function Model.masteryHours(rt: any, level: number, mxpPerHour: number): number
	return rt.MasteryMath.cum(level) / mxpPerHour
end

-- Relative strength of a solo player of `power` (boss scaled by the runtime).
function Model.strength(rt: any, power: number): number
	local healthMult = rt.scale(power)
	return power / healthMult
end

return Model
