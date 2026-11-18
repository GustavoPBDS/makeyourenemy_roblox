-- Stage E simulation (tools/sim) against the runtime: the simulator owns no
-- substat value and no formula, and for a real player (skills, rolls drawn by
-- the game, loadout, milestones, DevMode test skills) it gives the same final
-- stats as PlayerStatsService. If this fails, the balance report is out of date
-- with the game. Syn* skills are synthetic catalog entries (Energy Blast clones).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

return function(T)
	local EPSILON = 1e-9
	local Model = luau.load(fs.readFile("tools/sim/model.luau"), { debugName = "tools/sim/model.luau" })()
	local Params = luau.load(fs.readFile("tools/sim/params.luau"), { debugName = "tools/sim/params.luau" })()

	local function runtime(env)
		return {
			Roller = env.server("Progression.SubstatRoller"),
			Math = env.server("Progression.SubstatMath"),
			Formulas = env.server("Progression.StatFormulas"),
			Config = env.shared("Config.Substats"),
			PlayerStats = env.shared("Config.PlayerStats"),
		}
	end

	T.test("params hold only hypotheses: no copy of a runtime substat value", function()
		for _, key in { "Base", "BaseCommon", "Rarity", "Quality", "QualityMin", "QualityMax", "QualityOne", "UnequippedShare", "MilestoneStep" } do
			T.eq(Params[key], nil, `tools/sim/params.luau must not define {key}: read Config/Substats`)
		end
		local env = T.env()
		local config = env.shared("Config.Substats")
		for _, rarity in Params.Rarities do
			T.ok(config.Rarities[rarity] ~= nil, `simulated rarity {rarity} exists in Config/Substats`)
			T.ok(Params.RerollCoins[rarity] ~= nil, `reroll cost for {rarity}`)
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

	T.test("the model gives the game's final stats for a real player: rolls, loadout, milestones, test skills", function()
		local env = T.env()
		local catalog = env.shared("Config.Abilities")
		local owned = { Common = 12, Rare = 3, Mythic = 2 }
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
		env.equip(player, 1, "SynMythic1")
		env.equip(player, 2, "SynCommon3")
		-- Passive Loadout (contract section 8): once the runtime has it, the model
		-- must follow it (active 100%, passive PassiveShare, others 0).
		local passiveSystem = rt.Config.PassiveShare ~= nil
		if passiveSystem then
			T.eq({ Skills.setPassive(player, 1, "SynRare1") }, { true })
			T.eq({ Skills.setPassive(player, 2, "SynCommon5") }, { true })
		end

		local starters = {}
		for _, def in catalog do
			if def.starter and rt.Config.Rarities[def.rarity] then
				starters[def.rarity] = (starters[def.rarity] or 0) + 1
			end
		end

		local function check(label: string)
			local skills, assignment = {}, {}
			local role = {}
			if passiveSystem then
				for _, id in Skills.getPassives(player) do
					role[id] = "passive"
				end
			end
			for _, id in Skills.getLoadout(player) do
				role[id] = "active"
			end
			for index, skill in Progression.getRolledSkills(player) do
				skills[index] = { rarity = skill.rarity, roll = skill.roll }
				assignment[index] = role[skill.id]
			end
			local opts = if passiveSystem
				then { system = "passive", share = rt.Config.PassiveShare, starters = starters }
				else { system = "current", share = rt.Config.UnequippedShare, starters = starters }
			local expected = rt.Formulas.compute(Model.sources(rt, skills, assignment, opts))
			local actual = Stats.get(player)
			for _, stat in rt.PlayerStats.Order do
				T.near(actual[stat], expected[stat], EPSILON, `{label}: {stat}`)
			end
			return skills
		end

		local skills = check("production skills")
		T.eq(#skills, 17)
		T.eq(Progression.grantTestSkillsAsAdmin(player), 6)
		check("with the six DevMode test skills")
		env.equip(player, 2, nil)
		check("after unequipping")
	end)

	T.test("hypothetical systems are expressed only through shares: roles are disjoint and bounded", function()
		local env = T.env()
		local rt = runtime(env)
		local skills = Model.collection(rt, Model.rng(3), 60, { 40, 25, 17, 10, 6, 2 }, Params.Rarities)
		local opts = { system = "passive", share = Params.PassiveShare, starters = {} }
		for _, method in { "random", "power", "damage", "crit", "survival", "speed" } do
			local assignment = Model.select(rt, Model.rng(5), skills, 4, 20, method, opts)
			local count = { active = 0, passive = 0 }
			for _, role in assignment do
				count[role] += 1
			end
			T.eq(count, { active = 4, passive = 20 }, method)
		end
		-- passive system with nothing selected: only the milestones remain
		local sources = Model.sources(rt, skills, {}, opts)
		T.eq({ #sources.Active, #sources.Inactive }, { 0, 0 })
		-- current system with the runtime share: an unequipped skill gives SubstatMath at that share
		local one = { skills[1] }
		local share = rt.Config.PassiveShare or rt.Config.UnequippedShare
		local current = Model.sources(rt, one, {}, { system = "current", share = share, starters = {} })
		local direct = rt.Math.rollModifiers(one[1].roll, one[1].rarity, share, rt.Config)
		for _, modifier in direct do
			T.near(Model.contribution(current.Inactive, modifier.stat), modifier.value, EPSILON, modifier.stat)
		end
	end)

	T.test("milestone variants (hypothesis) start from the runtime milestones and never lower earlier ones", function()
		local env = T.env()
		local rt = runtime(env)
		local order = rt.PlayerStats.Order
		local function damage(counts: { [string]: number }, variant: any): number
			local opts = { system = "passive", share = Params.PassiveShare, starters = counts, milestoneScale = variant.scale, milestoneCurve = variant.curve }
			return Model.contribution(Model.sources(rt, {}, {}, opts).Milestones, "Damage")
		end
		local function runtimeDamage(counts: { [string]: number }): number
			return Model.contribution(rt.Math.milestoneModifiers(counts, rt.Config, order), "Damage")
		end
		local variants = {}
		for _, variant in Params.MilestoneVariants do
			variants[variant.id] = variant
		end
		local full, half, falling = variants["Marcos 100%"], variants["Marcos 50%"], variants["Decrescente"]
		local base = rt.Config.Base.Damage.value
		if rt.Config.MilestoneReturns ~= nil then
			-- P3 is in the runtime: the variants were the comparison before the
			-- decision; now the runtime itself must give the approved curve.
			T.near(runtimeDamage({ Common = 120 }), 8 * base * rt.Config.Rarities.Common.multiplier, EPSILON, "5 x 1 + 5 x 0.5 + 2 x 0.25")
			T.near(runtimeDamage({ Common = 50, Mythic = 30 }), (5 * rt.Config.Rarities.Common.multiplier + 3 * rt.Config.Rarities.Mythic.multiplier) * base, EPSILON, "up to 5 per rarity: full value")
			T.near(damage({ Common = 120 }, full), runtimeDamage({ Common = 120 }), EPSILON, "the model takes the runtime milestones as they are")
			return
		end
		for _, counts in { { Common = 9 }, { Common = 50, Mythic = 30 }, { Common = 120, Rare = 70 } } do
			T.near(damage(counts, full), runtimeDamage(counts), EPSILON, "100% = runtime")
			T.near(damage(counts, half), runtimeDamage(counts) * 0.5, EPSILON, "50% = half of the runtime")
		end
		-- up to 5 milestones per rarity the diminishing variant equals the runtime
		T.near(damage({ Common = 50, Mythic = 30 }, falling), runtimeDamage({ Common = 50, Mythic = 30 }), EPSILON)
		-- 12 Common milestones: 5 x 1 + 5 x 0.5 + 2 x 0.25 = 8 runtime milestones
		T.near(damage({ Common = 120 }, falling), 8 * base * rt.Config.Rarities.Common.multiplier, EPSILON)
		-- each new milestone adds, never removes
		local last = 0
		for count = 0, 200, 10 do
			local value = damage({ Rare = count }, falling)
			T.ok(value >= last - EPSILON, `monotonic at {count}`)
			last = value
		end
	end)
end
