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
-- Order for each fact (contract 4.2): proof progress, then a completed open
-- proof (which applies the reserve), then the MXP. One PlayerDataService.update
-- per fact; nothing yields inside it. A completed proof or a new milestone asks
-- for a save. The stat bonus is recomputed only when a milestone changes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Mastery = require(Config.Mastery)
local GameConfig = require(Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local GameEvents = require(script.Parent.GameEvents)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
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
		local total = (mem.carry[element] or 0) + amount
		local whole = math.floor(total)
		mem.carry[element] = total - whole
		if whole >= 1 then
			out[element] = whole
		end
	end
	return out
end

local function onFact(player: Player, eventName: string, payload: any)
	local name = MasteryService.activeTrack()
	if not name or not PlayerDataService.isReady(player) then
		return
	end
	local track = TRACKS[name]
	local grants = mxpOf(player, eventName, payload)
	local mem = memoryOf(player)
	local milestoneChanged, proofDone = false, false
	local ok = PlayerDataService.update(player, SECTION, function(section)
		local data = trackData(section, name, true) :: any
		data.elements = if type(data.elements) == "table" then data.elements else {}
		local touched: { [string]: MasteryMath.Entry } = {}
		local function getEntry(element: string): MasteryMath.Entry
			local entry = touched[element]
			if not entry then
				entry = table.clone(readEntry(data, element))
				touched[element] = entry
			end
			return entry
		end
		local changed = MasteryProofs.apply(track.index, eventName, payload, getEntry, MasteryMath.openMilestone, mem.encounter)
		for element in grants do
			changed[element] = true
			getEntry(element)
		end
		-- Completes the open proof while it is done; a proof opened by a level
		-- gained may already be done by its cumulative objectives (contract 6.2).
		local function settleProofs(element: string, entry: MasteryMath.Entry)
			for _ = 1, Mastery.MaxLevel // Mastery.Step do
				local open = MasteryMath.openMilestone(entry)
				local proof = open and track.index.byElement[element] and track.index.byElement[element][open]
				if not (open and proof and MasteryProofs.isComplete(proof, entry)) then
					return
				end
				MasteryMath.completeProof(entry, open)
				entry.trial = nil
				proofDone = true
				Log.info("MASTERY_PROOF_DONE", MODULE, { userId = player.UserId, track = name, element = element, milestone = open, proof = proof.id, level = entry.level })
			end
		end
		for element in changed do
			local entry = touched[element]
			local before = MasteryMath.milestones(entry.level)
			settleProofs(element, entry)
			if grants[element] then
				local _, discarded = MasteryMath.grant(entry, grants[element])
				if discarded > 0 then
					Log.debug("MASTERY_RESERVE_FULL", MODULE, { userId = player.UserId, track = name, element = element, discarded = discarded })
				end
				settleProofs(element, entry)
			end
			if MasteryMath.milestones(entry.level) ~= before then
				milestoneChanged = true
			end
			data.elements[element] = entry
		end
	end)
	if not ok then
		return
	end
	if proofDone or milestoneChanged then
		PlayerDataService.requestSave(player)
	end
	if milestoneChanged then
		refreshStats(player)
	end
end

---------------------------------------------------------------- reading
-- What the player's running track shows (for the future read remote and the
-- panel): { track, elements = { [element] = { level, xp, need, reserve, gate,
-- milestones, open = { milestone, id?, name?, available, reason?, progress? }? } } }.
function MasteryService.describe(player: Player): any?
	local name = MasteryService.activeTrack()
	if not name or not PlayerDataService.isReady(player) then
		return nil
	end
	local track = TRACKS[name]
	local section = PlayerDataService.getSection(player, SECTION)
	local data = section and trackData(section, name, false)
	local elements = {}
	for _, element in Mastery.Elements do
		local entry = readEntry(data, element)
		local view: any = {
			level = entry.level,
			xp = math.min(entry.xp, MasteryMath.need(entry.level)),
			need = MasteryMath.need(entry.level),
			reserve = MasteryMath.reserve(entry),
			gate = entry.gate,
			milestones = MasteryMath.milestones(entry.level),
		}
		local open = MasteryMath.openMilestone(entry)
		if open then
			local proof = track.index.byElement[element] and track.index.byElement[element][open]
			local available, reason = MasteryProofs.availability(proof)
			view.open = { milestone = open, id = proof and proof.id, name = proof and proof.name, available = available, reason = reason, progress = proof and MasteryProofs.progress(proof, entry) }
		end
		elements[element] = view
	end
	return { track = name, activatedAt = data and data.activatedAt, elements = elements }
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
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return MasteryService
