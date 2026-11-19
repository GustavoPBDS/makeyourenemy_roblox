-- Merchants (Phase 3, contract sections 5.4 and 6): prices and stocks from the
-- config, atomic purchases, daily stock, the traveling merchant's window,
-- offers, spot and distance, and the ShopAction handler under hostile input.
return function(T)
	local THU_19 = 1795057200 -- 2026-11-19 00h Brasília: start of a merchant slot
	local HOUR, DAY = 3600, 86400
	local Vector3 = T.Vector3

	local function game(at: number?, options: { cloud: any }?)
		local env = T.env(options)
		env.setTime(at or THU_19 + HOUR)
		env.boot({ ai = false })
		local player = env.addPlayer(1)
		env.advance(1)
		local g = {
			env = env,
			player = player,
			Shop = env.shared("Config.Shop"),
			Service = env.server("Economy.ShopService"),
			Data = env.server("PlayerDataService"),
		}
		function g.call(...)
			g.env.advance(0.35) -- past ShopCooldown
			return g.env.invoke("ShopAction", g.player, ...)
		end
		function g.buy(offerId: any, quantity: any)
			return g.call("Buy", offerId, quantity)
		end
		function g.coins()
			return g.Data.getCoins(g.player)
		end
		function g.count(resourceId: string)
			return g.Data.getResource(g.player, resourceId)
		end
		function g.npc(name: string)
			local runtime = g.env.game.Workspace:FindFirstChild("Runtime")
			return runtime and runtime:FindFirstChild(name)
		end
		function g.goTo(name: string)
			g.env.place(g.player, g.npc(name).Position + Vector3.new(3, 0, 0))
		end
		return g
	end

	local function find(list: { any }, id: string): any
		for _, entry in list do
			if entry.id == id then
				return entry
			end
		end
		return nil
	end

	---------------------------------------------------------------- config
	T.test("config: contract prices, stocks and offers (ids are Config/Resources potions)", function()
		local env = T.env()
		local Shop = env.shared("Config.Shop")
		local Resources = env.shared("Config.Resources")
		T.eq(Shop.Prices, {
			Experience = { 10, 110, 710 },
			Wealth = { 10, 110, 710 },
			Fortune = { 5, 70, 350 },
			Mastery = { 10, 90, 490 },
		})
		T.eq(Shop.DailyLimit, { [2] = 2 }, "basic unlimited, advanced 2 per type per day")
		T.eq({ Shop.Traveling.Offers, Shop.Traveling.PerOffer }, { 3, 1 })
		T.eq(#Shop.Traveling.Pool, 4)
		local permanent, traveling = 0, 0
		for id, offer in Shop.Offers do
			T.ok(Resources.Definitions[offer.resourceId] ~= nil, `{id} sells a real resource`)
			T.eq(offer.price, Shop.Prices[offer.type][offer.tier])
			if offer.merchant == "Permanent" then
				permanent += 1
				T.ok(offer.tier <= 2)
			else
				traveling += 1
				T.eq(offer.tier, 3)
			end
		end
		T.eq({ permanent, traveling }, { 8, 4 })
	end)

	T.test("traveling offers: three distinct, deterministic per slot, the same on another server", function()
		local a = T.env().server("Economy.ShopService")
		local b = T.env().server("Economy.ShopService")
		local seen = {}
		for slot = 124656, 124656 + 30 do
			local offers = a.travelingOffers(slot)
			T.eq(#offers, 3)
			T.eq(b.travelingOffers(slot), offers, "another server, same offers")
			T.ok(offers[1] ~= offers[2] and offers[2] ~= offers[3])
			seen[table.concat(offers, ",")] = true
			T.eq(a.spotIndex(slot, 3), b.spotIndex(slot, 3))
		end
		local kinds = 0
		for _ in seen do
			kinds += 1
		end
		T.ok(kinds >= 3, "the offers rotate between slots")
		T.eq(a.spotIndex(1, 0), nil)
	end)

	---------------------------------------------------------------- permanent
	T.test("Get: offers, prices and stock from the server; traveling closed outside its window", function()
		local g = game()
		local view = g.call("Get")
		T.eq(view.ok, true)
		T.eq(view.persistent, true)
		T.eq(#view.permanent, 8)
		local basic = find(view.permanent, "WealthBasic")
		T.eq({ basic.price, basic.limit, basic.left }, { 10, nil, nil })
		local advanced = find(view.permanent, "FortuneAdvanced")
		T.eq({ advanced.price, advanced.limit, advanced.left }, { 70, 2, 2 })
		T.eq(view.traveling.active, false)
		T.eq(view.traveling.offers, nil)
		T.eq(view.traveling.nextOpensAt, THU_19 + 4 * HOUR)
		T.eq(view.daily.endsAt, THU_19 + DAY)
		T.ok(g.npc("PermanentMerchant") ~= nil, "provisional permanent merchant placed")
		T.eq(g.npc("TravelingMerchant"), nil)
	end)

	T.test("basic potions: unlimited, priced by the config, granted and paid together", function()
		local g = game()
		g.Data.addCoins(g.player, 1000)
		local answer = g.buy("ExperienceBasic", 10)
		T.eq(answer.ok, true)
		T.eq(answer.granted, { resourceId = "ExperienceBasic", amount = 10 })
		T.eq(answer.coins, 900)
		T.eq(g.count("ExperienceBasic"), 10)
		T.eq(g.buy("ExperienceBasic", 10).ok, true, "no stock limit")
		T.eq({ g.coins(), g.count("ExperienceBasic") }, { 800, 20 })
		T.eq(g.player:GetAttribute("Resource_ExperienceBasic"), 20, "inventory mirror follows")
	end)

	T.test("insufficient balance: refused, nothing paid, nothing granted, no stock used", function()
		local g = game()
		g.Data.addCoins(g.player, 100)
		T.eq(g.buy("WealthAdvanced").reason, "InsufficientCoins")
		T.eq(g.buy("FortuneBasic", 10).ok, true, "50 coins")
		T.eq(g.buy("FortuneBasic", 10).ok, true, "exactly enough")
		T.eq(g.coins(), 0)
		T.eq(g.buy("FortuneBasic").reason, "InsufficientCoins")
		T.eq(g.count("FortuneBasic"), 20)
	end)

	T.test("advanced potions: 2 per type per day; another type is separate; the next day renews", function()
		local g = game()
		g.Data.addCoins(g.player, 10000)
		T.eq(g.buy("MasteryAdvanced", 3).reason, "SoldOut", "never more than the stock in one request")
		T.eq(g.buy("MasteryAdvanced").ok, true)
		T.eq(g.buy("MasteryAdvanced").ok, true)
		local coins = g.coins()
		T.eq(g.buy("MasteryAdvanced").reason, "SoldOut")
		T.eq(g.coins(), coins, "a refused purchase costs nothing")
		T.eq(g.buy("ExperienceAdvanced", 2).ok, true, "per type")
		T.eq(find(g.call("Get").permanent, "MasteryAdvanced").left, 0)
		g.env.jumpClock(DAY)
		g.env.advance(1)
		T.eq(find(g.call("Get").permanent, "MasteryAdvanced").left, 2)
		T.eq(g.buy("MasteryAdvanced", 2).ok, true)
		T.eq(g.count("MasteryAdvanced"), 4)
	end)

	T.test("reconnecting or changing servers never renews the daily stock", function()
		local cloud = T.cloud()
		local g = game(nil, { cloud = cloud })
		g.Data.addCoins(g.player, 1000)
		T.eq(g.buy("WealthAdvanced", 2).ok, true)
		g.env.removePlayer(g.player)
		g.env.advance(10)
		-- another server of the same game
		local other = T.env({ cloud = cloud })
		other.boot({ ai = false })
		local again = other.addPlayer(1)
		other.advance(1)
		other.advance(0.5)
		local answer = other.invoke("ShopAction", again, "Buy", "WealthAdvanced", 1)
		T.eq(answer.reason, "SoldOut")
		T.eq(other.server("PlayerDataService").getResource(again, "WealthAdvanced"), 2)
	end)

	T.test("a clock behind the saved day keeps the saved stock", function()
		local g = game()
		g.Data.addCoins(g.player, 1000)
		g.env.jumpClock(DAY)
		T.eq(g.buy("FortuneAdvanced", 2).ok, true)
		g.env.jumpClock(-DAY)
		T.eq(g.buy("FortuneAdvanced").reason, "SoldOut")
		T.eq(g.buy("FortuneBasic").ok, true, "unlimited offers still work")
	end)

	T.test("hostile requests: refused with a reason, nothing changes; rate limit", function()
		local g = game()
		g.Data.addCoins(g.player, 1000)
		local before = g.Data.getSnapshot(g.player)
		for _, action in { nil, 1, "buy", "Sell", {}, string.rep("x", 999) } do
			T.eq(g.call(action, "WealthBasic", 1).reason, "InvalidAction")
		end
		for _, offerId in { nil, 7, {}, "ReforgeCrystal", "WealthBasic ", string.rep("W", 65), "Wealth" } do
			T.eq(g.buy(offerId, 1).reason, "UnknownOffer")
		end
		for _, quantity in { 0, -1, 1.5, 0 / 0, math.huge, -math.huge, 11, "2", {}, true } do
			T.eq(g.buy("WealthBasic", quantity).reason, "InvalidQuantity")
		end
		T.eq(g.Data.getSnapshot(g.player).currencies, before.currencies)
		T.eq(g.Data.getSnapshot(g.player).resources, before.resources)
		g.env.advance(0.35)
		T.eq(g.env.invoke("ShopAction", g.player, "Buy", "WealthBasic", 1).ok, true)
		T.eq(g.env.invoke("ShopAction", g.player, "Buy", "WealthBasic", 1).reason, "TooFast", "a double click in the same frame")
		T.eq(g.count("WealthBasic"), 1, "delivered once")
	end)

	T.test("a session that is never saved: Get shows it, Buy is refused", function()
		local env = T.env()
		env.world.config.isStudio = true
		env.setTime(THU_19 + HOUR)
		env.buildWorld()
		env.dataStore().failing = true
		env.startServer()
		local player = env.addPlayer(1)
		env.advance(5)
		local Data = env.server("PlayerDataService")
		Data.addCoins(player, 100)
		local view = env.invoke("ShopAction", player, "Get")
		T.eq({ view.ok, view.persistent }, { true, false })
		env.advance(0.5)
		T.eq(env.invoke("ShopAction", player, "Buy", "WealthBasic", 1).reason, "NotPersistent")
		T.eq(Data.getCoins(player), 100)
	end)

	---------------------------------------------------------------- traveling
	T.test("traveling merchant: opens on the slot for 30 min, notice without the place, then closes", function()
		local g = game(THU_19 + 4 * HOUR - 5)
		g.env.clearSent()
		g.env.advance(6)
		local opened = g.env.sent("EconomyEvent", nil)
		T.eq(#opened, 1)
		T.eq(opened[1][1], { kind = "MerchantOpened", closesAt = THU_19 + 4 * HOUR + 1800 })
		local npc = g.npc("TravelingMerchant")
		T.ok(npc ~= nil, "standing on a spot")
		local view = g.call("Get")
		T.eq(view.traveling.active, true)
		T.eq(#view.traveling.offers, 3)
		T.eq(view.traveling.closesAt, THU_19 + 4 * HOUR + 1800)
		local slot = g.Service.travelingOffers(124657)
		for index, offer in view.traveling.offers do
			T.eq(offer.id, slot[index])
			T.eq({ offer.limit, offer.left }, { 1, 1 })
		end
		g.env.clearSent()
		g.env.advance(1800)
		local closed = g.env.sent("EconomyEvent", nil)
		T.eq(#closed, 1)
		T.eq(closed[1][1], { kind = "MerchantClosed", opensAt = THU_19 + 8 * HOUR })
		T.eq(g.npc("TravelingMerchant"), nil)
		T.eq(g.call("Get").traveling.active, false)
	end)

	T.test("traveling purchase: only near it, only its offers, one unit each, until it closes", function()
		local g = game(THU_19 + 4 * HOUR + 1)
		g.env.advance(1)
		g.Data.addCoins(g.player, 5000)
		local offers = g.Service.travelingOffers(124657)
		local missing
		for _, id in g.Shop.Traveling.Pool do
			if not table.find(offers, id) then
				missing = id
			end
		end
		T.eq(g.buy(offers[1]).reason, "TooFar", "from the HUB spawn far away")
		g.goTo("TravelingMerchant")
		T.eq(g.buy(missing).reason, "NotOffered")
		T.eq(g.buy(offers[1], 2).reason, "SoldOut", "one unit per offer")
		local coins = g.coins()
		local answer = g.buy(offers[1])
		T.eq(answer.ok, true)
		T.eq(answer.coins, coins - g.Shop.Offers[offers[1]].price)
		T.eq(g.count(offers[1]), 1)
		T.eq(g.buy(offers[1]).reason, "SoldOut")
		T.eq(g.buy(offers[2]).ok, true, "another offer of the same window")
		g.env.advance(1800)
		T.eq(g.buy(offers[3]).reason, "Closed")
	end)

	T.test("a new slot brings fresh stock; changing servers in the same slot renews nothing", function()
		local cloud = T.cloud()
		local g = game(THU_19 + 4 * HOUR + 1, { cloud = cloud })
		g.env.advance(1)
		g.Data.addCoins(g.player, 5000)
		local first = g.Service.travelingOffers(124657)[1]
		g.goTo("TravelingMerchant")
		T.eq(g.buy(first).ok, true)
		g.env.removePlayer(g.player)
		g.env.advance(5)
		local other = T.env({ cloud = cloud })
		other.boot({ ai = false })
		local again = other.addPlayer(1)
		other.advance(2)
		local npc = other.game.Workspace.Runtime:FindFirstChild("TravelingMerchant")
		T.ok(npc ~= nil)
		T.eq(npc.Position, g.npc("TravelingMerchant").Position, "the same spot on every server")
		other.place(again, npc.Position + Vector3.new(2, 0, 0))
		other.advance(0.5)
		T.eq(other.invoke("ShopAction", again, "Buy", first, 1).reason, "SoldOut")
		-- the next window (4 h later)
		other.jumpClock(4 * HOUR)
		other.advance(2)
		local nextOffers = other.server("Economy.ShopService").travelingOffers(124658)
		local npc2 = other.game.Workspace.Runtime:FindFirstChild("TravelingMerchant")
		other.place(again, npc2.Position + Vector3.new(2, 0, 0))
		other.advance(0.5)
		T.eq(other.invoke("ShopAction", again, "Buy", nextOffers[1], 1).ok, true, "fresh stock in a new slot")
		local section = other.server("PlayerDataService").getSection(again, "shop")
		T.eq(section.slotId, 124658)
		T.eq(section.traveling, { [nextOffers[1]] = 1 }, "the old slot's records are gone")
	end)

	---------------------------------------------------------------- boundaries and saving (integration review)
	T.test("purchases across the Brasília midnight: the old day's stock stays spent, the new day starts fresh", function()
		local g = game(THU_19 + DAY - 3) -- 23:59:57
		g.Data.addCoins(g.player, 1000)
		T.eq(g.buy("WealthAdvanced", 2).ok, true)
		T.eq(g.buy("WealthAdvanced").reason, "SoldOut")
		g.env.jumpClock(3) -- crosses midnight
		local coins = g.coins()
		local after = g.buy("WealthAdvanced")
		T.eq(after.ok, true, "a new day renews the advanced stock")
		T.eq(after.offer.bought, 1)
		T.eq(coins - g.coins(), g.Shop.Prices.Wealth[2])
		T.eq(g.count("WealthAdvanced"), 3)
	end)

	T.test("a purchase and a potion used while a save is in flight are kept by the next save", function()
		local g = game()
		g.Data.addCoins(g.player, 1000)
		local store = g.env.dataStore()
		store.latency = 2
		g.Data.requestSave(g.player)
		g.env.advance(0.5) -- the save is running
		T.eq(g.buy("FortuneBasic", 2).ok, true)
		g.env.advance(0.6)
		T.eq(g.env.invoke("UseConsumable", g.player, "FortuneBasic").ok, true)
		store.latency = 0
		T.eq(g.Data.flush(g.player, 10), true)
		local saved = store.data.u_1
		T.eq(saved.resources.FortuneBasic, 1, "bought 2, used 1")
		T.eq(saved.currencies.coins, g.coins())
		T.eq(saved.boosts.Fortune.tier, 1)
		T.ok(saved.boosts.Fortune.remaining <= 1800 and saved.boosts.Fortune.remaining > 1790)
	end)
end
