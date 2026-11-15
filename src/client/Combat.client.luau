-- Combat input (basic attack + abilities) and VFX.
-- PC: click / ability keys. Touch: on-screen buttons from ContextActionService.
-- The server decides hits and damage; everything here is input or visual.
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Abilities = require(Config:WaitForChild("Abilities"))
local BossAbilities = require(Config:WaitForChild("BossAbilities"))
local Elements = require(Config:WaitForChild("Elements"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local BASIC_ACTION = "BasicAttack"
local POPUP_TIME = 0.6
local FLASH_TIME = 0.25
local GLOW_REST_TRANSPARENCY = 0.6 -- matches the server-side ElementGlow
local DAMAGE_DEALT_COLOR = Color3.fromRGB(255, 240, 120)
local DAMAGE_TAKEN_COLOR = Color3.fromRGB(255, 70, 70)
local WARNING_COLOR = Color3.fromRGB(255, 60, 60)
local PROJECTILE_COLOR = Color3.fromRGB(110, 220, 255)
-- Boss ability warning area (flat shape on the ground)
local AREA_THICKNESS = 0.3
local AREA_START_TRANSPARENCY = 0.85
local AREA_END_TRANSPARENCY = 0.4
local AREA_FLASH_TIME = 0.25
local GROUND_RAY_LENGTH = 30
local GROUND_FALLBACK_OFFSET = 3 -- root-to-floor distance of a default rig
-- Touch button positions inside the ContextActionService button area (bottom-right).
local BASIC_BUTTON_POSITION = UDim2.fromScale(0.35, 0.55)

local lastUse: { [string]: number } = {}

local World = GameConfig.World

-- Server-created Workspace.Runtime.Bosses (nil until the first boss exists).
local function getBossFolder(): Instance?
	local runtime = workspace:FindFirstChild(World.RuntimeFolder)
	return runtime and runtime:FindFirstChild(World.BossesFolder)
end

-- Local-only folder for this client's VFX parts.
local function getEffectsFolder(): Instance
	local runtime = workspace:FindFirstChild(World.RuntimeFolder) or workspace
	local folder = runtime:FindFirstChild(World.EffectsFolder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = World.EffectsFolder
		folder.Parent = runtime
	end
	return folder
end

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

-- VFX ------------------------------------------------------------------------

local function showPopup(part: BasePart, text: string, color: Color3)
	local popup = Instance.new("BillboardGui")
	popup.Adornee = part
	popup.Size = UDim2.fromScale(4, 2)
	popup.StudsOffset = Vector3.new(math.random(-2, 2), 3, 0)
	popup.AlwaysOnTop = true

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0
	label.Text = text
	label.Parent = popup
	popup.Parent = part

	local info = TweenInfo.new(POPUP_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(popup, info, { StudsOffset = popup.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(popup, POPUP_TIME)
end

local function getGlow(model: Model): Highlight?
	local glow = model:FindFirstChild("ElementGlow")
	return if glow and glow:IsA("Highlight") then glow else nil
end

local fx = {}

function fx.BossHit(model: Model?, damage: number)
	local root = model and model.PrimaryPart
	if not model or not root then
		return
	end
	local glow = getGlow(model)
	if glow then
		glow.FillTransparency = 0
		TweenService:Create(glow, TweenInfo.new(FLASH_TIME), { FillTransparency = GLOW_REST_TRANSPARENCY }):Play()
	end
	showPopup(root, `-{damage}`, DAMAGE_DEALT_COLOR)
end

function fx.PlayerHit(damage: number)
	local root = getRoot()
	if root then
		showPopup(root, `-{damage}`, DAMAGE_TAKEN_COLOR)
	end
end

-- Telegraph: boss turns red with a "!" until the hit lands.
function fx.BossWindup(model: Model?, windup: number)
	local root = model and model.PrimaryPart
	if not model or not root then
		return
	end
	showPopup(root, "!", WARNING_COLOR)
	local glow = getGlow(model)
	if glow then
		local restColor = glow.OutlineColor -- outline keeps the element color
		glow.FillColor = WARNING_COLOR
		task.delay(windup, function()
			if glow.Parent then
				glow.FillColor = restColor
			end
		end)
	end
end

function fx.Projectile(origin: Vector3, direction: Vector3, speed: number, range: number, radius: number)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Material = Enum.Material.Neon
	ball.Color = PROJECTILE_COLOR
	ball.Size = Vector3.one * radius
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Position = origin
	ball.Parent = getEffectsFolder()

	local travelled = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		travelled += speed * dt
		ball.Position = origin + direction * math.min(travelled, range)

		local done = travelled >= range
		local bosses = getBossFolder()
		if bosses and not done then
			for _, model in bosses:GetChildren() do
				local root = model:IsA("Model") and model.PrimaryPart
				if root and (root.Position - ball.Position).Magnitude <= radius + 1 then
					done = true
					break
				end
			end
		end
		if done then
			connection:Disconnect()
			ball:Destroy()
		end
	end)
end

-- The local character is moved here (the client owns its physics).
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

local function findGround(position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = {}
	table.insert(ignored, player.Character) -- inserting nil is a no-op
	table.insert(ignored, getBossFolder())
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(position, Vector3.new(0, -GROUND_RAY_LENGTH, 0), params)
	return if hit then hit.Position else position - Vector3.new(0, GROUND_FALLBACK_OFFSET, 0)
end

-- Boss ability telegraph: the danger area appears on the ground in the element
-- color, gets stronger during the windup and flashes when the hit lands.
-- `quiet` skips the name popup (extra strikes of a barrage).
function fx.BossAbility(abilityId: string, model: Model?, anchor: Vector3, direction: Vector3, quiet: boolean?)
	local def = BossAbilities[abilityId]
	if not def or not model then
		return
	end
	local color = Elements[def.element] or WARNING_COLOR
	local ground = findGround(anchor)

	local area = Instance.new("Part")
	area.Material = Enum.Material.Neon
	area.Color = color
	area.Transparency = AREA_START_TRANSPARENCY
	area.Anchored = true
	area.CanCollide = false
	area.CanQuery = false
	area.CanTouch = false
	area.CastShadow = false
	if def.kind == "Line" then
		area.Size = Vector3.new(def.width, AREA_THICKNESS, def.length)
		area.CFrame = CFrame.lookAt(ground + direction * (def.length / 2), ground + direction * def.length)
	else
		area.Shape = Enum.PartType.Cylinder
		area.Size = Vector3.new(AREA_THICKNESS, def.radius * 2, def.radius * 2)
		area.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
	end
	area.Parent = getEffectsFolder()
	Debris:AddItem(area, def.windup + AREA_FLASH_TIME + 0.1)

	-- Remove the warning at once if the boss dies or is removed mid-windup.
	local cancelled = false
	local function cancel()
		cancelled = true
		area:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local connections = { model.Destroying:Connect(cancel) }
	if humanoid then
		table.insert(connections, humanoid.Died:Connect(cancel))
	end

	if not quiet and model.PrimaryPart then
		showPopup(model.PrimaryPart, def.name .. "!", color)
	end
	TweenService:Create(area, TweenInfo.new(def.windup, Enum.EasingStyle.Linear), { Transparency = AREA_END_TRANSPARENCY }):Play()
	task.delay(def.windup, function()
		for _, connection in connections do
			connection:Disconnect()
		end
		if not cancelled then
			area.Transparency = 0
			local goal: { [string]: any } = { Transparency = 1 }
			if def.burstHeight and def.kind ~= "Line" then
				-- Eruption/bolt: the disc shoots up into a pillar (cylinder height is its X size).
				goal.Size = Vector3.new(def.burstHeight, area.Size.Y, area.Size.Z)
				goal.CFrame = area.CFrame + Vector3.new(0, def.burstHeight / 2, 0)
			end
			TweenService:Create(area, TweenInfo.new(AREA_FLASH_TIME), goal):Play()
		end
	end)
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
