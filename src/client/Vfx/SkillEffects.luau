-- Turns the server's skill announcements into what the player sees and hears.
-- The server (server/Skills, server/StatusEffects) decides everything; this
-- module only draws, and each stage starts from its own announcement:
--
--   SkillCast(castId, abilityId, caster, direction, castTime)   charge on the caster's hand; the caster's
--                                                               own client also plays the animation
--   SkillCancel(castId)                                         the cast was interrupted
--   SkillProjectile(castId, abilityId, origin, direction)       the projectile leaves the hand
--   SkillImpact(castId, abilityId, position, normal, outcome)   it stopped: "Hit", "Surface" or "Expired"
--   BossStatus(model, statusId, duration)                       a lasting effect on an enemy
--
-- What each skill looks like is a module in Vfx/Looks named after the ability id
-- (or the status id) with any of: animation (name in Config/VfxAssets),
-- charge(palm, duration, scope), release(palm, scope) -> seconds?, projectile(holder, scope) -> step?,
-- impact(position, normal, outcome, radius), status(model, scope) -> update?.
-- `release` (optional) runs when the projectile leaves the hand (never on a cancel):
-- what it puts in `scope` stays at the hand for the seconds it returns (a residue).
-- A look folder with versions (Looks/<id>/v1, v2, ...; LookVersions) shows the
-- version Config/VfxLooks makes active.
-- Sounds are looked up by the same id: Config/VfxAssets.Sounds[id].
--
-- Every handler takes one optional last argument, `lookVersion`, that the server
-- never sends: only the VFX Lab adapter (Effects/FireballSkill) passes it, to play
-- a given version for A/B comparison.
--
-- Returned: the handlers, keyed by announcement name (wired in Combat.client), and,
-- outside the iteration (metatable), the tool functions:
--   SkillEffects.clear(castId)     removes everything of one cast at once (no fade)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Abilities = require(Config:WaitForChild("Abilities"))
local Rules = require(Config:WaitForChild("GameConfig")).Vfx
local Cues = require(script.Parent.Cues)
local LookVersions = require(script.Parent.LookVersions)
local Particles = require(script.Parent.Particles)
local Preload = require(script.Parent.Preload)
local ProjectileVisual = require(script.Parent.ProjectileVisual)
local Quality = require(script.Parent.Quality)
local Scope = require(script.Parent.Scope)
local StatusVisual = require(script.Parent.StatusVisual)

local CAST_TIMEOUT = 1 -- seconds after the cast time before a cast nobody followed up is dropped
local MAX_HAND_OFFSET = 6 -- studs; a hand further than this from the server's origin is ignored (lag)
local HAND_PARTS = { "RightHand", "Right Arm" } -- R15, R6
local GRIP_ATTACHMENT = "RightGripAttachment"
local R6_PALM = CFrame.new(0, -1, 0) -- end of the R6 arm

local localPlayer = Players.LocalPlayer
local casts: { [number]: any } = {}
local looks: { [string]: any } = {}
local aimToken = 0

local function getLook(id: any, version: any)
	if type(id) ~= "string" then
		return nil
	end
	if looks[id] == nil then
		local module = script.Parent.Looks:FindFirstChild(id)
		looks[id] = if module and module:IsA("ModuleScript") then require(module) else false
	end
	local found = looks[id]
	local look = if found and LookVersions.isSet(found) then found.get(if type(version) == "string" then version else nil) else found or nil
	if look then
		Preload.textures(look.textures, id) -- once per id (Preload skips what it already asked for)
	end
	return look
end

-- At start: the textures of every look's active version, so the first cast already has them.
for _, module in script.Parent.Looks:GetChildren() do
	if module:IsA("ModuleScript") then
		getLook(module.Name)
	end
end

-- The part a skill is cast from and where the palm is on it.
local function findHand(character: Model): (BasePart?, CFrame)
	for _, name in HAND_PARTS do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local grip = part:FindFirstChild(GRIP_ATTACHMENT)
			return part, if grip and grip:IsA("Attachment") then grip.CFrame elseif name == "Right Arm" then R6_PALM else CFrame.identity
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil, CFrame.identity
end

-- The local character turns to where it is throwing and holds it for a moment.
local function faceAim(character: Model, direction: Vector3, seconds: number)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
	humanoid.AutoRotate = false
	aimToken += 1
	local token = aimToken
	task.delay(seconds, function()
		if token == aimToken and humanoid.Parent then
			humanoid.AutoRotate = true
		end
	end)
end

local handlers = {}

function handlers.SkillCast(castId: number, abilityId: string, caster: Player, direction: Vector3, castTime: number, lookVersion: string?)
	local look = getLook(abilityId, lookVersion)
	local character = typeof(caster) == "Instance" and caster:IsA("Player") and caster.Character
	if not look or not character then
		return
	end
	local hand, palmOffset = findHand(character)
	local isLocal = caster == localPlayer
	if not hand or not (isLocal or Quality.visible(hand.Position)) then
		return
	end
	local cast = { scope = Scope.new() }
	casts[castId] = cast
	cast.palm = cast.scope:add(Particles.attachment(hand, palmOffset))
	if isLocal then
		faceAim(character, direction, castTime + Rules.AimTurnTime)
		if look.animation then
			cast.track = Cues.animate(character, look.animation)
		end
	end
	if look.charge then
		look.charge(cast.palm, castTime, cast.scope)
	end
	local sound = Cues.sound(abilityId, "Charge", cast.palm)
	if sound then
		cast.scope:add(sound)
	end
	-- The server always follows a cast with a projectile or a cancel. If neither
	-- arrives (the caster left the game), the charge still goes away by itself.
	cast.scope:after(castTime + CAST_TIMEOUT, function()
		if casts[castId] == cast then
			casts[castId] = nil
		end
		cast.scope:fade()
	end)
end

function handlers.SkillCancel(castId: number)
	local cast = casts[castId]
	casts[castId] = nil
	if cast then
		if cast.track then
			cast.track:Stop(0.15)
		end
		cast.scope:fade()
	end
end

function handlers.SkillProjectile(castId: number, abilityId: string, origin: Vector3, direction: Vector3, lookVersion: string?)
	local look, def = getLook(abilityId, lookVersion), Abilities[abilityId]
	local cast = casts[castId]
	local from: Vector3? = nil
	local flight: { projectile: any?, residue: any? } = {}
	if cast then
		if cast.palm.Parent then
			from = cast.palm.WorldPosition
			if look and look.release then
				local residue = Scope.new()
				local seconds = look.release(cast.palm, residue)
				if type(seconds) == "number" and seconds > 0 then
					residue:after(seconds, function()
						residue:destroy()
					end)
					flight.residue = residue
				else
					residue:destroy()
				end
			end
		end
		cast.scope:fade() -- the charge leaves the hand
	end
	casts[castId] = nil
	if look and look.projectile and def and Quality.visible(origin) then
		if from and (from - origin).Magnitude > MAX_HAND_OFFSET then
			from = nil
		end
		flight.projectile = ProjectileVisual.launch({ origin = origin, direction = direction, speed = def.speed, range = def.range, from = from, build = look.projectile })
		Cues.sound(abilityId, "Launch", from or origin)
	end
	if flight.projectile or flight.residue then
		casts[castId] = flight
		local forgetAfter = (if def then def.range / def.speed else 0) + Rules.ImpactGrace + 0.1
		task.delay(forgetAfter, function() -- the visual ends by itself; forget it
			if casts[castId] == flight then
				casts[castId] = nil
			end
		end)
	end
end

function handlers.SkillImpact(castId: number, abilityId: string, position: Vector3, normal: Vector3, outcome: string, lookVersion: string?)
	local cast = casts[castId]
	casts[castId] = nil
	if cast then
		if cast.scope then
			cast.scope:fade() -- burst against a wall before it ever flew
		end
		if cast.projectile then
			cast.projectile:finish(position)
			cast.projectile = nil
		end
		if cast.residue and not cast.residue:isEnded() then
			casts[castId] = cast -- a short flight: the hand residue is still playing (forgotten by its timer)
		end
	end
	local look, def = getLook(abilityId, lookVersion), Abilities[abilityId]
	if look and look.impact and def and Quality.visible(position) then
		look.impact(position, normal, outcome, def.blastRadius)
		if outcome ~= "Expired" then
			Cues.sound(abilityId, "Impact", position)
		end
	end
end

function handlers.BossStatus(model: Model, statusId: string, duration: number, lookVersion: string?)
	local look = getLook(statusId, lookVersion)
	if look and look.status and typeof(model) == "Instance" and model:IsA("Model") and model.PrimaryPart and Quality.visible(model.PrimaryPart.Position) then
		-- A version played on purpose (lab) is its own visual, so A/B never merges two versions.
		local key = if type(lookVersion) == "string" then `{statusId}@{lookVersion}` else statusId
		StatusVisual.apply(model, key, duration, look.status)
	end
end

-- Tool functions (VFX Lab adapter). Kept off the handler table so Combat.client,
-- which wires every handler to a CombatFx kind, never sees them.
local tools = {}

function tools.clear(castId: number)
	local cast = casts[castId]
	casts[castId] = nil
	if not cast then
		return
	end
	if cast.track then
		cast.track:Stop(0)
	end
	if cast.scope then
		cast.scope:destroy()
	end
	if cast.projectile then
		cast.projectile:destroy()
	end
	if cast.residue then
		cast.residue:destroy()
	end
end

return setmetatable(handlers, { __index = tools })
