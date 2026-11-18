-- The DataStore protocol for player documents: a session lock stored inside the
-- document itself. Every operation is ONE UpdateAsync, so reading the lock and
-- writing are atomic. This module knows nothing about players or scheduling;
-- retries, timing and what to do with each outcome belong to PlayerDataService.
--
-- Lock: document.session = { id, at }. `id` is unique per load of a profile (not
-- per server); `at` is os.time() of the last write by the owner. A lock whose
-- `at` is older than `lockExpiry` belongs to a session that stopped renewing it
-- (crashed server) and may be taken over.
--
-- UpdateAsync rules followed here: callbacks never yield, and may run more than
-- once (conflict), so each one starts by clearing the result it reports and
-- depends only on the stored value it was given.
-- A request that raises may still have written ("a failed write doesn't
-- guarantee it didn't occur"), so both operations are safe to repeat: acquire
-- recognises its own lock id, write recognises its own save token.
local ProfileSchema = require(script.Parent.ProfileSchema)

local SessionStore = {}

-- DataStore error codes that refuse a request before it reaches the data, so it
-- cannot have written anything. 403: Studio without API access.
local REJECTED_CODES = { ["403"] = true }

-- True if `reason` (an "Error" from acquire) says the request was refused
-- outright: unlike a timeout or an internal error, it certainly wrote nothing.
function SessionStore.wasRejected(reason: string?): boolean
	local code = type(reason) == "string" and string.match(reason, "^%s*(%d+):") or nil
	return code ~= nil and REJECTED_CODES[code] == true
end

export type AcquireResult = {
	status: string, -- "Acquired" | "Locked" | "Corrupt" | "NewerVersion" | "Error"
	document: any?, -- Acquired: the document, without the session field
	isNew: boolean?,
	migratedFrom: number?,
	repairs: { string }?,
	tookOver: boolean?, -- Acquired over an abandoned lock of another session
	lockAge: number?, -- Locked: seconds since the owner last renewed it
	reason: string?, -- Error: what the DataStore said
}

-- Tries to take the session lock and read the document, migrating it if needed.
-- Nothing is written unless the lock is acquired, so a document that cannot be
-- read (Corrupt, NewerVersion) or is locked is left exactly as it was.
function SessionStore.acquire(dataStore: any, key: string, sessionId: string, lockExpiry: number, userIds: { number }?): AcquireResult
	local result: AcquireResult? = nil
	local ok, problem = pcall(function()
		dataStore:UpdateAsync(key, function(raw)
			result = nil
			local now = os.time()
			local document, reason, info = ProfileSchema.read(raw, now)
			if not document then
				result = { status = reason :: string }
				return nil
			end
			local lock = document.session
			local foreign = lock ~= nil and lock.id ~= sessionId
			if foreign and math.abs(now - lock.at) < lockExpiry then
				result = { status = "Locked", lockAge = now - lock.at }
				return nil
			end
			document.session = { id = sessionId, at = now }
			result = {
				status = "Acquired",
				document = document,
				isNew = info.isNew,
				migratedFrom = info.migratedFrom,
				repairs = info.repairs,
				tookOver = foreign,
			}
			return document, userIds
		end)
	end)
	if not ok or not result then
		return { status = "Error", reason = tostring(problem) }
	end
	local acquired = result :: AcquireResult
	if acquired.document then
		acquired.document.session = nil -- the lock lives in the store, not in memory
	end
	return acquired
end

-- Writes `document` if, and only if, this session still holds the lock.
-- `release` = true also frees the lock (the last write of a session).
-- `saveToken` identifies this save: if an earlier attempt already landed, the
-- repeat is recognised and nothing is written twice. `document` is modified
-- (session, meta) and must be a private snapshot.
-- Returns "Saved", "LockLost" (another session owns the profile: stop writing)
-- or ("Error", reason).
function SessionStore.write(dataStore: any, key: string, sessionId: string, document: any, release: boolean, saveToken: string, userIds: { number }?): (string, string?)
	local status: string? = nil
	local ok, problem = pcall(function()
		dataStore:UpdateAsync(key, function(raw)
			status = nil
			if type(raw) ~= "table" then
				status = "LockLost"
				return nil
			end
			if type(raw.meta) == "table" and raw.meta.saveToken == saveToken then
				status = "Saved" -- this very save already reached the store
				return nil
			end
			local lock = raw.session
			if type(lock) ~= "table" or lock.id ~= sessionId then
				status = "LockLost"
				return nil
			end
			local now = os.time()
			document.session = if release then nil else { id = sessionId, at = now }
			document.meta.updatedAt = now
			document.meta.saveToken = saveToken
			status = "Saved"
			return document, userIds
		end)
	end)
	if not ok or not status then
		return "Error", tostring(problem)
	end
	return status :: string, nil
end

-- Frees the lock without touching the data, if this session holds it. Used when
-- a load is given up (player left, or the acquire may have landed unnoticed).
-- Returns true if the request went through (whether or not there was a lock).
function SessionStore.release(dataStore: any, key: string, sessionId: string, userIds: { number }?): boolean
	local ok = pcall(function()
		dataStore:UpdateAsync(key, function(raw)
			if type(raw) ~= "table" or type(raw.session) ~= "table" or raw.session.id ~= sessionId then
				return nil
			end
			raw.session = nil
			return raw, userIds
		end)
	end)
	return ok
end

return SessionStore
