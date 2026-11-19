-- Consumables (Phase 3, contract section 5): activation rules, time only while
-- online, saving on leave, GainModifiers source and the UseConsumable handler.
return function(T)
	local THU_19 = 1795057200 -- 2026-11-19 00h Brasília
	local KINDS = { Experience = "Xp", Wealth = "Coins", Fortune = "DropChance", Mastery = "Mastery" }

	local function game(prepare: ((env: any) -> ())?)
		local env = T.env()
		env.setTime(THU_19 + 3600)
		if prepare then
			prepare(env)
		end
		env.boot({ ai = false })
		local player = env.addPlayer(1)
		env.advance(1)
		local g = {
			env = env,
			player = player,
			Config = env.shared("Config.Consumables"),
			Service = env.server("Economy.BoostService"),
			Gain = env.server("Economy.GainModifiers"),
			Data = env.server("PlayerDataService"),
		}
		function g.give(resourceId: string, amount: number?)
			g.Data.addResource(g.player, resourceId, amount or 1)
		end
		function g.use(resourceId: any)
			g.env.advance(0.6) -- past UseCooldown
			return g.env.invoke("UseConsumable", g.player, resourceId)
		end
		function g.boosts()
			return g.Service.get(g.player)
		end
		function g.count(resourceId: string)
			return g.Data.getResource(g.player, resourceId)
		end
		function g.mult(kind: string)
			return g.Gain.multiplier(g.player, kind)
		end
		return g
	end

	local function near(actual: number, expected: number, slack: number, message: string?)
		T.ok(math.abs(actual - expected) <= slack, `{message or "value"}: expected {expected} (±{slack}), got {actual}`)
	end

	---------------------------------------------------------------- config and pure rule
	T.test("config: twelve potions of Config/Resources, contract bonuses, 30 min dose, 120 min cap", function()
		local env = T.env()
		local C = env.shared("Config.Consumables")
		local Resources = env.shared("Config.Resources")
		local count = 0
		for id, potion in C.Potions do
			count += 1
			T.ok(Resources.Definitions[id] ~= nil, `{id} is a resource`)
			T.eq(id, potion.type .. C.Tiers[potion.tier])
		end
		T.eq(count, 12)
		T.eq(C.Bonus, {
			Experience = { 0.10, 0.25, 0.50 },
			Wealth = { 0.10, 0.25, 0.50 },
			Fortune = { 0.05, 0.15, 0.25 },
			Mastery = { 0.10, 0.20, 0.35 },
		})
		T.eq({ C.DoseSeconds, C.MaxSeconds, C.SourceId }, { 1800, 7200, "Potion" })
		local Gain = env.server("Economy.GainModifiers")
		for typeName, def in C.Types do
			T.eq(def.kind, KINDS[typeName])
			T.ok(Gain.Kinds[def.kind], "a GainModifiers kind (never a combat attribute)")
		end
	end)

	T.test("rule: start, extend, convert up by value, refuse weaker, refuse past the cap", function()
		local B = T.env().server("Economy.BoostService")
		T.eq(B.activate(nil, "Experience", 1), { tier = 1, remaining = 1800 })
		T.eq(B.activate({ tier = 1, remaining = 1000 }, "Experience", 1), { tier = 1, remaining = 2800 }, "same tier extends, same intensity")
		T.eq(B.activate({ tier = 1, remaining = 1800 }, "Experience", 2), { tier = 2, remaining = 720 + 1800 }, "1800 x 10% / 25% + dose")
		T.eq(B.activate({ tier = 2, remaining = 7200 }, "Fortune", 3), { tier = 3, remaining = 6120 }, "worst case of the contract")
		T.eq(select(2, B.activate({ tier = 2, remaining = 10 }, "Wealth", 1)), "StrongerActive")
		T.eq(select(2, B.activate({ tier = 1, remaining = 5401 }, "Wealth", 1)), "DurationCap")
		T.eq(B.activate({ tier = 1, remaining = 5400 }, "Wealth", 1), { tier = 1, remaining = 7200 }, "exactly 120 min is allowed")
		-- conversion never gains value and never passes the cap, for every pair and time
		local C = T.env().shared("Config.Consumables")
		for typeName, bonuses in C.Bonus do
			for low = 1, 3 do
				for high = low + 1, 3 do
					for _, remaining in { 1, 1799, 1800, 3600, 5400, 7200 } do
						local entry = B.activate({ tier = low, remaining = remaining }, typeName, high)
						T.ok(entry ~= nil, `{typeName} {low}->{high} at {remaining}s is accepted`)
						local value = (entry.remaining - 1800) * bonuses[high]
						T.ok(value <= remaining * bonuses[low] + 1e-6, "value (seconds x bonus) is not created")
						T.ok(value > remaining * bonuses[low] - bonuses[high] - 1e-6, "floor loses less than one second")
						T.ok(entry.remaining <= 7200)
					end
				end
			end
		end
	end)

	---------------------------------------------------------------- activation
	T.test("using a potion: one unit paid, section saved, Potion source set, Boosts pushed", function()
		local g = game()
		g.give("ExperienceBasic", 2)
		g.env.clearSent()
		local answer = g.use("ExperienceBasic")
		T.eq(answer.ok, true)
		T.eq(answer.boosts, { Experience = { tier = 1, remaining = 1800 } })
		T.eq(g.count("ExperienceBasic"), 1)
		T.eq(g.Data.getSection(g.player, "boosts").Experience, { tier = 1, remaining = 1800 })
		near(g.mult("Xp"), 1.10, 1e-9, "Xp multiplier")
		T.eq(g.mult("Coins"), 1, "other kinds untouched")
		local pushes = g.env.sent("EconomyEvent", g.player)
		T.eq(#pushes, 1)
		T.eq(pushes[1][1].kind, "Boosts")
		T.eq(pushes[1][1].boosts.Experience.tier, 1)
		T.eq(g.player:GetAttribute("Resource_ExperienceBasic"), 1, "inventory mirror follows")
	end)

	T.test("empty inventory and hostile arguments: refused, nothing changes", function()
		local g = game()
		local before = g.Data.getSnapshot(g.player)
		T.eq(g.use("ExperienceBasic").reason, "NoItem")
		for _, bad in { nil, 5, true, {}, "ReforgeCrystal", "Experience", string.rep("x", 500), "ExperienceBasic\0" } do
			T.eq(g.use(bad).reason, "UnknownItem")
		end
		T.eq(g.Data.getSnapshot(g.player).boosts, before.boosts)
		T.eq(g.mult("Xp"), 1)
		g.give("WealthBasic", 3)
		g.env.advance(0.6)
		T.eq(g.env.invoke("UseConsumable", g.player, "WealthBasic").ok, true)
		T.eq(g.env.invoke("UseConsumable", g.player, "WealthBasic").reason, "TooFast", "rate limit")
		T.eq(g.count("WealthBasic"), 2, "the refused call spent nothing")
	end)

	T.test("same tier extends; stronger replaces by value; weaker is refused without spending", function()
		local g = game()
		g.give("MasteryBasic", 3)
		g.give("MasteryAdvanced", 1)
		g.use("MasteryBasic")
		local second = g.use("MasteryBasic").boosts.Mastery
		T.eq(second.tier, 1)
		near(second.remaining, 3600, 2, "extended")
		near(g.mult("Mastery"), 1.10, 1e-9, "intensity not stacked")
		local before = second.remaining
		local replaced = g.use("MasteryAdvanced").boosts.Mastery
		T.eq(replaced.tier, 2)
		near(replaced.remaining, before // 2 + 1800, 2, "floor(remaining x 10/20) + dose")
		near(g.mult("Mastery"), 1.20, 1e-9)
		local refused = g.use("MasteryBasic")
		T.eq(refused.reason, "StrongerActive")
		T.eq(g.count("MasteryBasic"), 1, "the weaker potion stays in the inventory")
		T.eq(refused.boosts.Mastery.tier, 2)
	end)

	T.test("120 min cap: the dose that would pass it is refused and kept; usable again later", function()
		local g = game()
		g.give("FortuneBasic", 5)
		for _ = 1, 4 do
			T.eq(g.use("FortuneBasic").ok, true)
		end
		local full = g.boosts().Fortune.remaining
		T.ok(full <= 7200 and full > 7190)
		T.eq(g.use("FortuneBasic").reason, "DurationCap")
		T.eq(g.count("FortuneBasic"), 1)
		g.env.advance(full - 5400 + 2) -- down to 90 min
		T.eq(g.use("FortuneBasic").ok, true)
		T.ok(g.boosts().Fortune.remaining <= 7200)
		T.eq(g.count("FortuneBasic"), 0)
	end)

	T.test("different types run together, each with its own time and kind", function()
		local g = game()
		for typeName in KINDS do
			g.give(typeName .. "Superior")
		end
		for typeName in KINDS do
			T.eq(g.use(typeName .. "Superior").ok, true)
		end
		local boosts = g.boosts()
		for typeName, kind in KINDS do
			T.eq(boosts[typeName].tier, 3)
			near(g.mult(kind), 1 + g.Config.Bonus[typeName][3], 1e-9, kind)
		end
		near(boosts.Experience.remaining - boosts.Mastery.remaining, 0, 3, "each started 0.6 s apart")
	end)

	T.test("no potion changes combat attributes", function()
		local g = game()
		local function stats()
			local values = {}
			for name, value in g.player:GetAttributes() do
				if string.sub(name, 1, 4) == "Stat" then
					values[name] = value
				end
			end
			return values
		end
		local before = stats()
		for typeName in KINDS do
			g.give(typeName .. "Superior")
			g.use(typeName .. "Superior")
		end
		g.env.advance(2)
		T.eq(stats(), before)
	end)

	---------------------------------------------------------------- time
	T.test("ticks write only with an active potion: none without one or after expiry; no save or remote per tick", function()
		local g = game()
		local writes = 0
		local update = g.Data.update
		g.Data.update = function(player, section, ...)
			if section == "boosts" then
				writes += 1
			end
			return update(player, section, ...)
		end
		g.env.advance(30)
		T.eq(writes, 0, "no potion: nothing processed")
		g.give("WealthBasic")
		T.eq(g.use("WealthBasic").ok, true)
		writes = 0
		local store = g.env.dataStore()
		local stored, pushes = store.writes, #g.env.sent("EconomyEvent", g.player)
		g.env.advance(10)
		T.ok(writes >= 9 and writes <= 11, `one in-memory discount per second while active, got {writes}`)
		T.ok(store.writes - stored <= 1, `no DataStore write per tick (normal saves only), got {store.writes - stored} in 10 s`)
		T.eq(#g.env.sent("EconomyEvent", g.player), pushes, "no remote per tick")
		g.env.advance(1800)
		T.eq(g.boosts(), {})
		T.eq(g.mult("Coins"), 1, "the bonus ends with the potion")
		writes = 0
		g.env.advance(30)
		T.eq(writes, 0, "expired: nothing processed")
		g.Data.update = update
	end)

	T.test("time runs online (HUB included) and the bonus ends at zero", function()
		local g = game()
		g.give("WealthBasic")
		g.use("WealthBasic")
		g.env.advance(600)
		near(g.boosts().Wealth.remaining, 1200, 2, "10 min online")
		g.env.clearSent()
		g.env.advance(1205)
		T.eq(g.boosts(), {}, "expired")
		T.eq(g.mult("Coins"), 1, "source cleared")
		local pushes = g.env.sent("EconomyEvent", g.player)
		T.eq(#pushes, 1)
		T.eq(pushes[1][1].boosts, {})
	end)

	T.test("leaving saves the remaining time; offline time is not counted; reconnecting restores nothing extra", function()
		local g = game()
		g.give("ExperienceAdvanced")
		g.use("ExperienceAdvanced")
		g.env.advance(300)
		g.env.removePlayer(g.player)
		g.env.advance(30)
		local saved = g.env.dataStore().data.u_1.boosts.Experience
		T.eq(saved.tier, 2)
		near(saved.remaining, 1500, 2, "saved on leave")
		T.no(g.env.dataStore().data.u_1.session, "released")
		g.env.advance(3000) -- offline
		local again = g.env.addPlayer(1)
		g.env.advance(1)
		local back = g.Service.get(again).Experience
		near(back.remaining, saved.remaining, 2, "same time after reconnecting")
		near(g.Gain.multiplier(again, "Xp"), 1.25, 1e-9, "bonus back on load")
		g.env.advance(100)
		near(g.Service.get(again).Experience.remaining, saved.remaining - 100, 3, "and runs again")
	end)

	T.test("server shutdown saves the remaining time", function()
		local g = game()
		g.give("FortuneAdvanced")
		g.use("FortuneAdvanced")
		g.env.advance(200)
		g.env.close()
		g.env.advance(10)
		near(g.env.dataStore().data.u_1.boosts.Fortune.remaining, 1600, 3)
	end)

	T.test("a broken saved section is repaired on load", function()
		local g = game(function(env)
			env.dataStore().data.u_1 = {
				version = 4,
				currencies = { coins = 0 },
				items = {},
				boosts = { v = 1, Experience = { tier = 9, remaining = 50 }, Wealth = { tier = 2, remaining = 99999 }, Fortune = { tier = 1, remaining = 0.5 }, Junk = 1 },
			}
		end)
		local boosts = g.Data.getSection(g.player, "boosts")
		T.no(boosts.Experience)
		T.no(boosts.Fortune)
		T.no(boosts.Junk)
		T.eq(boosts.Wealth.tier, 2)
		T.ok(boosts.Wealth.remaining <= 7200)
		near(g.mult("Coins"), 1.25, 1e-9)
	end)

	T.test("a session that is never saved uses nothing", function()
		local env = T.env()
		env.world.config.isStudio = true
		env.buildWorld()
		env.dataStore().failing = true
		env.startServer()
		local player = env.addPlayer(1)
		env.advance(5)
		local Data = env.server("PlayerDataService")
		Data.addResource(player, "WealthBasic", 1)
		env.advance(1)
		T.eq(env.invoke("UseConsumable", player, "WealthBasic").reason, "NotPersistent")
		T.eq(Data.getResource(player, "WealthBasic"), 1)
		T.eq(env.server("Economy.GainModifiers").multiplier(player, "Coins"), 1)
	end)
end
