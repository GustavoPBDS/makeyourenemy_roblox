-- A spawned boss: owns its model, state, AI and cleanup.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local Elements = require(Config.Elements)
local Log = require(ReplicatedStorage.Shared.Log)
local BodyFamilies = require(Config.BodyFamilies)
local BossAI = require(script.Parent.BossAI)
local BossAnimator = require(script.Parent.BossAnimator)
local BossAppearance = require(script.Parent.BossAppearance)

local CombatFx = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFx")

local MODULE = "Boss"
local SPAWN_CLEARANCE = 0.2 -- studs above the ground at spawn
local RIGS_FOLDER = "Rigs" -- optional: ServerStorage.Rigs.<familyId> (Model with Humanoid)

local Boss = {}
Boss.__index = Boss

function Boss.getFolder(): Folder
	local runtime = Workspace:FindFirstChild(GameConfig.World.RuntimeFolder)
	if not runtime then
		runtime = Instance.new("Folder")
		runtime.Name = GameConfig.World.RuntimeFolder
		runtime.Parent = Workspace
	end
	local folder = runtime:FindFirstChild(GameConfig.World.BossesFolder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = GameConfig.World.BossesFolder
		folder.Parent = runtime
	end
	return folder
end

-- What makes a rig unusable, or nil when it has everything the boss needs.
local function getRigProblem(model: Model): string?
	if not model:FindFirstChildOfClass("Humanoid") then
		return "MissingHumanoid"
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return "MissingHumanoidRootPart"
	end
	-- Joints: classic Motor6D rigs or Avatar Setup rigs (AnimationConstraint).
	-- Every AnimationConstraint must link two different parts of this model.
	local hasJoint = model:FindFirstChildWhichIsA("Motor6D", true) ~= nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("AnimationConstraint") then
			local part0 = descendant.Attachment0 and descendant.Attachment0.Parent
			local part1 = descendant.Attachment1 and descendant.Attachment1.Parent
			if not part0 or not part1 or part0 == part1
				or not part0:IsA("BasePart") or not part1:IsA("BasePart")
				or not part0:IsDescendantOf(model) or not part1:IsDescendantOf(model)
			then
				return "InvalidJointAttachments:" .. descendant:GetFullName()
			end
			hasJoint = true
		end
	end
	if not hasJoint then
		return "MissingJoints"
	end
	return nil
end

-- Clones the configured rig, or builds a default R15 placeholder. May yield and may throw.
local function createRig(familyId: string): Model
	local rigs = ServerStorage:FindFirstChild(RIGS_FOLDER)
	local template = rigs and rigs:FindFirstChild(familyId)
	if template and template:IsA("Model") then
		local problem = getRigProblem(template)
		if not problem then
			local clone = template:Clone()
			for _, descendant in clone:GetDescendants() do
				if descendant:IsA("BasePart") then
					descendant.Anchored = false -- display rigs are often saved anchored
				end
			end
			return clone
		end
		Log.error("BOSS_RIG_INVALID", MODULE, { operation = "createRig", family = familyId, reason = problem, fallback = "Placeholder" })
	else
		Log.warn("BOSS_RIG_MISSING", MODULE, { family = familyId, expected = `ServerStorage.{RIGS_FOLDER}.{familyId}`, fallback = "Placeholder" })
	end
	return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
end

-- Yields. Returns (boss, nil) or (nil, reasonCode). Never leaves a partial model behind.
-- `owner` is the summoner. Optional `options`:
--   getTargets: () -> { Player }  who the boss may fight (default: only the owner)
--   startDelay: seconds before the AI starts to act
function Boss.new(owner: Player, config, groundCFrame: CFrame, options)
	local okRig, model = pcall(createRig, config.familyId)
	if not okRig or typeof(model) ~= "Instance" then
		Log.error("BOSS_RIG_FAILED", MODULE, { operation = "createRig", family = config.familyId, reason = tostring(model) })
		return nil, "SpawnFailed"
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		model:Destroy()
		Log.error("BOSS_RIG_INVALID", MODULE, { operation = "validateRig", family = config.familyId, reason = "MissingHumanoidOrRoot" })
		return nil, "SpawnFailed"
	end

	local self = setmetatable({
		owner = owner,
		config = config,
		model = model,
		humanoid = humanoid,
		onDestroyed = nil, -- optional callback set by the owner of this object
		onDamaged = nil, -- optional callback (attacker: Player?, appliedDamage: number)
		damageMult = 1, -- encounter scaling; base stats stay in config
		startDelay = options and options.startDelay or 0,
		_getTargets = options and options.getTargets,
		_connections = {},
		_destroyed = false,
	}, Boss)

	local okSetup, setupError = pcall(function()
		model.Name = `Boss_{owner.UserId}`
		model.PrimaryPart = root
		model:SetAttribute("OwnerUserId", owner.UserId)
		model:SetAttribute("Element", config.element)
		model:SetAttribute("Damage", config.damage)
		model:SetAttribute("FamilyId", config.familyId)

		humanoid.DisplayName = `{config.element} Boss`
		humanoid.MaxHealth = config.maxHealth
		humanoid.Health = config.maxHealth
		humanoid.WalkSpeed = config.speed
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn

		local highlight = Instance.new("Highlight")
		highlight.Name = "ElementGlow"
		highlight.FillColor = Elements[config.element] or Color3.new(1, 1, 1)
		highlight.OutlineColor = highlight.FillColor
		highlight.FillTransparency = 0.6
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = model

		-- Stand on the ground whatever the rig size: lift the pivot (root) by its
		-- height above the lowest point of the model.
		local boxCFrame, boxSize = model:GetBoundingBox()
		local pivotHeight = model:GetPivot().Position.Y - (boxCFrame.Position.Y - boxSize.Y / 2)
		model:PivotTo(groundCFrame + Vector3.new(0, pivotHeight + SPAWN_CLEARANCE, 0))

		-- Appearance is optional: on failure the boss still spawns, without accessories.
		local okLook, lookError = pcall(BossAppearance.apply, model, config)
		if not okLook then
			local accessories = model:FindFirstChild("Accessories")
			if accessories then
				accessories:Destroy()
			end
			Log.warn("BOSS_APPEARANCE_FAILED", MODULE, { operation = "apply", family = config.familyId, reason = tostring(lookError) })
		end
		model.Parent = Boss.getFolder()

		if not root.Anchored then
			root:SetNetworkOwner(nil) -- server-owned physics
		end
	end)
	if not okSetup then
		model:Destroy()
		Log.error("BOSS_SPAWN_FAILED", MODULE, { operation = "setup", family = config.familyId, reason = tostring(setupError) })
		return nil, "SpawnFailed"
	end

	table.insert(self._connections, humanoid.Died:Connect(function()
		task.delay(GameConfig.Boss.DespawnDelay, function()
			self:Destroy()
		end)
	end))
	-- Covers falling into the void or any external removal.
	table.insert(self._connections, model.Destroying:Connect(function()
		self:Destroy()
	end))

	-- Animations are optional: a boss without them still fights.
	local family = BodyFamilies[config.familyId]
	local okAnim, animResult = pcall(BossAnimator.start, model, humanoid, family and family.animations)
	if okAnim then
		table.insert(self._connections, animResult)
	else
		Log.warn("BOSS_ANIMATION_FAILED", MODULE, { operation = "start", family = config.familyId, reason = tostring(animResult) })
	end

	self.ai = BossAI.new(self)
	return self, nil
end

function Boss:IsAlive(): boolean
	return not self._destroyed and self.humanoid.Health > 0
end

-- Players this boss may chase and hit. Callers still check that each one is alive.
function Boss:GetTargets(): { Player }
	if self._getTargets then
		return self._getTargets()
	end
	return { self.owner }
end

-- VFX notification to everyone fighting this boss.
function Boss:SendFx(kind: string, ...: any)
	for _, player in self:GetTargets() do
		CombatFx:FireClient(player, kind, ...)
	end
end

function Boss:GetDamage(): number
	return self.config.damage * self.damageMult
end

-- Encounter scaling. The health percentage is kept, so progress is never reset
-- and nobody heals or hurts the boss by entering or leaving.
function Boss:SetScale(healthMult: number, damageMult: number)
	if not self:IsAlive() then
		return
	end
	local humanoid = self.humanoid
	local newMax = math.floor(self.config.maxHealth * healthMult)
	if newMax ~= humanoid.MaxHealth then
		local fraction = humanoid.Health / humanoid.MaxHealth
		humanoid.MaxHealth = newMax
		humanoid.Health = math.max(1, fraction * newMax)
	end
	self.damageMult = damageMult
end

-- Death (Health reaching 0) triggers the Died cleanup above.
function Boss:TakeDamage(amount: number, attacker: Player?)
	if self:IsAlive() then
		local applied = math.min(amount, self.humanoid.Health)
		self.humanoid.Health = math.max(0, self.humanoid.Health - amount)
		if self.onDamaged then
			self.onDamaged(attacker, applied)
		end
		-- Fires exactly once, and only for deaths caused by validated damage.
		if self.humanoid.Health <= 0 and not self._defeated then
			self._defeated = true
			if self.onDefeated then
				task.spawn(self.onDefeated, self)
			end
		end
	end
end

function Boss:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	if self.ai then
		self.ai:Destroy()
	end
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	self.model:Destroy()
	if self.onDestroyed then
		self.onDestroyed(self)
	end
end

return Boss
