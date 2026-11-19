--!strict
-- Elemental Mastery (Game Design V2 §7, §22; Phase 2 contract sections 4 to 6).
-- Owns the `mastery` section of the profile. Progress is automatic: combat facts
-- (GameEvents, only fired by the server) advance the proofs of mastery and give
-- Mastery XP; nothing is accepted or claimed, and no client request changes it.
--
-- Tracks (decision A3, Config/Mastery): with DevMode the test track runs
-- (mastery.test, TestProofs, stat source "MasteryTest"); without DevMode the
-- official track runs (mastery.activatedAt / mastery.elements, Proofs, source
-- "Mastery") only when Enabled. The track that is not running is never read
-- for stats and never written.
--
-- Facts read (Combat/CombatFacts context): `category` and `encounterKind` are the
-- encounter's; `kind` is NOT read (StatusApplied sets it to "DoT", the kind of the
-- status). Status damage is told by `delivery` = "Status" and `statusId`.
--
-- Order for each fact (contract 4.2): proof progress, then a completed open
-- proof (which applies the reserve), then the MXP. One PlayerDataService.update
-- per fact; nothing yields inside it. A completed proof or a new milestone asks
-- for a save. The stat bonus is recomputed only when a milestone changes.
-- EncounterEnded (after the killing blow, contract 3) drops the memory of that
-- encounter: encounter-scope progress and uncredited dodges.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Mastery = require(Config.Mastery)
local GameConfig = require(Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local GainModifiers = require(script.Parent.Economy.GainModifiers)
local GameEvents = require(script.Parent.GameEvents)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local Requirements = require(script.Parent.Quests.Requirements)
local MasteryMath = require(script.Parent.Mastery.MasteryMath)
local MasteryProofs = require(script.Parent.Mastery.MasteryProofs)
local MasterySources = require(script.Parent.Mastery.MasterySources)

local MODULE = "MasteryService"
local SECTION = "mastery"

local MasteryService = {}

type Track = { name: string, source: string, catalog: any, index: MasteryProofs.Index }

local TRACKS: { [string]: Track } = {
	official = { name = "official", source = "Mastery", catalog = Mastery.Proofs, index = MasteryProofs.index(Mastery.Proofs) },
	test = { name = "test", source = "MasteryTest", catalog = Mastery.TestProofs, index = MasteryProofs.index(Mastery.TestProofs) },
}

-- Per player, in memory only: uncredited dodges, encounter-scope progress,
-- fractions of MXP not yet granted.
local memory: { [Player]: { dodges: MasterySources.DodgeMemory, encounter: MasteryProofs.EncounterMemory, carry: { [string]: number } } } = {}
local lastRead: { [Player]: number } = {}

local function memoryOf(player: Player)
	local entry = memory[player]
	if not entry then
		entry = { dodges = {}, encounter = {}, carry = {} }
		memory[player] = entry
	end
	return entry
end

-- The track running now, or nil.
function MasteryService.activeTrack(): string?
	if GameConfig.DevMode == true then
		return if Mastery.DevTrack == true then "test" else nil
	end
	return if Mastery.Enabled == true then "official" else nil
end

-- The saved table of a track inside the section (created when `create`).
local function trackData(section: any, name: string, create: boolean): any?
	if name == "official" then
		return section
	end
	if type(section.test) ~= "table" then
		if not create then
			return nil
		end
		section.test = {}
	end
	return section.test
end

local function readEntry(data: any?, element: string): MasteryMath.Entry
	local elements = data and data.elements
	local entry = type(elements) == "table" and elements[element]
	return if type(entry) == "table" then entry else MasteryMath.newEntry()
end

local function runningData(player: Player): (string?, any?)
	local name = MasteryService.activeTrack()
	if not name or not PlayerDataService.isReady(player) then
		return nil, nil
	end
	local section = PlayerDataService.getSection(player, SECTION)
	return name, section and trackData(section, name, false)
end

-- Level of `element` in the running track (0 when none runs).
function MasteryService.getLevel(player: Player, element: string): number
	local name, data = runningData(player)
	return if name then readEntry(data, element).level else 0
end
MasteryProofs.setLevelReader(MasteryService.getLevel)

---------------------------------------------------------------- stats
local function modifiersOf(data: any?): { any }
	local modifiers = {}
	for _, element in Mastery.Elements do
		local count = MasteryMath.milestones(readEntry(data, element).level)
		local buff = Mastery.Buffs[element]
		if count > 0 and buff then
			table.insert(modifiers, { stat = buff.stat, kind = buff.kind, value = buff.value * count })
		end
	end
	return modifiers
end

-- The running track gives its bonus; every other track gives nothing.
local function refreshStats(player: Player)
	local active = MasteryService.activeTrack()
	local section = PlayerDataService.getSection(player, SECTION)
	for name, track in TRACKS do
		local data = if name == active and section then trackData(section, name, false) else nil
		PlayerStatsService.setSource(player, track.source, if data then modifiersOf(data) else {})
	end
end

---------------------------------------------------------------- changes
local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Completes the open proof while it is done and the player meets its
-- requirements; a proof opened by a level gained may already be done by its
-- cumulative objectives (contract 6.2). Returns how many were completed.
local function settleProofs(player: Player, track: Track, element: string, entry: MasteryMath.Entry): number
	local done = 0
	for _ = 1, Mastery.MaxLevel // Mastery.Step do
		local open = MasteryMath.openMilestone(entry)
		local proof = open and track.index.byElement[element] and track.index.byElement[element][open]
		if not (open and proof and MasteryProofs.isComplete(proof, entry) and Requirements.check(player, proof.requirements)) then
			break
		end
		MasteryMath.completeProof(entry, open)
		entry.trial = nil
		done += 1
		Log.info("MASTERY_PROOF_DONE", MODULE, { userId = player.UserId, track = track.name, element = element, milestone = open, proof = proof.id, level = entry.level })
	end
	return done
end

-- One atomic change of the running track. `mutate(getEntry, settle)` works on
-- copies of the entries it asks for; only the entries that changed are written.
-- Afterwards: a save when a proof or milestone changed, stats when a milestone did.
-- Returns (ok, reason?, result of mutate).
local function change(player: Player, mutate: (getEntry: (element: string) -> MasteryMath.Entry, settle: (element: string) -> ()) -> any): (boolean, string?, any)
	local name = MasteryService.activeTrack()
	if not name then
		return false, "MasteryOff", nil
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady", nil
	end
	local track = TRACKS[name]
	local milestoneChanged, proofDone, result = false, false, nil
	local ok, reason = PlayerDataService.update(player, SECTION, function(section)
		local data = trackData(section, name, true) :: any
		data.elements = if type(data.elements) == "table" then data.elements else {}
		local touched: { [string]: MasteryMath.Entry } = {}
		local original: { [string]: MasteryMath.Entry } = {}
		local before: { [string]: number } = {}
		local function getEntry(element: string): MasteryMath.Entry
			local entry = touched[element]
			if not entry then
				original[element] = readEntry(data, element)
				entry = table.clone(original[element])
				touched[element] = entry
				before[element] = MasteryMath.milestones(entry.level)
			end
			return entry
		end
		local function settle(element: string)
			if settleProofs(player, track, element, getEntry(element)) > 0 then
				proofDone = true
			end
		end
		result = mutate(getEntry, settle)
		for element, entry in touched do
			if MasteryMath.milestones(entry.level) ~= before[element] then
				milestoneChanged = true
			end
			if not same(entry, original[element]) then
				data.elements[element] = entry
			end
		end
	end)
	if not ok then
		return false, reason, nil
	end
	if proofDone or milestoneChanged then
		PlayerDataService.requestSave(player)
	end
	if milestoneChanged then
		refreshStats(player)
	end
	return true, nil, result
end

---------------------------------------------------------------- facts
-- MXP of one fact for the running track: { [element] = whole MXP }.
local function mxpOf(player: Player, eventName: string, payload: any): { [string]: number }
	local mem = memoryOf(player)
	local now = os.clock()
	local element, amount
	if eventName == "DamageDealt" then
		element, amount = MasterySources.fromDamage(payload, mem.dodges, now)
	elseif eventName == "Dodged" then
		element, amount = MasterySources.fromDodge(payload, mem.dodges, now)
	end
	local out = {}
	if element and amount > 0 then
		-- the Mastery bonus multiplies natural MXP only (Phase 3 B6), never proofs or admin grants
		local total = (mem.carry[element] or 0) + amount * GainModifiers.multiplier(player, "Mastery")
		local whole = math.floor(total)
		mem.carry[element] = total - whole
		if whole >= 1 then
			out[element] = whole
		end
	end
	return out
end

-- The memory of a finished encounter is dropped (contract 6.2: "encounter"
-- scope restarts at EncounterEnded; a dodge never carries to another fight).
local function forgetEncounter(player: Player, encounterKey: any)
	local mem = memory[player]
	if not mem or encounterKey == nil then
		return
	end
	for stateId, slot in mem.encounter do
		if slot.key == encounterKey then
			mem.encounter[stateId] = nil
		end
	end
	for index = #mem.dodges, 1, -1 do
		local dodge = (mem.dodges :: any)[index]
		if type(dodge) == "table" and dodge.encounterKey == encounterKey then
			table.remove(mem.dodges :: any, index)
		end
	end
end

local function onFact(player: Player, eventName: string, payload: any)
	local name = MasteryService.activeTrack()
	if name and PlayerDataService.isReady(player) then
		local track = TRACKS[name]
		local grants = mxpOf(player, eventName, payload)
		local mem = memoryOf(player)
		if next(grants) == nil and not track.index.byEvent[eventName] then
			-- nothing to credit and no proof listens: the profile is not touched
			if eventName == "EncounterEnded" and type(payload) == "table" then
				forgetEncounter(player, payload.encounterKey)
			end
			return
		end
		change(player, function(getEntry, settle)
			local changed = MasteryProofs.apply(track.index, eventName, payload, getEntry, MasteryMath.openMilestone, mem.encounter)
			for element in grants do
				changed[element] = true
			end
			for element in changed do
				settle(element)
				if grants[element] then
					local _, discarded = MasteryMath.grant(getEntry(element), grants[element])
					if discarded > 0 then
						Log.debug("MASTERY_RESERVE_FULL", MODULE, { userId = player.UserId, track = name, element = element, discarded = discarded })
					end
					settle(element)
				end
			end
			return nil
		end)
	end
	if eventName == "EncounterEnded" and type(payload) == "table" then
		forgetEncounter(player, payload.encounterKey)
	end
end

---------------------------------------------------------------- reading
-- What the player's running track shows (read remote GetMastery and the Owner
-- Panel). nil when no track runs or the data is not ready. Contract in
-- docs/design-v2/PROMPT_DESKTOP_MASTERY_UI.md.
function MasteryService.describe(player: Player): any?
	local name, data = runningData(player)
	if not name then
		return nil
	end
	local track = TRACKS[name]
	local elements = {}
	for _, element in Mastery.Elements do
		local entry = readEntry(data, element)
		local milestones = MasteryMath.milestones(entry.level)
		local buff = Mastery.Buffs[element]
		local view: any = {
			level = entry.level,
			xp = math.min(entry.xp, MasteryMath.need(entry.level)),
			need = MasteryMath.need(entry.level),
			reserve = MasteryMath.reserve(entry),
			reserveCap = MasteryMath.reserveCap(entry.gate),
			stage = MasteryMath.stage(entry.level),
			gate = entry.gate,
			milestones = milestones,
			buff = buff and { stat = buff.stat, kind = buff.kind, perMilestone = buff.value, total = buff.value * milestones },
		}
		local open = MasteryMath.openMilestone(entry)
		if open then
			local proof = track.index.byElement[element] and track.index.byElement[element][open]
			local available, reason = MasteryProofs.availability(proof)
			view.open = {
				milestone = open,
				id = proof and proof.id,
				name = proof and proof.name,
				description = proof and proof.description,
				available = available,
				reason = reason,
				progress = proof and MasteryProofs.progress(proof, entry),
				requirements = proof and Requirements.list(player, proof.requirements),
			}
		end
		elements[element] = view
	end
	return { track = name, activatedAt = data and data.activatedAt, maxLevel = Mastery.MaxLevel, step = Mastery.Step, elements = elements }
end

-- Read remote: { ok = true, mastery } or { ok = false, reason = "TooFast" |
-- "NotReady" | "MasteryOff" }. Takes no argument; changes nothing.
function MasteryService.request(player: Player): any
	local now = os.clock()
	local last = lastRead[player]
	if last and now - last < Mastery.ReadCooldown then
		return { ok = false, reason = "TooFast" }
	end
	lastRead[player] = now
	if not MasteryService.activeTrack() then
		return { ok = false, reason = "MasteryOff" }
	end
	if not PlayerDataService.waitUntilReady(player) then
		return { ok = false, reason = "NotReady" }
	end
	local view = MasteryService.describe(player)
	if not view then
		return { ok = false, reason = "NotReady" }
	end
	return { ok = true, mastery = view }
end

---------------------------------------------------------------- ADMINISTRATION ONLY
-- Called only by server/Admin/MasteryActions (Owner Panel). Each goes through
-- the same rules as playing: the reserve cap, the gate, the proofs.

local function knownElement(element: any): boolean
	return type(element) == "string" and table.find(Mastery.Elements, element) ~= nil
end

-- Short text of one element, for the panel's before / after.
function MasteryService.adminSummary(player: Player, element: string): string
	local name, data = runningData(player)
	if not name then
		return "off"
	end
	local entry = readEntry(data, element)
	local open = MasteryMath.openMilestone(entry)
	return `{name} {element} L{entry.level} {math.min(entry.xp, MasteryMath.need(entry.level))}/{MasteryMath.need(entry.level)} reserve {MasteryMath.reserve(entry)} gate {entry.gate}{if open then ` open {open}` else ""}`
end

-- MXP as if earned: capped by the reserve, then the open proof is settled.
-- Returns (ok, reason?).
function MasteryService.adminGrant(player: Player, element: string, amount: number): (boolean, string?)
	if not knownElement(element) or type(amount) ~= "number" or amount < 1 or amount % 1 ~= 0 then
		return false, "InvalidValue"
	end
	local ok, reason, discarded = change(player, function(getEntry, settle)
		settle(element)
		local _, lost = MasteryMath.grant(getEntry(element), amount)
		settle(element)
		return lost
	end)
	if ok then
		Log.info("MASTERY_ADMIN_GRANT", MODULE, { userId = player.UserId, element = element, amount = amount, discarded = discarded })
	end
	return ok, reason
end

-- Completes the open proof only when it exists, is available and the player
-- meets its requirements (an unavailable or missing proof is never completed,
-- not even here).
function MasteryService.adminCompleteProof(player: Player, element: string): (boolean, string?)
	if not knownElement(element) then
		return false, "InvalidValue"
	end
	local track = MasteryService.activeTrack()
	local ok, reason, refused = change(player, function(getEntry, settle)
		local entry = getEntry(element)
		local open = MasteryMath.openMilestone(entry)
		if not open then
			return "NoOpenProof"
		end
		local proof = TRACKS[track :: string].index.byElement[element] and TRACKS[track :: string].index.byElement[element][open]
		local available, why = MasteryProofs.availability(proof)
		if not available then
			return why
		elseif not Requirements.check(player, (proof :: any).requirements) then
			return "RequirementsNotMet"
		end
		MasteryMath.completeProof(entry, open)
		entry.trial = nil
		Log.info("MASTERY_ADMIN_PROOF", MODULE, { userId = player.UserId, track = track, element = element, milestone = open, proof = (proof :: any).id })
		settle(element)
		return nil
	end)
	if not ok then
		return false, reason
	elseif refused then
		return false, refused
	end
	PlayerDataService.requestSave(player)
	return true, nil
end

-- Erases every element of the running track (keeps activatedAt).
function MasteryService.adminReset(player: Player): (boolean, string?)
	local ok, reason = change(player, function(getEntry)
		for _, element in Mastery.Elements do
			local entry = getEntry(element)
			table.clear(entry)
			for key, value in MasteryMath.newEntry() do
				(entry :: any)[key] = value
			end
		end
		return nil
	end)
	if ok then
		memory[player] = nil
		PlayerDataService.requestSave(player)
		refreshStats(player)
		Log.info("MASTERY_ADMIN_RESET", MODULE, { userId = player.UserId, track = MasteryService.activeTrack() })
	end
	return ok, reason
end

---------------------------------------------------------------- lifecycle
local function onPlayerAdded(player: Player)
	if not PlayerDataService.waitUntilReady(player) then
		return
	end
	local name = MasteryService.activeTrack()
	if name then
		local section = PlayerDataService.getSection(player, SECTION)
		local data = section and trackData(section, name, false)
		if not (data and data.activatedAt) then
			-- the start of partial retroactivity for this track (contract 6.5)
			PlayerDataService.update(player, SECTION, function(saved)
				local target = trackData(saved, name, true) :: any
				target.activatedAt = target.activatedAt or os.time()
			end)
		end
	end
	refreshStats(player)
end

local started = false
function MasteryService.start()
	if started then
		return
	end
	started = true
	for name, track in TRACKS do
		local problems = MasteryProofs.validate(track.catalog)
		if #problems > 0 then
			Log.warn("MASTERY_CATALOG_INVALID", MODULE, { track = name, problems = table.concat(problems, "; ") })
		end
	end
	-- Only facts that exist are heard; proofs on the others stay unavailable.
	for _, eventName in { "DamageDealt", "Dodged", "BossDefeated", "PlayerDamaged", "StatusApplied", "EncounterEnded" } do
		if GameEvents.Names[eventName] then
			GameEvents.on(eventName, function(player: Player, payload: any)
				onFact(player, eventName, payload)
			end)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		memory[player] = nil
		lastRead[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return MasteryService
