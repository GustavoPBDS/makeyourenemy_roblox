-- Substat reroll (Game Design V2 §5, D3, D7, D9; contract docs/design-v2/PHASE1_CONTRACT.md section 9).
--
-- A reroll draws a whole new candidate roll (count, stats, quality) for one
-- eligible owned skill, whatever its role (active, passive, none). The cost
-- (Config/Substats.Reroll: one Reforge Crystal plus the coins of the rarity) and
-- the pending candidate are written in one PlayerDataService.transact, and the
-- player only hears "ok" after flush confirms the save. The current roll stays
-- until the player accepts; declining keeps it. The cost is never given back.
--
-- Pendings (C1): abilities.pendingReroll (official skills) and
-- abilities.testPendingReroll (Test<Rarity> skills), always read through
-- ProfileSchema.validatePending. Visible pendings: the official one and, while
-- DevMode is on, the test one. One reroll at a time among the visible ones. No
-- pending is ever dropped by itself: only accept, decline or the owner panel's
-- ClearPendingReroll remove one. An unusable pending blocks new rerolls and can
-- only be cleared by the panel.
--
-- Idempotence: the server generates `txn`; resolving removes the pending whose
-- txn is the one given, in the same update that applies it (or not), so a repeated
-- Accept/Decline finds nothing; a repeated Start returns the saved pending and
-- never draws or charges again.
--
-- The remote entry (`request`) holds the rate limit (GameConfig.Skills.RerollCooldown)
-- and the argument checks; start/accept/decline/get are the server API.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local GameConfig = require(Config.GameConfig)
local Substats = require(Config.Substats)
local Log = require(ReplicatedStorage.Shared.Log)
local ArenaService = require(script.Parent.ArenaService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProfileSchema = require(script.Parent.Data.ProfileSchema)
local ProgressionService = require(script.Parent.ProgressionService)
local SkillService = require(script.Parent.SkillService)
local SubstatRoller = require(script.Parent.Progression.SubstatRoller)

local OFFICIAL_FIELD = "pendingReroll"
local TEST_FIELD = "testPendingReroll"
local MAX_ID_LENGTH = 100
local MAX_TXN_LENGTH = 64
local SECTION = "abilities"
local MODULE = "RerollService"

export type Result = { ok: boolean, reason: string?, pending: any?, confirmed: boolean? }

local RerollService = {}

local rng = Random.new() -- server only; the rolling rule itself is pure (SubstatRoller)
local lastRequest: { [Player]: number } = {}

---------------------------------------------------------------- reading
local function isTestSkill(abilityId: string): boolean
	local definition = Abilities[abilityId]
	return definition ~= nil and definition.substatTest == true
end

local function fieldFor(abilityId: string): string
	return if isTestSkill(abilityId) then TEST_FIELD else OFFICIAL_FIELD
end

local function rollField(pendingField: string): string
	return if pendingField == TEST_FIELD then "testRolls" else "rolls"
end

-- Pending fields the player can see now: the test one only while DevMode is on.
local function visibleFields(): { string }
	return if GameConfig.DevMode then { OFFICIAL_FIELD, TEST_FIELD } else { OFFICIAL_FIELD }
end

-- The visible pending, if any: (field, clean copy or nil when unusable).
local function findVisible(section: any): (string?, any?)
	if type(section) ~= "table" then
		return nil, nil
	end
	for _, field in visibleFields() do
		if section[field] ~= nil then
			return field, (ProfileSchema.validatePending(section[field]))
		end
	end
	return nil, nil
end

-- The owned eligible skills (8.3): exactly the ones with a roll in use.
local function rolledSkill(player: Player, abilityId: string): any?
	for _, skill in ProgressionService.getRolledSkills(player) do
		if skill.id == abilityId then
			return skill
		end
	end
	return nil
end

local function copyStats(stats: any): { { stat: string, q: number } }
	local list = {}
	for index, entry in (if type(stats) == "table" then stats else {}) do
		if type(entry) == "table" then
			list[index] = { stat = entry.stat, q = entry.q }
		end
	end
	return list
end

-- What the client may see: ids, current and candidate stats (stat and q only).
local function view(section: any, field: string, pending: any): any
	local rolls = section[rollField(field)]
	local current = type(rolls) == "table" and rolls[pending.abilityId]
	return {
		abilityId = pending.abilityId,
		txn = pending.txn,
		current = copyStats(type(current) == "table" and current.stats),
		candidate = copyStats(pending.stats),
	}
end

local function refuse(player: Player, reason: string, extra: { [string]: any }?): Result
	Log.debug("REROLL_REFUSED", MODULE, { userId = player.UserId, reason = reason })
	local result: Result = { ok = false, reason = reason }
	if extra then
		for key, value in extra do
			(result :: any)[key] = value
		end
	end
	return result
end

-- Common gate of every change: profile, switch and the fight (P2).
local function gate(player: Player): string?
	if not PlayerDataService.isReady(player) then
		return "NotReady"
	elseif not ProgressionService.isSubstatSystemOn() then
		return "SystemOff"
	elseif ArenaService.getBossFor(player) then
		return "InCombat"
	end
	return nil
end

---------------------------------------------------------------- API
-- The visible pending of the player (to reopen exactly the saved candidate).
function RerollService.get(player: Player): Result
	if not PlayerDataService.isReady(player) then
		return refuse(player, "NotReady")
	end
	local section = PlayerDataService.getSection(player, SECTION)
	local field, pending = findVisible(section)
	if field and not pending then
		return refuse(player, "PendingUnusable")
	end
	return { ok = true, pending = if field then view(section, field :: string, pending) else nil }
end

-- Pays and draws a new candidate for `abilityId`. Nothing is spent on a refusal.
function RerollService.start(player: Player, abilityId: any): Result
	local blocked = gate(player)
	if blocked then
		return refuse(player, blocked)
	elseif not PlayerDataService.isPersistent(player) then
		return refuse(player, "NotPersistent") -- D7: never spend in a session that is not saved
	elseif type(abilityId) ~= "string" or #abilityId == 0 or #abilityId > MAX_ID_LENGTH then
		return refuse(player, "InvalidRequest")
	elseif not Abilities[abilityId] or not ProgressionService.hasAbility(player, abilityId) then
		return refuse(player, "NotOwned")
	end
	local skill = rolledSkill(player, abilityId)
	local coins = skill and Substats.Reroll.Coins[skill.rarity]
	if not skill or not coins then
		return refuse(player, "NotEligible")
	end
	local section = PlayerDataService.getSection(player, SECTION)
	local field, pending = findVisible(section)
	if field then
		if not pending then
			return refuse(player, "PendingUnusable")
		end
		return refuse(player, "Pending", { pending = view(section, field :: string, pending) }) -- never charged twice
	end

	local candidate = SubstatRoller.roll(rng, skill.rarity, Substats) -- drawn outside the transaction
	if not candidate then
		return refuse(player, "NotEligible")
	end
	local target = fieldFor(abilityId)
	local record = { abilityId = abilityId, txn = HttpService:GenerateGUID(false), v = candidate.v, stats = candidate.stats, at = os.time() }
	local cost = { coins = coins, resources = { [Substats.Reroll.Resource] = Substats.Reroll.Crystals } }
	local ok, reason = PlayerDataService.transact(player, cost, SECTION, function(data)
		if findVisible(data) then
			error("a pending reroll already exists", 0)
		end
		data[target] = record
	end)
	if not ok then
		return refuse(player, if reason == "MutatorFailed" then "Pending" else reason or "InvalidRequest")
	end
	local written = PlayerDataService.getSection(player, SECTION)
	local shown = view(written, target, record)
	Log.info("REROLL_STARTED", MODULE, { userId = player.UserId, abilityId = abilityId, txn = record.txn, coins = coins })
	if not PlayerDataService.flush(player) then
		Log.warn("REROLL_NOT_CONFIRMED", MODULE, { userId = player.UserId, operation = "start", txn = record.txn })
		return { ok = false, reason = "NotConfirmed", pending = shown }
	end
	return { ok = true, pending = shown }
end

-- Resolves the visible pending whose txn is `txn`: accept applies the candidate,
-- decline keeps the current roll. Removing the pending and applying it are one update.
local function resolve(player: Player, txn: any, accept: boolean): Result
	local blocked = gate(player)
	if blocked then
		return refuse(player, blocked)
	elseif type(txn) ~= "string" or #txn == 0 or #txn > MAX_TXN_LENGTH then
		return refuse(player, "InvalidRequest")
	end
	local section = PlayerDataService.getSection(player, SECTION)
	local field, pending = findVisible(section)
	if field and not pending then
		return refuse(player, "PendingUnusable")
	elseif not field or pending.txn ~= txn then
		return refuse(player, "NoPending") -- already resolved, old or someone else's txn
	end
	local abilityId = pending.abilityId
	if accept and (fieldFor(abilityId) ~= field or not rolledSkill(player, abilityId)) then
		return refuse(player, "NotEligible") -- lost or no longer eligible: the pending stays saved
	end
	local ok = PlayerDataService.update(player, SECTION, function(data)
		local saved = ProfileSchema.validatePending(data[field :: string])
		if not saved or saved.txn ~= txn then
			error("pending changed", 0)
		end
		if accept then
			local rolls = rollField(field :: string)
			if type(data[rolls]) ~= "table" then
				data[rolls] = {}
			end
			data[rolls][abilityId] = { v = saved.v, stats = saved.stats }
		end
		data[field :: string] = nil
	end, true)
	if not ok then
		return refuse(player, "NoPending")
	end
	if accept then
		SkillService.refresh(player) -- recalculated before answering; roles and slots untouched
	end
	Log.info(if accept then "REROLL_ACCEPTED" else "REROLL_DECLINED", MODULE, { userId = player.UserId, abilityId = abilityId, txn = txn })
	local confirmed = PlayerDataService.flush(player)
	if not confirmed then
		Log.warn("REROLL_NOT_CONFIRMED", MODULE, { userId = player.UserId, operation = if accept then "accept" else "decline", txn = txn })
	end
	return { ok = true, confirmed = confirmed }
end

function RerollService.accept(player: Player, txn: any): Result
	return resolve(player, txn, true)
end

function RerollService.decline(player: Player, txn: any): Result
	return resolve(player, txn, false)
end

-- Remote entry (Remotes.Reroll): rate limit, then the action. Arguments are untrusted.
function RerollService.request(player: Player, action: any, arg: any): Result
	local now = os.clock()
	if now - (lastRequest[player] or -math.huge) < GameConfig.Skills.RerollCooldown then
		return refuse(player, "TooFast")
	end
	lastRequest[player] = now
	if action == "Get" then
		return RerollService.get(player)
	elseif action == "Start" then
		return RerollService.start(player, arg)
	elseif action == "Accept" then
		return RerollService.accept(player, arg)
	elseif action == "Decline" then
		return RerollService.decline(player, arg)
	end
	return refuse(player, "InvalidRequest")
end

---------------------------------------------------------------- administration
-- What the owner panel shows: every pending saved (visible or not), as stored.
function RerollService.describe(player: Player): { any }
	local section = PlayerDataService.getSection(player, SECTION)
	local list = {}
	for _, field in ProfileSchema.PENDING_FIELDS do
		local raw = type(section) == "table" and section[field]
		if raw ~= nil then
			local pending = ProfileSchema.validatePending(raw)
			table.insert(list, {
				field = field,
				abilityId = if pending then pending.abilityId else "",
				txn = if pending then pending.txn else "",
				usable = pending ~= nil,
				visible = table.find(visibleFields(), field) ~= nil,
			})
		end
	end
	return list
end

-- ADMINISTRATION ONLY (Owner Panel ClearPendingReroll): removes the visible
-- pendings, usable or not, without giving the cost back. A test pending hidden
-- with DevMode off is left alone. Returns (true, count) or (false, reason).
function RerollService.clearPendingAsAdmin(player: Player): (boolean, string | number)
	if not PlayerDataService.isReady(player) then
		return false, "NotReady"
	end
	local section = PlayerDataService.getSection(player, SECTION)
	local count = 0
	for _, field in visibleFields() do
		if type(section) == "table" and section[field] ~= nil then
			count += 1
		end
	end
	if count == 0 then
		return false, "NothingToClear"
	end
	local ok = PlayerDataService.update(player, SECTION, function(data)
		for _, field in visibleFields() do
			data[field] = nil
		end
	end, true)
	if not ok then
		return false, "NotReady"
	end
	Log.info("REROLL_PENDING_CLEARED", MODULE, { userId = player.UserId, count = count })
	return true, count
end

---------------------------------------------------------------- lifecycle
-- Lifecycle (called by Main.server; `start` is the reroll operation of the contract).
function RerollService.init()
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return RerollService
