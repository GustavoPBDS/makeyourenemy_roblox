-- RewardService: coins formula, drop eligibility, pity, one grant per player per boss.
return function(T)
	-- Server with data loaded for one player. `boss(items)` makes the record
	-- RewardService needs (a defeated boss is only its config + who was paid).
	local function setup()
		local env = T.env()
		env.boot({ ai = false })
		local player = env.addPlayer(1)
		local Builder = env.server("BossBuilder")
		return {
			env = env,
			player = player,
			Reward = env.server("RewardService"),
			Inventory = env.server("InventoryService"),
			Data = env.server("PlayerDataService"),
			rules = env.server("RewardConfig"),
			Items = env.shared("Config.Items"),
			boss = function(items: { string })
				return { config = assert(Builder.buildConfig("HumanoidAgile", items)) }
			end,
		}
	end

	local function lastReward(s)
		local list = s.env.sent("Reward", s.player)
		return list[#list][1]
	end

	T.test("coins follow RewardConfig and are added to the player's total", function()
		local s = setup()
		s.env.random.force = 0.999 -- no drop
		local boss = s.boss({ "EmberCore", "TideOrb" })
		local coins = s.rules.Coins
		local expected = math.floor(coins.Base + boss.config.maxHealth * coins.PerHealth + 2 * coins.PerItemRarity.Common)
		s.Reward.grantBossDefeat(s.player, boss)
		local reward = lastReward(s)
		T.eq({ reward.coins, reward.totalCoins, reward.itemId }, { expected, expected, nil })
		T.eq(s.Data.getCoins(s.player), expected)

		s.Reward.grantBossDefeat(s.player, s.boss({ "EmberCore", "TideOrb" })) -- another boss
		T.eq(lastReward(s).totalCoins, expected * 2)
	end)

	T.test("one grant per player per boss, however many times it is requested", function()
		local s = setup()
		s.env.random.force = 0 -- every roll would drop
		local boss = s.boss({ "GlowShard" })
		for _ = 1, 5 do
			s.Reward.grantBossDefeat(s.player, boss)
		end
		T.eq(#s.env.sent("Reward", s.player), 1)
		T.eq(s.Data.getCoins(s.player), lastReward(s).coins)
		T.ok(#s.env.logs("REWARD_DUPLICATE_BLOCKED") >= 1, "the blocked attempts are logged")

		local other = s.env.addPlayer(2)
		s.Reward.grantBossDefeat(other, boss) -- a different player on the same boss is fine
		T.eq(#s.env.sent("Reward", other), 1)
	end)

	T.test("drops need the right elements and item count, and an owned item never drops again", function()
		local s = setup()
		s.env.random.force = 0 -- every eligible roll succeeds
		s.Reward.grantBossDefeat(s.player, s.boss({ "TideOrb" })) -- Water only: nothing can drop
		T.no(lastReward(s).itemId, "no candidate for a Water boss")

		s.Reward.grantBossDefeat(s.player, s.boss({ "EmberCore" })) -- MagmaHeart needs Fire AND 2 items
		T.no(lastReward(s).itemId, "one item is not enough for MagmaHeart")

		s.Reward.grantBossDefeat(s.player, s.boss({ "EmberCore", "TideOrb" }))
		T.eq(lastReward(s).itemId, "MagmaHeart")
		T.ok(s.Inventory.owns(s.player, "MagmaHeart"))

		s.Reward.grantBossDefeat(s.player, s.boss({ "EmberCore", "TideOrb" }))
		T.no(lastReward(s).itemId, "already owned")
	end)

	T.test("at most one item per defeat, lowest rarity first", function()
		local s = setup()
		s.env.random.force = 0
		-- Light + Fire + Wind with 3 items: ShadowFang, MagmaHeart and StormCrown are all eligible.
		local items = { "GlowShard", "EmberCore", "GaleFeather" }
		local order = {}
		for _ = 1, 4 do
			s.Reward.grantBossDefeat(s.player, s.boss(items))
			table.insert(order, lastReward(s).itemId or "none")
		end
		T.eq(order, { "ShadowFang", "MagmaHeart", "StormCrown", "none" })
	end)

	T.test("pity guarantees the drop after enough misses, then resets", function()
		local s = setup()
		s.env.random.force = 0.999 -- every roll misses
		local pity = s.rules.Pity[s.Items.ShadowFang.rarity]
		for attempt = 1, pity - 1 do
			s.Reward.grantBossDefeat(s.player, s.boss({ "GlowShard" }))
			T.no(lastReward(s).itemId, `attempt {attempt} must miss`)
		end
		T.eq(s.Data.getDropMisses(s.player, "ShadowFang"), pity - 1, "misses are counted")
		s.Reward.grantBossDefeat(s.player, s.boss({ "GlowShard" }))
		T.eq(lastReward(s).itemId, "ShadowFang", "guaranteed by pity")
		T.eq(s.Data.getDropMisses(s.player, "ShadowFang"), 0, "counter cleared")
	end)

	T.test("drop chance is used: a roll under the chance drops, a roll over it misses", function()
		local s = setup()
		local chance = s.rules.DropChance[s.Items.ShadowFang.rarity]
		s.env.random.queue = { chance + 0.01, chance - 0.01 }
		s.Reward.grantBossDefeat(s.player, s.boss({ "GlowShard" }))
		T.no(lastReward(s).itemId)
		s.Reward.grantBossDefeat(s.player, s.boss({ "GlowShard" }))
		T.eq(lastReward(s).itemId, "ShadowFang")
	end)

	T.test("no profile: nothing is paid, it is logged, and the player is not marked as paid", function()
		local s = setup()
		s.env.random.force = 0.999
		s.env.dataStore().latency = 20
		local late = s.env.addPlayer(2)
		local boss = s.boss({ "GlowShard" })
		s.Reward.grantBossDefeat(late, boss)
		T.eq(#s.env.sent("Reward", late), 0)
		T.eq(#s.env.logs("REWARD_SKIPPED_NO_DATA"), 1, "never a silent loss")
		s.env.advance(21)
		s.Reward.grantBossDefeat(late, boss)
		s.Reward.grantBossDefeat(late, boss)
		T.eq(#s.env.sent("Reward", late), 1, "paid once after the profile exists")
	end)

	T.test("a player who left gets nothing and nothing breaks", function()
		local s = setup()
		local boss = s.boss({ "GlowShard" })
		s.env.removePlayer(s.player)
		s.Reward.grantBossDefeat(s.player, boss)
		T.eq(#s.env.sent("Reward", s.player), 0)
	end)

	T.test("inventory: starter items are always owned; unknown and repeated items are refused", function()
		local s = setup()
		T.ok(s.Inventory.owns(s.player, "EmberCore"))
		T.no(s.Inventory.owns(s.player, "MagmaHeart"))
		T.eq(s.Inventory.addItem(s.player, "NoSuchItem"), false)
		T.eq(s.Inventory.addItem(s.player, "EmberCore"), false, "starter item is not stored")
		T.eq(s.Inventory.addItem(s.player, "MagmaHeart"), true)
		T.eq(s.Inventory.addItem(s.player, "MagmaHeart"), false, "no duplicates")
		local ids = s.Inventory.getItemIds(s.player)
		T.eq(#ids, #s.env.GameConfig.StarterItems + 1)
		T.ok(table.find(ids, "MagmaHeart"))
	end)
end
