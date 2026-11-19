-- Daily missions and the 7-day cycle (Phase 3, contract section 7). The cycle
-- rules are checked on the pure module; the service on a real server with
-- SYNTHETIC facts (GameEvents in the E-A format): the objective types are the
-- quests' own, already covered against real fights by Quests and MasteryLive.
return function(T)
	local THU_19 = 1795057200 -- 2026-11-19 00h Brasília, dayId 20776
	local DAY = 86400

	-- Four groups, 8 minutes: every draw takes all four (deterministic content).
	local function fixedPool()
		return {
			Beat = { name = "Defeat {n} bosses", objective = { type = "DefeatBoss" }, targetByStage = { Early = 1, Mid = 1, End = 1 }, minutes = 2, group = "A" },
			Hurt = { name = "Deal {n} damage", objective = { type = "DealDamage" }, targetByStage = { Early = 10, Mid = 10, End = 10 }, minutes = 2, group = "B" },
			Last = { name = "Final blow", objective = { type = "FinalBlow" }, targetByStage = { Early = 1, Mid = 1, End = 1 }, minutes = 2, group = "C" },
			Water = { name = "Water boss", objective = { type = "DefeatBoss", element = "Water" }, targetByStage = { Early = 1, Mid = 1, End = 1 }, minutes = 2, group = "D" },
		}
	end

	local function game(pool: any?, prepare: ((env: any) -> ())?)
		local env = T.env()
		env.setTime(THU_19 + 3600)
		local daily = env.shared("Config.Daily")
		daily.DevPool = pool or fixedPool()
		if prepare then
			prepare(env)
		end
		env.boot({ ai = false })
		local player = env.addPlayer(1)
		env.advance(1)
		local g = {
			env = env,
			player = player,
			Daily = daily,
			Service = env.server("Daily.DailyService"),
			Data = env.server("PlayerDataService"),
			Progression = env.server("ProgressionService"),
			Events = env.server("GameEvents"),
		}
		function g.section()
			return g.Data.getSection(g.player, "daily")
		end
		function g.view()
			return g.Service.describe(g.player)
		end
		function g.defeat(element: string?)
			g.Events.fire("BossDefeated", g.player, { elements = { [element or "Fire"] = true }, itemIds = {}, familyId = "HumanoidAgile", category = "Standard", died = false, damageTaken = 0, duration = 10 })
		end
		function g.hit(amount: number, killing: boolean?)
			g.Events.fire("DamageDealt", g.player, { amount = amount, normalized = 0.1, killing = killing == true, delivery = "Hit" })
		end
		function g.wallet()
			return { g.Data.getCoins(g.player), g.Data.getResource(g.player, "ReforgeCrystal") }
		end
		return g
	end

	---------------------------------------------------------------- catalog and draw
	T.test("catalogs are valid: provisional pool, official pool, reward resources", function()
		local env = T.env()
		local Service = env.server("Daily.DailyService")
		local daily = env.shared("Config.Daily")
		T.eq(Service.validate(daily.DevPool), {})
		T.eq(Service.validate(daily.Pool), {})
		T.eq(daily.Pool, {}, "official catalog is the owner's: empty until defined")
		T.eq({ daily.Missions, daily.Required, daily.CycleLength, daily.MaxMissed }, { 4, 3, 7, 2 })
		T.eq(daily.CycleReward, { ReforgeCrystal = 1 })
		local bad = { X = { name = "x", objective = { type = "ReachLevel" }, targetByStage = { Early = 1 }, minutes = 1, group = "g" } }
		T.eq(#Service.validate(bad), 1, "Live types (progression already reached) are refused")
		local spend = { X = { name = "x", objective = { type = "DealDamage", count = 1 }, targetByStage = { Early = 0 }, minutes = 1, group = "g" } }
		T.ok(#Service.validate(spend) >= 1, "targets are validated by the objective type")
	end)

	T.test("draw: deterministic per player, day and revision; distinct groups; minutes 5-10", function()
		local env = T.env()
		local Gen = env.server("Daily.DailyGenerator")
		local pool = env.shared("Config.Daily").DevPool
		local yes = { tagOn = function() return true end, owns = function() return true end, ownsElement = function() return true end, meets = function() return true end }
		local seed = Gen.seed(1, 20776, 1)
		T.eq(Gen.seed(1, 20776, 1), seed)
		T.ok(Gen.seed(2, 20776, 1) ~= seed and Gen.seed(1, 20777, 1) ~= seed and Gen.seed(1, 20776, 2) ~= seed)
		local a = Gen.draw(pool, "Early", seed, yes)
		T.eq(Gen.draw(pool, "Early", seed, yes), a, "same inputs, same missions")
		T.eq(#a, 4)
		local groups, minutes = {}, 0
		for _, mission in a do
			T.no(groups[pool[mission.id].group], "one mission per group")
			groups[pool[mission.id].group] = true
			minutes += pool[mission.id].minutes
			T.eq(mission.target, pool[mission.id].targetByStage.Early)
		end
		T.ok(minutes >= 5 and minutes <= 10, `minutes {minutes}`)
		-- filters: a skill the player does not own, a capability that is off
		local noFireball = table.clone(yes)
		noFireball.owns = function(id)
			return id ~= "Fireball"
		end
		for _ = 1, 20 do
			for _, mission in Gen.draw(pool, "Early", Gen.seed(math.random(1, 1e6), 20776, 1), noFireball) or {} do
				T.no(pool[mission.id].objective.skills, "never a mission for a skill the player lacks")
			end
		end
		T.eq(Gen.doable({ objective = { type = "DefeatBoss" }, requires = { "Healing" } }, { tagOn = function() return false end }), false, "unavailable mechanic")
		-- fewer than 3 doable groups: no set (the day is skipped)
		T.eq(Gen.draw({ A = pool.DevDefeat, B = pool.DevDamage }, "Early", seed, yes), nil)
	end)

	---------------------------------------------------------------- cycle rules
	T.test("cycle: starts on the first counted day; 2 misses allowed, the 3rd restarts; a day never counts twice", function()
		local Cycle = T.env().server("Daily.DailyCycle")
		local c = Cycle.read(nil)
		Cycle.advance(c, 100)
		Cycle.advance(c, 103) -- days before the first counted one are not misses
		T.eq({ c.n, c.missed }, { 0, 0 })
		-- §13 example: Mon ok, Tue ok, Wed miss, Thu ok, Fri ok, Sat miss, Sun ok -> 5/7, 2/2
		local day = 103
		for _, played in { true, true, false, true, true, false, true } do
			Cycle.advance(c, day)
			if played then
				T.ok(Cycle.count(c, day))
			end
			day += 1
		end
		Cycle.advance(c, day)
		T.eq({ c.n, c.missed }, { 5, 2 })
		T.eq(Cycle.count(c, day - 1), nil, "an already processed day cannot be counted again")
		-- a 3rd miss restarts (rewards are not the cycle's business: they stay)
		Cycle.advance(c, day + 1)
		T.eq({ c.n, c.missed, c.resets }, { 0, 0, 1 })
		-- long offline: at most 3 misses, never negative
		local d = Cycle.read({ number = 4, n = 3, missed = 0, lastDayId = 10, countedDay = 10 })
		Cycle.advance(d, 400)
		T.eq({ d.n, d.missed, d.number }, { 0, 0, 4 })
		-- the clock going back changes nothing
		local e = Cycle.read({ number = 1, n = 2, missed = 1, lastDayId = 50, countedDay = 50 })
		Cycle.advance(e, 49)
		T.eq({ e.n, e.missed, e.lastDayId }, { 2, 1, 50 })
	end)

	T.test("cycle: the 7th day closes it; the next day starts a new one without misses", function()
		local Cycle = T.env().server("Daily.DailyCycle")
		local c = Cycle.read({ number = 1, n = 6, missed = 2, lastDayId = 9, countedDay = 9 })
		Cycle.advance(c, 10)
		local result = Cycle.count(c, 10)
		T.eq(result, { day = 7, completed = 1 })
		T.eq({ c.number, c.n, c.missed }, { 2, 0, 0 })
		Cycle.advance(c, 15) -- the new cycle has not started: no misses
		T.eq({ c.n, c.missed }, { 0, 0 })
		T.eq(Cycle.count(c, 15), { day = 1, completed = nil })
		-- a skipped day (no set) is not a miss
		local s = Cycle.read({ number = 1, n = 2, missed = 0, lastDayId = 20, countedDay = 19 })
		Cycle.advance(s, 21, { [20] = true })
		T.eq(s.missed, 0)
	end)

	---------------------------------------------------------------- service
	T.test("missions advance together from server facts; rewards are automatic and granted once", function()
		local g = game()
		local view = g.view()
		T.eq({ view.available, #view.missions, view.stage, view.required }, { true, 4, "Early", 3 })
		T.eq(g.section().dayId, 20776)
		local coins0 = g.Data.getCoins(g.player)
		local xp0 = g.Progression.getXp(g.player)
		g.hit(4, false)
		g.hit(6, true) -- reaches 10 damage AND is a final blow: two missions at once
		local reward = g.Daily.MissionReward.Early
		T.eq(g.Data.getCoins(g.player) - coins0, 2 * reward.coins)
		T.ok(g.Progression.getLevel(g.player) > 1 or g.Progression.getXp(g.player) - xp0 == 2 * reward.xp, "XP of both missions (130 crosses level 1)")
		-- more facts on done missions give nothing more
		g.hit(50, true)
		T.eq(g.Data.getCoins(g.player) - coins0, 2 * reward.coins, "a done mission is never paid again")
		local updates = g.env.sent("DailyUpdate", g.player)
		T.ok(#updates >= 2)
	end)

	T.test("3 of 4 count the day (bonus of day 1); the 4th only gives its own reward", function()
		local g = game()
		local reward, bonus = g.Daily.MissionReward.Early, g.Daily.DayBonus.Early
		local coins0 = g.Data.getCoins(g.player)
		g.hit(10, true) -- Hurt + Last
		g.defeat("Fire") -- Beat (3rd): the day counts
		T.eq(g.Data.getCoins(g.player) - coins0, 3 * reward.coins + bonus.coins)
		local cycle = g.view().cycle
		T.eq({ cycle.n, cycle.countedToday }, { 1, true })
		g.defeat("Water") -- 4th
		T.eq(g.Data.getCoins(g.player) - coins0, 4 * reward.coins + bonus.coins, "no second day bonus")
		T.eq(g.view().cycle.n, 1)
	end)

	T.test("cycle days 2/4/6 give a basic potion; day 7 gives the Reforge Crystal and starts a new cycle", function()
		local g = game()
		g.Data.update(g.player, "daily", function(daily)
			daily.cycle = { number = 1, n = 1, missed = 0, lastDayId = 20776, countedDay = 20775 }
		end)
		g.hit(10, true)
		g.defeat("Fire")
		T.eq(g.Data.getResource(g.player, "ExperienceBasic"), 1, "day 2 potion")
		-- jump to a later cycle day 7
		g.env.jumpClock(DAY)
		g.env.advance(2)
		g.Data.update(g.player, "daily", function(daily)
			daily.cycle.n = 6
			daily.cycle.countedDay = daily.dayId - 1
		end)
		local before = g.wallet()
		g.hit(10, true)
		g.defeat("Fire")
		local after = g.wallet()
		T.eq(after[2] - before[2], 1, "the cycle reward")
		T.eq(after[1] - before[1], 3 * g.Daily.MissionReward.Early.coins, "day 7: no coin bonus, only the missions")
		local cycle = g.view().cycle
		T.eq({ cycle.number, cycle.n, cycle.missed }, { 2, 0, 0 })
		T.ok(#g.env.sent("DailyUpdate", g.player) > 0)
	end)

	T.test("stable during the day: reconnecting, changing the loadout or another server never redraws", function()
		local g = game(T.env().shared("Config.Daily").DevPool)
		local first = g.section().missions
		T.eq(#first, 4)
		g.hit(1) -- some progress
		g.env.equip(g.player, 1, nil)
		T.eq(g.section().missions[1].id, first[1].id, "loadout change: same set")
		g.env.removePlayer(g.player)
		g.env.advance(5)
		local again = g.env.addPlayer(1)
		g.env.advance(1)
		local reloaded = g.Data.getSection(again, "daily").missions
		local ids, ids2 = {}, {}
		for index, mission in first do
			ids[index] = mission.id
			ids2[index] = reloaded[index].id
		end
		T.eq(ids2, ids, "reconnection: same set, same day")
		-- another server on another day boundary computes the same draw from the seed
		local Gen = g.env.server("Daily.DailyGenerator")
		T.eq(Gen.seed(1, 20776, g.Daily.Revision), Gen.seed(1, 20776, g.Daily.Revision))
	end)

	T.test("the day turns at Brasília midnight while online: misses processed, new set, Refresh pushed", function()
		local g = game()
		g.hit(10, true)
		g.defeat("Fire") -- day 20776 counted (n = 1)
		g.env.setTime(THU_19 + DAY - 2)
		g.env.advance(1)
		T.eq(g.section().dayId, 20776)
		g.env.setTime(THU_19 + DAY + 1)
		g.env.advance(2)
		T.eq(g.section().dayId, 20777)
		local refresh = 0
		for _, update in g.env.sent("DailyUpdate", g.player) do
			if update[1].kind == "Refresh" then
				refresh += 1
			end
		end
		T.eq(refresh, 1)
		T.eq(g.view().cycle.missed, 0, "the counted day is not a miss")
		-- skip two days offline-like, then the 3rd missed day restarts
		g.env.jumpClock(2 * DAY)
		g.env.advance(2)
		T.eq({ g.view().cycle.n, g.view().cycle.missed }, { 1, 2 })
		g.env.jumpClock(DAY)
		g.env.advance(2)
		T.eq({ g.view().cycle.n, g.view().cycle.missed }, { 0, 0 })
	end)

	T.test("too few doable missions: no set, the day is skipped and never a miss", function()
		local short = { Beat = fixedPool().Beat, Hurt = fixedPool().Hurt }
		local g = game(short)
		T.eq(g.view().available, false)
		T.eq(g.section().skipped, { 20776 })
		g.Data.update(g.player, "daily", function(daily)
			daily.cycle = { number = 1, n = 3, missed = 0, lastDayId = 20776, countedDay = 20775 }
		end)
		g.env.jumpClock(DAY)
		g.env.advance(2)
		T.eq(g.view().cycle.missed, 0)
	end)

	T.test("rewards are fixed: potions and blessings never multiply them", function()
		local g = game()
		g.env.server("Economy.GainModifiers").setSource(g.player, "Potion", "Coins", 1)
		g.env.server("Economy.GainModifiers").setSource(g.player, "Potion", "Xp", 1)
		local coins0, xp0 = g.Data.getCoins(g.player), g.Progression.getXp(g.player)
		g.hit(10, false)
		T.eq(g.Data.getCoins(g.player) - coins0, g.Daily.MissionReward.Early.coins)
		T.eq(g.Progression.getXp(g.player) - xp0, g.Daily.MissionReward.Early.xp)
	end)

	T.test("a session that is never saved has no daily missions", function()
		local env = T.env()
		env.world.config.isStudio = true
		env.buildWorld()
		env.dataStore().data.u_1 = { version = 4, currencies = { coins = 0 }, items = {} }
		env.dataStore().failing = true
		env.startServer()
		local player = env.addPlayer(1)
		env.advance(5)
		T.eq(env.invoke("GetDaily", player), { ok = false, reason = "NotPersistent" })
		T.eq(env.server("PlayerDataService").getSection(player, "daily"), {})
	end)

	---------------------------------------------------------------- administration (X-A)
	local function owned()
		local g = game(nil, function(env)
			env.server("Admin.AdminConfig").OwnerUserId = 1
		end)
		local config = g.env.server("Admin.AdminConfig")
		local Admin = g.env.server("AdminService")
		function g.admin(action: string, value: any, who: any?, confirm: any?)
			g.env.advance(config.ActionCooldown + 0.01)
			local result = g.env.invoke("AdminRequest", who or g.player, action, g.player.UserId, value, confirm)
			return { result.ok, result.reason }
		end
		function g.last(): any
			local history = Admin.getHistory()
			return history[#history]
		end
		return g
	end

	T.test("admin: complete mission pays once, counts the day once; retry probe pays nothing; owner only", function()
		local g = owned()
		local coins0 = g.Data.getCoins(g.player)
		T.eq(g.admin("CompleteDailyMission", 1), { true })
		T.eq(g.Data.getCoins(g.player) - coins0, g.Daily.MissionReward.Early.coins)
		T.eq(g.admin("CompleteDailyMission", 1), { false, "AlreadyDone" })
		T.eq(g.admin("CompleteDailyMission", 5), { false, "InvalidValue" })
		g.admin("CompleteDailyMission", 2)
		g.admin("CompleteDailyMission", 3)
		local counted = g.Data.getCoins(g.player)
		T.eq(counted - coins0, 3 * g.Daily.MissionReward.Early.coins + g.Daily.DayBonus.Early.coins)
		T.eq(g.view().cycle.n, 1)
		T.eq(g.admin("RetryDailyRewards"), { true })
		T.ok(string.find(g.last().after, "paid 0 counted false", 1, true) ~= nil, g.last().after)
		T.eq(g.Data.getCoins(g.player), counted, "nothing paid twice")
		T.eq(g.view().cycle.n, 1, "the day is never counted twice")
		local stranger = g.env.addPlayer(2)
		g.env.advance(1)
		T.eq(g.admin("CompleteDailyMission", 4, stranger), { false, "Unauthorized" })
		T.eq(g.admin("DailySandboxStart", nil, stranger), { false, "Unauthorized" })
	end)

	T.test("admin sandbox: injected clock rolls days, misses and resets; real profile and calendar untouched", function()
		local g = owned()
		g.hit(1) -- some real progress
		local real, coins, today = g.section(), g.Data.getCoins(g.player), g.env.server("TimeService").dayId()
		T.eq(g.admin("DailySandboxAdvance", 1), { false, "NoSandbox" })
		T.eq(g.admin("DailySandboxStart"), { true })
		for index = 1, 3 do
			g.admin("DailySandboxComplete", index)
		end
		local early = g.Daily.MissionReward.Early
		local granted = 3 * early.coins + g.Daily.DayBonus.Early.coins
		T.ok(string.find(g.last().after, `would grant coins {granted} `, 1, true) ~= nil, g.last().after)
		g.admin("DailySandboxComplete", 1) -- again: the once-only flag refuses it
		T.ok(string.find(g.last().after, `coins {granted} `, 1, true) ~= nil and string.find(g.last().after, "refused 1", 1, true) ~= nil, g.last().after)
		g.admin("DailySandboxAdvance", 24) -- next day, nothing done
		T.ok(string.find(g.last().after, `day {today + 1} `, 1, true) ~= nil and string.find(g.last().after, "missed 0", 1, true) ~= nil, g.last().after)
		g.admin("DailySandboxAdvance", 72) -- 3 days later: 3 misses > MaxMissed
		T.ok(string.find(g.last().after, `day {today + 4} `, 1, true) ~= nil and string.find(g.last().after, "day 0/7 missed 0 resets 1", 1, true) ~= nil, g.last().after)
		T.eq(g.section(), real, "the saved daily state is untouched")
		T.eq(g.Data.getCoins(g.player), coins, "nothing granted")
		T.eq(g.env.server("TimeService").dayId(), today, "the real calendar never moves")
		T.eq(g.admin("DailySandboxEnd"), { true })
		T.eq(g.admin("DailySandboxEnd"), { false, "NoSandbox" })
	end)

	T.test("admin views: calendar ahead and economy are read only", function()
		local g = owned()
		local before = g.Data.getSnapshot(g.player)
		T.eq(g.admin("ShowCalendar", 24), { true })
		T.ok(string.find(g.last().after, "day 20777 weekday 5", 1, true) ~= nil, g.last().after)
		T.eq(g.admin("ShowCalendar", 721), { false, "InvalidValue" })
		g.Data.addResource(g.player, "WealthBasic", 2, "Admin")
		T.eq(g.admin("ShowEconomy"), { true })
		local line = g.last().after
		T.ok(string.find(line, "WealthBasic 2", 1, true) ~= nil and string.find(line, "Coins x1", 1, true) ~= nil and string.find(line, "boosts -", 1, true) ~= nil, line)
		T.eq(g.admin("ShowDaily"), { true })
		local after = g.Data.getSnapshot(g.player)
		after.resources.WealthBasic = nil
		T.eq(after, before, "views change nothing")
	end)

	T.test("admin economy: potion preview and confirmed end; shop preview at a future instant changes nothing", function()
		local g = owned()
		g.Data.addCoins(g.player, 1000)
		g.Data.addResource(g.player, "WealthAdvanced", 1, "Admin")
		g.env.advance(0.6)
		T.eq(g.env.invoke("UseConsumable", g.player, "WealthAdvanced").ok, true)
		T.eq(g.admin("PreviewPotions", 10), { true })
		T.ok(string.find(g.last().after, "Wealth t2 1", 1, true) ~= nil and string.find(g.last().after, "x1.25", 1, true) ~= nil, g.last().after)
		T.eq(g.admin("PreviewPotions", 30), { true })
		T.eq(g.last().after, "none active", "a 30 min dose is over after 30 online minutes")
		T.eq(g.Data.getSection(g.player, "boosts").Wealth.tier, 2, "the preview changes nothing")
		T.eq(g.admin("EndPotions"), { false, "NeedsConfirmation" })
		T.eq(g.admin("EndPotions", nil, nil, true), { true })
		T.eq(g.env.server("Economy.GainModifiers").multiplier(g.player, "Coins"), 1, "the bonus ends at once")
		T.eq(g.Data.getSection(g.player, "boosts").Wealth, nil)
		g.env.advance(0.35)
		T.eq(g.env.invoke("ShopAction", g.player, "Buy", "WealthAdvanced", 2).ok, true)
		local shop = g.Data.getSection(g.player, "shop")
		T.eq(g.admin("ShowShop", 180), { true })
		local entry = g.last()
		T.ok(string.find(entry.before, "WealthAdvanced 0/2", 1, true) ~= nil and string.find(entry.before, "traveling closed", 1, true) ~= nil, entry.before)
		T.ok(string.find(entry.after, "traveling open", 1, true) ~= nil and string.find(entry.after, "offers ", 1, true) ~= nil, entry.after)
		T.eq(g.admin("ShowShop", 1440), { true })
		T.ok(string.find(g.last().after, "WealthAdvanced 2/2", 1, true) ~= nil, "tomorrow the stock shows renewed")
		T.eq(g.Data.getSection(g.player, "shop"), shop, "previews change no stock")
		T.eq(g.Service.describe(g.player).ok, true)
	end)
end
