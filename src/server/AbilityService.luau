-- Validates and runs what a player triggers in combat besides the basic attack:
-- the fixed Dash and the skill equipped in a slot. The client only says WHICH
-- action ("Dash" or a slot number) and a direction; the server decides which
-- skill that is, whether it may be used, and every hit.
--
-- Each combat behaviour is its own module in server/Skills, named after the
-- `kind` of the definition (Projectile, Dash, ...): function(player, boss, def,
-- origin, direction, abilityId). A new kind is a new module there, not a change here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local Abilities = require(Config.Abilities)
local Log = require(ReplicatedStorage.Shared.Log)
local CombatService = require(script.Parent.CombatService)
local GameEvents = require(script.Parent.GameEvents)
local CombatFacts = require(script.Parent.Combat.CombatFacts)
local CooldownGate = require(script.Parent.Combat.CooldownGate)
local SkillService = require(script.Parent.SkillService)

local MODULE = "AbilityService"
local Combat = GameConfig.Combat
local DASH_ACTION = "Dash"
local MAX_DIRECTION_MAGNITUDE = 1000 -- rejects inf/garbage vectors

local AbilityService = {}
-- Next scheduled use per player (CooldownGate), keyed by skill id (or "Dash"): a
-- cooldown follows the skill, so moving it between slots or re-equipping it never
-- resets it.
local cooldowns: { [Player]: { [string]: number } } = {}
local behaviours: { [string]: any } = {}

local function getBehaviour(kind: any)
	if type(kind) ~= "string" then
		return nil
	end
	if behaviours[kind] == nil then
		local module = script.Parent.Skills:FindFirstChild(kind)
		behaviours[kind] = if module and module:IsA("ModuleScript") then require(module) else false
	end
	return behaviours[kind] or nil
end

-- (definition, cooldown key) for what the action means for this player, or nil.
local function resolve(player: Player, action: any): (any, string?)
	if action == DASH_ACTION then
		return Combat.Dash, DASH_ACTION
	end
	local abilityId = SkillService.getEquipped(player, action) -- nil unless a usable slot holds a skill the player has
	if not abilityId then
		return nil, nil
	end
	return Abilities[abilityId], abilityId
end

-- `action` and `direction` come from the client and are untrusted. `boss` is the
-- arena boss this player may hit (nil outside an encounter: the action still
-- plays, and hits nothing).
-- Returns (true, nil) or (false, reasonCode). Rejections are expected and only debug-logged.
function AbilityService.use(player: Player, boss, action: any, direction: any): (boolean, string?)
	local def, cooldownKey = resolve(player, action)
	if not def or not cooldownKey then
		return false, "InvalidAction"
	end
	if typeof(direction) ~= "Vector3" then
		return false, "InvalidDirection"
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local magnitude = flat.Magnitude
	if not (magnitude > 0.01 and magnitude < MAX_DIRECTION_MAGNITUDE) then -- also rejects NaN
		return false, "InvalidDirection"
	end

	local root = CombatService.getAliveRoot(player)
	if not root then
		return false, "PlayerDead"
	end

	local playerCooldowns = cooldowns[player]
	if not playerCooldowns then
		playerCooldowns = {}
		cooldowns[player] = playerCooldowns
	end
	local now = os.clock()
	if not CooldownGate.ready(playerCooldowns, cooldownKey, now, Combat.CooldownTolerance) then
		Log.debug("ABILITY_REJECTED", MODULE, { action = cooldownKey, userId = player.UserId, reason = "CooldownActive" })
		return false, "CooldownActive"
	end

	local behaviour = getBehaviour(def.kind)
	if not behaviour then
		Log.error("ABILITY_KIND_UNKNOWN", MODULE, { operation = "use", action = cooldownKey, kind = tostring(def.kind) })
		return false, "InvalidAction"
	end

	CooldownGate.commit(playerCooldowns, cooldownKey, now, def.cooldown)
	GameEvents.fire("SkillUsed", player, { abilityId = cooldownKey, ability = def })
	if CombatFacts.isMovement(def) then -- the server's record of a dash, for dodges
		CombatFacts.noteMovement(player, cooldownKey, def)
	end
	behaviour(player, boss, def, root.Position, flat.Unit, cooldownKey)
	return true, nil
end

Players.PlayerRemoving:Connect(function(player)
	cooldowns[player] = nil
end)

return AbilityService
