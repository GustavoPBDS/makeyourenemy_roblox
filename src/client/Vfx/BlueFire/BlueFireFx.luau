-- Blue Fire kit: everything that draws, through the Vfx kit (Particles, Impostor). Strict images: an unpublished
-- key draws nothing (no stand-in), logged once. Blue Fire adds 4 images (BlueFireFlight, BlueFireTongue,
-- BlueFireBurst, BlueFireTrail: tones baked) and reuses the published EarthChips (incandescent fragments) and
-- EarthDust (thin soot), both white / grey masks tinted here. Fireball V2 and Burn are not used nor touched.
--   Fx.new(scope, parent, at, tier, look) -> fx
--   fx:body(part, scale) -> impostor?             the drawn mass (Vfx/Impostor on `part`, which looks along the
--                                                 motion: the cell's up = the trail); nil when unpublished
--   fx:tongues(position, direction, count, spec)  OneShot tongues thrown along `direction` (VelocityParallel:
--                                                 the tongues point along their velocity)
--   fx:stream(attachment, spec) -> emitter?       continuous tongues from an attachment (B), Rate set by the scene
--   fx:burst(position, size, life, direction?)    the burst sheet: facing (world up) or along `direction`
--   fx:fragments(position, direction, count, cone, speed) / fx:soot(position, count)
--   fx:trail(a0, a1, life) -> Trail?              a combustion ribbon (Stretch, FaceCamera)
--   fx:light(position, brightness, range) -> PointLight?   `light.perPlay` per play, `light.maxAlive` in all,
--                                                 none on Low
--   Fx.id(key) / Fx.lights()
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Impostor = require(script.Parent.Parent.Impostor)
local Library = require(script.Parent.Parent.Library)
local Particles = require(script.Parent.Parent.Particles)

local ns, range = Particles.ns, Particles.range

local MODULE = "BlueFireKit"

local Fx = {}
Fx.__index = Fx

Fx.TEXTURES = { "BlueFireFlight", "BlueFireTongue", "BlueFireBurst", "BlueFireTrail" } -- Blue Fire study V1 (to publish)
Fx.SHARED = { "EarthChips", "EarthDust" } -- already published by the Earth kit, reused (tinted)

local WHITE = Color3.new(1, 1, 1)
local warned: { [string]: boolean } = {}
local lightsAlive = 0

function Fx.ready(key: string): boolean
	local _, custom = Library.texture(key)
	if custom then
		return true
	end
	if not warned[key] then
		warned[key] = true
		Log.warn("VFX_BLUEFIRE_NOT_READY", MODULE, { missing = key, drawn = "nothing (no stand-in): not ready for an art review" })
	end
	return false
end

function Fx.id(key: string): string
	local id, custom = Library.texture(key)
	return if custom then id else ""
end

function Fx.lights(): number
	return lightsAlive
end

function Fx.new(scope: any, parent: Instance, at: Vector3, tier: { [string]: any }, look: { [string]: any })
	local holder = Instance.new("Part")
	holder.Name = "BlueFireFx"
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
	return setmetatable({ scope = scope, holder = holder, tier = tier, look = look, shared = {}, lit = 0 }, Fx)
end

local function frame(self: any, position: Vector3, up: Vector3): CFrame
	local y = if up.Magnitude > 1e-3 then up.Unit else Vector3.yAxis
	local x = if math.abs(y.Y) < 0.95 then y:Cross(Vector3.yAxis).Unit else Vector3.xAxis
	return CFrame.fromMatrix(position - self.holder.Position, x, y)
end

local ALONG = { Orientation = Enum.ParticleOrientation.VelocityParallel, EmissionDirection = Enum.NormalId.Top }

local SPECS = {
	tongue = function(look, spec)
		return "BlueFireTongue", {
			flipbook = { layout = "Grid4x4", mode = "OneShot" },
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			EmissionDirection = Enum.NormalId.Top,
			Speed = range(spec.speed[1], spec.speed[2]),
			SpreadAngle = Vector2.new(spec.cone or 20, spec.cone or 20),
			Drag = spec.drag or 2,
			Acceleration = Vector3.new(0, spec.rise or 0, 0),
			Lifetime = range(spec.life[1], spec.life[2]),
			Size = ns({ { 0, spec.size * 0.6 }, { 0.3, spec.size }, { 1, spec.size * 1.1 } }),
			Transparency = ns(0),
			Color = ColorSequence.new(WHITE),
			LightEmission = look.lightEmission,
			ZOffset = 1,
		}
	end,
	burst = function(look, spec)
		return "BlueFireBurst", {
			flipbook = { layout = "Grid4x4", mode = "OneShot" },
			Speed = range(0.01),
			Lifetime = range(spec.life),
			Size = ns(spec.size),
			Transparency = ns(0),
			Color = ColorSequence.new(WHITE),
			LightEmission = look.lightEmission,
			ZOffset = 1.5,
		}
	end,
	fragments = function(look)
		return "EarthChips", {
			flipbook = { layout = "Grid2x2", mode = "Random" },
			Drag = 1.2,
			Acceleration = Vector3.new(0, -30, 0),
			Lifetime = range(0.35, 0.7),
			Size = ns({ { 0, 0.32 }, { 1, 0.08 } }),
			Rotation = range(0, 360),
			RotSpeed = range(-400, 400),
			Color = ColorSequence.new(look.fragment),
			LightEmission = 0.6, -- small and hot: the only additive layer
			ZOffset = 2,
		}
	end,
	soot = function(look)
		return "EarthDust", {
			flipbook = { layout = "Grid4x4", mode = "OneShot" },
			Speed = range(2, 4),
			SpreadAngle = Vector2.new(30, 30),
			Drag = 2,
			Acceleration = Vector3.new(0, 2.5, 0),
			Lifetime = range(0.9, 1.4),
			Size = ns({ { 0, 1 }, { 1, 2.6 } }),
			Transparency = ns({ { 0, 0.6 }, { 0.6, 0.75 }, { 1, 1 } }),
			Rotation = range(0, 360),
			Color = ColorSequence.new(look.soot),
			LightEmission = 0,
		}
	end,
}

-- One shared emitter per kind and key for the whole play, re-aimed before each burst.
local function shared(self: any, kind: string, key: string, spec: any?, extra: { [string]: any }?): any
	local entry = self.shared[kind .. ":" .. key]
	if entry == nil then
		entry = {}
		self.shared[kind .. ":" .. key] = entry
		local texture, properties = SPECS[kind](self.look, spec)
		if Fx.ready(texture) then
			entry.attachment = Instance.new("Attachment")
			entry.attachment.Parent = self.holder
			properties.texture = texture
			properties.Rate = 0
			for property, value in extra or {} do
				properties[property] = value
			end
			entry.emitter = Particles.emitter(entry.attachment, properties)
		end
	end
	return entry
end

local function emit(self: any, entry: any, position: Vector3, direction: Vector3, count: number)
	if entry.emitter and count > 0 then
		entry.attachment.CFrame = frame(self, position, direction)
		entry.emitter:Emit(count)
	end
end

local function scaled(self: any, count: number): number
	return math.floor(count * self.tier.particles + 0.5)
end

function Fx.body(self: any, part: BasePart, scale: number): any
	local F = self.look.flight
	local impostor = Impostor.attach(part, {
		angles = F.angles,
		sheets = { "BlueFireFlight" },
		packing = "Packed",
		grid = { columns = 8, rows = 8 },
		cellPixels = F.cellPixels,
		cellsPerAngle = F.drawings,
		loop = { from = 0, count = F.drawings },
		fps = F.fps,
		size = F.size * scale,
		hysteresis = F.hysteresis,
		lightInfluence = 0,
	}, self.scope)
	if not impostor then
		Fx.ready("BlueFireFlight") -- said once (draws nothing)
	end
	return impostor
end

function Fx.tongues(self: any, position: Vector3, direction: Vector3, count: number, spec: { [string]: any })
	local key = spec.size .. ":" .. (spec.cone or 20) .. ":" .. spec.speed[1] .. ":" .. spec.life[1] .. ":" .. (spec.rise or 0)
	emit(self, shared(self, "tongue", key, spec), position, direction, scaled(self, count))
end

function Fx.stream(self: any, attachment: Attachment, spec: { [string]: any }): ParticleEmitter?
	local texture, properties = SPECS.tongue(self.look, spec)
	if not Fx.ready(texture) then
		return nil
	end
	properties.texture = texture
	properties.Rate = 0
	return Particles.emitter(attachment, properties)
end

function Fx.burst(self: any, position: Vector3, size: number, life: number, direction: Vector3?)
	local key = size .. ":" .. life .. ":" .. (if direction then "along" else "facing")
	-- along a direction: a tiny velocity sets the cell's up (VelocityParallel); facing: up = world up
	emit(self, shared(self, "burst", key, { size = size, life = life }, if direction then ALONG else nil), position, direction or Vector3.yAxis, 1)
end

function Fx.fragments(self: any, position: Vector3, direction: Vector3, count: number, cone: number, speed: { number })
	local entry = shared(self, "fragments", cone .. ":" .. speed[1], nil, { SpreadAngle = Vector2.new(cone, cone), Speed = range(speed[1], speed[2]) })
	emit(self, entry, position, direction, scaled(self, count))
end

function Fx.soot(self: any, position: Vector3, count: number)
	emit(self, shared(self, "soot", "up"), position, Vector3.yAxis, scaled(self, count))
end

function Fx.trail(self: any, a0: Attachment, a1: Attachment, life: number): Trail?
	if not Fx.ready("BlueFireTrail") then
		return nil
	end
	return Particles.trail(a0, a1, {
		texture = "BlueFireTrail",
		TextureMode = Enum.TextureMode.Stretch,
		FaceCamera = true,
		Lifetime = life,
		MinLength = 0.05,
		WidthScale = ns({ { 0, 0.8 }, { 0.15, 1 }, { 1, 0.25 } }),
		Transparency = ns({ { 0, 0 }, { 0.6, 0.15 }, { 1, 1 } }),
		Color = ColorSequence.new(WHITE),
		LightEmission = self.look.lightEmission,
		LightInfluence = 0,
	})
end

function Fx.light(self: any, position: Vector3, brightness: number, reach: number): PointLight?
	local L = self.look.light
	if not self.tier.lights or self.lit >= L.perPlay or lightsAlive >= L.maxAlive then
		return nil
	end
	self.lit += 1
	lightsAlive += 1
	local attachment = Instance.new("Attachment")
	attachment.CFrame = CFrame.new(position - self.holder.Position)
	attachment.Parent = self.holder
	local light = Instance.new("PointLight")
	light.Color = L.color
	light.Brightness = brightness
	light.Range = reach
	light.Shadows = false
	light.Parent = attachment
	self.scope:add(function()
		lightsAlive -= 1
	end)
	return light
end

return Fx
