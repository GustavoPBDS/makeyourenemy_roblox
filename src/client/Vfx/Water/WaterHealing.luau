-- Water kit: restoration around a character (art: ITERATION_2.md 5; owner: H1 discreet, H2 main).
-- The same water as the current, converging and rising, slower and more see-through:
--   ribbons   Trails on heads that come in along the floor, wrap the body WITHOUT a regular helix (the turn
--             drifts), never closer than minRadius, the first two meet halfway up and part again (blended in
--             cylindrical coordinates, never through the body); at the end each one curls (the head turns
--             tighter and rises) so the tip is a hook, never a straight needle. HealFlow1..4 at 12/s.
--   lowWave   (H2) a wider low current that wraps the legs
--   puddle    HealPuddle flipbook lying at the feet
--   beads     WaterDropRound tinted turquoise, rising (no glow, no star)
--   glint     (H2) the closing reflection: a short HealGlint Trail runs once up over the water and the
--             character, with a soft PointLight from Medium quality up
-- Healing.play(params) -> seconds until everything it made is gone; everything lives in params.scope.
local RunService = game:GetService("RunService")

local Particles = require(script.Parent.Parent.Particles)
local Common = require(script.Parent.WaterCommon)

local ns, range = Particles.ns, Particles.range

local TAU = 2 * math.pi
local FLOOR_PROBE = 12
local ROOT_HEIGHT = 3 -- studs from a root part to the floor when no floor is found
local ARRIVE = 0.35 -- share of a ribbon's life spent coming in along the floor
local CURL = 0.82 -- share of a ribbon's life after which it curls and leaves
local MERGE_AT = 0.5 -- share of the life where the first two ribbons meet
local MERGE_SPAN = 0.16
local PUDDLE_AT = 0.2
local PUDDLE_FPS = 7
local FRAMES = 16
local LOW_WAVE = { width = 2.2, lag = 0.9, height = { 0.4, 1.3 }, radius = 2.1, turn = 3.0 }
local GLINT = { width = 0.55, lag = 0.16, turns = 1.25, rise = { 0.2, 5.4 }, radius = 0.95 }

local Healing = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function angleBetween(a: number, b: number): number
	return (b - a + math.pi) % TAU - math.pi
end

-- params: parent, scope, preset (merged), tier, rng, root (BasePart) or position (Vector3), ignore
function Healing.play(params: { [string]: any }): number
	local scope, preset, tier, rng = params.scope, params.preset, params.tier, params.rng
	local root: BasePart? = if typeof(params.root) == "Instance" then params.root else nil
	local function centre(): Vector3
		return if root and root.Parent then root.Position else params.position
	end
	local raycast = RaycastParams.new()
	raycast.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = { params.parent }
	for _, item in params.ignore or {} do
		if typeof(item) == "Instance" then
			table.insert(ignored, item)
		end
	end
	raycast.FilterDescendantsInstances = ignored
	local start = centre()
	local floor = workspace:Raycast(start, Vector3.new(0, -FLOOR_PROBE, 0), raycast)
	local floorOffset = if floor then floor.Position.Y - start.Y else -ROOT_HEIGHT
	local brightness = Common.brightness()
	local fps = preset.fps

	-- ribbons (and the low wave): a head part each, carrying one Trail
	local ribbons = {}
	if Common.ready("healFlow", Common.TEXTURES.healFlow) then
		local ids = Common.ids(Common.TEXTURES.healFlow)
		local function ribbon(index: number, low: boolean)
			local part = scope:add(Common.holder(params.parent, start, "WaterHealRibbon"))
			local a0 = Particles.attachment(part)
			local a1 = Particles.attachment(part)
			local trail = Particles.trail(a0, a1, {
				Lifetime = if low then LOW_WAVE.lag else preset.lag,
				TextureMode = Enum.TextureMode.Stretch,
				MinLength = 0.05,
				WidthScale = ns({ { 0, 0.55 }, { 0.15, 1 }, { 1, 0.5 } }),
				Color = ColorSequence.new(preset.color),
				Transparency = ns(preset.transparency),
				Brightness = brightness,
				Enabled = false, -- switched on once the head is at its start (no streak from the centre)
			})
			trail.Texture = ids[1]
			table.insert(ribbons, {
				part = part,
				a0 = a0,
				a1 = a1,
				trail = trail,
				low = low,
				angle0 = TAU * (index - 1) / math.max(preset.ribbons, 1) + (rng:NextNumber() - 0.5) * 0.6,
				far = Common.pick(rng, preset.farRadius),
				radius = math.max(Common.pick(rng, preset.radius), preset.minRadius),
				height = Common.pick(rng, preset.height),
				turn = Common.pick(rng, preset.turnSpeed) * (if index % 2 == 0 then -1 else 1),
				drift = rng:NextNumber() * TAU,
				life = Common.pick(rng, preset.life),
				delay = (index - 1) * preset.stagger,
				ids = ids,
			})
		end
		for index = 1, preset.ribbons do
			ribbon(index, false)
		end
		if preset.lowWave then
			ribbon(preset.ribbons + 1, true)
		end
	end

	-- puddle and beads at the feet
	local holder = scope:add(Common.holder(params.parent, start + Vector3.new(0, floorOffset + 0.06, 0), "WaterHealFeet"))
	local feet = Particles.attachment(holder, CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, Vector3.yAxis))
	scope:after(preset.duration * PUDDLE_AT, function()
		if preset.puddle > 0 and Common.ready("healPuddle", Common.TEXTURES.healPuddle) then
			Particles.burst(Particles.emitter(feet, {
				texture = "HealPuddle",
				flipbook = { layout = "Grid4x4", mode = "OneShot" },
				Rate = 0,
				Speed = range(0.01),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.zero,
				Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
				Lifetime = range(FRAMES / PUDDLE_FPS),
				Size = ns(preset.puddle),
				Rotation = range(0, 360),
				Brightness = brightness,
			}), 1)
		end
		if preset.drops > 0 and Common.ready("beads", { "WaterDropRound" }) then
			local beads = Particles.emitter(feet, {
				texture = "WaterDropRound",
				Rate = 0,
				Speed = range(1.2, 2.6),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(25, 25),
				Acceleration = Vector3.new(0, 1.5, 0),
				Drag = 0.8,
				Lifetime = range(1.1, 1.6),
				Size = ns({ { 0, 0.16 }, { 0.6, 0.2 }, { 1, 0.05 } }),
				Transparency = ns({ { 0, 0.2 }, { 0.75, 0.3 }, { 1, 1 } }),
				Color = ColorSequence.new(preset.dropColor),
				Brightness = brightness,
			})
			if beads then
				beads.Shape = Enum.ParticleEmitterShape.Cylinder
				beads.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
				Particles.burst(beads, preset.drops)
			end
		end
	end)

	-- glint (H2): one soft reflection running up over the water and the character
	local glint = nil
	if preset.glint and Common.ready("glint", Common.TEXTURES.glint) then
		local part = scope:add(Common.holder(params.parent, start, "WaterHealGlint"))
		local a0 = Particles.attachment(part, Vector3.new(-GLINT.width / 2, 0, 0))
		local a1 = Particles.attachment(part, Vector3.new(GLINT.width / 2, 0, 0))
		local trail = Particles.trail(a0, a1, {
			texture = "HealGlint",
			Lifetime = GLINT.lag,
			TextureMode = Enum.TextureMode.Stretch,
			MinLength = 0.05,
			Transparency = ns(0.1),
			Brightness = brightness,
			Enabled = false,
		})
		local light: PointLight? = nil
		if tier.glintLight then
			light = Instance.new("PointLight")
			light.Range = preset.glintLight.range
			light.Color = preset.glintLight.color
			light.Brightness = 0
			light.Shadows = false
			light.Parent = part
		end
		glint = { part = part, trail = trail, light = light, angle0 = rng:NextNumber() * TAU }
	end

	local elapsed = 0
	local connection
	connection = scope:add(RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		local c = centre()
		local floorY = c.Y + floorOffset
		local frame = math.floor(elapsed * fps)

		-- cylindrical state of every ribbon first, so the first two can meet
		local states = {}
		for index, r in ribbons do
			local t = (elapsed - r.delay) / r.life
			if t < 0 or t > 1 then
				states[index] = nil
				if t > 1 and r.trail.Enabled then
					r.trail.Enabled = false
				end
				continue
			end
			local arrive = smooth(t / ARRIVE)
			local radius = r.far + (r.radius - r.far) * arrive
			local angle = r.angle0 + r.turn * (elapsed - r.delay) + 0.35 * math.sin(1.7 * elapsed + r.drift)
			local height = if r.low then LOW_WAVE.height[1] + (LOW_WAVE.height[2] - LOW_WAVE.height[1]) * smooth(t) else 0.3 + r.height * smooth((t - ARRIVE * 0.5) / (1 - ARRIVE * 0.5))
			if r.low then
				radius = LOW_WAVE.radius + (r.far - LOW_WAVE.radius) * (1 - arrive)
				angle = r.angle0 + LOW_WAVE.turn * (elapsed - r.delay)
			end
			-- the end: tighter turn, rising, so the tip curls (never a straight needle)
			local curl = smooth((t - CURL) / (1 - CURL))
			angle += curl * curl * 2.4 * (if r.turn >= 0 then 1 else -1)
			radius = math.max(radius * (1 - 0.35 * curl), preset.minRadius * (1 - 0.5 * curl))
			height += curl * 1.2
			states[index] = { t = t, radius = radius, angle = angle, height = height, curl = curl }
		end
		if preset.merge and states[1] and states[2] and not ribbons[1].low and not ribbons[2].low then
			local a, b = states[1], states[2]
			local m = smooth(1 - math.abs((a.t + b.t) / 2 - MERGE_AT) / MERGE_SPAN) * 0.85
			if m > 0 then
				local mean = a.angle + angleBetween(a.angle, b.angle) / 2
				local radius = math.max((a.radius + b.radius) / 2, preset.minRadius)
				local height = (a.height + b.height) / 2
				for _, state in { a, b } do
					state.angle = state.angle + angleBetween(state.angle, mean) * m
					state.radius = state.radius + (radius - state.radius) * m
					state.height = state.height + (height - state.height) * m
				end
			end
		end
		for index, r in ribbons do
			local state = states[index]
			if not state then
				continue
			end
			local position = Vector3.new(c.X + math.cos(state.angle) * state.radius, floorY + state.height, c.Z + math.sin(state.angle) * state.radius)
			local tangent = Vector3.new(-math.sin(state.angle), 0, math.cos(state.angle)) * (if r.turn >= 0 then 1 else -1) + Vector3.yAxis * 0.3
			r.part.CFrame = CFrame.lookAt(position, position + tangent)
			local width = (if r.low then LOW_WAVE.width else preset.width) * (1 + preset.widthBreathe * math.sin(TAU * 0.9 * elapsed + r.drift)) * (1 - 0.6 * state.curl)
			r.a0.Position = Vector3.new(0, -width / 2, 0)
			r.a1.Position = Vector3.new(0, width / 2, 0)
			r.trail.Texture = r.ids[frame % #r.ids + 1]
			if not r.started then
				r.started = true
				r.trail.Enabled = true
			end
		end

		if glint then
			local g = (elapsed - preset.glintAt) / preset.glintTime
			if g >= 0 and g <= 1 then
				local angle = glint.angle0 + TAU * GLINT.turns * g
				local radius = preset.minRadius * GLINT.radius
				local height = GLINT.rise[1] + (GLINT.rise[2] - GLINT.rise[1]) * smooth(g)
				local position = Vector3.new(c.X + math.cos(angle) * radius, floorY + height, c.Z + math.sin(angle) * radius)
				glint.part.CFrame = CFrame.lookAt(position, position + Vector3.new(-math.sin(angle), 0.4, math.cos(angle)))
				glint.trail.Enabled = true
				if glint.light then
					glint.light.Brightness = preset.glintLight.brightness * math.sin(math.pi * g)
				end
			elseif g > 1 and glint.trail.Enabled then
				glint.trail.Enabled = false
				if glint.light then
					glint.light.Brightness = 0
				end
			end
		end

		if elapsed > preset.duration + LOW_WAVE.lag then
			connection:Disconnect()
		end
	end))

	return Healing.estimate(preset)
end

-- Seconds until everything a healing of `preset` made is gone.
function Healing.estimate(preset: { [string]: any }): number
	local ribbons = preset.stagger * preset.ribbons + preset.life[2] + math.max(preset.lag, LOW_WAVE.lag)
	local puddle = preset.duration * PUDDLE_AT + math.max(FRAMES / PUDDLE_FPS, 1.6)
	local glint = if preset.glint then preset.glintAt + preset.glintTime + GLINT.lag else 0
	return math.max(preset.duration, ribbons, puddle, glint) + 0.3
end

return Healing
