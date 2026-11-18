-- Game Design V2, Phase 1 stage B and P-B: skill substats (one roll per owned
-- skill; 100% active, 20% passive in the Passive Loadout, 0 otherwise),
-- collection milestones (every 10 owned skills of one rarity, diminishing
-- returns), the system switch and the DevMode test skills of each rarity.
-- Skills named Syn* / TestA / TestB are synthetic catalog entries built from the
-- provisional Energy Blast; Test<Rarity> are the real DevMode test skills (D5).
return function(T)
	local EPSILON = 1e-9
	local RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
	local HIGH = 0.99999 -- env.random.force: last option of every draw
	local SOURCE_KEY = "u_1"

	-- Collectible synthetic skill of `rarity` in this env's catalog.
	local function addSkill(env, id: string, rarity: string?)
		local catalog = env.shared("Config.Abilities")
		local def = table.clone(catalog.EnergyBlast)
		def.provisional = nil
		def.name = id
		def.rarity = rarity
		catalog[id] = def
	end

	local function game(count: number, prepare: ((env: any) -> ())?)
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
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
			Data = env.server("PlayerDataService"),
			Formulas = env.server("Progression.StatFormulas"),
			SubstatMath = env.server("Progression.SubstatMath"),
			config = env.shared("Config.Substats"),
		}
	end

	-- Server started on a saved document whose `abilities` section is `abilities`.
	local function gameWithSaved(abilities: { [string]: any }, prepare: ((env: any) -> ())?)
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
		if prepare then
			prepare(env)
		end
		env.buildWorld()
		local document = env.server("Data.ProfileSchema").newDocument(1)
		document.abilities = abilities
		env.dataStore().data[SOURCE_KEY] = document
		env.startServer()
		return {
			env = env,
			p = { env.addPlayer(1) },
			Stats = env.server("PlayerStatsService"),
			Progression = env.server("ProgressionService"),
			Skills = env.server("SkillService"),
			Data = env.server("PlayerDataService"),
		}
	end

	local function saveNow(g)
		g.env.advance(g.env.GameConfig.Data.PrioritySaveDelay + g.env.GameConfig.Data.MinSaveInterval + 2)
		return g.env.dataStore().data[SOURCE_KEY]
	end

	-- Deterministic generator for the pure roller (the minimal standard LCG).
	local function seeded(seed: number)
		local state = seed
		local rng = {}
		function rng:NextInteger(min: number, max: number): number
			state = (state * 48271) % 2147483647
			return min + math.floor(state / 2147483647 * (max - min + 1))
		end
		return rng
	end

	-- What the stats must be, from the saved rolls and the roles (oracle built
	-- only from the pure formulas): roles[id] = "active" | "passive" | nil.
	local function expectedStats(g, player, roles: { [string]: string }, milestones: { any }?)
		local modifiers = {}
		for _, skill in g.Progression.getRolledSkills(player) do
			local share = if roles[skill.id] == "active" then 1 elseif roles[skill.id] == "passive" then g.config.PassiveShare else 0
			for _, modifier in g.SubstatMath.rollModifiers(skill.roll, skill.rarity, share, g.config) do
				table.insert(modifiers, modifier)
			end
		end
		return (g.Formulas.compute({ Substats = modifiers, CollectionMilestones = milestones or {} }))
	end

	local function differs(a, b): number
		local count = 0
		for stat, value in a do
			count += if math.abs(value - b[stat]) > EPSILON then 1 else 0
		end
		return count
	end

	---------------------------------------------------------------- config
	T.test("config holds the approved D1/D2 values, odds and switch (all PROVISIONAL)", function()
		local env = T.env()
		local config, stats, game = env.shared("Config.Substats"), env.shared("Config.PlayerStats"), env.shared("Config.GameConfig")
		local Formulas = env.server("Progression.StatFormulas")
		T.eq(config.Base, {
			MaxHealth = { kind = "percent", value = 0.05 },
			HealthRegen = { kind = "flat", value = 0.0002 },
			Damage = { kind = "flat", value = 0.02 },
			DamageReduction = { kind = "flat", value = 0.002 },
			Speed = { kind = "flat", value = 0.25 },
			CritChance = { kind = "flat", value = 0.001 },
			CritDamage = { kind = "flat", value = 0.02 },
		})
		for _, stat in stats.Order do
			local base = config.Base[stat]
			T.no(Formulas.checkModifier({ stat = stat, kind = base.kind, value = base.value }), stat)
		end
		local multipliers, odds = {}, {}
		for _, rarity in RARITIES do
			local rule = config.Rarities[rarity]
			multipliers[rarity] = rule.multiplier
			local total = 0
			odds[rarity] = {}
			for _, option in rule.counts do
				total += option.weight
				odds[rarity][option.count] = option.weight
				T.ok(option.count >= 1 and option.count <= #stats.Order, `{rarity}: {option.count} substats`)
			end
			T.eq(total, 100, `{rarity}: weights add up to 100`)
		end
		T.eq(multipliers, { Common = 1, Uncommon = 1.25, Rare = 1.5, Epic = 2, Legendary = 2.5, Mythic = 3 })
		T.eq(odds, {
			Common = { [1] = 100 },
			Uncommon = { [1] = 60, [2] = 40 },
			Rare = { [2] = 70, [3] = 30 },
			Epic = { [3] = 75, [4] = 25 },
			Legendary = { [4] = 80, [5] = 20 },
			Mythic = { [5] = 100 },
		})
		T.eq(config.Quality, { Min = 9500, Max = 10500, One = 10000 }, "95% to 105%, in ten-thousandths")
		T.eq({ config.PassiveShare, config.MilestoneStep, config.RuleVersion }, { 0.2, 10, 1 })
		T.eq(config.UnequippedShare, nil, "replaced by PassiveShare (contract 8.2)")
		T.eq(config.MilestoneReturns, { { upTo = 5, factor = 1 }, { upTo = 10, factor = 0.5 }, { factor = 0.25 } })
		local rarities = env.shared("Config.Rarities")
		for rarity in config.Rarities do
			T.ok(rarities[rarity], `{rarity} is an official rarity`)
		end
		T.eq(game.Substats, { Enabled = true, DevModeOnly = true }, "D8: on only in development for now")
	end)

	---------------------------------------------------------------- the pure roller
	T.test("roller (fixed seed): count by rarity odds, distinct stats, whole quality in range", function()
		local env = T.env()
		local Roller, config, order = env.server("Progression.SubstatRoller"), env.shared("Config.Substats"), env.shared("Config.PlayerStats").Order
		local ROLLS = 4000
		local TOLERANCE = 4 -- percentage points
		local rng = seeded(20261118)
		local seenStats, qualitySum, qualityCount, lowest, highest = {}, 0, 0, math.huge, -math.huge
		for _, rarity in RARITIES do
			local byCount = {}
			for _ = 1, ROLLS do
				local roll = Roller.roll(rng, rarity, config)
				T.eq(roll.v, config.RuleVersion)
				byCount[#roll.stats] = (byCount[#roll.stats] or 0) + 1
				local used = {}
				for _, entry in roll.stats do
					T.ok(table.find(order, entry.stat), `{rarity}: unknown stat {entry.stat}`)
					T.no(used[entry.stat], `{rarity}: {entry.stat} repeated in one roll`)
					used[entry.stat] = true
					seenStats[entry.stat] = true
					T.ok(entry.q % 1 == 0 and entry.q >= config.Quality.Min and entry.q <= config.Quality.Max, `{rarity}: quality {entry.q}`)
					qualitySum += entry.q
					qualityCount += 1
					lowest, highest = math.min(lowest, entry.q), math.max(highest, entry.q)
				end
			end
			for _, option in config.Rarities[rarity].counts do
				local percent = 100 * (byCount[option.count] or 0) / ROLLS
				T.ok(math.abs(percent - option.weight) <= TOLERANCE, `{rarity}: {option.count} substats in {percent}% of rolls, expected {option.weight}%`)
				byCount[option.count] = nil
			end
			T.eq(byCount, {}, `{rarity}: no count outside the table`)
		end
		T.eq(#Roller.roll(rng, "Common", config).stats, 1, "Common: always one")
		local mythic = Roller.roll(rng, "Mythic", config)
		T.eq(#mythic.stats, 5, "Mythic: always five different")
		for _, stat in order do
			T.ok(seenStats[stat], `{stat} can be rolled`)
		end
		T.near(qualitySum / qualityCount, 10000, 15, "uniform quality: mean near 100%")
		T.eq({ lowest, highest }, { 9500, 10500 }, "both ends of the range happen")
		T.eq(Roller.roll(rng, "Ancient", config), nil, "a rarity without a rule gives no roll")
	end)

	---------------------------------------------------------------- the pure formulas
	T.test("formulas: base x rarity multiplier x quality x share; a saved roll is read defensively", function()
		local env = T.env()
		local Math, config = env.server("Progression.SubstatMath"), env.shared("Config.Substats")
		local roll = { v = 1, stats = { { stat = "DamageReduction", q = 9500 }, { stat = "Speed", q = 10500 } } }
		local equipped = Math.rollModifiers(roll, "Epic", 1, config)
		T.eq(#equipped, 2)
		T.eq({ equipped[1].stat, equipped[1].kind, equipped[2].stat, equipped[2].kind }, { "DamageReduction", "flat", "Speed", "flat" })
		T.near(equipped[1].value, 0.002 * 2 * 0.95, EPSILON, "0.2 p.p. x 2 x 95%")
		T.near(equipped[2].value, 0.25 * 2 * 1.05, EPSILON)
		local passive = Math.rollModifiers(roll, "Epic", config.PassiveShare, config)
		T.near(passive[2].value, 0.25 * 2 * 1.05 * 0.2, EPSILON, "a fifth of the active value")

		local broken = { v = 1, stats = {
			{ stat = "Luck", q = 10000 }, -- unknown stat
			{ stat = "Damage", q = 20000 }, -- above the range: clamped
			{ stat = "Damage", q = 10000 }, -- repeated
			{ stat = "CritChance", q = "high" },
			"not an entry",
			{ stat = "MaxHealth", q = 9000.4 }, -- below the range: clamped
		} }
		local read = Math.rollModifiers(broken, "Common", 1, config)
		T.eq(#read, 2)
		T.near(read[1].value, 0.02 * 1.05, EPSILON, "quality clamped to 105%")
		T.near(read[2].value, 0.05 * 0.95, EPSILON, "quality clamped to 95%")
		for _, garbage in { nil, 5, {}, { stats = "x" } } do
			T.eq(Math.rollModifiers(garbage, "Common", 1, config), {})
		end
		T.eq(Math.rollModifiers(roll, "Ancient", 1, config), {}, "unknown rarity gives nothing")
	end)

	T.test("formulas: milestone weight is the sum of floor(owned / 10) x multiplier, on all seven stats", function()
		local env = T.env()
		local Math, config, order = env.server("Progression.SubstatMath"), env.shared("Config.Substats"), env.shared("Config.PlayerStats").Order
		T.eq(Math.milestoneWeight({}, config), 0)
		T.eq(Math.milestoneWeight({ Common = 9, Mythic = 9 }, config), 0)
		T.eq(Math.milestoneWeight({ Common = 10 }, config), 1)
		T.eq(Math.milestoneWeight({ Common = 29, Uncommon = 10, Mythic = 31 }, config), 2 + 1.25 + 9)
		-- diminishing returns per rarity: 1 up to 5 milestones, 0.5 from 6 to 10, 0.25 after
		for _, case in { { 5, 5 }, { 6, 5.5 }, { 10, 7.5 }, { 11, 7.75 }, { 30, 7.5 + 20 * 0.25 } } do
			T.eq(Math.milestoneFactor(case[1], config), case[2], `{case[1]} milestones`)
			T.near(Math.milestoneWeight({ Rare = case[1] * 10 + 9 }, config), case[2] * 1.5, EPSILON, `{case[1]} Rare milestones x 1.5`)
		end
		T.near(Math.milestoneWeight({ Common = 60, Mythic = 110 }, config), 5.5 * 1 + 7.75 * 3, EPSILON, "rarities are independent")
		local last = 0
		for count = 0, 500 do
			local weight = Math.milestoneWeight({ Epic = count }, config)
			T.ok(weight >= last, `one more skill never lowers the milestones ({count})`)
			last = weight
		end
		T.eq(Math.milestoneModifiers({ Rare = 9 }, config, order), {}, "no milestone, no modifiers")
		local modifiers = Math.milestoneModifiers({ Epic = 20 }, config, order) -- weight 4
		T.eq(#modifiers, 7)
		for index, stat in order do
			T.eq({ modifiers[index].stat, modifiers[index].kind }, { stat, config.Base[stat].kind })
			T.near(modifiers[index].value, config.Base[stat].value * 4, EPSILON, stat)
		end
	end)

	---------------------------------------------------------------- one roll per skill
	T.test("an obtained skill gets one roll, saved with priority: 100% active, 20% passive, 0 otherwise", function()
		local g = game(1, function(env)
			addSkill(env, "TestA", "Common")
		end)
		local player = g.p[1]
		local ACTIVE, PASSIVE = 100 * (1 + 0.05 * 0.95), 100 * (1 + 0.05 * 0.95 * 0.2)
		g.env.advance(g.env.GameConfig.Data.MinSaveInterval + 1)
		g.env.random.force = 0 -- Common: MaxHealth at 95%
		T.eq(g.Progression.unlockAbility(player, "TestA", "SkillQuest"), true)
		g.env.random.force = nil
		T.eq(g.Stats.get(player), g.Stats.get(nil), "owned, no role: 0%")
		g.env.advance(g.env.GameConfig.Data.PrioritySaveDelay + 2)
		local stored = g.env.dataStore().data[SOURCE_KEY].abilities
		T.eq(stored.rolls, { TestA = { v = 1, stats = { { stat = "MaxHealth", q = 9500 } } } }, "type and quality saved, never the value")

		for _ = 1, 3 do
			g.env.equip(player, 1, "TestA")
			T.near(g.Stats.get(player).MaxHealth, ACTIVE, EPSILON, "active: 100%")
			T.near(g.env.humanoid(player).MaxHealth, ACTIVE, EPSILON, "applied to the character")
			g.env.advance(0.3)
			T.eq({ g.Skills.setPassive(player, 4, "TestA") }, { true })
			T.near(g.Stats.get(player).MaxHealth, PASSIVE, EPSILON, "moved to a passive slot: 20%, not 120%")
			T.eq(g.Skills.getLoadout(player), {}, "it left the active slot")
			g.env.equip(player, 2, "TestA")
			T.near(g.Stats.get(player).MaxHealth, ACTIVE, EPSILON, "back to active: 100%")
			T.eq(g.Skills.getPassives(player), {}, "it left the passive slot")
			g.env.equip(player, 2, nil)
			T.eq(g.Stats.get(player), g.Stats.get(nil), "no role again: 0%")
		end
		T.eq(g.Progression.getRolledSkills(player)[1].roll, { v = 1, stats = { { stat = "MaxHealth", q = 9500 } } }, "moving never draws again")
		T.eq(#g.env.logs("SUBSTATS_ROLLED"), 1)
		T.eq(g.Progression.unlockAbility(player, "TestA", "BossDrop"), false, "a second copy does not exist")
		T.eq(#g.env.logs("SUBSTATS_ROLLED"), 1, "and draws nothing")
	end)

	T.test("a skill in a slot the level has not opened gives nothing until the slot opens", function()
		local g = game(1, function(env)
			addSkill(env, "TestA", "Common")
			addSkill(env, "TestB", "Common")
		end)
		local player = g.p[1]
		g.env.random.force = 0
		g.Progression.unlockAbility(player, "TestA", "SkillQuest")
		g.Progression.unlockAbility(player, "TestB", "SkillQuest")
		g.env.random.force = nil
		g.Progression.setProgress(player, 60, 0)
		g.env.equip(player, 3, "TestA") -- C opens at 30
		T.eq({ g.Skills.setPassive(player, 20, "TestB") }, { true }) -- the 20th passive opens at 60
		local both = 100 * (1 + 0.05 * 0.95 + 0.05 * 0.95 * 0.2)
		T.near(g.Stats.get(player).MaxHealth, both, EPSILON)
		g.Progression.setProgress(player, 10, 0) -- C and passive 20 close: their skills stay saved and give 0
		g.env.advance(0.1)
		T.eq(g.Stats.get(player), g.Stats.get(nil))
		T.eq(g.Skills.getPassives(player), { [20] = "TestB" }, "kept, not moved")
		T.eq(player:GetAttribute("Passives"), string.rep(";", 19), "the client sees no passive that gives something")
		g.Progression.setProgress(player, 60, 0)
		g.env.advance(0.1)
		T.near(g.Stats.get(player).MaxHealth, both, EPSILON, "both come back")
		T.eq(player:GetAttribute("Passives"), string.rep(";", 19) .. "TestB")
	end)

	T.test("rejoining never draws again; removing and granting the skill gives back the same roll", function()
		local g = game(1, function(env)
			addSkill(env, "TestA", "Mythic")
		end)
		local player = g.p[1]
		g.Progression.unlockAbility(player, "TestA", "SkillQuest")
		local roll = g.Progression.getRolledSkills(player)[1].roll
		T.eq(#roll.stats, 5)
		g.Skills.setPassive(player, 1, "TestA")
		local stats = g.Stats.get(player)
		T.ok(differs(stats, g.Stats.get(nil)) == 5, "five substats as a passive")
		g.env.random.force = HIGH -- any new draw would now differ
		for _ = 1, 3 do
			g.env.removePlayer(player)
			player = g.env.addPlayer(1)
			g.env.advance(0.1)
			T.eq(g.Progression.getRolledSkills(player)[1].roll, roll)
			T.eq(g.Stats.get(player), stats)
		end
		T.eq(g.Skills.getPassives(player), { [1] = "TestA" }, "the passive comes back after rejoining")
		T.eq(g.Progression.removeAbility(player, "TestA"), true)
		g.env.advance(0.1)
		T.eq(g.Stats.get(player), g.Stats.get(nil), "removed: no bonus")
		T.eq(g.Skills.getPassives(player), {}, "and out of the passives")
		T.eq(g.Progression.getRolledSkills(player), {})
		T.eq(g.Progression.grantAbilityAsAdmin(player, "TestA"), true)
		g.env.advance(0.1)
		T.eq(g.Stats.get(player), g.Stats.get(nil), "granted again: no role by itself")
		g.Skills.setPassive(player, 1, "TestA")
		T.eq(g.Progression.getRolledSkills(player)[1].roll, roll, "the kept roll comes back: no free reroll")
		T.eq(g.Stats.get(player), stats)
		T.eq(#g.env.logs("SUBSTATS_ROLLED"), 1)
	end)

	T.test("skills owned before the system was on get their roll once, on load; existing rolls are kept", function()
		local kept = { v = 1, stats = { { stat = "Damage", q = 10000 } } }
		local g = gameWithSaved({ unlocked = { TestA = true, TestB = true, Gone = true }, rolls = { TestA = kept } }, function(env)
			addSkill(env, "TestA", "Common")
			addSkill(env, "TestB", "Rare")
		end)
		local player = g.p[1]
		local rolled = g.Progression.getRolledSkills(player)
		T.eq({ #rolled, rolled[1].id, rolled[2].id }, { 2, "TestA", "TestB" })
		T.eq(rolled[1].roll, kept, "an existing roll is never drawn again")
		T.ok(#rolled[2].roll.stats >= 2 and #rolled[2].roll.stats <= 3, "a Rare roll")
		local stored = saveNow(g)
		T.eq(stored.abilities.rolls.TestA, kept)
		T.eq(stored.abilities.rolls.TestB, rolled[2].roll, "the new roll is saved")
		T.no(stored.abilities.rolls.Gone, "an unknown id gets no roll")
		T.eq(stored.abilities.unlocked, { TestA = true, TestB = true, Gone = true }, "and is still kept")

		g.env.removePlayer(player)
		player = g.env.addPlayer(1)
		g.env.advance(0.1)
		T.eq(g.Progression.getRolledSkills(player)[2].roll, rolled[2].roll, "drawn once")
		T.eq(#g.env.logs("SUBSTATS_ROLLED"), 1)
	end)

	---------------------------------------------------------------- the switch (D8)
	T.test("switch off: no roll drawn, no bonus applied, saved rolls untouched; turned on later, they are used", function()
		local kept = { v = 1, stats = { { stat = "Damage", q = 10000 } } }
		local saved = { unlocked = { TestA = true, TestB = true }, rolls = { TestA = kept } }
		for _, off in { { Enabled = false, DevMode = true }, { Enabled = true, DevMode = false } } do
			local label = `Enabled={off.Enabled} DevMode={off.DevMode}`
			local g = gameWithSaved(table.clone(saved), function(env)
				addSkill(env, "TestA", "Common")
				addSkill(env, "TestB", "Common")
				addSkill(env, "TestC", "Common")
				env.GameConfig.Substats.Enabled = off.Enabled
				env.GameConfig.DevMode = off.DevMode
			end)
			local player = g.p[1]
			T.eq(g.Progression.isSubstatSystemOn(), false, label)
			T.eq(g.Progression.unlockAbility(player, "TestC", "SkillQuest"), true, label)
			T.eq(g.Progression.getRolledSkills(player), {}, label)
			T.eq(g.Stats.get(player), g.Stats.get(nil), `{label}: no bonus at all`)
			local stored = saveNow(g)
			T.eq(stored.abilities.rolls, { TestA = kept }, `{label}: nothing drawn, nothing lost`)
			T.eq(#g.env.logs("SUBSTATS_ROLLED"), 0, label)
		end

		local g = gameWithSaved(table.clone(saved), function(env)
			addSkill(env, "TestA", "Common")
			addSkill(env, "TestB", "Common")
		end)
		T.eq(g.Progression.isSubstatSystemOn(), true)
		T.eq(g.Progression.getRolledSkills(g.p[1])[1].roll, kept)
		T.eq(#g.Progression.getRolledSkills(g.p[1]), 2, "the skill owned while it was off gets its roll now")
		T.eq({ g.Skills.setPassive(g.p[1], 1, "TestA") }, { true })
		T.near(g.Stats.get(g.p[1]).Damage, 0.02 * 0.2, EPSILON, "the kept roll gives its bonus")
	end)

	---------------------------------------------------------------- milestones
	T.test("milestones every 10 owned skills of one rarity (synthetic catalog of 30 per rarity), starter included", function()
		local PER_RARITY = 30
		local g = game(1, function(env)
			for _, rarity in RARITIES do
				for index = 1, PER_RARITY do
					addSkill(env, `Syn{rarity}{index}`, rarity)
				end
			end
		end)
		local player, config = g.p[1], g.config
		local weight = 0
		for _, rarity in RARITIES do
			local owned = if rarity == "Common" then 1 else 0 -- the starter Fireball is Common
			local index = 0
			while owned < PER_RARITY do
				index += 1
				T.eq(g.Progression.unlockAbility(player, `Syn{rarity}{index}`, "SkillQuest"), true)
				owned += 1
				if owned % config.MilestoneStep == 0 then
					weight += config.Rarities[rarity].multiplier
				end
				T.near(g.Stats.get(player).MaxHealth, 100 * (1 + 0.05 * weight), EPSILON, `{rarity}: {owned} owned`)
			end
		end
		T.eq(weight, 3 * (1 + 1.25 + 1.5 + 2 + 2.5 + 3))
		T.eq(g.Progression.getOwnedByRarity(player), { Common = 30, Uncommon = 30, Rare = 30, Epic = 30, Legendary = 30, Mythic = 30 })
		local stats = g.Stats.get(player)
		T.near(stats.HealthRegen, 0.0001 + 0.0002 * weight, EPSILON)
		T.near(stats.Damage, 0.02 * weight, EPSILON)
		T.near(stats.DamageReduction, 0.002 * weight, EPSILON)
		T.near(stats.Speed, 16 + 0.25 * weight, EPSILON)
		T.near(stats.CritChance, 0.001 * weight, EPSILON)
		T.near(stats.CritDamage, 1 + 0.02 * weight, EPSILON)

		T.eq(g.Progression.hasAbility(player, "EnergyBlast"), true)
		T.eq(g.Progression.getOwnedByRarity(player).Common, 30, "Energy Blast never counts")
		g.env.removePlayer(player)
		player = g.env.addPlayer(1)
		g.env.advance(0.1)
		T.eq(g.Stats.get(player), stats, "recomputed from what is owned, never summed again")
		g.Progression.removeAbility(player, "SynMythic1")
		g.env.advance(0.1)
		T.near(g.Stats.get(player).MaxHealth, 100 * (1 + 0.05 * (weight - 3)), EPSILON, "29 Mythic: two milestones")
	end)

	T.test("test skills count for milestones only in DevMode; equipping changes no count", function()
		local g = game(1, function(env)
			for index = 1, 8 do
				addSkill(env, `SynCommon{index}`, "Common")
			end
			env.GameConfig.Substats.DevModeOnly = false -- so that DevMode off still has the system on
		end)
		local player = g.p[1]
		for index = 1, 8 do
			g.Progression.unlockAbility(player, `SynCommon{index}`, "SkillQuest")
		end
		T.eq(g.Stats.get(player), g.Stats.get(nil), "8 + Fireball = 9 Common")
		T.eq(g.Progression.grantTestSkillsAsAdmin(player), 6)
		g.env.advance(0.1)
		T.near(g.Stats.get(player).MaxHealth, 105, EPSILON, "TestCommon is the 10th Common in DevMode")
		local before = g.Progression.getOwnedByRarity(player)
		g.env.equip(player, 1, "TestCommon")
		g.env.equip(player, 2, "SynCommon1")
		g.env.equip(player, 1, nil)
		T.eq(g.Progression.getOwnedByRarity(player), before, "equipping changes no count")
		T.eq(before.Common, 10)

		g.env.GameConfig.DevMode = false
		g.env.removePlayer(player)
		player = g.env.addPlayer(1)
		g.env.advance(0.1)
		T.eq(g.Progression.getOwnedByRarity(player).Common, 9, "a public build: test content never counts")
		T.eq(g.Progression.hasAbility(player, "TestCommon"), false)
	end)

	---------------------------------------------------------------- DevMode test skills (D5)
	T.test("test skills of the six rarities: granted by the owner panel in DevMode, rolls kept apart, real rules", function()
		local g = game(1)
		local player = g.p[1]
		local catalog = g.env.shared("Config.Abilities")
		for _, rarity in RARITIES do
			local def = catalog["Test" .. rarity]
			T.ok(def and def.provisional and def.substatTest and def.rarity == rarity, `Test{rarity} exists as DevMode test content`)
			T.eq(g.Progression.hasAbility(player, "Test" .. rarity), false, "not owned until granted")
		end
		T.no(catalog.EnergyBlast.substatTest, "Energy Blast stays out of the system")
		g.env.advance(g.env.GameConfig.Data.MinSaveInterval + 1)

		g.env.random.force = HIGH -- the largest count of every rarity
		T.eq({ g.Progression.grantTestSkillsAsAdmin(player) }, { 6 })
		g.env.random.force = nil
		T.eq({ g.Progression.grantTestSkillsAsAdmin(player) }, { 0, "AlreadyUnlocked" })
		local counts = {}
		for _, skill in g.Progression.getRolledSkills(player) do
			counts[skill.rarity] = #skill.roll.stats
		end
		T.eq(counts, { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 5 })
		T.eq(g.Progression.getUnlockedAbilities(player), {}, "never in the saved collection")
		T.eq(g.Stats.get(player), g.Stats.get(nil), "owned, no role: nothing")
		g.Progression.setProgress(player, 10, 0) -- six passive slots need level 10
		for slot, rarity in RARITIES do
			T.eq({ g.Skills.setPassive(player, slot, "Test" .. rarity) }, { true }, `Test{rarity} as passive {slot}`)
		end
		local passives = { TestCommon = "passive", TestUncommon = "passive", TestRare = "passive", TestEpic = "passive", TestLegendary = "passive", TestMythic = "passive" }
		T.eq(g.Stats.get(player), expectedStats(g, player, passives), "all six at 20%")
		g.env.equip(player, 1, "TestMythic")
		passives.TestMythic = "active"
		T.eq(g.Stats.get(player), expectedStats(g, player, passives), "the active one at 100%, moved out of the passives")
		T.eq(g.Skills.getPassives(player)[6], nil)

		for _, call in { function() return g.Progression.unlockAbility(player, "TestMythic", "SkillQuest") end, function() return g.Progression.grantAbilityAsAdmin(player, "TestMythic") end } do
			T.eq({ call() }, { false, "Provisional" }, "the normal entries never collect test content")
		end
		local stored = saveNow(g).abilities
		T.no(stored.rolls, "no production roll")
		local saved = {}
		for id in stored.testRolls do
			table.insert(saved, id)
		end
		table.sort(saved)
		T.eq(saved, { "TestCommon", "TestEpic", "TestLegendary", "TestMythic", "TestRare", "TestUncommon" })
	end)

	T.test("with DevMode off, test skills and their rolls do not exist for the game, and are kept", function()
		local testRoll = { v = 1, stats = { { stat = "Damage", q = 10000 } } }
		local g = gameWithSaved({ testRolls = { TestMythic = testRoll }, loadout = { s1 = "TestMythic" } }, function(env)
			env.GameConfig.DevMode = false
			env.GameConfig.Substats.DevModeOnly = false -- the system itself on: only the test content is off
		end)
		local player = g.p[1]
		T.eq(g.Progression.hasAbility(player, "TestMythic"), false)
		T.eq(g.Progression.getRolledSkills(player), {})
		T.eq(g.Stats.get(player), g.Stats.get(nil))
		T.eq({ g.Progression.grantTestSkillsAsAdmin(player) }, { 0, "DevModeOff" })
		for _, entry in g.Progression.getCollection(player) do
			T.ok(entry.id ~= "TestMythic", "not listed")
		end
		T.eq(saveNow(g).abilities.testRolls, { TestMythic = testRoll }, "test data is never erased")
	end)

	---------------------------------------------------------------- session without saving (D7)
	T.test("in a session without saving the roll lives only in memory", function()
		local env = T.env()
		env.world.config.isStudio = true
		addSkill(env, "TestA", "Epic")
		env.buildWorld()
		local store = env.dataStore()
		store.failing = "403: Cannot write to DataStore from studio if API access is not enabled."
		env.startServer()
		local player = env.addPlayer(1)
		env.advance(5)
		local Data, Progression, Stats = env.server("PlayerDataService"), env.server("ProgressionService"), env.server("PlayerStatsService")
		T.eq({ Data.isReady(player), Data.isPersistent(player) }, { true, false })
		T.eq(Progression.unlockAbility(player, "TestA", "SkillQuest"), true)
		T.ok(#Progression.getRolledSkills(player)[1].roll.stats >= 3, "rolled in memory")
		T.eq({ env.server("SkillService").setPassive(player, 1, "TestA") }, { true }, "a passive change is accepted in memory")
		local base, changed = Stats.get(nil), 0
		for stat, value in Stats.get(player) do
			changed += if value ~= base[stat] then 1 else 0
		end
		T.ok(changed >= 3, "three or more stats changed")
		env.advance(env.GameConfig.Data.PrioritySaveDelay + env.GameConfig.Data.AutosaveInterval + 2)
		T.eq(store.calls.UpdateAsync, 1, "nothing written: only the refused acquire")
		T.no(store.data[SOURCE_KEY], "no document")
		env.takeErrors()
	end)

	---------------------------------------------------------------- Passive Loadout (P-B, contract section 8)
	T.test("passive slots open with the level: 5 at 1, 10 at 10, 15 at 30, 20 at 60; closed or invalid slots are refused", function()
		local g = game(1, function(env)
			addSkill(env, "TestA", "Common")
		end)
		local player = g.p[1]
		g.Progression.unlockAbility(player, "TestA", "SkillQuest")
		T.eq(#g.env.GameConfig.Skills.PassiveSlotLevels, 20)
		for _, case in { { 1, 5 }, { 9, 5 }, { 10, 10 }, { 29, 10 }, { 30, 15 }, { 59, 15 }, { 60, 20 }, { 100, 20 } } do
			g.Progression.setProgress(player, case[1], 0)
			T.eq(g.Skills.getAvailablePassiveSlots(player), case[2], `level {case[1]}`)
		end
		g.Progression.setProgress(player, 1, 0)
		T.eq({ g.Skills.setPassive(player, 6, "TestA") }, { false, "SlotLocked" })
		for _, bad in { 0, 21, -1, 1.5, "1", 0 / 0, math.huge, true, {} } do
			T.eq({ g.Skills.setPassive(player, bad :: any, "TestA") }, { false, "InvalidSlot" }, tostring(bad))
		end
		T.eq({ g.Skills.setPassive(player, 5, "TestA") }, { true })
		T.eq(g.Skills.getPassives(player), { [5] = "TestA" })
	end)

	T.test("passive eligibility: owned, rolled, never a starter skill, Energy Blast or a test skill outside DevMode", function()
		local g = game(1, function(env)
			addSkill(env, "TestA", "Common")
			addSkill(env, "TestNoRarity", nil) -- collectible but without a rarity: no roll
		end)
		local player = g.p[1]
		T.eq({ g.Skills.setPassive(player, 1, "TestA") }, { false, "NotOwned" }, "not owned yet")
		g.Progression.unlockAbility(player, "TestA", "SkillQuest")
		g.Progression.unlockAbility(player, "TestNoRarity", "SkillQuest")
		for _, case in {
			{ "Fireball", "NotEligible" }, -- starter skill (P4)
			{ "EnergyBlast", "NotEligible" }, -- test projectile, owned by everyone in DevMode (P4)
			{ "TestNoRarity", "NotEligible" },
			{ "TestMythic", "NotOwned" }, -- test skill not granted
			{ "NoSuchSkill", "NotOwned" },
			{ "EmberCore", "NotOwned" }, -- a boss item, not a skill
			{ "", "NotOwned" },
			{ string.rep("A", 101), "NotOwned" },
			{ 5, "NotOwned" },
			{ {}, "NotOwned" },
		} do
			T.eq({ g.Skills.setPassive(player, 1, case[1] :: any) }, { false, case[2] }, tostring(case[1]))
		end
		T.eq(g.Skills.getPassives(player), {}, "nothing written by a refusal")
		T.eq({ g.Skills.setPassive(player, 1, "TestA") }, { true })
		T.eq(g.Progression.grantTestSkillsAsAdmin(player), 6)
		T.eq({ g.Skills.setPassive(player, 2, "TestMythic") }, { true }, "a granted test skill in DevMode")
	end)

	T.test("moving between active and passive is atomic, keeps every skill owned and never counts twice", function()
		local g = game(1, function(env)
			for _, id in { "TestA", "TestB", "TestC" } do
				addSkill(env, id, "Rare")
			end
		end)
		local player = g.p[1]
		for _, id in { "TestA", "TestB", "TestC" } do
			g.Progression.unlockAbility(player, id, "SkillQuest")
		end
		local function check(roles: { [string]: string }, label: string)
			T.eq(g.Stats.get(player), expectedStats(g, player, roles), label)
		end
		g.env.equip(player, 1, "TestA")
		T.eq({ g.Skills.setPassive(player, 1, "TestB") }, { true })
		check({ TestA = "active", TestB = "passive" }, "one active, one passive")
		T.eq({ g.Skills.setPassive(player, 2, "TestA") }, { true }, "the active skill moves to the passives")
		T.eq({ g.Skills.getLoadout(player), g.Skills.getPassives(player) }, { {}, { [1] = "TestB", [2] = "TestA" } })
		check({ TestA = "passive", TestB = "passive" }, "both passive")
		T.eq({ g.Skills.setPassive(player, 5, "TestA") }, { true }, "moved inside the passives")
		T.eq(g.Skills.getPassives(player), { [1] = "TestB", [5] = "TestA" })
		T.eq({ g.Skills.setPassive(player, 1, "TestC") }, { true }, "replacing: TestB loses its slot, not the skill")
		T.eq(g.Skills.getPassives(player), { [1] = "TestC", [5] = "TestA" })
		T.eq(g.Progression.hasAbility(player, "TestB"), true)
		check({ TestA = "passive", TestC = "passive" }, "the replaced skill gives 0")
		g.env.equip(player, 2, "TestC")
		T.eq({ g.Skills.getLoadout(player), g.Skills.getPassives(player) }, { { [2] = "TestC" }, { [5] = "TestA" } }, "equip is symmetric")
		check({ TestA = "passive", TestC = "active" }, "after equip")
		T.eq({ g.Skills.setPassive(player, 5, nil) }, { true }, "nil empties the slot")
		check({ TestC = "active" }, "after emptying")
		T.eq(g.Progression.getUnlockedAbilities(player), { "TestA", "TestB", "TestC" }, "no skill ever left the collection")
		T.eq(player:GetAttribute("Loadout"), ";TestC;;")
		g.env.advance(g.env.GameConfig.Data.PrioritySaveDelay + g.env.GameConfig.Data.MinSaveInterval + 2)
		local stored = g.env.dataStore().data[SOURCE_KEY].abilities
		T.eq({ stored.loadout, stored.passives }, { { s2 = "TestC" }, {} }, "saved")
	end)

	T.test("the loadouts cannot change during an active encounter (setPassive and equip)", function()
		local g = game(1, function(env)
			addSkill(env, "TestA", "Common")
			addSkill(env, "TestB", "Common")
		end)
		local player = g.p[1]
		g.Progression.unlockAbility(player, "TestA", "SkillQuest")
		g.Progression.unlockAbility(player, "TestB", "SkillQuest")
		T.eq({ g.Skills.setPassive(player, 1, "TestA") }, { true })
		local before = g.Stats.get(player)
		assert(g.env.summon(player).ok)
		T.ok(g.env.arenaBoss(player) ~= nil, "taking part")
		for _, args in { { 2, "TestB" }, { 1, nil }, { 1, "TestB" } } do
			T.eq({ g.Skills.setPassive(player, args[1], args[2]) }, { false, "InCombat" })
		end
		g.env.advance(1)
		T.eq(g.env.invoke("EquipSkill", player, 1, "TestA"), { ok = false, reason = "InCombat" })
		T.eq({ g.Skills.getPassives(player), g.Stats.get(player) }, { { [1] = "TestA" }, before }, "nothing changed")
	end)

	T.test("SetPassive remote: hostile arguments are refused, and the rate limit is shared with EquipSkill", function()
		local g = game(1, function(env)
			addSkill(env, "TestA", "Common")
		end)
		local player = g.p[1]
		g.Progression.unlockAbility(player, "TestA", "SkillQuest")
		local hostile = { false, true, 0, -1, 21, 1.5, 0 / 0, math.huge, "", "1", string.rep("A", 100000), {}, { 1 }, player, T.Vector3.new(1, 0, 0) }
		table.insert(hostile, 1, nil)
		for i = 1, #hostile + 1 do
			for j = 1, #hostile + 1, 2 do
				g.env.advance(g.env.GameConfig.Skills.EquipCooldown + 0.01)
				local result = g.env.invoke("SetPassive", player, hostile[i], hostile[j])
				T.ok(type(result) == "table" and type(result.reason) == "string" or (result.ok == true and hostile[i] ~= nil), `#{i}, #{j}`)
				T.eq(#g.env.takeErrors(), 0, `server error for #{i}, #{j}`)
			end
		end
		T.eq(g.Skills.getPassives(player), {}, "garbage wrote nothing")
		g.env.advance(1)
		T.eq(g.env.invoke("SetPassive", player, 1, "TestA"), { ok = true })
		T.eq(g.env.invoke("EquipSkill", player, 1, "TestA"), { ok = false, reason = "TooFast" }, "one change per cooldown, either kind")
		g.env.advance(g.env.GameConfig.Skills.EquipCooldown + 0.01)
		T.eq(g.env.invoke("EquipSkill", player, 1, "TestA"), { ok = true })
		T.eq(g.env.invoke("SetPassive", player, 2, "TestA"), { ok = false, reason = "TooFast" })
		T.eq(#g.env.logs("SKILL_PASSIVE_REFUSED") > 0, true, "refusals are logged at debug level")
	end)

	T.test("with the system off, passives are refused and give nothing; with DevMode off, test passives stay saved and give 0", function()
		local g = gameWithSaved({ unlocked = { TestA = true }, rolls = { TestA = { v = 1, stats = { { stat = "Damage", q = 10000 } } } }, passives = { p1 = "TestA" } }, function(env)
			addSkill(env, "TestA", "Common")
			env.GameConfig.Substats.Enabled = false
		end)
		local Skills = g.env.server("SkillService")
		local player = g.p[1]
		T.eq(g.Stats.get(player), g.Stats.get(nil))
		T.eq({ Skills.setPassive(player, 2, "TestA") }, { false, "SystemOff" })
		T.eq(Skills.getPassives(player), { [1] = "TestA" }, "kept")

		local testRoll = { v = 1, stats = { { stat = "Damage", q = 10000 } } }
		local h = gameWithSaved({ testRolls = { TestMythic = testRoll }, passives = { p1 = "TestMythic" } }, function(env)
			env.GameConfig.DevMode = false
			env.GameConfig.Substats.DevModeOnly = false
		end)
		local HSkills = h.env.server("SkillService")
		T.eq(h.Stats.get(h.p[1]), h.Stats.get(nil), "a test passive gives nothing in production")
		T.eq({ HSkills.setPassive(h.p[1], 2, "TestMythic") }, { false, "NotOwned" })
		h.env.advance(h.env.GameConfig.Data.PrioritySaveDelay + h.env.GameConfig.Data.AutosaveInterval + 2)
		T.eq(h.env.dataStore().data[SOURCE_KEY].abilities.passives, { p1 = "TestMythic" }, "never erased")
	end)

	T.test("milestones with diminishing returns in the game: 5, 6, 10 and 11 Common milestones, never lower", function()
		local COUNT = 110
		local g = game(1, function(env)
			for index = 1, COUNT do
				addSkill(env, `SynCommon{index}`, "Common")
			end
		end)
		local player = g.p[1]
		local last = 100
		local expected = { [50] = 5, [60] = 5.5, [100] = 7.5, [110] = 7.75 }
		for index = 1, COUNT - 1 do -- with the starter Fireball: 110 Common
			g.Progression.unlockAbility(player, `SynCommon{index}`, "SkillQuest")
			local maxHealth = g.Stats.get(player).MaxHealth
			T.ok(maxHealth >= last - EPSILON, `{index + 1} Common: never lower`)
			last = maxHealth
			local weight = expected[index + 1]
			if weight then
				T.near(maxHealth, 100 * (1 + 0.05 * weight), EPSILON, `{index + 1} Common`)
			end
		end
		T.near(g.Stats.get(player).Speed, 16 + 0.25 * 7.75, EPSILON)
	end)
end
