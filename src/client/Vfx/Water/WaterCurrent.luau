-- Water kit: an offensive current from the hand to whatever it meets (art: ITERATION_2.md 3).
--   formation  WaterCurl arc winding up in the hand (preset.formation seconds)
--   body       ONE Trail on the moving head (TextureMode Stretch, Lifetime = lag): it leaves attached to the
--              hand and piles into the contact, so the water is continuous. WaterFlow1..4 swapped at 12/s.
--              The head sways and heaves (the Trail carries the wave down the body) and breathes (width).
--   film       second Trail on attachments orbiting the head (reflections wound around the body)
--   lip        half an arc (curved Beam, WaterCurl) over the head: a crest, never a ring or a tube mouth
--   front      preset.head.mode: "off" | "reduced" | "intermediate". Nose: short WaterCurl ribbons from a tip
--              just ahead of the head back into the body, turning slowly (facing the camera, so seen from
--              the front they close the head; seen from the side they taper the body into a nose).
--              "intermediate" adds a small, uneven cluster of 2 WaterDropRound locked inside the nose.
--   foam/drops emitters on the head (foam irregular masses; drops shed with gravity)
--   crest      (C) a Beam standing on the current behind the head
--   impact     WaterSplash on the first surface or the target; nothing when it simply runs out
-- Current.play(params) -> seconds until everything it made is gone; everything lives in params.scope.
local RunService = game:GetService("RunService")

local Particles = require(script.Parent.Parent.Particles)
local Common = require(script.Parent.WaterCommon)
local Splash = require(script.Parent.WaterSplash)

local ns, range = Particles.ns, Particles.range

local TAU = 2 * math.pi
local SWAY_RATE = 1.6 -- lateral waves per second
local HEAVE_RATE = 1.1
local EASE = 1.3 -- the mass leaves heavy and arrives fast (path parameter = time^EASE)
local FLOOR_PROBE = 40 -- studs looked down for a floor under an impact
local HISTORY = 0.6 -- share of lag behind the head where the crest ends
local TARGET_MARGIN = 0.5 -- studs added to half the width when the head reaches the target
local TARGET_SURFACE = 0.8 -- studs in front of the target's centre where the water lands on it
local DROP_FILL = 0.5 -- share of the WaterDropRound frame the drawn drop fills (manifest: 128 px image)
-- Where the 2 cluster drops sit inside the nose (share of width; +z = behind the head): off-centre, so the
-- pair never reads as one round ball.
local CLUSTER_AT = { Vector3.new(0.12, 0.06, 0.12), Vector3.new(-0.1, -0.07, 0.3) }
local HEAD_MODES = { off = true, reduced = true, intermediate = true }

local Current = {}

-- Texture id of one key (WaterCommon.ready has already checked it is published).
local function textureOf(key: string): string
	return Common.ids({ key })[1]
end

local function basis(forward: Vector3): (Vector3, Vector3)
	local side = forward:Cross(Vector3.yAxis)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	return side, side:Cross(forward).Unit
end

-- params: parent, scope, preset (merged), tier, rng, origin (Vector3), aim (Vector3: where it is thrown),
--         target (BasePart?: reaching it = "Hit"), ignore ({ Instance } left out of the raycasts)
function Current.play(params: { [string]: any }): number
	local scope, preset, tier, rng = params.scope, params.preset, params.tier, params.rng
	local W = preset.width
	local origin: Vector3 = params.origin
	local aim: Vector3 = params.aim
	local chord = aim - origin
	local L = math.max(chord.Magnitude, 1)
	local forward = chord.Unit
	local side0, up0 = basis(forward)
	local control = origin + chord * 0.5 + up0 * preset.arc * 2 + side0 * preset.curve * preset.arc * 2
	local travelTime = L / preset.speed
	local brightness = Common.brightness()
	local fps = preset.fps

	local raycast = RaycastParams.new()
	raycast.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = { params.parent }
	for _, item in params.ignore or {} do
		if typeof(item) == "Instance" then
			table.insert(ignored, item)
		end
	end
	raycast.FilterDescendantsInstances = ignored

	local function pathAt(s: number): Vector3
		local a = 1 - s
		return origin * (a * a) + control * (2 * a * s) + aim * (s * s)
	end

	-- 1. formation: an arc winding up at the origin
	local formation = preset.formation
	if formation > 0 and Common.ready("curl", Common.TEXTURES.curl) then
		local hand = scope:add(Common.holder(params.parent, CFrame.lookAt(origin, origin + forward), "WaterFormation"))
		local a0 = Particles.attachment(hand)
		local a1 = Particles.attachment(hand)
		local beam = Common.beam(a0, a1, {
			Texture = (textureOf("WaterCurl")),
			TextureMode = Enum.TextureMode.Wrap,
			TextureLength = W * 1.2,
			TextureSpeed = 1.6,
			Segments = 12,
			Width0 = 0,
			Width1 = 0,
			Color = ColorSequence.new(preset.color),
			Transparency = ns(preset.transparency),
		})
		local elapsed = 0
		local connection
		connection = scope:add(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			local grow = math.min(elapsed / formation, 1)
			local radius = W * (0.25 + 0.35 * grow)
			local turn = elapsed * TAU * 1.5
			a0.CFrame = CFrame.new(math.cos(turn) * radius, math.sin(turn) * radius, 0) * CFrame.Angles(0, 0, turn + math.pi / 2)
			a1.CFrame = CFrame.new(math.cos(turn + 2.4) * radius, math.sin(turn + 2.4) * radius, 0) * CFrame.Angles(0, 0, turn + 2.4 + math.pi / 2)
			beam.CurveSize0 = radius * 1.1
			beam.CurveSize1 = -radius * 1.1
			beam.Width0 = W * 0.45 * grow
			beam.Width1 = W * 0.2 * grow
			if elapsed >= formation then
				connection:Disconnect()
				hand:Destroy()
			end
		end))
	end

	-- 2. the head and everything it carries
	local head = scope:add(Common.holder(params.parent, CFrame.lookAt(origin, origin + forward), "WaterHead"))
	local bodyL = Particles.attachment(head)
	local bodyR = Particles.attachment(head)
	local body: Trail? = nil
	local flowIds: { string }? = nil
	if Common.ready("flow", Common.TEXTURES.flow) then
		flowIds = Common.ids(Common.TEXTURES.flow)
		body = Particles.trail(bodyL, bodyR, {
			Lifetime = preset.lag,
			TextureMode = Enum.TextureMode.Stretch,
			MinLength = 0.05,
			WidthScale = ns({ { 0, 1 }, { 1, preset.taper } }),
			Color = ColorSequence.new(preset.color),
			Transparency = ns(preset.transparency),
			Brightness = brightness,
			Enabled = false,
		})
		;(body :: Trail).Texture = (flowIds :: { string })[1]
	end

	local filmA, filmB, film = nil, nil, nil
	if tier.film and Common.ready("film", Common.TEXTURES.film) then
		filmA = Particles.attachment(head)
		filmB = Particles.attachment(head)
		film = Particles.trail(filmA, filmB, {
			texture = "WaterFilm",
			Lifetime = preset.lag * preset.film.lag,
			TextureMode = Enum.TextureMode.Stretch,
			MinLength = 0.05,
			WidthScale = ns({ { 0, 1 }, { 1, 0.4 } }),
			Color = ColorSequence.new(preset.color),
			Transparency = ns(preset.film.transparency),
			Brightness = brightness,
			Enabled = false,
		})
	end

	local lip: Beam? = nil
	local lipL = Particles.attachment(head)
	local lipR = Particles.attachment(head)
	if tier.lip and Common.ready("curl", Common.TEXTURES.curl) then
		lip = Common.beam(lipL, lipR, {
			Texture = (textureOf("WaterCurl")),
			TextureMode = Enum.TextureMode.Wrap,
			TextureLength = W * preset.lip.length * 2,
			TextureSpeed = 2.2,
			Segments = 10,
			Width0 = W * preset.lip.width * 0.6,
			Width1 = W * preset.lip.width,
			Color = ColorSequence.new(preset.color),
			Transparency = ns(preset.transparency),
			Enabled = false,
		})
	end

	local crest: Beam? = nil
	local crestTail: Attachment? = nil
	local crestHead = Particles.attachment(head)
	if preset.crest and Common.ready("crest", Common.TEXTURES.crest) then
		crestTail = Particles.attachment(head)
		crest = Common.beam(crestHead, crestTail :: Attachment, {
			Texture = (textureOf("WaterCrest")),
			TextureMode = Enum.TextureMode.Stretch,
			Segments = 10,
			FaceCamera = false,
			Width0 = W * preset.crestHeight,
			Width1 = W * preset.crestHeight * 0.4,
			Color = ColorSequence.new(preset.color),
			Transparency = ns(preset.transparency),
			Enabled = false,
		})
	end

	local emitters: { ParticleEmitter } = {}
	-- front of the mass (every tier: it is the body itself, a few Beams and particles)
	local headPreset = preset.head or {}
	local mode = if HEAD_MODES[headPreset.mode] then headPreset.mode else "off"
	local nose = headPreset.nose
	local noseTip: Attachment? = nil
	local noseRims: { Attachment } = {}
	local noseBeams: { Beam } = {}
	if mode ~= "off" and nose and Common.ready("curl", Common.TEXTURES.curl) then
		noseTip = Particles.attachment(head, Vector3.new(0, 0, -W * nose.ahead))
		for index = 1, nose.ribbons do
			local rim = Particles.attachment(head, Vector3.new(0, 0, W * nose.length))
			noseRims[index] = rim
			noseBeams[index] = Common.beam(noseTip :: Attachment, rim, {
				Name = "WaterNose",
				Texture = (textureOf("WaterCurl")),
				TextureMode = Enum.TextureMode.Wrap,
				TextureLength = W * 0.8,
				TextureSpeed = nose.speed, -- the water runs from the tip back into the body
				Segments = 4,
				Width0 = W * nose.width0,
				Width1 = W * nose.width1,
				Color = ColorSequence.new(preset.color),
				Transparency = ns(preset.transparency),
				Enabled = false,
			})
		end
	end
	local cluster = headPreset.cluster
	if mode == "intermediate" and cluster and Common.ready("head", { "WaterDropRound" }) then
		for index, share in cluster.sizes do
			local at = CLUSTER_AT[index] or Vector3.zero
			local size = W * share / DROP_FILL
			local drop = Particles.emitter(Particles.attachment(head, at * W), {
				texture = "WaterDropRound",
				Name = "WaterFront",
				LockedToPart = true,
				Speed = range(0, 0.4),
				SpreadAngle = Vector2.new(180, 180),
				Lifetime = range(cluster.life[1], cluster.life[2]),
				Size = ns({ { 0, size * 0.8 }, { 0.5, size }, { 1, size * 0.85 } }),
				Transparency = ns({ { 0, 1 }, { 0.25, preset.transparency + 0.05 }, { 0.75, preset.transparency + 0.15 }, { 1, 1 } }),
				Rotation = range(-45, 45),
				RotSpeed = range(-60, 60),
				Brightness = brightness,
				Enabled = false,
			}) :: ParticleEmitter
			drop.Rate = cluster.rate -- not thinned by the quality tier: two small drops are the body's front
			table.insert(emitters, drop)
		end
	end
	if tier.foam and Common.ready("foam", Common.TEXTURES.foam) then
		table.insert(emitters, Particles.emitter(head, {
			texture = "WaterFoam",
			Rate = preset.foam.rate,
			Speed = range(1, 3),
			SpreadAngle = Vector2.new(70, 70),
			Lifetime = range(0.18, 0.32),
			Size = ns({ { 0, W * preset.foam.size }, { 1, W * preset.foam.size * 0.5 } }),
			Transparency = ns({ { 0, 0 }, { 0.7, 0.1 }, { 1, 1 } }),
			Rotation = range(0, 360),
			Brightness = brightness,
			Enabled = false,
		}) :: ParticleEmitter)
	end
	if preset.drops.shed > 0 and Common.ready("drops", Common.TEXTURES.drops) then
		local s = preset.drops.size
		for _, spec in {
			{ texture = "WaterDropMoving", Orientation = Enum.ParticleOrientation.VelocityParallel, Size = ns({ { 0, s[2] * 1.6 }, { 1, s[1] } }) },
			{ texture = "WaterDropRound", Size = ns({ { 0, s[1] }, { 1, s[1] * 0.6 } }) },
		} do
			spec.Rate = preset.drops.shed / 2
			spec.Speed = range(1.5, 4)
			spec.SpreadAngle = Vector2.new(90, 90)
			spec.Acceleration = Vector3.new(0, -preset.gravity, 0)
			spec.Lifetime = range(0.4, 0.7)
			spec.Brightness = brightness
			spec.Enabled = false
			table.insert(emitters, Particles.emitter(head, spec) :: ParticleEmitter)
		end
	end

	local function setEmitting(on: boolean)
		for _, emitter in emitters do
			emitter.Enabled = on
		end
		for _, item in { body, film, lip, crest } do
			if item then
				(item :: any).Enabled = on
			end
		end
		for _, beam in noseBeams do
			beam.Enabled = on
		end
	end

	-- 3. flight: path, wave, breathing, redraws, the raycast and the impact
	local history: { { t: number, p: Vector3 } } = {}
	local function land(position: Vector3, normal: Vector3, incoming: Vector3, outcome: string)
		head.CFrame = CFrame.new(position)
		for _, emitter in emitters do
			emitter.Enabled = false
		end
		for _, item in { lip, crest } do
			if item then
				(item :: any).Enabled = false
			end
		end
		for _, beam in noseBeams do
			beam.Enabled = false
		end
		if film then
			film.Enabled = false
		end
		if outcome == "Expired" then
			return
		end
		local floor = workspace:Raycast(position + Vector3.yAxis * 0.5, Vector3.new(0, -FLOOR_PROBE, 0), raycast)
		Splash.play({
			parent = params.parent,
			scope = scope,
			position = position,
			normal = normal,
			incoming = incoming,
			floorY = if floor then floor.Position.Y else nil,
			preset = preset,
			tier = tier,
			rng = rng,
			outcome = outcome,
		})
	end

	local elapsed = 0
	local landed = false
	local connection
	connection = scope:add(RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		local t = elapsed - formation
		if body and flowIds then
			body.Texture = flowIds[math.floor(elapsed * fps) % #flowIds + 1]
		end
		if t < 0 then
			return
		end
		if landed then
			if t > travelTime + preset.lag + 0.2 then
				connection:Disconnect()
			end
			return
		end
		setEmitting(true)
		local s = math.min(t / travelTime, 1) ^ EASE
		local base = pathAt(s)
		local ahead = pathAt(math.min(s + 0.02, 1)) - pathAt(math.max(s - 0.02, 0))
		local dir = if ahead.Magnitude > 1e-4 then ahead.Unit else forward
		local side, up = basis(dir)
		local calm = 1 - s * s * 0.6 -- the wave settles as the head arrives
		local offset = side * preset.sway * W * math.sin(TAU * SWAY_RATE * t) * calm + up * preset.heave * W * math.sin(TAU * HEAVE_RATE * t + 0.7) * calm
		local position = base + offset
		local previous = head.Position
		head.CFrame = CFrame.fromMatrix(position, side, up, -dir)

		local breath = 1 + preset.breathe * math.sin(TAU * preset.breatheRate * t)
		local half = W * breath / 2
		bodyL.Position = Vector3.new(-half, 0, 0)
		bodyR.Position = Vector3.new(half, 0, 0)
		if filmA and filmB then
			local turn = TAU * preset.film.turnsPerSecond * t
			local centre = Vector3.new(math.cos(turn), math.sin(turn), 0) * W * preset.film.radius
			local w = W * preset.film.width / 2
			filmA.Position = centre + Vector3.new(-w, 0, 0)
			filmB.Position = centre + Vector3.new(w, 0, 0)
		end
		-- lip: both ends at the head's sides, curving forward and up: half an arc over the front
		local lipAxis = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0.55, -0.83), Vector3.xAxis)
		lipL.CFrame = CFrame.new(-half * 0.9, W * 0.1, -W * 0.15) * lipAxis
		lipR.CFrame = CFrame.new(half * 0.9, W * 0.1, -W * 0.15) * lipAxis
		if lip then
			lip.CurveSize0 = W * preset.lip.height
			lip.CurveSize1 = -W * preset.lip.height
		end
		-- nose: ribbons from the tip to a ring inside the body, turning with the flow; the ring breathes with
		-- the head and is flatter than round on a wide current (nose.flat)
		if noseTip and nose then
			noseTip.Position = Vector3.new(0, 0, -W * nose.ahead)
			local radius = half * nose.rim
			local spin = TAU * nose.spin * t
			for index, rim in noseRims do
				local angle = spin + (index - 1) * TAU / #noseRims
				rim.Position = Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius * nose.flat, W * nose.length)
			end
			for _, beam in noseBeams do
				beam.Width1 = W * nose.width1 * breath
			end
		end
		if crest and crestTail then
			table.insert(history, { t = t, p = position })
			while #history > 2 and history[2].t < t - preset.lag * HISTORY do
				table.remove(history, 1)
			end
			crestHead.Position = Vector3.new(0, W * 0.35, 0)
			crestTail.WorldPosition = history[1].p + Vector3.yAxis * W * 0.25
		end

		-- the first thing the water meets: a surface, then the target, then the end of the path
		local step = position - previous
		local hit = if step.Magnitude > 1e-3 then workspace:Raycast(previous, step, raycast) else nil
		local target: BasePart? = params.target
		if hit then
			landed = true
			land(hit.Position, hit.Normal, dir * preset.speed, "Surface")
		elseif target and target.Parent and (target.Position - position).Magnitude <= half + TARGET_MARGIN + target.Size.Magnitude / 4 then
			landed = true
			land(target.Position - dir * TARGET_SURFACE, -dir, dir * preset.speed, "Hit")
		elseif s >= 1 then
			landed = true
			land(position, -dir, dir * preset.speed, if target then "Hit" else "Expired")
		end
	end))

	-- Longest path: formation + flight + whichever is longer, the body draining or the splash.
	return formation + travelTime + math.max(preset.lag, Splash.estimate(preset)) + 0.3
end

return Current
