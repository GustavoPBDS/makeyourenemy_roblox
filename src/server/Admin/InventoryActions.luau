-- Owner administration: coins and summoning items. Only the existing data
-- entries are used, so a balance can never be negative or not a whole number.
local InventoryService = require(script.Parent.Parent.InventoryService)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local AdminConfig = require(script.Parent.AdminConfig)

local function coins(player: Player): number
	return PlayerDataService.getCoins(player) or 0
end

-- Brings the balance to `amount` with the normal add / spend entries.
local function setCoins(player: Player, amount: number): boolean
	local current = coins(player)
	if amount > current then
		return PlayerDataService.addCoins(player, amount - current) ~= nil
	elseif amount < current then
		return PlayerDataService.spendCoins(player, current - amount)
	end
	return true
end

return {
	category = "Inventory",
	actions = {
		{
			name = "AddCoins",
			label = "Add coins",
			arg = { kind = "number", min = 1, max = AdminConfig.MaxAmount },
			persistent = true,
			run = function(context)
				local before = coins(context.target)
				local total = PlayerDataService.addCoins(context.target, context.value)
				return total ~= nil, if total then nil else "NotReady", before, coins(context.target)
			end,
		},
		{
			name = "RemoveCoins",
			label = "Remove coins",
			arg = { kind = "number", min = 1, max = AdminConfig.MaxAmount },
			persistent = true,
			run = function(context)
				local before = coins(context.target)
				if before < context.value then
					return false, "NotEnoughCoins", before, before
				end
				local ok = PlayerDataService.spendCoins(context.target, context.value)
				return ok, if ok then nil else "NotReady", before, coins(context.target)
			end,
		},
		{
			name = "SetCoins",
			label = "Set coins",
			arg = { kind = "number", min = 0, max = AdminConfig.MaxAmount },
			destructive = true,
			persistent = true,
			run = function(context)
				local before = coins(context.target)
				local ok = setCoins(context.target, context.value)
				return ok, if ok then nil else "NotReady", before, coins(context.target)
			end,
		},
		{
			name = "GrantItem",
			label = "Grant item",
			arg = { kind = "item" },
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local ok = InventoryService.addItem(context.target, context.value)
				return ok, if ok then nil else "AlreadyOwned", nil, context.value
			end,
		},
		{
			name = "RemoveItem",
			label = "Remove item",
			arg = { kind = "item" },
			destructive = true,
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local ok, reason = InventoryService.removeItem(context.target, context.value)
				return ok, reason, context.value, nil
			end,
		},
	},
}
