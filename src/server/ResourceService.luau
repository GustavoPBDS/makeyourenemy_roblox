-- Stackable resources (Reforge Crystal and, later, consumables and materials).
-- The rules live here; the amounts are saved and changed only through
-- PlayerDataService. The client only reads the attribute Resource_<id> on its
-- Player, kept up to date on load and after every change (including the ones
-- made inside PlayerDataService.transact by other systems).
-- Contract: docs/design-v2/PHASE1_CONTRACT.md section 3.2.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Shared.Log)
local Resources = require(ReplicatedStorage.Shared.Config.Resources)
local PlayerDataService = require(script.Parent.PlayerDataService)

local MODULE = "ResourceService"
local ATTRIBUTE_PREFIX = "Resource_"

local ResourceService = {}
ResourceService.ATTRIBUTE_PREFIX = ATTRIBUTE_PREFIX

local function isAmount(value: any): boolean
	return type(value) == "number" and value == value and value >= 1 and value % 1 == 0 and value <= 2 ^ 53
end

local function mirror(player: Player, resourceId: string, total: number)
	if Resources.Definitions[resourceId] and player.Parent then
		player:SetAttribute(ATTRIBUTE_PREFIX .. resourceId, total)
	end
end

function ResourceService.get(player: Player, resourceId: string): number
	return PlayerDataService.getResource(player, resourceId)
end

-- Gives `amount` of a resource. Returns (true) or (false, reason):
-- "UnknownResource", "InvalidAmount", "InvalidSource", "NotReady".
function ResourceService.grant(player: Player, resourceId: any, amount: any, source: any): (boolean, string?)
	if type(resourceId) ~= "string" or not Resources.Definitions[resourceId] then
		return false, "UnknownResource"
	elseif not isAmount(amount) then
		return false, "InvalidAmount"
	elseif type(source) ~= "string" or not table.find(Resources.Sources, source) then
		return false, "InvalidSource"
	end
	local total = PlayerDataService.addResource(player, resourceId, amount)
	if not total then
		return false, "NotReady"
	end
	Log.info("RESOURCE_GRANTED", MODULE, { userId = player.UserId, resource = resourceId, amount = amount, total = total, source = source })
	return true, nil
end

-- Takes `amount` of a resource if the player has it. Returns (true) or
-- (false, reason): "UnknownResource", "InvalidAmount", "NotReady", "Insufficient".
function ResourceService.spend(player: Player, resourceId: any, amount: any): (boolean, string?)
	if type(resourceId) ~= "string" or not Resources.Definitions[resourceId] then
		return false, "UnknownResource"
	elseif not isAmount(amount) then
		return false, "InvalidAmount"
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady"
	elseif not PlayerDataService.spendResource(player, resourceId, amount) then
		return false, "Insufficient"
	end
	return true, nil
end

function ResourceService.start()
	PlayerDataService.onResourceChanged(mirror)
	local function onPlayer(player: Player)
		if PlayerDataService.waitUntilReady(player) then
			for resourceId in Resources.Definitions do
				mirror(player, resourceId, PlayerDataService.getResource(player, resourceId))
			end
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
end

return ResourceService
