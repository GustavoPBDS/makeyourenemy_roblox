-- What each player did in one encounter, kept in memory only while it lasts
-- (Phase 2 contract 3.4). Fed by combat facts (server/Combat/CombatFacts), never
-- by a client. Amounts are NORMALISED: damage as a fraction of the author's
-- `soloHealth`, damage taken / healing / absorption as a fraction of the
-- beneficiary's max health, so the numbers mean the same at any power.
--
-- It does not decide drops: RewardService and the arena's 5% share are unchanged.
-- The summary of a player is delivered with `EncounterEnded` and can be read
-- while the encounter lasts with EncounterLedger.get(encounterKey, userId).
--
-- Entry of one player:
--   damage, damageByElement[element], damageByDerived[derived], killingBlow
--   taken, deaths
--   healingSelf, healingOthers, absorbed            (no mechanic yet: stay 0)
--   attributedBuff, attributedDebuff                 support credit from `attributed`
--   supportReceived[authorUserId]                    damage of this player owed to others
--   dodges, interrupts                               (interrupts: no mechanic yet)
--   facts                                            how many facts were recorded
--   snapshot = { power, level, totalPower, category } when the player joined
local EncounterLedger = {}

local encounters: { [string]: { [number]: any } } = {}

local function newEntry(userId: number)
	return {
		userId = userId,
		damage = 0,
		damageByElement = {},
		damageByDerived = {},
		killingBlow = false,
		taken = 0,
		deaths = 0,
		healingSelf = 0,
		healingOthers = 0,
		absorbed = 0,
		attributedBuff = 0,
		attributedDebuff = 0,
		supportReceived = {},
		dodges = 0,
		interrupts = 0,
		facts = 0,
		snapshot = nil,
	}
end

-- Entry of `userId` in an open encounter (created on first use), or nil when
-- the encounter is not open (no key, already closed, never opened).
local function entryOf(key: string?, userId: number?)
	local players = key and encounters[key]
	if not players or type(userId) ~= "number" then
		return nil
	end
	local entry = players[userId]
	if not entry then
		entry = newEntry(userId)
		players[userId] = entry
	end
	return entry
end

local function add(map: { [any]: number }, key: any, amount: number)
	if key ~= nil then
		map[key] = (map[key] or 0) + amount
	end
end

function EncounterLedger.open(key: string)
	encounters[key] = encounters[key] or {}
end

function EncounterLedger.isOpen(key: string?): boolean
	return key ~= nil and encounters[key] ~= nil
end

-- A player became a participant. The first snapshot is kept: leaving and coming
-- back does not rewrite what they brought to the fight.
function EncounterLedger.join(key: string, userId: number, snapshot: { [string]: any })
	local entry = entryOf(key, userId)
	if entry and not entry.snapshot then
		entry.snapshot = table.freeze(table.clone(snapshot))
	end
end

function EncounterLedger.noteDeath(key: string?, userId: number)
	local entry = entryOf(key, userId)
	if entry then
		entry.deaths += 1
	end
end

-- Adds one fact to the ledger. Every fact is recorded once, here, by the module
-- that fires it (CombatFacts.emit). Facts whose encounter is not open are ignored.
-- Fact names without a mechanic yet (HealDone, DamageAbsorbed, Interrupted) are
-- already understood, so the event can be added later without touching this.
function EncounterLedger.recordFact(name: string, userId: number, fact: any)
	local key = fact.encounterKey
	local entry = entryOf(key, userId)
	if not entry then
		return
	end
	entry.facts += 1
	if name == "DamageDealt" then
		local normalized = fact.normalized or 0
		entry.damage += normalized
		add(entry.damageByElement, fact.element, normalized)
		add(entry.damageByDerived, fact.derived, normalized)
		if fact.killing then
			entry.killingBlow = true
		end
		for _, part in fact.attributed or {} do
			local author = entryOf(key, part.userId)
			if author then
				local field = if part.kind == "debuff" then "attributedDebuff" else "attributedBuff"
				author[field] += part.normalized or 0
			end
			add(entry.supportReceived, part.userId, part.amount / math.max(fact.soloHealth or 1, 1))
		end
	elseif name == "PlayerDamaged" then
		entry.taken += fact.normalized or 0
	elseif name == "Dodged" then
		entry.dodges += 1
	elseif name == "HealDone" then
		local own = fact.beneficiary == nil or fact.beneficiary.UserId == userId
		local field = if own then "healingSelf" else "healingOthers"
		entry[field] += fact.normalized or 0
	elseif name == "DamageAbsorbed" then
		entry.absorbed += fact.normalized or 0
	elseif name == "Interrupted" then
		entry.interrupts += 1
	end
end

-- The live entry (do not modify it), or nil.
function EncounterLedger.get(key: string?, userId: number)
	local players = key and encounters[key]
	return players and players[userId]
end

-- UserIds with an entry in the encounter, sorted.
function EncounterLedger.participants(key: string?): { number }
	local ids = {}
	for userId in (key and encounters[key]) or {} do
		table.insert(ids, userId)
	end
	table.sort(ids)
	return ids
end

-- Ends the encounter: returns its entries ([userId] = entry) and forgets them.
function EncounterLedger.close(key: string?): { [number]: any }
	local players = key and encounters[key]
	if key then
		encounters[key] = nil
	end
	return players or {}
end

return EncounterLedger
