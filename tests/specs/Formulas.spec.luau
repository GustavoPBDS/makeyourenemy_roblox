-- Pure logic: geometry, boss recipe validation and encounter scaling.
return function(T)
	local V3 = T.Vector3.new

	T.test("Geometry.segmentDistanceXZ ignores height and clamps to the segment", function()
		local Geometry = T.env().shared("Geometry")
		local a, b = V3(0, 0, 0), V3(10, 0, 0)
		T.near(Geometry.segmentDistanceXZ(V3(5, 50, 3), a, b), 3, 1e-4, "beside the middle, height ignored")
		T.near(Geometry.segmentDistanceXZ(V3(-4, 0, 3), a, b), 5, 1e-4, "before the start")
		T.near(Geometry.segmentDistanceXZ(V3(13, 0, 4), a, b), 5, 1e-4, "past the end")
		T.near(Geometry.segmentDistanceXZ(V3(3, 0, 4), a, a), 5, 1e-4, "zero-length segment is a point")
	end)

	T.test("BossBuilder: stats are base + items, times the family multipliers", function()
		local env = T.env()
		local Builder, Items, Families = env.server("BossBuilder"), env.shared("Config.Items"), env.shared("Config.BodyFamilies")
		local rules, family = env.GameConfig.Boss, Families.HumanoidAgile
		local config, reason = Builder.buildConfig("HumanoidAgile", { "EmberCore", "StoneFist" })
		T.no(reason)
		local a, b = Items.EmberCore, Items.StoneFist
		T.eq(config.maxHealth, math.floor((rules.BaseHealth + a.health + b.health) * family.healthMult), "maxHealth")
		T.eq(config.damage, math.floor((rules.BaseDamage + a.damage + b.damage) * family.damageMult), "damage")
		T.eq(config.speed, math.max(1, math.floor((rules.BaseSpeed + a.speed + b.speed) * family.speedMult)), "speed")
		T.eq(config.itemIds, { "EmberCore", "StoneFist" })
		T.eq(config.abilityIds, { a.abilityId, b.abilityId })
	end)

	T.test("BossBuilder: element is the most frequent, ties keep the first item's", function()
		local Builder = T.env().server("BossBuilder")
		T.eq(Builder.buildConfig("HumanoidAgile", { "TideOrb", "EmberCore", "MagmaHeart" }).element, "Fire", "two Fire items win")
		T.eq(Builder.buildConfig("HumanoidAgile", { "TideOrb", "EmberCore" }).element, "Water", "tie keeps the first")
	end)

	T.test("BossBuilder: rejects every malformed recipe with a reason code", function()
		local env = T.env()
		local Builder = env.server("BossBuilder")
		local cases = {
			{ nil, { "EmberCore" }, "InvalidFamily" },
			{ 42, { "EmberCore" }, "InvalidFamily" },
			{ {}, { "EmberCore" }, "InvalidFamily" },
			{ "NoSuchFamily", { "EmberCore" }, "InvalidFamily" },
			{ "HumanoidAgile", nil, "InvalidItems" },
			{ "HumanoidAgile", "EmberCore", "InvalidItems" },
			{ "HumanoidAgile", {}, "InvalidItemCount" },
			{ "HumanoidAgile", { "EmberCore", "TideOrb", "GaleFeather", "StoneFist" }, "InvalidItemCount" },
			{ "HumanoidAgile", { "NoSuchItem" }, "UnknownItem" },
			{ "HumanoidAgile", { 7 }, "UnknownItem" },
			{ "HumanoidAgile", { {} }, "UnknownItem" },
			{ "HumanoidAgile", { "EmberCore", "EmberCore" }, "DuplicateItem" },
		}
		for index, case in cases do
			local config, reason = Builder.buildConfig(case[1], case[2])
			T.no(config, `case {index} must not build`)
			T.eq(reason, case[3], `case {index}`)
		end
		env.shared("Config.BodyFamilies").HumanoidAgile.unlocked = false
		local _, reason = Builder.buildConfig("HumanoidAgile", { "EmberCore" })
		T.eq(reason, "FamilyLocked")
	end)

	T.test("EncounterScaling: one starter player is the baseline", function()
		local env = T.env()
		local Scaling = env.server("EncounterScaling")
		T.near(Scaling.getPlayerPower(nil), 1, 1e-9, "starter kit power")
		local health, damage = Scaling.compute(1)
		T.eq({ health, damage }, { 1, 1 })
		health, damage = Scaling.compute(0.3) -- a lone idle player never weakens the boss
		T.eq({ health, damage }, { 1, 1 })
	end)

	T.test("EncounterScaling: follows the documented formula, grows monotonically and is capped", function()
		local env = T.env()
		local Scaling, rules = env.server("EncounterScaling"), env.GameConfig.Arena.Scaling
		local health, damage = Scaling.compute(3)
		T.near(health, 1 + rules.HealthPerPower * 2 ^ rules.HealthExponent, 1e-9, "health at power 3")
		T.near(damage, 1 + rules.DamagePerPower * 2 ^ rules.DamageExponent, 1e-9, "damage at power 3")
		local lastHealth, lastDamage = 1, 1
		for power = 1, 60 do
			health, damage = Scaling.compute(power)
			T.ok(health >= lastHealth and damage >= lastDamage, `not monotonic at power {power}`)
			T.ok(health <= rules.MaxHealthMult and damage <= rules.MaxDamageMult, `cap exceeded at power {power}`)
			lastHealth, lastDamage = health, damage
		end
		T.eq({ Scaling.compute(1e6) }, { rules.MaxHealthMult, rules.MaxDamageMult }, "caps are reached")
	end)
end
