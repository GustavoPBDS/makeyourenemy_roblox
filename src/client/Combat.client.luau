-- Combat input (basic attack + abilities) and the bridge from CombatFx to the VFX.
-- PC: click / ability keys. Touch: on-screen buttons from ContextActionService.
-- The server decides hits and damage; everything here is input or visual. The
-- visuals themselves live in client/Vfx (one module per effect); this script only
-- turns each CombatFx message into a Vfx.play call.
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Abilities = require(Config:WaitForChild("Abilities"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Vfx = require(script.Parent:WaitForChild("Vfx"))

local player = Players.LocalPlayer

local BASIC_ACTION = "BasicAttack"
-- Touch button positions inside the ContextActionService button area (bottom-right).
local BASIC_BUTTON_POSITION = UDim2.fromScale(0.35, 0.55)

local lastUse: { [string]: number } = {}

local function offCooldown(id: string, cooldown: number): boolean
	local now = os.clock()
	if now - (lastUse[id] or 0) < cooldown then
		return false
	end
	lastUse[id] = now
	return true
end

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Flat aim: movement direction (optional), else camera look, else character facing.
local function getAimDirection(preferMovement: boolean): Vector3?
	local root = getRoot()
	if not root then
		return nil
	end
	local humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
	if preferMovement and humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
		return humanoid.MoveDirection
	end
	local camera = workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	return flat.Unit
end

-- CombatFx -> Vfx -----------------------------------------------------------------
-- One function per message kind the server sends; each builds the context the
-- effect module documents. Argument order is the server's (CombatService.sendFx).

local fx = {}

function fx.BossHit(model: Model?, damage: number, critical: boolean?)
	Vfx.play("BossHit", { model = model, damage = damage, critical = critical })
end

function fx.PlayerHit(damage: number)
	Vfx.play("PlayerHit", { root = getRoot(), damage = damage })
end

-- Telegraph: boss turns red with a "!" until the hit lands.
function fx.BossWindup(model: Model?, windup: number)
	Vfx.play("BossWindup", { model = model, windup = windup })
end

function fx.Projectile(origin: Vector3, direction: Vector3, speed: number, range: number, radius: number)
	Vfx.play("Projectile", { origin = origin, direction = direction, speed = speed, range = range, radius = radius })
end

-- The local character is moved here (the client owns its physics). Movement, not a visual effect.
function fx.Dash(direction: Vector3, distance: number, duration: number)
	local root = getRoot()
	if not root then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.MaxForce = math.huge
	velocity.VectorVelocity = direction * (distance / duration)
	velocity.Parent = root
	Debris:AddItem(velocity, duration)
	Debris:AddItem(attachment, duration)
end

-- Boss ability telegraph (danger area on the ground). `quiet` skips the name popup
-- (extra strikes of a barrage). Without a model nothing is shown, as before.
function fx.BossAbility(abilityId: string, model: Model?, anchor: Vector3, direction: Vector3, quiet: boolean?)
	if not model then
		return
	end
	Vfx.play("BossAbility", { abilityId = abilityId, model = model, anchor = anchor, direction = direction, quiet = quiet, ignore = { player.Character } })
end

-- Skills with a cast, a projectile, an impact or a lasting effect are drawn by
-- the VFX kit (client/Vfx): SkillCast, SkillCancel, SkillProjectile, SkillImpact, BossStatus.
for kind, handler in require(script.Parent:WaitForChild("Vfx"):WaitForChild("SkillEffects")) do
	fx[kind] = handler
end

Remotes:WaitForChild("CombatFx").OnClientEvent:Connect(function(kind: string, ...)
	local handler = fx[kind]
	if handler then
		handler(...)
	end
end)

-- Input ----------------------------------------------------------------------
-- M1: basic attack. Q: the fixed Dash. Z / X / C / V: the skill equipped in slots
-- 1..4. The client only names the action ("Dash" or a slot number); the server
-- decides which skill that is and whether it may be used.

local BasicAttack = Remotes:WaitForChild("BasicAttack")
local UseAbility = Remotes:WaitForChild("UseAbility")
local Cooldowns = require(script.Parent:WaitForChild("Cooldowns"))

local Controls = GameConfig.Controls
local DASH_ACTION = "Dash"
local DASH_BUTTON_POSITION = UDim2.fromScale(0.1, 0.3)
local SLOT_BUTTON_POSITIONS = { UDim2.fromScale(0.35, 0.25), UDim2.fromScale(0.6, 0.25), UDim2.fromScale(0.35, 0), UDim2.fromScale(0.6, 0) }

ContextActionService:BindAction(BASIC_ACTION, function(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin and offCooldown(BASIC_ACTION, GameConfig.Combat.BasicCooldown) then
		BasicAttack:FireServer()
	end
	return Enum.ContextActionResult.Pass
end, true, Enum.UserInputType.MouseButton1)
ContextActionService:SetTitle(BASIC_ACTION, "ATK")
ContextActionService:SetPosition(BASIC_ACTION, BASIC_BUTTON_POSITION)

-- Binds one action (key + touch button). `cooldownId` is the skill id or "Dash".
local function bindAction(actionName: string, key: Enum.KeyCode, def, cooldownId: string, serverAction: any, position: UDim2?)
	ContextActionService:BindAction(actionName, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			local direction = getAimDirection(def.kind == "Dash")
			if direction and Cooldowns.isReady(cooldownId) then
				Cooldowns.start(cooldownId, def.cooldown)
				UseAbility:FireServer(serverAction, direction)
			end
		end
		return Enum.ContextActionResult.Pass
	end, true, key)
	ContextActionService:SetTitle(actionName, def.buttonTitle or def.name)
	if position then
		ContextActionService:SetPosition(actionName, position)
	end
end

bindAction(DASH_ACTION, Controls.DashKey, GameConfig.Combat.Dash, DASH_ACTION, DASH_ACTION, DASH_BUTTON_POSITION)

-- Slots follow the Loadout attribute ("id;id;;", already filtered by the server:
-- an empty or locked slot has no key binding and no touch button).
local function bindSlots()
	local loadout = string.split(player:GetAttribute("Loadout") or "", ";")
	for slot, key in Controls.SlotKeys do
		local actionName = "Skill_" .. slot
		ContextActionService:UnbindAction(actionName)
		local abilityId = loadout[slot]
		local def = abilityId and Abilities[abilityId]
		if def then
			bindAction(actionName, key, def, abilityId, slot, SLOT_BUTTON_POSITIONS[slot])
		end
	end
end
player:GetAttributeChangedSignal("Loadout"):Connect(bindSlots)
bindSlots()
