-- The saved player document: its shape, how older versions are migrated and how
-- a stored value is checked. Pure functions (no services, no yields), so every
-- one of them is safe to call inside an UpdateAsync callback.
--
-- Document, version 2:
--   version     number
--   session     { id, at }?  session lock; owned by Data/SessionStore, absent in memory
--   currencies  { coins = number }
--   items       { [itemId] = true }            unlocked (non-starter) items
--   dropMisses  { [itemId] = number }          pity counters
--   progression, abilities, relics, mastery, awakening
--               {}  reserved for the progression systems; no rules defined yet
--   quests      { states = { [questId] = ... } }   quest progress; owned by QuestService
--   receipts    { [receiptId] = unix time }    purchases already granted
--   meta        { createdAt?, updatedAt, migratedFrom?, migratedAt?, saveToken? }
-- Fields this version does not know are kept as they are.
local ProfileSchema = {}

ProfileSchema.VERSION = 2
ProfileSchema.MAX_AMOUNT = 2 ^ 53 -- largest whole number a Luau number holds exactly
-- Sections that future systems fill through PlayerDataService.update.
ProfileSchema.RESERVED_SECTIONS = { "progression", "abilities", "relics", "mastery", "awakening", "quests" }

local MAX_DEPTH = 16

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end
ProfileSchema.isFinite = isFinite

function ProfileSchema.deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = ProfileSchema.deepCopy(item)
	end
	return copy
end

-- A whole amount in 0..MAX_AMOUNT, or nil if `value` is not a usable number.
function ProfileSchema.toAmount(value: any): number?
	if not isFinite(value) or value < 0 then
		return nil
	end
	return math.min(math.floor(value), ProfileSchema.MAX_AMOUNT)
end

function ProfileSchema.newDocument(now: number)
	return {
		version = ProfileSchema.VERSION,
		currencies = { coins = 0 },
		items = {},
		dropMisses = {},
		progression = {},
		abilities = {},
		relics = {},
		mastery = {},
		awakening = {},
		quests = {},
		receipts = {},
		meta = { createdAt = now, updatedAt = now },
	}
end

-- (true) if the DataStore can save `value`, else (false, where). Finite numbers,
-- strings, booleans and tables whose keys are all strings or form an array.
function ProfileSchema.checkStorable(value: any, path: string?, depth: number?): (boolean, string?)
	local where = path or "document"
	local kind = type(value)
	if kind == "string" or kind == "boolean" then
		return true, nil
	elseif kind == "number" then
		return isFinite(value), if isFinite(value) then nil else where .. " is not a finite number"
	elseif kind ~= "table" then
		return false, `{where} is a {typeof(value)}`
	elseif (depth or 0) > MAX_DEPTH then
		return false, where .. " is nested too deep"
	end
	local count, strings = 0, 0
	for key in value do
		count += 1
		if type(key) == "string" then
			strings += 1
		elseif type(key) ~= "number" then
			return false, `{where} has a {typeof(key)} key`
		end
	end
	if strings ~= 0 and strings ~= count then
		return false, where .. " mixes string and number keys"
	elseif strings == 0 and count ~= #value then
		return false, where .. " is an array with holes"
	end
	for key, item in value do
		local ok, reason = ProfileSchema.checkStorable(item, `{where}.{tostring(key)}`, (depth or 0) + 1)
		if not ok then
			return false, reason
		end
	end
	return true, nil
end

-- Each entry upgrades a document from that version to the next, in place.
-- Returns a reason code if the document cannot be read at all.
local MIGRATIONS: { [number]: (doc: any, now: number) -> string? } = {
	-- v1: { version, coins, items = { ids }, dropMisses, updatedAt }
	[1] = function(doc, now)
		if type(doc.coins) ~= "number" or type(doc.items) ~= "table" then
			return "Corrupt"
		end
		local items = {}
		for _, itemId in doc.items do
			if type(itemId) == "string" then
				items[itemId] = true
			end
		end
		doc.currencies = { coins = doc.coins }
		doc.items = items
		doc.meta = { updatedAt = doc.updatedAt, migratedFrom = 1, migratedAt = now }
		doc.coins = nil
		doc.updatedAt = nil
		doc.version = 2
		return nil
	end,
}

-- Brings a current-version document to a state the game can use. Structural
-- damage returns "Corrupt"; a bad leaf value is repaired and reported in `repairs`.
local function normalize(doc: any, now: number, repairs: { string }): string?
	if type(doc.currencies) ~= "table" then
		return "Corrupt"
	end
	local coins = doc.currencies.coins
	local cleanCoins = if coins == nil then 0 else ProfileSchema.toAmount(coins)
	if cleanCoins == nil then
		table.insert(repairs, `currencies.coins {tostring(coins)} -> 0`)
		cleanCoins = 0
	elseif coins ~= nil and cleanCoins ~= coins then
		table.insert(repairs, `currencies.coins {tostring(coins)} -> {cleanCoins}`)
	end
	doc.currencies.coins = cleanCoins

	if type(doc.items) ~= "table" then
		return "Corrupt"
	end
	local items = {}
	for key, value in doc.items do
		if type(key) == "string" and value == true then
			items[key] = true
		elseif type(key) == "number" and type(value) == "string" then
			items[value] = true -- array form
		else
			table.insert(repairs, `items[{tostring(key)}] dropped`)
		end
	end
	doc.items = items

	if doc.dropMisses == nil then
		doc.dropMisses = {}
	elseif type(doc.dropMisses) ~= "table" then
		return "Corrupt"
	end
	for key, value in doc.dropMisses do
		local misses = ProfileSchema.toAmount(value)
		if type(key) ~= "string" or misses == nil then
			table.insert(repairs, `dropMisses[{tostring(key)}] dropped`)
			doc.dropMisses[key] = nil
		else
			doc.dropMisses[key] = misses
		end
	end

	-- A section missing from a stored document was added by a newer version of
	-- the game (the latest: quests). It starts empty; no version bump is needed.
	for _, section in { "progression", "abilities", "relics", "mastery", "awakening", "quests", "receipts", "meta" } do
		if doc[section] == nil then
			doc[section] = {}
		elseif type(doc[section]) ~= "table" then
			return "Corrupt"
		end
	end
	if doc.meta.updatedAt == nil then
		doc.meta.updatedAt = now
	end

	local session = doc.session
	if session ~= nil and (type(session) ~= "table" or type(session.id) ~= "string" or not isFinite(session.at)) then
		table.insert(repairs, "unreadable session lock ignored")
		doc.session = nil
	end
	return nil
end

-- Stored value -> usable document. `raw` is consumed (changed in place).
-- Returns (document, nil, info) or (nil, reason):
--   "Corrupt"       not something this game wrote, or structurally damaged
--   "NewerVersion"  written by a newer version of the game
-- info = { isNew, migratedFrom?, repairs = { text } }
-- A nil `raw` is a player with no data: a new document. Nothing else ever
-- produces a default document.
function ProfileSchema.read(raw: any, now: number): (any, string?, any)
	if raw == nil then
		return ProfileSchema.newDocument(now), nil, { isNew = true, repairs = {} }
	end
	if type(raw) ~= "table" or not isFinite(raw.version) or raw.version < 1 or raw.version % 1 ~= 0 then
		return nil, "Corrupt", nil
	end
	if raw.version > ProfileSchema.VERSION then
		return nil, "NewerVersion", nil
	end
	local info = { isNew = false, migratedFrom = nil :: number?, repairs = {} }
	if raw.version < ProfileSchema.VERSION then
		info.migratedFrom = raw.version
	end
	while raw.version < ProfileSchema.VERSION do
		local migration = MIGRATIONS[raw.version]
		local reason = if migration then migration(raw, now) else "Corrupt"
		if reason then
			return nil, reason, nil
		end
	end
	local reason = normalize(raw, now, info.repairs)
	if reason then
		return nil, reason, nil
	end
	return raw, nil, info
end

return ProfileSchema
