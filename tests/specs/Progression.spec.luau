-- Player Progression V1: the seven stats and how modifiers compose, combat
-- formulas, level / XP, XP from bosses, the ability collection (its substats and
-- milestones in detail: Substats.spec), persistence, and the player power fed to
-- boss scaling. Abilities named Test* are test data built from Energy Blast.
return function(T)
	local V3 = T.Vector3.new
	local EPSILON = 1e-9

	local function formulas()
		local env = T.env()
		return env.server("Progression.StatFormulas"), env.shared("Config.PlayerStats"), env
	end

	-- Real server with `count` players and their profiles loaded.
	local function game(count: number, prepare: ((env: any) -> ())?)
		local env = T.env()
		if prepare then
			prepare(env)
		end
		env.boot({ ai = false })
		local players = {}
		for userId = 1, count do
			players[userId] = env.addPlayer(userId)
		end
		return {
			env = env,
			p = players,
			Stats = env.server("PlayerStatsService"),
			Progression = env.server("ProgressionService"),
			Skills = env.server("SkillService"),
			Combat = env.server("CombatService"),
			Data = env.server("PlayerDataService"),
			LevelMath = env.server("Progression.LevelMath"),
			config = env.shared("Config.Progression"),
			base = env.shared("Config.PlayerStats").Base,
		}
	end

	-- XP that takes a level 1 player exactly to `level`.
	local function xpToReach(g, level: number): number
		local total = 0
		for current = 1, level - 1 do
			total += g.LevelMath.xpToNext(current)
		end
		return total
	end

	-- A collectible test ability of `rarity` (it gets substats), added to this env's config.
	local function addAbility(env, id: string, rarity: string)
		local abilities = env.shared("Config.Abilities")
		abilities[id] = table.clone(abilities.EnergyBlast)
		abilities[id].provisional = nil -- behaves like a real, collectible skill
		abilities[id].rarity = rarity
	end

	-- env.random.force = 0 makes a Common roll MaxHealth at 95%: +4.75% active,
	-- +0.95% passive, 0 otherwise (Config/Substats; rules in Substats.spec).
	local LOW_COMMON_PASSIVE = 100 * (1 + 0.05 * 0.95 * 0.2)

	local function defeatBoss(g, summoner, dealers: { any })
		assert(g.env.summon(summoner).ok)
		for _, entry in dealers do
			local player, fraction = entry[1], entry[2]
			if player ~= summoner then
				g.env.pressGate(player)
			end
			local boss = g.env.arenaBoss(player)
			boss:TakeDamage(boss.humanoid.MaxHealth * fraction, player)
		end
		g.env.advance(g.env.GameConfig.Arena.CleanupDelay + g.env.GameConfig.Arena.ActionCooldown + 1)
	end

	---------------------------------------------------------------- stats: composition
	T.test("with no modifiers the seven stats are the configured base", function()
		local Formulas, config = formulas()
		local stats, rejected = Formulas.compute({})
		T.eq(#config.Order, 7)
		for _, stat in config.Order do
			T.eq(stats[stat], config.Base[stat], stat)
		end
		T.eq(rejected, {})
		T.eq({ stats.MaxHealth, stats.HealthRegen, stats.Damage, stats.DamageReduction, stats.Speed, stats.CritChance, stats.CritDamage }, { 100, 0.0001, 0, 0, 16, 0.05, 1 }, "values agreed for V1")
	end)

	T.test("modifiers compose as (base + flat) * (1 + percent) * multiplier, across sources", function()
		local Formulas = formulas()
		local stats = Formulas.compute({
			AbilityA = { { stat = "MaxHealth", kind = "percent", value = 0.10 } },
			AbilityB = { { stat = "MaxHealth", kind = "percent", value = 0.05 }, { stat = "CritChance", kind = "flat", value = 0.02 } },
		})
		T.near(stats.MaxHealth, 115, EPSILON, "+10% and +5% of 100")
		T.near(stats.CritChance, 0.07, EPSILON, "5% + 2 percentage points")

		stats = Formulas.compute({
			Mixed = {
				{ stat = "MaxHealth", kind = "flat", value = 20 },
				{ stat = "MaxHealth", kind = "percent", value = 0.5 },
				{ stat = "MaxHealth", kind = "multiplier", value = 2 },
				{ stat = "Damage", kind = "flat", value = 0.05 },
				{ stat = "Damage", kind = "flat", value = 0.10 },
				{ stat = "Speed", kind = "percent", value = 0.25 },
				{ stat = "CritDamage", kind = "flat", value = 0.5 },
			},
		})
		T.near(stats.MaxHealth, (100 + 20) * 1.5 * 2, EPSILON)
		T.near(stats.Damage, 0.15, EPSILON, "+5% and +10% Damage add up")
		T.near(stats.Speed, 20, EPSILON)
		T.near(stats.CritDamage, 1.5, EPSILON)
	end)

	T.test("stats are clamped to their limits", function()
		local Formulas, config = formulas()
		local function one(stat: string, kind: string, value: number)
			return Formulas.compute({ Test = { { stat = stat, kind = kind, value = value } } })[stat]
		end
		T.eq(one("DamageReduction", "flat", 5), 0.75, "damage reduction caps at 75%")
		T.eq(one("HealthRegen", "flat", 1), 0.05, "regeneration caps at 5% per second")
		T.eq(one("Speed", "percent", 10), 32, "speed caps at 32")
		T.eq(one("CritChance", "flat", 3), 1)
		T.eq(one("CritChance", "flat", -3), 0)
		T.eq(one("MaxHealth", "flat", -1e6), config.Limits.MaxHealth.min, "health stays positive")
		T.eq(one("MaxHealth", "multiplier", 0), config.Limits.MaxHealth.min)
		T.ok(one("Damage", "flat", -50) > -1, "damage dealt never reaches zero or below")
		T.eq(one("CritDamage", "flat", -50), 0)
	end)

	T.test("invalid modifiers are ignored and reported, never applied", function()
		local Formulas, config = formulas()
		local stats, rejected = Formulas.compute({
			Broken = {
				{ stat = "Luck", kind = "flat", value = 1 },
				{ stat = "CritChance", kind = "percent", value = 0.5 }, -- crit bonuses are points, not percent
				{ stat = "Damage", kind = "percent", value = 0.5 },
				{ stat = "MaxHealth", kind = "flat", value = 0 / 0 },
				{ stat = "MaxHealth", kind = "flat", value = math.huge },
				{ stat = "MaxHealth", kind = "multiplier", value = -2 },
				{ stat = "Speed", kind = "bonus", value = 1 },
				{ stat = "Speed", kind = "flat", value = "4" },
				"not a modifier",
			},
		})
		T.eq(#rejected, 9)
		for _, stat in config.Order do
			T.eq(stats[stat], config.Base[stat], stat .. " untouched")
		end
	end)

	---------------------------------------------------------------- combat formulas
	T.test("damage dealt: normal = base * (1 + Damage); critical = normal * (1 + CritDamage)", function()
		local Formulas = formulas()
		local function stats(damage: number, critDamage: number)
			return Formulas.compute({ T = { { stat = "Damage", kind = "flat", value = damage }, { stat = "CritDamage", kind = "flat", value = critDamage - 1 } } })
		end
		local HIT, MISS = 0, 0.99 -- crit roll below / above the 5% chance
		T.eq({ Formulas.outgoingDamage(10, stats(0, 1), MISS) }, { 10, false })
		T.eq({ Formulas.outgoingDamage(10, stats(0, 1), HIT) }, { 20, true }, "100% Crit Damage = 2.0x")
		T.eq({ Formulas.outgoingDamage(10, stats(0, 1.5), HIT) }, { 25, true }, "150% Crit Damage = 2.5x")
		T.eq({ Formulas.outgoingDamage(10, stats(0, 2), HIT) }, { 30, true }, "200% Crit Damage = 3.0x")
		T.near((Formulas.outgoingDamage(10, stats(0.5, 1), MISS)), 15, EPSILON, "+50% Damage")
		T.near((Formulas.outgoingDamage(10, stats(0.5, 1.5), HIT)), 37.5, EPSILON, "bonus and critical multiply")

		local base = Formulas.compute({})
		T.eq({ Formulas.outgoingDamage(10, base, 0.049) }, { 20, true }, "roll just under the 5% chance")
		T.eq({ Formulas.outgoingDamage(10, base, 0.05) }, { 10, false }, "roll at the chance is not a critical")
		T.eq({ Formulas.outgoingDamage(10, base, HIT, { canCrit = false }) }, { 10, false }, "ability exception: never critical")
		T.eq((Formulas.outgoingDamage(10, stats(0.5, 1), MISS, { ignoreDamageBonus = true })), 10, "ability exception: no Damage bonus")
		for _, bad in { 0, -5, 0 / 0, math.huge, "10" } do
			T.eq((Formulas.outgoingDamage(bad, base, HIT)), 0, `invalid base damage {tostring(bad)}`)
		end
		T.near(Formulas.expectedDamageMultiplier(base), 1.05, EPSILON, "5% chance of double damage = +5% on average")
	end)

	T.test("damage taken: amount * (1 - DamageReduction)", function()
		local Formulas = formulas()
		local half = Formulas.compute({ T = { { stat = "DamageReduction", kind = "flat", value = 0.5 } } })
		local capped = Formulas.compute({ T = { { stat = "DamageReduction", kind = "flat", value = 0.99 } } })
		T.eq(Formulas.incomingDamage(40, Formulas.compute({})), 40)
		T.eq(Formulas.incomingDamage(40, half), 20)
		T.eq(Formulas.incomingDamage(40, capped), 10, "never below 25% of the hit")
		T.eq(Formulas.incomingDamage(-40, half), 0)
		T.eq(Formulas.incomingDamage(0 / 0, half), 0)
	end)

	---------------------------------------------------------------- stats: service
	T.test("a source replaces itself: applying the same bonus again never stacks", function()
		local g = game(1)
		local player = g.p[1]
		local notified = 0
		g.Stats.onChanged(function()
			notified += 1
		end)
		local bonus = { { stat = "MaxHealth", kind = "percent", value = 0.10 } }
		for _ = 1, 5 do
			g.Stats.setSource(player, "Relic", bonus)
		end
		T.near(g.Stats.get(player).MaxHealth, 110, EPSILON)
		T.eq(notified, 1, "recomputed stats are announced only when they change")
		g.Stats.setSource(player, "Buff", { { stat = "MaxHealth", kind = "percent", value = 0.05 } })
		T.near(g.Stats.get(player).MaxHealth, 115, EPSILON, "different sources add up")
		g.Stats.clearSource(player, "Relic")
		T.near(g.Stats.get(player).MaxHealth, 105, EPSILON)
		T.eq(g.Stats.get(g.p[2]), g.Stats.get(nil), "unknown players have base stats")
		T.raises(function()
			g.Stats.get(player).MaxHealth = 9999
		end, "the stats table is read-only")
	end)

	T.test("Max HP and Speed reach the character; a Max HP change keeps the health percentage", function()
		local g = game(1)
		local player = g.p[1]
		local humanoid = g.env.humanoid(player)
		T.eq({ humanoid.MaxHealth, humanoid.Health, humanoid.WalkSpeed }, { 100, 100, 16 })
		T.eq(player:GetAttribute("StatMaxHealth"), 100)
		T.eq(player:GetAttribute("StatCritChance"), 0.05)

		humanoid.Health = 40
		g.Stats.setSource(player, "A", { { stat = "MaxHealth", kind = "percent", value = 0.5 }, { stat = "Speed", kind = "flat", value = 4 } })
		T.eq(humanoid.MaxHealth, 150)
		T.near(humanoid.Health, 60, EPSILON, "40% before, 40% after: no free heal")
		T.eq(humanoid.WalkSpeed, 20)
		T.eq(player:GetAttribute("StatMaxHealth"), 150)

		for _ = 1, 10 do -- reapplying is not a way to heal
			g.Stats.setSource(player, "A", { { stat = "MaxHealth", kind = "percent", value = 0.5 }, { stat = "Speed", kind = "flat", value = 4 } })
			g.Stats.clearSource(player, "Missing")
		end
		T.near(humanoid.Health, 60, EPSILON)
		g.Stats.clearSource(player, "A")
		T.eq(humanoid.MaxHealth, 100)
		T.near(humanoid.Health, 40, EPSILON)

		g.Stats.setSource(player, "A", { { stat = "MaxHealth", kind = "flat", value = 30 } })
		g.env.respawn(player)
		local fresh = g.env.humanoid(player)
		T.eq({ fresh.MaxHealth, fresh.Health }, { 130, 130 }, "a new character starts full, with the current stats")
	end)

	T.test("regeneration: fractional, capped at Max HP, never for the dead, default Roblox script removed", function()
		local g = game(2)
		local player, other = g.p[1], g.p[2]
		local humanoid = g.env.humanoid(player)
		humanoid.Health = 50
		g.env.advance(100)
		T.near(humanoid.Health, 50 + 100 * 0.0001 * 100, 1e-6, "0.01% of Max HP per second adds up instead of rounding to zero")

		g.Stats.setSource(player, "Regen", { { stat = "HealthRegen", kind = "flat", value = 0.02 } })
		humanoid.Health = 99
		g.env.advance(5)
		T.eq(humanoid.Health, 100, "never above Max HP")

		g.env.kill(other)
		g.env.advance(30)
		T.eq(g.env.humanoid(other).Health, 0, "the dead do not regenerate")

		local default = g.env.world.Instance.new("Script")
		default.Name = "Health"
		default.Parent = g.env.respawn(other)
		g.env.advance(1)
		T.no(g.env.find("Workspace"):FindFirstChild("Player2"):FindFirstChild("Health"), "Roblox's regeneration script is removed from the character")
	end)

	---------------------------------------------------------------- combat integration
	T.test("attacks use the attacker's stats once: bonus, critical, ability exceptions", function()
		local g = game(1)
		local player = g.p[1]
		local env = g.env
		assert(env.summon(player, { "StoneFist" }).ok) -- the boss with the most health
		env.nextToBoss(player)
		local humanoid = env.bossModels()[1].Humanoid
		local combat, dashDef = env.GameConfig.Combat, env.GameConfig.Combat.Dash
		-- Health removed by one action. The arena rescales the boss when the player's
		-- power changes, so stats are changed with settle() before measuring.
		local function hit(action: () -> (), travel: number?): number
			local before = humanoid.Health
			action()
			env.advance(travel or 0)
			local removed = before - humanoid.Health
			env.advance(1.5) -- past the basic attack cooldown
			return removed
		end
		local function settle(sourceId: string, modifiers: { any })
			g.Stats.setSource(player, sourceId, modifiers)
			env.advance(env.GameConfig.Arena.TickInterval + 0.1)
		end
		local function basic()
			env.fire("BasicAttack", player)
		end
		local function dash()
			env.fire("UseAbility", player, "Dash", V3(-1, 0, 0))
		end

		env.random.force = 0.99 -- no criticals
		T.eq(hit(basic), combat.BasicDamage)
		settle("Bonus", { { stat = "Damage", kind = "flat", value = 0.5 } })
		T.near(hit(basic), combat.BasicDamage * 1.5, EPSILON, "+50% Damage on the basic attack")

		env.random.force = 0 -- every roll is a critical
		T.near(hit(basic), combat.BasicDamage * 1.5 * 2, EPSILON, "critical = normal * (1 + 100%)")
		local fx = env.sent("CombatFx", player, "BossHit")
		T.eq(fx[#fx][4], true, "the client is told it was a critical")
		settle("Crit", { { stat = "CritDamage", kind = "flat", value = 0.5 } })
		T.near(hit(basic), combat.BasicDamage * 1.5 * 2.5, EPSILON, "150% Crit Damage = 2.5x")

		local travel = dashDef.duration + 0.05
		T.near(hit(dash, travel), dashDef.damage * 1.5 * 2.5, EPSILON, "abilities get the same bonus and criticals")

		dashDef.canCrit = false
		dashDef.ignoreDamageBonus = true
		env.advance(dashDef.cooldown)
		T.near(hit(dash, travel), dashDef.damage, EPSILON, "exceptions declared by the ability are respected")
	end)

	T.test("Damage Reduction lowers what the player takes, up to its cap", function()
		local g = game(1)
		local player = g.p[1]
		local humanoid = g.env.humanoid(player)
		g.Combat.damagePlayer(player, 40)
		T.eq(humanoid.Health, 60)
		g.Stats.setSource(player, "Armor", { { stat = "DamageReduction", kind = "flat", value = 0.25 } })
		humanoid.Health = 100
		g.Combat.damagePlayer(player, 40)
		T.near(humanoid.Health, 70, EPSILON)
		g.Stats.setSource(player, "Armor", { { stat = "DamageReduction", kind = "flat", value = 5 } })
		humanoid.Health = 100
		g.Combat.damagePlayer(player, 40)
		T.near(humanoid.Health, 90, EPSILON, "capped at 75%")
	end)

	---------------------------------------------------------------- level and XP
	T.test("a new player is level 1 in Early Game, and the level gives no stats", function()
		local g = game(1)
		local player = g.p[1]
		T.eq({ g.Progression.getLevel(player), g.Progression.getXp(player), g.Progression.getStage(player) }, { 1, 0, "Early" })
		T.eq(g.Progression.getXpToNext(player), g.LevelMath.xpToNext(1))
		T.eq({ player:GetAttribute("Level"), player:GetAttribute("Xp"), player:GetAttribute("XpNeeded"), player:GetAttribute("Stage") }, { 1, 0, g.LevelMath.xpToNext(1), "Early Game" })

		g.Progression.grantXp(player, xpToReach(g, 70))
		T.eq(g.Progression.getLevel(player), 70)
		T.eq(g.Stats.get(player), g.Stats.get(nil), "level 70 has exactly the base stats")
	end)

	-- Regression: a level 1 player was shown "MAX" with a full bar while the
	-- profile was loading, because missing attributes were read as "no XP needed".
	T.test("the level display shows loading until the profile is loaded, and MAX only at the maximum level", function()
		local env = T.env()
		env.boot({ ai = false })
		local View = env.shared("ProgressionView")
		local Progression = env.server("ProgressionService")
		local function view(player)
			return View.describe(player:GetAttribute("Level"), player:GetAttribute("Xp"), player:GetAttribute("XpNeeded"), player:GetAttribute("Stage"))
		end

		env.dataStore().latency = 3 -- a slow load
		local player = env.addPlayer(1)
		T.no(env.server("PlayerDataService").isReady(player), "still loading")
		T.eq(player:GetAttribute("Level"), nil, "nothing is published before the load")
		local loading = view(player)
		T.eq({ loading.loaded, loading.label, loading.fill }, { false, "", 0 }, "loading: no MAX, empty bar")
		T.ok(not string.find(loading.title, "Lv"), "no level while loading")

		env.advance(30)
		local first = env.server("Progression.LevelMath").xpToNext(1)
		local fresh = view(player)
		T.eq({ fresh.loaded, fresh.title, fresh.label, fresh.fill }, { true, "Lv 1  ·  Early Game", `0 / {first} XP`, 0 })

		Progression.grantXp(player, 25)
		local some = view(player)
		T.eq({ some.label, some.fill }, { `25 / {first} XP`, 25 / first }, "updated after gaining XP")

		local maxLevel = env.shared("Config.Progression").MaxLevel
		Progression.grantXp(player, 10 ^ 9)
		T.eq(player:GetAttribute("Level"), maxLevel)
		local top = view(player)
		T.eq({ top.loaded, top.label, top.fill }, { true, "MAX", 1 })

		-- Partial or broken values are never the maximum level.
		for _, case in { { nil, nil, nil, nil }, { 1, nil, nil, nil }, { 1, 0, nil, "Early Game" }, { 1, 0, 100, nil }, { 1, 0, 0, "Early Game" }, { maxLevel - 1, 0, 0, "Endgame" }, { "1", 0, 100, "Early Game" }, { 1, 0 / 0, 100, "Early Game" } } do
			local broken = View.describe(case[1], case[2], case[3], case[4])
			T.eq({ broken.loaded, broken.label, broken.fill }, { false, "", 0 })
		end
	end)

	-- Regression: with a remote missing from the place (rojo serve not restarted
	-- after one was added) the entry script stopped before starting the services,
	-- so no player ever got progression or stats and the display stayed loading.
	T.test("a missing remote does not stop player data, stats and progression from starting", function()
		local env = T.env()
		env.find("ReplicatedStorage.Remotes.EquipSkill"):Destroy()
		pcall(env.boot, { ai = false })
		env.takeErrors() -- the entry script is expected to raise at the missing remote
		local player = env.addPlayer(1)
		env.advance(5)
		T.eq({ player:GetAttribute("Level"), player:GetAttribute("XpNeeded"), player:GetAttribute("Stage") }, { 1, env.server("Progression.LevelMath").xpToNext(1), "Early Game" })
		T.eq(player:GetAttribute("StatMaxHealth"), 100)
		env.takeErrors()
	end)

	T.test("XP carries over; one grant can give several levels", function()
		local g = game(1)
		local player = g.p[1]
		local first = g.LevelMath.xpToNext(1)
		local result = g.Progression.grantXp(player, first - 1)
		T.eq({ result.level, result.levelsGained, g.Progression.getXp(player) }, { 1, 0, first - 1 })
		T.eq(g.Progression.getXpToNext(player), 1)

		result = g.Progression.grantXp(player, 1 + 30)
		T.eq({ result.level, result.levelsGained, g.Progression.getXp(player) }, { 2, 1, 30 }, "the excess is kept")

		local big = (g.LevelMath.xpToNext(2) - 30) + g.LevelMath.xpToNext(3) + g.LevelMath.xpToNext(4) + 7
		result = g.Progression.grantXp(player, big)
		T.eq({ result.level, result.levelsGained, g.Progression.getXp(player) }, { 5, 3, 7 }, "three levels from one reward")
		T.eq({ player:GetAttribute("Level"), player:GetAttribute("Xp"), player:GetAttribute("XpNeeded") }, { 5, 7, g.LevelMath.xpToNext(5) })
	end)

	T.test("invalid XP is refused and changes nothing", function()
		local g = game(1)
		local player = g.p[1]
		for _, bad in { 0, -100, 0.5, 0 / 0, math.huge, -math.huge, "100", {}, true } do
			T.no(g.Progression.grantXp(player, bad), `grantXp({tostring(bad)})`)
		end
		T.eq({ g.Progression.getLevel(player), g.Progression.getXp(player) }, { 1, 0 })
		T.eq(g.Progression.grantXp(player, 10.9).xp, 10, "whole XP only")
	end)

	T.test("level 100 is the end: XP stops, nothing overflows", function()
		local g = game(1)
		local player = g.p[1]
		local result = g.Progression.grantXp(player, xpToReach(g, 100) + 123456)
		T.eq({ result.level, g.Progression.getXp(player), g.Progression.getXpToNext(player) }, { 100, 0, 0 })
		T.eq({ player:GetAttribute("Level"), player:GetAttribute("XpNeeded"), player:GetAttribute("Stage") }, { 100, 0, "Endgame" })
		result = g.Progression.grantXp(player, 5000)
		T.eq({ result.level, result.levelsGained, result.xp }, { 100, 0, 0 }, "consistent answer at the cap")
		T.eq({ g.Progression.getLevel(player), g.Progression.getXp(player) }, { 100, 0 })
		T.eq(g.config.MaxLevel, 100)
		T.eq({ g.LevelMath.add(99, 0, 1e9) }, { 100, 0, 1 }, "reaching the cap discards the excess")
		g.env.removePlayer(player)
		T.eq(g.env.dataStore().data.u_1.progression, { level = 100, xp = 0 })
	end)

	T.test("stages change at levels 30 and 60, and level changes are announced", function()
		local g = game(1)
		local player = g.p[1]
		local events = {}
		g.Progression.onLevelChanged(function(who, old, new, stageChanged)
			table.insert(events, { who.UserId, old, new, stageChanged })
		end)
		g.Progression.grantXp(player, xpToReach(g, 29))
		T.eq(g.Progression.getStage(player), "Early")
		T.eq(g.Progression.meetsLevel(player, 30), false)
		local result = g.Progression.grantXp(player, g.LevelMath.xpToNext(29))
		T.eq({ result.level, result.stage, result.stageChanged }, { 30, "Mid", true })
		T.eq(g.Progression.meetsLevel(player, 30), true)
		T.eq(player:GetAttribute("Stage"), "Mid Game")

		g.Progression.grantXp(player, xpToReach(g, 59) - xpToReach(g, 30))
		T.eq(g.Progression.getStage(player), "Mid")
		result = g.Progression.grantXp(player, g.LevelMath.xpToNext(59))
		T.eq({ result.level, result.stage, result.stageChanged }, { 60, "End", true })
		T.eq(events, { { 1, 1, 29, false }, { 1, 29, 30, true }, { 1, 30, 59, false }, { 1, 59, 60, true } })
		T.eq(g.Progression.meetsLevel(g.env.world.Instance.new("Player"), 1), false, "no profile, no requirement met")
	end)

	---------------------------------------------------------------- XP from bosses
	T.test("defeating a boss gives XP once to everyone with at least 5%, and to nobody else", function()
		local g = game(4, function(env)
			env.shared("Config.PlayerStats").Base.CritChance = 0
		end)
		local expected = g.env.server("RewardConfig").Xp.Base
		local minShare = g.env.GameConfig.Arena.RewardMinShare
		defeatBoss(g, g.p[1], { { g.p[2], minShare - 0.01 }, { g.p[3], minShare }, { g.p[1], 1 } })
		T.eq(g.Progression.getXp(g.p[1]), expected)
		T.eq(g.Progression.getXp(g.p[3]), expected, "exactly 5%")
		T.eq(g.Progression.getXp(g.p[2]), 0, "below 5%")
		T.eq(g.Progression.getXp(g.p[4]), 0, "did not fight")
		local reward = g.env.sent("Reward", g.p[1])[1][1]
		T.eq({ reward.xp, reward.level, reward.levelsGained }, { expected, 1, 0 }, "the client is told")

		g.env.advance(120) -- nothing grants again later
		T.eq(g.Progression.getXp(g.p[1]), expected)
		local boss = { config = assert(g.env.server("BossBuilder").buildConfig("HumanoidAgile", { "TideOrb" })) }
		local Reward = g.env.server("RewardService")
		Reward.grantBossDefeat(g.p[4], boss)
		Reward.grantBossDefeat(g.p[4], boss)
		T.eq(g.Progression.getXp(g.p[4]), expected, "the same boss never pays XP twice")
	end)

	T.test("no XP for a lost or abandoned encounter", function()
		local g = game(1)
		local player, rules = g.p[1], g.env.GameConfig.Arena
		assert(g.env.summon(player).ok)
		local boss = g.env.arenaBoss(player)
		boss:TakeDamage(boss.humanoid.MaxHealth * 0.9, player)
		g.env.kill(player) -- group defeat
		g.env.advance(rules.WipeCheckDelay + rules.CleanupDelay + 2)
		g.env.respawn(player)
		T.eq(g.Progression.getXp(player), 0)

		g.env.advance(rules.ActionCooldown)
		assert(g.env.summon(player).ok)
		boss = g.env.arenaBoss(player)
		boss:TakeDamage(boss.humanoid.MaxHealth * 0.9, player)
		g.env.fire("ArenaAction", player, "ReturnToHub") -- arena left empty
		g.env.advance(rules.EmptyTimeout + rules.CleanupDelay + 5)
		T.eq(g.Progression.getXp(player), 0)
		T.eq(#g.env.sent("Reward", player), 0)
	end)

	T.test("boss XP follows RewardConfig, with room for category and modifier multipliers", function()
		local g = game(1, function(env)
			env.shared("Config.Daily").DevPool = {} -- only boss XP here (no provisional daily missions)
		end)
		local player = g.p[1]
		local rules = g.env.server("RewardConfig").Xp
		local Reward, Builder = g.env.server("RewardService"), g.env.server("BossBuilder")
		rules.CategoryMult.Enhanced = 3 -- test data: no such category exists in the game yet
		local boss = { config = assert(Builder.buildConfig("HumanoidAgile", { "TideOrb" })) }
		boss.config.category, boss.config.xpMultiplier = "Enhanced", 1.5
		Reward.grantBossDefeat(player, boss)
		local total = xpToReach(g, g.Progression.getLevel(player)) + g.Progression.getXp(player)
		T.eq(total, math.floor(rules.Base * 3 * 1.5))
	end)

	---------------------------------------------------------------- collection: substats
	T.test("unlocking an ability draws its substats once, whoever asks again", function()
		local g = game(2, function(env)
			addAbility(env, "TestGuard", "Common")
			addAbility(env, "TestFocus", "Common")
		end)
		local player, other = g.p[1], g.p[2]
		T.eq(g.Progression.hasAbility(player, "TestGuard"), false)
		g.env.random.force = 0
		T.eq(g.Progression.unlockAbility(player, "TestGuard", "SkillQuest"), true)
		T.eq(g.Progression.hasAbility(player, "TestGuard"), true)
		T.eq(g.Stats.get(player), g.Stats.get(nil), "owned without a role: 0%")
		T.eq(g.Skills.setPassive(player, 1, "TestGuard"), true)
		T.near(g.Stats.get(player).MaxHealth, LOW_COMMON_PASSIVE, EPSILON)
		T.near(g.env.humanoid(player).MaxHealth, LOW_COMMON_PASSIVE, EPSILON, "applied to the character")

		for _ = 1, 5 do
			T.eq(g.Progression.unlockAbility(player, "TestGuard", "SkillQuest"), false, "already unlocked")
		end
		T.near(g.Stats.get(player).MaxHealth, LOW_COMMON_PASSIVE, EPSILON, "no second roll, no second bonus")

		T.eq(g.Progression.unlockAbility(player, "TestFocus", "SkillQuest"), true)
		g.env.random.force = nil
		T.eq(g.Skills.setPassive(player, 2, "TestFocus"), true)
		T.near(g.Stats.get(player).MaxHealth, 100 * (1 + 2 * 0.05 * 0.95 * 0.2), EPSILON, "two skills, one roll each")
		T.eq(g.Progression.getUnlockedAbilities(player), { "TestFocus", "TestGuard" })
		T.eq(g.Stats.get(other), g.Stats.get(nil), "another player's collection is untouched")

		for _, bad in { "NoSuchAbility", "", 5, {}, "EnergyBlast" } do -- unknown, malformed, or test content
			T.eq(g.Progression.unlockAbility(player, bad, "SkillQuest"), false, `unlockAbility({tostring(bad)})`)
		end
		T.eq(g.Progression.hasAbility(player, "EnergyBlast"), true, "the test skill is usable by everyone in development")
		T.eq(g.Progression.getUnlockedAbilities(player), { "TestFocus", "TestGuard" }, "and is never written to a collection")
	end)

	T.test("with only the starter skill nobody has a bonus, and Energy Blast never gives one", function()
		local g = game(1)
		T.eq(g.Stats.get(g.p[1]), g.Stats.get(nil))
		T.eq(g.Progression.hasAbility(g.p[1], "EnergyBlast"), true)
		T.eq(g.Progression.getRolledSkills(g.p[1]), {}, "no roll for the starter skill or Energy Blast")
		T.eq(g.Progression.getOwnedByRarity(g.p[1]), { Common = 1 }, "the starter Fireball counts for milestones")
	end)

	---------------------------------------------------------------- persistence
	T.test("level, XP, unlocked ids and rolls are saved; stats are derived again, never stored", function()
		local g = game(1, function(env)
			addAbility(env, "TestGuard", "Common")
		end)
		local player, store, settings = g.p[1], g.env.dataStore(), g.env.GameConfig.Data
		g.env.advance(settings.MinSaveInterval + 1)
		g.Progression.grantXp(player, 10) -- XP without a level: waits for the autosave
		g.env.advance(settings.PrioritySaveDelay + 2)
		T.eq(store.data.u_1.progression, {}, "plain XP does not ask for a save of its own")
		g.Progression.grantXp(player, xpToReach(g, 12) - 10 + 5)
		g.env.advance(settings.PrioritySaveDelay + 2)
		T.eq(store.data.u_1.progression, { level = 12, xp = 5 }, "a level gain is saved right away, not at the next autosave")
		g.env.advance(settings.MinSaveInterval + 1)
		g.env.random.force = 0
		g.Progression.unlockAbility(player, "TestGuard", "SkillQuest")
		g.env.random.force = nil
		g.Skills.setPassive(player, 1, "TestGuard")
		g.env.advance(settings.PrioritySaveDelay + 2)
		local stored = store.data.u_1
		T.eq(stored.abilities, { unlocked = { TestGuard = true }, rolls = { TestGuard = { v = 1, stats = { { stat = "MaxHealth", q = 9500 } } } }, passives = { p1 = "TestGuard" } })
		for _, section in { "progression", "abilities", "meta", "currencies" } do
			for key in stored[section] do
				T.no(string.find(string.lower(tostring(key)), "health") or string.find(string.lower(tostring(key)), "stat"), `derived value saved in {section}.{tostring(key)}`)
			end
		end

		g.env.removePlayer(player)
		local again = g.env.addPlayer(1)
		T.eq({ g.Progression.getLevel(again), g.Progression.getXp(again) }, { 12, 5 })
		T.eq(again:GetAttribute("Level"), 12)
		g.env.advance(0.1)
		T.near(g.Stats.get(again).MaxHealth, LOW_COMMON_PASSIVE, EPSILON, "the bonus comes back from the saved roll and passive")
		T.near(g.env.humanoid(again).MaxHealth, LOW_COMMON_PASSIVE, EPSILON)
		T.eq(g.Progression.unlockAbility(again, "TestGuard", "SkillQuest"), false, "still unlocked, still one bonus")
	end)

	T.test("XP earned while a slow save is in flight is not lost", function()
		local g = game(1)
		local player, store, settings = g.p[1], g.env.dataStore(), g.env.GameConfig.Data
		g.env.advance(settings.MinSaveInterval + 1)
		store.latency = 4
		g.Progression.grantXp(player, g.LevelMath.xpToNext(1)) -- level 2: priority save starts
		g.env.advance(settings.PrioritySaveDelay + 2)
		g.Progression.grantXp(player, 40)
		g.env.removePlayer(player)
		g.env.advance(30)
		T.eq(store.data.u_1.progression, { level = 2, xp = 40 })
	end)

	T.test("garbage in the saved progression is read as a valid level, and unknown ability ids are kept", function()
		local cases = {
			{ { level = 250, xp = 9 }, { 100, 0 } },
			{ { level = -3, xp = -50 }, { 1, 0 } },
			{ { level = "seven", xp = 0 / 0 }, { 1, 0 } },
			{ { level = 5.9, xp = 1e12 }, { 5, nil } },
			{ {}, { 1, 0 } },
		}
		for index, case in cases do
			local env = T.env()
			env.buildWorld()
			local document = env.server("Data.ProfileSchema").newDocument(1)
			document.progression = case[1]
			document.abilities = { unlocked = { RemovedAbility = true }, somethingElse = 1 }
			if index ~= 3 then -- NaN cannot be stored; that case is injected below
				env.dataStore().data.u_1 = document
			end
			env.startServer()
			local Progression = env.server("ProgressionService")
			local player = env.addPlayer(1)
			if index == 3 then
				env.server("PlayerDataService").update(player, "progression", function(section)
					section.level = "seven"
				end)
			end
			local level, xp = Progression.getLevel(player), Progression.getXp(player)
			T.eq(level, case[2][1], `case {index}: level`)
			T.ok(xp >= 0 and xp < math.max(1, env.server("Progression.LevelMath").xpToNext(level)), `case {index}: xp {xp}`)
			T.eq(env.server("PlayerStatsService").get(player), env.server("PlayerStatsService").get(nil), `case {index}: an unknown ability gives no bonus`)
			if index ~= 3 then
				env.removePlayer(player)
				T.eq(env.dataStore().data.u_1.abilities, { unlocked = { RemovedAbility = true }, somethingElse = 1 }, `case {index}: unknown data preserved`)
			end
			env.takeErrors()
		end
	end)

	T.test("a player whose profile is not loaded gets no XP and no unlocks", function()
		local g = game(0, function(env)
			addAbility(env, "TestGuard", "Common")
		end)
		g.env.dataStore().latency = 30
		local player = g.env.addPlayer(1)
		T.no(g.Progression.grantXp(player, 500))
		T.eq(g.Progression.unlockAbility(player, "TestGuard", "SkillQuest"), false)
		T.eq({ g.Progression.getLevel(player), g.Progression.getXp(player) }, { 1, 0 })
		g.env.advance(31)
		T.eq(g.Progression.grantXp(player, 500).xp, 500, "works once the profile exists")
	end)

	---------------------------------------------------------------- power for boss scaling
	T.test("player power: 1 for the base player, follows offense, ignores level", function()
		local g = game(2)
		local Scaling = g.env.server("EncounterScaling")
		local player, other = g.p[1], g.p[2]
		T.near(Scaling.getPlayerPower(player), 1, EPSILON)
		g.Progression.grantXp(player, xpToReach(g, 100))
		T.near(Scaling.getPlayerPower(player), 1, EPSILON, "level alone is not power")

		g.Stats.setSource(player, "T", { { stat = "Damage", kind = "flat", value = 0.5 } })
		T.near(Scaling.getPlayerPower(player), 1.5, EPSILON, "+50% Damage")
		g.Stats.setSource(player, "T", { { stat = "CritChance", kind = "flat", value = 0.45 }, { stat = "CritDamage", kind = "flat", value = 1 } })
		T.near(Scaling.getPlayerPower(player), (1 + 0.5 * 2) / (1 + 0.05 * 1), EPSILON, "expected critical damage: chance * extra damage")

		g.Stats.setSource(other, "T", { { stat = "MaxHealth", kind = "percent", value = 1 }, { stat = "DamageReduction", kind = "flat", value = 0.5 } })
		T.near(Scaling.getPlayerPower(other), 1, EPSILON, "survival does not count while SurvivalWeight is 0")
		g.env.GameConfig.Arena.Scaling.Power.SurvivalWeight = 1
		T.near(Scaling.getPlayerPower(other), 4, EPSILON, "twice the health, half the damage taken")
	end)

	T.test("the arena scales the boss by the real power of who is fighting", function()
		local g = game(2, function(env)
			env.shared("Config.PlayerStats").Base.CritChance = 0
		end)
		local Scaling = g.env.server("EncounterScaling")
		g.Stats.setSource(g.p[2], "T", { { stat = "Damage", kind = "flat", value = 1 } }) -- hits twice as hard
		assert(g.env.summon(g.p[1]).ok)
		local boss = g.env.arenaBoss(g.p[1])
		T.eq(boss.humanoid.MaxHealth, boss.config.maxHealth, "one base player: unscaled, as before")
		g.env.pressGate(g.p[2])
		T.eq(boss.humanoid.MaxHealth, math.floor(boss.config.maxHealth * (Scaling.compute(1 + 2))), "base player + a player worth two")

		g.env.advance(g.env.GameConfig.Arena.TickInterval + 0.1) -- contribution follows the real damage dealt
		g.env.nextToBoss(g.p[2])
		local before = boss.humanoid.Health
		g.env.fire("BasicAttack", g.p[2])
		T.eq(before - boss.humanoid.Health, g.env.GameConfig.Combat.BasicDamage * 2)
	end)
end
