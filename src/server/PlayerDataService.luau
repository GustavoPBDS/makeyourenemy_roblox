-- Persistent player data: the only module that touches the DataStore and the
-- only way to read or change a player's saved data.
--
-- Session lock (protocol in Data/SessionStore, document in Data/ProfileSchema):
--   * A profile is loaded by taking its lock with a session id unique to that
--     load. While it is locked, no other server or session can load it.
--   * The lock is renewed by every save (autosave runs even with nothing to
--     save) and freed by the last save, in the same write as the data.
--   * Every write first checks that the lock is still ours. If it is not, this
--     session stops for good: no more changes, no more writes, player removed.
--   * A profile that cannot be loaded safely is never replaced by a default one.
--     Outside Studio the player is removed with a message; in Studio only, the
--     session continues without saving.
--
-- Saving is hybrid: a periodic autosave as the safety net, plus priority saves
-- requested by important events (requestSave / flush), coalesced and spaced out.
-- One save per profile at a time; changes made while a save is in flight are
-- tracked by revision and go out in the next one.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local ProfileSchema = require(script.Parent.Data.ProfileSchema)
local SessionStore = require(script.Parent.Data.SessionStore)

local MODULE = "PlayerDataService"
local Settings = GameConfig.Data
local IS_STUDIO = RunService:IsStudio()
local SAVE_ATTEMPTS = if IS_STUDIO then 1 else Settings.Retries -- per periodic save
local SCHEDULER_STEP = 1 -- seconds between checks for due saves
local WAIT_STEP = 0.25 -- polling step while waiting on another operation
local BACKOFF_JITTER = 0.25 -- up to +25% on every retry delay
local MAX_ID_LENGTH = 100 -- item and receipt ids

-- Shown by Player:Kick. Clear, friendly, and safe to show to anyone.
local KICK_MESSAGES = {
	LoadFailed = "We couldn't load your data, so we closed this session to keep your progress safe. Please rejoin in a moment.",
	Locked = "Your data is still being saved by another server. Please wait a few seconds and rejoin.",
	Corrupt = "There is a problem with your saved data. Please rejoin later. If it keeps happening, contact the developers.",
	NewerVersion = "This server is running an older version of the game. Please rejoin to get an updated server.",
	LockLost = "Your data was opened on another server, so we closed this session. Please rejoin.",
}

type Profile = {
	player: Player,
	userId: number,
	key: string,
	sessionId: string,
	userIds: { number }?, -- tags the key with its owner (data removal requests)
	data: any, -- the document (ProfileSchema), without the session field
	persistent: boolean, -- false: Studio-only session that is never saved
	active: boolean, -- false once the lock is lost: nothing may change or be written
	ending: boolean, -- the final save was requested
	released: boolean, -- the final save was confirmed
	saving: boolean,
	revision: number, -- bumped by every change
	savedRevision: number, -- newest revision confirmed in the DataStore
	priorityRevision: number, -- newest revision someone asked to save soon
	priorityAt: number?, -- when the pending priority save may start
	nextAutosaveAt: number,
	lastSaveAt: number,
	failures: number, -- consecutive failed saves (drives the backoff)
	saveCount: number,
}

local PlayerDataService = {}
local profiles: { [Player]: Profile } = {}
local finalizing = 0 -- final saves in progress (players who left, or shutdown)
local closing = false
local closingDeadline = math.huge
local store: any = nil -- DataStore, or false when unavailable
local rng = Random.new()

---------------------------------------------------------------- DataStore access
local function getStore()
	if store == nil then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(Settings.StoreName)
		end)
		store = if ok then result else false
		if not ok then
			Log.error("DATA_STORE_UNAVAILABLE", MODULE, { operation = "GetDataStore", reason = tostring(result) })
		end
	end
	return store or nil
end

local function keyFor(userId: number): string
	return "u_" .. userId
end

-- Waits while the server has no UpdateAsync budget left (never during shutdown).
local function waitForBudget()
	local waited = 0
	while not closing and waited < Settings.BudgetMaxWait do
		local ok, budget = pcall(function()
			return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
		end)
		if not ok or budget >= 1 then
			return
		end
		waited += task.wait(1)
	end
end

-- Exponential backoff with jitter, capped.
local function backoff(attempt: number): number
	local delay = math.min(Settings.MaxRetryDelay, Settings.RetryDelay * 2 ^ (attempt - 1))
	return delay * (1 + rng:NextNumber() * BACKOFF_JITTER)
end

-- Sleeps `seconds`, but only briefly once the server is shutting down.
local function pause(seconds: number)
	local slept = 0
	while slept < seconds and not (closing and slept >= 1) do
		slept += task.wait(math.min(1, seconds - slept))
	end
end

local function expired(deadline: number): boolean
	return os.clock() >= deadline or (closing and os.clock() >= closingDeadline)
end

---------------------------------------------------------------- saving
local function loseLock(profile: Profile)
	if not profile.active then
		return
	end
	profile.active = false
	Log.error("DATA_LOCK_LOST", MODULE, { operation = "save", userId = profile.userId, unsavedChanges = profile.revision - profile.savedRevision })
	if profile.player:IsDescendantOf(Players) then
		profile.player:Kick(KICK_MESSAGES.LockLost)
	end
end

-- One logical save: a snapshot taken now, written with retries. Yields.
-- Returns "Saved", "LockLost" or "Failed". Never reports success before the
-- DataStore confirmed the write.
local function persist(profile: Profile, release: boolean, maxAttempts: number, deadline: number): string
	local dataStore = getStore()
	if not dataStore then
		return "Failed"
	end
	local revision = profile.revision
	local snapshot = ProfileSchema.deepCopy(profile.data)
	local storable, where = ProfileSchema.checkStorable(snapshot)
	if not storable then
		Log.error("DATA_UNSTORABLE", MODULE, { operation = "save", userId = profile.userId, reason = where })
		return "Failed"
	end
	profile.saveCount += 1
	local saveToken = `{profile.sessionId}:{profile.saveCount}` -- same token for every retry of this snapshot
	local attempt = 0
	while true do
		attempt += 1
		waitForBudget()
		local status, reason = SessionStore.write(dataStore, profile.key, profile.sessionId, snapshot, release, saveToken, profile.userIds)
		if status == "Saved" then
			profile.savedRevision = math.max(profile.savedRevision, revision)
			return "Saved"
		elseif status == "LockLost" then
			return "LockLost"
		end
		if attempt >= maxAttempts or expired(deadline) then
			Log.error("DATA_SAVE_FAILED", MODULE, {
				operation = if release then "finalSave" else "save",
				userId = profile.userId,
				attempts = attempt,
				reason = tostring(reason),
			})
			return "Failed"
		end
		pause(backoff(attempt))
	end
end

-- Serialised per profile: a second request waits for the one in flight.
local function save(profile: Profile, release: boolean): string
	while profile.saving do
		task.wait(WAIT_STEP)
	end
	if not profile.persistent or not profile.active or profile.released then
		return "Skipped"
	end
	profile.saving = true
	local status
	if release then
		status = persist(profile, true, math.huge, os.clock() + Settings.FinalSaveWindow)
	else
		status = persist(profile, false, SAVE_ATTEMPTS, os.clock() + Settings.AutosaveInterval)
	end
	profile.saving = false

	local now = os.clock()
	if status == "Saved" then
		profile.lastSaveAt = now
		profile.failures = 0
		profile.nextAutosaveAt = now + Settings.AutosaveInterval
		profile.released = release
		-- Changes flagged as important while this save was in flight still need their own.
		profile.priorityAt = if profile.savedRevision >= profile.priorityRevision then nil else now + Settings.PrioritySaveDelay
	elseif status == "LockLost" then
		loseLock(profile)
	else
		profile.failures += 1
		local retryAt = now + backoff(profile.failures)
		profile.nextAutosaveAt = retryAt
		if profile.priorityAt then
			profile.priorityAt = retryAt
		end
	end
	return status
end

-- Last save of a session: writes the data and frees the lock in one request.
-- Keeps retrying for FinalSaveWindow (ShutdownSaveTimeout while closing).
local function endSession(profile: Profile)
	if profile.ending then
		return
	end
	profile.ending = true
	if not profile.persistent or not profile.active then
		return
	end
	finalizing += 1
	local status = save(profile, true)
	if status == "Failed" then
		-- The lock stays until it expires; changes since the last confirmed save are lost.
		Log.error("DATA_FINAL_SAVE_ABANDONED", MODULE, { operation = "endSession", userId = profile.userId, unsavedChanges = profile.revision - profile.savedRevision })
	end
	finalizing -= 1
end

---------------------------------------------------------------- loading
local function newProfile(player: Player, sessionId: string, document: any, persistent: boolean): Profile
	local now = os.clock()
	return {
		player = player,
		userId = player.UserId,
		key = keyFor(player.UserId),
		sessionId = sessionId,
		userIds = if player.UserId > 0 then { player.UserId } else nil,
		data = document,
		persistent = persistent,
		active = true,
		ending = false,
		released = false,
		saving = false,
		revision = 0,
		savedRevision = 0,
		priorityRevision = 0,
		priorityAt = nil,
		-- Spread out so players who joined together do not all save in the same second.
		nextAutosaveAt = now + Settings.AutosaveInterval * (0.5 + 0.5 * rng:NextNumber()),
		lastSaveAt = now,
		failures = 0,
		saveCount = 0,
	}
end

-- Best effort: frees a lock this load may have taken without being able to use it.
local function releaseQuietly(dataStore: any, key: string, sessionId: string, userIds: { number }?)
	for attempt = 1, Settings.Retries do
		if SessionStore.release(dataStore, key, sessionId, userIds) then
			return
		end
		pause(backoff(attempt))
	end
end

local function load(player: Player)
	local sessionId = HttpService:GenerateGUID(false)
	local key = keyFor(player.UserId)
	local userIds = if player.UserId > 0 then { player.UserId } else nil
	local dataStore = getStore()
	local deadline = os.clock() + Settings.LoadTimeout
	local outcome: SessionStore.AcquireResult = { status = "Error", reason = "DataStoreUnavailable" }
	local mayHoldLock = false -- a request that raised may still have written our lock
	local attempt = 0

	while dataStore do
		attempt += 1
		waitForBudget()
		outcome = SessionStore.acquire(dataStore, key, sessionId, Settings.LockExpiry, userIds)
		if outcome.status ~= "Error" then
			mayHoldLock = false -- once the store answers, we know whether the lock is ours
		elseif not SessionStore.wasRejected(outcome.reason) then
			mayHoldLock = true -- a failed request may still have written our lock
		end -- a refused request (no API access) wrote nothing: nothing to release for it
		if outcome.status ~= "Error" and outcome.status ~= "Locked" then
			break -- Acquired, or unreadable data that waiting will not fix
		end
		if not player:IsDescendantOf(Players) then
			break
		end
		if outcome.status == "Error" and IS_STUDIO and attempt >= SAVE_ATTEMPTS then
			break -- no API access in Studio: do not hold the developer for a minute
		end
		local remaining = deadline - os.clock()
		if remaining <= 0 then
			break
		end
		-- The last attempt happens right at the deadline, so the whole window is used.
		pause(math.min(remaining, if outcome.status == "Locked" then Settings.LockRetryDelay else backoff(attempt)))
	end

	local present = player:IsDescendantOf(Players)
	if outcome.status == "Acquired" then
		if not present then -- left while loading: give the lock back untouched
			releaseQuietly(dataStore, key, sessionId, userIds)
			return
		end
		if outcome.migratedFrom then
			Log.info("DATA_MIGRATED", MODULE, { userId = player.UserId, from = outcome.migratedFrom, to = ProfileSchema.VERSION })
		end
		if outcome.tookOver then
			Log.warn("DATA_LOCK_TAKEN_OVER", MODULE, { userId = player.UserId, reason = "PreviousSessionExpired" })
		end
		for _, repair in outcome.repairs or {} do
			Log.warn("DATA_REPAIRED", MODULE, { userId = player.UserId, repair = repair })
		end
		profiles[player] = newProfile(player, sessionId, outcome.document, true)
		return
	end

	if mayHoldLock and dataStore then
		task.spawn(releaseQuietly, dataStore, key, sessionId, userIds)
	end
	if not present then
		return
	end
	Log.error("DATA_LOAD_FAILED", MODULE, {
		operation = "acquire",
		userId = player.UserId,
		status = outcome.status,
		attempts = attempt,
		reason = tostring(outcome.reason or outcome.lockAge or ""),
	})
	if IS_STUDIO then
		-- Development only: play with an empty profile that is never written anywhere.
		Log.warn("DATA_SESSION_ONLY", MODULE, { userId = player.UserId, reason = outcome.status })
		profiles[player] = newProfile(player, sessionId, ProfileSchema.newDocument(os.time()), false)
	else
		player:Kick(KICK_MESSAGES[outcome.status] or KICK_MESSAGES.LoadFailed)
	end
end

---------------------------------------------------------------- internal helpers
-- The profile, if it may be read and changed right now.
local function getProfile(player: Player): Profile?
	local profile = profiles[player]
	if profile and profile.active and not profile.ending then
		return profile
	end
	return nil
end

local function requestPriority(profile: Profile)
	profile.priorityRevision = profile.revision
	if not profile.priorityAt then
		profile.priorityAt = os.clock() + Settings.PrioritySaveDelay -- nearby changes share one save
	end
end

-- Records that the profile changed. `important` also asks for a save soon.
local function changed(profile: Profile, important: boolean?)
	profile.revision += 1
	if important then
		requestPriority(profile)
	end
end

local function isId(value: any): boolean
	return type(value) == "string" and value ~= "" and #value <= MAX_ID_LENGTH
end

---------------------------------------------------------------- public API: state
-- Non-yielding. True once the profile is loaded and usable.
function PlayerDataService.isReady(player: Player): boolean
	return getProfile(player) ~= nil
end

-- Yields until the load finished. False if the player left or could not be loaded.
function PlayerDataService.waitUntilReady(player: Player): boolean
	while not profiles[player] and player:IsDescendantOf(Players) do
		task.wait(0.1)
	end
	return getProfile(player) ~= nil
end

-- False for the Studio-only session that is never saved (and while not ready).
function PlayerDataService.isPersistent(player: Player): boolean
	local profile = getProfile(player)
	return profile ~= nil and profile.persistent
end

---------------------------------------------------------------- public API: reads
function PlayerDataService.getCoins(player: Player): number?
	local profile = getProfile(player)
	return profile and profile.data.currencies.coins
end

function PlayerDataService.hasItem(player: Player, itemId: string): boolean
	local profile = getProfile(player)
	return profile ~= nil and profile.data.items[itemId] == true
end

-- Unlocked item ids, sorted. Empty while not ready.
function PlayerDataService.getItemIds(player: Player): { string }
	local profile = getProfile(player)
	local ids = {}
	if profile then
		for itemId in profile.data.items do
			table.insert(ids, itemId)
		end
		table.sort(ids)
	end
	return ids
end

function PlayerDataService.getDropMisses(player: Player, itemId: string): number
	local profile = getProfile(player)
	return (profile and profile.data.dropMisses[itemId]) or 0
end

-- Amount of one stackable resource (0 if none or not ready).
function PlayerDataService.getResource(player: Player, resourceId: string): number
	local profile = getProfile(player)
	return (profile and isId(resourceId) and profile.data.resources[resourceId]) or 0
end

-- A copy of every stackable resource the player holds.
function PlayerDataService.getResources(player: Player): { [string]: number }
	local profile = getProfile(player)
	return if profile then table.clone(profile.data.resources) else {}
end

function PlayerDataService.hasReceipt(player: Player, receiptId: string): boolean
	local profile = getProfile(player)
	return profile ~= nil and profile.data.receipts[receiptId] ~= nil
end

-- A copy of one reserved section (progression, abilities, relics, mastery, awakening).
function PlayerDataService.getSection(player: Player, section: string): any
	local profile = getProfile(player)
	if not profile or not table.find(ProfileSchema.RESERVED_SECTIONS, section) then
		return nil
	end
	return ProfileSchema.deepCopy(profile.data[section])
end

-- A copy of the whole document, for debugging and tests. Changing it changes nothing.
function PlayerDataService.getSnapshot(player: Player): any
	local profile = getProfile(player)
	return profile and ProfileSchema.deepCopy(profile.data)
end

---------------------------------------------------------------- public API: changes
-- None of these yield, so each one is atomic. All return a failure value and
-- change nothing when the profile is not usable or an argument is invalid.

-- Returns the new total, or nil.
function PlayerDataService.addCoins(player: Player, amount: number): number?
	local profile = getProfile(player)
	local whole = ProfileSchema.toAmount(amount)
	if not profile or not whole or whole < 1 then
		return nil
	end
	local currencies = profile.data.currencies
	currencies.coins = math.min(ProfileSchema.MAX_AMOUNT, currencies.coins + whole)
	changed(profile)
	return currencies.coins
end

-- Takes `amount` coins if the player has them. The balance never goes below zero.
function PlayerDataService.spendCoins(player: Player, amount: number): boolean
	local profile = getProfile(player)
	local whole = ProfileSchema.toAmount(amount)
	if not profile or not whole or whole < 1 or profile.data.currencies.coins < whole then
		return false
	end
	profile.data.currencies.coins -= whole
	changed(profile, true)
	return true
end

-- True only if the item was newly unlocked. Asks for a priority save.
function PlayerDataService.unlockItem(player: Player, itemId: string): boolean
	local profile = getProfile(player)
	if not profile or not isId(itemId) or profile.data.items[itemId] then
		return false
	end
	profile.data.items[itemId] = true
	changed(profile, true)
	return true
end

-- ADMINISTRATION ONLY: takes an unlocked item back. True only if it was owned.
-- Asks for a priority save.
function PlayerDataService.removeItem(player: Player, itemId: string): boolean
	local profile = getProfile(player)
	if not profile or not isId(itemId) or not profile.data.items[itemId] then
		return false
	end
	profile.data.items[itemId] = nil
	changed(profile, true)
	return true
end

local resourceListeners: { (player: Player, resourceId: string, total: number) -> () } = {}

local function setResource(profile: Profile, resourceId: string, total: number)
	profile.data.resources[resourceId] = if total > 0 then total else nil
	for _, listener in resourceListeners do
		task.spawn(listener, profile.player, resourceId, total)
	end
end

-- Called with (player, resourceId, newTotal) after every resource change.
function PlayerDataService.onResourceChanged(callback: (player: Player, resourceId: string, total: number) -> ())
	table.insert(resourceListeners, callback)
end

-- Adds a stackable resource. Returns the new total, or nil. Asks for a priority save.
function PlayerDataService.addResource(player: Player, resourceId: string, amount: number): number?
	local profile = getProfile(player)
	local whole = ProfileSchema.toAmount(amount)
	if not profile or not isId(resourceId) or not whole or whole < 1 then
		return nil
	end
	local total = math.min(ProfileSchema.MAX_AMOUNT, (profile.data.resources[resourceId] or 0) + whole)
	setResource(profile, resourceId, total)
	changed(profile, true)
	return total
end

-- Takes `amount` of a resource if the player has it; never below zero. Asks for a priority save.
function PlayerDataService.spendResource(player: Player, resourceId: string, amount: number): boolean
	local profile = getProfile(player)
	local whole = ProfileSchema.toAmount(amount)
	if not profile or not isId(resourceId) or not whole or whole < 1 or (profile.data.resources[resourceId] or 0) < whole then
		return false
	end
	setResource(profile, resourceId, profile.data.resources[resourceId] - whole)
	changed(profile, true)
	return true
end

-- Checks a { coins?, resources = { [id] = amount }? } table: (coins, resources) or nil.
local function readAmounts(value: any): (number?, { [string]: number }?)
	if type(value) ~= "table" then
		return nil, nil
	end
	for key in value do
		if key ~= "coins" and key ~= "resources" then
			return nil, nil
		end
	end
	local coins = if value.coins == nil then 0 else ProfileSchema.toAmount(value.coins)
	if coins == nil or value.coins ~= nil and coins ~= value.coins then
		return nil, nil
	end
	local resources = value.resources or {}
	if type(resources) ~= "table" then
		return nil, nil
	end
	for resourceId, amount in resources do
		local whole = ProfileSchema.toAmount(amount)
		if not isId(resourceId) or whole == nil or whole < 1 or whole ~= amount then
			return nil, nil
		end
	end
	return coins, resources
end

-- Shared core of transact and exchange: pays `cost`, grants `gain`, applies
-- `mutate` to a reserved section, all together or nothing. `mutate` may veto by
-- returning (false, reason) when `veto` is set. Does not yield.
local function atomic(player: Player, operation: string, cost: any, gain: any, section: string?, mutate: ((data: any) -> any)?, important: boolean?, veto: boolean): (boolean, string?)
	local profile = getProfile(player)
	if not profile then
		return false, "NotReady"
	elseif not profile.persistent then
		return false, "NotPersistent"
	elseif (section == nil) ~= (mutate == nil) then
		return false, "InvalidCost"
	elseif section ~= nil and not table.find(ProfileSchema.RESERVED_SECTIONS, section) then
		return false, "UnknownSection"
	end
	local coins, resources = readAmounts(cost)
	if coins == nil or resources == nil then
		return false, "InvalidCost"
	end
	local gainCoins, gainResources = readAmounts(if gain == nil then {} else gain)
	if gainCoins == nil or gainResources == nil then
		return false, "InvalidGain"
	end
	if profile.data.currencies.coins < coins then
		return false, "InsufficientCoins"
	end
	for resourceId, amount in resources do
		if (profile.data.resources[resourceId] or 0) < amount then
			return false, "InsufficientResource"
		end
	end
	if section and mutate then
		local backup = ProfileSchema.deepCopy(profile.data[section])
		local ok, result, reason = pcall(mutate, profile.data[section])
		local storable, where = true, nil
		if ok and veto and result == false then
			profile.data[section] = backup
			return false, if type(reason) == "string" then reason else "Vetoed"
		end
		if ok then
			storable, where = ProfileSchema.checkStorable(profile.data[section], section)
		end
		if not ok or not storable then
			profile.data[section] = backup
			Log.warn("DATA_UPDATE_REJECTED", MODULE, { operation = operation, section = section, userId = profile.userId, reason = tostring(if ok then where else result) })
			return false, if ok then "NotStorable" else "MutatorFailed"
		end
	end
	profile.data.currencies.coins = math.min(ProfileSchema.MAX_AMOUNT, profile.data.currencies.coins - coins + gainCoins)
	for resourceId, amount in resources do
		setResource(profile, resourceId, profile.data.resources[resourceId] - amount)
	end
	for resourceId, amount in gainResources do
		setResource(profile, resourceId, math.min(ProfileSchema.MAX_AMOUNT, (profile.data.resources[resourceId] or 0) + amount))
	end
	changed(profile, important ~= false)
	return true, nil
end

-- One atomic change: pays `cost` = { coins?, resources = { [id] = amount }? } and
-- applies `mutate` to a reserved section, all together or nothing at all. Does
-- not yield. Refused in a session that is never saved: a persistent resource is
-- never spent where the result cannot be kept. Returns (true) or (false, reason):
-- "NotReady", "NotPersistent", "InvalidCost", "InsufficientCoins",
-- "InsufficientResource", "UnknownSection", "MutatorFailed", "NotStorable".
-- Success is a change in memory: call flush() before telling the player it is done.
function PlayerDataService.transact(player: Player, cost: any, section: string?, mutate: ((data: any) -> ())?, important: boolean?): (boolean, string?)
	return atomic(player, "transact", cost, nil, section, mutate, important, false)
end

-- Like transact, and also grants `gain` = { coins?, resources? } in the same change
-- (Phase 3 contract 8.2: shop purchases, daily rewards). `mutate` may refuse the
-- whole operation by returning (false, reason): nothing changes and that reason
-- is returned ("Vetoed" when it gives none). Extra reason: "InvalidGain".
-- Resource ids are not checked against the catalog here (ResourceService owns it).
function PlayerDataService.exchange(player: Player, cost: any, gain: any, section: string?, mutate: ((data: any) -> any)?, important: boolean?): (boolean, string?)
	return atomic(player, "exchange", cost, gain, section, mutate, important, true)
end

-- Pity counter of one item; nil or 0 clears it.
function PlayerDataService.setDropMisses(player: Player, itemId: string, misses: number?): boolean
	local profile = getProfile(player)
	local whole = if misses == nil then 0 else ProfileSchema.toAmount(misses)
	if not profile or not isId(itemId) or not whole then
		return false
	end
	profile.data.dropMisses[itemId] = if whole > 0 then whole else nil
	changed(profile)
	return true
end

-- The way future systems change a reserved section. `mutate(section)` edits the
-- table it receives and must not yield. If it raises, or leaves something the
-- DataStore cannot save, the section is restored and (false, reason) returned.
function PlayerDataService.update(player: Player, section: string, mutate: (data: any) -> (), important: boolean?): (boolean, string?)
	local profile = getProfile(player)
	if not profile then
		return false, "NotReady"
	elseif not table.find(ProfileSchema.RESERVED_SECTIONS, section) then
		return false, "UnknownSection"
	end
	local backup = ProfileSchema.deepCopy(profile.data[section])
	local ok, problem = pcall(mutate, profile.data[section])
	local storable, where = true, nil
	if ok then
		storable, where = ProfileSchema.checkStorable(profile.data[section], section)
	end
	if not ok or not storable then
		profile.data[section] = backup
		Log.warn("DATA_UPDATE_REJECTED", MODULE, { operation = "update", section = section, userId = profile.userId, reason = tostring(if ok then where else problem) })
		return false, if ok then "NotStorable" else "MutatorFailed"
	end
	changed(profile, important)
	return true, nil
end

---------------------------------------------------------------- public API: saving
-- Asks for a save soon (important events). Does not yield and never touches the
-- DataStore itself: nearby requests share one save, spaced by MinSaveInterval.
function PlayerDataService.requestSave(player: Player)
	local profile = getProfile(player)
	if profile and profile.persistent then
		requestPriority(profile)
	end
end

-- Yields until everything changed so far is confirmed in the DataStore.
-- True only on confirmation; false on timeout, lost lock, or a session that is
-- not saved at all.
function PlayerDataService.flush(player: Player, timeout: number?): boolean
	local profile = getProfile(player)
	if not profile or not profile.persistent then
		return false
	end
	local target = profile.revision
	if profile.savedRevision < target then
		profile.priorityRevision = math.max(profile.priorityRevision, target)
		profile.priorityAt = os.clock() -- someone is waiting: no coalescing delay
	end
	local deadline = os.clock() + (timeout or Settings.FlushTimeout)
	while profile.savedRevision < target and profile.active and os.clock() < deadline do
		task.wait(WAIT_STEP)
	end
	return profile.savedRevision >= target
end

-- Grants something exactly once per receipt (future Robux purchases).
-- `grant()` applies the benefit through this module and must not yield. The
-- receipt is recorded with it, and true is returned only after both are
-- confirmed in the DataStore. A receipt already recorded is not granted again.
-- On false the caller must treat the purchase as not processed yet.
function PlayerDataService.applyReceipt(player: Player, receiptId: string, grant: () -> ()): boolean
	local profile = getProfile(player)
	if not profile or not profile.persistent or not isId(receiptId) then
		return false
	end
	if profile.data.receipts[receiptId] == nil then
		local backup, revision = ProfileSchema.deepCopy(profile.data), profile.revision
		local ok, problem = pcall(grant)
		if not ok then
			profile.data, profile.revision = backup, revision
			Log.error("DATA_RECEIPT_FAILED", MODULE, { operation = "grant", userId = profile.userId, reason = tostring(problem) })
			return false
		end
		profile.data.receipts[receiptId] = os.time()
		changed(profile, true)
	end
	return PlayerDataService.flush(player)
end

---------------------------------------------------------------- lifecycle
Players.PlayerAdded:Connect(load)
for _, player in Players:GetPlayers() do
	task.spawn(load, player)
end

Players.PlayerRemoving:Connect(function(player)
	local profile = profiles[player]
	profiles[player] = nil
	if profile then
		endSession(profile)
	end
end)

-- Starts the saves that are due: autosave (which also renews the lock) and priority saves.
task.spawn(function()
	while true do
		task.wait(SCHEDULER_STEP)
		local now = os.clock()
		for _, profile in profiles do
			if profile.persistent and profile.active and not profile.ending and not profile.saving then
				local priorityDue = profile.priorityAt and math.max(profile.priorityAt, profile.lastSaveAt + Settings.MinSaveInterval)
				if now >= profile.nextAutosaveAt or (priorityDue and now >= priorityDue) then
					task.spawn(save, profile, false)
				end
			end
		end
	end
end)

game:BindToClose(function()
	closing = true
	closingDeadline = os.clock() + Settings.ShutdownSaveTimeout
	for _, profile in profiles do
		task.spawn(endSession, profile)
	end
	while finalizing > 0 and os.clock() < closingDeadline + 1 do
		task.wait(WAIT_STEP)
	end
end)

return PlayerDataService
