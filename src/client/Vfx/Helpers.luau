-- Small building blocks shared by the effect modules (popups, glow, ground, cleanup).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("GameConfig"))

local World = GameConfig.World

local Helpers = {}

Helpers.POPUP_TIME = 0.6
Helpers.GROUND_RAY_LENGTH = 30
Helpers.GROUND_FALLBACK_OFFSET = 3 -- root-to-floor distance of a default rig

-- True unless ctx.only exists and leaves this component out.
function Helpers.wants(ctx, component: string): boolean
	return ctx.only == nil or ctx.only[component] == true
end

-- Server-created Workspace.Runtime.Bosses (nil until the first boss exists).
function Helpers.getBossFolder(): Instance?
	local runtime = workspace:FindFirstChild(World.RuntimeFolder)
	return runtime and runtime:FindFirstChild(World.BossesFolder)
end

-- Primary parts the effect may collide with: ctx.targets, else every boss model.
function Helpers.getTargetParts(ctx): { BasePart }
	if ctx.targets then
		return ctx.targets
	end
	local parts = {}
	local bosses = Helpers.getBossFolder()
	if bosses then
		for _, model in bosses:GetChildren() do
			local root = model:IsA("Model") and model.PrimaryPart
			if root then
				table.insert(parts, root)
			end
		end
	end
	return parts
end

function Helpers.getGlow(model: Model): Highlight?
	local glow = model:FindFirstChild("ElementGlow")
	return if glow and glow:IsA("Highlight") then glow else nil
end

-- Floating text over `part`. Lives under ctx.parent; removes itself.
function Helpers.popup(ctx, part: BasePart, text: string, color: Color3): BillboardGui
	local duration = Helpers.POPUP_TIME / ctx.timeScale
	local popup = Instance.new("BillboardGui")
	popup.Name = "Popup"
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
	popup.Parent = ctx.parent

	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(popup, info, { StudsOffset = popup.StudsOffset + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(popup, duration)
	return popup
end

-- Point on the ground below `position` (ctx.ignore lists what the ray skips).
function Helpers.findGround(ctx, position: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = {}
	for _, item in ctx.ignore or {} do
		table.insert(ignored, item)
	end
	table.insert(ignored, Helpers.getBossFolder())
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(position, Vector3.new(0, -Helpers.GROUND_RAY_LENGTH, 0), params)
	return if hit then hit.Position else position - Vector3.new(0, Helpers.GROUND_FALLBACK_OFFSET, 0)
end

-- stop() for a list of instances and connections: destroys / disconnects each once.
function Helpers.stopper(instances: { Instance }?, connections: { RBXScriptConnection }?): () -> ()
	local done = false
	return function()
		if done then
			return
		end
		done = true
		for _, connection in connections or {} do
			connection:Disconnect()
		end
		for _, instance in instances or {} do
			if instance.Parent then
				instance:Destroy()
			end
		end
	end
end

return Helpers
