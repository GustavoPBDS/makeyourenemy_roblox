-- Owner administration: economy of Phase 3 (X-A). Read-only views; potions are
-- given and taken by the per-resource actions of ResourceActions. Actions that
-- change active potions or stock wait for BoostService / ShopService (Desktop,
-- contract docs/design-v2/PHASE3_CONTRACT.md section 8.5), requested through
-- docs/WORK_IN_PROGRESS.md.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Resources = require(ReplicatedStorage.Shared.Config.Resources)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local ResourceService = require(script.Parent.Parent.ResourceService)
local TimeService = require(script.Parent.Parent.TimeService)
local BoostService = require(script.Parent.Parent.Economy.BoostService)
local GainModifiers = require(script.Parent.Parent.Economy.GainModifiers)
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
