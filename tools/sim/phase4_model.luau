-- Formulas of the Phase 4 planning simulation. It owns NO game value: the
-- runtime arrives in `rt` (loaded by phase4.luau through the test harness):
--   rt = { Formulas (StatFormulas), Base (PlayerStats.Base), Abilities, Combat
--          (GameConfig.Combat), scale (EncounterScaling.compute), BossBuilder,
--          Game (GameConfig), Reward (RewardConfig), Mastery (Config/Mastery) }
-- Hypotheses arrive in `h` (phase4_params.luau). Every formula here is a
-- PROPOSAL or a comparison; none of it is in the game.
local Model = {}

local function clamp(x: number, a: number, b: number): number
	return math.max(a, math.min(b, x))
end
Model.clamp = clamp

---------------------------------------------------------------- actions

-- Definition of one loadout skill: the runtime catalog for real ids, the
-- SYNTHETIC table otherwise; relic / Awakening multiply its damage (resolved
-- variant of the same skill, never a second copy).
function Model.skill(rt: any, h: any, id: string, build: any): any
	local source = rt.Abilities[id] or h.Skills[id]
	assert(source, `unknown skill {id}`)
	local def = table.clone(source)
	def.id = id
	def.kind = "Skill"
	def.castTime = def.castTime or 0
	local mult = 1
	if build.relic and table.find(build.relic, id) then
		mult *= h.Variants.Relic
	end
	if build.awakening == id then
		mult *= h.Variants.Awakening
	end
	if mult ~= 1 then
		def.damage = (def.damage or 0) * mult
		if def.status then
			def.status = table.clone(def.status)
			def.status.damage *= mult
		end
	end
	return def
end

-- Actions of a build in priority order: skills by damage per cast (DoT
-- included), then the Dash, then M1 (runtime GameConfig.Combat).
function Model.actions(rt: any, h: any, build: any): { any }
	local skills = {}
	for _, id in build.skills do
		table.insert(skills, Model.skill(rt, h, id, build))
	end
	local function perCast(def: any): number
		local dot = 0
		if def.status then
			dot = def.status.damage * math.max(1, math.floor(def.status.duration / def.status.interval + 0.5))
		end
		return (def.damage or 0) * (def.hits or 1) + dot + (if def.buff or def.debuff then 1000 else 0)
	end
	table.sort(skills, function(a, b)
		return perCast(a) > perCast(b)
	end)
	local dash = table.clone(rt.Combat.Dash)
	dash.id, dash.kind = "Dash", "Dash"
	table.insert(skills, dash)
	table.insert(skills, { id = "M1", kind = "M1", damage = rt.Combat.BasicDamage, cooldown = rt.Combat.BasicCooldown })
	return skills
end

---------------------------------------------------------------- rotation

-- Offensive rotation over `opts.window` seconds against one target, with
-- expected crits (canCrit / ignoreDamageBonus respected), DoT refresh as in
-- server/StatusEffects (a new hit resets the ticks left, never stacks), buffs
-- on the caster, debuffs on the target and support output counted apart.
--   opts.lock = "none": every action fires when ready (the server today).
--   opts.lock = "cast": casts and the Dash keep the player busy; nothing else
--                       starts meanwhile, M1 only when no skill is ready.
--   opts.tolerance: seconds taken off every cooldown (a modified client using
--                   the server leniency).
function Model.rotation(actions: { any }, stats: any, opts: any): any
	local step = opts.step
	local W = math.floor(opts.window / step + 0.5)
	local function ticks(seconds: number?): number
		return math.floor((seconds or 0) / step + 0.5)
	end
	local n = #actions
	local ready = table.create(n, 0)
	local casts = table.create(n, 0)
	local busyUntil = 0
	local pending: { [number]: { number } } = {}
	local dots: { [number]: any } = {}
	local selfBuffs, debuffs = {}, {}
	local r = {
		damage = 0, bySource = {}, casts = casts, busy = 0, studs = 0,
		ampAllies = 0, debuffLn = 0, healAlly = 0, healSelf = 0, shieldAlly = 0, shieldSelf = 0,
	}
	local function activeMult(list: { any }, t: number): number
		local m = 1
		for _, e in list do
			if t >= e.from and t < e.to then
				m *= e.mult
			end
		end
		return m
	end
	local function value(base: number, t: number, ex: any): number
		local m = base
		if not ex.ignoreDamageBonus then
			m *= 1 + stats.Damage
		end
		if ex.canCrit ~= false then
			m *= 1 + stats.CritChance * stats.CritDamage
		end
		return m * activeMult(selfBuffs, t) * activeMult(debuffs, t)
	end
	local function add(i: number, amount: number)
		r.damage += amount
		local id = actions[i].id
		r.bySource[id] = (r.bySource[id] or 0) + amount
	end
	local function schedule(at: number, i: number)
		if at < W then
			pending[at] = pending[at] or {}
			table.insert(pending[at], i)
		end
	end
	local function cast(i: number, t: number)
		local a = actions[i]
		casts[i] += 1
		ready[i] = t + math.max(1, ticks(a.cooldown - (opts.tolerance or 0)))
		if a.kind == "M1" then
			schedule(t, i)
			return
		end
		local castT = if a.kind == "Dash" then ticks(a.duration) else ticks(a.castTime)
		if opts.lock == "cast" then
			busyUntil = t + castT
			r.busy += castT * step
		end
		r.studs += a.studs or a.distance or 0
		if a.kind == "Dash" then
			schedule(t + castT, i)
			return
		end
		local at = t + castT
		local inWindow = math.max(0, W - at)
		if a.buff then
			local d = ticks(a.buff.duration)
			if a.buff.self then
				table.insert(selfBuffs, { from = at, to = at + d, mult = a.buff.mult })
			end
			if a.buff.allies then
				r.ampAllies += math.log(a.buff.mult) * math.min(d, inWindow) * step
			end
		end
		if a.debuff then
			local d = ticks(a.debuff.duration)
			table.insert(debuffs, { from = at, to = at + d, mult = a.debuff.mult })
			r.debuffLn += math.log(a.debuff.mult) * math.min(d, inWindow) * step
		end
		if at < W and a.heal then
			r[if a.heal.ally then "healAlly" else "healSelf"] += a.heal.amount
		end
		if at < W and a.shield then
			r[if a.shield.ally then "shieldAlly" else "shieldSelf"] += a.shield.amount
		end
		if (a.damage or 0) > 0 then
			local hits = a.hits or 1
			if hits > 1 and not a.travel then -- channel: hits spread over the cast
				for j = 1, hits do
					schedule(math.max(t + 1, t + math.floor(castT * j / hits + 0.5)), i)
				end
			else
				local speed = a.speed or (if a.travel then 70 else nil)
				local travel = if speed then ticks(opts.travelStuds / speed) else 0
				for _ = 1, hits do
					schedule(at + travel, i)
				end
			end
		end
	end
	for t = 0, W - 1 do
		if opts.lock == "cast" then
			if t >= busyUntil then
				local chosen = nil
				for i = 1, n do
					if actions[i].kind ~= "M1" and t >= ready[i] then
						chosen = i
						break
					end
				end
				if chosen then
					cast(chosen, t)
				else
					for i = 1, n do
						if actions[i].kind == "M1" and t >= ready[i] then
							cast(i, t)
						end
					end
				end
			end
		else
			for i = 1, n do
				if t >= ready[i] then
					cast(i, t)
				end
			end
		end
		local list = pending[t]
		if list then
			for _, i in list do
				local a = actions[i]
				add(i, value(a.damage, t, a))
				if a.status then
					local s = a.status
					local count = math.max(1, math.floor(s.duration / s.interval + 0.5))
					if dots[i] then
						dots[i].left = count
					else
						dots[i] = { left = count, nextTick = t + ticks(s.interval) }
					end
				end
			end
			pending[t] = nil
		end
		for i, dot in dots do
			if dot.nextTick == t then
				local s = actions[i].status
				add(i, value(s.damage, t, s))
				dot.left -= 1
				dot.nextTick = t + ticks(s.interval)
				if dot.left <= 0 then
					dots[i] = nil
				end
			end
		end
	end
	r.dps = r.damage / opts.window
	return r
end

---------------------------------------------------------------- power (four components)

-- Effective health over the window (PROPOSAL): self sustain and self shields
-- count up to a cap; DR divides the whole. Healing of OTHER players is support,
-- never this player's defense.
function Model.ehpWindow(h: any, stats: any, rot: any, window: number): number
	local hp = stats.MaxHealth
	local sustain = stats.HealthRegen * hp * window + rot.healSelf
	local shield = rot.shieldSelf
	return (hp + math.min(sustain, h.SustainCap * hp) + math.min(shield, h.ShieldCap * hp)) / (1 - stats.DamageReduction)
end

-- The four components of one build, each normalised by the reference build
-- under the same execution model (reference = 1). Mobility and support are
-- reported; how each one enters the scaling is decided in Model.groupTerms.
function Model.power(h: any, stats: any, rot: any, refStats: any, refRot: any, window: number): any
	local offense = rot.dps / refRot.dps
	local defense = Model.ehpWindow(h, stats, rot, window) / Model.ehpWindow(h, refStats, refRot, window)
	local mobility = 0.5 * stats.Speed / refStats.Speed + 0.5 * rot.studs / math.max(refRot.studs, 1)
	return {
		offense = offense,
		defense = defense,
		mobility = mobility,
		amp = (rot.ampAllies + rot.debuffLn) / window, -- mean ln-amplification given to the others
		healAlly = rot.healAlly / window, -- HP per second on allies (before need)
		shieldAlly = rot.shieldAlly / window,
		healSelf = rot.healSelf / window,
	}
end

-- Stat-only offense of the runtime today (EncounterScaling.getPlayerPower with
-- OffenseWeight 1, SurvivalWeight 0), computed with the real StatFormulas.
function Model.statPower(rt: any, stats: any): number
	return rt.Formulas.expectedDamageMultiplier(stats) / rt.Formulas.expectedDamageMultiplier(rt.Base)
end

---------------------------------------------------------------- categories and scaling

-- Calibration of one category for exponent `alpha`: reference power R (offense
-- of its reference build), band [F, C] where a solo player stays inside the
-- owner's duration target, and the health factor K that puts the reference
-- player exactly at the geometric middle of the target.
function Model.calibrate(cat: any, refPower: number, refDps: number, itemsHealth: number, alpha: number): any
	local tMin, tMax = cat.target[1], cat.target[2]
	local tMid = math.sqrt(tMin * tMax)
	local f = (tMax / tMid) ^ (1 / (1 - alpha))
	local healthAtRef = refPower * refDps * cat.uptime * tMid
	return {
		id = cat.id, R = refPower, F = refPower / f, C = refPower * f, band = f, tMid = tMid,
		K = healthAtRef / itemsHealth, itemsHealth = itemsHealth, uptime = cat.uptime, alpha = alpha,
	}
end

-- Scaling term of each participant and the group factor.
--   S2 (PROPOSAL "per player"): term_i = (clamp(P_i, F, C) / R)^alpha;
--       group = largest term + w * sum of the others.
--   S1 (comparison "group exponent"): G = largest clamp + w * the others;
--       group = (G / R)^alpha.
-- `powers` are the offense-equivalent powers (support impact already added).
-- The floor F applies to the largest term only (PROPOSAL: "extra participants
-- count by their real capacity"); `floorAll` = true applies it to everyone
-- (comparison). The cap C applies to everyone.
function Model.groupFactor(cal: any, powers: { number }, w: number, mode: string, floorAll: boolean?): number
	local sorted = table.clone(powers)
	table.sort(sorted, function(a, b)
		return a > b
	end)
	local total = 0
	for index, p in sorted do
		local floor = if index == 1 or floorAll then cal.F else 0
		local c = clamp(p, floor, cal.C)
		local v = if mode == "S1" then c else (c / cal.R) ^ cal.alpha
		total += if index == 1 then v else w * v
	end
	if mode == "S1" then
		return (total / cal.R) ^ cal.alpha
	end
	return total
end

-- Group of players: { power (offense), amp (ln given to the others), ... }.
-- Returns the offense-equivalent powers for the scaling (support counted by its
-- impact on the others: a buffer counts the damage it adds to them) and the
-- group's real damage in reference units.
function Model.groupTerms(players: { any }): ({ number }, number)
	local totalAmp, totalPower = 0, 0
	for _, p in players do
		totalAmp += p.amp or 0
		totalPower += p.power
	end
	local equivalent, damage = {}, 0
	for _, p in players do
		local received = totalAmp - (p.amp or 0)
		damage += p.power * math.exp(received)
		local others = totalPower - p.power
		table.insert(equivalent, p.power + others * (math.exp(p.amp or 0) - 1))
	end
	return equivalent, damage
end

-- Seconds of a group fight (fight only, no fixed time).
function Model.fightTime(cal: any, players: { any }, refDps: number, w: number, mode: string, uptime: number?, floorAll: boolean?): number
	local equivalent, damage = Model.groupTerms(players)
	local health = cal.itemsHealth * cal.K * Model.groupFactor(cal, equivalent, w, mode, floorAll)
	return health / (damage * refDps * (uptime or cal.uptime))
end

-- Seconds of a solo fight under the runtime TODAY (Standard only exists; no
-- category factor): items health * EncounterScaling.compute(stat power).
function Model.fightTimeToday(rt: any, itemsHealth: number, statPower: number, dps: number, uptime: number): number
	local healthMult = rt.scale(statPower)
	return itemsHealth * healthMult / (dps * uptime)
end

-- Group term of boss damage (PROPOSAL keeps the runtime shape, by headcount).
function Model.groupDamage(h: any, n: number, w: number): number
	local g = h.GroupDamage
	local effective = 1 + w * (n - 1)
	return math.min(g.cap, 1 + g.per * math.max(0, effective - 1) ^ g.exponent)
end

---------------------------------------------------------------- contribution

-- One encounter, in reference units. participant = { id, power, perf, alive,
-- amp (ln to the others), heal (effective HP on others), overheal, absorb,
-- facts, maxHealth }. need = boss damage the group took (HP). cal = category.
-- Returns per participant: damage share, real and normalised support credit,
-- mitigation share, score, solo-normalised score and eligibility per rule.
function Model.contribution(h: any, cal: any, participants: { any }, need: number, w: number, minMult: number?): any
	local c = h.Contribution
	local n = #participants
	local totalAmp, sumPower, sumHealth = 0, 0, 0
	for _, p in participants do
		totalAmp += p.amp or 0
		sumPower += p.power
		sumHealth += p.maxHealth or 250
	end
	local meanPower = sumPower / n
	local damage, total = {}, 0
	for i, p in participants do
		local received = totalAmp - (p.amp or 0)
		damage[i] = p.power * (p.perf or 1) * (p.alive or 1) * math.exp(received)
		total += damage[i]
	end
	local supportReal, supportNorm = table.create(n, 0), table.create(n, 0)
	for i, p in participants do
		local received = totalAmp - (p.amp or 0)
		if received > 0 and damage[i] > 0 then
			local attributable = damage[i] * (1 - math.exp(-received))
			for k, q in participants do
				local counts = not minMult or (q.mult or math.huge) >= minMult
				if k ~= i and (q.amp or 0) > 0 and counts then
					local part = attributable * q.amp / received
					supportReal[k] += part / total
					supportNorm[k] += part * math.min(1, meanPower / p.power) / total
				end
			end
		end
	end
	local needUsed = math.max(need, c.NeedFloor * c.ExpectedNeed * sumHealth)
	local equivalent = {}
	for _, p in participants do
		table.insert(equivalent, p.power)
	end
	local group = Model.groupFactor(cal, equivalent, w, "S2")
	local theta = math.min(c.ThetaMax, c.Lambda / n)
	local out = {}
	for i, p in participants do
		local share = if total > 0 then damage[i] / total else 0
		local mitigation = ((p.heal or 0) + (p.absorb or 0)) / needUsed
		local score = share + supportNorm[i] + c.Mu * mitigation
		local own = (clamp(p.power, cal.F, cal.C) / cal.R) ^ cal.alpha
		local soloScore = score * group / own
		local active = (p.facts or 1) > 0
		out[i] = {
			id = p.id, share = share, supportReal = supportReal[i], supportNorm = supportNorm[i],
			mitigation = mitigation, score = score, soloScore = soloScore, theta = theta,
			V1 = active and share >= c.ThetaMax,
			E1 = active and score >= c.ThetaMax,
			E2 = active and score >= theta,
			E3 = active and (score >= theta or (soloScore >= c.Nu and score >= c.ThetaMin)),
		}
	end
	return out
end

-- Box-Muller normal from a [0,1) generator.
function Model.normal(next: () -> number): number
	local u1 = math.max(next(), 1e-12)
	return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * next())
end

function Model.rng(seed: number): () -> number
	local state = bit32.bxor(seed, 0x9E3779B9)
	return function(): number
		state = bit32.bxor(state, bit32.lshift(state, 13))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5))
		return state / 4294967296
	end
end

---------------------------------------------------------------- F3-a and fight economy

-- F3-a factor (PROPOSAL): theoretical power P against the category cap C.
function Model.f3a(cal: any, power: number, tau: number): number
	return math.min(1, (tau * cal.C / power) ^ cal.alpha)
end

-- One category for one profile at theoretical power P (solo): win rate, seconds
-- per attempt, wins per hour. Relative strength s = T(R) / T(P).
function Model.rates(h: any, cal: any, fight: any, profile: any, power: number, refDps: number, slope: number): any
	local tWin = Model.fightTime(cal, { { power = power } }, refDps, h.Weight, "S2") * profile.win
	local s = cal.tMid / (tWin / profile.win)
	local p = clamp(fight.p + profile.p + slope * math.log(s), 0.05, 0.98)
	local attempt = p * tWin + (1 - p) * fight.loss + fight.fixed * profile.fixed
	return { p = p, tWin = tWin, attempt = attempt, winsPerHour = 3600 * p / attempt, s = s }
end

---------------------------------------------------------------- modifiers

-- Effect of a set of modifier tiers on one attempt (PROPOSAL). Bonuses add up
-- among modifiers; `calibration[tier]` = { bonus, price } (price as a fraction
-- of one win's coins), nil = difficulty only.
function Model.modified(h: any, base: any, fight: any, profile: any, tiers: { string }, slope: number, calibration: any?): any
	local health, damage, uptime, bonus, price = 1, 1, 1, 0, 0
	for _, id in tiers do
		local m = h.Modifiers[id]
		health *= m.health
		damage *= m.damage
		uptime *= m.uptime
		if calibration then
			bonus += calibration[id].bonus
			price += calibration[id].price
		end
	end
	local strength = 1 / (health ^ h.RiskHealthExp * damage)
	local p = clamp(base.p + slope * math.log(strength), 0.05, 0.98)
	local tWin = base.tWin * health / uptime
	local attempt = p * tWin + (1 - p) * fight.loss + fight.fixed * profile.fixed
	return { p = p, tWin = tWin, attempt = attempt, bonus = bonus, price = price, health = health, damage = damage }
end

-- Bonus and price of one tier, derived on `base` (efficient player at the
-- category reference): the bonus gives `margin` more progression per hour after
-- the extra time and risk; the price leaves the creator's coins per hour at
-- (1 + CoinMargin). Variant "A": the bonus applies to coins too; "C": it does not.
function Model.calibrateModifier(h: any, base: any, fight: any, profile: any, tier: string, slope: number, variant: string): any
	local m = h.Modifiers[tier]
	local mod = Model.modified(h, base, fight, profile, { tier }, slope)
	local ratio = mod.attempt / base.attempt
	local bonus = (1 + m.margin) * (base.p / mod.p) * ratio - 1
	local price
	if variant == "A" then
		price = base.p * ratio * (m.margin - h.CoinMargin)
	else
		price = mod.p - (1 + h.CoinMargin) * base.p * ratio
	end
	return { bonus = bonus, price = math.max(h.MinPrice, price), rawPrice = price, ratio = ratio, p = mod.p }
end

return Model
