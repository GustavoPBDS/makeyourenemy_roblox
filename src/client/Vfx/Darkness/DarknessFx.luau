-- Darkness kit: textures, the play's holder and its particles, through the Vfx kit (Particles). Strict
-- textures: an unpublished key draws nothing (no stand-in), logged once. Particles converge (darkness pulls in):
-- flecks and dark lines are born on a sphere around a point and travel inward, arriving as they die.
--   Fx.TEXTURES / Fx.SHARED / Fx.ready(key) / Fx.id(key)
--   Fx.new(scope, parent, at, tier, look) -> fx        fx.holder: anchored invisible part (everything lives under it)
--   fx:converge(position, radius, flecks, lines, time) flecks (DarknessFleck) and dark lines (LightningStudySpark,
--                                                       tinted) pulled from a sphere into `position` in `time`
--   fx:burst(position, normal?, count)                 flecks thrown out (all around, or over the normal's side)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Library = require(script.Parent.Parent.Library)
local Particles = require(script.Parent.Parent.Particles)

local ns, range = Particles.ns, Particles.range

local MODULE = "DarknessKit"

local Fx = {}
Fx.__index = Fx

Fx.TEXTURES = { "DarknessMass", "DarknessTendril", "DarknessFleck" } -- the Darkness library V1 (to publish)
Fx.SHARED = { "LightningStudySpark" } -- already published (Lightning), reused for the suction lines

local warned: { [string]: boolean } = {}

function Fx.ready(key: string): boolean
	local _, custom = Library.texture(key)
	if custom then
		return true
	end
	if not warned[key] then
		warned[key] = true
		Log.warn("VFX_DARKNESS_NOT_READY", MODULE, { missing = key, drawn = "nothing (no stand-in): not ready for an art review" })
	end
	return false
end

function Fx.id(key: string): string
	local id, custom = Library.texture(key)
	return if custom then id else ""
end

local function invisible(name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = cframe
	return part
end

function Fx.new(scope: any, parent: Instance, at: Vector3, tier: { [string]: any }, look: { [string]: any })
	local holder = invisible("DarknessFx", Vector3.new(0.2, 0.2, 0.2), CFrame.new(at))
	holder.Parent = parent
	scope:add(holder)
	return setmetatable({ scope = scope, holder = holder, tier = tier, look = look }, Fx)
end

-- The sphere every inward emission is born on: one part per play, moved and sized before each call.
local function field(self: any)
	if self.field ~= nil then
		return self.field
	end
	local part = invisible("DarknessField", Vector3.one, self.holder.CFrame)
	part.Parent = self.holder
	local inward = {
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Rate = 0,
		LightEmission = 0,
	}
	local flecks = nil
	if Fx.ready("DarknessFleck") then
		local spec = table.clone(inward)
		spec.texture = "DarknessFleck"
		spec.flipbook = { layout = "Grid2x2", mode = "Loop", fps = { 0, 0 } } -- random start, held: one shape each
		spec.Size = ns({ { 0, 0.42 }, { 0.7, 0.34 }, { 1, 0.08 } }) -- shrinking as it is swallowed
		spec.Transparency = ns({ { 0, 1 }, { 0.2, 0.05 }, { 0.85, 0.1 }, { 1, 1 } })
		spec.Rotation = range(0, 360)
		spec.RotSpeed = range(-90, 90)
		spec.Color = ColorSequence.new(Color3.new(1, 1, 1)) -- colours baked
		spec.ZOffset = 0.5
		flecks = Particles.emitter(part, spec)
	end
	local lines = nil
	if self.tier.lines and Fx.ready("LightningStudySpark") then
		local spec = table.clone(inward)
		spec.texture = "LightningStudySpark"
		spec.Orientation = Enum.ParticleOrientation.VelocityParallel
		spec.Size = ns({ { 0, 0.9 }, { 1, 0.3 } })
		spec.Transparency = ns({ { 0, 1 }, { 0.25, 0.3 }, { 0.8, 0.4 }, { 1, 1 } })
		spec.Color = ColorSequence.new(self.look.colors.lines)
		lines = Particles.emitter(part, spec)
	end
	self.field = { part = part, flecks = flecks, lines = lines }
	return self.field
end

local function scaled(self: any, count: number): number
	return math.floor(count * self.tier.particles + 0.5)
end

function Fx.converge(self: any, position: Vector3, radius: number, flecks: number, lines: number, time: number)
	local f = field(self)
	f.part.CFrame = CFrame.new(position)
	f.part.Size = Vector3.one * (radius * 2)
	for _, entry in { { f.flecks, flecks }, { f.lines, lines } } do
		local emitter, count = entry[1], scaled(self, entry[2])
		if emitter and count > 0 then
			emitter.Speed = range(radius / time)
			emitter.Lifetime = range(time * 0.85, time)
			emitter:Emit(count)
		end
	end
end

function Fx.burst(self: any, position: Vector3, normal: Vector3?, count: number)
	local n = scaled(self, count)
	if n <= 0 or not Fx.ready("DarknessFleck") then
		return
	end
	if self.out == nil then
		local attachment = Instance.new("Attachment")
		attachment.Parent = self.holder
		self.out = {
			attachment = attachment,
			emitter = Particles.emitter(attachment, {
				texture = "DarknessFleck",
				flipbook = { layout = "Grid2x2", mode = "Loop", fps = { 0, 0 } },
				Rate = 0,
				Speed = range(7, 14),
				Drag = 3.5,
				Lifetime = range(0.45, 0.75),
				Size = ns({ { 0, 0.38 }, { 1, 0.12 } }),
				Transparency = ns({ { 0, 0 }, { 0.7, 0.15 }, { 1, 1 } }),
				Rotation = range(0, 360),
				RotSpeed = range(-160, 160),
				Color = ColorSequence.new(Color3.new(1, 1, 1)),
				LightEmission = 0,
				ZOffset = 0.5,
			}),
		}
	end
	local up = if normal and normal.Magnitude > 1e-3 then normal.Unit else Vector3.yAxis
	local x = if math.abs(up.Y) < 0.95 then up:Cross(Vector3.yAxis).Unit else Vector3.xAxis
	self.out.attachment.CFrame = CFrame.fromMatrix(position - self.holder.Position, x, up)
	if self.out.emitter then
		self.out.emitter.SpreadAngle = if normal then Vector2.new(75, 75) else Vector2.new(180, 180)
		self.out.emitter:Emit(n)
	end
end

return Fx
