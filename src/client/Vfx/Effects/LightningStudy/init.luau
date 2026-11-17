--!strict
-- LightningStudy: the experimental discharge of the Lightning study (a visual branch of Fire) in
-- the VFX Lab. ART STUDY, NOT A SKILL: no ability, damage, range, cooldown or rarity; the game never
-- plays it (no CombatFx asks for it). It is here so the approved iteration 2 can be judged in Roblox.
-- Procedure and what to look at: docs/art-production/lightning/LAB_TEST.md (cost: PERFORMANCE.md).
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
--   lod       false: every discharge keeps detail 3 (no LOD, no crowd budget, no deferral) - for comparisons
--   (configure only) sharedReserve false: discharges never pass idle instances to each other
-- Components (ctx.only): Preparation, Channel, Secondaries, SmallArcs, Impact, Surface, Floor,
--   Residual, Light, Sparks.
--
-- Cost model (2026-11-17, after the Studio stress runs):
--   - ONE Heartbeat driver steps every running discharge (24 drawings per second each);
--   - each part of a discharge is a Pool layer rewritten only when its content changes;
--   - detail per discharge = min(size on screen, priority among the running ones): own discharge
--     first, then the nearest; the first Settings.CROWD[3] keep everything;
--   - past Settings.UPDATE_BUDGET_MS of Lua in a heartbeat, lower-priority discharges draw one
--     heartbeat later; the charge creates the instances the pulses will need, a few per frame.
--   LIGHTNING_STUDY_COST (one line when the last discharge of a batch ends) separates allocated,
--   enabled and simultaneous Beams, attachments, creation and update time. Render time is not visible
--   from Lua: it is the frame time of the lab report minus the Lua time of this line.
local Players = game:GetService("Players")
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
local SHARE_COS = math.cos(math.rad(Settings.JOINT_SHARE_ANGLE))

local DEFAULTS = { intensity = "B", exposure = "on2", palette = "cyan" }
local defaults: { [string]: any } = table.clone(DEFAULTS)
local warnedNotReady = false

-- Running discharges, stepped by one Heartbeat connection (connected while any runs).
local active: { any } = {}
local driver: RBXScriptConnection? = nil
local heartbeats = 0
local ranksDirty = false

local function newBatch()
	return {
		plays = 0,
		peakActive = 0, -- discharges alive at the same time (temporal overlap)
		peakBeams = 0, -- Beam instances alive at the same time (allocated, enabled or not)
		peakEnabled = 0, -- Beams enabled at the same time (what is drawn)
		peakAttachments = 0,
		peakInstances = 0,
		peakEnabledOne = 0, -- the most Beams one discharge had enabled
		peakBeamsOne = 0, -- the most Beams one discharge allocated
		createdBeams = 0,
		createdAttachments = 0,
		reusedBeams = 0, -- taken from the shared reserve instead of created
		reusedAttachments = 0,
		peakReserve = 0, -- idle instances waiting in the shared reserve (unparented)
		createSeconds = 0,
		drawings = 0,
		drawSeconds = 0,
		drawMax = 0,
		writes = 0,
		samples = {} :: { number }, -- Lua seconds of every heartbeat with a discharge
		deferred = 0,
		detail = { [0] = 0, [1] = 0, [2] = 0, [3] = 0 },
		quality = "",
		intensity = "",
		exposure = "",
	}
end
local batch = newBatch()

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
	lastReport = nil :: { [string]: any }?, -- numbers of the last LIGHTNING_STUDY_COST line (tools, tests)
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
-- configure({ intensity = "C", exposure = "on3", palette = "amber", quality = "Low", seed = 7, lod = false })
-- quality = "Auto", seed = 0 and lod = true go back to the device's quality, a new drawing per play, LOD on.
-- Returns (true, current) or (false, reason) for an unknown value.
function def.configure(options: { [string]: any }): (boolean, any)
	local tables = { intensity = Settings.INTENSITY, exposure = Settings.EXPOSURE, palette = Settings.PALETTE, quality = Settings.QUALITY }
	for field, value in options do
		if field == "seed" then
			if type(value) ~= "number" then
				return false, "seed must be a number"
			end
			defaults.seed = if value == 0 then nil else math.floor(value)
		elseif field == "lod" then
			if type(value) ~= "boolean" then
				return false, "lod must be true or false"
			end
			defaults.lod = if value then nil else false
		elseif field == "sharedReserve" then
			if type(value) ~= "boolean" then
				return false, "sharedReserve must be true or false"
			end
			Pool.shared.enabled = value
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
	Pool.shared.enabled = true
end

local function rngFor(seed: number, salt: number, key: number): Random
	return Random.new(seed * 7919 + salt * 104729 + key)
end

local function percentile(samples: { number }, share: number): number
	if #samples == 0 then
		return 0
	end
	local sorted = table.clone(samples)
	table.sort(sorted)
	return sorted[math.clamp(math.ceil(#sorted * share), 1, #sorted)]
end

local function ms(seconds: number): string
	return string.format("%.3f", seconds * 1000)
end

local function report()
	local b = batch
	local numbers = {
		plays = b.plays,
		peakActive = b.peakActive,
		beamsAllocatedPeak = b.peakBeams,
		beamsEnabledPeak = b.peakEnabled,
		attachmentsPeak = b.peakAttachments,
		instancesPeak = b.peakInstances,
		beamsAllocatedPerDischargeMax = b.peakBeamsOne,
		beamsEnabledPerDischargeMax = b.peakEnabledOne,
		beamsCreated = b.createdBeams,
		attachmentsCreated = b.createdAttachments,
		beamsReused = b.reusedBeams,
		attachmentsReused = b.reusedAttachments,
		reservePeak = b.peakReserve,
		createMs = b.createSeconds * 1000,
		drawings = b.drawings,
		drawMsAvg = if b.drawings > 0 then b.drawSeconds / b.drawings * 1000 else 0,
		drawMsMax = b.drawMax * 1000,
		writesPerDrawing = if b.drawings > 0 then b.writes / b.drawings else 0,
		luaMsP95 = percentile(b.samples, 0.95) * 1000,
		luaMsMax = percentile(b.samples, 1) * 1000,
		deferred = b.deferred,
		detail = string.format("3:%d 2:%d 1:%d 0:%d", b.detail[3], b.detail[2], b.detail[1], b.detail[0]),
		quality = b.quality,
		intensity = b.intensity,
		exposure = b.exposure,
	}
	def.lastReport = numbers
	if Settings.REPORT_COST then
		Log.info("LIGHTNING_STUDY_COST", MODULE, {
			plays = numbers.plays,
			peakActive = numbers.peakActive,
			beamsAllocatedPeak = numbers.beamsAllocatedPeak,
			beamsEnabledPeak = numbers.beamsEnabledPeak,
			attachmentsPeak = numbers.attachmentsPeak,
			instancesPeak = numbers.instancesPeak,
			perDischargeMax = `{numbers.beamsAllocatedPerDischargeMax} allocated / {numbers.beamsEnabledPerDischargeMax} enabled`,
			created = `{numbers.beamsCreated} beams + {numbers.attachmentsCreated} attachments in {ms(b.createSeconds)} ms`,
			reused = `{numbers.beamsReused} beams + {numbers.attachmentsReused} attachments (reserve peak {numbers.reservePeak})`,
			drawMs = `{string.format("%.3f", numbers.drawMsAvg)} avg / {string.format("%.3f", numbers.drawMsMax)} max`,
			luaMsPerHeartbeat = `{string.format("%.3f", numbers.luaMsP95)} p95 / {string.format("%.3f", numbers.luaMsMax)} max`,
			writesPerDrawing = string.format("%.1f", numbers.writesPerDrawing),
			deferred = numbers.deferred,
			detail = numbers.detail,
			quality = numbers.quality,
			intensity = numbers.intensity,
			exposure = numbers.exposure,
		})
	end
	batch = newBatch()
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

-- Screen pixels per stud at the point of segment a-b nearest to the camera (huge without a camera).
local function pixelsPerStud(a: Vector3, b: Vector3): (number, number)
	local camera = workspace.CurrentCamera
	if not camera then
		return math.huge, 0
	end
	local eye = camera.CFrame.Position
	local ab = b - a
	local t = if ab.Magnitude > 1e-6 then math.clamp((eye - a):Dot(ab) / ab:Dot(ab), 0, 1) else 0
	local distance = math.max((a + ab * t - eye).Magnitude, 1)
	local viewport = camera.ViewportSize
	local height = if typeof(viewport) == "Vector2" and viewport.Y > 0 then viewport.Y else Settings.LOD.viewportFallback
	return height / (2 * math.tan(math.rad(camera.FieldOfView) / 2) * distance), distance
end

-- Priority, detail and light of every running discharge: own discharge first, then the nearest.
local function rank()
	for _, record in active do
		local px, distance = pixelsPerStud(record.hand(), record.landing)
		record.distance = distance
		local band = 2 * record.settings.half * px
		local level = 0
		for candidate = 3, 1, -1 do
			if band >= Settings.LOD.bandPixels[candidate] then
				level = candidate
				break
			end
		end
		record.sizeLevel = level
	end
	table.sort(active, function(x, y)
		if x.own ~= y.own then
			return x.own
		end
		if x.distance ~= y.distance then
			return x.distance < y.distance
		end
		return x.serial < y.serial
	end)
	for index, record in active do
		local crowd = 0
		for candidate = 3, 1, -1 do
			if index <= Settings.CROWD[candidate] then
				crowd = candidate
				break
			end
		end
		record.rank = index
		record.setDetail(if record.lod then math.min(record.sizeLevel, crowd) else 3, (not record.lod) or index <= Settings.LIGHTS_MAX)
	end
	ranksDirty = false
end

local function onHeartbeat(dt: number)
	local started = os.clock()
	heartbeats += 1
	if ranksDirty or heartbeats % Settings.RANK_EVERY == 0 then
		rank()
	end
	local spent = 0
	for _, record in table.clone(active) do
		if not record.finished then
			record.elapsed += dt * record.timeScale
			local frame = math.floor(record.elapsed * FPS + 1e-6) -- the epsilon absorbs the sum of dts landing just under a frame
			if frame >= F.finish then
				record.stop()
			elseif frame ~= record.lastFrame then
				if record.lod and spent * 1000 > Settings.UPDATE_BUDGET_MS and record.rank > Settings.CROWD[3] and not record.deferred then
					record.deferred = true -- over budget: this one draws on the next heartbeat
					batch.deferred += 1
				else
					record.deferred = false
					local t0 = os.clock()
					record.advance(frame)
					spent += os.clock() - t0
				end
			end
		end
	end
	local beams, enabled, attachments, instances = 0, 0, 0, 0
	for _, record in active do
		local pool = record.pool
		beams += pool.beams
		enabled += pool.enabled
		attachments += pool.attachments
		instances += pool.beams + pool.attachments + record.fixed
	end
	batch.peakBeams = math.max(batch.peakBeams, beams)
	batch.peakEnabled = math.max(batch.peakEnabled, enabled)
	batch.peakAttachments = math.max(batch.peakAttachments, attachments)
	batch.peakInstances = math.max(batch.peakInstances, instances)
	batch.peakReserve = math.max(batch.peakReserve, #Pool.shared.beams + #Pool.shared.points)
	if #batch.samples < Settings.HEARTBEAT_SAMPLES and #active > 0 then
		table.insert(batch.samples, os.clock() - started)
	end
end

local serial = 0

function def.play(ctx: any)
	local intensityName = ctx.intensity or defaults.intensity
	local exposureName = ctx.exposure or defaults.exposure
	local settings = Settings.INTENSITY[intensityName] or Settings.INTENSITY[DEFAULTS.intensity]
	local exposure = Settings.EXPOSURE[exposureName] or Settings.EXPOSURE[DEFAULTS.exposure]
	local palette = Settings.PALETTE[ctx.palette or defaults.palette] or Settings.PALETTE[DEFAULTS.palette]
	local tier = ctx.quality or defaults.quality or Quality.tier()
	local quality = Settings.QUALITY[tier] or Settings.QUALITY.Medium
	local seed = ctx.seed or defaults.seed or Random.new():NextInteger(1, 999999)
	local timeScale = ctx.timeScale or 1
	local lod = if ctx.lod ~= nil then ctx.lod ~= false else defaults.lod ~= false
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

	-- Fixed instances (created once).
	local pool = Pool.new(ctx.parent, hand0)
	local handAttachment = pool:attachment("Hand", hand0)
	local targetAttachment = pool:attachment("Target", landing, normal)
	local crackle = Pool.flipbook(pool, "Charge", handAttachment, Settings.CRACKLE_SIZE, texture.LightningStudyCrackle, texture.LightningStudyCrackleCore, palette.rim)
	local shards = Pool.flipbook(pool, "Impact", targetAttachment, Settings.SHARDS_SIZE * settings.impact, texture.LightningStudyShards, texture.LightningStudyShardsCore, palette.rim)
	local handGlow = Pool.glow(pool, "HandGlow", handAttachment, Settings.GLOW_SIZE * 0.5, texture.LightningStudyGlow, palette.light)
	local targetGlow = Pool.glow(pool, "TargetGlow", targetAttachment, Settings.GLOW_SIZE * settings.impact, texture.LightningStudyGlow, palette.light)
	local handLight, targetLight
	if quality.lights and on("Light") then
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
	if quality.sparks > 0 and on("Sparks") and texture.LightningStudySpark ~= "" then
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
	local fixed = #pool.holder:GetDescendants() + 1

	-- What this discharge draws: the device's quality capped by its detail level (set by rank()).
	local caps: { [string]: any } = {}
	local detail = -1
	local lit = true
	local function setDetail(level: number, light: boolean)
		lit = light
		if level == detail then
			return
		end
		detail = level
		local d = Settings.DETAIL[level]
		caps = {
			smallShare = math.min(quality.smallShare, d.smallShare),
			secondaries = math.min(quality.secondaries, d.secondaries),
			forks = math.min(quality.forks, d.forks),
			crawl = math.min(quality.crawl, d.crawl),
			floor = math.min(quality.floor, d.floor),
			prepArcs = math.min(quality.prepArcs, d.prepArcs),
			sparks = math.floor(quality.sparks * d.sparks + 0.5),
			thinCore = d.thinCore,
			shoulders = d.shoulders,
			smallEvery = d.smallEvery,
		}
	end
	setDetail(3, true)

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
	-- A piece into a layer: a Beam per segment (band, and core where it is thick). Straight joints share
	-- one Attachment; sharp ones give each segment its own end, reaching past the vertex (closes the turn).
	local function drawPiece(layer: any, piece: Bolt.Piece, widthScale: number, keep: Random?, keepShare: number?, offset: ((Vector3) -> Vector3)?)
		local points, halves = piece.points, piece.halves
		local n = #points
		local z = Settings.LEVEL_Z[piece.level] or 0
		local withCore = piece.level < 2 or caps.thinCore
		local shared: { [number]: Attachment } = {}
		local function at(k: number): Vector3
			return if offset then offset(points[k]) else points[k]
		end
		local function vertex(k: number): Attachment
			local attachment = shared[k]
			if not attachment then
				attachment = layer:point(at(k))
				shared[k] = attachment
			end
			return attachment
		end
		local function sharp(k: number): boolean
			return Bolt.unit(points[k] - points[k - 1]):Dot(Bolt.unit(points[k + 1] - points[k])) < SHARE_COS
		end
		for k = 1, n - 1 do
			if keep == nil or keep:NextNumber() < (keepShare or 1) then
				local a, b = at(k), at(k + 1)
				local length = (b - a).Magnitude
				local w0, w1 = 2 * halves[k] * widthScale, 2 * halves[k + 1] * widthScale
				if length > 1e-4 and w0 + w1 > Settings.MIN_WIDTH then
					local along = (b - a) / length
					local a0 = if k > 1 and sharp(k) then layer:point(a - along * (w0 * Settings.JOINT_OVERLAP)) else vertex(k)
					local a1 = if k + 1 < n and sharp(k + 1) then layer:point(b + along * (w1 * Settings.JOINT_OVERLAP)) else vertex(k + 1)
					layer:beam(a0, a1, band, w0, w1, palette.rim, Settings.BAND_TEXTURE_LENGTH, z)
					if withCore then
						local c0, c1 = coreHalf(piece.level, halves[k]), coreHalf(piece.level, halves[k + 1])
						if c0 + c1 > 0 then
							layer:beam(a0, a1, core, 2 * c0 * widthScale, 2 * c1 * widthScale, WHITE, Settings.CORE_TEXTURE_LENGTH, z + Settings.CORE_Z_OFFSET)
						end
					end
				end
			end
		end
	end
	local function draw(layer: any, key: any, pieces: () -> { Bolt.Piece }, widthScale: number?)
		if key == nil then
			layer:hide()
		elseif layer:wants(key) then
			layer:begin(key)
			for _, piece in pieces() do
				drawPiece(layer, piece, widthScale or 1)
			end
			layer:finish()
		end
	end

	local layers = {
		prep = pool:layer("Preparation"),
		knot = pool:layer("Knot"),
		channel = pool:layer("Channel"),
		small = pool:layer("SmallArcs"),
		surface = pool:layer("Surface"),
		floor = pool:layer("Floor"),
		residual = pool:layer("Residual"),
	}
	-- The three discharge drawings, made during the charge (frames 1-3) from the hand at that moment;
	-- when they are drawn, their start follows the hand and their landing stays (a linear correction).
	local drawings: { [number]: { pieces: { Bolt.Piece }, hand: Vector3, beams: number } } = {}
	local function makeDrawing(k: number, handNow: Vector3)
		local length = (landing - handNow).Magnitude
		local reach = math.min(Settings.MAX_OFFSET, length * Settings.OFFSET_SHARE)
		local pieces = Bolt.discharge(handNow, landing, settings, rngFor(seed, 2, k), caps, reach)
		local beams = 0 -- as drawPiece will draw it: a band per segment, a core where it is thick
		for _, piece in pieces do
			for index = 1, #piece.points - 1 do
				beams += 1
				if coreHalf(piece.level, piece.halves[index]) + coreHalf(piece.level, piece.halves[index + 1]) > 0 then
					beams += 1
				end
			end
		end
		drawings[k] = { pieces = pieces, hand = handNow, beams = beams }
	end
	local function drawingFor(k: number, handNow: Vector3)
		if not drawings[k] then
			makeDrawing(k, handNow)
		end
		return drawings[k]
	end
	local function estimate(): number -- Beams the pulse frames need (channel + small + surface + floor)
		local need = 0
		for _, drawing in drawings do
			need = math.max(need, drawing.beams)
		end
		local thin = if caps.thinCore then 2 else 1
		local e = Settings.ESTIMATE
		need += math.floor((settings.small[1] + settings.small[2]) / 2 * caps.smallShare + 0.5) * e.smallSegments * thin
		need += math.min(settings.crawl, caps.crawl) * e.crawlSegments * thin
		if floorPoint then
			need += math.min(settings.floor, caps.floor) * e.crawlSegments * thin
		end
		return need
	end
	local held: { [string]: { key: any, pieces: { Bolt.Piece } } } = {}
	local function cached(name: string, key: any, make: () -> { Bolt.Piece }): () -> { Bolt.Piece }
		return function()
			local entry = held[name]
			if not entry or entry.key ~= key then
				entry = { key = key, pieces = make() }
				held[name] = entry
			end
			return entry.pieces
		end
	end

	local lastFrame = -1
	local donateFrom = F.prep + 3 * exposure.hold + 2 * exposure.gap + exposure.breakup + Settings.DONATE_AFTER_BREAKUP
	local function advance(frame: number)
		local started = os.clock()
		local createdBefore = pool.createSeconds
		local writesBefore = pool.writes
		local s = def.schedule(frame, exposure)
		local handNow = handPosition()
		local toTarget = Bolt.unit(landing - handNow)
		local focus = handNow + toTarget * Settings.FOCUS_DISTANCE
		handAttachment.Position = focus - pool.origin

		-- Charge: interrupted fragments tightening, arcs jumping around the hand, a knot; meanwhile the
		-- pulses' drawings are made and their instances created, a few per frame.
		if frame < F.prep then
			for k = 0, 2 do
				if not drawings[k] and frame >= k + 1 then
					makeDrawing(k, handNow)
					break
				end
			end
			if frame >= Settings.RESERVE.fromFrame and drawings[2] then
				local missingBeams = estimate() - pool.beams
				if missingBeams > 0 then
					local share = math.ceil(missingBeams / (F.prep - frame))
					pool:reserve(share, math.ceil(share * Settings.RESERVE.pointsPerBeam))
				end
			end
		end
		if on("Preparation") then
			Pool.showCell(crackle, s.crackle, s.chargeScale)
			Pool.showGlow(handGlow, s.glowHand, s.chargeScale)
			draw(layers.prep, if s.prepArcs then s.beat else nil, cached("prep", s.beat, function()
				return Bolt.prepArcs(focus, Settings.PREP_RADIUS * (s.chargeScale or 1), rngFor(seed, 1, s.beat), caps.prepArcs)
			end))
			draw(layers.knot, if s.knot then frame else nil, function()
				local size = Settings.KNOT_SIZE
				return { { points = { focus - toTarget * (size * 0.6), focus, focus + toTarget * size }, halves = { 0, size / 2, 0 }, level = 1 } }
			end)
		end

		-- The discharge: three drawings separated by empty frames, then the last one splits.
		local channelKey = if s.pulse and (on("Channel") or on("Secondaries")) then s.pulse * 100 + (if s.breakup then frame else 0) else nil
		if channelKey == nil then
			layers.channel:hide()
		elseif layers.channel:wants(channelKey) then
			local drawing = drawingFor(s.pulse, handNow)
			local shift = handNow - drawing.hand
			local offset: ((Vector3) -> Vector3)? = nil
			if shift.Magnitude > 1e-3 then
				local span = landing - drawing.hand
				local spanSq = math.max(span:Dot(span), 1e-6)
				offset = function(p: Vector3): Vector3
					return p + shift * (1 - math.clamp((p - drawing.hand):Dot(span) / spanSq, 0, 1))
				end
			end
			local widthScale, keep, keepShare = 1, nil, 1
			if s.breakup then
				widthScale = Settings.BREAKUP.widthMin + (1 - Settings.BREAKUP.widthMin) * s.breakup
				keep = rngFor(seed, 3, frame)
				keepShare = Settings.BREAKUP.keepMin + (1 - Settings.BREAKUP.keepMin) * s.breakup
			end
			layers.channel:begin(channelKey)
			for _, piece in drawing.pieces do
				if (piece.level == 0 and on("Channel")) or (piece.level == 1 and on("Secondaries")) then
					drawPiece(layers.channel, piece, widthScale, keep, keepShare, offset)
				end
			end
			layers.channel:finish()
		end
		-- small arcs: redrawn every frame near (every 2 far or in a crowd), half detached from the channel
		local smallKey = if s.pulse and not s.breakup and on("SmallArcs") and caps.smallShare > 0 then s.pulse * 100 + frame // caps.smallEvery else nil
		draw(layers.small, smallKey, function()
			local main = drawingFor(s.pulse, handNow).pieces[1]
			return Bolt.smallArcs(main.points, settings, rngFor(seed, 4, frame), caps.smallShare)
		end)

		-- Impact: wedges that expand on 1s and break into shards, kicking on every pulse.
		if on("Impact") then
			Pool.showCell(shards, s.impact, s.kick)
			Pool.showGlow(targetGlow, s.glowTarget)
		end
		draw(layers.surface, if on("Surface") then s.surface else nil, function()
			local rng = rngFor(seed, 5, s.surface)
			local list = {}
			for _ = 1, math.min(settings.crawl, caps.crawl) do
				local length = rng:NextNumber(Settings.SURFACE.length[1], Settings.SURFACE.length[2])
				table.insert(list, Bolt.crawl(surfacePoint, normal, rng, length, 2 * settings.half * Settings.SURFACE.width))
			end
			return list
		end)
		draw(layers.floor, if on("Floor") and floorPoint then s.floor else nil, function()
			local rng = rngFor(seed, 6, s.floor)
			local list = {}
			for _ = 1, math.min(settings.floor, caps.floor) do
				local length = rng:NextNumber(Settings.FLOOR.length[1], Settings.FLOOR.length[2])
				table.insert(list, Bolt.crawl(floorPoint :: Vector3, Vector3.yAxis, rng, length, 2 * settings.half * Settings.FLOOR.width, Settings.FLOOR.lift))
			end
			return list
		end)

		-- Dissipation: short arcs blinking at the target, one at the hand.
		draw(layers.residual, if on("Residual") then s.residual else nil, function()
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
		end)

		if handLight and targetLight then
			local gain = if lit then settings.light * LIGHT.brightness else 0
			handLight.Brightness = s.lightHand * gain
			targetLight.Brightness = s.lightTarget * gain
			handLight.Enabled = lit
			targetLight.Enabled = lit
		end
		if sparks and caps.sparks > 0 then
			-- also the bursts of frames a slow heartbeat skipped
			local burst = 0
			for skipped = lastFrame + 1, frame - 1 do
				burst += def.schedule(skipped, exposure).sparks or 0
			end
			burst += s.sparks or 0
			if burst > 0 then
				sparks:Emit(math.floor(caps.sparks * burst + 0.5))
			end
		end
		lastFrame = frame
		if frame >= donateFrom and #active > 1 then
			pool:donate() -- past the pulses: the idle instances serve the other discharges (alone, it keeps them)
		end

		local seconds = os.clock() - started
		batch.drawings += 1
		batch.drawSeconds += seconds
		batch.drawMax = math.max(batch.drawMax, seconds)
		batch.writes += pool.writes - writesBefore
		batch.createSeconds += pool.createSeconds - createdBefore
		batch.detail[detail] += 1
		batch.peakEnabledOne = math.max(batch.peakEnabledOne, pool.enabled)
		batch.peakBeamsOne = math.max(batch.peakBeamsOne, pool.beams)
	end

	-- Registration with the driver.
	serial += 1
	local record: { [string]: any } = {
		serial = serial,
		own = typeof(ctx.caster) == "Instance" and ctx.caster == Players.LocalPlayer,
		settings = settings,
		landing = landing,
		hand = handPosition,
		pool = pool,
		fixed = fixed,
		lod = lod,
		timeScale = timeScale,
		elapsed = 0,
		lastFrame = -1,
		rank = 1,
		distance = 0,
		sizeLevel = 3,
		finished = false,
		deferred = false,
		setDetail = setDetail,
	}
	function record.advance(frame: number)
		record.lastFrame = frame
		advance(frame)
	end
	function record.stop()
		if record.finished then
			return
		end
		record.finished = true
		local index = table.find(active, record)
		if index then
			table.remove(active, index)
		end
		batch.plays += 1
		batch.createdBeams += pool.createdBeams
		batch.createdAttachments += pool.createdPoints
		batch.reusedBeams += pool.reusedBeams
		batch.reusedAttachments += pool.reusedPoints
		batch.quality, batch.intensity, batch.exposure = tier, intensityName, exposureName
		if #active > 0 then
			pool:releaseAll()
			pool:donate() -- the next discharges reuse them instead of creating new ones
		end
		pool:destroy()
		if #active == 0 then
			if driver then
				driver:Disconnect()
				driver = nil
			end
			Pool.drain()
			report()
		end
	end
	table.insert(active, record)
	batch.peakActive = math.max(batch.peakActive, #active)
	ranksDirty = true
	if not driver then
		driver = RunService.Heartbeat:Connect(onHeartbeat)
	end
	rank()
	record.advance(0)
	return record.stop, def.duration / timeScale
end

return def
