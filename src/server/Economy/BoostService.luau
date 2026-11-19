--!strict
-- Consumables (potions; Game Design V2 §24 B4; contract
-- docs/design-v2/PHASE3_CONTRACT.md section 5). Values in Config/Consumables.
--
-- Saved in the `boosts` section, per potion type: { tier = 1|2|3, remaining = s }.
-- Activation is one PlayerDataService.exchange: one unit is paid and the
-- section changes together, or nothing happens (a refusal never spends it):
--   none active          remaining = dose
--   same tier            remaining + dose (no stacked intensity)
--   higher tier          replaces: floor(remaining x oldBonus / newBonus) + dose
--   lower tier           refused, StrongerActive
--   above MaxSeconds     refused, DurationCap (time is never cut silently)
-- Time runs only while the player is online (HUB included): every TickSeconds
-- the online seconds since the last discount are taken off the section, so a
-- disconnect, a server change or a shutdown saves the true remaining time
-- (at most one tick is not counted). At 0 the bonus is removed.
-- The bonus reaches the game only through GainModifiers (source "Potion"),
-- which RewardService and MasteryService read where contract 4.2 allows. No
-- potion changes combat attributes. Nothing works in a session that is never
-- saved (NotPersistent).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Consumables = require(Config.Consumables)
local GameConfig = require(Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local GainModifiers = require(script.Parent.GainModifiers)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local TimeService = require(script.Parent.Parent.TimeService)

local MODULE = "BoostService"
local SECTION = "boosts"
local SECTION_VERSION = 1

local BoostService = {}

local economyEvent: RemoteEvent? = nil
local lastUse: { [Player]: number } = {}
-- Players whose potion clock runs: Unix second of the last discount. Without an
-- active potion a tick only reads the section: no update, no save mark.
local since: { [Player]: number } = {}
local begun: { [Player]: boolean } = {}

-- Whole basis points, so conversions are exact integer arithmetic.
local function points(typeName: string, tier: number): number
	return math.round(Consumables.Bonus[typeName][tier] * 10000)
end

local function isWhole(value: any, low: number, high: number): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= low and value <= high
end

-- { [type] = { tier, remaining } } of the saved section (a copy).
local function view(player: Player): { [string]: any }
	local data = PlayerDataService.getSection(player, SECTION)
	local boosts = {}
	if type(data) == "table" then
		for typeName in Consumables.Types do
			local entry = data[typeName]
			if type(entry) == "table" then
				boosts[typeName] = { tier = entry.tier, remaining = entry.remaining }
			end
		end
	end
	return boosts
end

-- GainModifiers follows the section: one bonus per active type, none otherwise.
local function applySources(player: Player, boosts: { [string]: any })
	for typeName, def in Consumables.Types do
		local entry = boosts[typeName]
		local bonus = if entry then Consumables.Bonus[typeName][entry.tier] else nil
		GainModifiers.setSource(player, Consumables.SourceId, def.kind, bonus)
	end
end

local function push(player: Player, boosts: { [string]: any })
	if economyEvent and player.Parent == Players then
		economyEvent:FireClient(player, { kind = "Boosts", now = TimeService.now(), boosts = boosts })
	end
end

local function stop(player: Player)
	since[player] = nil
	GainModifiers.clearSource(player, Consumables.SourceId)
end

-- Takes `seconds` of online time off every potion of a boosts table, in place;
-- a potion at 0 is removed. True if one ended. Pure (also the admin sandbox).
function BoostService.elapse(data: any, seconds: number): boolean
	local expired = false
	for typeName in Consumables.Types do
		local entry = data[typeName]
		if type(entry) == "table" then
			entry.remaining -= seconds
			if entry.remaining <= 0 then
				data[typeName] = nil
				expired = true
			end
		end
	end
	return expired
end

-- Takes the online seconds since the last discount off every active potion.
-- Does not yield. A clock that goes back gives nothing back.
local function settle(player: Player)
	local last = since[player]
	if not last then
		return
	end
	local now = TimeService.now()
	local elapsed = now - last
	if elapsed <= 0 then
		since[player] = math.max(last, now)
		return
	end
	local current = PlayerDataService.getSection(player, SECTION)
	local active = false
	for typeName in Consumables.Types do
		if type(current) == "table" and type(current[typeName]) == "table" then
			active = true
			break
		end
	end
	if not active then
		since[player] = now -- nothing to discount: no write
		return
	end
	local expired = false
	local ok = PlayerDataService.update(player, SECTION, function(data)
		expired = BoostService.elapse(data, elapsed)
	end, false)
	if not ok then
		stop(player) -- profile gone (left or lock lost): nothing more to count
		return
	end
	since[player] = now
	if expired then
		local boosts = view(player)
		applySources(player, boosts)
		push(player, boosts)
		Log.debug("BOOST_EXPIRED", MODULE, { userId = player.UserId })
	end
end

-- After the profile loaded: repairs the section, starts the clock, applies the bonuses.
local function begin(player: Player)
	if not PlayerDataService.isReady(player) or not PlayerDataService.isPersistent(player) or begun[player] then
		return
	end
	begun[player] = true
	PlayerDataService.update(player, SECTION, function(data)
		for key, entry in data do
			local typeName = key :: string
			if key ~= "v" then
				local valid = Consumables.Types[typeName] ~= nil
					and type(entry) == "table"
					and isWhole(entry.tier, 1, #Consumables.Tiers)
					and isWhole(entry.remaining, 1, math.huge)
				if valid then
					entry.remaining = math.min(entry.remaining, Consumables.MaxSeconds)
				else
					data[key] = nil
				end
			end
		end
		data.v = SECTION_VERSION
	end, false)
	since[player] = TimeService.now()
	local boosts = view(player)
	applySources(player, boosts)
	push(player, boosts)
end

-- The rule of contract 5.2 on one type's saved entry. Returns the new entry or
-- (nil, reason). Pure.
function BoostService.activate(current: any, typeName: string, tier: number): (any, string?)
	local dose, cap = Consumables.DoseSeconds, Consumables.MaxSeconds
	local remaining
	if type(current) ~= "table" then
		remaining = dose
	elseif tier == current.tier then
		remaining = current.remaining + dose
	elseif tier > current.tier then
		remaining = (current.remaining * points(typeName, current.tier)) // points(typeName, tier) + dose
	else
		return nil, "StrongerActive"
	end
	if remaining > cap then
		return nil, "DurationCap"
	end
	return { tier = tier, remaining = remaining }, nil
end

-- Handler of UseConsumable(resourceId) -> { ok, reason?, boosts }.
function BoostService.use(player: Player, resourceId: any): any
	local clock = os.clock()
	if clock - (lastUse[player] or -math.huge) < GameConfig.Economy.UseCooldown then
		Log.debug("BOOST_REJECTED", MODULE, { userId = player.UserId, reason = "TooFast" })
		return { ok = false, reason = "TooFast", boosts = view(player) }
	end
	lastUse[player] = clock
	local potion = if type(resourceId) == "string" then Consumables.Potions[resourceId] else nil
	local reason: string? = nil
	if not potion then
		reason = "UnknownItem"
	elseif not PlayerDataService.isReady(player) then
		reason = "NotReady"
	elseif not PlayerDataService.isPersistent(player) then
		reason = "NotPersistent"
	end
	if reason or not potion then
		Log.debug("BOOST_REJECTED", MODULE, { userId = player.UserId, reason = reason })
		return { ok = false, reason = reason, boosts = view(player) }
	end
	settle(player) -- the rule sees the true remaining time
	local id = resourceId :: string
	local result: any = nil
	local ok, why = PlayerDataService.exchange(player, { resources = { [id] = 1 } }, nil, SECTION, function(data)
		local entry, refusal = BoostService.activate(data[potion.type], potion.type, potion.tier)
		if not entry then
			return false, refusal
		end
		data[potion.type] = entry
		data.v = SECTION_VERSION
		result = entry
		return true
	end)
	local boosts = view(player)
	if not ok then
		local code = if why == "InsufficientResource" then "NoItem" else why
		Log.debug("BOOST_REJECTED", MODULE, { userId = player.UserId, item = id, reason = code })
		return { ok = false, reason = code, boosts = boosts }
	end
	applySources(player, boosts)
	push(player, boosts)
	Log.info("BOOST_USED", MODULE, { userId = player.UserId, item = id, tier = result.tier, remaining = result.remaining })
	return { ok = true, boosts = boosts }
end

-- Active potions of a player: { [type] = { tier, remaining } }.
function BoostService.get(player: Player): { [string]: any }
	return view(player)
end

---------------------------------------------------------------- administration
-- ADMINISTRATION ONLY (Owner Panel, Admin/EconomyActions).

-- The active potions after `seconds` more online time, on a copy (nothing
-- saved): shows when each one ends.
function BoostService.adminPreview(player: Player, seconds: number): { [string]: any }
	settle(player)
	local copy = view(player)
	BoostService.elapse(copy, seconds)
	return copy
end

-- Ends every active potion of the player now (the panel asks for confirmation).
function BoostService.adminEnd(player: Player): (boolean, string?)
	if not PlayerDataService.isPersistent(player) then
		return false, "NotPersistent"
	end
	settle(player)
	local ok, why = PlayerDataService.update(player, SECTION, function(data)
		for typeName in Consumables.Types do
			data[typeName] = nil
		end
	end, true)
	if not ok then
		return false, why
	end
	local boosts = view(player)
	applySources(player, boosts)
	push(player, boosts)
	return true
end

function BoostService.start()
	economyEvent = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("EconomyEvent") :: RemoteEvent?
	Players.PlayerAdded:Connect(function(player)
		if PlayerDataService.waitUntilReady(player) then
			begin(player)
		end
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			if PlayerDataService.waitUntilReady(player) then
				begin(player)
			end
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
		since[player] = nil
		begun[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Consumables.TickSeconds)
			for player in table.clone(since) do
				settle(player)
			end
		end
	end)
end

return BoostService
