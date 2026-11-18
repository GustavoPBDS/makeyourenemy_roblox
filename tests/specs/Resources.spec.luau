-- Stackable resources (Game Design V2, Phase 1 stage A): ResourceService rules,
-- the Resource_<id> attribute the client reads, quest rewards with resources and
-- the owner's panel actions. Quests here are test fixtures; no official quest
-- gives a resource. Contract: docs/design-v2/PHASE1_CONTRACT.md section 3.
return function(T)
	local CRYSTAL = "ReforgeCrystal"
	local ATTRIBUTE = "Resource_ReforgeCrystal"

	local function quest(fields: { [string]: any })
		local def = {
			name = "Test quest",
			description = "A quest that only exists in tests.",
			steps = { { description = "Only step", objectives = { { id = "bosses", type = "DefeatBoss", count = 1, description = "Defeat a boss" } } } },
		}
		for key, value in fields do
			def[key] = value
		end
		return def
	end

	local function game(quests: { [string]: any }?, prepare: ((env: any) -> ())?)
		local env = T.env()
		local catalog = env.shared("Config.Quests")
		table.clear(catalog)
		for id, def in quests or {} do
			catalog[id] = def
		end
		local config = env.server("Admin.AdminConfig")
		config.OwnerUserId = 1
		if prepare then
			prepare(env)
		end
		env.boot({ ai = false })
		return {
			env = env,
			config = config,
			Data = env.server("PlayerDataService"),
			Resources = env.server("ResourceService"),
			Quests = env.server("QuestService"),
		}
	end

	T.test("grant and spend: only known resources, whole amounts, allowed sources; never negative", function()
		local g = game()
		local player = g.env.addPlayer(1)
		T.eq(g.Resources.get(player, CRYSTAL), 0)
		T.eq({ g.Resources.grant(player, "Gems", 1, "Admin") }, { false, "UnknownResource" })
		T.eq({ g.Resources.grant(player, 5, 1, "Admin") }, { false, "UnknownResource" })
		for _, bad in { 0, -2, 1.5, 0 / 0, math.huge, "1", {} } do
			T.eq({ g.Resources.grant(player, CRYSTAL, bad, "Admin") }, { false, "InvalidAmount" }, `grant {tostring(bad)}`)
			T.eq({ g.Resources.spend(player, CRYSTAL, bad) }, { false, "InvalidAmount" }, `spend {tostring(bad)}`)
		end
		T.eq({ g.Resources.grant(player, CRYSTAL, 1, "Drop") }, { false, "InvalidSource" }, "no drop source in Phase 1 (D10)")
		T.eq({ g.Resources.grant(player, CRYSTAL, 1, nil) }, { false, "InvalidSource" })
		T.eq(g.Resources.get(player, CRYSTAL), 0, "nothing granted by the refusals")

		T.eq({ g.Resources.grant(player, CRYSTAL, 3, "Admin") }, { true })
		T.eq(#g.env.logs("RESOURCE_GRANTED"), 1)
		T.eq({ g.Resources.spend(player, CRYSTAL, 4) }, { false, "Insufficient" })
		T.eq({ g.Resources.spend(player, CRYSTAL, 2) }, { true })
		T.eq(g.Resources.get(player, CRYSTAL), 1)
	end)

	T.test("the client reads the amount from the Resource_<id> attribute: on load and after every change", function()
		local g = game()
		local player = g.env.addPlayer(1)
		g.env.advance(0.1)
		T.eq(player:GetAttribute(ATTRIBUTE), 0, "shown as 0 for a new player")
		g.Resources.grant(player, CRYSTAL, 2, "Admin")
		g.env.advance(0.1)
		T.eq(player:GetAttribute(ATTRIBUTE), 2)
		g.Data.addCoins(player, 100)
		T.eq({ g.Data.transact(player, { coins = 100, resources = { [CRYSTAL] = 1 } }) }, { true })
		g.env.advance(0.1)
		T.eq(player:GetAttribute(ATTRIBUTE), 1, "changes made by another system through transact are mirrored too")

		g.env.removePlayer(player)
		local again = g.env.addPlayer(1)
		g.env.advance(0.1)
		T.eq(again:GetAttribute(ATTRIBUTE), 1, "the saved amount comes back on the next session")
	end)

	T.test("quest rewards can give resources: validated by the catalog, granted once on claim", function()
		local g = game({
			Gift = quest({ rewards = { coins = 10, resources = { [CRYSTAL] = 2 } } }),
			BadId = quest({ rewards = { resources = { Gems = 1 } } }),
			BadAmount = quest({ rewards = { resources = { [CRYSTAL] = 0 } } }),
			Empty = quest({ rewards = { resources = {} } }),
		})
		T.eq(#g.env.logs("QUEST_CONFIG_INVALID"), 3, "unknown resource, amount 0 and an empty table are refused")
		local player = g.env.addPlayer(1)
		local views = g.Quests.getViews(player)
		T.eq(#views, 1)
		T.eq(views[1].rewards.resources, { [CRYSTAL] = 2 }, "the view shows it")

		assert(g.Quests.forceComplete(player, "Gift"))
		local ok, reason, granted = g.Quests.claim(player, "Gift")
		T.eq({ ok, reason }, { true, nil })
		T.eq(granted.resources, { [CRYSTAL] = 2 })
		T.eq(g.Resources.get(player, CRYSTAL), 2)
		T.eq({ g.Quests.claim(player, "Gift") }, { false, "AlreadyClaimed" })
		T.eq(g.Resources.get(player, CRYSTAL), 2, "never twice")
		local log = g.env.logs("QUEST_CLAIMED")[1]
		T.ok(string.find(log, "ReforgeCrystal:2", 1, true), "the claim log names what was given")
	end)

	T.test("owner panel: Give / Take per resource, through ResourceService; Take needs confirmation", function()
		local g = game()
		local owner = g.env.addPlayer(1)
		local other = g.env.addPlayer(2)
		local function admin(who, action, target, value, confirm)
			g.env.advance(g.config.ActionCooldown + 0.01)
			local result = g.env.invoke("AdminRequest", who, action, target.UserId, value, confirm)
			return { result.ok, result.reason }
		end
		T.eq(admin(owner, "GiveReforgeCrystal", other, 5), { true })
		T.eq(g.Resources.get(other, CRYSTAL), 5)
		T.eq(admin(owner, "GiveReforgeCrystal", other, 0), { false, "InvalidValue" })
		T.eq(admin(owner, "TakeReforgeCrystal", other, 2), { false, "NeedsConfirmation" })
		T.eq(admin(owner, "TakeReforgeCrystal", other, 2, true), { true })
		T.eq(admin(owner, "TakeReforgeCrystal", other, 9, true), { false, "Insufficient" })
		T.eq(g.Resources.get(other, CRYSTAL), 3)
		T.eq(admin(other, "GiveReforgeCrystal", other, 5)[1], false, "nobody but the owner")
		T.eq(g.Resources.get(other, CRYSTAL), 3)
	end)
end
