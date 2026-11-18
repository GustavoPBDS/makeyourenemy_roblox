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

		local starters = {}
		for _, def in catalog do
			if def.starter and rt.Config.Rarities[def.rarity] then
				starters[def.rarity] = (starters[def.rarity] or 0) + 1
			end
		end

		local function check(label: string)
			local skills, assignment = {}, {}
			local loadout = {}
			for _, id in Skills.getLoadout(player) do
				loadout[id] = true
			end
			for index, skill in Progression.getRolledSkills(player) do
				skills[index] = { rarity = skill.rarity, roll = skill.roll }
				assignment[index] = if loadout[skill.id] then "active" else nil
			end
			local opts = { system = "current", share = rt.Config.UnequippedShare, starters = starters }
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
		local current = Model.sources(rt, one, {}, { system = "current", share = rt.Config.UnequippedShare, starters = {} })
		local direct = rt.Math.rollModifiers(one[1].roll, one[1].rarity, rt.Config.UnequippedShare, rt.Config)
		for _, modifier in direct do
			T.near(Model.contribution(current.Inactive, modifier.stat), modifier.value, EPSILON, modifier.stat)
		end
	end)
end
