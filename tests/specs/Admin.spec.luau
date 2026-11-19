-- Owner Administration V1: authorization by the owner's UserId on every request,
-- validation of actions / targets / values, and each administrative action going
-- through the service that owns the rule. Skills and quests here are test fixtures.
return function(T)
	local V3 = T.Vector3.new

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

	-- Real server; the player with UserId `ownerId` is the owner (0 = administration off).
	local function game(count: number, ownerId: number?, prepare: ((env: any) -> ())?)
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
		addSkill(env, "TestFlame", { element = "Fire" })
		addSkill(env, "TestGuard", { rarity = "Common" }) -- the only one with a rarity: it gets substats
		addSkill(env, "TestElite", { requirements = { level = 10 } })
		local quests = env.shared("Config.Quests")
		table.clear(quests)
		quests.Gift = {
			name = "Gift",
			description = "Test quest.",
			rewards = { abilities = { "TestGuard" }, coins = 40 },
			steps = { { description = "Only step", objectives = {
				{ id = "bosses", type = "DefeatBoss", count = 2, description = "Defeat bosses" },
				{ id = "pieces", type = "Interact", targets = { "A", "B", "C" }, count = 2, description = "Find two pieces" },
			} } },
		}
		quests.Rank = {
			name = "Rank",
			description = "Test quest.",
			steps = { { description = "Only step", objectives = { { id = "level", type = "ReachLevel", level = 10, description = "Reach level 10" } } } },
		}
		local config = env.server("Admin.AdminConfig")
		config.OwnerUserId = ownerId or 1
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
			config = config,
			Admin = env.server("AdminService"),
			Progression = env.server("ProgressionService"),
			Skills = env.server("SkillService"),
			Stats = env.server("PlayerStatsService"),
			Data = env.server("PlayerDataService"),
			Inventory = env.server("InventoryService"),
			Quests = env.server("QuestService"),
			Arena = env.server("ArenaService"),
		}
	end

	-- { ok, reason } and the whole answer, from the real remote, past its rate limit.
	local function admin(g, who, action: any, target: any, value: any, confirm: any)
		g.env.advance(g.config.ActionCooldown + 0.01)
		local result = g.env.invoke("AdminRequest", who, action, if type(target) == "table" then target.UserId else target, value, confirm)
		return { result.ok, result.reason }, result
	end

	local function questView(g, player, questId: string)
		for _, view in g.Quests.getAdminViews(player) do
			if view.id == questId then
				return view
			end
		end
		return nil
	end

	local function soon(g): number
		local settings = g.env.GameConfig.Data
		return settings.PrioritySaveDelay + settings.MinSaveInterval + 2
	end

	---------------------------------------------------------------- authorization
	T.test("only the owner's UserId is authorized, on every request, whatever the request says", function()
		local g = game(3, 1)
		local owner, other = g.p[1], g.p[2]
		local _, picture = admin(g, owner, "Refresh")
		T.ok(#picture.data.actions >= 15, "the owner sees the catalog")

		-- Someone with the owner's name is still not the owner.
		local twin = g.env.addPlayer(77, owner.Name)
		local values = { 5, "TestFlame", "MagmaHeart", "Gift", nil }
		for _, impostor in { other, twin } do
			for _, action in picture.data.actions do
				for _, target in { impostor, owner } do
					for _, value in values do
						local answer = g.env.invoke("AdminRequest", impostor, action.name, target.UserId, value, true)
						T.eq(answer, { ok = false, reason = "Unauthorized" }, `{action.name}: refused, and nothing is told`)
						g.env.advance(0.2)
					end
				end
			end
		end
		for _, player in { owner, other, twin } do
			T.eq({ g.Progression.getLevel(player), g.Data.getCoins(player), #g.Progression.getUnlockedAbilities(player), g.Inventory.owns(player, "MagmaHeart") }, { 1, 0, 0, false })
			T.eq(questView(g, player, "Gift").status, "Active")
		end
		T.eq(g.Admin.getHistory(), {}, "nothing administrative happened")
		T.ok(#g.env.logs("ADMIN_UNAUTHORIZED") >= 1, "attempts are reported")
		-- at most one warning per impostor per WarnInterval (the catalog size sets how long this ran)
		local elapsed = 2 * #picture.data.actions * 2 * #values * 0.2
		local interval = g.env.server("Admin.AdminConfig").WarnInterval
		T.ok(#g.env.logs("ADMIN_UNAUTHORIZED") <= 2 * (math.ceil(elapsed / 2 / interval) + 1), "but not once per attempt")

		-- The question every client asks at start is answered quietly.
		g.env.advance(g.config.WarnInterval + 1)
		local before = #g.env.logs("ADMIN_UNAUTHORIZED")
		T.eq(g.env.invoke("AdminRequest", other, "Refresh"), { ok = false, reason = "Unauthorized" })
		T.eq(#g.env.logs("ADMIN_UNAUTHORIZED"), before)
		T.eq(#g.env.takeErrors(), 0)
	end)

	T.test("administration is off until an owner UserId is configured; DevMode grants nothing", function()
		for _, ownerId in { 0, -1, 1.5, 0 / 0, "1", true } do
			local g = game(1, 1, function(env)
				env.server("Admin.AdminConfig").OwnerUserId = ownerId :: any
			end)
			T.eq(g.env.GameConfig.DevMode, true)
			T.eq(g.env.invoke("AdminRequest", g.p[1], "Refresh"), { ok = false, reason = "Unauthorized" }, tostring(ownerId))
			T.eq(g.env.invoke("AdminRequest", g.p[1], "AddCoins", 1, 50), { ok = false, reason = "Unauthorized" })
			T.eq(g.Data.getCoins(g.p[1]), 0)
		end
		-- Studio test players have negative UserIds: a negative id is never an owner.
		local g = game(0, 1, function(env)
			env.server("Admin.AdminConfig").OwnerUserId = -1
		end)
		local guest = g.env.addPlayer(-1)
		T.eq(g.env.invoke("AdminRequest", guest, "Refresh"), { ok = false, reason = "Unauthorized" })
		local shipped = T.env()
		local configured = shipped.server("Admin.AdminConfig").OwnerUserId
		T.ok(configured == 0 or (type(configured) == "number" and configured > 0 and configured % 1 == 0), "the shipped owner is off (0) or one real, numeric UserId")
	end)

	T.test("the owner's requests are validated: action, target, value, confirmation and rate", function()
		local g = game(2, 1)
		local owner, other = g.p[1], g.p[2]
		local _, picture = admin(g, owner, "Refresh", other)
		T.eq({ picture.data.target.userId, picture.data.target.level, picture.data.target.coins }, { 2, 1, 0 }, "the picture of the selected player")
		T.eq(picture.data.options, { skill = { "TestElite", "TestFlame", "TestGuard" }, item = { "MagmaHeart", "ShadowFang", "StormCrown" }, quest = { "Gift", "Rank" } }, "collectible skills only: no test content, no starter skill")
		local categories = {}
		for _, action in picture.data.actions do
			categories[action.category] = true
		end
		T.eq(categories, { Progression = true, Skills = true, Inventory = true, Resources = true, Quests = true, Player = true, Arena = true, Mastery = true, Daily = true, Economy = true })

		for _, bad in { "DoAnything", "loadstring", "", 5, {}, true, string.rep("A", 5000) } do
			T.eq(admin(g, owner, bad, other, 5, true), { false, "UnknownAction" })
		end
		for _, bad in { 999, -1, 1.5, 0 / 0, math.huge, "2", true } do
			T.eq(admin(g, owner, "AddCoins", bad, 5), { false, "InvalidTarget" }, tostring(bad))
		end
		T.eq({ g.Data.getCoins(other), g.Data.getCoins(owner) }, { 0, 0 }, "a request without a connected player changes nobody")
		T.eq(admin(g, owner, "AddCoins", other, 5), { true })
		T.eq(g.Data.getCoins(other), 5)

		local hostile = { -1, 0, 1.5, 1e12, 0 / 0, math.huge, -math.huge, "10", {}, true, V3(1, 2, 3) }
		for _, bad in hostile do
			T.eq(admin(g, owner, "AddCoins", other, bad), { false, "InvalidValue" }, `AddCoins {tostring(bad)}`)
			T.eq(admin(g, owner, "AddXp", other, bad), { false, "InvalidValue" }, `AddXp {tostring(bad)}`)
			T.eq(admin(g, owner, "SetLevel", other, bad), { false, "InvalidValue" }, `SetLevel {tostring(bad)}`)
		end
		T.eq(admin(g, owner, "SetLevel", other, 101), { false, "InvalidValue" })
		for _, bad in { "Nope", "EnergyBlast", 5, {}, "" } do
			T.eq(admin(g, owner, "GrantSkill", other, bad), { false, "InvalidValue" }, "test content is not an official skill")
			T.eq(admin(g, owner, "GrantItem", other, bad), { false, "InvalidValue" })
			T.eq(admin(g, owner, "CompleteQuest", other, bad), { false, "InvalidValue" })
		end
		T.eq({ g.Data.getCoins(other), g.Progression.getLevel(other), g.Progression.getXp(other) }, { 5, 1, 0 })

		-- Destructive actions need the confirmation the panel asks for.
		for _, value in { nil, false, "true", 1 } do
			T.eq(admin(g, owner, "SetCoins", other, 0, value), { false, "NeedsConfirmation" })
		end
		T.eq(g.Data.getCoins(other), 5)

		T.eq(admin(g, owner, "AddCoins", other, 1), { true })
		local burst = g.env.invoke("AdminRequest", owner, "AddCoins", other.UserId, 1)
		T.eq({ burst.ok, burst.reason, g.Data.getCoins(other) }, { false, "TooFast", 6 })

		-- A player whose data is still loading cannot be changed.
		g.env.dataStore().latency = 5
		local loading = g.env.addPlayer(9)
		T.eq(admin(g, owner, "AddCoins", loading, 5), { false, "TargetNotReady" })
		g.env.dataStore().latency = 0
		g.env.advance(30)
		T.eq(#g.env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- progression
	T.test("level and XP: set, add, remove; lowering the level closes slots without losing the loadout", function()
		local g = game(1, 1)
		local owner = g.p[1]
		assert(g.Progression.grantAbilityAsAdmin(owner, "TestFlame"))
		assert(g.Progression.grantAbilityAsAdmin(owner, "TestElite"))

		local outcome, result = admin(g, owner, "SetLevel", owner, 60)
		T.eq(outcome, { true })
		T.eq({ result.data.target.level, result.data.target.stage, result.data.target.openSlots }, { 60, "End", 4 })
		T.eq(result.data.target.stats, g.Stats.get(owner), "final stats are shown, never written")
		T.eq(g.Stats.get(owner), g.Stats.get(nil), "a level gives no stats")
		T.eq(questView(g, owner, "Rank").status, "Completed", "whatever depends on the level hears the change")
		g.env.equip(owner, 3, "TestFlame")
		g.env.equip(owner, 4, "TestElite")
		T.eq(owner:GetAttribute("Loadout"), ";;TestFlame;TestElite")

		T.eq(admin(g, owner, "SetLevel", owner, 30), { true })
		T.eq({ g.Skills.getAvailableSlots(owner), owner:GetAttribute("Loadout"), owner:GetAttribute("Stage") }, { 3, ";;TestFlame;", "Mid Game" })
		T.eq(g.Skills.getEquipped(owner, 4), nil, "the closed slot cannot be used")
		T.eq(admin(g, owner, "SetLevel", owner, 1), { true })
		T.eq({ g.Skills.getAvailableSlots(owner), owner:GetAttribute("Loadout"), owner:GetAttribute("Level") }, { 2, ";;;", 1 })
		T.eq(admin(g, owner, "SetLevel", owner, 60), { true })
		T.eq(owner:GetAttribute("Loadout"), ";;TestFlame;TestElite", "the saved loadout comes back with the level")

		T.eq(admin(g, owner, "SetLevel", owner, 5), { true })
		T.eq(admin(g, owner, "AddXp", owner, 50), { true })
		T.eq({ g.Progression.getLevel(owner), g.Progression.getXp(owner) }, { 5, 50 })
		T.eq(admin(g, owner, "RemoveXp", owner, 20), { true })
		T.eq(g.Progression.getXp(owner), 30)
		T.eq(admin(g, owner, "RemoveXp", owner, 100000), { true })
		T.eq({ g.Progression.getLevel(owner), g.Progression.getXp(owner) }, { 5, 0 }, "XP is removed from the current level only")
		T.eq(admin(g, owner, "AddXp", owner, 1e9), { true })
		T.eq({ g.Progression.getLevel(owner), g.Progression.getXp(owner) }, { 100, 0 })
		T.eq(admin(g, owner, "SetLevel", owner, 100), { true })
		T.eq(#g.env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- skills
	T.test("skills: starter and test skills are not grantable; the panel's count and Grant all agree", function()
		-- The real catalog today: one starter skill (Fireball) and test content (EnergyBlast).
		local g = game(1, 1, function(env)
			local catalog = env.shared("Config.Abilities")
			catalog.TestFlame, catalog.TestGuard, catalog.TestElite = nil, nil, nil
			table.clear(env.shared("Config.Quests"))
		end)
		local owner = g.p[1]
		local _, panel = admin(g, owner, "GrantAllSkills", owner)
		T.eq({ panel.ok, panel.reason }, { false, "NoOfficialSkills" })
		T.eq(#panel.data.options.skill, 0, "the panel lists no grantable skill either")
		T.eq(admin(g, owner, "GrantSkill", owner, "Fireball"), { false, "InvalidValue" }, "a starter skill is everyone's")
		T.eq(admin(g, owner, "RemoveSkill", owner, "Fireball", true), { false, "InvalidValue" })
		T.eq(admin(g, owner, "GrantSkill", owner, "EnergyBlast"), { false, "InvalidValue" })
		T.eq(g.Progression.getUnlockedAbilities(owner), {})
		T.eq(#g.env.takeErrors(), 0)
	end)

	T.test("skills: grant ignores requirements but keeps the collection's guarantees; removal takes substats and slot with it", function()
		local g = game(1, 1)
		local owner = g.p[1]
		T.eq(admin(g, owner, "GrantSkill", owner, "TestElite"), { true }, "the level requirement is not asked")
		T.eq(admin(g, owner, "GrantSkill", owner, "TestElite"), { false, "AlreadyUnlocked" })
		T.eq({ g.Progression.grantAbilityAsAdmin(owner, "EnergyBlast") }, { false, "Provisional" }, "the administrative entry itself never collects test content")
		T.eq({ g.Progression.grantAbilityAsAdmin(owner, "Nope") }, { false, "UnknownSkill" })
		-- env.random.force = 0: the Common roll is MaxHealth at 95% (+4.75% active, a fifth of it passive, 0 otherwise).
		local passive, equipped = 100 * (1 + 0.05 * 0.95 * 0.2), 100 * (1 + 0.05 * 0.95)
		g.env.random.force = 0
		T.eq(admin(g, owner, "GrantSkill", owner, "TestGuard"), { true })
		g.env.random.force = nil
		T.near(g.Stats.get(owner).MaxHealth, 100, 1e-9, "owned without a role")
		g.env.equip(owner, 1, "TestGuard")
		T.near(g.Stats.get(owner).MaxHealth, equipped, 1e-9)
		g.env.equip(owner, 2, "TestElite")

		-- A claimed quest that gave the skill is left alone by the removal.
		assert(g.Quests.forceComplete(owner, "Gift"))
		T.eq({ g.Quests.claim(owner, "Gift") }, { true, nil, { abilities = {}, coins = 40, totalCoins = 40, xp = 0, level = nil, levelsGained = 0 } })

		T.eq(admin(g, owner, "RemoveSkill", owner, "TestGuard"), { false, "NeedsConfirmation" })
		local outcome, result = admin(g, owner, "RemoveSkill", owner, "TestGuard", true)
		T.eq(outcome, { true })
		T.eq({ result.saved, result.data.target.skills, result.data.target.loadout }, { "Pending", { "TestElite" }, { "", "TestElite", "", "" } })
		T.eq({ g.Progression.hasAbility(owner, "TestGuard"), owner:GetAttribute("Loadout"), owner:GetAttribute("Skills") }, { false, ";TestElite;;", "EnergyBlast;Fireball;TestElite" })
		T.near(g.Stats.get(owner).MaxHealth, 100, 1e-9, "its substats are gone")
		T.near(g.env.humanoid(owner).MaxHealth, 100, 1e-9)
		T.eq(g.Data.getSection(owner, "abilities").loadout, { s2 = "TestElite" }, "taken out of the saved loadout")
		T.eq(questView(g, owner, "Gift").status, "Claimed", "quests are not reset by removing a skill")
		T.eq(admin(g, owner, "RemoveSkill", owner, "TestGuard", true), { false, "NotOwned" })

		g.env.random.force = 0.99999 -- a new draw would now be different
		T.eq(admin(g, owner, "GrantSkill", owner, "TestGuard"), { true })
		g.env.random.force = nil
		T.eq(owner:GetAttribute("Loadout"), ";TestElite;;", "it does not go back to a slot by itself")
		T.eq({ g.Skills.setPassive(owner, 1, "TestGuard") }, { true })
		T.near(g.Stats.get(owner).MaxHealth, passive, 1e-9, "the same roll again, once, not a new one")

		T.eq(admin(g, owner, "GrantAllSkills", owner), { true })
		T.eq(g.Progression.getUnlockedAbilities(owner), { "TestElite", "TestFlame", "TestGuard" }, "every official skill, and no test content")
		T.near(g.Stats.get(owner).MaxHealth, passive, 1e-9)
		T.eq(admin(g, owner, "GrantAllSkills", owner), { false, "AlreadyUnlocked" })

		g.env.advance(soon(g))
		T.eq(g.env.dataStore().data.u_1.abilities, {
			unlocked = { TestElite = true, TestFlame = true, TestGuard = true },
			loadout = { s2 = "TestElite" },
			passives = { p1 = "TestGuard" },
			rolls = { TestGuard = { v = 1, stats = { { stat = "MaxHealth", q = 9500 } } } },
		})
		T.eq(#g.env.takeErrors(), 0)
	end)

	T.test("skills: in DevMode the panel gives the substat test skills of the six rarities; a public build has no such action", function()
		local g = game(1, 1)
		local owner = g.p[1]
		local outcome, result = admin(g, owner, "GrantTestSkills", owner)
		T.eq({ outcome, result.saved }, { { true }, "Pending" })
		local granted = {}
		for _, skill in g.Progression.getRolledSkills(owner) do
			table.insert(granted, skill.id)
		end
		T.eq(granted, { "TestCommon", "TestEpic", "TestLegendary", "TestMythic", "TestRare", "TestUncommon" })
		T.eq(g.Progression.getUnlockedAbilities(owner), {}, "never in the saved collection")
		T.eq(admin(g, owner, "GrantTestSkills", owner), { false, "AlreadyUnlocked" })
		T.eq(admin(g, owner, "GrantSkill", owner, "TestMythic"), { false, "InvalidValue" }, "not one of the grantable official skills")
		T.eq(#g.env.takeErrors(), 0)

		local public = game(1, 1, function(env)
			env.GameConfig.DevMode = false
		end)
		T.eq(admin(public, public.p[1], "GrantTestSkills", public.p[1]), { false, "UnknownAction" })
	end)

	T.test("skills: ClearPassives empties the Passive Loadout after confirmation, keeps every skill and waits for the fight to end", function()
		local g = game(2, 1)
		local owner, other = g.p[1], g.p[2]
		T.eq(admin(g, owner, "GrantSkill", other, "TestGuard"), { true })
		T.eq(admin(g, owner, "GrantTestSkills", other), { true })
		T.eq({ g.Skills.setPassive(other, 1, "TestGuard") }, { true })
		T.eq({ g.Skills.setPassive(other, 3, "TestEpic") }, { true })
		local _, picture = admin(g, owner, "Refresh", other)
		T.eq(#picture.data.target.passives, g.Skills.PASSIVE_SLOT_COUNT)
		T.eq({ picture.data.target.passives[1], picture.data.target.passives[2], picture.data.target.passives[3] }, { "TestGuard", "", "TestEpic" })

		T.eq(admin(g, owner, "ClearPassives", other), { false, "NeedsConfirmation" })
		assert(g.env.summon(other).ok)
		T.eq(admin(g, owner, "ClearPassives", other, nil, true), { false, "InCombat" })
		T.eq(g.Skills.getPassives(other), { [1] = "TestGuard", [3] = "TestEpic" }, "untouched during the fight")
		T.eq(admin(g, owner, "EndEncounter", nil, nil, true), { true })
		g.env.advance(g.env.GameConfig.Arena.CleanupDelay + 1)

		local outcome, result = admin(g, owner, "ClearPassives", other, nil, true)
		T.eq({ outcome, result.saved }, { { true }, "Pending" })
		T.eq(g.Skills.getPassives(other), {})
		T.eq({ g.Progression.getUnlockedAbilities(other), g.Progression.hasAbility(other, "TestEpic") }, { { "TestGuard" }, true }, "every skill stays owned")
		T.near(g.Stats.get(other).MaxHealth, 100, 1e-9, "owned without a role gives 0")
		g.env.advance(soon(g))
		T.eq(g.env.dataStore().data.u_2.abilities.passives, nil)
		T.eq(#g.env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- inventory
	T.test("coins and items go through the data entries: no negative balance, starter items stay", function()
		local g = game(2, 1)
		local owner, other = g.p[1], g.p[2]
		T.eq(admin(g, owner, "AddCoins", other, 100), { true })
		T.eq(admin(g, owner, "RemoveCoins", other, 30), { true })
		T.eq(admin(g, owner, "RemoveCoins", other, 500), { false, "NotEnoughCoins" })
		T.eq(g.Data.getCoins(other), 70)
		T.eq(admin(g, owner, "SetCoins", other, 5, true), { true })
		T.eq(admin(g, owner, "SetCoins", other, 900, true), { true })
		T.eq(g.Data.getCoins(other), 900)
		T.eq(admin(g, owner, "SetCoins", other, 0, true), { true })
		T.eq({ g.Data.getCoins(other), g.Data.getCoins(owner) }, { 0, 0 }, "only the selected player changed")

		T.eq(admin(g, owner, "GrantItem", other, "MagmaHeart"), { true })
		T.eq(admin(g, owner, "GrantItem", other, "MagmaHeart"), { false, "AlreadyOwned" })
		T.eq(admin(g, owner, "GrantItem", other, "EmberCore"), { false, "AlreadyOwned" })
		T.eq({ g.Inventory.owns(other, "MagmaHeart"), g.Inventory.owns(owner, "MagmaHeart") }, { true, false })
		T.eq(admin(g, owner, "RemoveItem", other, "MagmaHeart"), { false, "NeedsConfirmation" })
		T.eq(admin(g, owner, "RemoveItem", other, "EmberCore", true), { false, "StarterItem" })
		T.eq(admin(g, owner, "RemoveItem", other, "MagmaHeart", true), { true })
		T.eq(admin(g, owner, "RemoveItem", other, "MagmaHeart", true), { false, "NotOwned" })
		T.eq({ g.Inventory.owns(other, "MagmaHeart"), g.Inventory.owns(other, "EmberCore") }, { false, true })
		T.eq(#g.env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- quests
	T.test("quests: completing is consistent with playing, and a reset never lets a reward be taken twice", function()
		local g = game(1, 1)
		local owner, env = g.p[1], g.env
		local _, picture = admin(g, owner, "Refresh", owner)
		T.eq(picture.data.target.quests[1], { id = "Gift", name = "Gift", status = "Active", secret = false, rewardTaken = false, objectives = { "Defeat bosses: 0 / 2", "Find two pieces: 0 / 2" } })

		env.clearSent()
		local outcome, result = admin(g, owner, "CompleteQuest", owner, "Gift")
		T.eq(outcome, { true })
		T.eq({ result.data.target.quests[1].status, result.data.target.quests[1].objectives }, { "Completed", { "Defeat bosses: 2 / 2", "Find two pieces: 2 / 2" } }, "objectives, steps and completion agree")
		local pushed = env.sent("QuestUpdate", owner)
		T.eq({ pushed[1][1].event, pushed[1][1].quest.canClaim }, { "Completed", true }, "the player's interface is told (pending-reward indicator)")
		T.eq({ g.Data.getCoins(owner), g.Progression.hasAbility(owner, "TestGuard") }, { 0, false }, "completing is not claiming")
		T.eq(admin(g, owner, "CompleteQuest", owner, "Gift"), { false, "AlreadyCompleted" })

		env.advance(1)
		T.eq(env.invoke("QuestAction", owner, "Claim", "Gift").ok, true)
		T.eq({ g.Data.getCoins(owner), g.Progression.hasAbility(owner, "TestGuard") }, { 40, true })

		T.eq(admin(g, owner, "ResetQuest", owner, "Gift"), { false, "NeedsConfirmation" })
		env.clearSent()
		outcome, result = admin(g, owner, "ResetQuest", owner, "Gift", true)
		T.eq(outcome, { true })
		local reset = result.data.target.quests[1]
		T.eq({ reset.status, reset.rewardTaken, reset.objectives }, { "Active", true, { "Defeat bosses: 0 / 2", "Find two pieces: 0 / 2" } })
		T.eq(g.Data.getSection(owner, "quests").states.Gift, { claimed = true }, "only the fact that the reward was taken is kept")
		local refreshed = env.sent("QuestUpdate", owner)
		T.eq({ refreshed[#refreshed][1].event, refreshed[#refreshed][1].quests[1].canClaim }, { "Refresh", false }, "the indicator goes away with it")
		T.eq(admin(g, owner, "ResetQuest", owner, "Gift", true), { false, "NothingToReset" })

		-- Done again (by playing or by the owner): completed, but nothing to claim.
		env.interact(owner, env.questObject("A", env.MAP.hub + V3(30, 3, 60)))
		T.eq(questView(g, owner, "Gift").steps[1].objectives[2].value, 1, "it counts again from zero")
		T.eq(admin(g, owner, "CompleteQuest", owner, "Gift"), { true })
		local again = questView(g, owner, "Gift")
		T.eq({ again.status, again.canClaim }, { "Claimed", false })
		env.advance(1)
		local claim = env.invoke("QuestAction", owner, "Claim", "Gift")
		T.eq({ claim.ok, claim.reason }, { false, "AlreadyClaimed" })
		T.eq({ g.Data.getCoins(owner), #env.logs("PROGRESSION_ABILITY_UNLOCKED") }, { 40, 1 }, "no second reward")
		T.eq(#env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- persistence
	T.test("administrative changes are applied in memory, saved with priority, confirmed on request, and survive leaving", function()
		local g = game(2, 1)
		local owner, other, env = g.p[1], g.p[2], g.env
		local store = env.dataStore()
		env.advance(soon(g))

		local _, result = admin(g, owner, "SetLevel", other, 12)
		T.eq(result.saved, "Pending")
		T.eq(store.data.u_2.progression.level, nil, "applied, not written yet")
		T.eq(({ admin(g, owner, "AddCoins", other, 250) })[2].saved, "Pending")
		T.eq(({ admin(g, owner, "GrantSkill", other, "TestGuard") })[2].saved, "Pending")
		T.eq(({ admin(g, owner, "Heal", other) })[2].saved, nil, "nothing to save")
		env.advance(soon(g))
		T.eq({ store.data.u_2.progression.level, store.data.u_2.currencies.coins, store.data.u_2.abilities.unlocked }, { 12, 250, { TestGuard = true } }, "saved soon, without waiting for the autosave")

		T.eq(admin(g, owner, "AddCoins", other, 1), { true })
		env.advance(soon(g))
		T.eq(store.data.u_2.currencies.coins, 251, "a change the data layer does not prioritize by itself is still saved soon")

		T.eq(admin(g, owner, "RemoveCoins", other, 1), { true })
		T.eq(admin(g, owner, "AddCoins", other, 1), { true })
		local outcome, confirmed = admin(g, owner, "SaveNow", other)
		T.eq({ outcome, confirmed.saved, store.data.u_2.currencies.coins }, { { true }, "Confirmed", 251 })

		local userId, withSkill = other.UserId, g.Stats.get(other)
		env.removePlayer(other)
		local back = env.addPlayer(userId)
		env.advance(0.1)
		T.eq({ g.Progression.getLevel(back), g.Data.getCoins(back), g.Progression.hasAbility(back, "TestGuard") }, { 12, 251, true })
		T.eq(g.Stats.get(back), withSkill, "the same substats, from the saved roll")

		-- A player who left cannot be edited.
		env.removePlayer(back)
		T.eq(admin(g, owner, "AddCoins", userId, 5), { false, "InvalidTarget" })
		T.eq(store.data.u_2.currencies.coins, 251)
		T.eq(#env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- player and arena
	T.test("heal and teleports: no teleport gives access to a fight, and it takes access away", function()
		local g = game(2, 1)
		local owner, fighter, env = g.p[1], g.p[2], g.env
		env.humanoid(fighter).Health = 10
		T.eq(admin(g, owner, "Heal", fighter), { true })
		T.eq(env.humanoid(fighter).Health, env.humanoid(fighter).MaxHealth)

		assert(env.summon(fighter).ok)
		local boss = assert(env.arenaBoss(fighter))
		T.eq(admin(g, owner, "GoToPlayer", owner), { false, "InvalidTarget" })
		T.eq(admin(g, owner, "GoToPlayer", fighter), { true })
		T.ok((env.root(owner).Position - env.root(fighter).Position).Magnitude < 10, "the owner is beside the fighter, inside the arena")
		env.advance(env.GameConfig.Arena.TickInterval + 0.5)
		T.eq({ env.arenaBoss(owner), owner:GetAttribute("InArena") }, { nil, false }, "standing there is not taking part")
		local health = boss.humanoid.Health
		env.nextToBoss(owner)
		env.advance(1)
		env.fire("BasicAttack", owner)
		T.eq(boss.humanoid.Health, health, "and the owner cannot hit the boss")

		T.eq(admin(g, owner, "TeleportToHub", fighter), { true })
		T.ok((env.root(fighter).Position - env.MAP.hub).Magnitude < 30, "back at the hub")
		env.place(fighter, env.MAP.center) -- walks (or cheats) back in
		env.advance(env.GameConfig.Arena.TickInterval + 0.5)
		T.eq(env.arenaBoss(fighter), nil, "the access went with the teleport: only the gate gives it back")

		T.eq(admin(g, owner, "TeleportToGate", fighter), { true })
		T.ok((env.root(fighter).Position - env.MAP.gate).Magnitude < 60, "near the Boss Gate")
		env.kill(fighter)
		T.eq(admin(g, owner, "Heal", fighter), { false, "NoCharacter" })
		T.eq(admin(g, owner, "TeleportToHub", fighter), { false, "NoCharacter" })
		T.eq(#env.takeErrors(), 0)
	end)

	T.test("arena: the picture, changes refused during a fight, ending without rewards, clearing the queue", function()
		local g = game(4, 1)
		local owner, summoner, waiting, late, env = g.p[1], g.p[2], g.p[3], g.p[4], g.env
		local rules = env.GameConfig.Arena
		assert(env.summon(summoner).ok)
		env.pressGate(owner)
		env.pressGate(waiting)
		env.pressGate(late)
		local boss = assert(env.arenaBoss(summoner))
		g.env.server("CombatService").damageBoss(summoner, boss, boss.humanoid.Health * 0.9) -- well above 5%
		env.advance(rules.ActionCooldown + 0.1)
		env.fire("ArenaAction", waiting, "ToggleQueue")
		env.fire("ArenaAction", late, "ToggleQueue")

		local _, picture = admin(g, owner, "Refresh", summoner)
		local arena = picture.data.arena
		T.eq({ arena.state, arena.queue, #arena.participants, arena.boss.element, picture.data.target.inCombat }, { "ACTIVE", { 3, 4 }, 4, boss.config.element, true })

		-- Changes that would interfere with the fight wait for the player to leave it.
		T.eq(admin(g, owner, "SetLevel", summoner, 50), { false, "InCombat" })
		T.eq(admin(g, owner, "GrantSkill", summoner, "TestFlame"), { false, "InCombat" })
		T.eq(admin(g, owner, "GrantItem", summoner, "MagmaHeart"), { false, "InCombat" })
		T.eq({ g.Progression.getLevel(summoner), #g.Progression.getUnlockedAbilities(summoner) }, { 1, 0 })
		T.eq(admin(g, owner, "AddCoins", summoner, 3), { true }, "coins do not interfere")

		T.eq(admin(g, owner, "ClearQueue"), { false, "NeedsConfirmation" })
		T.eq(admin(g, owner, "ClearQueue", nil, nil, true), { true })
		T.eq({ g.Arena.getStatus().queue, waiting:GetAttribute("QueuePosition"), late:GetAttribute("QueuePosition") }, { {}, 0, 0 })
		T.eq(admin(g, owner, "ClearQueue", nil, nil, true), { false, "QueueEmpty" })
		env.advance(rules.ActionCooldown + 0.1)
		env.fire("ArenaAction", waiting, "ToggleQueue") -- back in line

		T.eq(admin(g, owner, "EndEncounter"), { false, "NeedsConfirmation" })
		T.ok(env.arenaBoss(summoner), "still fighting")
		T.eq(admin(g, owner, "EndEncounter", nil, nil, true), { true })
		T.eq(g.Arena.getStatus().state, "CLEANUP")
		T.eq({ #env.sent("Reward"), g.Data.getCoins(summoner), g.Progression.getXp(summoner) }, { 0, 3, 0 }, "an encounter ended by the owner pays nothing")
		T.eq(questView(g, summoner, "Gift").steps[1].objectives[1].value, 0, "and counts for no quest")
		T.eq(admin(g, owner, "EndEncounter", nil, nil, true), { false, "NothingToEnd" })

		env.advance(rules.CleanupDelay + env.GameConfig.Boss.DespawnDelay + 1)
		T.eq(#env.bossModels(), 0, "no orphan boss")
		local status = g.Arena.getStatus()
		T.eq({ status.state, status.reservedBy, status.queue }, { "RESERVED", 3, {} }, "the queue moved on as after any fight")

		-- A reservation is ended the same way; nothing is left held.
		T.eq(admin(g, owner, "EndEncounter", nil, nil, true), { true })
		T.eq({ g.Arena.getStatus().state, g.Arena.getStatus().reservedBy }, { "IDLE", nil })
		T.eq(env.sent("ArenaEvent", waiting, "ReservationEnded")[1][2], "AdminEnded")
		T.eq(admin(g, owner, "SetLevel", summoner, 50), { true }, "allowed once the fight is over")
		assert(env.summon(late).ok) -- the arena works normally afterwards
		T.eq(#env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- record
	T.test("every administrative action is recorded with who, whom, what, before and after; the record is bounded", function()
		local g = game(2, 1, function(env)
			env.server("Admin.AdminConfig").LogSize = 6
		end)
		local owner, other = g.p[1], g.p[2]
		admin(g, owner, "AddCoins", other, 100)
		admin(g, owner, "RemoveCoins", other, 500)
		local history = g.Admin.getHistory()
		T.eq(#history, 2)
		local first, second = history[1], history[2]
		T.ok(type(first.at) == "number" and first.at > 0, "time of the action")
		first.at, second.at = nil, nil
		T.eq(first, { admin = 1, target = 2, action = "AddCoins", value = "100", before = "0", after = "100", ok = true })
		T.eq(second, { admin = 1, target = 2, action = "RemoveCoins", value = "500", before = "100", after = "100", ok = false, reason = "NotEnoughCoins" })
		T.ok(string.find(g.env.logs("ADMIN_ACTION")[1], "AddCoins", 1, true), "also in the server log")

		for amount = 1, 10 do
			admin(g, owner, "AddCoins", other, amount)
		end
		history = g.Admin.getHistory()
		T.eq({ #history, history[#history].value, history[1].value }, { 6, "10", "5" }, "the oldest entries are dropped")
		local _, picture = admin(g, owner, "Refresh")
		T.ok(#picture.data.log <= g.config.LogShown and picture.data.log[#picture.data.log].action == "AddCoins")
		T.eq(#g.Admin.getHistory(), 6, "looking is not recorded")
	end)
end
