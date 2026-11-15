-- The session lock across servers: two (or three) fake servers of the same game
-- sharing one DataStore and one clock, each running the real PlayerDataService.
-- Every profile here is invented; no real player data is ever used.
return function(T)
	local KEY = "u_1"

	-- One fake server attached to the shared cloud.
	local function server(cloud)
		local env = T.env({ cloud = cloud })
		env.buildWorld()
		env.startServer()
		return { env = env, Data = env.server("PlayerDataService"), store = env.dataStore(), settings = env.GameConfig.Data }
	end

	local function two()
		local cloud = T.cloud()
		local a, b = server(cloud), server(cloud)
		return a, b, a.store, a.settings, cloud
	end

	local function advance(a, seconds: number)
		a.env.advance(seconds) -- the clock is shared: both servers move
	end

	T.test("two servers load the same profile at once: exactly one gets it", function()
		local a, b, store, settings = two()
		store.latency = 1
		local onA, onB = a.env.addPlayer(1), b.env.addPlayer(1)
		advance(a, 3)
		T.ok(a.Data.isReady(onA) ~= b.Data.isReady(onB), "one loaded, the other is waiting")
		T.ok(a.Data.isReady(onA), "the first request won")

		advance(a, settings.LoadTimeout + 5)
		T.no(b.Data.isReady(onB))
		T.ok(string.find(b.env.kickMessage(onB) or "", "another server", 1, true), "the loser is removed with a clear message")
		T.ok(a.Data.isReady(onA), "the owner is undisturbed")
		T.eq(#a.env.logs("DATA_LOCK_LOST"), 0)
	end)

	T.test("each load has its own session id, even on the same server", function()
		local cloud = T.cloud()
		local a = server(cloud)
		local player = a.env.addPlayer(1)
		local first = a.store.data[KEY].session.id
		a.env.removePlayer(player)
		local again = a.env.addPlayer(1)
		local second = a.store.data[KEY].session.id
		T.ok(first ~= second, "the lock identifies the load, not the server")
		T.ok(a.Data.isReady(again))
	end)

	T.test("quick server switch: the new server waits for the old save and sees everything", function()
		local a, b, store, settings = two()
		local onA = a.env.addPlayer(1)
		a.Data.addCoins(onA, 250)
		a.Data.unlockItem(onA, "MagmaHeart")
		store.latency = 4 -- the old server's last save is slow
		a.env.removePlayer(onA)
		local onB = b.env.addPlayer(1) -- arrives while that save is still in flight
		advance(a, 2)
		T.no(b.Data.isReady(onB), "never loads stale data")
		advance(a, settings.LockRetryDelay * 3 + 10)
		T.ok(b.Data.isReady(onB), "loads as soon as the old session releases")
		T.eq(b.Data.getCoins(onB), 250)
		T.eq(b.Data.hasItem(onB, "MagmaHeart"), true)
		T.no(b.env.kickMessage(onB))
	end)

	T.test("rejoining the same server during the previous save also waits for it (MYE-017)", function()
		local cloud = T.cloud()
		local a = server(cloud)
		local player = a.env.addPlayer(1)
		a.Data.addCoins(player, 80)
		a.store.latency = 4
		a.env.removePlayer(player)
		local again = a.env.addPlayer(1)
		advance(a, a.settings.LockRetryDelay * 3 + 10)
		T.eq(a.Data.getCoins(again), 80, "the new session starts from what the old one saved")
	end)

	T.test("an active lock is never taken, however long the other player stays online", function()
		local a, b, _, settings = two()
		local onA = a.env.addPlayer(1)
		advance(a, settings.LockExpiry * 3) -- far longer than the expiry, renewed all along
		local onB = b.env.addPlayer(1)
		advance(a, settings.LoadTimeout + 5)
		T.no(b.Data.isReady(onB))
		T.ok(b.env.kickMessage(onB))
		T.ok(a.Data.isReady(onA))
		a.Data.addCoins(onA, 1)
		T.eq(a.Data.flush(onA), true, "the owner keeps saving")
	end)

	T.test("an abandoned lock (crashed server) is recovered only after LockExpiry", function()
		local a, b, store, settings = two()
		local onA = a.env.addPlayer(1)
		a.Data.addCoins(onA, 40)
		T.eq(a.Data.flush(onA), true)
		store.data[KEY].session.id = "session-of-a-server-that-crashed" -- nobody will ever renew or release it
		a.env.removePlayer(onA) -- (server A's own save now finds a foreign lock and stops)

		local early = b.env.addPlayer(1)
		advance(a, settings.LoadTimeout + 5)
		T.ok(b.env.kickMessage(early), "inside the expiry the lock is respected")
		T.eq(store.data[KEY].session.id, "session-of-a-server-that-crashed")

		advance(a, settings.LockExpiry)
		local late = b.env.addPlayer(1)
		advance(a, 2)
		T.ok(b.Data.isReady(late), "after the expiry the profile is recovered")
		T.eq(b.Data.getCoins(late), 40, "with the last data that was confirmed")
		T.eq(#b.env.logs("DATA_LOCK_TAKEN_OVER"), 1, "and the takeover is logged")
	end)

	T.test("an old session that lost its lock can never overwrite the new one", function()
		local a, b, store, settings = two()
		local onA = a.env.addPlayer(1)
		a.Data.addCoins(onA, 100)
		T.eq(a.Data.flush(onA), true)

		-- Server A cannot reach the DataStore for longer than the expiry: it stops renewing.
		a.env.world.config.dataOutage = true
		a.Data.addCoins(onA, 9999) -- progress server A will not manage to save
		advance(a, settings.LockExpiry + settings.AutosaveInterval)
		T.ok(a.Data.isReady(onA), "A still believes it owns the profile")

		local onB = b.env.addPlayer(1)
		T.ok(b.Data.isReady(onB), "B recovered the expired lock")
		b.Data.addCoins(onB, 5)
		T.eq(b.Data.flush(onB), true)
		T.eq(store.data[KEY].currencies.coins, 105)
		T.ok(a.Data.isReady(onA), "A has not noticed yet")

		-- A's connection comes back and it tries to save its stale copy.
		a.env.world.onKick = nil -- a real Kick is not instant: the session must refuse changes by itself
		a.env.world.config.dataOutage = false
		advance(a, settings.MaxRetryDelay * 2 + settings.AutosaveInterval)
		T.eq(store.data[KEY].currencies.coins, 105, "the stale session wrote nothing")
		T.eq(#a.env.logs("DATA_LOCK_LOST"), 1)
		T.no(a.Data.isReady(onA), "the old session is closed")
		T.eq(a.Data.addCoins(onA, 1), nil, "and accepts no more changes")
		T.ok(string.find(a.env.kickMessage(onA) or "", "another server", 1, true))

		-- Leaving does not write either, and B is still the owner.
		local calls = store.calls.UpdateAsync
		a.env.removePlayer(onA)
		advance(a, 30)
		T.ok(store.calls.UpdateAsync - calls <= 1, "the closed session does not keep asking the DataStore") -- (B's own autosave may fall here)
		T.eq(store.data[KEY].currencies.coins, 105)
		b.Data.addCoins(onB, 1)
		T.eq(b.Data.flush(onB), true)
		T.eq(store.data[KEY].currencies.coins, 106)
	end)

	T.test("a load whose request failed after writing the lock still ends up owning it", function()
		local cloud = T.cloud()
		local a = server(cloud)
		a.store.data[KEY] = nil
		a.store.ghostFailures = 1 -- the lock is written, but the server is told the request failed
		local player = a.env.addPlayer(1)
		a.env.advance(10)
		T.ok(a.Data.isReady(player), "the retry recognises its own session id")
		a.Data.addCoins(player, 3)
		T.eq(a.Data.flush(player, 20), true)
	end)

	T.test("a load given up after an uncertain write frees the lock it may have left", function()
		local a, b, store, settings = two()
		store.ghostFailures = 1 -- lock written, error reported...
		local onA = a.env.addPlayer(1)
		a.env.removePlayer(onA) -- ...and the player leaves before the retry
		advance(a, settings.MaxRetryDelay * 2)
		T.no(store.data[KEY].session, "no orphan lock is left behind")
		local onB = b.env.addPlayer(1)
		T.ok(b.Data.isReady(onB), "the next server loads at once instead of waiting for the expiry")
	end)

	T.test("a load that times out after an uncertain write does not leave an orphan lock", function()
		local a, b, store, settings = two()
		store.ghostFailures = 1 -- the lock is written, the server is told the request failed...
		local onA = a.env.addPlayer(1)
		a.env.world.config.dataOutage = true -- ...and it can never ask again
		advance(a, settings.LoadTimeout + 0.5)
		T.ok(a.env.kickMessage(onA), "the load gave up")
		T.ok(store.data[KEY].session, "the lock it could not confirm is in the store")
		a.env.world.config.dataOutage = false
		advance(a, settings.MaxRetryDelay)
		T.no(store.data[KEY].session, "released in the background once the DataStore answers")
		local onB = b.env.addPlayer(1)
		T.ok(b.Data.isReady(onB))
	end)

	T.test("rewards are individual and applied once, even when the player changes server", function()
		local a, b, store = two()
		local onA = a.env.addPlayer(1)
		local Reward = a.env.server("RewardService")
		local boss = { config = assert(a.env.server("BossBuilder").buildConfig("HumanoidAgile", { "GlowShard" })) }
		a.env.random.force = 0 -- the drop succeeds
		Reward.grantBossDefeat(onA, boss)
		Reward.grantBossDefeat(onA, boss)
		local coins = a.Data.getCoins(onA)
		T.ok(coins > 0)
		a.env.removePlayer(onA)

		local onB = b.env.addPlayer(1)
		T.eq(b.Data.getCoins(onB), coins, "one reward, carried to the next server")
		T.eq(b.Data.hasItem(onB, "ShadowFang"), true)
		T.eq(store.data[KEY].items, { ShadowFang = true })
	end)

	T.test("three servers, one profile hopping between them for an hour: nothing lost, nothing doubled", function()
		local cloud = T.cloud()
		local servers = { server(cloud), server(cloud), server(cloud) }
		local store = servers[1].store
		local seed = 42
		local function random(n: number): number
			seed = (seed * 48271) % 2147483647
			return seed % n + 1
		end
		local expected, current, player = 0, nil, nil
		for step = 1, 120 do
			if current and random(3) == 1 then
				store.latency = random(3) - 1
				current.env.removePlayer(player)
				current, player = nil, nil
			end
			if not current then
				current = servers[random(#servers)]
				player = current.env.addPlayer(1)
				current.env.advance(40) -- waits out the previous server's slow save if needed
				T.ok(current.Data.isReady(player), `step {step}: could not load`)
				T.eq(current.Data.getCoins(player), expected, `step {step}: balance after the switch`)
			end
			local amount = random(50)
			if random(4) == 1 and expected >= amount then
				T.eq(current.Data.spendCoins(player, amount), true)
				expected -= amount
			else
				current.Data.addCoins(player, amount)
				expected += amount
			end
			current.env.advance(random(30))
			T.eq(#current.env.takeErrors(), 0, `step {step}`)
		end
		current.env.removePlayer(player)
		current.env.advance(60)
		T.eq(store.data[KEY].currencies.coins, expected)
		T.no(store.data[KEY].session)
		for _, each in servers do
			T.eq(#each.env.logs("DATA_LOCK_LOST"), 0)
			T.eq(#each.env.logs("DATA_SAVE_FAILED"), 0)
		end
	end)
end
