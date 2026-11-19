-- The saved player document: its shape, how older versions are migrated and how
-- a stored value is checked. Pure functions (no services, no yields), so every
-- one of them is safe to call inside an UpdateAsync callback.
--
-- Document, version 4 (contracts: docs/design-v2/PHASE1_CONTRACT.md section 2,
-- docs/design-v2/PHASE2_CONTRACT.md section 5):
--   version     number
--   session     { id, at }?  session lock; owned by Data/SessionStore, absent in memory
--   currencies  { coins = number }
--   items       { [itemId] = true }            unlocked (non-starter) power items, unique
--   resources   { [resourceId] = number >= 1 } stackable resources (Reforge Crystal...); since v3
--   dropMisses  { [itemId] = number }          pity counters
--   progression, abilities, relics, mastery, awakening
--               reserved for the progression systems (written through PlayerDataService.update).
--               abilities: unlocked, loadout (V1); rolls, testRolls = { [abilityId] = Roll } and
--               pendingReroll / testPendingReroll = Pending? (V2 substats; the test one only for
--               DevMode test skills, like testRolls). Roll = { v, stats = { { stat, q } } }:
--               the stat name and the rolled quality q (10000 = 100%), never the final value.
--               passives = { p1..p20 = abilityId } (Passive Loadout; absent = none chosen).
--               rerollRev = whole number >= 0 (absent = 0): revision of the reroll state,
--               raised by every reroll change, so an old Start can be recognised.
--               mastery (since v4, owned by MasteryService): official track
--               { activatedAt?, elements = { [element] = { level, xp, gate, trial?, counters? } } }
--               and the DevMode test track `test` with the same shape (Mastery/MasteryMath).
--   quests      { states = { [questId] = ... } }   quest progress; owned by QuestService
--   daily, boosts, shop   Phase 3 (docs/design-v2/PHASE3_CONTRACT.md section 8.1), added to v4
--               without a version bump: absent = empty. Each holds its own `v` and is shaped and
--               repaired by its owner (Daily/DailyService, Economy/BoostService, Economy/ShopService).
--   receipts    { [receiptId] = unix time }    purchases already granted
--   meta        { createdAt?, updatedAt, migratedFrom?, migratedAt?, saveToken? }
-- Fields this version does not know are kept as they are.
local ProfileSchema = {}

ProfileSchema.VERSION = 4
-- Rolled quality of a substat, in ten-thousandths (Game Design V2, D2: 95% to 105%).
ProfileSchema.ROLL_QUALITY_MIN = 9500
ProfileSchema.ROLL_QUALITY_MAX = 10500
ProfileSchema.ROLL_QUALITY_ONE = 10000
-- Passive Loadout storage bound (slots p1..p20). The slots a level opens are
-- GameConfig.Skills.PassiveSlotLevels; it never lists more than this.
ProfileSchema.PASSIVE_SLOTS_MAX = 20
ProfileSchema.MAX_AMOUNT = 2 ^ 53 -- largest whole number a Luau number holds exactly
-- Sections that future systems fill through PlayerDataService.update.
ProfileSchema.RESERVED_SECTIONS = { "progression", "abilities", "relics", "mastery", "awakening", "quests", "daily", "boosts", "shop" }

local MAX_DEPTH = 16
local MAX_ID_LENGTH = 100 -- resource and ability ids
local STAT_NAMES = require(game:GetService("ReplicatedStorage").Shared.Config.PlayerStats).Order
local LevelMath = require(script.Parent.Parent.Progression.LevelMath)
local MasteryMath = require(script.Parent.Parent.Mastery.MasteryMath)
-- The player XP curve of versions 1 to 3, frozen for the v3 -> v4 conversion:
-- XP from level L to L + 1 = max(1, floor(BASE + GROWTH * (L - 1))). Never read
-- from Config, which holds the current curve.
local V3_XP_BASE, V3_XP_GROWTH = 100, 20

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
		resources = {},
		dropMisses = {},
		progression = {},
		abilities = {},
		relics = {},
		mastery = {},
		awakening = {},
		quests = {},
		daily = {},
		boosts = {},
		shop = {},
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
	-- v2 -> v3: stackable resources. Nothing else changes; substat rolls are never
	-- made here (they are rolled by the game server, once, when the system is on).
	[2] = function(doc, _now)
		if doc.resources == nil then
			doc.resources = {}
		end
		doc.version = 3
		return nil
	end,
	-- v3 -> v4 (Phase 2 contract 7.3): new player XP curve. The level stays; the
	-- share of the way to the next level stays, rounded down. Runs once: the
	-- document leaves it as version 4. Values that are not a usable (level, xp)
	-- are left for the reading rules (LevelMath.sanitize). Nothing else changes.
	[3] = function(doc, now)
		local progression = doc.progression
		if type(progression) == "table" then
			local level, xp = progression.level, progression.xp
			if isFinite(level) and level % 1 == 0 and level >= 1 and isFinite(xp) and xp >= 0 then
				local newNeed = LevelMath.xpToNext(level)
				if newNeed <= 0 then
					progression.xp = 0
				else
					local oldNeed = math.max(1, math.floor(V3_XP_BASE + V3_XP_GROWTH * (level - 1)))
					progression.xp = math.clamp(math.floor(xp * newNeed / oldNeed), 0, newNeed - 1)
				end
			end
		end
		doc.version = 4
		return nil
	end,
}

local function isId(value: any): boolean
	return type(value) == "string" and value ~= "" and #value <= MAX_ID_LENGTH
end

local function isWhole(value: any, min: number): boolean
	return isFinite(value) and value % 1 == 0 and value >= min
end

-- A list of { stat, q } kept only if every entry can be used: known stat, no
-- repeat, quality clamped to the range. nil when nothing usable is left.
local function cleanStats(stats: any, where: string, repairs: { string }): { any }?
	if type(stats) ~= "table" then
		return nil
	end
	local clean, seen = {}, {}
	for index, entry in stats do
		local stat = type(entry) == "table" and entry.stat
		local q = type(entry) == "table" and entry.q
		if type(index) ~= "number" or not table.find(STAT_NAMES, stat) or seen[stat] or not isFinite(q) then
			table.insert(repairs, `{where}.stats[{tostring(index)}] dropped`)
		else
			seen[stat] = true
			local fixed = math.clamp(math.floor(q + 0.5), ProfileSchema.ROLL_QUALITY_MIN, ProfileSchema.ROLL_QUALITY_MAX)
			if fixed ~= q then
				table.insert(repairs, `{where}.{stat} quality {tostring(q)} -> {fixed}`)
			end
			table.insert(clean, { stat = stat, q = fixed })
		end
	end
	return if #clean > 0 then clean else nil
end

local function cleanRoll(roll: any, where: string, repairs: { string }): any?
	if type(roll) ~= "table" or not isWhole(roll.v, 1) then
		return nil
	end
	local stats = cleanStats(roll.stats, where, repairs)
	return stats and { v = roll.v, stats = stats }
end

-- Pending = { abilityId, txn, v, stats, at }: identity (txn, made by the server),
-- skill, candidate drawn (v + stats) and time. Exactly valid or not usable: no
-- clamping, no dropped entry, since the candidate must be the one that was paid
-- for. Returns a clean copy, or nil and the reason. Only the two fields below hold
-- one; a `test` flag is not part of the format (test choices live in their own field).
local PENDING_FIELDS = { "pendingReroll", "testPendingReroll" }
ProfileSchema.PENDING_FIELDS = PENDING_FIELDS

-- The identity of a saved pending (abilityId, txn), even when the rest of it is
-- unusable: enough for the player to decline it (C2). nil when not even that can
-- be read; then only the owner panel recovers it.
function ProfileSchema.pendingIdentity(pending: any): (string?, string?)
	if type(pending) == "table" and isId(pending.abilityId) and isId(pending.txn) then
		return pending.abilityId, pending.txn
	end
	return nil, nil
end

-- abilities.rerollRev (S2): a whole number >= 0, or nil (= 0). Raised by one on
-- every change of the reroll state; a Start must name the revision it saw.
function ProfileSchema.rerollRevision(abilities: any): number
	local rev = type(abilities) == "table" and abilities.rerollRev
	return if isWhole(rev, 0) then rev else 0
end

function ProfileSchema.validatePending(pending: any): (any?, string?)
	if type(pending) ~= "table" then
		return nil, "NotATable"
	elseif not isId(pending.abilityId) or not isId(pending.txn) then
		return nil, "Identity"
	elseif not isWhole(pending.at, 0) or not isWhole(pending.v, 1) then
		return nil, "Header"
	elseif pending.test ~= nil then
		return nil, "TestFlag"
	elseif type(pending.stats) ~= "table" or #pending.stats < 1 or #pending.stats > #STAT_NAMES then
		return nil, "Stats"
	end
	local stats, seen, count = {}, {}, 0
	for _ in pending.stats do
		count += 1
	end
	if count ~= #pending.stats then
		return nil, "Stats"
	end
	for index, entry in pending.stats do
		local stat = type(entry) == "table" and entry.stat
		local q = type(entry) == "table" and entry.q
		if not table.find(STAT_NAMES, stat) or seen[stat] or not isWhole(q, ProfileSchema.ROLL_QUALITY_MIN) or q > ProfileSchema.ROLL_QUALITY_MAX then
			return nil, "Stats"
		end
		seen[stat] = true
		stats[index] = { stat = stat, q = q }
	end
	return { abilityId = pending.abilityId, txn = pending.txn, v = pending.v, stats = stats, at = pending.at }
end

-- abilities.rolls / testRolls: anything unusable is dropped and reported. Never
-- "Corrupt": the rest of the profile is still fine.
local function normalizeRolls(abilities: any, repairs: { string })
	for _, field in { "rolls", "testRolls" } do
		local rolls = abilities[field]
		if rolls ~= nil and type(rolls) ~= "table" then
			table.insert(repairs, `abilities.{field} dropped`)
			abilities[field] = nil
		elseif rolls then
			for abilityId, roll in rolls do
				local clean = isId(abilityId) and cleanRoll(roll, `abilities.{field}.{tostring(abilityId)}`, repairs)
				if not clean then
					table.insert(repairs, `abilities.{field}[{tostring(abilityId)}] dropped`)
				end
				rolls[abilityId] = clean or nil
			end
		end
	end
	-- A pending reroll choice is never dropped nor changed here: it already cost
	-- coins and a crystal. One that is not exactly valid stays saved as it is and
	-- is only reported; the runtime reads it through validatePending.
	-- The revision only goes up: an unreadable one becomes the next whole number
	-- above what can be read, never lower, so an old request stays old.
	local rev = abilities.rerollRev
	if rev ~= nil and not isWhole(rev, 0) then
		local fixed = if isFinite(rev) and rev > 0 then math.ceil(rev) else nil
		table.insert(repairs, `abilities.rerollRev {tostring(rev)} -> {tostring(fixed)}`)
		abilities.rerollRev = fixed
	end
	for _, field in PENDING_FIELDS do
		local pending = abilities[field]
		if pending ~= nil and not ProfileSchema.validatePending(pending) then
			table.insert(repairs, `abilities.{field} unusable (kept as saved)`)
		end
	end
end

-- abilities.passives = { p1..p20 = abilityId }: structure only. A key that is
-- not a slot, a value that is not an id, an id repeated (the lowest slot keeps
-- it) or an id that is also in the active loadout (the active slot wins) is
-- dropped and reported; never "Corrupt". Ownership, eligibility, DevMode and
-- the slots the level opens are SkillService's rules, applied on use: an entry
-- that fails them is kept and gives nothing.
local function normalizePassives(abilities: any, repairs: { string })
	local passives = abilities.passives
	if passives == nil then
		return
	end
	if type(passives) ~= "table" then
		table.insert(repairs, "abilities.passives dropped")
		abilities.passives = nil
		return
	end
	local active = {}
	if type(abilities.loadout) == "table" then
		for _, abilityId in abilities.loadout do
			if isId(abilityId) then
				active[abilityId] = true
			end
		end
	end
	local bySlot = {}
	for key, abilityId in passives do
		local slot = type(key) == "string" and tonumber(string.match(key, "^p(%d+)$"))
		if not slot or key ~= `p{slot}` or slot < 1 or slot > ProfileSchema.PASSIVE_SLOTS_MAX or not isId(abilityId) then
			table.insert(repairs, `abilities.passives[{tostring(key)}] dropped`)
		elseif active[abilityId] then
			table.insert(repairs, `abilities.passives.{key} dropped: {abilityId} is in an active slot`)
		else
			bySlot[slot] = abilityId
		end
	end
	local clean, seen = {}, {}
	for slot = 1, ProfileSchema.PASSIVE_SLOTS_MAX do
		local abilityId = bySlot[slot]
		if abilityId and seen[abilityId] then
			table.insert(repairs, `abilities.passives.p{slot} dropped: {abilityId} repeated`)
		elseif abilityId then
			seen[abilityId] = true
			clean[`p{slot}`] = abilityId
		end
	end
	abilities.passives = clean
end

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

	if doc.resources == nil then
		doc.resources = {}
	elseif type(doc.resources) ~= "table" then
		return "Corrupt"
	end
	for key, value in doc.resources do
		local amount = ProfileSchema.toAmount(value)
		if not isId(key) or amount == nil or amount ~= value then
			table.insert(repairs, `resources[{tostring(key)}] {tostring(value)} -> {tostring(if isId(key) and amount and amount > 0 then amount else nil)}`)
		end
		doc.resources[key] = if isId(key) and amount and amount > 0 then amount else nil
	end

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
	-- the game (the latest: daily, boosts, shop). It starts empty; no version bump is needed.
	for _, section in { "progression", "abilities", "relics", "mastery", "awakening", "quests", "daily", "boosts", "shop", "receipts", "meta" } do
		if doc[section] == nil then
			doc[section] = {}
		elseif type(doc[section]) ~= "table" then
			return "Corrupt"
		end
	end
	if doc.meta.updatedAt == nil then
		doc.meta.updatedAt = now
	end
	normalizeRolls(doc.abilities, repairs)
	normalizePassives(doc.abilities, repairs)
	MasteryMath.normalizeTrack(doc.mastery, "mastery", repairs)
	if doc.mastery.test ~= nil then
		if type(doc.mastery.test) == "table" then
			MasteryMath.normalizeTrack(doc.mastery.test, "mastery.test", repairs)
		else
			table.insert(repairs, "mastery.test dropped")
			doc.mastery.test = nil
		end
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
	if info.migratedFrom then
		raw.meta.migratedFrom, raw.meta.migratedAt = info.migratedFrom, now
	end
	return raw, nil, info
end

return ProfileSchema
