-- Skill System V1: the single unlock entry point, slots by level, the loadout
-- (equip / replace / remove, validation, persistence) and execution by slot.
-- Skills named Test* are test data built from the provisional Energy Blast. The
-- one official skill, the starter Fireball, has its own spec (Fireball.spec).
return function(T)
	local V3 = T.Vector3.new
	local AIM = V3(-1, 0, 0)

	-- Adds a collectible test skill to this env's catalog.
	local function addSkill(env, id: string, fields: { [string]: any }?)
		local catalog = env.shared("Config.Abilities")
		local def = table.clone(catalog.EnergyBlast)
		def.provisional = nil
		def.name = id
		for key, value in fields or {} do
			def[key] = value
		end
		catalog[id] = def
	end

	local function game(count: number, prepare: ((env: any) -> ())?)
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
		addSkill(env, "TestFlame", { element = "Fire", damage = 11, cooldown = 4 })
		addSkill(env, "TestWave", { element = "Water", damage = 23, cooldown = 6 })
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
			Skills = env.server("SkillService"),
			Progression = env.server("ProgressionService"),
			Stats = env.server("PlayerStatsService"),
			LevelMath = env.server("Progression.LevelMath"),
			rules = env.GameConfig.Skills,
		}
	end

	local function reachLevel(g, player, level: number)
		local total = 0
		for current = g.Progression.getLevel(player), level - 1 do
			total += g.LevelMath.xpToNext(current)
		end
		if total > 0 then
			g.Progression.grantXp(player, total - g.Progression.getXp(player))
		end
		assert(g.Progression.getLevel(player) == level)
	end

	-- { ok, reason } from the real remote, past the loadout rate limit.
	local function equip(g, player, slot: any, abilityId: any)
		g.env.advance(g.rules.EquipCooldown + 0.01)
		local result = g.env.invoke("EquipSkill", player, slot, abilityId)
		return { result.ok, result.reason }
	end

	local function unlock(g, player, id: string)
		assert(g.Progression.unlockAbility(player, id, "SkillQuest"))
	end

	local function shots(g, player): number
		return #g.env.sent("CombatFx", player, "Projectile")
	end

	---------------------------------------------------------------- unlocking
	T.test("one entry point for every way of obtaining a skill: once, with one substat roll, saved", function()
		local g = game(1, function(env)
			addSkill(env, "TestGuard", { rarity = "Common" })
		end)
		local player, store = g.p[1], g.env.dataStore()
		g.env.advance(g.env.GameConfig.Data.MinSaveInterval + 1)

		local sources = {}
		for sourceId in g.rules.Sources do
			table.insert(sources, sourceId)
		end
		table.sort(sources)
		T.eq(sources, { "BossDrop", "DailyReward", "Event", "GuardianDrop", "SkillQuest", "WeeklyContract" })

		local passive = 100 * (1 + 0.05 * 0.95 * 0.2) -- env.random.force = 0: MaxHealth at 95%, 20% as a passive
		g.env.random.force = 0
		T.eq({ g.Progression.unlockAbility(player, "TestGuard", "BossDrop") }, { true })
		g.env.random.force = nil
		T.eq(g.Stats.get(player), g.Stats.get(nil), "owned without a role: nothing")
		T.eq({ g.Skills.setPassive(player, 1, "TestGuard") }, { true })
		T.near(g.Stats.get(player).MaxHealth, passive, 1e-9, "substats applied")
		for _, sourceId in sources do -- whoever grants it again changes nothing
			T.eq({ g.Progression.unlockAbility(player, "TestGuard", sourceId) }, { false, "AlreadyUnlocked" })
		end
		T.near(g.Stats.get(player).MaxHealth, passive, 1e-9, "no second roll")
		g.env.advance(g.env.GameConfig.Data.PrioritySaveDelay + 2)
		T.eq(store.data.u_1.abilities.unlocked, { TestGuard = true }, "saved with priority")
		T.eq(store.data.u_1.abilities.rolls, { TestGuard = { v = 1, stats = { { stat = "MaxHealth", q = 9500 } } } }, "with its roll")

		T.eq({ g.Progression.unlockAbility(player, "TestFlame", "Lottery") }, { false, "UnknownSource" })
		T.eq({ g.Progression.unlockAbility(player, "TestFlame", nil) }, { false, "UnknownSource" })
		T.eq({ g.Progression.unlockAbility(player, "NoSuchSkill", "Event") }, { false, "UnknownSkill" })
		T.eq({ g.Progression.unlockAbility(player, "EnergyBlast", "Event") }, { false, "Provisional" }, "test content is never collected")
		T.eq({ g.Progression.unlockAbility(player, "EmberCore", "Event") }, { false, "UnknownSkill" }, "boss items are not skills")
		T.eq(g.Progression.getUnlockedAbilities(player), { "TestGuard" })
	end)

	T.test("the collection lists owned and missing skills, and requirements are enforced", function()
		local g = game(1, function(env)
			addSkill(env, "TestElite", { requirements = { level = 30 } })
		end)
		local player = g.p[1]
		unlock(g, player, "TestFlame")
		local owned = {}
		for _, entry in g.Progression.getCollection(player) do
			owned[entry.id] = entry.owned
		end
		T.eq(owned, {
			EnergyBlast = true, Fireball = true, TestElite = false, TestFlame = true, TestWave = false,
			-- DevMode test skills of each rarity (substats): listed, owned only once the owner panel grants them
			TestCommon = false, TestUncommon = false, TestRare = false, TestEpic = false, TestLegendary = false, TestMythic = false,
		})
		T.eq(player:GetAttribute("Skills"), "EnergyBlast;Fireball;TestFlame", "what the client may equip")

		T.eq({ g.Progression.unlockAbility(player, "TestElite", "SkillQuest") }, { false, "RequirementNotMet" })
		reachLevel(g, player, 30)
		T.eq({ g.Progression.unlockAbility(player, "TestElite", "SkillQuest") }, { true })
	end)

	---------------------------------------------------------------- slots by level
	T.test("slots open with the level: 2 until 29, 3 from 30, 4 from 60", function()
		local g = game(1)
		local player = g.p[1]
		for _, id in { "TestFlame", "TestWave" } do
			unlock(g, player, id)
		end
		for _, case in { { 1, 2 }, { 29, 2 }, { 30, 3 }, { 59, 3 }, { 60, 4 }, { 100, 4 } } do
			reachLevel(g, player, case[1])
			T.eq(g.Skills.getAvailableSlots(player), case[2], `level {case[1]}`)
			for slot = 1, 4 do
				T.eq(g.Skills.isSlotAvailable(player, slot), slot <= case[2], `level {case[1]}, slot {slot}`)
			end
			local result = equip(g, player, 4, "TestFlame")
			T.eq(result, if case[2] == 4 then { true } else { false, "SlotLocked" }, `level {case[1]}: slot V`)
			result = equip(g, player, 3, "TestWave")
			T.eq(result, if case[2] >= 3 then { true } else { false, "SlotLocked" }, `level {case[1]}: slot C`)
		end
		T.eq(player:GetAttribute("Loadout"), ";;TestWave;TestFlame")
	end)

	---------------------------------------------------------------- loadout rules
	T.test("equip, replace, move and remove; never unowned, never twice", function()
		local g = game(2)
		local player, other = g.p[1], g.p[2]
		unlock(g, player, "TestFlame")
		unlock(g, player, "TestWave")

		T.eq(equip(g, player, 1, "TestFlame"), { true })
		T.eq(equip(g, player, 2, "TestWave"), { true })
		T.eq(g.Skills.getLoadout(player), { "TestFlame", "TestWave" }, "two elements side by side")
		T.eq(player:GetAttribute("Loadout"), "TestFlame;TestWave;;")

		T.eq(equip(g, player, 2, "TestFlame"), { true }, "the same skill in another slot is a move")
		T.eq(g.Skills.getLoadout(player), { [2] = "TestFlame" }, "never in two slots")
		T.eq(equip(g, player, 1, "TestWave"), { true })
		T.eq(equip(g, player, 1, "EnergyBlast"), { true }, "replacing what was there")
		T.eq(g.Skills.getLoadout(player), { "EnergyBlast", "TestFlame" })
		T.eq(equip(g, player, 2, nil), { true }, "removing")
		T.eq(g.Skills.getLoadout(player), { "EnergyBlast" })

		T.eq(equip(g, other, 1, "TestFlame"), { false, "NotOwned" })
		T.eq(equip(g, other, 1, "NoSuchSkill"), { false, "UnknownSkill" })
		T.eq(equip(g, other, 1, "Dash"), { false, "UnknownSkill" }, "the Dash is fixed, not a slot skill")
		T.eq(equip(g, other, 1, "EmberCore"), { false, "UnknownSkill" }, "boss items cannot be equipped")
		for _, slot in { 0, 5, -1, 1.5, "1", {}, 0 / 0, math.huge } do
			T.eq(equip(g, other, slot, "EnergyBlast"), { false, "InvalidSlot" }, `slot {tostring(slot)}`)
		end
		T.eq(g.Skills.getLoadout(other), {})

		g.env.advance(1)
		g.env.invoke("EquipSkill", player, 2, "TestWave")
		T.eq(g.env.invoke("EquipSkill", player, 2, "TestFlame"), { ok = false, reason = "TooFast" }, "rate limited")
	end)

	T.test("the loadout cannot change while taking part in an active encounter", function()
		local g = game(2)
		local fighter, watcher = g.p[1], g.p[2]
		unlock(g, fighter, "TestFlame")
		T.eq(equip(g, fighter, 1, "TestFlame"), { true })
		assert(g.env.summon(fighter).ok)
		T.eq(equip(g, fighter, 1, "EnergyBlast"), { false, "InCombat" })
		T.eq(equip(g, fighter, 2, "EnergyBlast"), { false, "InCombat" })
		T.eq(equip(g, fighter, 1, nil), { false, "InCombat" })
		T.eq(g.Skills.getLoadout(fighter), { "TestFlame" })
		T.eq(equip(g, watcher, 1, "EnergyBlast"), { true }, "players outside the fight are free to change")

		local boss = g.env.arenaBoss(fighter)
		boss:TakeDamage(1e9, fighter)
		T.eq(equip(g, fighter, 2, "EnergyBlast"), { true }, "allowed again once the encounter is over")
	end)

	T.test("cooldowns belong to the skill: moving or re-equipping it never resets one", function()
		local g = game(1)
		local player, cooldown = g.p[1], g.env.shared("Config.Abilities").EnergyBlast.cooldown
		T.eq(equip(g, player, 1, "EnergyBlast"), { true })
		g.env.fire("UseAbility", player, 1, AIM)
		T.eq(shots(g, player), 1)

		T.eq(equip(g, player, 2, "EnergyBlast"), { true }) -- moved to another slot
		g.env.fire("UseAbility", player, 2, AIM)
		T.eq(equip(g, player, 2, nil), { true }) -- removed and put back
		T.eq(equip(g, player, 1, "EnergyBlast"), { true })
		g.env.fire("UseAbility", player, 1, AIM)
		T.eq(shots(g, player), 1, "still on cooldown")

		g.env.advance(cooldown)
		g.env.fire("UseAbility", player, 1, AIM)
		T.eq(shots(g, player), 2, "usable when the cooldown really ends")
	end)

	---------------------------------------------------------------- execution
	T.test("each key runs the skill in its own slot; the client never chooses the skill", function()
		local g = game(1)
		local player, env = g.p[1], g.env
		unlock(g, player, "TestFlame")
		unlock(g, player, "TestWave")
		T.eq(equip(g, player, 1, "TestFlame"), { true })
		T.eq(equip(g, player, 2, "TestWave"), { true })
		assert(env.summon(player, { "StoneFist" }).ok)
		local humanoid = env.bossModels()[1].Humanoid
		env.place(player, env.bossModels()[1].PrimaryPart.Position + V3(15, 0, 0))
		local function use(action: any): number
			local before = humanoid.Health
			env.fire("UseAbility", player, action, AIM)
			env.advance(0.5)
			return before - humanoid.Health
		end

		T.eq(use(2), 23, "X runs slot 2")
		T.eq(use(1), 11, "Z runs slot 1")
		T.eq(use(3), 0, "C is locked at level 1")
		T.eq(use(4), 0, "V is locked at level 1")
		T.eq(use("TestWave"), 0, "a skill id from the client is ignored")
		T.eq(use("TestFlame"), 0)
		T.eq(use(1), 0, "slot 1 is on cooldown")
		T.eq(use(2), 0, "slot 2 is on cooldown")

		env.advance(6)
		g.Stats.setSource(player, "Bonus", { { stat = "Damage", kind = "flat", value = 1 } })
		env.advance(env.GameConfig.Arena.TickInterval + 0.1) -- boss rescales for the stronger player
		T.near(use(1), 22, 1e-9, "slot skills use the player's stats like every other attack")
	end)

	T.test("the fixed Dash needs no slot and works with an empty loadout", function()
		local g = game(1)
		local player, env = g.p[1], g.env
		local dash = env.GameConfig.Combat.Dash
		assert(env.summon(player).ok)
		local humanoid = env.bossModels()[1].Humanoid
		env.place(player, env.bossModels()[1].PrimaryPart.Position + V3(dash.distance - 2, 0, 0))
		local before = humanoid.Health
		env.fire("UseAbility", player, "Dash", AIM)
		env.advance(dash.duration + 0.05)
		T.eq(before - humanoid.Health, dash.damage)
		T.eq(g.Skills.getLoadout(player), {})
	end)

	T.test("a slot whose skill is not usable does nothing", function()
		local g = game(1, function(env)
			env.GameConfig.DevMode = false -- public build: the test skill does not exist for players
		end)
		local player, store = g.p[1], g.env.dataStore()
		T.eq(equip(g, player, 1, "EnergyBlast"), { false, "NotOwned" })
		T.eq(player:GetAttribute("Skills"), "Fireball", "only the starter skill: nothing else was unlocked")
		local listed = {}
		for _, entry in g.Progression.getCollection(player) do
			table.insert(listed, entry.id)
		end
		T.eq(listed, { "Fireball", "TestFlame", "TestWave" }, "test content is not even listed in a public build")

		g.env.removePlayer(player) -- a loadout saved in development, loaded by a public server
		store.data.u_1.abilities = { loadout = { s1 = "EnergyBlast", s2 = "GoneSkill", s3 = 7 } }
		local again = g.env.addPlayer(1)
		T.eq(g.Skills.getLoadout(again), {})
		g.env.fire("UseAbility", again, 1, AIM)
		g.env.fire("UseAbility", again, 2, AIM)
		T.eq(shots(g, again), 0)
	end)

	---------------------------------------------------------------- persistence
	T.test("collection and loadout survive a rejoin; a saved slot shows up when its level arrives", function()
		local g = game(1)
		local player, store = g.p[1], g.env.dataStore()
		unlock(g, player, "TestFlame")
		unlock(g, player, "TestWave")
		T.eq(equip(g, player, 1, "TestWave"), { true })
		T.eq(equip(g, player, 2, "TestFlame"), { true })
		g.env.removePlayer(player)
		T.eq(store.data.u_1.abilities, { unlocked = { TestFlame = true, TestWave = true }, loadout = { s1 = "TestWave", s2 = "TestFlame" } })

		-- Saved data is never trusted as is: repeats, unknown ids and locked slots are dropped on read.
		store.data.u_1.abilities.loadout = { s1 = "TestWave", s2 = "TestWave", s3 = "TestFlame", s4 = "NoSuchSkill" }
		local again = g.env.addPlayer(1)
		T.eq(g.Skills.getLoadout(again), { "TestWave" })
		T.eq(again:GetAttribute("Loadout"), "TestWave;;;")
		T.eq(again:GetAttribute("Skills"), "EnergyBlast;Fireball;TestFlame;TestWave")

		reachLevel(g, again, 30) -- slot C opens by itself
		T.eq(g.Skills.getLoadout(again), { [1] = "TestWave", [3] = "TestFlame" })
		T.eq(again:GetAttribute("Loadout"), "TestWave;;TestFlame;")
	end)

	T.test("no loadout before the profile is loaded", function()
		local g = game(0)
		g.env.dataStore().latency = 30
		local player = g.env.addPlayer(1)
		T.eq(g.env.invoke("EquipSkill", player, 1, "EnergyBlast"), { ok = false, reason = "NotReady" })
		T.eq(g.Skills.getAvailableSlots(player), 0)
		g.env.fire("UseAbility", player, 1, AIM)
		T.eq(shots(g, player), 0)
		g.env.advance(31)
		T.eq(equip(g, player, 1, "EnergyBlast"), { true })
	end)

	---------------------------------------------------------------- boss scaling
	T.test("equipping skills does not change the player's power yet", function()
		local g = game(1)
		local player = g.p[1]
		local Scaling = g.env.server("EncounterScaling")
		unlock(g, player, "TestFlame")
		T.eq(equip(g, player, 1, "TestFlame"), { true })
		T.eq(equip(g, player, 2, "EnergyBlast"), { true })
		T.near(Scaling.getPlayerPower(player), 1, 1e-9, "arena balance untouched until skill damage is defined")
		T.eq(g.Skills.getLoadout(player), { "TestFlame", "EnergyBlast" }, "the data a future estimate needs is available")
	end)
end
