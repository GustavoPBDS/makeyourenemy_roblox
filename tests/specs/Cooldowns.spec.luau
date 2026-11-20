-- Server cooldowns with a bounded network allowance (Phase 4 contract 5.3). The
-- tolerance absorbs jitter, but never accumulates into a faster sustained rate:
-- k accepted uses always span at least k * cooldown - tolerance. Before the fix
-- a client requesting at cooldown - tolerance attacked every 0.4 s instead of 0.5 s.
return function(T)
	local V3 = T.Vector3.new
	local START = 1000

	-- Feeds request times to a fresh schedule; returns the accepted times.
	local function run(G, times: { number }, cooldown: number, tolerance: number): { number }
		local schedule, accepted = {}, {}
		for _, t in times do
			if G.ready(schedule, "key", t, tolerance) then
				G.commit(schedule, "key", t, cooldown)
				table.insert(accepted, t)
			end
		end
		return accepted
	end

	-- Deterministic pseudo-random numbers in [0, 1).
	local function lcg(seed: number): () -> number
		local state = seed
		return function()
			state = (state * 1103515245 + 12345) % 2147483648
			return state / 2147483648
		end
	end

	-- Every k consecutive accepted uses span at least k * cooldown - tolerance.
	local function spacingHolds(accepted: { number }, cooldown: number, tolerance: number): (boolean, string?)
		for i = 1, #accepted do
			for k = 1, math.min(#accepted - i, 50) do
				local span = accepted[i + k] - accepted[i]
				if span < k * cooldown - tolerance - 1e-9 then
					return false, `{k + 1} uses in {span} s`
				end
			end
		end
		return true, nil
	end

	local function every(first: number, period: number, untilTime: number): { number }
		local times, t = {}, first
		while t <= untilTime + 1e-9 do
			table.insert(times, t)
			t += period
		end
		return times
	end

	local function setup()
		local env = T.env()
		local combat = env.GameConfig.Combat
		return env, env.server("Combat.CooldownGate"), combat.BasicCooldown, combat.CooldownTolerance
	end

	T.test("gate: requests exactly every cooldown are all accepted, without drift", function()
		local _, G, cd, tol = setup()
		local times = every(START, cd, START + 1000 * cd)
		local accepted = run(G, times, cd, tol)
		T.eq(#accepted, #times, "a legitimate client loses nothing")
	end)

	T.test("gate: requesting at cooldown - tolerance cannot sustain a faster rate (the 0.4 s M1 exploit)", function()
		local _, G, cd, tol = setup()
		local seconds = 60
		local accepted = run(G, every(START, cd - tol, START + seconds), cd, tol)
		T.ok(#accepted <= math.floor((seconds + tol) / cd) + 1, `{#accepted} uses in {seconds} s`)
		T.ok(spacingHolds(accepted, cd, tol))
		T.ok(#accepted < #every(START, cd - tol, START + seconds), "the old rule accepted every one of these")

		-- The best possible timing (always at the earliest accepted instant) gains one early use, once.
		local schedule, count, t = {}, 0, START
		while t <= START + seconds do
			assert(G.ready(schedule, "key", t, tol))
			G.commit(schedule, "key", t, cd)
			count += 1
			t = schedule.key - tol + 1e-9
		end
		T.eq(count, math.floor((seconds + tol) / cd) + 1, "same count as an honest client at the exact cooldown, plus at most one")
	end)

	T.test("gate: network jitter around the cooldown is absorbed", function()
		local _, G, cd, tol = setup()
		local rand = lcg(7)
		local times = {}
		for i = 0, 2000 do -- each arrival up to 45% of the tolerance early or late
			table.insert(times, START + i * cd + (rand() - 0.5) * 0.9 * tol)
		end
		table.sort(times)
		local accepted = run(G, times, cd, tol)
		T.eq(#accepted, #times, "no legitimate request dropped")
		local mean = (accepted[#accepted] - accepted[1]) / (#accepted - 1)
		T.ok(mean >= cd - tol / (#accepted - 1) - 1e-9, "long-run interval below the cooldown")
	end)

	T.test("gate: dense random spam keeps the spacing invariant", function()
		local _, G, cd, tol = setup()
		local rand = lcg(42)
		local times, t = {}, START
		for _ = 1, 20000 do
			t += rand() * 0.05
			table.insert(times, t)
		end
		local accepted = run(G, times, cd, tol)
		local ok, why = spacingHolds(accepted, cd, tol)
		T.ok(ok, why)
		T.ok(#accepted <= math.floor((t - START + tol) / cd) + 1, "rate above one use per cooldown")
	end)

	T.test("gate: a burst after a pause banks nothing", function()
		local _, G, cd, tol = setup()
		local schedule = {}
		G.commit(schedule, "key", START, cd)
		local resume = START + 30 -- long idle
		local accepted = {}
		for i = 0, 300 do -- 100 requests per second for 3 s
			local now = resume + i * 0.01
			if G.ready(schedule, "key", now, tol) then
				G.commit(schedule, "key", now, cd)
				table.insert(accepted, now - resume)
			end
		end
		T.near(accepted[1], 0, 1e-9, "the first request after the pause is accepted")
		T.ok(accepted[2] >= cd - tol - 1e-9, "the second waits at least cooldown - tolerance")
		T.ok(accepted[3] - accepted[1] >= 2 * cd - tol - 1e-9, "the allowance is used at most once")
		T.ok(#accepted <= math.floor((3 + tol) / cd) + 1, "the pause gave extra uses")
	end)

	T.test("gate: latency", function()
		local _, G, cd, tol = setup()
		-- Constant latency only shifts the times: same decisions.
		local base = every(START, cd - 0.03, START + 30)
		local shifted = {}
		for i, t in base do
			shifted[i] = t + 0.25
		end
		T.eq(#run(G, shifted, cd, tol), #run(G, base, cd, tol), "constant latency changes nothing")

		-- A delayed request is never compensated later: the schedule counts from its arrival.
		local times = every(START, cd, START + 20 * cd)
		times[6] += 0.3
		local accepted = run(G, times, cd, tol)
		T.ok(spacingHolds(accepted, cd, tol))
		T.eq(#accepted, #times - 1, "the on-time request right after the late one is refused; nothing else")
	end)

	T.test("gate: refused requests never move the schedule", function()
		local _, G, cd, tol = setup()
		local schedule = {}
		G.commit(schedule, "key", START, cd)
		local before = schedule.key
		for i = 1, 1000 do
			T.eq(G.ready(schedule, "key", START + i * 0.0001, tol), false)
		end
		T.eq(schedule.key, before, "checking is free of side effects")
		T.ok(G.ready(schedule, "key", before - tol + 0.001, tol), "the next use is as early as ever")
		T.ok(G.ready(schedule, "other", START, tol), "keys are independent")
	end)

	---------------------------------------------------------------- through the remotes

	local function fight()
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
		env.GameConfig.Boss.BaseHealth = 1e9 -- the boss outlives every test
		env.boot({ ai = false })
		local p1 = env.addPlayer(1)
		env.equip(p1, 1, "EnergyBlast")
		assert(env.summon(p1).ok)
		env.nextToBoss(p1)
		local used = {}
		env.server("GameEvents").on("SkillUsed", function(player, payload)
			if player == p1 then
				used[payload.abilityId] = (used[payload.abilityId] or 0) + 1
			end
		end)
		return {
			env = env,
			p1 = p1,
			combat = env.GameConfig.Combat,
			blast = env.shared("Config.Abilities").EnergyBlast,
			used = used,
		}
	end

	local function hits(f): number -- basic attacks that landed (one BossHit each)
		return #f.env.sent("CombatFx", f.p1, "BossHit")
	end

	-- Fires `send()` at the given gaps (seconds), starting now.
	local function pace(f, gaps: { number }, send: () -> ())
		send()
		for _, gap in gaps do
			f.env.advance(gap)
			send()
		end
	end

	local function repeated(value: number, count: number): { number }
		local list = {}
		for i = 1, count do
			list[i] = value
		end
		return list
	end

	T.test("M1: one hit per cooldown at most, however the requests are timed", function()
		local f = fight()
		local cd, tol, seconds = f.combat.BasicCooldown, f.combat.CooldownTolerance, 30
		local count = math.floor(seconds / (cd - tol))
		pace(f, repeated(cd - tol, count), function()
			f.env.fire("BasicAttack", f.p1)
		end)
		T.ok(hits(f) <= math.floor((count * (cd - tol) + tol) / cd) + 1, `{hits(f)} hits in {seconds} s at {cd - tol} s`)
		T.ok(hits(f) < count + 1, "the old tolerance accepted all of them")
	end)

	T.test("M1: a legitimate client at the cooldown, with jitter, loses nothing", function()
		local f = fight()
		local cd, tol = f.combat.BasicCooldown, f.combat.CooldownTolerance
		local gaps = {}
		for i = 1, 60 do -- alternately late and early by 45% of the tolerance
			gaps[i] = cd + (if i % 2 == 1 then 0.45 else -0.45) * tol
		end
		pace(f, gaps, function()
			f.env.fire("BasicAttack", f.p1)
		end)
		T.eq(hits(f), #gaps + 1)
	end)

	T.test("abilities and Dash: the same protection, and invalid requests change nothing", function()
		local f = fight()
		local tol = f.combat.CooldownTolerance
		for _, case in { { action = 1, id = "EnergyBlast", cooldown = f.blast.cooldown }, { action = "Dash", id = "Dash", cooldown = f.combat.Dash.cooldown } } do
			local count = 12
			pace(f, repeated(case.cooldown - tol, count), function()
				f.env.fire("UseAbility", f.p1, case.action, V3(-1, 0, 0))
				f.env.fire("UseAbility", f.p1, case.action, V3(0, 0, 0)) -- invalid direction: refused, no effect
			end)
			local used = f.used[case.id] or 0
			T.ok(used <= math.floor((count * (case.cooldown - tol) + tol) / case.cooldown) + 1, `{case.id}: {used} uses`)
			T.ok(used < count + 1, `{case.id}: the old tolerance accepted all of them`)

			-- Then a legitimate client at exactly the cooldown, invalid requests mixed in: every use lands.
			f.env.advance(case.cooldown + 1)
			pace(f, repeated(case.cooldown, 5), function()
				f.env.fire("UseAbility", f.p1, case.action, V3(0 / 0, 0, 0)) -- invalid: refused before the cooldown
				f.env.fire("UseAbility", f.p1, case.action, V3(-1, 0, 0))
			end)
			T.eq((f.used[case.id] or 0) - used, 6, `{case.id}: legitimate uses refused`)
			f.env.advance(case.cooldown + 1)
		end
	end)
end
