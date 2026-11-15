-- Player item collection. Starter items are always owned; unlocked items are
-- stored in the player's persistent data, read and changed only through
-- PlayerDataService. The game never removes an item; only the owner's
-- administration can (removeItem).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local Items = require(Config.Items)
local PlayerDataService = require(script.Parent.PlayerDataService)

local InventoryService = {}

local starterItems: { [string]: boolean } = {}
for _, itemId in GameConfig.StarterItems do
	starterItems[itemId] = true
end

function InventoryService.owns(player: Player, itemId: string): boolean
	if starterItems[itemId] then
		return true
	end
	return PlayerDataService.hasItem(player, itemId)
end

-- Yields until the player's data is loaded. Only ids that exist in Config/Items.
function InventoryService.getItemIds(player: Player): { string }
	local ids = table.clone(GameConfig.StarterItems)
	if PlayerDataService.waitUntilReady(player) then
		for _, itemId in PlayerDataService.getItemIds(player) do
			if Items[itemId] and not starterItems[itemId] then
				table.insert(ids, itemId)
			end
		end
	end
	return ids
end

-- Returns true only if the item was newly added. An unlock is permanent
-- progress, so PlayerDataService saves it with priority.
function InventoryService.addItem(player: Player, itemId: string): boolean
	if not Items[itemId] or InventoryService.owns(player, itemId) then
		return false
	end
	return PlayerDataService.unlockItem(player, itemId)
end

-- ADMINISTRATION ONLY: (true) or (false, reason): "UnknownItem", "StarterItem"
-- (always owned, cannot be removed), "NotOwned".
function InventoryService.removeItem(player: Player, itemId: string): (boolean, string?)
	if type(itemId) ~= "string" or not Items[itemId] then
		return false, "UnknownItem"
	elseif starterItems[itemId] then
		return false, "StarterItem"
	elseif not PlayerDataService.removeItem(player, itemId) then
		return false, "NotOwned"
	end
	return true, nil
end

function InventoryService.isStarter(itemId: string): boolean
	return starterItems[itemId] == true
end

return InventoryService
