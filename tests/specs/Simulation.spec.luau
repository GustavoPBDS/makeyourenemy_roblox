-- Stage E simulation (tools/sim) against the runtime: the simulator owns no
-- substat value and no formula, and for a real player (skills, rolls drawn by
-- the game, active and passive loadouts, slots opening and closing with the
-- level, milestones with diminishing returns, DevMode test skills) it gives the
-- same final stats as PlayerStatsService. If this fails, the balance reports
-- are out of date with the game. Syn* skills are synthetic catalog entries
-- (Energy Blast clones).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

return function(T)
	local EPSILON = 1e-9
	local Model = luau.load(fs.readFile("tools/sim/model.luau"), { debugName = "tools/sim/model.luau" })()
	local Params = luau.load(fs.readFile("tools/sim/params.luau"), { debugName = "tools/sim/params.luau" })()
	local PModel = luau.load(fs.readFile("tools/sim/progression_model.luau"), { debugName = "tools/sim/progression_model.luau" })()
	local H = luau.load(fs.readFile("tools/sim/progression_params.luau"), { debugName = "tools/sim/progression_params.luau" })()
	-- read here: file reads yield, and a test body must not
	local EModel = luau.load(fs.readFile("tools/sim/economy_model.luau"), { debugName = "tools/sim/economy_model.luau" })()
	local EH = luau.load(fs.readFile("tools/sim/economy_params.luau"), { debugName = "tools/sim/economy_params.luau" })()

	local function runtime(env)
		return {
			Roller = env.server("Progression.SubstatRoller"),
			Math = env.server("Progression.SubstatMath"),
			Formulas = env.server("Progression.StatFormulas"),
			Config = env.shared("Config.Substats"),
			PlayerStats = env.shared("Config.PlayerStats"),
			GameConfig = env.shared("Config.GameConfig"),
		}
	end

	T.test("params hold only hypotheses: no copy of a runtime substat value, share or slot table", function()
		for _, key in { "Base", "BaseCommon", "Rarity", "Quality", "QualityMin", "QualityMax", "QualityOne", "UnequippedShare", "PassiveShare", "MilestoneStep", "MilestoneReturns", "PassiveSlotLevels", "SlotLevels", "Reroll", "RerollCoins", "RerollCrystals" } do
			T.eq(Params[key], nil, `tools/sim/params.luau must not define {key}: read the runtime`)
		end
		local env = T.env()
		local config = env.shared("Config.Substats")
		for _, rarity in Params.Rarities do
			T.ok(config.Rarities[rarity] ~= nil, `simulated rarity {rarity} exists in Config/Substats`)
			T.ok(config.Reroll.Coins[rarity] ~= nil, `runtime reroll cost for {rarity}`)
		end
	end)

	T.test("the simulator's generator fits the roller's Random contract (whole, inclusive, reproducible)", function()
		local a, b = Model.rng(42), Model.rng(42)
		local seen = {}
		for _ = 1, 2000 do
			local value = a:NextInteger(3, 7)
			T.eq(value, b:NextInteger(3, 7), "same seed, same sequence")
			T.ok(value >= 3 and value <= 7 and value == math.floor(value), "whole and inside [min, max]")
			seen[value] = true
		end
		T.eq(seen, { [3] = true, [4] = true, [5] = true, [6] = true, [7] = true }, "both ends reachable")
		local env = T.env()
		local rt = runtime(env)
		local roll = Model.collection(rt, Model.rng(7), 1, { 0, 0, 0, 0, 0, 1 }, Params.Rarities)[1]
		T.eq(roll.rarity, "Mythic")
		T.eq(#roll.roll.stats, 5, "drawn by the real roller with the Mythic rule")
	end)

	T.test("slots by level come from the runtime (2/5, 2/10, 3/15, 4/20)", function()
		local rt = runtime(T.env())
		for level, expected in { [1] = { 2, 5 }, [9] = { 2, 5 }, [10] = { 2, 10 }, [30] = { 3, 15 }, [59] = { 3, 15 }, [60] = { 4, 20 } } do
			T.eq({ Model.slotsAt(rt, level) }, expected, `level {level}`)
		end
	end)

	T.test("the model gives the game's final stats for a real player: loadouts, closed slots, milestones, test skills", function()
		local env = T.env()
		local catalog = env.shared("Config.Abilities")
		local owned = { Common = 62, Rare = 3, Mythic = 2 } -- 62 + Fireball = 6 Common milestones: the 6th at 50%
		for rarity, count in owned do
			for index = 1, count do
				local def = table.clone(catalog.EnergyBlast)
				def.provisional = nil
				def.name = `Syn{rarity}{index}`
				def.rarity = rarity
				catalog[`Syn{rarity}{index}`] = def
			end
		end
		env.boot({ ai = false })
		local player = env.addPlayer(1)
		local Progression = env.server("ProgressionService")
		local Stats = env.server("PlayerStatsService")
		local Skills = env.server("SkillService")
		local rt = runtime(env)

		for rarity, count in owned do
			for index = 1, count do
				assert(Progression.unlockAbility(player, `Syn{rarity}{index}`, "SkillQuest"))
			end
		end
		local function change(ok, reason)
			T.eq({ ok, reason }, { true, nil })
			env.advance(rt.GameConfig.Skills.EquipCooldown + 0.01)
		end
		change(Skills.setPassive(player, 1, "SynRare1"))
		change(Skills.setPassive(player, 2, "SynCommon5"))
		change(Skills.setPassive(player, 3, "SynMythic2"))
		change(Skills.equip(player, 1, "SynMythic1"))
		change(Skills.equip(player, 2, "SynCommon3"))

		local starters = {}
		for _, def in catalog do
			if def.starter and rt.Config.Rarities[def.rarity] then
				starters[def.rarity] = (starters[def.rarity] or 0) + 1
			end
		end

		-- Roles as the model sees them: active = in the loadout the level opens;
		-- passive = in a passive slot the level opens and not active; others none.
		local function check(label: string)
			local _, openPassives = Model.slotsAt(rt, Progression.getLevel(player))
			local role = {}
			for slot, id in Skills.getPassives(player) do
				if slot <= openPassives then
					role[id] = "passive"
				end
			end
			for _, id in Skills.getLoadout(player) do
				role[id] = "active"
			end
			local skills, assignment = {}, {}
			for index, skill in Progression.getRolledSkills(player) do
				skills[index] = { rarity = skill.rarity, roll = skill.roll }
				assignment[index] = role[skill.id]
			end
			local opts = { system = "passive", share = rt.Config.PassiveShare, starters = starters }
			local expected = rt.Formulas.compute(Model.sources(rt, skills, assignment, opts))
			local actual = Stats.get(player)
			for _, stat in rt.PlayerStats.Order do
				T.near(actual[stat], expected[stat], EPSILON, `{label}: {stat}`)
			end
			return skills
		end

		T.eq(#check("2 active, 3 passive, 62 with no role"), 67)
		change(Skills.setPassive(player, 4, "SynCommon3")) -- an active skill moved to the passives (P1)
		T.eq(Skills.getLoadout(player)[2], nil)
		check("after moving an active skill to a passive slot")
		T.eq(Progression.setProgress(player, 10, 0), true)
		change(Skills.setPassive(player, 8, "SynRare2"))
		check("level 10: a passive in slot 8")
		T.eq(Progression.setProgress(player, 1, 0), true)
		T.eq(Skills.getPassives(player)[8], "SynRare2", "a closed slot keeps its skill")
		check("level 1 again: slot 8 closed gives nothing")
		T.eq(Progression.grantTestSkillsAsAdmin(player), 6)
		change(Skills.setPassive(player, 5, "TestLegendary"))
		check("with the six DevMode test skills, one of them passive")
		change(Skills.equip(player, 1, nil))
		check("after unequipping: the skill gives 0")

		-- the simulator charges what RerollService charges (one attempt on a passive Mythic)
		local Data = env.server("PlayerDataService")
		local Reroll = env.server("RerollService")
		Data.addCoins(player, 50000)
		Data.addResource(player, rt.Config.Reroll.Resource, 2)
		local before = { Data.getCoins(player), Data.getResource(player, rt.Config.Reroll.Resource) }
		local result, done = nil, false
		env.scheduler.task.spawn(function()
			-- the revision the player last saw (S2, contract 9.8)
			local rev = env.server("Data.ProfileSchema").rerollRevision(Data.getSection(player, "abilities"))
			result = Reroll.start(player, "SynMythic2", rev)
			done = true
		end)
		for _ = 1, 400 do
			if done then
				break
			end
			env.advance(0.25)
		end
		T.eq({ done, result and result.ok }, { true, true }, "the real reroll started")
		local mythic
		for _, skill in Progression.getRolledSkills(player) do
			if skill.id == "SynMythic2" then
				mythic = { rarity = skill.rarity, roll = skill.roll }
			end
		end
		local coins, crystals = Model.reroll(rt, Model.rng(1), { mythic }, { "passive" }, { passive = true }, 1, Model.weights(rt, {}, "power"), Model.rerollCosts(rt))
		T.eq({ before[1] - Data.getCoins(player), before[2] - Data.getResource(player, rt.Config.Reroll.Resource) }, { coins, crystals }, "same coins and crystals per attempt")
	end)

	T.test("an owned skill with no role gives 0; a passive one gives SubstatMath at PassiveShare", function()
		local env = T.env()
		local rt = runtime(env)
		local skills = Model.collection(rt, Model.rng(3), 60, { 40, 25, 17, 10, 6, 2 }, Params.Rarities)
		local opts = { system = "passive", share = rt.Config.PassiveShare, starters = {} }
		for _, method in { "random", "power", "damage", "crit", "survival", "speed" } do
			local assignment = Model.select(rt, Model.rng(5), skills, 4, 20, method, opts)
			local count = { active = 0, passive = 0 }
			for _, role in assignment do
				count[role] += 1
			end
			T.eq(count, { active = 4, passive = 20 }, method)
		end
		local sources = Model.sources(rt, skills, {}, opts)
		T.eq({ #sources.Active, #sources.Inactive }, { 0, 0 }, "nothing chosen: only the milestones remain")
		local one = { skills[1] }
		local passive = Model.sources(rt, one, { "passive" }, opts)
		for _, modifier in rt.Math.rollModifiers(one[1].roll, one[1].rarity, rt.Config.PassiveShare, rt.Config) do
			T.near(Model.contribution(passive.Inactive, modifier.stat), modifier.value, EPSILON, modifier.stat)
		end
	end)

	T.test("milestones: the runtime gives the approved curve; alternative configs run on the real formulas", function()
		local env = T.env()
		local rt = runtime(env)
		local order = rt.PlayerStats.Order
		local base = rt.Config.Base.Damage.value
		local common, mythic = rt.Config.Rarities.Common.multiplier, rt.Config.Rarities.Mythic.multiplier
		local function damage(model: any, counts: { [string]: number }): number
			local opts = { system = "passive", share = model.Config.PassiveShare, starters = counts }
			return Model.contribution(Model.sources(model, {}, {}, opts).Milestones, "Damage")
		end
		local function runtimeDamage(counts: { [string]: number }): number
			return Model.contribution(rt.Math.milestoneModifiers(counts, rt.Config, order), "Damage")
		end
		-- P3 in the runtime: 1-5 at 100%, 6-10 at 50%, 11+ at 25%, per rarity
		T.near(runtimeDamage({ Common = 120 }), 8 * base * common, EPSILON, "5 x 1 + 5 x 0.5 + 2 x 0.25")
		T.near(runtimeDamage({ Common = 50, Mythic = 30 }), (5 * common + 3 * mythic) * base, EPSILON, "up to 5 per rarity: full value")
		T.near(damage(rt, { Common = 120 }), runtimeDamage({ Common = 120 }), EPSILON, "the model takes the runtime milestones as they are")
		local last = 0
		for count = 0, 200, 10 do
			local value = damage(rt, { Rare = count })
			T.ok(value >= last - EPSILON, `a new milestone never lowers the total ({count})`)
			last = value
		end

		local variants = {}
		for _, variant in Params.MilestoneVariants do
			variants[variant.id] = variant
		end
		local linear = Model.withConfig(rt, variants["Linear 100%"].config)
		local half = Model.withConfig(rt, variants["Linear 50%"].config)
		T.near(damage(linear, { Common = 120 }), 12 * base * common, EPSILON, "linear: every milestone at 100%")
		T.near(damage(half, { Common = 120 }), 6 * base * common, EPSILON, "linear 50%")
		T.eq(Model.withConfig(rt, nil), rt, "no overrides: the runtime itself")
		T.near(runtimeDamage({ Common = 120 }), 8 * base * common, EPSILON, "the runtime config was not changed by the copies")

		-- the future quality hypothesis draws with the real roller on the copy
		local wide = Model.withConfig(rt, Params.QualityVariants[2].config)
		local low, high = math.huge, -math.huge
		for _, skill in Model.collection(wide, Model.rng(11), 400, { 1, 1, 1, 1, 1, 1 }, Params.Rarities) do
			for _, entry in skill.roll.stats do
				low, high = math.min(low, entry.q), math.max(high, entry.q)
			end
		end
		T.ok(low < rt.Config.Quality.Min and high > rt.Config.Quality.Max, "rolls outside 9500-10500 only on the hypothetical copy")
		T.eq({ rt.Config.Quality.Min, rt.Config.Quality.Max }, { 9500, 10500 }, "the runtime range stays 9500-10500")
	end)
	T.test("progression simulation (Phase 2): hypotheses only; XP, curve, MXP and scaling read from the runtime", function()
		for _, key in { "Anchors", "Xp", "CategoryMult", "RefRate", "Sources", "Buffs", "Base", "Scaling", "WindDodgeWindow" } do
			T.eq(H[key], nil, `tools/sim/progression_params.luau must not define {key}: read the runtime`)
		end
		local env = T.env()
		env.buildWorld()
		local rt = {
			LevelMath = env.server("Progression.LevelMath"),
			MasteryMath = env.server("Mastery.MasteryMath"),
			MasterySources = env.server("Mastery.MasterySources"),
			Mastery = env.shared("Config.Mastery"),
			Progression = env.shared("Config.Progression"),
			Reward = env.server("RewardConfig"),
			scale = env.server("EncounterScaling").compute,
		}
		-- XP of a win = the RewardService inputs; a change in the runtime config shows up
		T.eq(PModel.xpPerWin(rt, "Ascended"), math.floor(rt.Reward.Xp.Base * rt.Reward.Xp.CategoryMult.Ascended))
		rt.Reward.Xp.CategoryMult.Ascended = 2
		T.eq(PModel.xpPerWin(rt, "Ascended"), rt.Reward.Xp.Base * 2)
		-- hours at a constant rate = the runtime curve / rate
		local total = 0
		for level = 1, 59 do
			total += rt.LevelMath.xpToNext(level)
		end
		T.ok(math.abs(PModel.hoursToLevel(rt, 60, function()
			return 1000
		end) - total / 1000) < 1e-9)
		T.eq(PModel.masteryHours(rt, 50, 1000), rt.MasteryMath.cum(50) / 1000)
		-- MXP of a fight = the runtime source rules on the same fact
		local _, direct = rt.MasterySources.fromDamage({ element = "Fire", amount = 1, normalized = H.ElementShare, category = "Enhanced" }, {}, 0)
		T.eq(PModel.mxpPerFight(rt, { ElementShare = H.ElementShare, FinalBlowShare = 0, LossDamage = H.LossDamage }, "Enhanced", true, "Fire"), direct)
		-- relative strength uses the real boss scaling
		T.eq(PModel.strength(rt, 5), 5 / (rt.scale(5)))
	end)
	T.test("economy simulation (Phase 3): hypotheses only; coins read from the runtime; the approved daily cycle", function()
		for _, key in { "Coins", "Base", "PerHealth", "PerItemRarity", "Xp", "DropChance", "Pity", "Reroll", "Categories", "StageMix", "Profiles" } do
			T.eq(EH[key], nil, `tools/sim/economy_params.luau must not define {key}: read the runtime or progression_params`)
		end
		local env = T.env()
		local rt = {
			Reward = env.server("RewardConfig"),
			BossBuilder = env.server("BossBuilder"),
			Items = env.shared("Config.Items"),
			Game = env.shared("Config.GameConfig"),
		}
		-- today's coins = the RewardService formula over the real boss config
		local ids = EH.Composition.Early
		local config = rt.BossBuilder.buildConfig(rt.Game.DefaultFamily, ids)
		local expected = rt.Reward.Coins.Base + config.maxHealth * rt.Reward.Coins.PerHealth
		for _, id in ids do
			expected += rt.Reward.Coins.PerItemRarity[rt.Items[id].rarity]
		end
		T.eq(EModel.currentCoins(rt, ids), math.floor(expected))
		rt.Reward.Coins.Base += 100
		T.eq(EModel.currentCoins(rt, ids), math.floor(expected) + 100, "a runtime change shows up in the report")
		-- the cycle: every day played = a crystal every 7 days; never playing = none;
		-- missing more than MaxMissed days after starting resets
		local always = EModel.cycle(EH, 1, 70, 1)
		T.eq({ always.cycles, always.resets }, { 10, 0 })
		local never = EModel.cycle(EH, 0, 70, 1)
		T.eq({ never.cycles, never.resets }, { 0, 0 }, "no missed day counts before the cycle starts")
	end)
end
