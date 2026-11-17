-- Ice kit: the small layers around the crystals, all through the Vfx kit (Particles). Strict textures, as
-- Water and Fireball V2: a layer whose key is not published is not drawn (no stand-in), logged once.
--   Fx.new(scope, parent, at, tier, look) -> fx    one invisible holder per play; every emitter hangs on it
--   fx:mist(position, count, size?)    cold mist in round lobes, low and slow (KA-05: the only curved thing)
--   fx:shards(position, count, speed?) small angular fragments: fall and spin
--   fx:glint(position)                 one short star on a facet tip (never a constant shine)
--   fx:frost(position, normal, size, grow, life)  flat patch on the surface, growing in held steps
--   fx:groundCrack(position, normal, size, life)  the cracked ground, flat (same drawing as the crystals')
--   fx:streak(attachment0, attachment1, life)     the lance's cold streak (Trail)
--   fx:flash(position)                 a brief light at a break (High only)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Library = require(script.Parent.Parent.Library)
local Particles = require(script.Parent.Parent.Particles)

local ns, range = Particles.ns, Particles.range

local MODULE = "IceKit"

local Fx = {}
Fx.__index = Fx

Fx.TEXTURES = { "IceShard", "IceMist", "IceFrost", "IceCrack1", "IceCrack2", "IceGlint", "IceStreak" }

local warned: { [string]: boolean } = {}

function Fx.ready(key: string): boolean
	local _, custom = Library.texture(key)
	if custom then
		return true
	end
	if not warned[key] then
		warned[key] = true
		Log.warn("VFX_ICE_NOT_READY", MODULE, { missing = key, drawn = "nothing (no stand-in): not ready for an art review" })
	end
	return false
end

function Fx.id(key: string): string
	local id, custom = Library.texture(key)
	return if custom then id else ""
end

function Fx.new(scope: any, parent: Instance, at: Vector3, tier: { [string]: any }, look: { [string]: any })
	local holder = Instance.new("Part")
	holder.Name = "IceFx"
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
	return setmetatable({ scope = scope, holder = holder, tier = tier, look = look, emitters = {} }, Fx)
end

local function point(self: any, position: Vector3, up: Vector3?): Attachment
	local y = (up or Vector3.yAxis).Unit
	local x = if math.abs(y.Y) < 0.95 then y:Cross(Vector3.yAxis).Unit else Vector3.xAxis
	local attachment = Instance.new("Attachment")
	attachment.CFrame = CFrame.fromMatrix(position - self.holder.Position, x, y)
	attachment.Parent = self.holder
	return attachment
end

-- One emitter per kind per play, moved to where it emits (emitted particles stay in the world).
local function shared(self: any, kind: string, key: string, spec: { [string]: any }): (ParticleEmitter?, Attachment?)
	if self.emitters[kind] then
		return self.emitters[kind].emitter, self.emitters[kind].point
	end
	if not Fx.ready(key) then
		self.emitters[kind] = {}
		return nil, nil
	end
	local attachment = point(self, self.holder.Position)
	spec.texture = key
	local emitter = Particles.emitter(attachment, spec)
	self.emitters[kind] = { emitter = emitter, point = attachment }
	return emitter, attachment
end

local function emit(self: any, emitter: ParticleEmitter?, attachment: Attachment?, position: Vector3, count: number)
	if not emitter or not attachment then
		return
	end
	local n = math.floor(count * self.tier.particles + 0.5)
	if n <= 0 then
		return
	end
	attachment.Position = position - self.holder.Position
	emitter:Emit(n)
end

function Fx.mist(self: any, position: Vector3, count: number, size: number?)
	local s = size or 1
	local emitter, attachment = shared(self, "mist", "IceMist", {
		Rate = 0,
		Speed = range(1.5, 4),
		SpreadAngle = Vector2.new(80, 80),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -0.6, 0),
		Drag = 2.5,
		Lifetime = range(0.8, 1.4),
		Size = ns({ { 0, 1.2 * s }, { 0.4, 2.6 * s }, { 1, 3.2 * s } }),
		Transparency = ns({ { 0, 0.45 }, { 0.5, 0.6 }, { 1, 1 } }),
		Rotation = range(0, 360),
		RotSpeed = range(-20, 20),
		ZOffset = -0.5,
		LightEmission = 0,
	})
	emit(self, emitter, attachment, position, count)
end

function Fx.shards(self: any, position: Vector3, count: number, speed: number?)
	local v = speed or 1
	local emitter, attachment = shared(self, "shards", "IceShard", {
		Rate = 0,
		flipbook = { layout = "Grid2x2", mode = "Loop", fps = { 0, 0 } }, -- a random shape per particle, held
		Speed = range(8 * v, 20 * v),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -self.look.gravity, 0),
		Drag = 0.6,
		Lifetime = range(0.5, 0.9),
		Size = ns({ { 0, 0.55 }, { 0.75, 0.45 }, { 1, 0.2 } }),
		Transparency = ns({ { 0, 0 }, { 0.7, 0 }, { 1, 1 } }),
		Rotation = range(0, 360),
		RotSpeed = range(-480, 480),
		LightEmission = 0,
	})
	emit(self, emitter, attachment, position, count)
end

function Fx.glint(self: any, position: Vector3)
	if not self.tier.glints then
		return
	end
	local emitter, attachment = shared(self, "glint", "IceGlint", {
		Rate = 0,
		Speed = range(0),
		Lifetime = range(0.16, 0.24),
		Size = ns({ { 0, 0.2 }, { 0.25, 1.6 }, { 1, 0 } }),
		Transparency = ns({ { 0, 0 }, { 0.6, 0.1 }, { 1, 1 } }),
		Rotation = range(-12, 12),
		LightEmission = 0.4,
		ZOffset = 1,
	})
	if emitter and attachment then
		attachment.Position = position - self.holder.Position
		emitter:Emit(1) -- a glint is one, at every tier that draws it
	end
end

-- Held steps for a growing Size: the patch reappears bigger every drawing (KA-05 rhythm), then stays.
local function steps(size: number, grow: number, life: number, count: number): NumberSequence
	local points = { { 0, size * 0.18 } }
	local share = math.clamp(grow / life, 0.05, 0.9)
	for index = 1, count do
		local t = share * index / count
		table.insert(points, { t - 0.001, size * (0.18 + 0.82 * (index - 1) / count) })
		table.insert(points, { t, size * (0.18 + 0.82 * index / count) })
	end
	table.insert(points, { 1, size })
	return ns(points)
end

local function flat(self: any, key: string, position: Vector3, normal: Vector3, sizes: NumberSequence, life: number, fade: { number }): ParticleEmitter?
	if not Fx.ready(key) then
		return nil
	end
	local attachment = point(self, position + normal.Unit * 0.06, normal)
	local emitter = Particles.emitter(attachment, {
		texture = key,
		Rate = 0,
		Speed = range(0.01),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Lifetime = range(life),
		Size = sizes,
		Transparency = ns({ { 0, fade[1] }, { fade[2], fade[1] }, { 1, 1 } }),
		Rotation = range(0, 360),
		LightEmission = 0,
	})
	if emitter then
		emitter:Emit(1)
	end
	return emitter
end

function Fx.frost(self: any, position: Vector3, normal: Vector3, size: number, grow: number, life: number)
	return flat(self, "IceFrost", position, normal, steps(size, grow, life, self.look.growSteps), life, { 0.08, 0.8 })
end

function Fx.groundCrack(self: any, position: Vector3, normal: Vector3, size: number, life: number)
	return flat(self, "IceCrack2", position + normal.Unit * 0.02, normal, ns(size), life, { 0.05, 0.75 })
end

function Fx.streak(self: any, a0: Attachment, a1: Attachment, life: number): Trail?
	if not Fx.ready("IceStreak") then
		return nil
	end
	return Particles.trail(a0, a1, {
		texture = "IceStreak",
		TextureMode = Enum.TextureMode.Stretch,
		Lifetime = life,
		MinLength = 0.05,
		WidthScale = ns({ { 0, 1 }, { 1, 0.25 } }),
		Transparency = ns({ { 0, 0.1 }, { 1, 1 } }),
		LightEmission = 0.15,
	})
end

function Fx.flash(self: any, position: Vector3)
	if not self.tier.light then
		return
	end
	local rules = self.look.flash
	local attachment = point(self, position)
	local light = Instance.new("PointLight")
	light.Brightness = rules.brightness
	light.Range = rules.range
	light.Color = rules.color
	light.Shadows = false
	light.Parent = attachment
	self.scope:after(rules.seconds, function()
		attachment:Destroy()
	end)
end

return Fx
