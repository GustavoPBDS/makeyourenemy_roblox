-- Building blocks for particle effects, so a look is a short list of layers
-- instead of pages of property assignments.
--
--   Particles.emitter(parent, spec)   one ParticleEmitter
--   Particles.burst(emitter, count)   emit once (count follows the quality tier)
--   Particles.trail(a0, a1, spec)     one Trail between two attachments
--   Particles.holder(position)        invisible anchored part to hang effects on
--   Particles.attachment(part, offset)
--   Particles.stop(root)              stop emitting; returns how long what is alive needs to fade
--   Particles.release(root, extra)    stop, wait for the fade, destroy
--   Particles.within(folder, fn, ...) runs fn with holders created in `folder`
--                                     (VFX Lab); returns the holders it created
--   Particles.ns / cs / range         short forms for NumberSequence / ColorSequence / NumberRange
--
-- An emitter `spec` is a table of ParticleEmitter properties (PascalCase, set as
-- they are) plus three kit fields:
--   texture   name in Config/VfxAssets.Textures (resolved by Library, with fallback)
--   flipbook  { layout = "Grid4x4", mode = "Loop", fps = {min, max} }: only used
--             when the published texture is there (the fallback is a single image).
--             Loop starts on a random cell; OneShot always from the first
--   optional  true: skip this layer when the texture was not published and has
--             no built-in stand-in
-- `Rate` is multiplied by the quality tier. Emitters never use scene lighting
-- unless the spec says so (LightInfluence = 0).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("GameConfig")).World
local Library = require(script.Parent.Library)
local Quality = require(script.Parent.Quality)

local Particles = {}
-- Set only while Particles.within runs (synchronously): where holders go instead
-- of Runtime.Effects, and the list of the holders created meanwhile.
local redirect: { folder: Instance, created: { Instance } }? = nil

-- { {time, value}, ... } (or one number) -> NumberSequence
function Particles.ns(points: any): NumberSequence
	if type(points) == "number" then
		return NumberSequence.new(points)
	end
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(keypoints)
end

-- { {time, Color3}, ... } (or one Color3) -> ColorSequence
function Particles.cs(points: any): ColorSequence
	if typeof(points) == "Color3" then
		return ColorSequence.new(points)
	end
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, ColorSequenceKeypoint.new(point[1], point[2]))
	end
	return ColorSequence.new(keypoints)
end

function Particles.range(min: number, max: number?): NumberRange
	return NumberRange.new(min, max or min)
end

-- Local-only folder for this client's effects (Workspace.Runtime.Effects).
function Particles.folder(): Instance
	if redirect and redirect.folder.Parent then
		return redirect.folder
	end
	local runtime = workspace:FindFirstChild(World.RuntimeFolder) or workspace
	local folder = runtime:FindFirstChild(World.EffectsFolder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = World.EffectsFolder
		folder.Parent = runtime
	end
	return folder
end

function Particles.holder(position: Vector3 | CFrame, name: string?): Part
	local part = Instance.new("Part")
	part.Name = name or "Effect"
	part.Size = Vector3.one
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = if typeof(position) == "CFrame" then position else CFrame.new(position)
	part.Parent = Particles.folder()
	if redirect then
		table.insert(redirect.created, part)
	end
	return part
end

-- Runs `callback(...)` with every holder created during the call going to
-- `folder`, and returns those holders. Lets the VFX Lab play the game's looks in
-- its own stage and remove them on stop. `callback` must not yield (the
-- redirection lasts only for the synchronous call); nesting is allowed.
function Particles.within(folder: Instance, callback: (...any) -> (), ...: any): { Instance }
	local previous = redirect
	local current = { folder = folder, created = {} }
	redirect = current
	local ok, problem = pcall(callback, ...)
	redirect = previous
	if not ok then
		error(problem, 0)
	end
	return current.created
end

function Particles.attachment(parent: Instance, offset: (Vector3 | CFrame)?): Attachment
	local attachment = Instance.new("Attachment")
	if typeof(offset) == "CFrame" then
		attachment.CFrame = offset
	elseif offset then
		attachment.Position = offset
	end
	attachment.Parent = parent
	return attachment
end

-- Returns nil when the layer is `optional` and its texture is not available.
function Particles.emitter(parent: Instance, spec: { [string]: any }): ParticleEmitter?
	local texture, custom = "", false
	if spec.texture then
		texture, custom = Library.texture(spec.texture)
		if texture == "" or (spec.optional and not custom) then
			return nil
		end
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.LightInfluence = 0
	emitter.Texture = texture
	for property, value in spec do
		if property == "Rate" then
			emitter.Rate = value * Quality.scale()
		elseif property ~= "texture" and property ~= "flipbook" and property ~= "optional" then
			(emitter :: any)[property] = value
		end
	end
	if custom and spec.flipbook then
		emitter.FlipbookLayout = Enum.ParticleFlipbookLayout[spec.flipbook.layout]
		emitter.FlipbookMode = Enum.ParticleFlipbookMode[spec.flipbook.mode or "Loop"]
		-- A OneShot plays its cells from the first over the lifetime (the holds are drawn in).
		emitter.FlipbookStartRandom = spec.flipbook.mode ~= "OneShot"
		if spec.flipbook.fps then
			emitter.FlipbookFramerate = NumberRange.new(spec.flipbook.fps[1], spec.flipbook.fps[2])
		end
	end
	emitter.Parent = parent
	return emitter
end

-- Emits once. Safe on nil (a skipped optional layer).
function Particles.burst(emitter: ParticleEmitter?, count: number)
	if emitter then
		emitter:Emit(math.max(1, math.floor(count * Quality.scale() + 0.5)))
	end
end

-- `spec`: Trail properties, plus `texture` (optional layer rules as above do not
-- apply: a trail without texture is still a colored ribbon).
function Particles.trail(attachment0: Attachment, attachment1: Attachment, spec: { [string]: any }): Trail
	local trail = Instance.new("Trail")
	trail.LightInfluence = 0
	trail.FaceCamera = true
	for property, value in spec do
		if property == "texture" then
			local texture, custom = Library.texture(value)
			trail.Texture = if custom then texture else ""
		else
			(trail :: any)[property] = value
		end
	end
	trail.Attachment0 = attachment0
	trail.Attachment1 = attachment1
	trail.Parent = attachment0.Parent
	return trail
end

-- Stops everything under `root` from producing more: emitters, trails, lights.
-- What is already on screen fades by itself. Returns the seconds that takes.
function Particles.stop(root: Instance): number
	local longest = 0
	local function visit(instance: Instance)
		if instance:IsA("ParticleEmitter") then
			instance.Enabled = false
			longest = math.max(longest, instance.Lifetime.Max / math.max(instance.TimeScale, 0.01))
		elseif instance:IsA("Trail") then
			instance.Enabled = false
			longest = math.max(longest, instance.Lifetime)
		elseif instance:IsA("Light") then
			instance.Enabled = false
		end
	end
	visit(root)
	for _, descendant in root:GetDescendants() do
		visit(descendant)
	end
	return longest
end

-- Lets an effect die out and removes it. `extra` seconds are added to the fade.
function Particles.release(root: Instance, extra: number?)
	if root.Parent then
		Debris:AddItem(root, Particles.stop(root) + (extra or 0) + 0.05)
	end
end

return Particles
