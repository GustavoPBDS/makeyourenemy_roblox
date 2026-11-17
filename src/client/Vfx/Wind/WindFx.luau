-- Wind kit: particles and trails around the ribbons, through the Vfx kit (Particles). Strict textures: an
-- unpublished key draws nothing (no stand-in), logged once. Wind adds only its two line strips; the streaks
-- reuse the published LightningStudySpark (white, tinted here) and dust and debris the Earth layers (EarthDust,
-- EarthChips: white / grey masks, tinted here).
--   Fx.new(scope, parent, at, tier, look) -> fx
--   fx:streaks(position, direction, count)           thin streaks along a direction (VelocityParallel)
--   fx:lines(position, normal, count)                concentration lines: a fan of slightly curved streaks
--                                                    thrown over the hemisphere of `normal` (Yoshida p. 140)
--   fx:dust(position, count)                         thin dust (EarthDust, OneShot)
--   fx:debris(position, count, up?)                  small debris dragged by the wind (EarthChips)
--   fx:emitter(kind, attachment, spec)               a continuous emitter of one of the kinds above, on an attachment
--   fx:trail(a0, a1, life, color?, texture?, alpha?, faceCamera?)   a ribbon left by moving attachments
--                                                    (default WindStrands, Stretch)
--   Fx.id(key) -> published id or ""
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Library = require(script.Parent.Parent.Library)
local Particles = require(script.Parent.Parent.Particles)

local ns, range = Particles.ns, Particles.range

local MODULE = "WindKit"

local Fx = {}
Fx.__index = Fx

Fx.TEXTURES = { "WindStrands", "WindBand" } -- the Wind library V1 (to publish)
Fx.SHARED = { "LightningStudySpark", "EarthDust", "EarthChips" } -- already published by other kits, reused

local warned: { [string]: boolean } = {}

function Fx.ready(key: string): boolean
	local _, custom = Library.texture(key)
	if custom then
		return true
	end
	if not warned[key] then
		warned[key] = true
		Log.warn("VFX_WIND_NOT_READY", MODULE, { missing = key, drawn = "nothing (no stand-in): not ready for an art review" })
	end
	return false
end

function Fx.id(key: string): string
	local id, custom = Library.texture(key)
	return if custom then id else ""
end

function Fx.new(scope: any, parent: Instance, at: Vector3, tier: { [string]: any }, look: { [string]: any })
	local holder = Instance.new("Part")
	holder.Name = "WindFx"
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.CFrame = CFrame.new(at)
	holder.Parent = parent
	scope:add(holder)
	return setmetatable({ scope = scope, holder = holder, tier = tier, look = look, shared = {} }, Fx)
end

local function aimed(self: any, position: Vector3, up: Vector3): Attachment
	local y = if up.Magnitude > 1e-3 then up.Unit else Vector3.yAxis
	local x = if math.abs(y.Y) < 0.95 then y:Cross(Vector3.yAxis).Unit else Vector3.xAxis
	local attachment = Instance.new("Attachment")
	attachment.CFrame = CFrame.fromMatrix(position - self.holder.Position, x, y)
	attachment.Parent = self.holder
	return attachment
end

local SPECS = {
	streaks = function(look)
		return "LightningStudySpark", {
			Speed = range(18, 30),
			SpreadAngle = Vector2.new(6, 6),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Drag = 4,
			Lifetime = range(0.18, 0.32),
			Size = ns({ { 0, 0.22 }, { 0.3, 0.35 }, { 1, 0.05 } }),
			Transparency = ns({ { 0, 0.1 }, { 0.6, 0.3 }, { 1, 1 } }),
			Color = ColorSequence.new(look.colors.edge),
			LightEmission = look.lightEmission,
		}
	end,
	lines = function(look)
		return "LightningStudySpark", {
			Speed = range(24, 42),
			SpreadAngle = Vector2.new(75, 75),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Drag = 6,
			Acceleration = Vector3.new(0, 4, 0), -- a slight bend: curved lines read thicker (Yoshida p. 140)
			Lifetime = range(0.16, 0.28),
			Size = ns({ { 0, 0.3 }, { 0.25, 0.55 }, { 1, 0.08 } }),
			Transparency = ns({ { 0, 0.05 }, { 0.5, 0.25 }, { 1, 1 } }),
			Color = ColorSequence.new(look.colors.edge),
			LightEmission = look.lightEmission,
		}
	end,
	dust = function(look)
		return "EarthDust", {
			flipbook = { layout = "Grid4x4", mode = "OneShot" },
			Speed = range(3, 7),
			SpreadAngle = Vector2.new(80, 20),
			Drag = 3,
			Acceleration = Vector3.new(0, 1, 0),
			Lifetime = range(0.6, 1.0),
			Size = ns({ { 0, 0.8 }, { 1, 2.4 } }),
			Transparency = ns({ { 0, 0.55 }, { 0.6, 0.7 }, { 1, 1 } }),
			Rotation = range(0, 360),
			Color = ColorSequence.new(look.colors.dust),
			LightEmission = 0,
		}
	end,
	debris = function(look)
		return "EarthChips", {
			flipbook = { layout = "Grid2x2", mode = "Random" },
			Speed = range(8, 16),
			SpreadAngle = Vector2.new(50, 50),
			Drag = 1.5,
			Acceleration = Vector3.new(0, -look.gravity, 0),
			Lifetime = range(0.5, 0.9),
			Size = ns({ { 0, 0.25 }, { 1, 0.15 } }),
			Rotation = range(0, 360),
			RotSpeed = range(-300, 300),
			Color = ColorSequence.new(look.colors.debris),
			LightEmission = 0,
		}
	end,
}

function Fx.emitter(self: any, kind: string, attachment: Attachment, extra: { [string]: any }?): ParticleEmitter?
	local key, spec = SPECS[kind](self.look)
	if not Fx.ready(key) then
		return nil
	end
	spec.texture = key
	spec.Rate = 0
	for property, value in extra or {} do
		spec[property] = value
	end
	return Particles.emitter(attachment, spec)
end

-- One burst emitter per kind and direction slot, re-aimed before each burst (emitted particles stay put).
local function burst(self: any, kind: string, position: Vector3, direction: Vector3, count: number, extra: { [string]: any }?)
	local n = math.floor(count * self.tier.particles + 0.5)
	if n <= 0 then
		return
	end
	local entry = self.shared[kind]
	if entry == nil then
		local attachment = aimed(self, position, direction)
		entry = { attachment = attachment, emitter = self:emitter(kind, attachment, extra) }
		self.shared[kind] = entry
	end
	if not entry.emitter then
		return
	end
	local y = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.yAxis
	local x = if math.abs(y.Y) < 0.95 then y:Cross(Vector3.yAxis).Unit else Vector3.xAxis
	entry.attachment.CFrame = CFrame.fromMatrix(position - self.holder.Position, x, y)
	entry.emitter:Emit(n)
end

function Fx.streaks(self: any, position: Vector3, direction: Vector3, count: number)
	burst(self, "streaks", position, direction, count)
end

function Fx.lines(self: any, position: Vector3, normal: Vector3, count: number)
	burst(self, "lines", position, normal, count)
end

function Fx.dust(self: any, position: Vector3, count: number)
	burst(self, "dust", position, Vector3.yAxis, count)
end

function Fx.debris(self: any, position: Vector3, count: number, up: Vector3?)
	burst(self, "debris", position, up or Vector3.yAxis, count)
end

function Fx.trail(self: any, a0: Attachment, a1: Attachment, life: number, color: Color3?, texture: string?, alpha: number?, faceCamera: boolean?): Trail?
	local key = texture or "WindStrands"
	if not Fx.ready(key) then
		return nil
	end
	return Particles.trail(a0, a1, {
		texture = key,
		TextureMode = Enum.TextureMode.Stretch,
		Lifetime = life,
		MinLength = 0.05,
		FaceCamera = faceCamera == true,
		WidthScale = ns({ { 0, 1 }, { 1, 0 } }),
		Transparency = ns({ { 0, alpha or 0.15 }, { 1, 1 } }),
		Color = ColorSequence.new(color or self.look.colors.edge),
		LightEmission = self.look.lightEmission,
	})
end

return Fx
