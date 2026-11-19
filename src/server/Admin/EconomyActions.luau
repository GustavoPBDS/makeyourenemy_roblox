-- Owner administration: economy of Phase 3 (X-A). Potions are given and taken
-- by the per-resource actions of ResourceActions. Here: views of coins, potions,
-- bonuses, stock and calendar; previews on copies (potions after N online
-- minutes, the merchants at a future instant: nothing saved, no clock moved, no
-- NPC placed); and ending the active potions (destructive, confirmed).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Resources = require(ReplicatedStorage.Shared.Config.Resources)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local ResourceService = require(script.Parent.Parent.ResourceService)
local TimeService = require(script.Parent.Parent.TimeService)
local BoostService = require(script.Parent.Parent.Economy.BoostService)
local GainModifiers = require(script.Parent.Parent.Economy.GainModifiers)
local ShopService = require(script.Parent.Parent.Economy.ShopService)
local Consumables = require(ReplicatedStorage.Shared.Config.Consumables)
local AdminConfig = require(script.Parent.AdminConfig)

local function sorted(map: { [string]: any }): { string }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

-- One line per table level, keys sorted (the `shop` section is the Desktop's format).
local function flat(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for _, key in sorted(value) do
		table.insert(parts, `{key}={flat(value[key])}`)
	end
	return "{" .. table.concat(parts, " ") .. "}"
end

local function economy(player: Player): string
	local held = {}
	for _, resourceId in sorted(Resources.Definitions) do
		local amount = ResourceService.get(player, resourceId)
		if amount > 0 then
			table.insert(held, `{resourceId} {amount}`)
		end
	end
	local multipliers = {}
	for _, kind in sorted(GainModifiers.Kinds) do
		table.insert(multipliers, `{kind} x{GainModifiers.multiplier(player, kind)}`)
	end
	local boosts, active = {}, BoostService.get(player)
	for _, kind in sorted(active) do
		local boost = active[kind]
		table.insert(boosts, `{kind} t{boost.tier} {boost.remaining}s`)
	end
	return `coins {PlayerDataService.getCoins(player)} | held {if #held > 0 then table.concat(held, ", ") else "-"}`
		.. ` | {table.concat(multipliers, ", ")} | boosts {if #boosts > 0 then table.concat(boosts, ", ") else "-"}`
		.. ` | shop {flat(PlayerDataService.getSection(player, "shop"))}`
end

local function potions(boosts: { [string]: any }): string
	local parts = {}
	for _, typeName in Consumables.TypeOrder do
		local boost = boosts[typeName]
		if boost then
			table.insert(parts, `{typeName} t{boost.tier} {boost.remaining}s x{1 + Consumables.Bonus[typeName][boost.tier]}`)
		end
	end
	return if #parts > 0 then table.concat(parts, ", ") else "none active"
end

local function shopAt(player: Player, t: number): string
	local view = ShopService.adminPreview(player, t)
	local permanent = {}
	for _, offer in view.permanent do
		if offer.limit then
			table.insert(permanent, `{offer.id} {offer.left}/{offer.limit}`)
		end
	end
	local traveling = view.traveling
	local offers = {}
	for _, offer in traveling.offers or {} do
		table.insert(offers, `{offer.id} {offer.price}c {offer.left}/{offer.limit}`)
	end
	return `at {t} day {view.daily.dayId} | stock {table.concat(permanent, ", ")}`
		.. ` | traveling {if traveling.active then "open" else "closed"} {traveling.opensAt}-{traveling.closesAt}`
		.. (if #offers > 0 then ` offers {table.concat(offers, ", ")}` else "")
end

local function calendar(t: number): string
	local window = TimeService.merchantWindow(t)
	return `at {t} | day {TimeService.dayId(t)} weekday {TimeService.weekday(t)} week {TimeService.weekId(t)}`
		.. ` | slot {window.slotId} merchant {if window.active then "open" else "closed"} {window.opensAt}-{window.closesAt}`
end

return {
	category = "Economy",
	actions = {
		{
			name = "ShowEconomy",
			label = "Show coins, potions, bonuses, stock",
			run = function(context)
				local now = economy(context.target)
				return true, nil, now, now
			end,
		},
		{
			-- The player's stock and the merchants at now + minutes (the traveling
			-- window lasts 30 min), from the saved counts (a stock of an older
			-- period shows as renewed). Read only.
			name = "ShowShop",
			label = "Show shop now + minutes",
			arg = { kind = "number", min = 0, max = AdminConfig.CalendarMaxHours * 60 },
			run = function(context)
				local now = TimeService.now()
				return true, nil, shopAt(context.target, now), shopAt(context.target, now + context.value * 60)
			end,
		},
		{
			-- On a copy: which potions are left after N more online minutes.
			name = "PreviewPotions",
			label = "Preview potions after N online minutes",
			arg = { kind = "number", min = 0, max = Consumables.MaxSeconds // 60 },
			run = function(context)
				return true, nil, potions(BoostService.get(context.target)), potions(BoostService.adminPreview(context.target, context.value * 60))
			end,
		},
		{
			name = "EndPotions",
			label = "End all active potions",
			destructive = true,
			persistent = true,
			run = function(context)
				local before = potions(BoostService.get(context.target))
				local ok, reason = BoostService.adminEnd(context.target)
				return ok, reason, before, `{potions(BoostService.get(context.target))} | Coins x{GainModifiers.multiplier(context.target, "Coins")}`
			end,
		},
		{
			-- Pure arithmetic on a given instant: the real clock is never moved.
			name = "ShowCalendar",
			label = "Show calendar now + hours",
			arg = { kind = "number", min = 0, max = AdminConfig.CalendarMaxHours },
			needsTarget = false,
			run = function(context)
				local now = TimeService.now()
				return true, nil, calendar(now), calendar(now + context.value * 3600)
			end,
		},
	},
}
