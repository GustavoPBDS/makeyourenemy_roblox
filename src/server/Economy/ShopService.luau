--!strict
-- Merchants (Game Design V2 §24 B5; contract docs/design-v2/PHASE3_CONTRACT.md
-- section 6). Offers, prices and stocks only from Config/Shop; calendar only
-- from TimeService (server clock).
--
-- Permanent merchant (HUB): basic potions without limit, advanced ones by a
-- daily stock per player (Brasília day). Traveling merchant: open for 30 min at
-- the start of every 4 h slot; 3 offers drawn from Config/Shop.Traveling.Pool
-- by the slot id (the same on every server), 1 unit each per player; stands on
-- a MerchantSpot drawn by the same seed; bought only near it (server check).
--
-- Saved in the `shop` section: { v, dayId, daily = { [offerId] = bought },
-- slotId, traveling = { [offerId] = bought } }. Periods never go back: a clock
-- behind the saved period keeps the saved counts. A purchase is one
-- PlayerDataService.exchange: coins paid, potions granted and the stock counted
-- together, with the stock checked inside it (double clicks, replays).
-- Nothing is bought in a session that is never saved (NotPersistent).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage.Shared.Config
local Calendar = require(Config.Calendar)
local Consumables = require(Config.Consumables)
local GameConfig = require(Config.GameConfig)
local Shop = require(Config.Shop)
local Log = require(ReplicatedStorage.Shared.Log)
local BoostService = require(script.Parent.BoostService)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local TimeService = require(script.Parent.Parent.TimeService)

local MODULE = "ShopService"
local SECTION = "shop"
local SECTION_VERSION = 1
local MAX_ID_LENGTH = 64
local PARK_MILLER = 2147483647
local NPC_SIZE = Vector3.new(3, 6, 3)
local NPC_NAMES = { Permanent = "PermanentMerchant", Traveling = "TravelingMerchant" }
local NPC_COLORS = { Permanent = Color3.fromRGB(90, 160, 255), Traveling = Color3.fromRGB(255, 170, 60) }
local NPC_TITLES = { Permanent = "Mercador (provisório)", Traveling = "Mercador viajante (provisório)" }

local ShopService = {}

local lastAsk: { [Player]: number } = {}
local economyEvent: RemoteEvent? = nil
local npcs: { [string]: BasePart } = {}
local openSlot: number? = nil -- slot whose traveling merchant is open on this server
local missingSpotLogged: number? = nil

---------------------------------------------------------------- draws (pure)
local function nextRandom(state: number): number
	return (state * 48271) % PARK_MILLER
end

local function seedOf(slotId: number): number
	local seed = (slotId * 31 + Shop.Traveling.Revision) % PARK_MILLER
	return if seed == 0 then 1 else seed
end

-- The traveling merchant's offers of one slot: Offers ids of the pool,
-- deterministic (same slot, same offers on every server).
function ShopService.travelingOffers(slotId: number): { string }
	local ids = table.clone(Shop.Traveling.Pool)
	table.sort(ids)
	local state = seedOf(slotId)
	for index = #ids, 2, -1 do
		state = nextRandom(state)
		local other = state % index + 1
		ids[index], ids[other] = ids[other], ids[index]
	end
	local offers = {}
	for index = 1, math.min(Shop.Traveling.Offers, #ids) do
		table.insert(offers, ids[index])
	end
	table.sort(offers)
	return offers
end

-- Index (1..count) of the spot of one slot; nil without spots.
function ShopService.spotIndex(slotId: number, count: number): number?
	if count < 1 then
		return nil
	end
	return nextRandom(nextRandom(seedOf(slotId))) % count + 1
end

---------------------------------------------------------------- world
local function runtimeFolder(): Instance
	local runtime = Workspace:FindFirstChild(GameConfig.World.RuntimeFolder)
	if not runtime then
		runtime = Instance.new("Folder")
		runtime.Name = GameConfig.World.RuntimeFolder
		runtime.Parent = Workspace
	end
	return runtime :: Instance
end

local function hubPosition(): Vector3
	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn and spawn:IsA("BasePart") then
		return spawn.Position + Vector3.new(0, spawn.Size.Y / 2, 0)
	end
	return GameConfig.Arena.HubFallback
end

local function positionOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	end
	return nil
end

-- Floor-level spots for the traveling merchant, in a fixed order.
local function travelingSpots(): { Vector3 }
	local tagged = {}
	for _, inst in CollectionService:GetTagged(Shop.Placement.SpotTag) do
		local position = positionOf(inst)
		if position then
			table.insert(tagged, { key = `{inst:GetFullName()}|{position}`, position = position })
		end
	end
	local spots = {}
	if #tagged > 0 then
		table.sort(tagged, function(a, b)
			return a.key < b.key
		end)
		for _, spot in tagged do
			table.insert(spots, spot.position)
		end
	else
		local hub = hubPosition()
		for _, offset in Shop.Placement.TravelingOffsets do
			table.insert(spots, hub + offset)
		end
	end
	return spots
end

local function permanentSpot(): (Vector3, boolean)
	for _, inst in CollectionService:GetTagged(Shop.Placement.MerchantTag) do
		local position = inst:GetAttribute("MerchantId") == Shop.Permanent.MerchantId and positionOf(inst)
		if position then
			return position, true
		end
	end
	return hubPosition() + Shop.Placement.PermanentOffset, false
end

-- A provisional merchant: a plain part with a prompt (E opens the shop on the
-- client). Invisible when the map already has its own model there.
local function placeNpc(merchantId: string, position: Vector3, mapModel: boolean)
	local part = Instance.new("Part")
	part.Name = NPC_NAMES[merchantId]
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Size = NPC_SIZE
	part.Color = NPC_COLORS[merchantId]
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = if mapModel then 1 else 0
	part.CFrame = CFrame.new(position + Vector3.new(0, NPC_SIZE.Y / 2, 0))
	part:SetAttribute("MerchantId", merchantId)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = NPC_TITLES[merchantId]
	prompt.ActionText = "Loja"
	prompt.KeyboardKeyCode = GameConfig.Controls.InteractKey
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = Shop.Placement.PromptDistance
	prompt:SetAttribute("MerchantId", merchantId)
	prompt.Parent = part
	if not mapModel then
		local sign = Instance.new("BillboardGui")
		sign.Size = UDim2.fromOffset(220, 40)
		sign.StudsOffset = Vector3.new(0, NPC_SIZE.Y / 2 + 1.5, 0)
		sign.AlwaysOnTop = false
		sign.MaxDistance = 80
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Font = Enum.Font.GothamBold
		text.TextScaled = true
		text.TextColor3 = Color3.new(1, 1, 1)
		text.TextStrokeTransparency = 0.3
		text.Text = NPC_TITLES[merchantId]
		text.Parent = sign
		sign.Parent = part
	end
	part.Parent = runtimeFolder()
	npcs[merchantId] = part
end

local function removeNpc(merchantId: string)
	local part = npcs[merchantId]
	npcs[merchantId] = nil
	if part then
		part:Destroy()
	end
end

local function broadcast(message: any)
	if economyEvent then
		economyEvent:FireAllClients(message)
	end
end

-- Opens or closes the traveling merchant to match the calendar. The notice
-- never carries the place.
local function syncTraveling()
	local window = TimeService.merchantWindow()
	if window.active and openSlot ~= window.slotId then
		removeNpc(Shop.Traveling.MerchantId)
		local spots = travelingSpots()
		local index = ShopService.spotIndex(window.slotId, #spots)
		openSlot = window.slotId
		if not index then
			if missingSpotLogged ~= window.slotId then
				missingSpotLogged = window.slotId
				Log.warn("MERCHANT_NO_SPOT", MODULE, { slotId = window.slotId })
			end
			return
		end
		placeNpc(Shop.Traveling.MerchantId, spots[index], false)
		broadcast({ kind = "MerchantOpened", closesAt = window.closesAt })
		Log.info("MERCHANT_OPENED", MODULE, { slotId = window.slotId })
	elseif not window.active and openSlot ~= nil then
		openSlot = nil
		removeNpc(Shop.Traveling.MerchantId)
		broadcast({ kind = "MerchantClosed", opensAt = window.opensAt + Calendar.MerchantSlotSeconds })
		Log.info("MERCHANT_CLOSED", MODULE, { slotId = window.slotId })
	end
end

---------------------------------------------------------------- stock
-- The saved period counts that apply now (periods never go back).
local function boughtNow(data: any, offerId: string, dayId: number, slotId: number): number
	local offer = Shop.Offers[offerId]
	if offer.merchant == Shop.Traveling.MerchantId then
		local saved = if type(data.slotId) == "number" then data.slotId else -math.huge
		return if saved >= slotId and type(data.traveling) == "table" then data.traveling[offerId] or 0 else 0
	end
	local saved = if type(data.dayId) == "number" then data.dayId else -math.huge
	return if saved >= dayId and type(data.daily) == "table" then data.daily[offerId] or 0 else 0
end

local function limitOf(offerId: string): number?
	local offer = Shop.Offers[offerId]
	return if offer.merchant == Shop.Traveling.MerchantId then Shop.Traveling.PerOffer else offer.dailyLimit
end

local function offerView(data: any, offerId: string, dayId: number, slotId: number): any
	local offer = Shop.Offers[offerId]
	local limit = limitOf(offerId)
	local bought = boughtNow(data, offerId, dayId, slotId)
	return {
		id = offerId,
		resourceId = offer.resourceId,
		type = offer.type,
		tier = offer.tier,
		price = offer.price,
		limit = limit,
		bought = bought,
		left = if limit then math.max(0, limit - bought) else nil,
	}
end

---------------------------------------------------------------- actions
local function describe(player: Player, at: number?): any
	local now = at or TimeService.now()
	local dayId = TimeService.dayId(now)
	local window = TimeService.merchantWindow(now)
	local data = PlayerDataService.getSection(player, SECTION) or {}
	local permanent = {}
	for _, typeName in Consumables.TypeOrder do
		for _, tier in Shop.Permanent.Tiers do
			table.insert(permanent, offerView(data, typeName .. Consumables.Tiers[tier], dayId, window.slotId))
		end
	end
	local traveling: any = {
		active = window.active,
		present = at == nil and window.active and npcs[Shop.Traveling.MerchantId] ~= nil,
		opensAt = window.opensAt,
		closesAt = window.closesAt,
		nextOpensAt = window.opensAt + Calendar.MerchantSlotSeconds,
	}
	if window.active then
		traveling.offers = {}
		for _, offerId in ShopService.travelingOffers(window.slotId) do
			table.insert(traveling.offers, offerView(data, offerId, dayId, window.slotId))
		end
	end
	return {
		ok = true,
		now = now,
		coins = PlayerDataService.getCoins(player) or 0,
		persistent = PlayerDataService.isPersistent(player),
		permanent = permanent,
		daily = { dayId = dayId, endsAt = (TimeService.period("Day", now) :: any).endsAt },
		traveling = traveling,
		boosts = BoostService.get(player),
	}
end

local function isWholeIn(value: any, low: number, high: number): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= low and value <= high
end

local function nearTraveling(player: Player): boolean
	local npc = npcs[Shop.Traveling.MerchantId]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not npc or not root or not root:IsA("BasePart") then
		return false
	end
	local offset = root.Position - npc.Position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= Shop.Traveling.InteractDistance
end

local function buy(player: Player, offerId: any, quantity: any): any
	local function refuse(reason: string): any
		Log.debug("SHOP_REJECTED", MODULE, { userId = player.UserId, offer = tostring(offerId), reason = reason })
		return { ok = false, reason = reason, coins = PlayerDataService.getCoins(player) or 0 }
	end
	if type(offerId) ~= "string" or #offerId > MAX_ID_LENGTH or not Shop.Offers[offerId] then
		return refuse("UnknownOffer")
	end
	local amount = if quantity == nil then 1 else quantity
	if not isWholeIn(amount, 1, Shop.MaxQuantity) then
		return refuse("InvalidQuantity")
	end
	if not PlayerDataService.isPersistent(player) then
		return refuse("NotPersistent")
	end
	local offer = Shop.Offers[offerId]
	local now = TimeService.now()
	local dayId = TimeService.dayId(now)
	local window = TimeService.merchantWindow(now)
	if offer.merchant == Shop.Traveling.MerchantId then
		if not window.active or openSlot ~= window.slotId then
			return refuse("Closed")
		elseif not table.find(ShopService.travelingOffers(window.slotId), offerId) then
			return refuse("NotOffered")
		elseif not npcs[Shop.Traveling.MerchantId] then
			return refuse("MerchantAbsent")
		elseif not nearTraveling(player) then
			return refuse("TooFar")
		end
	end
	local limit = limitOf(offerId)
	local price = offer.price * amount
	local ok, why = PlayerDataService.exchange(player, { coins = price }, { resources = { [offer.resourceId] = amount } }, SECTION, function(data)
		data.v = SECTION_VERSION
		local traveling = offer.merchant == Shop.Traveling.MerchantId
		local periodKey, countsKey, period = "dayId", "daily", dayId
		if traveling then
			periodKey, countsKey, period = "slotId", "traveling", window.slotId
		end
		local saved = data[periodKey]
		if type(saved) ~= "number" or saved < period then
			data[periodKey] = period -- a new period: the old counts go
			data[countsKey] = {}
		end -- a clock behind the saved period keeps counting in the saved one
		if type(data[countsKey]) ~= "table" then
			data[countsKey] = {}
		end
		local bought = data[countsKey][offerId] or 0
		if limit and bought + amount > limit then
			return false, "SoldOut"
		end
		if limit then
			data[countsKey][offerId] = bought + amount
		end
		return true
	end)
	if not ok then
		return refuse(why or "Failed")
	end
	Log.info("SHOP_PURCHASE", MODULE, { userId = player.UserId, offer = offerId, quantity = amount, price = price })
	return {
		ok = true,
		coins = PlayerDataService.getCoins(player) or 0,
		granted = { resourceId = offer.resourceId, amount = amount },
		offer = offerView(PlayerDataService.getSection(player, SECTION) or {}, offerId, dayId, window.slotId),
	}
end

-- ADMINISTRATION ONLY (Owner Panel): what Get would answer at instant `at`, from
-- the saved stock (a pure read: no clock, NPC or data changes).
function ShopService.adminPreview(player: Player, at: number): any
	return describe(player, at)
end

-- Handler of ShopAction("Get" | "Buy", offerId?, quantity?).
function ShopService.handle(player: Player, action: any, offerId: any, quantity: any): any
	local clock = os.clock()
	if clock - (lastAsk[player] or -math.huge) < GameConfig.Economy.ShopCooldown then
		Log.debug("SHOP_REJECTED", MODULE, { userId = player.UserId, reason = "TooFast" })
		return { ok = false, reason = "TooFast" }
	end
	lastAsk[player] = clock
	if action ~= "Get" and action ~= "Buy" then
		Log.debug("SHOP_REJECTED", MODULE, { userId = player.UserId, reason = "InvalidAction" })
		return { ok = false, reason = "InvalidAction" }
	elseif not PlayerDataService.isReady(player) then
		return { ok = false, reason = "NotReady" }
	end
	if action == "Get" then
		return describe(player)
	end
	return buy(player, offerId, quantity)
end

function ShopService.start()
	economyEvent = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("EconomyEvent") :: RemoteEvent?
	local position, mapModel = permanentSpot()
	placeNpc(Shop.Permanent.MerchantId, position, mapModel)
	syncTraveling()
	task.spawn(function()
		while true do
			task.wait(Calendar.BoundaryCheckSeconds)
			syncTraveling()
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		local window = TimeService.merchantWindow()
		if economyEvent and openSlot == window.slotId and npcs[Shop.Traveling.MerchantId] then
			economyEvent:FireClient(player, { kind = "MerchantOpened", closesAt = window.closesAt })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastAsk[player] = nil
	end)
end

return ShopService
