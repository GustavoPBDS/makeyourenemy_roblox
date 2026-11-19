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
	T.test("a new player gets an empty V4 document, locked while playing and released on leave", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		local inventory = s.env.invoke("GetInventory", player)
		T.eq(inventory.coins, 0)
		T.eq(inventory.saved, true)
		T.eq(inventory.itemIds, s.env.GameConfig.StarterItems)

		local stored = s.store.data[KEY]
		T.eq(stored.version, 4)
		for _, section in { "currencies", "items", "resources", "dropMisses", "progression", "abilities", "relics", "mastery", "awakening", "receipts", "meta" } do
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
	T.test("V1 data is migrated to V4 keeping coins, items, pity and unknown fields", function()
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
		T.eq(stored.version, 4, "migrated (V1 -> V2 -> V3 -> V4) in the same write that took the lock")
		T.eq(stored.resources, {}, "V3 adds the empty resources")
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
		T.eq(stored.version, 4)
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

	---------------------------------------------------------------- V3: resources, substat rolls, transact (Game Design V2, Phase 1 stage A)
	local function roll(stats: { any }): any
		return { v = 1, stats = stats }
	end

	T.test("V2 data is migrated to V4 (through V3): everything kept, empty resources added, no roll invented", function()
		local s = setup(function(store)
			local document = v2(300, { ShadowFang = true })
			document.abilities = { unlocked = { Old = true }, loadout = { s1 = "Old" }, rolls = { Old = roll({ { stat = "Damage", q = 10100 } }) } }
			document.quests = { states = { Q = { claimed = true } } }
			document.meta = { createdAt = 5, updatedAt = 6 }
			document.somethingElse = { keep = "me" }
			store.data[KEY] = document
		end)
		local player = s.env.addPlayer(1)
		T.eq(s.Data.getCoins(player), 300)
		T.eq(s.Data.getResources(player), {})
		T.eq(#s.env.logs("DATA_MIGRATED"), 1)
		local stored = s.store.data[KEY]
		T.eq(stored.version, 4)
		T.eq(stored.resources, {})
		T.eq(stored.abilities, { unlocked = { Old = true }, loadout = { s1 = "Old" }, rolls = { Old = roll({ { stat = "Damage", q = 10100 } }) } })
		T.eq(stored.quests, { states = { Q = { claimed = true } } })
		T.eq(stored.somethingElse, { keep = "me" })
		T.eq({ stored.meta.migratedFrom, stored.meta.createdAt }, { 2, 5 })
		s.env.removePlayer(player)
		local again = s.env.addPlayer(1)
		T.eq(#s.env.logs("DATA_MIGRATED"), 1, "not migrated twice")
		T.eq(s.Data.getSection(again, "abilities").rolls.Old, roll({ { stat = "Damage", q = 10100 } }))
	end)

	T.test("stages A x B: the profile keeps every roll the roller can draw (same quality range), untouched", function()
		local drawn = {}
		local s = setup(function(store, env)
			local Substats = env.shared("Config.Substats")
			local Schema = env.server("Data.ProfileSchema")
			T.eq(
				{ Schema.ROLL_QUALITY_MIN, Schema.ROLL_QUALITY_MAX, Schema.ROLL_QUALITY_ONE },
				{ Substats.Quality.Min, Substats.Quality.Max, Substats.Quality.One },
				"ProfileSchema and Config/Substats use one quality range"
			)
			local Roller = env.server("Progression.SubstatRoller")
			local state = 7 -- minimal standard LCG with a fixed seed
			local rng = {}
			function rng:NextInteger(min: number, max: number): number
				state = (state * 48271) % 2147483647
				return min + math.floor(state / 2147483647 * (max - min + 1))
			end
			for index = 1, 60 do
				local rarity = ({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" })[(index - 1) % 6 + 1]
				drawn["S" .. index] = Roller.roll(rng, rarity, Substats)
			end
			-- extremes of the range are kept as they are
			drawn.Low = roll({ { stat = "Damage", q = Substats.Quality.Min } })
			drawn.High = roll({ { stat = "Speed", q = Substats.Quality.Max } })
			local document = v2(0)
			document.version = 3
			document.resources = {}
			document.abilities = { unlocked = {}, rolls = table.clone(drawn), testRolls = { TestEpic = drawn.S4 } }
			store.data[KEY] = document
		end)
		local player = s.env.addPlayer(1)
		T.eq(#s.env.logs("DATA_REPAIRED"), 0, "nothing the roller draws is repaired")
		local section = s.Data.getSection(player, "abilities")
		T.eq(section.rolls, drawn)
		T.eq(section.testRolls, { TestEpic = drawn.S4 }, "test rolls kept in their own field")
	end)

	---------------------------------------------------------------- Passive Loadout storage (contract section 8, CLI part)
	local function v3(abilities: any): any
		local document = v2(0)
		document.version = 3
		document.resources = {}
		document.abilities = abilities
		return document
	end

	T.test("abilities.passives: structure repaired on read (slots, ids, repeats, active wins), never Corrupt", function()
		local s = setup(function(store)
			store.data[KEY] = v3({
				loadout = { s1 = "Fireball", s2 = "Act" },
				passives = {
					p1 = "A",
					p2 = "B",
					p3 = "A", -- repeated: p1 keeps it
					p4 = "Act", -- also active: the active slot wins
					p20 = "Z",
					p21 = "Over", -- beyond the storage bound
					p0 = "Zero",
					p07 = "Padded",
					x1 = "Bad",
					[5] = "NumberKey",
					p6 = 42,
					p7 = "",
					p8 = string.rep("a", 101),
				},
			})
		end)
		local player = s.env.addPlayer(1)
		T.eq(s.Data.isReady(player), true, "the profile loads")
		T.eq(s.Data.getSection(player, "abilities").passives, { p1 = "A", p2 = "B", p20 = "Z" })
		T.eq(#s.env.logs("DATA_REPAIRED") >= 10, true, "every dropped entry is reported")

		local t = setup(function(store)
			store.data[KEY] = v3({ passives = "nonsense" })
		end)
		local other = t.env.addPlayer(1)
		T.eq(t.Data.isReady(other), true)
		T.eq(t.Data.getSection(other, "abilities").passives, nil, "an unreadable field is dropped, not the profile")

		local u = setup(function(store)
			store.data[KEY] = v3({ loadout = { s1 = "Fireball" } })
		end)
		T.eq(u.Data.getSection(u.env.addPlayer(1), "abilities").passives, nil, "existing profiles: absent = nothing chosen, nothing invented")
	end)

	T.test("compatibility: the runtime without the Passive Loadout keeps abilities.passives through play and saves", function()
		local passives = { p1 = "SynA", p2 = "TestEpic", p9 = "Unknown" }
		local s = setup(function(store, env)
			local catalog = env.shared("Config.Abilities")
			for _, id in { "SynA", "SynB" } do
				local def = table.clone(catalog.EnergyBlast)
				def.provisional = nil
				def.name = id
				def.rarity = "Rare"
				catalog[id] = def
			end
			store.data[KEY] = v3({ unlocked = { SynA = true }, loadout = { s1 = "Fireball" }, passives = table.clone(passives) })
		end)
		local player = s.env.addPlayer(1)
		local Progression = s.env.server("ProgressionService")
		T.eq(Progression.unlockAbility(player, "SynB", "SkillQuest"), true)
		s.env.equip(player, 2, "SynB")
		s.env.equip(player, 2, nil)
		s.env.removePlayer(player)
		local stored = s.store.data[KEY].abilities
		T.eq(stored.passives, passives, "saved untouched: no entry lost, none rewritten")
		T.eq(stored.unlocked.SynB, true, "and the rest of the play was saved with it")
		local again = s.env.addPlayer(1)
		T.eq(s.Data.getSection(again, "abilities").passives, passives, "read back on the next session")
	end)

	T.test("resources: whole positive amounts, never negative, copies only, repaired on read", function()
		local s = setup(function(store)
			local document = v2(0)
			document.version = 3
			document.resources = { Good = 3, Frac = 2.5, Neg = -1, Zero = 0, Nan = 0 / 0 }
			store.data[KEY] = document
		end)
		local player = s.env.addPlayer(1)
		T.eq(s.Data.getResources(player), { Good = 3, Frac = 2 })
		T.ok(#s.env.logs("DATA_REPAIRED") >= 1)
		for _, bad in { 0, -1, 0.5, 0 / 0, math.huge, "3", {}, true } do
			T.no(s.Data.addResource(player, "Good", bad), `addResource({tostring(bad)})`)
			T.eq(s.Data.spendResource(player, "Good", bad), false, `spendResource({tostring(bad)})`)
		end
		for _, badId in { "", 5, {}, string.rep("x", 500) } do
			T.no(s.Data.addResource(player, badId, 1))
			T.eq(s.Data.getResource(player, badId), 0)
		end
		T.eq(s.Data.addResource(player, "Good", 2), 5)
		T.eq(s.Data.spendResource(player, "Good", 6), false, "cannot spend more than held")
		T.eq(s.Data.spendResource(player, "Good", 5), true)
		T.eq(s.Data.getResource(player, "Good"), 0)
		T.eq(s.Data.getResources(player), { Frac = 2 }, "an amount of zero removes the entry")
		s.Data.getResources(player).Frac = 999
		T.eq(s.Data.getResource(player, "Frac"), 2, "the copy changes nothing")
		s.env.removePlayer(player)
		T.eq(s.store.data[KEY].resources, { Frac = 2 })
	end)

	T.test("substat rolls are read defensively: bad entries dropped or clamped, never a Corrupt profile", function()
		local s = setup(function(store)
			local document = v2(10)
			document.version = 3
			document.resources = {}
			document.abilities = {
				unlocked = { A = true },
				rolls = {
					A = roll({ { stat = "Damage", q = 9500 }, { stat = "Speed", q = 10500 } }),
					B = roll({ { stat = "MaxHealth", q = 12000 }, { stat = "Nope", q = 10000 }, { stat = "MaxHealth", q = 10000 }, { stat = "CritChance", q = 9800.4 } }),
					C = roll({ { stat = "Nope", q = 10000 } }),
					D = { v = 0, stats = { { stat = "Damage", q = 10000 } } },
					E = "broken",
				},
				testRolls = { T1 = roll({ { stat = "HealthRegen", q = 10000 } }) },
				pendingReroll = { abilityId = "A", txn = "t-1", v = 1, at = 100, stats = { { stat = "CritDamage", q = 9900 } } },
			}
			store.data[KEY] = document
		end)
		local player = s.env.addPlayer(1)
		T.ok(s.Data.isReady(player), "the profile loads")
		local abilities = s.Data.getSection(player, "abilities")
		T.eq(abilities.rolls, {
			A = roll({ { stat = "Damage", q = 9500 }, { stat = "Speed", q = 10500 } }),
			B = roll({ { stat = "MaxHealth", q = 10500 }, { stat = "CritChance", q = 9800 } }),
		}, "valid kept as is; clamped and rounded; unknown or repeated stats dropped; empty rolls dropped")
		T.eq(abilities.testRolls, { T1 = roll({ { stat = "HealthRegen", q = 10000 } }) })
		T.eq(abilities.pendingReroll, { abilityId = "A", txn = "t-1", v = 1, at = 100, stats = { { stat = "CritDamage", q = 9900 } } })
		T.ok(#s.env.logs("DATA_REPAIRED") >= 1)

		local Schema = s.env.server("Data.ProfileSchema")
		local document = Schema.read({ version = 3, currencies = { coins = 0 }, items = {}, abilities = { rolls = 5, pendingReroll = { abilityId = "A" } } }, 1)
		T.eq(document.abilities, { pendingReroll = { abilityId = "A" } }, "rolls of the wrong type are dropped; a pending choice never is")
		local _, _, info = Schema.read({ version = 3, currencies = { coins = 0 }, items = {}, abilities = { rolls = 5 } }, 1)
		T.ok(#info.repairs >= 1, "and reported")
		T.eq({ Schema.ROLL_QUALITY_MIN, Schema.ROLL_QUALITY_ONE, Schema.ROLL_QUALITY_MAX }, { 9500, 10000, 10500 })
	end)

	T.test("pending rerolls: official and test choices in separate fields, never dropped nor changed on read", function()
		local official = { abilityId = "A", txn = "t-official", v = 1, at = 100, stats = { { stat = "CritDamage", q = 9900 }, { stat = "Speed", q = 10500 } } }
		local test = { abilityId = "TestRare", txn = "t-test", v = 1, at = 101, stats = { { stat = "HealthRegen", q = 9500 } } }
		local broken = { abilityId = "B", txn = "t-broken", v = 1, at = 102, stats = { { stat = "Damage", q = 12000 }, { stat = "Nope", q = 10000 } }, extra = "future" }
		local s = setup(function(store)
			local document = v2(10)
			document.version = 3
			document.resources = {}
			document.abilities = { unlocked = { A = true }, pendingReroll = table.clone(official), testPendingReroll = table.clone(test) }
			store.data[KEY] = document
		end)
		local Schema = s.env.server("Data.ProfileSchema")
		T.eq(Schema.PENDING_FIELDS, { "pendingReroll", "testPendingReroll" })

		-- identity (txn), skill, candidate (v + stats) and time are all checked, exactly
		T.eq(Schema.validatePending(official), official, "a valid choice comes back as it was saved")
		local copy = Schema.validatePending(official)
		copy.stats[1].q = 1
		T.eq(official.stats[1].q, 9900, "the clean copy is not the saved table")
		local cases = {
			{ "x", "NotATable" },
			{ { txn = "t", v = 1, at = 1, stats = { { stat = "Speed", q = 10000 } } }, "Identity" },
			{ { abilityId = "A", v = 1, at = 1, stats = { { stat = "Speed", q = 10000 } } }, "Identity" },
			{ { abilityId = "A", txn = string.rep("x", 101), v = 1, at = 1, stats = { { stat = "Speed", q = 10000 } } }, "Identity" },
			{ { abilityId = "A", txn = "t", v = 0, at = 1, stats = { { stat = "Speed", q = 10000 } } }, "Header" },
			{ { abilityId = "A", txn = "t", v = 1, at = 0 / 0, stats = { { stat = "Speed", q = 10000 } } }, "Header" },
			{ { abilityId = "A", txn = "t", v = 1, at = 1, test = true, stats = { { stat = "Speed", q = 10000 } } }, "TestFlag" },
			{ { abilityId = "A", txn = "t", v = 1, at = 1, stats = {} }, "Stats" },
			{ { abilityId = "A", txn = "t", v = 1, at = 1, stats = { { stat = "Speed", q = 10000 }, { stat = "Speed", q = 10000 } } }, "Stats" },
			{ { abilityId = "A", txn = "t", v = 1, at = 1, stats = { { stat = "Speed", q = 10000.5 } } }, "Stats" },
			{ { abilityId = "A", txn = "t", v = 1, at = 1, stats = { { stat = "Speed", q = 10501 } } }, "Stats" },
			{ { abilityId = "A", txn = "t", v = 1, at = 1, stats = { x = { stat = "Speed", q = 10000 } } }, "Stats" },
			{ broken, "Stats" },
		}
		for index, case in cases do
			T.eq({ Schema.validatePending(case[1]) }, { nil, case[2] }, `case {index}`)
		end

		-- both fields load side by side and survive a save, as they were
		local player = s.env.addPlayer(1)
		local abilities = s.Data.getSection(player, "abilities")
		T.eq({ abilities.pendingReroll, abilities.testPendingReroll }, { official, test })
		s.Data.update(player, "abilities", function(section)
			section.loadout = { s1 = "A" }
		end)
		s.env.removePlayer(player)
		T.eq({ s.store.data[KEY].abilities.pendingReroll, s.store.data[KEY].abilities.testPendingReroll }, { official, test }, "another change to the section keeps both")
		T.eq(s.store.data[KEY].version, 4, "read as V4 (migrated from V3), pendings untouched")

		-- an unusable choice already cost something: it is kept as saved and reported, never repaired
		local document, _, info = Schema.read({ version = 3, currencies = { coins = 0 }, items = {}, abilities = { pendingReroll = table.clone(broken), testPendingReroll = 7 } }, 1)
		T.eq({ document.abilities.pendingReroll, document.abilities.testPendingReroll }, { broken, 7 })
		local reported = {}
		for _, line in info.repairs do
			reported[line] = true
		end
		T.ok(reported["abilities.pendingReroll unusable (kept as saved)"] and reported["abilities.testPendingReroll unusable (kept as saved)"], "both reported")
	end)

	T.test("reroll revision and pending identity (S2, C2): read safely, kept across saves, never lowered", function()
		local Schema = T.env().server("Data.ProfileSchema")
		-- identity readable even when the candidate is not (C2: the player may decline it)
		local unusable = { abilityId = "A", txn = "t-1", v = 1, at = 1, stats = { { stat = "Nope", q = 1 } } }
		T.eq({ Schema.validatePending(unusable) }, { nil, "Stats" })
		T.eq({ Schema.pendingIdentity(unusable) }, { "A", "t-1" })
		for index, bad in { "x", {}, { abilityId = "A" }, { txn = "t" }, { abilityId = "", txn = "t" }, { abilityId = "A", txn = string.rep("x", 101) } } do
			T.eq({ Schema.pendingIdentity(bad) }, { nil, nil }, `no identity {index}: only the panel recovers it`)
		end
		-- revision: absent = 0; whole numbers kept; an unreadable one is never lowered
		T.eq({ Schema.rerollRevision({}), Schema.rerollRevision({ rerollRev = 7 }), Schema.rerollRevision(nil) }, { 0, 7, 0 })
		local cases = { { 7, 7 }, { 0, 0 }, { 7.2, 8 }, { -3, nil }, { 0 / 0, nil }, { math.huge, nil }, { "9", nil } }
		for index, case in cases do
			local document = Schema.read({ version = 3, currencies = { coins = 0 }, items = {}, abilities = { rerollRev = case[1] } }, 1)
			T.eq(document.abilities.rerollRev, case[2], `case {index}`)
		end
		local _, _, info = Schema.read({ version = 3, currencies = { coins = 0 }, items = {}, abilities = { rerollRev = 7.2 } }, 1)
		T.ok(#info.repairs >= 1, "a repaired revision is reported")

		-- kept across another change of the section and a save; still V3
		local s = setup(function(store)
			local document = v2(10)
			document.version = 3
			document.resources = {}
			document.abilities = { rerollRev = 41, testPendingReroll = table.clone(unusable) }
			store.data[KEY] = document
		end)
		local player = s.env.addPlayer(1)
		T.eq(Schema.rerollRevision(s.Data.getSection(player, "abilities")), 41)
		s.Data.update(player, "abilities", function(section)
			section.loadout = { s1 = "A" }
		end)
		s.env.removePlayer(player)
		local saved = s.store.data[KEY]
		T.eq({ saved.version, saved.abilities.rerollRev, saved.abilities.testPendingReroll }, { 4, 41, unusable })
	end)

	T.test("V4 (Phase 2): the XP curve conversion keeps level and share, runs once, keeps Phase 1 data; old servers refuse V4", function()
		local Schema = T.env().server("Data.ProfileSchema")
		local LevelMath = T.env().server("Progression.LevelMath")
		local function old(level)
			return math.max(1, math.floor(100 + 20 * (level - 1)))
		end
		local function v3(progression, extra)
			local document = { version = 3, currencies = { coins = 7 }, items = {}, resources = {}, progression = progression }
			for key, value in extra or {} do
				document[key] = value
			end
			return document
		end
		-- level kept; share of the way to the next level kept, rounded down, below the new need
		for _, case in { { 1, 0 }, { 1, 50 }, { 15, 120 }, { 29, 659 }, { 30, 0 }, { 59, 1259 }, { 99, 2059 }, { 42, 10 ^ 6 } } do
			local level, xp = case[1], case[2]
			local document = Schema.read(v3({ level = level, xp = xp }), 1)
			local need = LevelMath.xpToNext(level)
			local expected = math.clamp(math.floor(xp * need / old(level)), 0, need - 1)
			T.eq({ document.version, document.progression.level, document.progression.xp }, { 4, level, expected }, `level {level} xp {xp}`)
			T.ok(document.progression.xp / need <= math.min(xp / old(level), 1), "the share never grows")
		end
		T.eq(Schema.read(v3({ level = 100, xp = 999 }), 1).progression, { level = 100, xp = 0 }, "level 100: no XP")
		-- unusable values are left to the reading rules (LevelMath.sanitize), never invented
		for index, broken in { { level = "x", xp = 5 }, { level = 3.5, xp = 5 }, { level = 3, xp = -1 }, { level = 0, xp = 5 } } do
			T.eq(Schema.read(v3(table.clone(broken)), 1).progression, broken, `broken {index} left as stored`)
		end
		T.eq(Schema.read(v3(nil), 1).progression, {}, "no progression: nothing to convert")

		-- runs once: a V4 document read again keeps its XP (no second conversion)
		local converted = Schema.read(v3({ level = 15, xp = 120 }), 1)
		local again = Schema.read(Schema.deepCopy(converted), 2)
		T.eq(again.progression, converted.progression, "idempotent")

		-- sequential migration V1 -> V4 and V2 -> V4
		local fromV1 = Schema.read({ version = 1, coins = 30, items = { "MagmaHeart" }, dropMisses = {} }, 1)
		T.eq({ fromV1.version, fromV1.currencies.coins, fromV1.items }, { 4, 30, { MagmaHeart = true } })
		local fromV2 = v2(5)
		fromV2.progression = { level = 15, xp = 120 }
		local readV2 = Schema.read(fromV2, 1)
		T.eq({ readV2.version, readV2.progression.level, readV2.progression.xp }, { 4, 15, converted.progression.xp }, "V2 -> V3 -> V4")

		-- every Phase 1 field is kept exactly
		local abilities = {
			unlocked = { A = true },
			loadout = { s1 = "A" },
			passives = { p1 = "B" },
			rolls = { A = { v = 1, stats = { { stat = "Damage", q = 10123 } } } },
			testRolls = { TestRare = { v = 1, stats = { { stat = "Speed", q = 9600 } } } },
			pendingReroll = { abilityId = "A", txn = "t-1", v = 1, at = 1, stats = { { stat = "Damage", q = 9900 } } },
			testPendingReroll = { abilityId = "TestRare", txn = "t-2", v = 1, at = 1, stats = { { stat = "Nope", q = 1 } } },
			rerollRev = 9,
		}
		local document = Schema.read(v3({ level = 12, xp = 30 }, { abilities = Schema.deepCopy(abilities), resources = { ReforgeCrystal = 3 }, quests = { states = { Q = { completed = true } } } }), 1)
		T.eq({ document.abilities, document.resources, document.quests, document.currencies.coins }, { abilities, { ReforgeCrystal = 3 }, { states = { Q = { completed = true } } }, 7 })

		-- an older server (VERSION 3) refuses a V4 document instead of writing it
		local version = Schema.VERSION
		Schema.VERSION = 3
		local refused, reason = Schema.read(Schema.deepCopy(converted), 1)
		Schema.VERSION = version
		T.eq({ refused, reason }, { nil, "NewerVersion" })

		-- the game: a V3 player is converted in the load and saved as V4; a second session changes nothing
		local s = setup(function(store)
			store.data[KEY] = v3({ level = 15, xp = 120 })
		end)
		local player = s.env.addPlayer(1)
		T.eq(s.Data.getSection(player, "progression"), converted.progression)
		s.env.removePlayer(player)
		local saved = s.store.data[KEY]
		T.eq({ saved.version, saved.progression.xp, saved.meta.migratedFrom }, { 4, converted.progression.xp, 3 })
		local second = s.env.addPlayer(1)
		T.eq(s.Data.getSection(second, "progression"), converted.progression, "loaded again: not converted twice")
	end)

	T.test("V4 mastery section: both tracks read defensively, levels never lowered by a bad gate, unknown elements kept", function()
		local Schema = T.env().server("Data.ProfileSchema")
		local MasteryMath = T.env().server("Mastery.MasteryMath")
		local function read(mastery)
			local document, _, info = Schema.read({ version = 4, currencies = { coins = 0 }, items = {}, mastery = mastery }, 1)
			return document.mastery, info
		end
		local good = { activatedAt = 10, elements = { Fire = { level = 7, xp = 20, gate = 5 } }, test = { activatedAt = 11, elements = { Wind = { level = 4, xp = 100, gate = 0 } } } }
		local mastery, info = read(Schema.deepCopy(good))
		T.eq(mastery, good)
		T.eq(#info.repairs, 0)
		-- bad gate under the level is raised (the level proves the proofs below it); impossible gate lowered
		T.eq(read({ elements = { Fire = { level = 12, xp = 0, gate = 5 } } }).elements.Fire.gate, 10)
		T.eq(read({ elements = { Fire = { level = 12, xp = 0, gate = 40 } } }).elements.Fire.gate, 15)
		T.eq(read({ elements = { Fire = { level = 12, xp = 0, gate = 7 } } }).elements.Fire.gate, 10)
		-- level clamped, XP capped to bar + reserve, broken XP -> 0
		local fire = read({ elements = { Fire = { level = 4, xp = 10 ^ 9, gate = 0 } } }).elements.Fire
		T.eq({ fire.level, fire.xp }, { 4, MasteryMath.capXp(4, 0) })
		T.eq(read({ elements = { Fire = { level = 250, xp = 5, gate = 100 } } }).elements.Fire, { level = 100, xp = 0, gate = 100 })
		T.eq(read({ elements = { Fire = { level = 3, xp = 0 / 0 } } }).elements.Fire, { level = 3, xp = 0, gate = 0 })
		T.eq(read({ elements = { Fire = "x" } }).elements.Fire, { level = 0, xp = 0, gate = 0 })
		-- unknown elements and fields kept; broken test track dropped and reported
		local kept = read({ elements = { Plasma = { level = 999 } }, future = 1 })
		T.eq({ kept.elements.Plasma, kept.future }, { { level = 999 }, 1 })
		local dropped, report = read({ test = 5 })
		T.eq(dropped.test, nil)
		T.ok(#report.repairs >= 1)
	end)

	T.test("transact: coins, resources and a section change happen together or not at all", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		local changes = {}
		s.Data.onResourceChanged(function(who, resourceId, total)
			table.insert(changes, { who == player, resourceId, total })
		end)
		s.Data.addCoins(player, 500)
		s.Data.addResource(player, "ReforgeCrystal", 2)
		local pending = { abilityId = "A", txn = "t-1", v = 1, at = 1, stats = { { stat = "Damage", q = 10000 } } }
		local function write(section)
			section.pendingReroll = table.clone(pending)
		end
		local function balances()
			return { s.Data.getCoins(player), s.Data.getResource(player, "ReforgeCrystal"), s.Data.getSection(player, "abilities").pendingReroll }
		end

		local refused = {
			{ { coins = 501, resources = { ReforgeCrystal = 1 } }, "abilities", write, "InsufficientCoins" },
			{ { coins = 100, resources = { ReforgeCrystal = 3 } }, "abilities", write, "InsufficientResource" },
			{ { coins = 100, resources = { Other = 1 } }, "abilities", write, "InsufficientResource" },
			{ { coins = -1 }, "abilities", write, "InvalidCost" },
			{ { coins = 1.5 }, "abilities", write, "InvalidCost" },
			{ { coins = 0 / 0 }, "abilities", write, "InvalidCost" },
			{ { resources = { ReforgeCrystal = 0 } }, "abilities", write, "InvalidCost" },
			{ { resources = { [""] = 1 } }, "abilities", write, "InvalidCost" },
			{ { gems = 1 }, "abilities", write, "InvalidCost" },
			{ "cheap", "abilities", write, "InvalidCost" },
			{ { coins = 1 }, "abilities", nil, "InvalidCost" },
			{ { coins = 1 }, "currencies", write, "UnknownSection" },
			{ { coins = 1 }, "abilities", function(section)
				section.pendingReroll = pending
				error("boom")
			end, "MutatorFailed" },
			{ { coins = 1 }, "abilities", function(section)
				section.pendingReroll = 0 / 0
			end, "NotStorable" },
		}
		for index, case in refused do
			T.eq({ s.Data.transact(player, case[1], case[2], case[3]) }, { false, case[4] }, `case {index}`)
			T.eq(balances(), { 500, 2, nil }, `case {index}: nothing changed`)
		end

		changes = {}
		T.eq({ s.Data.transact(player, { coins = 100, resources = { ReforgeCrystal = 1 } }, "abilities", write) }, { true })
		T.eq(balances(), { 400, 1, pending })
		s.env.advance(0.1)
		T.eq(changes, { { true, "ReforgeCrystal", 1 } }, "resource listeners hear changes made inside transact")
		T.eq({ s.Data.transact(player, {}) }, { true }, "an empty cost without a section is allowed (nothing to do)")

		T.eq(s.Data.flush(player), true, "the caller confirms the save before telling the player")
		T.eq(s.store.data[KEY].currencies.coins, 400)
		T.eq(s.store.data[KEY].resources, { ReforgeCrystal = 1 })
		T.eq(s.store.data[KEY].abilities.pendingReroll, pending)

		s.env.removePlayer(player) -- leaving and coming back neither refunds nor rerolls
		local again = s.env.addPlayer(1)
		T.eq({ s.Data.getCoins(again), s.Data.getResource(again, "ReforgeCrystal"), s.Data.getSection(again, "abilities").pendingReroll }, { 400, 1, pending })
	end)

	T.test("transact: concurrent requests in the same instant cannot spend the same crystal twice", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 1000)
		s.Data.addResource(player, "ReforgeCrystal", 1)
		local accepted = 0
		for index = 1, 5 do
			s.env.scheduler.task.spawn(function()
				if s.Data.transact(player, { coins = 100, resources = { ReforgeCrystal = 1 } }, "abilities", function(section)
					section.pendingReroll = { abilityId = "A", txn = "t-" .. index, v = 1, at = 1, stats = { { stat = "Speed", q = 10000 } } }
				end) then
					accepted += 1
				end
			end)
		end
		T.eq(accepted, 1)
		T.eq({ s.Data.getCoins(player), s.Data.getResource(player, "ReforgeCrystal") }, { 900, 0 })
	end)

	T.test("transact is refused in a Studio session that is never saved; nothing is spent", function()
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
		T.eq(Data.isPersistent(player), false)
		Data.addCoins(player, 500)
		Data.addResource(player, "ReforgeCrystal", 3)
		T.eq({ Data.transact(player, { coins = 100, resources = { ReforgeCrystal = 1 } }, "abilities", function(section)
			section.pendingReroll = { abilityId = "A", txn = "t", v = 1, at = 1, stats = { { stat = "Speed", q = 10000 } } }
		end) }, { false, "NotPersistent" })
		T.eq({ Data.getCoins(player), Data.getResource(player, "ReforgeCrystal") }, { 500, 3 })
		T.no(Data.getSection(player, "abilities").pendingReroll)
		T.eq(Data.update(player, "abilities", function(section)
			section.rolls = { A = roll({ { stat = "Speed", q = 10000 } }) }
		end), true, "substats may still live in memory in this session (D7)")
	end)

	T.test("Phase 3 sections (daily, boosts, shop): added to v4 without a version bump, existing data untouched", function()
		local Schema = T.env().server("Data.ProfileSchema")
		T.eq(Schema.VERSION, 4, "no V5")
		local fresh = Schema.newDocument(1)
		T.eq({ fresh.daily, fresh.boosts, fresh.shop }, { {}, {}, {} })
		-- an older v4 document without the sections: they start empty, nothing else changes
		local old = { version = 4, currencies = { coins = 77 }, items = { MagmaHeart = true }, resources = { ReforgeCrystal = 2 }, quests = { states = { A = { done = true } } }, mastery = {} }
		local document, reason, info = Schema.read(Schema.deepCopy(old), 1)
		T.eq(reason, nil)
		T.eq({ document.daily, document.boosts, document.shop }, { {}, {}, {} })
		T.eq({ document.currencies.coins, document.items, document.resources, document.quests }, { 77, old.items, old.resources, old.quests })
		T.eq(info.migratedFrom, nil, "not a migration")
		-- present sections are kept as they are (their owners shape them)
		local kept = { v = 1, dayId = 20776, cycle = { number = 2, n = 3, missed = 1, lastDayId = 20776 } }
		document = Schema.read({ version = 4, currencies = { coins = 0 }, items = {}, daily = Schema.deepCopy(kept), boosts = { v = 1, Wealth = { tier = 1, remaining = 900 } } }, 1)
		T.eq(document.daily, kept)
		T.eq(document.boosts.Wealth, { tier = 1, remaining = 900 })
		-- a section that is not a table is corruption, like the others
		T.eq(select(2, Schema.read({ version = 4, currencies = { coins = 0 }, items = {}, shop = "x" }, 1)), "Corrupt")
		-- a server without Phase 3 keeps unknown sections: reading never drops a key it does not know
		document = Schema.read({ version = 4, currencies = { coins = 0 }, items = {}, futureSection = { a = 1 } }, 1)
		T.eq(document.futureSection, { a = 1 })
	end)

	T.test("Phase 3 sections survive transactions and saving; update and transact reach them", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 300)
		T.eq(s.Data.update(player, "shop", function(shop)
			shop.v, shop.dayId = 1, 20776
		end), true)
		T.eq({ s.Data.transact(player, { coins = 10 }, "boosts", function(boosts)
			boosts.v = 1
			boosts.Wealth = { tier = 1, remaining = 1800 }
		end) }, { true })
		T.eq({ s.Data.transact(player, { coins = 5 }, "abilities", function() end) }, { true })
		T.eq(s.Data.getSection(player, "shop"), { v = 1, dayId = 20776 }, "a transaction on another section leaves it alone")
		-- Potion time runs while online (Economy/BoostService, contract 5.3): exactly the virtual seconds played.
		s.env.advance(6)
		T.eq(s.Data.getSection(player, "boosts"), { v = 1, Wealth = { tier = 1, remaining = 1794 } })
		T.eq(s.Data.flush(player), true)
		T.eq(s.store.data[KEY].shop, { v = 1, dayId = 20776 })
		T.eq(type(s.store.data[KEY].daily), "table")
		T.eq(s.store.data[KEY].boosts.v, 1)
		T.eq(s.store.data[KEY].boosts.Wealth.tier, 1)
		T.eq(s.store.data[KEY].currencies.coins, 285)
		local atExit = s.Data.getSection(player, "boosts")
		s.env.removePlayer(player) -- the final save takes its snapshot now
		s.env.advance(1)
		T.eq(s.store.data[KEY].boosts, atExit, "saved exactly as it was when the player left")
		local again = s.env.addPlayer(1)
		T.eq(s.Data.getSection(again, "boosts").Wealth, atExit.Wealth, "nothing restored on reconnect")
	end)

	T.test("exchange: pays, grants and changes a section together; a veto or bad input changes nothing", function()
		local s = setup()
		local player = s.env.addPlayer(1)
		s.Data.addCoins(player, 500)
		local function state()
			return { s.Data.getCoins(player), s.Data.getResource(player, "WealthBasic"), s.Data.getResource(player, "ReforgeCrystal"), s.Data.getSection(player, "shop").bought }
		end
		local function buy(shop)
			shop.bought = (shop.bought or 0) + 1
		end
		T.eq({ s.Data.exchange(player, { coins = 10 }, { resources = { WealthBasic = 1 } }, "shop", buy) }, { true })
		T.eq(state(), { 490, 1, 0, 1 })
		local refused = {
			{ { coins = 491 }, { resources = { WealthBasic = 1 } }, buy, "InsufficientCoins" },
			{ { coins = 1 }, { resources = { WealthBasic = 0 } }, buy, "InvalidGain" },
			{ { coins = 1 }, { coins = -5 }, buy, "InvalidGain" },
			{ { coins = 1 }, { gems = 1 }, buy, "InvalidGain" },
			{ { coins = 1 }, "free", buy, "InvalidGain" },
			{ { coins = 1 }, { coins = 1 }, function(shop)
				shop.bought = 99
				return false, "OutOfStock"
			end, "OutOfStock" },
			{ { coins = 1 }, { coins = 1 }, function(shop)
				shop.bought = 99
				return false
			end, "Vetoed" },
			{ { coins = 1 }, { coins = 1 }, function()
				error("boom")
			end, "MutatorFailed" },
		}
		for index, case in refused do
			T.eq({ s.Data.exchange(player, case[1], case[2], "shop", case[3]) }, { false, case[4] }, `case {index}`)
			T.eq(state(), { 490, 1, 0, 1 }, `case {index}: nothing changed`)
		end
		-- a grant with no cost and no section (daily rewards use it with their section)
		T.eq({ s.Data.exchange(player, {}, { coins = 25, resources = { ReforgeCrystal = 1 } }) }, { true })
		T.eq(state(), { 515, 1, 1, 1 })
		-- the mutator returning nothing (or true) is a success
		T.eq({ s.Data.exchange(player, {}, { coins = 1 }, "shop", function() end) }, { true })
		T.eq(s.Data.getCoins(player), 516)
	end)

	T.test("exchange is refused in a session that is never saved", function()
		local env = T.env()
		env.world.config.isStudio = true
		env.buildWorld()
		local store = env.dataStore()
		store.data[KEY] = v2(0)
		store.failing = true
		env.startServer()
		local Data = env.server("PlayerDataService")
		local player = env.addPlayer(1)
		env.advance(5)
		T.eq(Data.isPersistent(player), false)
		Data.addCoins(player, 100)
		T.eq({ Data.exchange(player, { coins = 10 }, { resources = { WealthBasic = 1 } }) }, { false, "NotPersistent" })
		T.eq({ Data.getCoins(player), Data.getResource(player, "WealthBasic") }, { 100, 0 })
	end)
end
