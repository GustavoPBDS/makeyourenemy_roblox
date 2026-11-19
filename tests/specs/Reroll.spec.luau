-- Game Design V2 §5, D3, D7, D9 (stage C): substat reroll through RerollService
-- and the Reroll remote. Contract docs/design-v2/PHASE1_CONTRACT.md section 9.
-- Syn* skills are synthetic catalog entries built from the provisional Energy
-- Blast; Test<Rarity> are the real DevMode test skills (D5).
return function(T)
	local EPSILON = 1e-9
	local KEY = "u_1"
	local CRYSTAL = "ReforgeCrystal"

	local function addSkill(env, id: string, rarity: string?)
		local catalog = env.shared("Config.Abilities")
		local def = table.clone(catalog.EnergyBlast)
		def.provisional = nil
		def.name = id
		def.rarity = rarity
		catalog[id] = def
	end

	local function services(env, players)
		return {
			env = env,
			p = players,
			Reroll = env.server("RerollService"),
			Data = env.server("PlayerDataService"),
			Progression = env.server("ProgressionService"),
			Skills = env.server("SkillService"),
			Stats = env.server("PlayerStatsService"),
			Formulas = env.server("Progression.StatFormulas"),
			SubstatMath = env.server("Progression.SubstatMath"),
			Schema = env.server("Data.ProfileSchema"),
			config = env.shared("Config.Substats"),
			admin = env.server("Admin.AdminConfig"),
		}
	end

	local function prepareEnv(env, prepare: ((env: any) -> ())?)
		env.shared("Config.PlayerStats").Base.CritChance = 0
		addSkill(env, "SynCommon", "Common")
		addSkill(env, "SynRare", "Rare")
		addSkill(env, "SynMythic", "Mythic")
		env.server("Admin.AdminConfig").OwnerUserId = 1
		if prepare then
			prepare(env)
		end
	end

	-- A fresh server; player 1 owns SynCommon and SynRare and has `coins` / `crystals`.
	local function game(coins: number?, crystals: number?, prepare: ((env: any) -> ())?)
		local env = T.env()
		prepareEnv(env, prepare)
		env.boot({ ai = false })
		local g = services(env, { env.addPlayer(1) })
		local player = g.p[1]
		g.Progression.unlockAbility(player, "SynCommon", "SkillQuest")
		g.Progression.unlockAbility(player, "SynRare", "SkillQuest")
		if (coins or 0) > 0 then
			g.Data.addCoins(player, coins)
		end
		if (crystals or 0) > 0 then
			g.Data.addResource(player, CRYSTAL, crystals)
		end
		return g
	end

	-- A server started on a saved document whose `abilities` section is `abilities`.
	local function gameWithSaved(abilities: { [string]: any }, coins: number, crystals: number, prepare: ((env: any) -> ())?)
		local env = T.env()
		prepareEnv(env, prepare)
		env.buildWorld()
		local document = env.server("Data.ProfileSchema").newDocument(1)
		document.abilities = abilities
		document.currencies.coins = coins
		document.resources = if crystals > 0 then { [CRYSTAL] = crystals } else {}
		env.dataStore().data[KEY] = document
		env.startServer()
		return services(env, { env.addPlayer(1) })
	end

	-- Runs a call that may yield (flush) to completion on the virtual clock.
	local function run(g, f, ...)
		local args = table.pack(...)
		local result, done = nil, false
		g.env.scheduler.task.spawn(function()
			result = f(table.unpack(args, 1, args.n))
			done = true
		end)
		local waited = 0
		while not done and waited < 120 do
			g.env.advance(0.25)
			waited += 0.25
		end
		assert(done, "the call never returned")
		return result
	end

	-- Every answer carries `rev` (S2); the helpers keep it in g.rev and return
	-- the rest, so the cases below compare what they are about.
	local function strip(g, result)
		if type(result) == "table" then
			g.rev = result.rev
			result = table.clone(result)
			result.rev = nil
		end
		return result
	end
	local function revision(g, player): number
		return g.Schema.rerollRevision(g.Data.getSection(player, "abilities"))
	end
	-- Start with the current revision unless `rev` is given.
	local function start(g, player, id: any, rev: any?)
		return strip(g, run(g, g.Reroll.start, player, id, if rev == nil then revision(g, player) else rev))
	end
	local function accept(g, player, txn: any)
		return strip(g, run(g, g.Reroll.accept, player, txn))
	end
	local function decline(g, player, txn: any)
		return strip(g, run(g, g.Reroll.decline, player, txn))
	end
	local function get(g, player)
		return strip(g, g.Reroll.get(player))
	end
	-- Through the real remote, after the rate limit.
	local function remote(g, player, action: any, arg: any, rev: any?)
		g.env.advance(g.env.GameConfig.Skills.RerollCooldown + 0.01)
		return strip(g, run(g, g.env.invoke, "Reroll", player, action, arg, rev))
	end

	local function wallet(g, player)
		return { g.Data.getCoins(player), g.Data.getResource(player, CRYSTAL) }
	end

	local function saveNow(g)
		g.env.advance(g.env.GameConfig.Data.PrioritySaveDelay + g.env.GameConfig.Data.MinSaveInterval + 2)
		return g.env.dataStore().data[KEY]
	end

	local function rollOf(g, player, id: string, field: string?)
		return g.Data.getSection(player, "abilities")[field or "rolls"][id]
	end

	local function statsOnly(roll)
		local list = {}
		for index, entry in roll.stats do
			list[index] = { stat = entry.stat, q = entry.q }
		end
		return list
	end

	-- Oracle: the stats from the saved rolls and the roles (pure formulas only).
	local function expectedStats(g, player, roles: { [string]: string })
		local modifiers = {}
		for _, skill in g.Progression.getRolledSkills(player) do
			local share = if roles[skill.id] == "active" then 1 elseif roles[skill.id] == "passive" then g.config.PassiveShare else 0
			for _, modifier in g.SubstatMath.rollModifiers(skill.roll, skill.rarity, share, g.config) do
				table.insert(modifiers, modifier)
			end
		end
		local milestones = g.SubstatMath.milestoneModifiers(g.Progression.getOwnedByRarity(player), g.config, g.env.shared("Config.PlayerStats").Order)
		return (g.Formulas.compute({ Substats = modifiers, CollectionMilestones = milestones }))
	end

	local function pendingRecord(id: string, txn: string, q: number?)
		return { abilityId = id, txn = txn, v = 1, at = 1, stats = { { stat = "Damage", q = q or 10000 } } }
	end

	---------------------------------------------------------------- config
	T.test("config: Phase 3 (B5) prices per rarity, exactly one crystal, a cooldown, quality range kept", function()
		local env = T.env()
		local config, schema = env.shared("Config.Substats"), env.server("Data.ProfileSchema")
		T.eq(config.Reroll, {
			Resource = "ReforgeCrystal",
			Crystals = 1,
			Coins = { Common = 100, Uncommon = 250, Rare = 500, Epic = 1250, Legendary = 5000, Mythic = 15000 },
		})
		for rarity in config.Rarities do
			T.ok(config.Reroll.Coins[rarity], `{rarity} has a price`)
		end
		T.ok(env.shared("Config.Resources").Definitions[config.Reroll.Resource], "the resource exists")
		T.ok(env.GameConfig.Skills.RerollCooldown > 0)
		T.eq({ schema.ROLL_QUALITY_MIN, schema.ROLL_QUALITY_MAX }, { 9500, 10500 })
	end)

	---------------------------------------------------------------- start: cost and pending together
	T.test("start: coins of the rarity and one crystal are debited with the pending, in one saved document", function()
		local g = game(1000, 3)
		local player = g.p[1]
		local before = rollOf(g, player, "SynRare")
		g.env.random.force = 0.99999
		local result = start(g, player, "SynRare")
		g.env.random.force = nil
		T.eq({ result.ok, result.reason }, { true, nil })
		T.eq(wallet(g, player), { 500, 2 }, "Rare: 500 coins + 1 crystal")
		local pending = g.Data.getSection(player, "abilities").pendingReroll
		T.eq({ pending.abilityId, pending.txn, result.pending.txn }, { "SynRare", pending.txn, pending.txn })
		T.ok(g.Schema.validatePending(pending) ~= nil, "a valid pending")
		T.eq(result.pending.current, statsOnly(before), "current = the roll in use")
		T.eq(result.pending.candidate, statsOnly(pending), "candidate = exactly what was paid for")
		T.eq(rollOf(g, player, "SynRare"), before, "the current roll stays until accepted")
		local saved = g.env.dataStore().data[KEY]
		T.eq({ saved.currencies.coins, saved.resources[CRYSTAL], saved.abilities.pendingReroll.txn }, { 500, 2, pending.txn }, "confirmed before answering")
		T.eq(#g.env.logs("REROLL_STARTED"), 1)
	end)

	T.test("start: not enough coins or no crystal changes nothing", function()
		for _, case in { { 499, 1, "InsufficientCoins" }, { 1000, 0, "InsufficientResource" }, { 0, 0, "InsufficientCoins" } } do
			local g = game(case[1], case[2])
			local player = g.p[1]
			local result = start(g, player, "SynRare")
			T.eq({ result.ok, result.reason }, { false, case[3] }, `{case[1]} coins, {case[2]} crystals`)
			T.eq(wallet(g, player), { case[1], case[2] })
			T.no(g.Data.getSection(player, "abilities").pendingReroll)
		end
		local g = game(100, 1)
		T.eq(start(g, g.p[1], "SynCommon").ok, true, "exactly the price is enough (Common 100)")
		T.eq(wallet(g, g.p[1]), { 0, 0 })
	end)

	---------------------------------------------------------------- idempotence
	T.test("idempotence: a repeated start returns the same pending without charging; repeated or old resolutions change nothing", function()
		local g = game(5000, 5)
		local player = g.p[1]
		local first = start(g, player, "SynCommon")
		T.eq(wallet(g, player), { 4900, 4 })
		for _, id in { "SynCommon", "SynRare" } do
			local again = start(g, player, id)
			T.eq({ again.ok, again.reason, again.pending }, { false, "Pending", first.pending }, id)
		end
		T.eq(wallet(g, player), { 4900, 4 }, "never charged twice")
		T.eq(#g.env.logs("REROLL_STARTED"), 1, "never drawn twice")

		T.eq(accept(g, player, "FAKE-GUID-999999"), { ok = false, reason = "NoPending" }, "a txn that is not the pending's")
		T.eq(decline(g, player, "other"), { ok = false, reason = "NoPending" })
		local done = accept(g, player, first.pending.txn)
		T.eq(done, { ok = true, confirmed = true })
		T.eq(statsOnly(rollOf(g, player, "SynCommon")), first.pending.candidate, "the candidate is now the roll")
		local applied = rollOf(g, player, "SynCommon")
		T.eq(accept(g, player, first.pending.txn), { ok = false, reason = "NoPending" }, "a second accept finds nothing")
		T.eq(decline(g, player, first.pending.txn), { ok = false, reason = "NoPending" }, "nor does a decline after it")
		T.eq(rollOf(g, player, "SynCommon"), applied)

		local second = start(g, player, "SynCommon")
		T.ok(second.pending.txn ~= first.pending.txn, "a new txn for a new paid attempt")
		T.eq(accept(g, player, first.pending.txn), { ok = false, reason = "NoPending" }, "an old txn never resolves the new pending")
		T.eq(decline(g, player, second.pending.txn), { ok = true, confirmed = true })
		T.eq(rollOf(g, player, "SynCommon"), applied, "declining keeps the current roll")
		T.eq(decline(g, player, second.pending.txn), { ok = false, reason = "NoPending" })
		T.eq(wallet(g, player), { 4800, 3 }, "two attempts paid, nothing given back")
	end)

	T.test("concurrency: simultaneous starts in the same instant charge and draw once", function()
		local g = game(5000, 5)
		local player = g.p[1]
		local results = {}
		for index = 1, 6 do
			g.env.scheduler.task.spawn(function()
				results[index] = g.Reroll.start(player, if index % 2 == 0 then "SynRare" else "SynCommon", 0)
			end)
		end
		g.env.advance(30)
		local ok, pending = 0, 0
		for index = 1, 6 do
			ok += if results[index].ok then 1 else 0
			pending += if results[index].reason == "StaleRequest" then 1 else 0 -- the first one raised the revision
		end
		T.eq({ ok, pending }, { 1, 5 })
		T.eq(wallet(g, player), { 4900, 4 }, "one Common attempt paid")
		-- Accept and decline of the same pending racing: only one applies.
		local txn = results[1].pending.txn
		local answers = {}
		g.env.scheduler.task.spawn(function()
			answers.accept = g.Reroll.accept(player, txn)
		end)
		g.env.scheduler.task.spawn(function()
			answers.decline = g.Reroll.decline(player, txn)
		end)
		g.env.advance(30)
		T.eq({ answers.accept.ok, answers.decline.reason }, { true, "NoPending" })
		T.eq(#g.env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- persistence and failures
	T.test("disconnect with a pending: it comes back as saved, no new draw, no refund; it can be accepted later", function()
		local g = game(1000, 2)
		local player = g.p[1]
		local result = start(g, player, "SynRare")
		g.env.removePlayer(player)
		g.env.advance(10)
		local saved = g.env.dataStore().data[KEY]
		T.eq({ saved.abilities.pendingReroll.txn, saved.currencies.coins, saved.resources[CRYSTAL] }, { result.pending.txn, 500, 1 })
		player = g.env.addPlayer(1)
		g.env.advance(2)
		T.eq(get(g, player), { ok = true, pending = result.pending }, "exactly the saved candidate")
		T.eq(wallet(g, player), { 500, 1 }, "no refund")
		T.eq(start(g, player, "SynRare").pending, result.pending, "no new draw")
		T.eq(accept(g, player, result.pending.txn), { ok = true, confirmed = true })
		T.eq(statsOnly(saveNow(g).abilities.rolls.SynRare), result.pending.candidate)
	end)

	T.test("flush fails: NotConfirmed with the pending; memory stays consistent and is saved later", function()
		local g = game(1000, 2)
		local player = g.p[1]
		g.env.dataStore().failing = true
		local result = start(g, player, "SynCommon")
		T.eq({ result.ok, result.reason }, { false, "NotConfirmed" })
		T.ok(result.pending and result.pending.txn, "the client still learns what was paid for")
		T.eq(wallet(g, player), { 900, 1 }, "cost and pending stay together in memory")
		T.eq(#g.env.logs("REROLL_NOT_CONFIRMED"), 1)
		T.eq(get(g, player).pending, result.pending)
		g.env.dataStore().failing = false
		local saved = saveNow(g)
		T.eq({ saved.currencies.coins, saved.resources[CRYSTAL], saved.abilities.pendingReroll.txn }, { 900, 1, result.pending.txn }, "saved together later")

		g.env.dataStore().failing = true
		T.eq(accept(g, player, result.pending.txn), { ok = true, confirmed = false }, "applied, not confirmed")
		g.env.dataStore().failing = false
		T.no(saveNow(g).abilities.pendingReroll)
		T.eq(#g.env.takeErrors(), 0)
	end)

	T.test("a session that is never saved: start is refused before drawing, nothing is spent", function()
		local env = T.env()
		prepareEnv(env)
		env.world.config.isStudio = true
		env.buildWorld()
		env.dataStore().failing = true
		env.startServer()
		local g = services(env, { env.addPlayer(1) })
		local player = g.p[1]
		env.advance(5)
		T.eq(g.Data.isPersistent(player), false)
		g.Progression.unlockAbility(player, "SynCommon", "SkillQuest")
		g.Data.addCoins(player, 1000)
		g.Data.addResource(player, CRYSTAL, 2)
		T.eq(start(g, player, "SynCommon"), { ok = false, reason = "NotPersistent" })
		T.eq(wallet(g, player), { 1000, 2 })
		T.no(g.Data.getSection(player, "abilities").pendingReroll)
	end)

	---------------------------------------------------------------- combat and switch
	T.test("an active encounter blocks start, accept and decline; the pending is kept", function()
		local g = game(5000, 5)
		local player = g.p[1]
		local result = start(g, player, "SynCommon")
		assert(g.env.summon(player).ok)
		T.ok(g.env.arenaBoss(player) ~= nil)
		T.eq(start(g, player, "SynRare"), { ok = false, reason = "InCombat" })
		T.eq(accept(g, player, result.pending.txn), { ok = false, reason = "InCombat" })
		T.eq(decline(g, player, result.pending.txn), { ok = false, reason = "InCombat" })
		T.eq(get(g, player).pending, result.pending, "kept")
		T.eq(wallet(g, player), { 4900, 4 })
	end)

	T.test("system off: start, accept and decline give SystemOff; pending and rolls intact", function()
		local g = gameWithSaved({ unlocked = { SynCommon = true }, rolls = { SynCommon = { v = 1, stats = { { stat = "Speed", q = 10000 } } } }, pendingReroll = pendingRecord("SynCommon", "t-1") }, 1000, 2, function(env)
			env.GameConfig.Substats.Enabled = false
		end)
		local player = g.p[1]
		g.env.advance(2)
		for _, result in { start(g, player, "SynCommon"), accept(g, player, "t-1"), decline(g, player, "t-1") } do
			T.eq(result, { ok = false, reason = "SystemOff" })
		end
		local saved = saveNow(g)
		T.eq({ saved.abilities.pendingReroll.txn, saved.abilities.rolls.SynCommon.stats[1].stat, saved.currencies.coins }, { "t-1", "Speed", 1000 })
	end)

	---------------------------------------------------------------- eligibility
	T.test("eligibility: not owned, starter, Energy Blast, test skills only in DevMode once granted; bad ids", function()
		local g = game(20000, 5)
		local player = g.p[1]
		for _, case in {
			{ "SynMythic", "NotOwned" },
			{ "NoSuchSkill", "NotOwned" },
			{ "TestMythic", "NotOwned" },
			{ "Fireball", "NotEligible" },
			{ "EnergyBlast", "NotEligible" },
			{ "", "InvalidRequest" },
			{ string.rep("A", 101), "InvalidRequest" },
			{ 5, "InvalidRequest" },
			{ nil, "InvalidRequest" },
		} do
			T.eq(start(g, player, case[1]), { ok = false, reason = case[2] }, tostring(case[1]))
		end
		T.eq(wallet(g, player), { 20000, 5 }, "no refusal spends anything")
		T.eq(g.Progression.grantTestSkillsAsAdmin(player), 6)
		local test = start(g, player, "TestMythic")
		T.eq(test.ok, true, "a granted test skill in DevMode")
		local section = g.Data.getSection(player, "abilities")
		T.eq({ section.pendingReroll, section.testPendingReroll.abilityId }, { nil, "TestMythic" }, "kept apart from the official pending")
		T.eq(wallet(g, player), { 5000, 4 }, "Mythic price")
		T.eq(start(g, player, "SynCommon").reason, "Pending", "one reroll at a time among the visible pendings")
		local before = rollOf(g, player, "TestMythic", "testRolls")
		T.eq(accept(g, player, test.pending.txn), { ok = true, confirmed = true })
		T.eq(statsOnly(rollOf(g, player, "TestMythic", "testRolls")), test.pending.candidate)
		T.ok(before ~= rollOf(g, player, "TestMythic", "testRolls"))
		T.no(g.Data.getSection(player, "abilities").rolls.TestMythic, "never in the production rolls")
	end)

	T.test("eligibility lost before accepting (skill removed by the panel): accept refused, pending kept, decline allowed", function()
		local g = game(1000, 2)
		local player = g.p[1]
		local result = start(g, player, "SynRare")
		T.eq({ g.Progression.removeAbility(player, "SynRare") }, { true })
		T.eq(get(g, player).pending, result.pending, "SkillRemoved never drops the pending")
		T.eq(accept(g, player, result.pending.txn), { ok = false, reason = "NotEligible" })
		T.eq(saveNow(g).abilities.pendingReroll.txn, result.pending.txn)
		T.eq(decline(g, player, result.pending.txn), { ok = true, confirmed = true })
		T.no(g.Data.getSection(player, "abilities").pendingReroll)
	end)

	---------------------------------------------------------------- recalculation and slots
	T.test("accepting recalculates the stats now for each role (active, open passive, closed passive, none); slots untouched", function()
		local g = game(20000, 10)
		local player = g.p[1]
		g.Progression.unlockAbility(player, "SynMythic", "SkillQuest")
		g.env.equip(player, 1, "SynRare")
		T.eq({ g.Skills.setPassive(player, 1, "SynCommon") }, { true })
		g.Progression.setProgress(player, 10, 0)
		T.eq({ g.Skills.setPassive(player, 6, "SynMythic") }, { true })
		g.Progression.setProgress(player, 1, 0) -- slot 6 closes: SynMythic gives 0, still saved there
		local roles = { SynRare = "active", SynCommon = "passive" }
		T.eq(g.Stats.get(player), expectedStats(g, player, roles))
		local loadout, passives = g.Skills.getLoadout(player), g.Skills.getPassives(player)
		local forces = { 0.99999, 0, 0.5, 0.25 }
		g.Progression.unlockAbility(player, "SynCommon", "SkillQuest")
		for index, id in { "SynRare", "SynCommon", "SynMythic", "SynRare" } do
			g.env.random.force = forces[index]
			local result = start(g, player, id)
			g.env.random.force = nil
			T.eq(accept(g, player, result.pending.txn).ok, true, id)
			T.eq(statsOnly(rollOf(g, player, id)), result.pending.candidate)
			T.eq(g.Stats.get(player), expectedStats(g, player, roles), `{id}: recalculated before answering, no double count`)
			T.eq({ g.Skills.getLoadout(player), g.Skills.getPassives(player) }, { loadout, passives }, "slots untouched")
		end
		g.Progression.setProgress(player, 10, 0)
		roles.SynMythic = "passive"
		T.eq(g.Stats.get(player), expectedStats(g, player, roles), "the reopened slot uses the accepted roll")
		T.eq(player:GetAttribute("Loadout"), "SynRare;;;")
	end)

	---------------------------------------------------------------- test isolation (C1)
	T.test("DevMode off: the test pending is saved, invisible, does not block the official reroll and is never erased", function()
		local testRoll = { v = 1, stats = { { stat = "Damage", q = 10000 } } }
		local g = gameWithSaved({
			unlocked = { SynCommon = true },
			rolls = { SynCommon = { v = 1, stats = { { stat = "Speed", q = 10000 } } } },
			testRolls = { TestMythic = testRoll },
			testPendingReroll = pendingRecord("TestMythic", "test-1"),
		}, 1000, 2, function(env)
			env.GameConfig.DevMode = false
			env.GameConfig.Substats.DevModeOnly = false
		end)
		local player = g.p[1]
		g.env.advance(2)
		T.eq(get(g, player), { ok = true, pending = nil }, "invisible")
		T.eq(accept(g, player, "test-1"), { ok = false, reason = "NoPending" })
		T.eq(decline(g, player, "test-1"), { ok = false, reason = "NoPending" })
		local official = start(g, player, "SynCommon")
		T.eq(official.ok, true, "not blocked by the hidden test pending")
		T.eq(accept(g, player, official.pending.txn).ok, true)
		local admin = g.Reroll.clearPendingAsAdmin(player)
		T.eq(admin, false, "the panel clears only what is visible")
		local saved = saveNow(g)
		T.eq({ saved.abilities.testPendingReroll.txn, saved.abilities.testRolls.TestMythic }, { "test-1", testRoll }, "never erased")
	end)

	T.test("DevMode on: one reroll at a time among the official and the test pendings", function()
		local g = gameWithSaved({
			unlocked = { SynCommon = true },
			rolls = { SynCommon = { v = 1, stats = { { stat = "Speed", q = 10000 } } } },
			testRolls = { TestMythic = { v = 1, stats = { { stat = "Damage", q = 10000 } } } },
			testPendingReroll = pendingRecord("TestMythic", "test-1"),
		}, 1000, 2)
		local player = g.p[1]
		g.env.advance(2)
		T.eq(get(g, player).pending.txn, "test-1")
		T.eq(start(g, player, "SynCommon").reason, "Pending", "the test pending blocks while visible")
		T.eq(wallet(g, player), { 1000, 2 })
		T.eq(decline(g, player, "test-1"), { ok = true, confirmed = true })
		T.eq(start(g, player, "SynCommon").ok, true)
	end)

	T.test("C2: an unusable pending with a readable identity is shown, blocks new rerolls, cannot be accepted and can be declined without refund", function()
		local roll = { v = 1, stats = { { stat = "Speed", q = 10000 } } }
		local g = gameWithSaved({
			unlocked = { SynCommon = true },
			rolls = { SynCommon = roll },
			pendingReroll = pendingRecord("SynCommon", "bad-1", 20000),
		}, 1000, 2)
		local player = g.p[1]
		g.env.advance(2)
		T.eq(g.Data.getSection(player, "abilities").pendingReroll.stats[1].q, 20000, "kept as saved")
		local shown = { abilityId = "SynCommon", txn = "bad-1", unusable = true }
		T.eq(get(g, player), { ok = true, pending = shown }, "identity only, no current or candidate")
		T.eq(start(g, player, "SynCommon"), { ok = false, reason = "PendingUnusable", pending = shown })
		T.eq(accept(g, player, "bad-1"), { ok = false, reason = "PendingUnusable", pending = shown })
		T.eq(decline(g, player, "other"), { ok = false, reason = "NoPending" })
		assert(g.env.summon(player).ok)
		T.eq(decline(g, player, "bad-1"), { ok = false, reason = "InCombat" })
		g.env.advance(g.admin.ActionCooldown + 0.01)
		T.eq(g.env.invoke("AdminRequest", player, "EndEncounter", nil, nil, true).ok, true)
		g.env.advance(g.env.GameConfig.Arena.CleanupDelay + 1)
		local before = revision(g, player)
		T.eq(decline(g, player, "bad-1"), { ok = true, confirmed = true })
		T.eq(g.rev, before + 1)
		T.eq(wallet(g, player), { 1000, 2 }, "nothing given back")
		local saved = saveNow(g)
		T.eq({ saved.abilities.pendingReroll, saved.abilities.rolls.SynCommon, saved.abilities.rerollRev }, { nil, roll, before + 1 }, "rolls untouched")
		T.eq(#g.env.logs("REROLL_DECLINED"), 1)
		T.ok(string.find(g.env.logs("REROLL_DECLINED")[1], "unusable=true", 1, true) ~= nil)
		T.eq(start(g, player, "SynCommon").ok, true, "free again")
	end)

	T.test("C2: without identity only the panel removes it, logging the raw content first; the revision rises", function()
		local g = gameWithSaved({
			unlocked = { SynCommon = true },
			rolls = { SynCommon = { v = 1, stats = { { stat = "Speed", q = 10000 } } } },
			pendingReroll = { abilityId = 5, txn = {}, junk = "x" },
			rerollRev = 7,
		}, 1000, 2)
		local player = g.p[1]
		g.env.advance(2)
		T.eq(get(g, player), { ok = false, reason = "PendingUnusable" })
		T.eq(start(g, player, "SynCommon", 7), { ok = false, reason = "PendingUnusable" })
		for _, f in { accept, decline } do
			T.eq(f(g, player, "anything"), { ok = false, reason = "PendingUnusable" })
		end
		T.eq(wallet(g, player), { 1000, 2 })
		g.env.advance(g.admin.ActionCooldown + 0.01)
		T.eq(g.env.invoke("AdminRequest", player, "ClearPendingReroll", 1).reason, "NeedsConfirmation")
		g.env.advance(g.admin.ActionCooldown + 0.01)
		local picture = g.env.invoke("AdminRequest", player, "Refresh", 1)
		T.eq(picture.data.target.pendingReroll, { { field = "pendingReroll", abilityId = "", txn = "", usable = false, visible = true } })
		T.eq(#g.env.logs("REROLL_PENDING_RECOVERED"), 0, "nothing removed yet")
		g.env.advance(g.admin.ActionCooldown + 0.01)
		local cleared = run(g, g.env.invoke, "AdminRequest", player, "ClearPendingReroll", 1, nil, true)
		T.eq(cleared.ok, true)
		local recovered = g.env.logs("REROLL_PENDING_RECOVERED")
		T.eq(#recovered, 1)
		-- raw = JSONEncode of the content (up to 500 chars), or its type where it cannot be encoded (the harness has no JSONEncode)
		T.ok(string.find(recovered[1], "raw=", 1, true) ~= nil and string.find(recovered[1], "field=pendingReroll", 1, true) ~= nil, recovered[1])
		T.eq({ revision(g, player), wallet(g, player) }, { 8, { 1000, 2 } }, "revision up, nothing given back")
		T.eq(start(g, player, "SynCommon", 8).ok, true)
		T.eq(saveNow(g).abilities.rerollRev, 9)
	end)

	---------------------------------------------------------------- S2: revision
	T.test("S2: the revision rises by one with Start, Accept, Decline and ClearPendingReroll, saved with the change", function()
		local g = game(10000, 10)
		local player = g.p[1]
		T.eq({ revision(g, player), get(g, player).ok, g.rev }, { 0, true, 0 })
		local first = start(g, player, "SynCommon", 0)
		T.eq({ first.ok, g.rev }, { true, 1 })
		T.eq(saveNow(g).abilities.rerollRev, 1, "saved in the same document as the debit")
		T.eq(accept(g, player, first.pending.txn).ok, true)
		T.eq({ g.rev, saveNow(g).abilities.rerollRev }, { 2, 2 })
		local second = start(g, player, "SynRare", 2)
		T.eq(decline(g, player, second.pending.txn).ok, true)
		T.eq({ g.rev, saveNow(g).abilities.rerollRev }, { 4, 4 })
		start(g, player, "SynRare", 4)
		g.env.advance(g.admin.ActionCooldown + 0.01)
		T.eq(run(g, g.env.invoke, "AdminRequest", player, "ClearPendingReroll", 1, nil, true).ok, true)
		T.eq({ revision(g, player), saveNow(g).abilities.rerollRev }, { 6, 6 })
		for _, f in { accept, decline } do
			T.eq(f(g, player, "x").reason, "NoPending")
		end
		T.eq(revision(g, player), 6, "refusals never change it")
	end)

	T.test("S2: an old Start is StaleRequest without charge or draw: after Start, Accept, Decline and reconnecting", function()
		local g = game(10000, 10)
		local player = g.p[1]
		local function noCharge(rev: number, label: string)
			local walletBefore, logs = wallet(g, player), #g.env.logs("REROLL_STARTED")
			local result = start(g, player, "SynRare", rev)
			T.eq({ result.ok, result.reason }, { false, "StaleRequest" }, label)
			T.eq(g.rev, revision(g, player), `{label}: the current revision comes back`)
			T.eq({ wallet(g, player), #g.env.logs("REROLL_STARTED") }, { walletBefore, logs }, `{label}: no charge, no draw`)
			return result
		end
		local first = start(g, player, "SynCommon", 0)
		local stale = noCharge(0, "repeated after Start")
		T.eq(stale.pending, first.pending, "the visible pending comes back with it")
		accept(g, player, first.pending.txn)
		noCharge(0, "late, after Accept")
		noCharge(1, "late, after Accept (revision of the Start)")
		local second = start(g, player, "SynCommon", 2)
		decline(g, player, second.pending.txn)
		noCharge(2, "late, after Decline")
		T.eq(wallet(g, player), { 9800, 8 }, "exactly two attempts paid")

		g.env.removePlayer(player)
		g.env.advance(10)
		player = g.env.addPlayer(1)
		g.p[1] = player
		g.env.advance(2)
		T.eq(revision(g, player), 4, "the revision survives reconnecting")
		noCharge(3, "from before reconnecting")
		T.eq(start(g, player, "SynRare", 4).ok, true, "the current revision works")
		for _, bad in { -1, 1.5, 0 / 0, math.huge, "4", {} } do
			T.eq(start(g, player, "SynRare", bad).reason, "InvalidRequest", tostring(bad))
		end
		T.eq(run(g, g.Reroll.start, player, "SynRare", nil).reason, "InvalidRequest", "rev is required")
	end)

	---------------------------------------------------------------- skill details (10.1)
	T.test("GetSkillDetails: roles, values at 100% and applied (summing to what PlayerStatsService applies), milestones, slots and reroll", function()
		local g = game(1234, 3)
		local player = g.p[1]
		local Details = g.env.server("SkillDetailsService")
		g.Progression.unlockAbility(player, "SynMythic", "SkillQuest")
		addSkill(g.env, "SynSpare", "Epic")
		g.Progression.unlockAbility(player, "SynSpare", "SkillQuest")
		g.env.equip(player, 1, "SynRare")
		T.eq({ g.Skills.setPassive(player, 1, "SynCommon") }, { true })
		g.Progression.setProgress(player, 10, 0)
		T.eq({ g.Skills.setPassive(player, 6, "SynMythic") }, { true })
		g.Progression.setProgress(player, 1, 0)
		local details = Details.describe(player)
		local byId, applied = {}, {}
		for _, skill in details.skills do
			byId[skill.id] = skill
			for _, entry in skill.stats do
				table.insert(applied, { stat = entry.stat, kind = entry.kind, value = entry.applied })
				T.near(entry.applied, entry.full * skill.share, EPSILON)
				T.ok(entry.q >= 9500 and entry.q <= 10500)
			end
		end
		T.eq({ byId.SynRare.role, byId.SynRare.slot, byId.SynRare.share }, { "active", 1, 1 })
		T.eq({ byId.SynCommon.role, byId.SynCommon.slot, byId.SynCommon.share }, { "passive", 1, 0.2 })
		T.eq({ byId.SynMythic.role, byId.SynMythic.slot, byId.SynMythic.share }, { "passiveClosed", 6, 0 })
		T.eq({ byId.SynSpare.role, byId.SynSpare.slot, byId.SynSpare.share, byId.SynSpare.eligible }, { "none", nil, 0, true })
		T.eq({ byId.Fireball.eligible, #byId.Fireball.stats, byId.Fireball.role }, { false, 0, "none" }, "starter: no substats")
		T.eq(#byId.SynRare.stats, #rollOf(g, player, "SynRare").stats)
		local milestoneMods = {}
		for _, milestone in details.milestones do
			for _, modifier in milestone.modifiers do
				table.insert(milestoneMods, modifier)
			end
		end
		T.eq(g.Formulas.compute({ Substats = applied, CollectionMilestones = milestoneMods }), g.Stats.get(player), "applied values are what the game applies")
		local counts = g.Progression.getOwnedByRarity(player)
		for _, milestone in details.milestones do
			T.eq({ milestone.owned, milestone.reached, milestone.next }, { counts[milestone.rarity] or 0, math.floor((counts[milestone.rarity] or 0) / 10), 10 - (counts[milestone.rarity] or 0) % 10 }, milestone.rarity)
			T.eq(milestone.modifiers, g.SubstatMath.milestoneModifiers({ [milestone.rarity] = milestone.owned }, g.config, g.env.shared("Config.PlayerStats").Order))
		end
		T.eq(details.milestones[1].rarity, "Common")
		T.eq({ details.slots.level, details.slots.activeOpen, details.slots.passiveOpen, #details.slots.passiveLevels }, { 1, 2, 5, 20 })
		T.eq({ details.reroll.crystals, details.reroll.coins, details.reroll.saved, details.reroll.rev, details.reroll.costs.Rare, details.reroll.crystalCost }, { 3, 1234, true, 0, 500, 1 })
		local result = start(g, player, "SynRare", 0)
		local after = Details.describe(player)
		T.eq({ after.reroll.pending, after.reroll.rev, after.reroll.crystals }, { result.pending, 1, 2 }, "the pending of RerollService.get")
		local compare = after.reroll.compare
		T.eq({ compare.abilityId, compare.role, compare.share }, { "SynRare", "active", 1 })
		local currentById = {}
		for _, skill in after.skills do
			currentById[skill.id] = skill
		end
		T.eq(compare.current, currentById.SynRare.stats, "current = the values applied now")
		local expected = g.SubstatMath.rollModifiers({ stats = result.pending.candidate }, "Rare", 1, g.config)
		for index, entry in compare.candidate do
			T.near(entry.applied, expected[index].value, EPSILON, "candidate values computed on the server")
			T.eq(entry.q, result.pending.candidate[index].q)
		end

		g.env.advance(g.env.GameConfig.Skills.DetailsCooldown + 0.01)
		local viaRemote = g.env.invoke("GetSkillDetails", player, "ignored", {})
		T.eq({ viaRemote.ok, viaRemote.reroll.rev }, { true, 1 })
		T.eq(g.env.invoke("GetSkillDetails", player), { ok = false, reason = "TooFast" })
		T.eq(#g.env.takeErrors(), 0)
	end)

	T.test("GetSkillDetails never leaks the test pending with DevMode off", function()
		local g = gameWithSaved({
			unlocked = { SynCommon = true },
			rolls = { SynCommon = { v = 1, stats = { { stat = "Speed", q = 10000 } } } },
			testRolls = { TestMythic = { v = 1, stats = { { stat = "Damage", q = 10000 } } } },
			testPendingReroll = pendingRecord("TestMythic", "test-1"),
		}, 100, 1, function(env)
			env.GameConfig.DevMode = false
			env.GameConfig.Substats.DevModeOnly = false
		end)
		g.env.advance(2)
		local details = g.env.server("SkillDetailsService").describe(g.p[1])
		T.eq({ details.reroll.pending, details.reroll.unusable }, { nil, nil })
		for _, skill in details.skills do
			T.ok(skill.id ~= "TestMythic", "test skill not listed")
		end
	end)

	---------------------------------------------------------------- remote
	T.test("Reroll remote: hostile arguments are refused without spending; the rate limit is its own", function()
		local g = game(5000, 5)
		local player = g.p[1]
		local hostile = { false, true, 0, -1, 0 / 0, math.huge, "", "Start", "Get", string.rep("A", 100000), {}, { 1 }, player, T.Vector3.new(1, 0, 0) }
		table.insert(hostile, 1, nil)
		for i = 1, #hostile + 1 do
			for j = 1, #hostile + 1, 3 do
				local action = hostile[i]
				if action ~= "Get" and action ~= "Start" then
					local result = remote(g, player, action, hostile[j])
					T.eq({ result.ok, result.reason }, { false, "InvalidRequest" }, `#{i}, #{j}`)
				end
			end
		end
		for _, action in { "Start", "Accept", "Decline" } do
			for _, arg in { nil, 5, {}, "", string.rep("A", 101), player } do
				local result = remote(g, player, action, arg)
				T.eq({ result.ok, result.reason }, { false, "InvalidRequest" }, `{action} {tostring(arg)}`)
			end
		end
		T.eq(remote(g, player, "Accept", string.rep("A", 64)), { ok = false, reason = "NoPending" }, "64 chars is a possible txn")
		T.eq(remote(g, player, "Decline", string.rep("A", 65)).reason, "InvalidRequest")
		T.eq(wallet(g, player), { 5000, 5 }, "garbage spent nothing")
		T.eq(#g.env.takeErrors(), 0)

		local started = remote(g, player, "Start", "SynCommon", revision(g, player))
		T.eq(started.ok, true)
		g.env.advance(g.env.GameConfig.Skills.RerollCooldown + 0.01)
		T.eq(g.env.invoke("Reroll", player, "Get").pending, started.pending)
		T.eq(strip(g, g.env.invoke("Reroll", player, "Accept", started.pending.txn)), { ok = false, reason = "TooFast" })
		g.env.advance(g.env.GameConfig.Skills.EquipCooldown + 0.01)
		T.eq(g.env.invoke("SetPassive", player, 1, "SynRare"), { ok = true }, "not shared with the loadouts")
		for _ = 1, 20 do
			T.eq(g.env.invoke("Reroll", player, "Start", "SynRare").reason, "TooFast", "spam")
		end
		T.eq(wallet(g, player), { 4900, 4 })
		T.eq(remote(g, player, "Get").pending, started.pending)
		T.eq(remote(g, player, "Accept", started.pending.txn), { ok = true, confirmed = true })
		T.ok(#g.env.logs("REROLL_REFUSED") > 0, "refusals logged at debug level")
	end)
end
