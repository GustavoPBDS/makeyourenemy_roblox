-- PlayerDataService on one server, against the fake DataStore: document format,
-- V1 -> V2 migration, load failures, the central API, hybrid saving, shutdown.
-- Two servers and the session lock: SessionLock.spec.luau.
-- Every profile here is invented; no real player data is ever used.
return function(T)
	local KEY = "u_1"

	-- `prepare(store, env)` runs before the server starts (seed data, inject failures).
	local function setup(prepare: ((store: any, env: any) -> ())?, options: any?)
		local env = T.env(options)
		env.buildWorld()
		local store = env.dataStore()
		if prepare then
			prepare(store, env)
		end
		env.startServer()
		return {
			env = env,
			store = store,
			Data = env.server("PlayerDataService"),
			Inventory = env.server("InventoryService"),
			settings = env.GameConfig.Data,
		}
	end

	local function v1(coins: any, items: { string }?, extra: { [string]: any }?)
		local value = { version = 1, coins = coins, items = items or {}, dropMisses = {}, updatedAt = 1 }
		for key, item in extra or {} do
			value[key] = item
		end
		return value
	end

	local function v2(coins: number, items: { [string]: boolean }?)
		return {
			version = 2,
			currencies = { coins = coins },
			items = items or {},
			dropMisses = {},
			progression = {},
			abilities = {},
			relics = {},
			mastery = {},
			awakening = {},
			receipts = {},
			meta = { updatedAt = 1 },
		}
	end

	local function copy(value: any): any
		if type(value) ~= "table" then
			return value
		end
		local result = {}
		for key, item in value do
			result[key] = copy(item)
		end
		return result
	end

	---------------------------------------------------------------- format and round trip
	T.test("a new player gets an empty V2 document, locked while playing and released on leave", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		local inventory = s.env.invoke("GetInventory", player)
		T.eq(inventory.coins, 0)
		T.eq(inventory.saved, true)
		T.eq(inventory.itemIds, s.env.GameConfig.StarterItems)

		local stored = s.store.data[KEY]
		T.eq(stored.version, 2)
		for _, section in { "currencies", "items", "dropMisses", "progression", "abilities", "relics", "mastery", "awakening", "receipts", "meta" } do
			T.eq(type(stored[section]), "table", "section " .. section)
		end
		T.eq(type(stored.session.id), "string", "locked while the player is here")
		T.eq(s.store.userIds[KEY], { 1 }, "the key is tagged with its owner")

		s.Data.addCoins(player, 50)
		s.Inventory.addItem(player, "MagmaHeart")
		s.Data.setDropMisses(player, "StormCrown", 4)
		s.env.removePlayer(player)
		stored = s.store.data[KEY]
		T.no(stored.session, "lock released with the last save")
		T.eq(stored.currencies.coins, 50)
		T.eq(stored.items, { MagmaHeart = true })
		T.eq(stored.dropMisses, { StormCrown = 4 })

		local again = s.env.addPlayer(1)
		inventory = s.env.invoke("GetInventory", again)
		T.eq(inventory.coins, 50)
		T.ok(table.find(inventory.itemIds, "MagmaHeart"), "unlocked item is back")
		T.eq(s.Data.getDropMisses(again, "StormCrown"), 4)
	end)

	---------------------------------------------------------------- migration
	T.test("V1 data is migrated to V2 keeping coins, items, pity and unknown fields", function()
		local old = v1(1234, { "MagmaHeart", "ShadowFang" }, { dropMisses = { StormCrown = 7 }, somethingElse = { keep = "me" } })
		local s = setup(function(store)
			store.data[KEY] = old
		end)
		local player = s.env.addPlayer(1)
		T.eq(s.Data.getCoins(player), 1234)
		T.eq(s.Data.getItemIds(player), { "MagmaHeart", "ShadowFang" })
		T.eq(s.Data.getDropMisses(player, "StormCrown"), 7)
		T.eq(#s.env.logs("DATA_MIGRATED"), 1)

		local stored = s.store.data[KEY]
		T.eq(stored.version, 2, "migrated in the same write that took the lock")
		T.eq(stored.currencies.coins, 1234)
		T.eq(stored.items, { MagmaHeart = true, ShadowFang = true })
		T.eq(stored.somethingElse, { keep = "me" }, "unknown field preserved")
		T.no(stored.coins, "old top-level field moved, not duplicated")
		T.eq(stored.meta.migratedFrom, 1)

		s.env.removePlayer(player)
		local after = copy(s.store.data[KEY])
		local again = s.env.addPlayer(1) -- loading a migrated profile changes nothing but the lock
		s.env.removePlayer(again)
		local reloaded = copy(s.store.data[KEY])
		after.meta, reloaded.meta = nil, nil
		T.eq(reloaded, after, "migration is not applied twice")
		T.eq(#s.env.logs("DATA_MIGRATED"), 1)
	end)

	T.test("ProfileSchema.read is idempotent and pure enough to rerun", function()
		local env = T.env()
		local Schema = env.server("Data.ProfileSchema")
		local once = Schema.read(v1(10, { "A" }), 100)
		local twice = Schema.read(copy(once), 100)
		T.eq(twice, once, "reading a migrated document changes nothing")
		local fresh = Schema.read(nil, 100)
		T.eq(Schema.read(copy(fresh), 100), fresh)
		T.eq(Schema.checkStorable(fresh), true)
	end)

	T.test("bad leaf values are repaired and logged; nothing else is touched", function()
		local s = setup(function(store)
			local document = v2(-50, { Good = true })
			document.items.Weird = "yes"
			document.dropMisses = { Fine = 3, Broken = -1 }
			document.progression = { level = 12 } -- data of a future system: must survive untouched
			store.data[KEY] = document
		end)
		local player = s.env.addPlayer(1)
		T.eq(s.Data.getCoins(player), 0, "a negative balance becomes zero (MYE-006), not an unreadable profile")
		T.eq(s.Data.getItemIds(player), { "Good" })
		T.eq(s.Data.getDropMisses(player, "Broken"), 0)
		T.eq(s.Data.getDropMisses(player, "Fine"), 3)
		T.eq(s.Data.getSection(player, "progression"), { level = 12 })
		T.eq(#s.env.logs("DATA_REPAIRED"), 3, "each repair is logged")
		T.eq(s.env.invoke("GetInventory", player).saved, true)
	end)

	---------------------------------------------------------------- load failures
	T.test("public server: a load that keeps failing removes the player and writes nothing", function()
		local original = v2(999, { StormCrown = true })
		local s = setup(function(store)
			store.data[KEY] = copy(original)
			store.failing = true
		end)
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.LoadTimeout - 5)
		T.no(s.env.kickMessage(player), "still retrying inside LoadTimeout")
		T.no(s.Data.isReady(player))
		s.env.advance(10)
		T.ok(string.find(s.env.kickMessage(player), "couldn't load your data", 1, true), "clear message in English")
		T.eq(#s.env.logs("DATA_LOAD_FAILED"), 1)
		s.store.failing = false
		s.env.advance(s.settings.AutosaveInterval * 2)
		s.env.close()
		T.eq(s.store.data[KEY], original, "stored data untouched")
		T.eq(s.store.writes, 0)
	end)

	T.test("a temporary outage during the load is retried and the player gets in", function()
		local s = setup(function(store)
			store.data[KEY] = v2(77)
			store.failures = 3
		end)
		local player = s.env.addPlayer(1)
		s.env.advance(20)
		T.eq(s.Data.getCoins(player), 77)
		T.no(s.env.kickMessage(player))
	end)

	T.test("unreadable or newer data is never replaced by a default profile", function()
		local cases = {
			{ "not a table", "problem with your saved data" },
			{ { coins = 10, items = {} }, "problem with your saved data" }, -- no version
			{ v1("many", {}), "problem with your saved data" },
			{ v1(10, {}, { items = "oops" }), "problem with your saved data" },
			{ (function()
				local document = v2(10)
				document.currencies = 5
				return document
			end)(), "problem with your saved data" },
			{ (function()
				local document = v2(10)
				document.version = 99
				document.fromTheFuture = true
				return document
			end)(), "older version of the game" },
		}
		for index, case in cases do
			local s = setup(function(store)
				store.data[KEY] = copy(case[1])
			end)
			local player = s.env.addPlayer(1)
			s.env.advance(1)
			T.ok(string.find(s.env.kickMessage(player) or "", case[2], 1, true), `case {index}: message was {tostring(s.env.kickMessage(player))}`)
			T.no(s.Data.isReady(player), `case {index}`)
			s.env.advance(s.settings.AutosaveInterval)
			s.env.close()
			T.eq(s.store.data[KEY], case[1], `case {index}: stored value must be left exactly as it was`)
			T.eq(s.store.writes, 0, `case {index}`)
			T.eq(#s.env.logs("DATA_LOAD_FAILED"), 1, `case {index}: never silent`)
		end
	end)

	T.test("Studio only: a failed load continues as a session that is never saved", function()
		local env = T.env()
		env.world.config.isStudio = true
		env.buildWorld()
		local store = env.dataStore()
		store.data[KEY] = v2(999)
		store.failing = true
		env.startServer()
		local Data = env.server("PlayerDataService")
		local player = env.addPlayer(1)
		env.advance(5)
		local inventory = env.invoke("GetInventory", player)
		T.eq(inventory.saved, false, "the client is told progress will not be saved")
		T.eq(inventory.coins, 0)
		T.eq(#env.logs("DATA_SESSION_ONLY"), 1)

		store.failing = false -- the DataStore recovers, but this session stays unsaved
		Data.addCoins(player, 70)
		T.eq(Data.flush(player, 5), false, "nothing can be confirmed")
		env.advance(env.GameConfig.Data.AutosaveInterval * 2)
		env.removePlayer(player)
		env.close()
		T.eq(store.writes, 0)
		T.eq(store.data[KEY], v2(999))
	end)

	-- Studio without API access refuses every request with 403 before it reaches the
	-- data: such a session must not keep sending releases for a lock it never took.
	local function studioSessionOnly(failure: string)
		local env = T.env()
		env.world.config.isStudio = true
		env.buildWorld()
		local store = env.dataStore()
		store.data[KEY] = v2(999)
		store.failing = failure
		env.startServer()
		local player = env.addPlayer(1)
		env.advance(5)
		local Data = env.server("PlayerDataService")
		T.ok(Data.isReady(player))
		T.eq(Data.isPersistent(player), false)
		T.eq(#env.logs("DATA_SESSION_ONLY"), 1)
		Data.addCoins(player, 70)
		env.advance(env.GameConfig.Data.AutosaveInterval * 2)
		env.removePlayer(player)
		env.close()
		T.eq(store.writes, 0)
		T.eq(store.data[KEY], v2(999), "the stored profile is never touched")
		return store, env
	end

	T.test("Studio without API access (403): the session-only profile sends no request after the refused load", function()
		local store = studioSessionOnly("403: Cannot write to DataStore from studio if API access is not enabled.")
		T.eq(store.calls.UpdateAsync, 1, "only the refused acquire: no release, save or renewal")
	end)

	T.test("Studio with an uncertain failure: the lock the acquire may have written is still released in the background", function()
		local store, env = studioSessionOnly("502: API Services rejected request with error. HTTP 500 (Internal Server Error)")
		T.eq(store.calls.UpdateAsync, 1 + env.GameConfig.Data.Retries, "acquire, then the conditional releases")
	end)

	T.test("a player who leaves while loading leaves no profile and no lock", function()
		local s = setup(function(store)
			store.latency = 5
		end)
		local player = s.env.addPlayer(1)
		s.env.advance(1)
		T.no(s.Data.isReady(player), "still loading")
		s.env.removePlayer(player)
		s.env.advance(60)
		T.no(s.Data.isReady(player))
		T.no(s.store.data[KEY].session, "the lock taken by the abandoned load was given back")

		s.store.latency = 0
		local again = s.env.addPlayer(1)
		T.ok(s.Data.isReady(again), "nothing blocks the next session")
	end)

	---------------------------------------------------------------- central API
	T.test("amounts must be finite and positive; the balance never goes negative", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		for _, bad in { 0, -50, 0 / 0, math.huge, -math.huge, 0.4, "10", {}, true } do
			T.no(s.Data.addCoins(player, bad), `addCoins({tostring(bad)})`)
			T.eq(s.Data.spendCoins(player, bad), false, `spendCoins({tostring(bad)})`)
		end
		T.eq(s.Data.getCoins(player), 0)

		T.eq(s.Data.addCoins(player, 100.9), 100, "whole coins only")
		T.eq(s.Data.spendCoins(player, 101), false, "cannot spend more than the balance")
		T.eq(s.Data.spendCoins(player, 60), true)
		T.eq(s.Data.spendCoins(player, 60), false)
		T.eq(s.Data.getCoins(player), 40)

		s.Data.addCoins(player, 2 ^ 60)
		T.eq(s.Data.getCoins(player), 2 ^ 53, "capped at the largest exact whole number")
	end)

	T.test("concurrent spends in the same instant cannot overdraw", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 100)
		local accepted = 0
		for _ = 1, 10 do -- ten requests racing for the same balance
			s.env.scheduler.task.spawn(function()
				if s.Data.spendCoins(player, 30) then
					accepted += 1
				end
			end)
		end
		T.eq(accepted, 3)
		T.eq(s.Data.getCoins(player), 10)
	end)

	T.test("unlocks are idempotent and ids are validated", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		T.eq(s.Data.unlockItem(player, "MagmaHeart"), true)
		T.eq(s.Data.unlockItem(player, "MagmaHeart"), false, "second unlock changes nothing")
		for _, bad in { "", 5, {}, string.rep("x", 500) } do
			T.eq(s.Data.unlockItem(player, bad), false)
			T.eq(s.Data.setDropMisses(player, bad, 1), false)
		end
		T.eq(s.Data.setDropMisses(player, "StormCrown", 0 / 0), false)
		T.eq(s.Data.getItemIds(player), { "MagmaHeart" })
	end)

	T.test("getters return copies: other modules cannot change the profile behind the service", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 10)
		local snapshot = s.Data.getSnapshot(player)
		snapshot.currencies.coins = 1e9
		snapshot.items.Stolen = true
		s.Data.getSection(player, "progression").level = 100
		T.eq(s.Data.getCoins(player), 10)
		T.eq(s.Data.hasItem(player, "Stolen"), false)
		T.eq(s.Data.getSection(player, "progression"), {})
		T.no(s.Data.getData, "the raw table is no longer exposed")
	end)

	T.test("update(): reserved sections only, rolled back when the mutator fails or leaves unstorable data", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		T.eq(s.Data.update(player, "progression", function(section)
			section.example = { 1, 2, 3 }
		end), true)
		T.eq(s.Data.getSection(player, "progression"), { example = { 1, 2, 3 } })

		local ok, reason = s.Data.update(player, "progression", function(section)
			section.example = nil
			error("boom")
		end)
		T.eq({ ok, reason }, { false, "MutatorFailed" })
		ok, reason = s.Data.update(player, "progression", function(section)
			section.bad = 0 / 0
		end)
		T.eq({ ok, reason }, { false, "NotStorable" })
		ok, reason = s.Data.update(player, "currencies", function(section)
			section.coins = 1e9
		end)
		T.eq({ ok, reason }, { false, "UnknownSection" }, "coins only change through addCoins / spendCoins")
		T.eq(s.Data.getSection(player, "progression"), { example = { 1, 2, 3 } }, "failed updates left no trace")
		T.eq(s.Data.getCoins(player), 0)

		s.env.removePlayer(player)
		T.eq(s.store.data[KEY].progression, { example = { 1, 2, 3 } })
	end)

	---------------------------------------------------------------- hybrid saving
	T.test("autosave is the safety net: it saves changes and renews the lock even with nothing to save", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		local lockedAt = s.store.data[KEY].session.at
		s.Data.addCoins(player, 5) -- not important: waits for the autosave
		s.env.advance(s.settings.MinSaveInterval + s.settings.PrioritySaveDelay + 5)
		T.eq(s.store.data[KEY].currencies.coins, 0, "small changes do not trigger a save of their own")
		s.env.advance(s.settings.AutosaveInterval)
		T.eq(s.store.data[KEY].currencies.coins, 5)

		local writes = s.store.writes
		s.env.advance(s.settings.AutosaveInterval * 5)
		T.ok(s.store.writes >= writes + 4, "the lock keeps being renewed while the player is online")
		T.ok(s.store.data[KEY].session.at > lockedAt)
	end)

	T.test("a long session never lets its own lock expire", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.LockExpiry * 4) -- online for an hour, changing nothing
		local lock = s.store.data[KEY].session
		local age = (1_700_000_000 + math.floor(s.env.scheduler.now)) - lock.at
		T.ok(age <= s.settings.AutosaveInterval + 5, `lock last renewed {age} s ago`)
		T.ok(s.Data.isReady(player))
	end)

	T.test("important changes are saved soon, and close ones share a single save", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.MinSaveInterval + 1)
		local writes = s.store.writes
		s.Data.unlockItem(player, "MagmaHeart") -- important
		s.Data.addCoins(player, 9)
		s.env.advance(1)
		s.Data.unlockItem(player, "ShadowFang") -- inside the coalescing window
		T.eq(s.store.writes, writes, "not written in the same instant")
		s.env.advance(s.settings.PrioritySaveDelay + 1.5)
		T.eq(s.store.writes, writes + 1, "one save for the burst")
		T.eq(s.store.data[KEY].items, { MagmaHeart = true, ShadowFang = true })
		T.eq(s.store.data[KEY].currencies.coins, 9, "everything pending goes out together")

		-- A flood of important events is spaced by MinSaveInterval, and none is lost.
		writes = s.store.writes
		for index = 1, 40 do
			s.Data.unlockItem(player, "Item" .. index)
			s.env.advance(0.5)
		end
		s.env.advance(s.settings.MinSaveInterval + s.settings.PrioritySaveDelay + 2)
		local extra = s.store.writes - writes
		T.ok(extra <= math.ceil(20 / s.settings.MinSaveInterval) + 2, `{extra} saves for 20 s of events`)
		T.eq(s.store.data[KEY].items.Item40, true, "the last change is saved")
	end)

	T.test("requestSave lets any system ask for a priority save without touching the DataStore", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.MinSaveInterval + 1)
		s.Data.update(player, "relics", function(section)
			section.example = true
		end)
		s.env.advance(s.settings.PrioritySaveDelay + 2)
		T.no(s.store.data[KEY].relics.example, "an ordinary change waits for the autosave")
		s.Data.requestSave(player)
		s.env.advance(s.settings.PrioritySaveDelay + 2)
		T.eq(s.store.data[KEY].relics.example, true)
	end)

	T.test("changes made while a save is in flight are saved by the next one, never dropped", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.MinSaveInterval + 1)
		s.store.latency = 5
		s.Data.unlockItem(player, "First")
		s.env.advance(s.settings.PrioritySaveDelay + 2) -- request in flight, snapshot already taken
		s.Data.unlockItem(player, "Second")
		s.Data.addCoins(player, 12)
		s.env.advance(5)
		T.eq(s.store.data[KEY].items, { First = true }, "the first save carried its own snapshot")
		s.env.advance(s.settings.MinSaveInterval + 10)
		T.eq(s.store.data[KEY].items, { First = true, Second = true })
		T.eq(s.store.data[KEY].currencies.coins, 12)

		s.Data.addCoins(player, 3)
		s.env.removePlayer(player) -- leaves right after a change
		s.env.advance(20)
		T.eq(s.store.data[KEY].currencies.coins, 15)
	end)

	T.test("saves of one profile never overlap: the last save waits for the one in flight", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.MinSaveInterval + 1)
		s.Data.unlockItem(player, "First")
		s.store.latency = 10 -- a slow request...
		s.env.advance(s.settings.PrioritySaveDelay + 2) -- ...now in flight
		s.store.latency = 1 -- later requests are fast and would overtake it
		s.Data.unlockItem(player, "Second")
		s.env.removePlayer(player)
		s.env.advance(30)
		T.eq(s.store.data[KEY].items, { First = true, Second = true })
		T.no(s.store.data[KEY].session)
		T.eq(#s.env.logs("DATA_LOCK_LOST"), 0, "an overtaken request would find its own lock already released")
	end)

	T.test("flush confirms only what the DataStore confirmed", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.MinSaveInterval + 1)
		s.Data.addCoins(player, 10)
		T.eq(s.Data.flush(player), true)
		T.eq(s.store.data[KEY].currencies.coins, 10)

		s.env.advance(s.settings.MinSaveInterval + 1)
		s.store.failing = true
		s.Data.addCoins(player, 5)
		T.eq(s.Data.flush(player, 20), false, "no confirmation, no success")
		T.eq(s.store.data[KEY].currencies.coins, 10)
		T.ok(#s.env.logs("DATA_SAVE_FAILED") >= 1)
	end)

	T.test("a save that keeps failing is retried with backoff and finally lands, once", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 30)
		s.store.failing = true
		s.env.advance(s.settings.AutosaveInterval * 3) -- prolonged outage
		T.eq(s.store.data[KEY].currencies.coins, 0)
		local calls = s.store.calls.UpdateAsync
		T.ok(calls <= 60, `backoff keeps the request count down ({calls} calls in 6 minutes)`)
		T.ok(s.Data.isReady(player), "the session survives a save outage")

		s.store.failing = false
		s.Data.addCoins(player, 10)
		s.env.advance(s.settings.MaxRetryDelay * 2)
		T.eq(s.store.data[KEY].currencies.coins, 40, "saved soon after the DataStore comes back")
	end)

	T.test("a request that fails after writing is not applied twice", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 30)
		s.store.ghostFailures = 1 -- the write lands, the call raises
		s.env.removePlayer(player)
		s.env.advance(30)
		local stored = s.store.data[KEY]
		T.eq(stored.currencies.coins, 30)
		T.no(stored.session, "the release that landed is recognised on the retry")
		T.eq(#s.env.logs("DATA_LOCK_LOST"), 0, "its own write is not mistaken for another session")
		T.eq(#s.env.logs("DATA_FINAL_SAVE_ABANDONED"), 0)
	end)

	T.test("an UpdateAsync callback that is run again produces the same result", function()
		local s = setup(function(store)
			store.data[KEY] = v1(100, { "MagmaHeart" })
		end)
		local reruns = 0
		s.store.beforeWrite = function()
			reruns += 1
			return reruns <= 6 -- force the first calls to run their callback twice
		end
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 20)
		s.env.advance(s.settings.AutosaveInterval + 5)
		s.env.removePlayer(player)
		T.ok(reruns >= 3)
		local stored = s.store.data[KEY]
		T.eq(stored.currencies.coins, 120)
		T.eq(stored.items, { MagmaHeart = true })
		T.eq(stored.version, 2)
		T.no(stored.session)
	end)

	T.test("saves wait for DataStore budget instead of failing", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.MinSaveInterval + 1)
		s.env.world.config.dataBudget = 0
		s.Data.unlockItem(player, "MagmaHeart")
		s.env.advance(s.settings.PrioritySaveDelay + 8)
		T.no(s.store.data[KEY].items.MagmaHeart, "no request while there is no budget")
		T.eq(#s.env.logs("DATA_SAVE_FAILED"), 0)
		s.env.world.config.dataBudget = 50
		s.env.advance(3)
		T.eq(s.store.data[KEY].items.MagmaHeart, true)
	end)

	---------------------------------------------------------------- leaving and shutdown
	T.test("the last save of a leaving player keeps retrying through an outage", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 30)
		s.store.failing = true
		local calls = s.store.calls.UpdateAsync
		s.env.removePlayer(player)
		s.env.advance(120) -- two minutes of outage after the player left
		T.ok(s.store.data[KEY].session, "still locked: the data is not safe yet")
		T.ok(s.store.calls.UpdateAsync - calls <= 12, "retries back off instead of hammering the DataStore")
		s.store.failing = false
		s.env.advance(s.settings.MaxRetryDelay * 2)
		T.eq(s.store.data[KEY].currencies.coins, 30)
		T.no(s.store.data[KEY].session)
	end)

	T.test("an outage longer than FinalSaveWindow is reported, never hidden", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 30)
		s.store.failing = true
		s.env.removePlayer(player)
		s.env.advance(s.settings.FinalSaveWindow + s.settings.MaxRetryDelay * 2)
		T.eq(#s.env.logs("DATA_FINAL_SAVE_ABANDONED"), 1)
		T.eq(s.store.data[KEY].currencies.coins, 0)
	end)

	T.test("shutdown saves and releases every profile inside the BindToClose budget", function()
		local s = setup()
		local a, b = s.env.addPlayer(1), s.env.addPlayer(2)
		s.Data.addCoins(a, 5)
		s.Data.unlockItem(b, "MagmaHeart")
		s.store.latency = 2
		local done = false
		s.env.scheduler.task.spawn(function()
			for _, callback in s.env.world.closeCallbacks do
				callback()
			end
			done = true
		end)
		T.eq(s.Data.addCoins(a, 99), nil, "no changes are accepted once the final save started")
		s.env.advance(1)
		T.no(done, "BindToClose holds the server open while saves are in flight")
		s.env.advance(4)
		T.ok(done, "BindToClose returned as soon as the saves were confirmed")
		T.eq(s.store.data.u_1.currencies.coins, 5)
		T.eq(s.store.data.u_2.items, { MagmaHeart = true })
		T.no(s.store.data.u_1.session)
		T.no(s.store.data.u_2.session)
	end)

	T.test("shutdown during an outage gives up before Roblox kills the server, and says so", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 5)
		s.store.failing = true
		local done = false
		s.env.scheduler.task.spawn(function()
			for _, callback in s.env.world.closeCallbacks do
				callback()
			end
			done = true
		end)
		s.env.advance(s.settings.ShutdownSaveTimeout + 4)
		T.ok(done, "BindToClose returned within its 30 s")
		T.eq(#s.env.logs("DATA_FINAL_SAVE_ABANDONED"), 1)
	end)

	---------------------------------------------------------------- receipts (infrastructure for purchases)
	T.test("applyReceipt grants once and reports success only after the save is confirmed", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.env.advance(s.settings.MinSaveInterval + 1)
		local function grant()
			s.Data.addCoins(player, 500)
		end
		T.eq(s.Data.applyReceipt(player, "purchase-1", grant), true)
		T.eq(s.store.data[KEY].currencies.coins, 500, "benefit is in the DataStore")
		T.ok(s.store.data[KEY].receipts["purchase-1"], "and so is the receipt")

		T.eq(s.Data.applyReceipt(player, "purchase-1", grant), true, "asking again is answered without granting again")
		T.eq(s.Data.getCoins(player), 500)

		-- The DataStore is down: the purchase must stay "not processed".
		s.env.advance(s.settings.MinSaveInterval + 1)
		s.store.failing = true
		T.eq(s.Data.applyReceipt(player, "purchase-2", grant), false)
		T.eq(s.Data.getCoins(player), 1000, "granted in memory, waiting for the save")
		s.store.failing = false
		s.env.advance(s.settings.MaxRetryDelay * 2)
		T.eq(s.Data.applyReceipt(player, "purchase-2", grant), true, "the retry finds the recorded receipt")
		T.eq(s.Data.getCoins(player), 1000, "still granted exactly once")
		T.eq(s.store.data[KEY].currencies.coins, 1000)

		-- After a rejoin the receipt is still known.
		s.env.removePlayer(player)
		local again = s.env.addPlayer(1)
		T.eq(s.Data.applyReceipt(again, "purchase-1", grant), true)
		T.eq(s.Data.getCoins(again), 1000)
	end)

	T.test("applyReceipt: a grant that raises leaves nothing behind", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		local result = s.Data.applyReceipt(player, "purchase-x", function()
			s.Data.addCoins(player, 500)
			error("grant failed halfway")
		end)
		T.eq(result, false)
		T.eq(s.Data.getCoins(player), 0, "the half-applied benefit was rolled back")
		T.eq(s.Data.hasReceipt(player, "purchase-x"), false)
		T.eq(#s.env.logs("DATA_RECEIPT_FAILED"), 1)
	end)
end
