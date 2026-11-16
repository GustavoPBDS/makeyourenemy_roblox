-- How a burning enemy looks (status "Burn", left by Fireball). Small flames and
-- rising embers on its largest body parts: enough to see that it burns and for
-- how long, never enough to hide the boss or its attack warnings.
-- The flames weaken in the last moments, so the end of the effect can be read.
local Cues = require(script.Parent.Parent.Parent.Cues)
local Palettes = require(script.Parent.Parent.Parent.Palettes)
local Particles = require(script.Parent.Parent.Parent.Particles)
local Quality = require(script.Parent.Parent.Parent.Quality)

local Fire = Palettes.Fire
local ns, cs, range = Particles.ns, Particles.cs, Particles.range

local FLAME_FLIPBOOK = { layout = "Grid4x4", mode = "Loop", fps = { 16, 22 } }
local PARTS = { Low = 2, Medium = 3, High = 4 } -- body parts that carry flames
local REFERENCE_SIZE = 3 -- studs: a body part this large gets flames of scale 1
local MIN_SCALE, MAX_SCALE = 0.8, 3.5
local FLAME_RATE, EMBER_RATE = 9, 5 -- per body part, per second
local FADE_TIME = 0.8 -- seconds before the end in which the flames weaken
local FADE_FLOOR = 0.25 -- share of the flames still burning at the very end
local LIGHT = { range = 10, brightness = 0.8 }

local Burn = {}

-- Version v1 (Config/VfxLooks). Moved unchanged from Looks/Burn.luau; only the
-- require paths and these two declarations were added.
Burn.textures = { "FlameSheet", "Ember" }
Burn.settle = 1.1 -- seconds after the status ends until the last flame is gone (lifetime 1.0 + margin)

-- Visible body parts, largest first.
local function bodyParts(model: Model, count: number): { BasePart }
	local parts = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			table.insert(parts, descendant)
		end
	end
	table.sort(parts, function(a, b)
		return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
	end)
	return table.move(parts, 1, math.min(count, #parts), 1, {})
end

function Burn.status(model: Model, scope)
	local emitters: { { emitter: ParticleEmitter, rate: number } } = {}
	local parts = bodyParts(model, PARTS[Quality.tier()])
	for _, part in parts do
		local scale = math.clamp(part.Size.Magnitude / REFERENCE_SIZE, MIN_SCALE, MAX_SCALE)
		local flames = Particles.emitter(part, {
			texture = "FlameSheet",
			flipbook = FLAME_FLIPBOOK,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			Orientation = Enum.ParticleOrientation.VelocityParallel, -- tips up, following the rise
			Rate = FLAME_RATE,
			Lifetime = range(0.4, 0.7),
			Speed = range(1.5, 3.5),
			SpreadAngle = Vector2.new(25, 25),
			Acceleration = Vector3.new(0, 5, 0),
			Size = ns({ { 0, 0.8 * scale }, { 0.35, 1.2 * scale }, { 1, 0.2 * scale } }),
			Color = cs({ { 0, Fire.Hot }, { 0.4, Fire.Body }, { 1, Fire.Edge } }),
			Transparency = ns({ { 0, 0.3 }, { 0.5, 0.5 }, { 1, 1 } }),
			LightEmission = 0.5,
		})
		local embers = Particles.emitter(part, {
			texture = "Ember",
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			Rate = EMBER_RATE,
			Lifetime = range(0.6, 1),
			Speed = range(2, 5),
			SpreadAngle = Vector2.new(40, 40),
			Acceleration = Vector3.new(0, 6, 0),
			Size = ns({ { 0, 0.16 * scale }, { 1, 0 } }),
			Color = cs({ { 0, Fire.Hot }, { 1, Fire.Edge } }),
			Transparency = ns({ { 0, 0 }, { 0.7, 0.1 }, { 1, 1 } }),
			LightEmission = 1,
		})
		for _, emitter in { flames, embers } do
			if emitter then
				scope:add(emitter)
				table.insert(emitters, { emitter = emitter, rate = emitter.Rate })
			end
		end
	end

	local anchor = model.PrimaryPart or parts[1]
	if anchor then
		if Quality.atLeast("Medium") then
			local light = Instance.new("PointLight")
			light.Color = Fire.Light
			light.Shadows = false
			light.Range, light.Brightness = LIGHT.range, LIGHT.brightness
			light.Parent = anchor
			scope:add(light)
		end
		local sound = Cues.sound("Burn", "Loop", anchor)
		if sound then
			scope:add(sound)
		end
	end

	return function(remaining: number)
		local strength = math.clamp(remaining / FADE_TIME, FADE_FLOOR, 1)
		for _, entry in emitters do
			entry.emitter.Rate = entry.rate * strength
		end
	end
end

return Burn
