-- Guard of the uniform raw boss damage rule (Phase 4 contract 5.1): defence only
-- reduces the damage its owner takes; it never raises the boss's damage.
return function(T)
	local function arena()
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
		env.boot({ ai = false })
		local p1, p2 = env.addPlayer(1), env.addPlayer(2)
		assert(env.summon(p1).ok)
		env.pressGate(p2)
		local boss = env.arenaBoss(p1)
		assert(boss and env.arenaBoss(p2), "both players fight the boss")
		return env, p1, p2, boss, env.server("PlayerStatsService"), env.server("EncounterScaling")
	end

	local function tick(env)
		env.advance(env.GameConfig.Arena.TickInterval + 0.1)
	end

	T.test("defensive stats of a participant never change the boss's damage", function()
		local env, _, p2, boss, Stats, Scaling = arena()
		tick(env)
		local damage = boss:GetDamage()
		local _, damageMult = Scaling.compute(Scaling.getPlayerPower(p2) + 1)

		Stats.setSource(p2, "DefenseGuard", {
			{ stat = "DamageReduction", kind = "flat", value = 0.5 },
			{ stat = "MaxHealth", kind = "percent", value = 3 },
		})
		tick(env)
		T.eq(boss:GetDamage(), damage, "damage reduction and health raised the boss's damage")
		T.eq(select(2, Scaling.compute(Scaling.getPlayerPower(p2) + 1)), damageMult, "damageMult reads a defensive stat")

		-- Not a vacuous guard: offence does scale the boss.
		Stats.setSource(p2, "DefenseGuard", { { stat = "Damage", kind = "flat", value = 1 } })
		tick(env)
		T.ok(boss:GetDamage() > damage, "offence no longer scales the boss")
	end)

	T.test("survival may reach the boss's health only, never its damage", function()
		-- compute() derives health and damage from the same power. Before survival
		-- counts in it, the damage side must be split from it (contract 5.1).
		local env = T.env()
		T.eq(env.GameConfig.Arena.Scaling.Power.SurvivalWeight, 0, "survival would raise the boss's damage")
	end)
end
