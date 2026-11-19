-- Game Design V2 Phase 2, stage M-A: elemental Mastery (contract sections 4 to 6).
-- Facts are synthetic payloads in the format of contract section 3 (the combat
-- facts are stage E-A, Desktop). Catalogs named Syn* are synthetic, for the six
-- elements; the real Config/Mastery.TestProofs are DevMode-only (decision A3).
return function(T)
	local ELEMENTS = { "Fire", "Water", "Wind", "Earth", "Light", "Darkness" }

	local function pure()
		local env = T.env()
		return env.server("Mastery.MasteryMath"), env.server("Mastery.MasterySources"), env.shared("Config.Mastery"), env
	end

	-- Synthetic catalog for every element: 5 = cumulative normalized damage,
	-- 10 = an open-scope final blow, 15 = encounter-scope damage.
	local function synCatalog()
		local catalog = {}
		for _, element in ELEMENTS do
			catalog[element] = {
				[5] = { id = `Syn{element}05`, name = "five", objectives = { { id = "d", type = "DealDamage", element = element, normalized = true, count = 0.5, scope = "cumulative" } } },
				[10] = { id = `Syn{element}10`, name = "ten", objectives = { { id = "k", type = "FinalBlow", element = element, count = 1, scope = "open" } } },
				[15] = { id = `Syn{element}15`, name = "fifteen", objectives = { { id = "e", type = "DealDamage", element = element, status = "Burn", normalized = true, count = 0.3, scope = "encounter" } } },
			}
		end
		return catalog
	end

	-- A server with the Mastery service started; `prepare(env, config)` runs first.
	local function game(prepare: ((env: any, config: any) -> ())?)
		local env = T.env()
		local config = env.shared("Config.Mastery")
		config.TestProofs = synCatalog()
		if prepare then
			prepare(env, config)
		end
		env.boot({ ai = false })
		local Mastery = env.server("MasteryService")
		Mastery.start()
		local player = env.addPlayer(1)
		env.advance(1)
		local Events = env.server("GameEvents")
		local g = {
			env = env,
			config = config,
			player = player,
			Mastery = Mastery,
			Data = env.server("PlayerDataService"),
			Stats = env.server("PlayerStatsService"),
			Math = env.server("Mastery.MasteryMath"),
		}
		function g.hit(element: string, normalized: number, extra: any?)
			-- like a real fact: the skill definition travels with the hit (contract 3.3)
			local payload = { amount = 10, normalized = normalized, element = element, ability = { element = element }, encounterKey = "run:1" }
			for key, value in extra or {} do
				payload[key] = value
			end
			Events.fire("DamageDealt", g.player, payload)
			env.advance(0.01)
		end
		function g.entry(element: string, track: string?)
			local section = g.Data.getSection(g.player, "mastery")
			local data = if track == "official" then section else section.test
			return data and data.elements and data.elements[element]
		end
		return g
	end

	T.test("config: official elements, derived ones, buffs on real stats, multipliers of A4, a 3 s Wind window", function()
		local env = T.env()
		local config = env.shared("Config.Mastery")
		local Elements = env.shared("Config.Elements")
		local Kinds = env.shared("Config.PlayerStats").Kinds
		T.eq(#config.Elements, 6)
		for _, element in config.Elements do
			T.ok(Elements[element] ~= nil, element)
			local buff = config.Buffs[element]
			T.ok(buff and Kinds[buff.stat] and table.find(Kinds[buff.stat], buff.kind) ~= nil, `buff of {element}`)
			T.ok(buff.stat ~= "DamageReduction", "Damage Reduction belongs to no Mastery")
		end
		for derived, official in env.shared("Config.DerivedElements") do
			T.ok(table.find(config.Elements, official) ~= nil and Elements[derived] == nil, derived)
		end
		T.eq(config.CategoryMult, { Standard = 1, Enhanced = 2, Ascended = 3.5, Guardian = 5 }, "Proposal A (F2, approved 2026-11-19)")
		T.eq({ config.WindDodgeWindow, config.Enabled, config.MaxLevel, config.Step }, { 3, false, 100, 5 })
		for tag, available in config.Content do
			T.eq(available, false, `{tag}: no such content yet`)
		end
		-- level 100 of every element stays inside the stat limits
		local stats = env.server("Progression.StatFormulas").compute({ Mastery = (function()
			local list = {}
			for _, element in config.Elements do
				local buff = config.Buffs[element]
				table.insert(list, { stat = buff.stat, kind = buff.kind, value = buff.value * 20 })
			end
			return list
		end)() })
		local Base, Limits = env.shared("Config.PlayerStats").Base, env.shared("Config.PlayerStats").Limits
		T.ok(math.abs(stats.Damage - (Base.Damage + 0.4)) < 1e-9 and math.abs(stats.Speed - (Base.Speed + 5)) < 1e-9)
		T.ok(math.abs(stats.MaxHealth - Base.MaxHealth * 2) < 1e-9 and stats.HealthRegen <= Limits.HealthRegen.max)
	end)

	T.test("curve: §22 duration goals x RefRate, Step shape, need 0 at the maximum", function()
		local M, _, config = pure()
		T.eq(config.Curve.RefRate, 1000)
		T.eq({ M.cum(5), M.cum(10), M.cum(50), M.cum(100) }, { 500, 2000, 45000, 320000 })
		T.eq({ M.need(0), M.need(4), M.need(5), M.need(25), M.need(95), M.need(99), M.need(100) }, { 100, 100, 300, 700, 9000, 9000, 0 })
		T.eq(T.env().server("Progression.StepCurve").validate(config.Curve.Anchors), nil)
	end)

	T.test("reserve (4.2): blocked below the milestone, reserve up to the next milestone, extra discarded, proof applies it", function()
		local M = pure()
		local entry = M.newEntry()
		local gained, discarded = M.grant(entry, 10 ^ 6)
		T.eq({ entry.level, gained }, { 4, 4 }, "the proof of 5 blocks at 4")
		T.eq(entry.xp, M.cum(10) - M.cum(4), "bar of level 4 + reserve to go from 5 to 10")
		T.eq(M.reserve(entry), M.cum(10) - M.cum(5))
		T.eq(discarded, 10 ^ 6 - M.cum(10), "beyond the next milestone: discarded")
		T.eq({ M.grant(entry, 1) }, { 0, 1 }, "reserve full: everything new is discarded")
		local ok, levels = M.completeProof(entry, 5)
		T.eq({ ok, levels, entry.level, entry.gate, entry.xp, M.reserve(entry) }, { true, 5, 9, 5, M.need(9), 0 }, "reserve applied: full bar at 9, blocked by 10, nothing left over")
		T.eq({ M.completeProof(entry, 15) }, { false, 0 }, "only the open proof counts")

		-- a proof done before the XP: the level then passes the milestone freely
		local early = M.newEntry()
		T.eq(M.openMilestone(early), 5)
		T.ok((M.completeProof(early, 5)))
		M.grant(early, M.cum(7))
		T.eq({ early.level, early.xp, early.gate, M.openMilestone(early) }, { 7, 0, 5, 10 })
		T.ok((M.completeProof(early, 10)), "the proof of 10 opens at level 5")
		T.eq(M.openMilestone(early), nil, "the proof of 15 opens only at level 10")

		-- many events = one big event (same caps)
		local a, b = M.newEntry(), M.newEntry()
		M.completeProof(a, 5)
		M.completeProof(b, 5)
		for _ = 1, 40 do
			M.grant(a, 137)
		end
		M.grant(b, 40 * 137)
		T.eq(a, b)

		-- the last milestone: no reserve at 99; the supreme proof gives 100; XP at 100 is discarded
		local top = { level = 99, xp = M.need(99), gate = 95 }
		T.eq({ M.grant(top, 5) }, { 0, 5 })
		T.ok((M.completeProof(top, 100)))
		T.eq(top, { level = 100, xp = 0, gate = 100 })
		T.eq({ M.grant(top, 50) }, { 0, 50 })
		T.eq(M.milestones(top.level), 20)
	end)

	T.test("sources (4.3, 4.4): element and derived, one damage rule per fact, final blow, category multiplier, no element = nothing", function()
		local _, S = pure()
		T.eq({ S.elementOf({ element = "Fire" }), S.elementOf({ derived = "Lightning" }), S.elementOf({ ability = { element = "Water" } }), S.elementOf({ ability = { derivedElement = "Lava" } }) }, { "Fire", "Fire", "Water", "Earth" })
		T.eq({ S.elementOf({}), S.elementOf({ ability = {} }), S.elementOf({ element = "Plasma" }), S.elementOf(nil) }, { nil, nil, nil, nil }, "basic attack, Energy Blast, unknown: no element")
		T.eq(S.damageRule({ statusId = "Burn" }, "Fire").id, "Burn")
		T.eq(S.damageRule({ delivery = "Area" }, "Fire").id, "Explosion")
		T.eq(S.damageRule({ statusId = "Burn" }, "Water").id, "Damage", "Burn is a Fire source only")
		local memory = {}
		T.eq({ S.fromDamage({ element = "Fire", amount = 10, normalized = 0.2 }, memory, 0) }, { "Fire", 10 })
		T.eq({ S.fromDamage({ element = "Fire", amount = 10, normalized = 0.2, killing = true }, memory, 0) }, { "Fire", 15 })
		T.eq({ S.fromDamage({ element = "Fire", amount = 10, normalized = 0.2, category = "Enhanced" }, memory, 0) }, { "Fire", 20 })
		T.eq({ S.fromDamage({ element = "Fire", amount = 10, normalized = 0.2, category = "Guardian" }, memory, 0) }, { "Fire", 50 })
		T.eq({ S.fromDamage({ element = "Fire", amount = 10, normalized = 0.2, category = "Mystery" }, memory, 0) }, { "Fire", 10 }, "unknown category counts as 1")
		T.eq({ S.fromDamage({ element = "Fire", amount = 10 }, memory, 0) }, { "Fire", 0 }, "no normalized share: nothing")
		T.eq({ S.fromDamage({ element = "Fire", amount = 0, normalized = 1 }, memory, 0) }, { nil, 0 }, "no effective damage: nothing")
		T.eq({ S.fromDamage({ amount = 10, normalized = 1 }, memory, 0) }, { nil, 0 }, "no element: nothing")
	end)

	T.test("Wind dodges (A2): the Dash alone gives nothing; a Wind skill dodge or a Wind hit within the window credits once", function()
		local _, S, config = pure()
		local dodge = config.Sources.Dodge
		local memory = {}
		T.eq({ S.fromDodge({ viaAbilityId = "Dash", encounterKey = "e1" }, memory, 0) }, { nil, 0 }, "Dash: remembered, not credited")
		T.eq(select(2, S.fromDamage({ element = "Fire", amount = 5, normalized = 0.1, encounterKey = "e1" }, memory, 1)), 5, "a Fire hit does not take the dodge")
		T.eq(select(2, S.fromDamage({ element = "Wind", amount = 5, normalized = 0.1, encounterKey = "e1" }, memory, 2)), 5 + dodge, "Wind hit within 3 s: credited")
		T.eq(select(2, S.fromDamage({ element = "Wind", amount = 5, normalized = 0.1, encounterKey = "e1" }, memory, 2.5)), 5, "the same dodge never counts twice")
		S.fromDodge({ viaAbilityId = "Dash", encounterKey = "e1" }, memory, 10)
		T.eq(select(2, S.fromDamage({ element = "Wind", amount = 5, normalized = 0.1, encounterKey = "e1" }, memory, 10 + config.WindDodgeWindow + 0.1)), 5, "too late: expired")
		S.fromDodge({ viaAbilityId = "Dash", encounterKey = "e1" }, memory, 20)
		T.eq(select(2, S.fromDamage({ element = "Wind", amount = 5, normalized = 0.1, encounterKey = "e2" }, memory, 21)), 5, "another encounter: not credited")
		S.fromDodge({ viaAbilityId = "Dash", encounterKey = "e3" }, memory, 30)
		S.fromDodge({ viaAbilityId = "Dash", encounterKey = "e3" }, memory, 30.5)
		T.eq(select(2, S.fromDamage({ element = "Wind", amount = 5, normalized = 0.1, encounterKey = "e3" }, memory, 31)), 5 + dodge, "one hit credits one dodge")
		T.eq({ S.fromDodge({ viaAbilityId = "Gust", element = "Wind", encounterKey = "e4" }, memory, 40) }, { "Wind", dodge }, "a Wind skill dodge: credited at once")
		T.eq({ S.fromDodge({ viaAbilityId = "Gust", element = "Wind", category = "Ascended" }, memory, 41) }, { "Wind", dodge * 3.5 })
		T.eq({ S.fromDamage({ element = "Wind", amount = 0, encounterKey = "e3" }, memory, 30.6) }, { nil, 0 }, "no effective hit takes nothing")
	end)

	T.test("catalogs: the real ones are valid; bad entries are reported; availability never invents a completion", function()
		local env = T.env()
		local P = env.server("Mastery.MasteryProofs")
		local config = env.shared("Config.Mastery")
		T.eq(P.validate(config.Proofs), {})
		T.eq(P.validate(config.TestProofs), {})
		T.eq(P.validate(synCatalog()), {})
		local bad = {
			Fire = {
				[7] = { id = "A", name = "a", objectives = { { id = "x", type = "FinalBlow", scope = "open" } } },
				[10] = { id = "B", name = "b", objectives = { { id = "x", type = "ReachLevel", level = 5, scope = "open" } } },
				[15] = { id = "B", name = "b", objectives = { { id = "x", type = "FinalBlow" } } },
				[20] = { id = "C", name = "c", supreme = true, requires = { "Moon" }, objectives = { { id = "x", type = "FinalBlow", scope = "open" } } },
				[25] = { id = "D", name = "d", solo = false, objectives = {} },
			},
			Plasma = {},
		}
		local problems = table.concat(P.validate(bad), "\n")
		for _, expected in { "milestone must be a multiple", "Live types", "repeated", "scope must be", "only milestone 100", "unknown content or capability Moon", "soloReason", "needs objectives", "unknown element Plasma" } do
			T.ok(string.find(problems, expected, 1, true) ~= nil, `reports: {expected}`)
		end
		local index = P.index(config.TestProofs)
		T.eq({ P.availability(index.byElement.Fire[20]) }, { false, "Content:Enhanced" }, "needs content that does not exist")
		T.eq({ P.availability(index.byElement.Fire[25]) }, { false, "NotDefined" })
		T.eq({ P.availability(index.byElement.Fire[5]) }, { true, nil })
		local future = P.index({ Wind = { [5] = { id = "W", name = "w", objectives = { { id = "x", type = "FinalBlow", scope = "open" } } } } })
		env.server("GameEvents").Names.DamageDealt = nil
		T.eq({ P.availability(future.byElement.Wind[5]) }, { false, "Event:DamageDealt" }, "a fact the game does not produce yet")
		env.server("GameEvents").Names.DamageDealt = true
		T.no(P.isComplete(index.byElement.Fire[20], { level = 15, xp = 0, gate = 15, trial = { id = "TestFire20", progress = { ["TestFire20/enhanced"] = 1 } } }), "an unavailable proof is never complete")
	end)

	T.test("DevMode test track: facts give MXP and proofs, the official track receives nothing, stats come from MasteryTest", function()
		local g = game()
		T.eq(g.Mastery.activeTrack(), "test")
		local section = g.Data.getSection(g.player, "mastery")
		T.ok(type(section.test.activatedAt) == "number", "activated on join")
		T.eq({ section.activatedAt, section.elements }, { nil, nil }, "official track untouched")

		for _ = 1, 3 do
			g.hit("Fire", 0.2) -- 10 MXP each; 0.6 >= 0.5 completes the cumulative proof of 5
		end
		local fire = g.entry("Fire")
		T.eq({ fire.level, fire.gate, fire.xp }, { 0, 5, 30 }, "proof of 5 done early; XP below the first level")
		T.eq({ g.entry("Water"), g.entry("Fire", "official") }, { nil, nil }, "other elements and the official track untouched")
		local base = g.Stats.get(g.player).Damage
		for _ = 1, 50 do
			g.hit("Fire", 1)
		end
		fire = g.entry("Fire")
		T.eq({ fire.level, fire.gate, fire.xp }, { 9, 5, 2530 - g.Math.cum(9) }, "2530 MXP: through 5, blocked at 9 by the open proof of 10")
		T.eq(g.Stats.get(g.player).Damage, base + g.config.Buffs.Fire.value, "one milestone: +2% Damage from MasteryTest")
		g.hit("Fire", 0.2, { killing = true })
		fire = g.entry("Fire")
		T.eq(fire.gate, 10, "the open final-blow proof of 10")
		T.ok(fire.level >= 10)
		T.eq(g.Stats.get(g.player).Damage, base + 2 * g.config.Buffs.Fire.value, "two milestones, never stacked twice")
		T.eq(g.Data.getSection(g.player, "mastery").elements, nil, "still nothing official")
	end)

	T.test("encounter scope, retroactive cumulative objectives, unavailable proofs and the six elements", function()
		local g = game(function(_, config)
			local catalog = synCatalog()
			catalog.Earth[5] = { id = "SynEarthLocked", name = "locked", requires = { "Guardians" }, objectives = { { id = "d", type = "DealDamage", element = "Earth", normalized = true, count = 0.1, scope = "cumulative" } } }
			catalog.Light[10] = { id = "SynLight10", name = "ten", objectives = { { id = "d", type = "DealDamage", element = "Light", normalized = true, count = 1, scope = "cumulative" } } }
			config.TestProofs = catalog
		end)
		-- every element progresses from its own facts (derived ones credit the official element)
		g.hit("Water", 0.2, { element = false, derived = "Ice", ability = { element = "Water", derivedElement = "Ice" } })
		g.hit("Wind", 0.2)
		g.hit("Darkness", 0.2)
		for _, element in { "Water", "Wind", "Darkness" } do
			T.eq(g.entry(element).xp, 10, element)
		end
		-- unavailable proof: blocked at 4 with the reserve, never completed
		for _ = 1, 40 do
			g.hit("Earth", 1)
		end
		local earth = g.entry("Earth")
		T.eq({ earth.level, earth.gate, earth.xp }, { 4, 0, g.Math.capXp(4, 0) })
		local view = g.Mastery.describe(g.player)
		T.eq({ view.elements.Earth.open.available, view.elements.Earth.open.reason, view.elements.Earth.reserve }, { false, "Content:Guardians", g.Math.cum(10) - g.Math.cum(5) })
		-- retroactive: the cumulative proof of 10 counted before it opened; reaching 5 completes it at once
		for _ = 1, 3 do
			g.hit("Light", 0.4)
		end
		local light = g.entry("Light")
		T.eq({ light.level, light.gate }, { 0, 5 })
		for _ = 1, 15 do
			g.hit("Light", 1) -- the proof of 10 is already done by its cumulative damage
		end
		T.eq(g.entry("Light").gate, 10, "completed as soon as it opened")
		-- encounter scope: 0.3 inside one encounter
		local fireProgress = function()
			return g.entry("Fire")
		end
		for _ = 1, 32 do
			g.hit("Fire", 1)
		end
		T.eq({ fireProgress().level, fireProgress().gate }, { 8, 5 })
		g.hit("Fire", 1, { killing = true })
		T.eq(fireProgress().gate, 10)
		for _ = 1, 40 do
			g.hit("Fire", 1)
		end
		T.eq({ fireProgress().level, fireProgress().gate }, { 14, 10 }, "blocked by the encounter proof of 15")
		g.hit("Fire", 0.2, { statusId = "Burn", encounterKey = "run:2" })
		g.hit("Fire", 0.2, { statusId = "Burn", encounterKey = "run:3" })
		T.eq(fireProgress().gate, 10, "0.2 + 0.2 in two encounters is not 0.3 in one")
		g.hit("Fire", 0.2, { statusId = "Burn", encounterKey = "run:3" })
		T.eq(fireProgress().gate, 15, "0.4 inside one encounter")
		T.ok(fireProgress().level >= 15)
	end)

	T.test("isolation and reconnection: DevMode off shows no test progress and gives no stat; the official track runs only when Enabled", function()
		local g = game()
		for _ = 1, 60 do
			g.hit("Fire", 0.2)
		end
		local saved = g.env.server("Data.ProfileSchema").deepCopy(g.Data.getSection(g.player, "mastery"))
		local damage = g.Stats.get(g.player).Damage
		-- reconnecting: same state, same bonus
		g.env.removePlayer(g.player)
		g.env.advance(5)
		g.player = g.env.addPlayer(1)
		g.env.advance(1)
		T.eq(g.Data.getSection(g.player, "mastery"), saved, "saved and loaded as it was")
		T.eq(g.Stats.get(g.player).Damage, damage)

		-- DevMode off and the official track off: the test track is kept, invisible, gives nothing
		g.env.GameConfig.DevMode = false
		T.eq(g.Mastery.activeTrack(), nil)
		g.env.removePlayer(g.player)
		g.env.advance(5)
		g.player = g.env.addPlayer(1)
		g.env.advance(1)
		T.ok(g.Stats.get(g.player).Damage < damage, "no MasteryTest bonus without DevMode")
		T.eq(g.Mastery.describe(g.player), nil)
		g.hit("Fire", 1)
		T.eq(g.Data.getSection(g.player, "mastery"), saved, "nothing changes while no track runs")

		-- the official track: its own activation and progress; the test track never read
		g.config.Enabled = true
		T.eq(g.Mastery.activeTrack(), "official")
		g.env.removePlayer(g.player)
		g.env.advance(5)
		g.player = g.env.addPlayer(1)
		g.env.advance(1)
		local section = g.Data.getSection(g.player, "mastery")
		T.ok(type(section.activatedAt) == "number")
		g.hit("Fire", 0.2)
		T.eq(g.entry("Fire", "official"), { level = 0, xp = 10, gate = 0 }, "official proofs are empty: no proof, only MXP")
		T.eq(g.Data.getSection(g.player, "mastery").test, saved.test, "test track untouched")
		local open = g.Mastery.describe(g.player).elements.Fire.open
		T.eq({ open.milestone, open.available, open.reason }, { 5, false, "NotDefined" }, "no official proof yet: unavailable, never completed")
	end)
end
