--!strict
-- Merchants (Game Design V2 §24 B5; contract docs/design-v2/PHASE3_CONTRACT.md
-- sections 5.4 and 6). Rules live in server/Economy/ShopService; the client only
-- shows what ShopAction("Get") answers.
--
-- REGRA: stocks (basic unlimited; advanced 2 per type per day per player; the
-- traveling merchant: 3 rotating offers, 1 unit each per player, every 4 h for
-- 30 min; changing servers renews nothing). PROVISÓRIO: prices and placement.
local Consumables = require(script.Parent.Consumables)

local Shop = {}

Shop.MaxQuantity = 10 -- units per purchase request (unlimited offers)

-- Price by potion type and tier (Basic, Advanced, Superior). PROVISÓRIO.
Shop.Prices = {
	Experience = { 10, 110, 710 },
	Wealth = { 10, 110, 710 },
	Fortune = { 5, 70, 350 },
	Mastery = { 10, 90, 490 },
}

-- Daily stock per player by tier (nil = unlimited). Resets at Brasília midnight.
Shop.DailyLimit = { [2] = 2 } :: { [number]: number }

-- Permanent merchant (HUB): basic and advanced potions of the four types.
-- Superior potions are sold only by the traveling merchant.
Shop.Permanent = {
	MerchantId = "Permanent",
	Tiers = { 1, 2 },
}

Shop.Traveling = {
	MerchantId = "Traveling",
	Pool = { "ExperienceSuperior", "WealthSuperior", "FortuneSuperior", "MasterySuperior" },
	Offers = 3, -- drawn per slot from the pool, the same on every server
	PerOffer = 1, -- units per offer per player per window
	InteractDistance = 16, -- server-side barrier for buying (not a proof of position)
	Revision = 1, -- changes the draw when the pool changes incompatibly
}

-- Where the merchants stand. Map objects win: tag "Merchant" with attribute
-- MerchantId = "Permanent", and parts tagged "MerchantSpot" for the traveling
-- merchant. Without them, PROVISIONAL spots around the HUB spawn are used
-- (offsets from the SpawnLocation; the place's map is the owner's). Chosen on
-- testar2's SpawnPlaza: the diagonals at 24 studs are free paving.
Shop.Placement = {
	MerchantTag = "Merchant",
	SpotTag = "MerchantSpot",
	PermanentOffset = Vector3.new(24, 0, 24),
	TravelingOffsets = { Vector3.new(-24, 0, 24), Vector3.new(24, 0, -24), Vector3.new(-24, 0, -24) },
	PromptDistance = 12,
}

-- Every offer, by id (= the resource it sells): { resourceId, type, tier,
-- price, dailyLimit?, merchant }.
Shop.Offers = {} :: { [string]: any }
for _, typeName in Consumables.TypeOrder do
	for _, tier in Shop.Permanent.Tiers do
		local id = typeName .. Consumables.Tiers[tier]
		Shop.Offers[id] = { resourceId = id, type = typeName, tier = tier, price = Shop.Prices[typeName][tier], dailyLimit = Shop.DailyLimit[tier], merchant = Shop.Permanent.MerchantId }
	end
end
for _, id in Shop.Traveling.Pool do
	local potion = Consumables.Potions[id]
	Shop.Offers[id] = { resourceId = id, type = potion.type, tier = potion.tier, price = Shop.Prices[potion.type][potion.tier], merchant = Shop.Traveling.MerchantId }
end

return Shop
