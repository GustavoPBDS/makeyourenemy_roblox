-- How Fireball looks. Reference look for a basic skill (docs/ART_PIPELINE.md).
-- Purely visual: every size and time here can change without touching a hit.
--
-- Reading order of each stage, most important first (what the eye must get):
--   charge      embers pulled into the palm -> a flame that kindles -> a ball of fire that grows
--   projectile  white-hot core -> ragged shell of flame -> tail, embers, a little smoke
--   impact      flash -> fire thrown outwards and stopped short -> ring -> embers falling -> smoke
-- Layers marked `optional` need a published texture; without it the stage still
-- reads, with fewer layers.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Library = require(script.Parent.Parent.Parent.Library)
local Palettes = require(script.Parent.Parent.Parent.Palettes)
local Particles = require(script.Parent.Parent.Parent.Particles)
local Quality = require(script.Parent.Parent.Parent.Quality)

local Fire = Palettes.Fire
local ns, cs, range = Particles.ns, Particles.cs, Particles.range

local FLAME_FLIPBOOK = { layout = "Grid4x4", mode = "Loop", fps = { 20, 28 } }
-- Flames are drawn pointing up in the texture. Aligned to their own motion, the
-- tip leads: swept back on the sphere, thrown outwards in the burst, rising in
-- the palm. (If a Roblox change ever makes them look sideways, use FacingCamera.)
local FLAME_ORIENTATION = Enum.ParticleOrientation.VelocityParallel
local SMOKE_FLIPBOOK = { layout = "Grid2x2", mode = "Loop", fps = { 0, 0 } } -- four puffs, one picked per particle

-- Charge
local GATHER_RADIUS = 1.7 -- studs the embers travel into the palm
local GATHER_SPEED = 7.5
local BALL_STARTS_AT = 0.4 -- share of the cast time after which the ball itself forms
local BALL_SIZE = 1.9 -- glow diameter when the cast ends (the projectile takes over at this size)
local CHARGE_LIGHT = { range = 11, brightness = 1.4 }
-- Projectile
local SHELL_SPIN = 14 -- radians per second of the mesh shell around the flight axis
local SHELL_SIZE = 2.6 -- studs across, for the imported mesh
local SHELL_ALIGN = CFrame.identity -- fixes the mesh's axes if the import came out rotated
local TRAIL_HALF_WIDTH = 0.8
local FLIGHT_LIGHT = { range = 14, brightness = 1.4, flicker = 0.35, rate = 13 }
-- Impact
local IMPACT_LIFE = 1.6 -- seconds until the last smoke of a burst is gone
local IMPACT_LIGHT = { brightness = 5, time = 0.28 }
local RING_TIME = 0.32
local SPIKES_TIME = 0.22

local Fireball = {}

Fireball.animation = "FireballCast"
-- Version v1 (Config/VfxLooks). Moved unchanged from Looks/Fireball.luau when looks
-- got versions (docs/VFX_LAB_INTEGRATION.md section 11); only the require paths and
-- the two declarations below were added.
-- Config/VfxAssets.Textures keys this version draws with (the VFX Lab reports the
-- unpublished ones per version; VfxLooks.spec checks the list against the code).
Fireball.textures = { "FlameSheet", "Ember", "Smoke", "Glow", "ShockRing", "FlameTrail", "FireBurst" }
-- Seconds from the impact until the last instance of the burst is gone
-- (longest smoke lifetime 1.4 + IMPACT_LIFE 1.6 + release margin). Read by the lab adapter.
Fireball.settle = 3.1

---------------------------------------------------------------- charge
-- `palm`: attachment on the caster's hand. Everything goes into `scope`, which
-- the caller fades when the sphere leaves the hand or the cast is cancelled.
function Fireball.charge(palm: Attachment, duration: number, scope)
	-- Embers drawn in from around the hand. Inward emission needs a part for its
	-- shape, so an invisible one follows the palm.
	local gather = scope:add(Particles.holder(palm.WorldPosition, "FireballGather"))
	gather.Size = Vector3.one * GATHER_RADIUS * 2
	scope:add(RunService.RenderStepped:Connect(function()
		gather.Position = palm.WorldPosition
	end))
	Particles.emitter(gather, {
		texture = "Ember",
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Rate = 60,
		Lifetime = range(GATHER_RADIUS / GATHER_SPEED * 0.85, GATHER_RADIUS / GATHER_SPEED),
		Speed = range(GATHER_SPEED * 0.85, GATHER_SPEED),
		Size = ns({ { 0, 0.05 }, { 0.3, 0.24 }, { 1, 0.08 } }),
		Color = cs({ { 0, Fire.Edge }, { 0.5, Fire.Body }, { 1, Fire.Hot } }),
		Transparency = ns({ { 0, 1 }, { 0.25, 0 }, { 1, 0.2 } }),
		LightEmission = 1,
		LockedToPart = true,
	})

	-- The flame that kindles in the palm: small, restless, rising.
	Particles.emitter(palm, {
		texture = "FlameSheet",
		flipbook = FLAME_FLIPBOOK,
		Orientation = FLAME_ORIENTATION,
		Rate = 36,
		Lifetime = range(0.22, 0.36),
		Speed = range(0.6, 1.6),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 11, 0),
		Size = ns({ { 0, 0.35 }, { 0.35, 0.95 }, { 1, 0.15 } }),
		Color = cs({ { 0, Fire.Core }, { 0.25, Fire.Hot }, { 0.6, Fire.Body }, { 1, Fire.Edge } }),
		Transparency = ns({ { 0, 0.2 }, { 0.5, 0.35 }, { 1, 1 } }),
		LightEmission = 0.55,
	})

	-- The ball: one glow that swells for the whole cast, and flames that hug it
	-- once it is big enough to be a ball.
	local glow = Particles.emitter(palm, {
		texture = "Glow",
		Rate = 0,
		Lifetime = range(duration),
		Speed = range(0),
		Size = ns({ { 0, 0 }, { 0.35, BALL_SIZE * 0.45 }, { 0.8, BALL_SIZE * 0.92 }, { 1, BALL_SIZE } }),
		Color = cs({ { 0, Fire.Body }, { 0.5, Fire.Hot }, { 1, Fire.Core } }),
		Transparency = ns({ { 0, 0.5 }, { 0.6, 0.25 }, { 1, 0.15 } }),
		LightEmission = 1,
		Brightness = 1.6,
		ZOffset = 0.5,
		LockedToPart = true,
	})
	if glow then
		glow:Emit(1)
	end
	local ball = Particles.emitter(palm, {
		texture = "FlameSheet",
		flipbook = FLAME_FLIPBOOK,
		Enabled = false,
		Orientation = FLAME_ORIENTATION,
		Rate = 46,
		Lifetime = range(0.16, 0.28),
		Speed = range(1.5, 3.5),
		SpreadAngle = Vector2.new(180, 180),
		Size = ns({ { 0, 0.8 }, { 0.4, 1.25 }, { 1, 0.3 } }),
		Color = cs({ { 0, Fire.Hot }, { 0.5, Fire.Body }, { 1, Fire.Edge } }),
		Transparency = ns({ { 0, 0.15 }, { 0.5, 0.35 }, { 1, 1 } }),
		LightEmission = 0.6,
		LockedToPart = true,
	})
	if ball then
		scope:after(duration * BALL_STARTS_AT, function()
			ball.Enabled = true
		end)
	end

	if Quality.atLeast("Medium") then
		local light = Instance.new("PointLight")
		light.Color = Fire.Light
		light.Shadows = false
		light.Range, light.Brightness = 0, 0
		light.Parent = palm
		TweenService:Create(light, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Range = CHARGE_LIGHT.range, Brightness = CHARGE_LIGHT.brightness }):Play()
	end
end

---------------------------------------------------------------- projectile
-- `holder` looks along the flight: behind the sphere is its local +Z (Back).
-- Returns the per-frame step (mesh spin, light flicker).
function Fireball.projectile(holder: BasePart, scope)
	local core = Particles.attachment(holder)
	local tail = Particles.attachment(holder, Vector3.new(0, 0, 0.9))

	-- Hot, bright core: what the eye follows.
	Particles.emitter(core, {
		texture = "Glow",
		Rate = 26,
		Lifetime = range(0.12, 0.16),
		Speed = range(0),
		Size = ns({ { 0, 1.8 }, { 1, 1.4 } }),
		Color = cs({ { 0, Fire.Core }, { 1, Fire.Hot } }),
		Transparency = ns({ { 0, 0.25 }, { 1, 0.7 } }),
		LightEmission = 1,
		Brightness = 2,
		ZOffset = 1,
		LockedToPart = true,
	})
	-- Ragged shell of flame wrapped around it and swept back: the silhouette is
	-- a comet, never a clean circle.
	Particles.emitter(Particles.attachment(holder, Vector3.new(0, 0, -0.5)), {
		texture = "FlameSheet",
		flipbook = FLAME_FLIPBOOK,
		Orientation = FLAME_ORIENTATION,
		EmissionDirection = Enum.NormalId.Back,
		Rate = 55,
		Lifetime = range(0.16, 0.24),
		Speed = range(4, 7),
		SpreadAngle = Vector2.new(70, 70),
		Size = ns({ { 0, 1.3 }, { 0.4, 1.9 }, { 1, 0.6 } }),
		Color = cs({ { 0, Fire.Core }, { 0.25, Fire.Hot }, { 1, Fire.Body } }),
		Transparency = ns({ { 0, 0.1 }, { 0.5, 0.35 }, { 1, 1 } }),
		LightEmission = 0.6,
		ZOffset = 0.5,
		LockedToPart = true,
	})
	-- Tail: flames left behind in the world, cooling from yellow to dark red.
	Particles.emitter(tail, {
		texture = "FlameSheet",
		flipbook = FLAME_FLIPBOOK,
		Orientation = FLAME_ORIENTATION,
		EmissionDirection = Enum.NormalId.Back,
		Rate = 85,
		Lifetime = range(0.28, 0.45),
		Speed = range(4, 9),
		SpreadAngle = Vector2.new(24, 24),
		Drag = 2,
		Acceleration = Vector3.new(0, 3, 0),
		Size = ns({ { 0, 1.9 }, { 0.3, 1.5 }, { 1, 0.2 } }),
		Color = cs({ { 0, Fire.Hot }, { 0.3, Fire.Body }, { 0.7, Fire.Edge }, { 1, Fire.Ash } }),
		Transparency = ns({ { 0, 0.15 }, { 0.5, 0.5 }, { 1, 1 } }),
		LightEmission = 0.5,
	})
	-- Embers shed along the way; they fall, so the path stays readable for a moment.
	Particles.emitter(tail, {
		texture = "Ember",
		EmissionDirection = Enum.NormalId.Back,
		Rate = 30,
		Lifetime = range(0.45, 0.85),
		Speed = range(5, 12),
		SpreadAngle = Vector2.new(55, 55),
		Drag = 1.5,
		Acceleration = Vector3.new(0, -14, 0),
		Size = ns({ { 0, 0.2 }, { 0.6, 0.13 }, { 1, 0 } }),
		Color = cs({ { 0, Fire.Hot }, { 0.5, Fire.Body }, { 1, Fire.Edge } }),
		Transparency = ns({ { 0, 0 }, { 0.7, 0 }, { 1, 1 } }),
		LightEmission = 1,
	})
	-- Streaks of flame drawn by the motion itself.
	Particles.trail(Particles.attachment(holder, Vector3.new(0, TRAIL_HALF_WIDTH, 0.4)), Particles.attachment(holder, Vector3.new(0, -TRAIL_HALF_WIDTH, 0.4)), {
		texture = "FlameTrail",
		TextureMode = Enum.TextureMode.Wrap,
		TextureLength = 5,
		Lifetime = 0.32,
		MinLength = 0.05,
		WidthScale = ns({ { 0, 1 }, { 0.5, 0.55 }, { 1, 0 } }),
		Color = cs({ { 0, Fire.Hot }, { 0.4, Fire.Body }, { 1, Fire.Edge } }),
		Transparency = ns({ { 0, 0.25 }, { 0.6, 0.6 }, { 1, 1 } }),
		LightEmission = 0.85,
		Brightness = 1.5,
	})

	local light: PointLight? = nil
	local shell: BasePart? = nil
	if Quality.atLeast("Medium") then
		-- A little smoke, behind everything: fire that burns something.
		Particles.emitter(tail, {
			texture = "Smoke",
			flipbook = SMOKE_FLIPBOOK,
			EmissionDirection = Enum.NormalId.Back,
			Rate = 14,
			Lifetime = range(0.5, 0.8),
			Speed = range(1, 3),
			SpreadAngle = Vector2.new(20, 20),
			Rotation = range(0, 360),
			RotSpeed = range(-40, 40),
			Size = ns({ { 0, 1.3 }, { 1, 3 } }),
			Color = cs(Fire.Smoke),
			Transparency = ns({ { 0, 0.75 }, { 0.5, 0.85 }, { 1, 1 } }),
			LightEmission = 0,
			ZOffset = -1,
		})
		light = Instance.new("PointLight")
		light.Color = Fire.Light
		light.Shadows = false
		light.Range, light.Brightness = FLIGHT_LIGHT.range, FLIGHT_LIGHT.brightness
		light.Parent = core
		-- Imported mesh (optional): a solid, irregular body of flame under the particles.
		shell = Library.mesh("Fireball", "Shell")
		if shell then
			shell.Material = Enum.Material.Neon
			shell.Color = Fire.Body
			shell.Transparency = 0.35
			shell.Size = shell.Size * (SHELL_SIZE / math.max(shell.Size.X, shell.Size.Y, shell.Size.Z))
			shell.CFrame = holder.CFrame * SHELL_ALIGN
			shell.Parent = holder
			scope:add(shell)
		end
	end

	local elapsed, spin = 0, 0
	return function(dt: number)
		elapsed += dt
		if light then
			light.Brightness = FLIGHT_LIGHT.brightness + FLIGHT_LIGHT.flicker * math.noise(elapsed * FLIGHT_LIGHT.rate, 0.5)
		end
		if shell then
			spin += SHELL_SPIN * dt
			shell.CFrame = holder.CFrame * CFrame.Angles(0, 0, spin) * SHELL_ALIGN
		end
	end
end

---------------------------------------------------------------- impact
-- A mesh that swells and fades (ring, spikes). `size` is its final width.
local function swell(mesh: BasePart, at: CFrame, size: number, seconds: number, color: Color3, parent: Instance)
	local scale = size / math.max(mesh.Size.X, mesh.Size.Y, mesh.Size.Z)
	local full = mesh.Size * scale
	mesh.Material = Enum.Material.Neon
	mesh.Color = color
	mesh.Transparency = 0.2
	mesh.Size = full * 0.2
	mesh.CFrame = at
	mesh.Parent = parent
	TweenService:Create(mesh, TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = full, Transparency = 1 }):Play()
end

-- `normal` points away from what was hit; `radius` is the blast radius, so the
-- effect is exactly as large as the area that hurts.
function Fireball.impact(position: Vector3, normal: Vector3, outcome: string, radius: number)
	local up = if math.abs(normal.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local holder = Particles.holder(CFrame.lookAt(position, position + normal, up), "FireballImpact")
	local centre = Particles.attachment(holder)

	local fire = Particles.emitter(centre, {
		texture = "FlameSheet",
		flipbook = FLAME_FLIPBOOK,
		Orientation = FLAME_ORIENTATION,
		Rate = 0,
		Lifetime = range(0.28, 0.5),
		Speed = range(radius * 2.7, radius * 5), -- thrown hard, stopped short by the drag: a burst, not a cloud
		SpreadAngle = Vector2.new(180, 180),
		Drag = 7,
		Size = ns({ { 0, 1.4 }, { 0.3, radius * 0.55 }, { 1, 1 } }),
		Color = cs({ { 0, Fire.Core }, { 0.15, Fire.Hot }, { 0.45, Fire.Body }, { 0.8, Fire.Edge }, { 1, Fire.Ash } }),
		Transparency = ns({ { 0, 0.05 }, { 0.45, 0.3 }, { 1, 1 } }),
		LightEmission = 0.55,
	})
	local smoke = if Quality.atLeast("Medium")
		then Particles.emitter(centre, {
			texture = "Smoke",
			flipbook = SMOKE_FLIPBOOK,
			Rate = 0,
			Lifetime = range(0.9, 1.4),
			Speed = range(2, 6),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 2,
			Acceleration = Vector3.new(0, 3.5, 0),
			Rotation = range(0, 360),
			RotSpeed = range(-30, 30),
			Size = ns({ { 0, radius * 0.45 }, { 1, radius } }),
			Color = cs(Fire.Smoke),
			Transparency = ns({ { 0, 0.62 }, { 0.5, 0.8 }, { 1, 1 } }),
			LightEmission = 0,
			ZOffset = -1,
		})
		else nil

	if outcome == "Expired" then
		-- Out of range: it just burns out. No flash, no ring, nothing that says "hit".
		Particles.burst(fire, 5)
		Particles.burst(smoke, 3)
		Particles.release(holder, IMPACT_LIFE)
		return
	end

	local flash = Particles.emitter(centre, {
		texture = "Glow",
		Rate = 0,
		Lifetime = range(0.14),
		Speed = range(0),
		Size = ns({ { 0, 1 }, { 0.3, radius * 1.5 }, { 1, radius * 0.7 } }),
		Color = cs({ { 0, Fire.Core }, { 1, Fire.Hot } }),
		Transparency = ns({ { 0, 0 }, { 1, 1 } }),
		LightEmission = 1,
		Brightness = 2,
		ZOffset = 2,
	})
	local rays = Particles.emitter(centre, {
		texture = "FireBurst",
		optional = true,
		Rate = 0,
		Lifetime = range(0.2, 0.26),
		Speed = range(0),
		Rotation = range(0, 360),
		Size = ns({ { 0, 2 }, { 0.4, radius * 1.6 }, { 1, radius * 1.9 } }),
		Color = cs({ { 0, Fire.Hot }, { 1, Fire.Body } }),
		Transparency = ns({ { 0, 0 }, { 0.5, 0.35 }, { 1, 1 } }),
		LightEmission = 0.9,
		ZOffset = 1,
	})
	-- The shock wave lies on the surface that was hit (flat against the normal).
	local ring = Particles.emitter(centre, {
		texture = "ShockRing",
		optional = true,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Front,
		Rate = 0,
		Lifetime = range(RING_TIME),
		Speed = range(0.05),
		Rotation = range(0, 360),
		Size = ns({ { 0, 1 }, { 0.35, radius * 1.5 }, { 1, radius * 2 } }),
		Color = cs({ { 0, Fire.Core }, { 1, Fire.Body } }),
		Transparency = ns({ { 0, 0.15 }, { 0.6, 0.6 }, { 1, 1 } }),
		LightEmission = 0.6,
	})
	local embers = Particles.emitter(centre, {
		texture = "Ember",
		EmissionDirection = Enum.NormalId.Front,
		Rate = 0,
		Lifetime = range(0.5, 1),
		Speed = range(18, 36),
		SpreadAngle = Vector2.new(85, 85),
		Drag = 2.2,
		Acceleration = Vector3.new(0, -48, 0),
		Size = ns({ { 0, 0.26 }, { 0.6, 0.14 }, { 1, 0 } }),
		Color = cs({ { 0, Fire.Core }, { 0.2, Fire.Hot }, { 0.6, Fire.Body }, { 1, Fire.Edge } }),
		Transparency = ns({ { 0, 0 }, { 0.75, 0 }, { 1, 1 } }),
		LightEmission = 1,
	})

	Particles.burst(flash, 1)
	Particles.burst(fire, 18)
	Particles.burst(rays, 2)
	Particles.burst(ring, 1)
	Particles.burst(embers, 28)
	Particles.burst(smoke, 6)

	if Quality.atLeast("Medium") then
		local light = Instance.new("PointLight")
		light.Color = Fire.Light
		light.Shadows = false
		light.Range = radius * 3
		light.Brightness = IMPACT_LIGHT.brightness
		light.Parent = centre
		TweenService:Create(light, TweenInfo.new(IMPACT_LIGHT.time), { Brightness = 0 }):Play()
		-- Imported meshes (optional): a solid ring and spikes of flame under the particles.
		local ringMesh, spikes = Library.mesh("Fireball", "Ring"), Library.mesh("Fireball", "Spikes")
		if ringMesh then
			swell(ringMesh, holder.CFrame * CFrame.Angles(math.rad(90), 0, 0), radius * 2, RING_TIME, Fire.Hot, holder)
		end
		if spikes then
			swell(spikes, holder.CFrame * CFrame.Angles(0, 0, math.random() * math.pi * 2), radius * 1.6, SPIKES_TIME, Fire.Body, holder)
		end
	end
	Particles.release(holder, IMPACT_LIFE)
end

return Fireball
