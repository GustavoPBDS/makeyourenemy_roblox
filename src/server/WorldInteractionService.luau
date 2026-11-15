-- Objects and places of the map that players can find, with no script per object.
--
-- How the map registers them (Studio, or a scenery script):
--   Interactive object  Model or BasePart with the tag GameConfig.Quests.ObjectTag
--                       ("QuestObject") and a string attribute QuestObjectId.
--                       Optional attributes: ObjectText and ActionText (prompt
--                       texts), InteractDistance (studs), HoldDuration (seconds).
--   Region / place      BasePart with the tag GameConfig.Quests.RegionTag
--                       ("QuestRegion") and a string attribute QuestRegionId.
--                       Its volume is the place; make it CanCollide = false,
--                       Transparency = 1, CanTouch = true.
-- Ids are stable names chosen by the map author; several instances may share
-- an id (they then count as the same thing).
--
-- This service gives each object its prompt (key E: GameConfig.Controls.InteractKey),
-- checks every use on the server and announces it on GameEvents
-- (WorldInteraction / RegionEntered). What an interaction MEANS is decided by
-- whoever listens (QuestService), never by the object.
--
-- Server checks: the instance still carries the tag and a valid id, the player
-- has a living character, and that character is close enough (inside the
-- region's volume, for regions). The character's position is the best evidence
-- the server has for exploration; it is not proof against a client that moves
-- its own character (see docs/ARCHITECTURE.md).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local CombatService = require(script.Parent.CombatService)
local GameEvents = require(script.Parent.GameEvents)

local MODULE = "WorldInteractionService"
local Rules = GameConfig.Quests
local PROMPT_NAME = "QuestPrompt"
local MAX_ID_LENGTH = 100
local MIN_DISTANCE = 4
local MAX_HOLD = 10

local WorldInteractionService = {}
local attached: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local lastInteraction: { [Player]: number } = {}
local lastRegion: { [Player]: { [string]: number } } = {}

local function readId(instance: Instance, attribute: string): string?
	local id = instance:GetAttribute(attribute)
	return if type(id) == "string" and id ~= "" and #id <= MAX_ID_LENGTH then id else nil
end

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

local function distanceOf(instance: Instance): number
	local own = instance:GetAttribute("InteractDistance")
	if type(own) == "number" and own == own then
		return math.clamp(own, MIN_DISTANCE, Rules.MaxInteractDistance)
	end
	return Rules.InteractDistance
end

local function reject(player: Player, id: string?, reason: string)
	Log.debug("WORLD_INTERACTION_REJECTED", MODULE, { userId = player.UserId, id = id, reason = reason })
end

---------------------------------------------------------------- objects
-- `player` comes from the engine's prompt event; everything else is re-read
-- from the instance at this moment.
local function onTriggered(player: Player, instance: Instance)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or not player:IsDescendantOf(Players) then
		return
	end
	local objectId = readId(instance, Rules.ObjectIdAttribute)
	if not objectId or not instance:HasTag(Rules.ObjectTag) or not instance:IsDescendantOf(Workspace) then
		return reject(player, objectId, "NotAnObject")
	end
	local now = os.clock()
	if now - (lastInteraction[player] or 0) < Rules.InteractCooldown then
		return reject(player, objectId, "TooFast")
	end
	local root = CombatService.getAliveRoot(player)
	local position = positionOf(instance)
	if not root or not position then
		return reject(player, objectId, "NoCharacter")
	elseif (root.Position - position).Magnitude > distanceOf(instance) + Rules.DistanceTolerance then
		return reject(player, objectId, "TooFar")
	end
	lastInteraction[player] = now
	GameEvents.fire("WorldInteraction", player, { objectId = objectId, instance = instance })
end

local function attachObject(instance: Instance)
	if attached[instance] then
		return
	end
	local objectId = readId(instance, Rules.ObjectIdAttribute)
	if not objectId or not positionOf(instance) then
		Log.warn("WORLD_OBJECT_INVALID", MODULE, { path = instance:GetFullName(), reason = if objectId then "NotModelOrPart" else "MissingId" })
		return
	end
	attached[instance] = true
	local hold = instance:GetAttribute("HoldDuration")
	local objectText, actionText = instance:GetAttribute("ObjectText"), instance:GetAttribute("ActionText")
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ObjectText = if type(objectText) == "string" then objectText else ""
	prompt.ActionText = if type(actionText) == "string" then actionText else "Interact"
	prompt.KeyboardKeyCode = GameConfig.Controls.InteractKey
	prompt.HoldDuration = if type(hold) == "number" and hold == hold then math.clamp(hold, 0, MAX_HOLD) else 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = distanceOf(instance)
	prompt.Parent = instance -- destroyed with it, and its connection too
	prompt.Triggered:Connect(function(player)
		onTriggered(player, instance)
	end)
end

---------------------------------------------------------------- regions
local function isInside(region: BasePart, position: Vector3): boolean
	local offset = region.CFrame:PointToObjectSpace(position)
	local half = region.Size / 2
	local slack = Rules.DistanceTolerance
	return math.abs(offset.X) <= half.X + slack and math.abs(offset.Y) <= half.Y + slack and math.abs(offset.Z) <= half.Z + slack
end

local function onTouched(region: BasePart, hit: Instance)
	if typeof(hit) ~= "Instance" then
		return
	end
	local character = hit.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	local regionId = readId(region, Rules.RegionIdAttribute)
	if not regionId or not region:HasTag(Rules.RegionTag) or not region:IsDescendantOf(Workspace) then
		return
	end
	local seen = lastRegion[player]
	if not seen then
		seen = {}
		lastRegion[player] = seen
	end
	local now = os.clock()
	if now - (seen[regionId] or -math.huge) < Rules.RegionCooldown then
		return -- Touched fires many times while walking through
	end
	local root = CombatService.getAliveRoot(player)
	if not root or not isInside(region, root.Position) then
		return reject(player, regionId, "NotInside")
	end
	seen[regionId] = now
	GameEvents.fire("RegionEntered", player, { regionId = regionId, instance = region })
end

local function attachRegion(instance: Instance)
	if attached[instance] then
		return
	end
	local regionId = readId(instance, Rules.RegionIdAttribute)
	if not regionId or not instance:IsA("BasePart") then
		Log.warn("WORLD_REGION_INVALID", MODULE, { path = instance:GetFullName(), reason = if regionId then "NotAPart" else "MissingId" })
		return
	end
	attached[instance] = true
	instance.Touched:Connect(function(hit)
		onTouched(instance, hit)
	end)
end

function WorldInteractionService.start()
	for tag, attach in { [Rules.ObjectTag] = attachObject, [Rules.RegionTag] = attachRegion } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(attach)
		for _, instance in CollectionService:GetTagged(tag) do
			attach(instance)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		lastInteraction[player] = nil
		lastRegion[player] = nil
	end)
end

return WorldInteractionService
