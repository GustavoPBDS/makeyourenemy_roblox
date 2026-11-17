-- Light kit: the particles and lights around the rays, through the Vfx kit (Particles). Strict textures: an
-- unpublished key draws nothing (no stand-in), logged once. Light adds 4 images (LightStar, LightRay,
-- LightBeam, LightRing: tones baked, white core / pale yellow / gold / amber contour) and reuses the published
-- IceGlint (a small four-point star) as its sparkles, tinted pale yellow.
--   Fx.new(scope, parent, at, tier, look) -> fx
--   fx:star(position, size, life)                 a four-point star: opens in 1 drawing, holds, closes by thinning
--   fx:ring(position, size, life, normal?)        a thin ring breaking into arcs; flat on `normal`, else facing
--   fx:motes(position, direction, count, spread?, speed?, rise?, exact?)   sparkles (IceGlint), never rotated;
--                                                 count x tier.particles unless `exact`
--   fx:pulse(position, direction, size, life, speed)   a flat ring travelling along a beam
--   fx:light(position, brightness, range) -> PointLight?   the residual light; `look.light.perPlay` per play,
--                                                 `look.light.maxAlive` for every Light play, none on Low
--   Fx.id(key) -> published id or ""; Fx.lights() -> PointLights alive
-- Every star, ring and mote emitter is shared by the play (one per kind, size and life), re-aimed per burst.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Library = require(script.Parent.Parent.Library)
local Particles = require(script.Parent.Parent.Particles)

local ns, range = Particles.ns, Particles.range

local MODULE = "LightKit"

local Fx = {}
Fx.__index = Fx

Fx.TEXTURES = { "LightStar", "LightRay", "LightBeam", "LightRing" } -- Light study V1 (to publish)
Fx.SHARED = { "IceGlint" } -- already published by the Ice kit, reused

local warned: { [string]: boolean } = {}
local lightsAlive = 0

function Fx.ready(key: string): boolean
	local _, custom = Library.texture(key)
	if custom then
		return true
	end
	if not warned[key] then
		warned[key] = true
		Log.warn("VFX_LIGHT_NOT_READY", MODULE, { missing = key, drawn = "nothing (no stand-in): not ready for an art review" })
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
	holder.Name = "LightFx"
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

local SPECS = {
	-- Held, not spun: a four-point star turning at random reads as a generic sparkle (knowledge/Light.md).
	star = function(look, size, life)
		return "LightStar", {
			flipbook = { layout = "Grid4x4", mode = "OneShot" },
			Speed = range(0),
			Lifetime = range(life),
			Size = ns(size),
			Transparency = ns(0),
			Color = ColorSequence.new(Color3.new(1, 1, 1)),
			LightEmission = look.lightEmission,
			ZOffset = 1.5,
		}
	end,
	ring = function(look, size, life)
		return "LightRing", {
			flipbook = { layout = "Grid4x4", mode = "OneShot" },
			Speed = range(0.01),
			Lifetime = range(life),
			Size = ns({ { 0, size * 0.35 }, { 0.25, size * 0.8 }, { 1, size } }),
			Transparency = ns(0),
			Color = ColorSequence.new(Color3.new(1, 1, 1)),
			LightEmission = look.lightEmission,
			ZOffset = 1,
		}
	end,
	motes = function(look, size)
		local M = look.mote
		return "IceGlint", {
			Speed = range(1, 2),
			SpreadAngle = Vector2.new(40, 40),
			Drag = 3,
			Lifetime = range(M.life[1], M.life[2]),
			Size = ns({ { 0, 0 }, { 0.12, size }, { 0.55, size * 0.7 }, { 1, 0 } }),
			Transparency = ns({ { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } }),
			Color = ColorSequence.new(look.pale),
			LightEmission = look.lightEmission,
			ZOffset = 2,
		}
	end,
}

SPECS.ringFlat = SPECS.ring -- same image, lying on a surface
SPECS.pulse = SPECS.ring
local FLAT = { Orientation = Enum.ParticleOrientation.VelocityPerpendicular, EmissionDirection = Enum.NormalId.Top }

local function burst(self: any, kind: string, size: number, life: number, at: CFrame, count: number, extra: { [string]: any }?)
	local key = kind .. ":" .. size .. ":" .. life
	local entry = self.shared[key]
	if entry == nil then
		entry = {}
		self.shared[key] = entry
		local texture, spec = SPECS[kind](self.look, size, life)
		if Fx.ready(texture) then
			entry.attachment = Instance.new("Attachment")
			entry.attachment.Parent = self.holder
			spec.texture = texture
			spec.Rate = 0
			for property, value in extra or {} do
				spec[property] = value
			end
			entry.emitter = Particles.emitter(entry.attachment, spec)
		end
	end
	if entry.emitter then
		entry.attachment.CFrame = at
		entry.emitter:Emit(count)
	end
end

function Fx.star(self: any, position: Vector3, size: number, life: number)
	burst(self, "star", size, life, frame(self, position, Vector3.yAxis), 1)
end

function Fx.ring(self: any, position: Vector3, size: number, life: number, normal: Vector3?)
	if normal then
		burst(self, "ringFlat", size, life, frame(self, position, normal), 1, FLAT)
	else
		burst(self, "ring", size, life, frame(self, position, Vector3.yAxis), 1)
	end
end

function Fx.motes(self: any, position: Vector3, direction: Vector3, count: number, spread: number?, speed: { number }?, rise: number?, exact: boolean?)
	local n = if exact then count else math.floor(count * self.tier.particles + 0.5)
	if n <= 0 then
		return
	end
	local M = self.look.mote
	local size = M.size[1] + (M.size[2] - M.size[1]) * 0.5
	local key = "motes:" .. (spread or 40) .. ":" .. (rise or 0)
	local entry = self.shared[key]
	if entry == nil then
		entry = {}
		self.shared[key] = entry
		local texture, spec = SPECS.motes(self.look, size)
		if Fx.ready(texture) then
			entry.attachment = Instance.new("Attachment")
			entry.attachment.Parent = self.holder
			spec.texture = texture
			spec.Rate = 0
			spec.SpreadAngle = Vector2.new(spread or 40, spread or 40)
			spec.Acceleration = Vector3.new(0, rise or 0, 0)
			entry.emitter = Particles.emitter(entry.attachment, spec)
		end
	end
	if entry.emitter then
		if speed then
			entry.emitter.Speed = range(speed[1], speed[2])
		end
		entry.attachment.CFrame = frame(self, position, direction)
		entry.emitter:Emit(n)
	end
end

-- A flat ring travelling along `direction` (a pulse along a beam).
function Fx.pulse(self: any, position: Vector3, direction: Vector3, size: number, life: number, speed: number)
	burst(self, "pulse", size, life, frame(self, position, direction), 1, {
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		Speed = range(speed),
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
