--!strict
-- LightningStudy: the experimental discharge of the Lightning study (a visual branch of Fire) in
-- the VFX Lab. ART STUDY, NOT A SKILL: no ability, damage, range, cooldown or rarity; the game never
-- plays it (no CombatFx asks for it). It is here so the approved iteration 2 can be judged in Roblox:
-- joints between Beams, texture tiling, the gameplay camera, distances and angles, draw order,
-- interruption and cleanup, the cost of the per-frame update and many discharges at once.
-- Procedure and what to look at: docs/art-production/lightning/LAB_TEST.md.
--
-- ctx (VFX Lab): parent, timeScale, only, origin (caster root), direction (unit), anchor (point it
--   lands on), model (the target: the bolt lands on its surface), caster (Player whose hand
--   charges; optional), ignore.
-- Study fields (from a variant, or for every play through configure):
--   intensity "A" | "B" | "C"   (Settings.INTENSITY; owner: B to start, A small/secondary, C intense)
--   exposure  "on1" | "on2" | "on3"   (Settings.EXPOSURE; owner: on2 to start)
--   palette   "cyan" | "amber" | "violet"   (the core is always white)
--   quality   "Low" | "Medium" | "High"   (default: the device's, Vfx/Quality)
--   seed      number: the same drawings on every play (compare like with like)
-- Components (ctx.only): Preparation, Channel, Secondaries, SmallArcs, Impact, Surface, Floor,
--   Residual, Light, Sparks.
--
-- Everything lives under one holder Part (Pool): Beams and Attachments are created once per play
-- and moved every drawing (24 per second); the holder is destroyed at the last frame or on stop().
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Log = require(Shared:WaitForChild("Log"))
local VfxAssets = require(Shared:WaitForChild("Config"):WaitForChild("VfxAssets"))
local Library = require(script.Parent.Parent.Library)
local Quality = require(script.Parent.Parent.Quality)
local Settings = require(script.Settings)
local Bolt = require(script.Bolt)
local Pool = require(script.Pool)

local MODULE = "LightningStudy"
local FPS = Settings.FPS
local F = Settings.FRAMES
local LIGHT = Settings.LIGHT
local WHITE = Color3.new(1, 1, 1)

local DEFAULTS = { intensity = "B", exposure = "on2", palette = "cyan" }
local defaults: { [string]: any } = table.clone(DEFAULTS)
local warnedNotReady = false

-- Cost of the plays running together (one LIGHTNING_STUDY_COST line when the last one ends).
local batch = { active = 0, plays = 0, updates = 0, total = 0, max = 0, peak = 0, created = 0 }

local function publishedAssets(): { string }
	local list = {}
	for _, key in Settings.TEXTURES do
		local id = VfxAssets.Textures[key]
		if type(id) == "string" and id ~= "" then
			table.insert(list, id)
		end
	end
	return list
end

local def = {
	id = "LightningStudy",
	name = "Lightning study (experimental, not a skill)",
	version = "v1",
	element = "Fire",
	phases = {
		{ name = "Charge", at = 0 },
		{ name = "Pulse 1", at = F.prep / FPS },
		{ name = "Pulses 2-3", at = 13 / FPS },
		{ name = "Break-up", at = 18 / FPS },
		{ name = "Residual", at = F.residual.from / FPS },
		{ name = "End", at = F.finish / FPS },
	},
	duration = F.finish / FPS + Settings.DURATION_MARGIN,
	components = { "Preparation", "Channel", "Secondaries", "SmallArcs", "Impact", "Surface", "Floor", "Residual", "Light", "Sparks" },
	assets = publishedAssets(),
	variants = {
		A = { label = "A fine (small, precise, secondary)", intensity = "A" },
		B = { label = "B medium (start of a common skill)", intensity = "B" },
		C = { label = "C intense (the owner's favourite)", intensity = "C" },
		["B-on1"] = { label = "B, exposure on 1s", intensity = "B", exposure = "on1" },
		["B-on3"] = { label = "B, exposure on 3s", intensity = "B", exposure = "on3" },
		["C-amber"] = { label = "C, amber palette", intensity = "C", palette = "amber" },
		["C-violet"] = { label = "C, violet palette", intensity = "C", palette = "violet" },
		["B-low"] = { label = "B, Low quality (what a weak device draws)", intensity = "B", quality = "Low" },
		["C-low"] = { label = "C, Low quality", intensity = "C", quality = "Low" },
	},
	supportsTimeScale = true,
}

-- What frame `frame` shows, for an exposure (pure; the tests read it too).
function def.schedule(frame: number, exposure: any): { [string]: any }
	local s: { [string]: any } = { lightHand = 0, lightTarget = 0, glowTarget = 0, glowHand = 0, kick = 1 }
	if frame < F.prep then
		local drawing = math.min(Settings.CRACKLE_DRAWINGS - 1, (frame * Settings.CRACKLE_DRAWINGS) // F.prep)
		local beat = if frame >= F.prepOnOnes then frame else frame // 2
		local progress = frame / (F.prep - 1)
		s.crackle = drawing + (beat % 2) * Settings.CRACKLE_DRAWINGS
		s.beat = beat
		s.knot = frame >= F.knotFrom
		s.prepArcs = frame >= F.prepArcsFrom
		s.chargeScale = Settings.CHARGE_SCALE[1] + (Settings.CHARGE_SCALE[2] - Settings.CHARGE_SCALE[1]) * progress
		s.lightHand = (LIGHT.prepBase + LIGHT.prepGain * frame) * (if frame % 3 == 0 then LIGHT.prepFlicker else 1)
		s.glowHand = LIGHT.handGlow[1] + (LIGHT.handGlow[2] - LIGHT.handGlow[1]) * progress
	end
	local start = F.prep
	local t = start
	for k = 0, 2 do
		if frame >= t and frame < t + exposure.hold then
			s.pulse = k
			s.lightHand = LIGHT.pulseHand
			s.lightTarget = LIGHT.pulseTarget[k + 1]
			s.glowTarget = LIGHT.pulseGlow
			if frame == t then
				s.kick = Settings.IMPACT_KICK[k + 1]
				s.sparks = if k == 0 then 1 elseif k == 2 then 0.5 else nil
			end
		end
		t += exposure.hold + (if k < 2 then exposure.gap else 0)
	end
	local breakupStart = t
	if s.pulse == nil and frame >= start and frame < breakupStart then -- a gap: nothing joins hand and target
		s.gap = true
		s.lightHand, s.lightTarget, s.glowTarget = LIGHT.gap.hand, LIGHT.gap.target, LIGHT.gap.glow
	end
	if frame >= breakupStart and frame < breakupStart + exposure.breakup then
		s.pulse = 2
		s.breakup = 1 - (frame - breakupStart + 1) / (exposure.breakup + 1)
		s.lightTarget = LIGHT.breakTarget * s.breakup
		s.glowTarget = LIGHT.breakGlow * s.breakup
	end
	local cells = Settings.SHARDS_CELLS
	if frame >= start and frame < start + #cells then
		s.impact = cells[frame - start + 1]
	end
	local key = if frame <= breakupStart + F.onTwosAfterBreakup then frame else (frame // 2) * 2
	if frame >= start + 1 and frame <= F.surfaceUntil then
		s.surface = key
	end
	if frame >= start + F.floorFrom and frame <= F.floorUntil then
		s.floor = key
	end
	if frame >= F.residual.from and frame <= F.residual.to and frame % F.residual.every < F.residual.lit then
		s.residual = frame // F.residual.every
		s.lightTarget = math.max(s.lightTarget, LIGHT.residual)
	end
	s.done = frame >= F.finish
	return s
end

-- Changes the study fields every play uses when its ctx / variant does not set them.
-- configure({ intensity = "C", exposure = "on3", palette = "amber", quality = "Low", seed = 7 })
-- quality = "Auto" and seed = 0 go back to the device's quality and to a new drawing per play.
-- Returns (true, current) or (false, reason) for an unknown value.
function def.configure(options: { [string]: any }): (boolean, any)
	local tables = { intensity = Settings.INTENSITY, exposure = Settings.EXPOSURE, palette = Settings.PALETTE, quality = Settings.QUALITY }
	for field, value in options do
		if field == "seed" then
			if type(value) ~= "number" then
				return false, "seed must be a number"
			end
			defaults.seed = if value == 0 then nil else math.floor(value)
		elseif field == "quality" and value == "Auto" then
			defaults.quality = nil
		elseif tables[field] then
			if tables[field][value] == nil then
				return false, `unknown {field} {tostring(value)}`
			end
			defaults[field] = value
		else
			return false, `unknown field {tostring(field)}`
		end
	end
	return true, table.clone(defaults)
end

function def.reset()
	defaults = table.clone(DEFAULTS)
end

local function rngFor(seed: number, salt: number, key: number): Random
	return Random.new(seed * 7919 + salt * 104729 + key)
end

local function report(stats: any, pool: any, tier: string, intensity: string, exposure: string)
	batch.active -= 1
	batch.plays += 1
	batch.updates += stats.updates
	batch.total += stats.total
	batch.max = math.max(batch.max, stats.max)
	batch.peak = math.max(batch.peak, pool.peak)
	batch.created += pool.created
	if batch.active > 0 then
		return
	end
	if Settings.REPORT_COST then
		Log.info("LIGHTNING_STUDY_COST", MODULE, {
			plays = batch.plays,
			updates = batch.updates,
			avgMs = string.format("%.3f", if batch.updates > 0 then batch.total / batch.updates else 0),
			maxMs = string.format("%.3f", batch.max),
			peakBeamsPerDischarge = batch.peak,
			beamsCreated = batch.created,
			quality = tier,
			intensity = intensity,
			exposure = exposure,
		})
	end
	batch.plays, batch.updates, batch.total, batch.max, batch.peak, batch.created = 0, 0, 0, 0, 0, 0
end

local function handOf(ctx: any): BasePart?
	local caster = ctx.caster
	if typeof(caster) ~= "Instance" or not caster:IsA("Player") then
		return nil
	end
	local character = caster.Character
	if not character then
		return nil
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if hand and hand:IsA("BasePart") then hand else nil
end

local function raycast(from: Vector3, to: Vector3, include: Instance?, exclude: { Instance }): RaycastResult?
	local offset = to - from
	if offset.Magnitude < 1e-3 then
		return nil
	end
	local params = RaycastParams.new()
	if include then
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { include }
	else
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = exclude
	end
	return workspace:Raycast(from, offset, params)
end

function def.play(ctx: any)
	local intensityName = ctx.intensity or defaults.intensity
	local exposureName = ctx.exposure or defaults.exposure
	local settings = Settings.INTENSITY[intensityName] or Settings.INTENSITY[DEFAULTS.intensity]
	local exposure = Settings.EXPOSURE[exposureName] or Settings.EXPOSURE[DEFAULTS.exposure]
	local palette = Settings.PALETTE[ctx.palette or defaults.palette] or Settings.PALETTE[DEFAULTS.palette]
	local tier = ctx.quality or defaults.quality or Quality.tier()
	local caps = Settings.QUALITY[tier] or Settings.QUALITY.Medium
	local seed = ctx.seed or defaults.seed or Random.new():NextInteger(1, 999999)
	local timeScale = ctx.timeScale or 1
	local function on(component: string): boolean
		return ctx.only == nil or ctx.only[component] == true
	end

	local missing = Library.missing(Settings.TEXTURES)
	if #missing > 0 and not warnedNotReady then
		warnedNotReady = true
		Log.warn("VFX_LOOK_NOT_READY", MODULE, {
			missing = table.concat(missing, ", "),
			drawn = "Beams as flat silhouettes, flipbooks/glow/sparks not drawn: not ready for an art review",
		})
	end
	local texture: { [string]: string } = {}
	for _, key in Settings.TEXTURES do
		local id = VfxAssets.Textures[key]
		texture[key] = if type(id) == "string" then id else ""
	end

	-- Ends: the hand (the caster's, or in front of the origin) and where the bolt lands.
	local direction = Bolt.unit(if typeof(ctx.direction) == "Vector3" then ctx.direction else Vector3.zAxis)
	if direction.Magnitude < 0.5 then
		direction = Vector3.zAxis
	end
	local origin: Vector3 = if typeof(ctx.origin) == "Vector3" then ctx.origin else Vector3.zero
	local handPart = handOf(ctx)
	local flat = Bolt.unit(Vector3.new(direction.X, 0, direction.Z))
	local function handPosition(): Vector3
		if handPart and handPart.Parent then
			return if handPart.Name == "Right Arm" then (handPart.CFrame * CFrame.new(0, -handPart.Size.Y / 2, 0)).Position else handPart.Position
		end
		return origin + flat * Settings.HAND_FORWARD + Vector3.yAxis * Settings.HAND_UP
	end
	local hand0 = handPosition()
	local aim: Vector3 = if typeof(ctx.anchor) == "Vector3" then ctx.anchor else hand0 + direction * Settings.MISS_DISTANCE
	local exclude: { Instance } = { ctx.parent }
	for _, item in ctx.ignore or {} do
		table.insert(exclude, item)
	end
	local hitModel = if typeof(ctx.model) == "Instance" then ctx.model else nil
	local beyond = aim + Bolt.unit(aim - hand0) * 2
	local hit = raycast(hand0, beyond, hitModel, exclude)
	local surfacePoint = if hit then hit.Position else aim
	local normal = if hit then hit.Normal else -Bolt.unit(aim - hand0)
	local landing = surfacePoint + normal * Settings.IMPACT_OFFSET
	if not Quality.visible(hand0) and not Quality.visible(landing) then
		return function() end, 0
	end
	local floorExclude = table.clone(exclude)
	if hitModel then
		table.insert(floorExclude, hitModel)
	end
	local floorHit = raycast(surfacePoint, surfacePoint - Vector3.yAxis * Settings.FLOOR_REACH, nil, floorExclude)
	local floorPoint = floorHit and floorHit.Position

	-- Instances (created once, reused every drawing).
	local pool = Pool.new(ctx.parent, hand0)
	local handAttachment = pool:attachment("Hand", hand0)
	local targetAttachment = pool:attachment("Target", landing, normal)
	local crackle = Pool.flipbook(pool, "Charge", handAttachment, Settings.CRACKLE_SIZE, texture.LightningStudyCrackle, texture.LightningStudyCrackleCore, palette.rim)
	local shards = Pool.flipbook(pool, "Impact", targetAttachment, Settings.SHARDS_SIZE * settings.impact, texture.LightningStudyShards, texture.LightningStudyShardsCore, palette.rim)
	local handGlow = Pool.glow(pool, "HandGlow", handAttachment, Settings.GLOW_SIZE * 0.5, texture.LightningStudyGlow, palette.light)
	local targetGlow = Pool.glow(pool, "TargetGlow", targetAttachment, Settings.GLOW_SIZE * settings.impact, texture.LightningStudyGlow, palette.light)
	local handLight, targetLight
	if caps.lights and on("Light") then
		handLight = Instance.new("PointLight")
		handLight.Name = "HandLight"
		handLight.Color = palette.light
		handLight.Range = Settings.HAND_LIGHT_RANGE
		handLight.Brightness = 0
		handLight.Shadows = false
		handLight.Parent = handAttachment
		targetLight = Instance.new("PointLight")
		targetLight.Name = "TargetLight"
		targetLight.Color = palette.light
		targetLight.Range = Settings.TARGET_LIGHT_RANGE
		targetLight.Brightness = 0
		targetLight.Shadows = false
		targetLight.Parent = targetAttachment
	end
	local sparks: ParticleEmitter? = nil
	if caps.sparks > 0 and on("Sparks") and texture.LightningStudySpark ~= "" then
		local spark = Settings.SPARK
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Sparks"
		emitter.Texture = texture.LightningStudySpark
		emitter.Enabled = false
		emitter.Rate = 0
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
		emitter.EmissionDirection = Enum.NormalId.Front -- the attachment looks along the surface normal
		emitter.Speed = NumberRange.new(spark.speed[1], spark.speed[2])
		emitter.Lifetime = NumberRange.new(spark.lifetime[1], spark.lifetime[2])
		emitter.SpreadAngle = Vector2.new(spark.spread, spark.spread)
		emitter.Drag = spark.drag
		emitter.Size = NumberSequence.new(spark.size, 0)
		emitter.Color = ColorSequence.new(WHITE, palette.rim)
		emitter.LightEmission = 1
		emitter.LightInfluence = 0
		emitter.TimeScale = math.min(timeScale, 1) -- slow motion slows the sparks; faster than 1 is not possible
		emitter.Parent = targetAttachment
		sparks = emitter
	end

	-- Drawing.
	local band, core = texture.LightningStudyBand, texture.LightningStudyCore
	local function coreHalf(level: number, half: number): number
		if level == 2 then
			return half * Settings.CORE_SMALL
		elseif level == 3 then
			return half * Settings.CORE_CRAWL
		end
		return if half >= settings.half * Settings.CORE_FROM then half * settings.core * Settings.CORE_TEXTURE_FIT else 0
	end
	local function drawPiece(piece: Bolt.Piece, widthScale: number, keep: Random?, keepShare: number?)
		local points, halves = piece.points, piece.halves
		local n = #points
		local z = Settings.LEVEL_Z[piece.level] or 0
		for k = 1, n - 1 do
			if keep == nil or keep:NextNumber() < (keepShare or 1) then
				local a, b = points[k], points[k + 1]
				local length = (b - a).Magnitude
				local w0, w1 = 2 * halves[k] * widthScale, 2 * halves[k + 1] * widthScale
				if length > 1e-4 and w0 + w1 > Settings.MIN_WIDTH then
					local along = (b - a) / length
					-- each Beam reaches past an inner vertex: the outer side of a turn is closed
					local a2 = if k > 1 then a - along * (w0 * Settings.JOINT_OVERLAP) else a
					local b2 = if k + 1 < n then b + along * (w1 * Settings.JOINT_OVERLAP) else b
					pool:beam(band, a2, b2, w0, w1, palette.rim, Settings.BAND_TEXTURE_LENGTH, z)
					local c0, c1 = coreHalf(piece.level, halves[k]), coreHalf(piece.level, halves[k + 1])
					if c0 + c1 > 0 then
						pool:beam(core, a2, b2, 2 * c0 * widthScale, 2 * c1 * widthScale, WHITE, Settings.CORE_TEXTURE_LENGTH, z + Settings.CORE_Z_OFFSET)
					end
				end
			end
		end
	end

	local drawings: { [number]: { Bolt.Piece } } = {}
	local cached: { [string]: { key: number, pieces: { Bolt.Piece } } } = {}
	local function held(layer: string, key: number, make: () -> { Bolt.Piece }): { Bolt.Piece }
		local entry = cached[layer]
		if not entry or entry.key ~= key then
			entry = { key = key, pieces = make() }
			cached[layer] = entry
		end
		return entry.pieces
	end

	local function step(frame: number)
		local s = def.schedule(frame, exposure)
		local handNow = handPosition()
		local toTarget = Bolt.unit(landing - handNow)
		local focus = handNow + toTarget * Settings.FOCUS_DISTANCE
		handAttachment.Position = focus - pool.origin
		pool:begin()

		-- Preparation: interrupted fragments tightening, arcs jumping around the hand, a knot.
		if on("Preparation") then
			Pool.showCell(crackle, s.crackle, s.chargeScale)
			Pool.showGlow(handGlow, s.glowHand, s.chargeScale)
			if s.prepArcs then
				for _, piece in held("prep", s.beat, function()
					return Bolt.prepArcs(focus, Settings.PREP_RADIUS * s.chargeScale, rngFor(seed, 1, s.beat), caps.prepArcs)
				end) do
					drawPiece(piece, 1)
				end
			end
			if s.knot then
				local size = Settings.KNOT_SIZE
				drawPiece({ points = { focus - toTarget * (size * 0.6), focus, focus + toTarget * size }, halves = { 0, size / 2, 0 }, level = 1 }, 1)
			end
		end

		-- The discharge: three drawings separated by empty frames, then the last one splits.
		if s.pulse then
			local pieces = drawings[s.pulse]
			if not pieces then
				local length = (landing - handNow).Magnitude
				local reach = math.min(Settings.MAX_OFFSET, length * Settings.OFFSET_SHARE)
				pieces = Bolt.discharge(handNow, landing, settings, rngFor(seed, 2, s.pulse), caps, reach)
				drawings[s.pulse] = pieces
			end
			local widthScale = 1
			local keep: Random? = nil
			local keepShare = 1
			if s.breakup then
				widthScale = Settings.BREAKUP.widthMin + (1 - Settings.BREAKUP.widthMin) * s.breakup
				keep = rngFor(seed, 3, frame)
				keepShare = Settings.BREAKUP.keepMin + (1 - Settings.BREAKUP.keepMin) * s.breakup
			end
			for _, piece in pieces do
				if (piece.level == 0 and on("Channel")) or (piece.level == 1 and on("Secondaries")) then
					drawPiece(piece, widthScale, keep, keepShare)
				end
			end
			if not s.breakup and on("SmallArcs") and caps.smallShare > 0 then
				-- redrawn every frame (half of them detached from the channel)
				for _, piece in Bolt.smallArcs(pieces[1].points, settings, rngFor(seed, 4, frame), caps.smallShare) do
					drawPiece(piece, 1)
				end
			end
		end

		-- Impact: wedges that expand on 1s and break into shards, kicking on every pulse.
		if on("Impact") then
			Pool.showCell(shards, s.impact, s.kick)
			Pool.showGlow(targetGlow, s.glowTarget)
		end
		if s.surface and on("Surface") then
			for _, piece in held("surface", s.surface, function()
				local rng = rngFor(seed, 5, s.surface)
				local list = {}
				for _ = 1, math.min(settings.crawl, caps.crawl) do
					local length = rng:NextNumber(Settings.SURFACE.length[1], Settings.SURFACE.length[2])
					table.insert(list, Bolt.crawl(surfacePoint, normal, rng, length, 2 * settings.half * Settings.SURFACE.width))
				end
				return list
			end) do
				drawPiece(piece, 1)
			end
		end
		if s.floor and floorPoint and on("Floor") then
			for _, piece in held("floor", s.floor, function()
				local rng = rngFor(seed, 6, s.floor)
				local list = {}
				for _ = 1, math.min(settings.floor, caps.floor) do
					local length = rng:NextNumber(Settings.FLOOR.length[1], Settings.FLOOR.length[2])
					table.insert(list, Bolt.crawl(floorPoint, Vector3.yAxis, rng, length, 2 * settings.half * Settings.FLOOR.width, Settings.FLOOR.lift))
				end
				return list
			end) do
				drawPiece(piece, 1)
			end
		end

		-- Dissipation: short arcs blinking at the target, one at the hand.
		if s.residual and on("Residual") then
			for _, piece in held("residual", s.residual, function()
				local rng = rngFor(seed, 7, s.residual)
				local residual = Settings.RESIDUAL
				local list = {}
				for _ = 1, rng:NextInteger(residual.target[1], residual.target[2]) do
					local length = rng:NextNumber(residual.length[1], residual.length[2])
					table.insert(list, Bolt.smallArc(landing, normal + Bolt.randomUnit(rng) * 0.8, length, settings.half * residual.half, rng, false))
				end
				if s.residual % 2 == 0 then
					table.insert(list, Bolt.smallArc(focus, Bolt.randomUnit(rng), residual.handLength, settings.half * residual.half, rng, false))
				end
				return list
			end) do
				drawPiece(piece, 1)
			end
		end
		pool:finish()

		if handLight and targetLight then
			local gain = settings.light * LIGHT.brightness
			handLight.Brightness = s.lightHand * gain
			targetLight.Brightness = s.lightTarget * gain
		end
		if sparks and s.sparks then
			sparks:Emit(math.floor(caps.sparks * s.sparks + 0.5))
		end
	end

	-- Clock: one drawing per 1/24 s of effect time.
	batch.active += 1
	local stats = { updates = 0, total = 0, max = 0 }
	local elapsed, lastFrame = 0, -1
	local connection: RBXScriptConnection? = nil
	local finished = false
	local function stop()
		if finished then
			return
		end
		finished = true
		if connection then
			connection:Disconnect()
			connection = nil
		end
		report(stats, pool, tier, intensityName, exposureName)
		pool:destroy()
	end
	local function advance(frame: number)
		local started = os.clock()
		step(frame)
		local ms = (os.clock() - started) * 1000
		stats.updates += 1
		stats.total += ms
		stats.max = math.max(stats.max, ms)
		lastFrame = frame
	end
	advance(0)
	connection = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt * timeScale
		local frame = math.floor(elapsed * FPS + 1e-6) -- the epsilon absorbs the sum of dts landing just under a frame
		if frame >= F.finish then
			stop()
		elseif frame ~= lastFrame then
			advance(frame)
		end
	end)
	return stop, def.duration / timeScale
end

return def
