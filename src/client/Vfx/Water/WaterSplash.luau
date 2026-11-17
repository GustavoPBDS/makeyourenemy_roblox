-- Water kit: the impact of a current against a surface (art: docs/art-production/water/ITERATION_2.md 4).
-- One water from the projectile to the floor:
--   sheets   Beams thrown ALONG the surface, most of them in the direction the flow kept (a fan of about
--            +-70 degrees around it, one short one back); they grow short and wide (the mass compressing),
--            peel off a little, open slits and tear (WaterSheet1 -> 2 -> 3 by age), the tip falls and lies on
--            the floor, the root drains toward the tip. Never a flower, a star or an eye.
--   jets     WaterJets flipbook at the contact, leaning along the reflected flow (VelocityParallel)
--   runs     water running down a wall (Trails on falling heads, the swapped WaterFlow strips); on a floor
--            hit there are none
--   floor    when the first run lands (at once on a floor hit): jets standing up (FacingCameraWorldUp)
--            and the puddle lying flat (spreads, retracts, splits into islands: WaterPuddle)
--   drops    moving / round / torn pieces thrown out of the contact and the floor splash
-- Splash.play returns the seconds until everything it made is gone; all of it lives in `scope`.
local RunService = game:GetService("RunService")

local Particles = require(script.Parent.Parent.Particles)
local Common = require(script.Parent.WaterCommon)

local ns, range = Particles.ns, Particles.range

local SHEET_STAGES = { 0.14, 0.26 } -- seconds: intact -> slits -> torn
local SHEET_GROW = 0.16 -- seconds a sheet takes to reach its length
local JET_BASE = 0.377 -- WaterJets: the base line sits 0.877 of the cell down (0.377 below the centre)
local FLIPBOOK = { layout = "Grid4x4", mode = "OneShot" }
local FRAMES = 16
local JET_FPS = 15
local FLOOR_JET_FPS = 13
local PUDDLE_FPS = 9
local MAX_FALL = 1 -- seconds: a run from a tall wall falls faster rather than longer

local Splash = {}

local function gauss(rng: Random, sd: number): number
	return (rng:NextNumber() + rng:NextNumber() + rng:NextNumber() - 1.5) * 2 * sd
end

local function flat(v: Vector3): Vector3
	local h = Vector3.new(v.X, 0, v.Z)
	return if h.Magnitude > 1e-4 then h.Unit else Vector3.zAxis
end

-- An attachment at world `position` in a holder that has no rotation, whose +Y points along `up`.
local function aimed(holder: Part, position: Vector3, up: Vector3): Attachment
	local y = up.Unit
	local x = if math.abs(y.Y) < 0.95 then y:Cross(Vector3.yAxis).Unit else Vector3.xAxis
	local attachment = Instance.new("Attachment")
	attachment.CFrame = CFrame.fromMatrix(position - holder.Position, x, y)
	attachment.Parent = holder
	return attachment
end

local function dropEmitters(attachment: Attachment, preset: any, speed: { number }, spread: number, brightness: number): { ParticleEmitter }
	local gravity = Vector3.new(0, -preset.gravity, 0)
	local s = preset.drops.size
	local list = {}
	for index, spec in {
		{ texture = "WaterDropMoving", Orientation = Enum.ParticleOrientation.VelocityParallel, Size = ns({ { 0, s[2] * 1.7 }, { 1, s[1] * 1.3 } }) },
		{ texture = "WaterDropRound", Size = ns({ { 0, s[1] }, { 1, s[1] * 0.7 } }) },
		{ texture = "WaterPiece", Orientation = Enum.ParticleOrientation.VelocityParallel, Size = ns({ { 0, s[2] * 1.5 }, { 1, s[1] } }) },
	} do
		spec.Rate = 0
		spec.Speed = range(speed[1], speed[2])
		spec.SpreadAngle = Vector2.new(spread, spread)
		spec.Acceleration = gravity
		spec.Drag = 0.4
		spec.Lifetime = range(0.55, 0.9)
		spec.Rotation = range(-20, 20)
		spec.Brightness = brightness
		list[index] = Particles.emitter(attachment, spec) :: ParticleEmitter
	end
	return list
end

-- params: parent, scope, position, normal, incoming (velocity), floorY (number?), preset (merged),
--         tier (quality rules), rng, outcome ("Hit" | "Surface")
function Splash.play(params: { [string]: any }): number
	local scope, preset, tier, rng = params.scope, params.preset, params.tier, params.rng
	local impact = preset.impact
	local S = impact.scale
	local W = preset.width
	local normal: Vector3 = params.normal.Unit
	local P: Vector3 = params.position + normal * 0.05
	local onFloor = normal.Y > 0.7
	local floorY: number? = if onFloor then P.Y else params.floorY
	local vIn: Vector3 = params.incoming
	local brightness = Common.brightness()

	-- The surface plane and the direction the flow keeps along it.
	local e1 = if math.abs(normal.Y) < 0.95 then normal:Cross(Vector3.yAxis).Unit else flat(vIn):Cross(Vector3.yAxis).Unit
	local e2 = e1:Cross(normal).Unit
	local tangential = vIn - normal * vIn:Dot(normal)
	local bias = if tangential.Magnitude > 1e-3 then tangential.Unit else -e2
	local reflected = (vIn - normal * 2 * vIn:Dot(normal)).Unit

	local holder = scope:add(Common.holder(params.parent, P, "WaterSplash"))
	local longest = 0

	local function floorClamp(position: Vector3): Vector3
		if floorY and position.Y < floorY + 0.05 then
			return Vector3.new(position.X, floorY + 0.05, position.Z)
		end
		return position
	end

	-- 1. sheets along the surface
	local sheets = {}
	if Common.ready("sheets", Common.TEXTURES.sheets) then
		local ids = Common.ids(Common.TEXTURES.sheets)
		local count = math.max(1, math.floor(impact.sheets * tier.sheetsShare + 0.5))
		local bAngle = math.atan2(bias:Dot(e2), bias:Dot(e1))
		for index = 1, count do
			local back = index == count and count > 2
			local angle = bAngle + (if back then math.pi + gauss(rng, 0.4) else gauss(rng, 0.75))
			local direction = (e1 * math.cos(angle) + e2 * math.sin(angle)).Unit
			local along = math.max(0, direction:Dot(bias))
			local length = (impact.sheetLength[1] + (impact.sheetLength[2] - impact.sheetLength[1]) * along + rng:NextNumber() * 0.5 - 0.2) * S * (if back then 0.6 else 1)
			local root = P + direction * (0.05 + rng:NextNumber() * 0.3) * S + e1 * (rng:NextNumber() - 0.5) * 0.4 * S
			local life = Common.pick(rng, impact.sheetLife)
			local r = Instance.new("Attachment")
			r.CFrame = CFrame.fromMatrix(root - P, normal, direction)
			r.Parent = holder
			local t = Instance.new("Attachment")
			t.Position = root - P
			t.Parent = holder
			local width = Common.pick(rng, impact.sheetWidth) * S
			local beam = Common.beam(r, t, {
				Texture = ids[1],
				TextureMode = Enum.TextureMode.Stretch,
				TextureLength = 1,
				Segments = 8,
				Width0 = width * 1.4,
				Width1 = width * 0.55,
				Color = ColorSequence.new(preset.color),
				Transparency = ns(preset.transparency),
			})
			table.insert(sheets, { r = r, t = t, beam = beam, root = root, direction = direction, length = length, width = width, life = life, delay = rng:NextNumber() * 0.05, stage = 1, ids = ids })
			longest = math.max(longest, life + 0.06)
		end
	end

	-- 2. jets out of the contact, leaning along the reflected flow (a floor hit throws them straight up)
	if not onFloor and impact.jets > 0 and Common.ready("jets", Common.TEXTURES.jets) then
		local lean = (reflected + Vector3.yAxis * 0.8 + bias * 0.5).Unit
		local size = impact.jets * S
		local attachment = aimed(holder, P + lean * size * JET_BASE, lean)
		Particles.burst(Particles.emitter(attachment, {
			texture = "WaterJets",
			flipbook = FLIPBOOK,
			Rate = 0,
			Speed = range(0.05),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.zero,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Lifetime = range(FRAMES / JET_FPS),
			Size = ns(size),
			Rotation = range(impact.jetRotation),
			Brightness = brightness,
		}), 1)
		longest = math.max(longest, FRAMES / JET_FPS)
	end

	-- 3. drops and torn pieces thrown out of the contact
	if Common.ready("drops", Common.TEXTURES.drops) then
		local attachment = aimed(holder, P, (reflected + bias * 0.6).Unit)
		for _, emitter in dropEmitters(attachment, preset, { 4 * S ^ 0.5, 9 * S ^ 0.5 }, 50, brightness) do
			Particles.burst(emitter, impact.thrown / 3)
		end
		longest = math.max(longest, 0.9)
	end

	-- 4. runs down a wall, then the floor splash where they land
	local runs = {}
	local floorAt: number? = nil
	local floorPoint: Vector3? = nil
	if floorY then
		floorPoint = if onFloor then P else Vector3.new(P.X + normal.X * 0.6 * S, floorY, P.Z + normal.Z * 0.6 * S)
		if onFloor then
			floorAt = 0
		else
			-- the water reaches the floor as if it ran down (even when the runs themselves cannot be drawn)
			local height = math.max(P.Y - floorY, 0)
			local meanGravity = math.max((impact.runGravity[1] + impact.runGravity[2]) / 2, 2 * height / MAX_FALL ^ 2)
			floorAt = math.sqrt(2 * height / meanGravity) + 0.06
		end
		if not onFloor and math.abs(normal.Y) < 0.5 and Common.ready("runs", Common.TEXTURES.flow) then
			local ids = Common.ids(Common.TEXTURES.flow)
			local count = math.min(impact.runs, tier.runs)
			local height = math.max(P.Y - floorY, 0)
			for _ = 1, count do
				local g = math.max(Common.pick(rng, impact.runGravity), 2 * height / MAX_FALL ^ 2)
				local part = scope:add(Common.holder(params.parent, CFrame.fromMatrix(P, e1, Vector3.yAxis), "WaterRun"))
				local w = Common.pick(rng, impact.runWidth) * W
				local a0 = Particles.attachment(part, Vector3.new(w / 2, 0, 0))
				local a1 = Particles.attachment(part, Vector3.new(-w / 2, 0, 0))
				local trail = Particles.trail(a0, a1, {
					Lifetime = 0.3,
					TextureMode = Enum.TextureMode.Stretch,
					MinLength = 0.05,
					WidthScale = ns({ { 0, 1 }, { 1, 0.8 } }),
					Color = ColorSequence.new(preset.color),
					Transparency = ns(preset.transparency),
					Brightness = brightness,
				})
				trail.Texture = ids[1]
				local fall = math.sqrt(2 * height / g)
				table.insert(runs, { part = part, trail = trail, g = g, x = (rng:NextNumber() - 0.5) * 1.4 * S + bias:Dot(e1) * 0.6 * S, delay = rng:NextNumber() * 0.08, fall = fall, ids = ids })
				floorAt = math.min(floorAt :: number, fall + 0.06)
				longest = math.max(longest, fall + 0.4)
			end
		end
	end

	local floorDone = false
	local function floorSplash()
		floorDone = true
		local point = floorPoint :: Vector3
		if impact.floorJets > 0 and Common.ready("jets", Common.TEXTURES.jets) then
			local size = impact.floorJets * S
			local attachment = aimed(holder, point + Vector3.yAxis * size * JET_BASE, Vector3.yAxis)
			Particles.burst(Particles.emitter(attachment, {
				texture = "WaterJets",
				flipbook = FLIPBOOK,
				Rate = 0,
				Speed = range(0),
				Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
				Lifetime = range(FRAMES / FLOOR_JET_FPS),
				Size = ns(size),
				Brightness = brightness,
			}), 1)
		end
		if impact.puddle > 0 and Common.ready("puddle", Common.TEXTURES.puddle) then
			local attachment = aimed(holder, point + Vector3.yAxis * 0.06, Vector3.yAxis)
			Particles.burst(Particles.emitter(attachment, {
				texture = "WaterPuddle",
				flipbook = FLIPBOOK,
				Rate = 0,
				Speed = range(0.01),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.zero,
				Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
				Lifetime = range(FRAMES / PUDDLE_FPS),
				Size = ns(impact.puddle * S),
				Rotation = range(0, 360),
				Brightness = brightness,
			}), 1)
		end
		if Common.ready("drops", Common.TEXTURES.drops) then
			local attachment = aimed(holder, point + Vector3.yAxis * 0.3, Vector3.yAxis)
			for _, emitter in dropEmitters(attachment, preset, { 4, 8 }, 60, brightness) do
				Particles.burst(emitter, impact.floorDrops / 3)
			end
		end
	end
	if floorAt then
		longest = math.max(longest, floorAt + FRAMES / PUDDLE_FPS)
		if floorAt <= 0 then
			floorSplash()
		end
	end

	-- Every frame: sheets grow, tear and drain; runs fall and land; the strips are redrawn at 12/s.
	local elapsed = 0
	local fps = preset.fps
	local connection
	connection = scope:add(RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		local busy = false
		for index = #sheets, 1, -1 do
			local sheet = sheets[index]
			local a = elapsed - sheet.delay
			if a > sheet.life then
				sheet.beam:Destroy()
				sheet.r:Destroy()
				sheet.t:Destroy()
				table.remove(sheets, index)
			elseif a > 0 then
				busy = true
				local grow = 1 - (1 - math.min(a / SHEET_GROW, 1)) ^ 2
				local L = sheet.length * grow * (1 + 0.25 * math.max(0, a - SHEET_GROW))
				local drain = math.clamp((a - 0.22) / (sheet.life - 0.22), 0, 1)
				local root = sheet.root + sheet.direction * L * 0.85 * drain
				local fallen = 0.5 * 30 * math.max(0, a - 0.08) ^ 2
				local tip = floorClamp(sheet.root + sheet.direction * L + normal * impact.peel * L - Vector3.yAxis * fallen)
				sheet.r.Position = root - P
				sheet.t.Position = tip - P
				sheet.beam.CurveSize0 = impact.peel * L
				sheet.beam.Width0 = sheet.width * (1.4 - 0.5 * grow) * (1 - 0.4 * drain)
				local stage = if a < SHEET_STAGES[1] then 1 elseif a < SHEET_STAGES[2] then 2 else 3
				if stage ~= sheet.stage then
					sheet.stage = stage
					sheet.beam.Texture = sheet.ids[stage]
				end
			else
				busy = true
			end
		end
		for _, run in runs do
			local a = elapsed - run.delay
			if a > 0 then
				local y = math.max(P.Y - 0.5 * run.g * a * a, (floorY :: number) + 0.05)
				local x = run.x * (1 - math.exp(-a * 4)) + 0.12 * math.sin(y * 2.2 + run.x * 5)
				run.part.CFrame = CFrame.fromMatrix(Vector3.new(P.X, y, P.Z) + normal * 0.08 + e1 * x, e1, Vector3.yAxis)
				if a > run.fall + 0.3 and run.trail.Enabled then
					run.trail.Enabled = false
				end
				run.trail.Texture = run.ids[math.floor(elapsed * fps) % #run.ids + 1]
			end
			busy = busy or run.trail.Enabled
		end
		if floorAt and not floorDone and elapsed >= floorAt then
			floorSplash()
		end
		if not busy and (floorDone or not floorAt) then
			connection:Disconnect()
		end
	end))

	return longest + 0.3
end

-- Seconds the longest splash of `preset` can last (sheets, jets, a run from the tallest wall, the puddle).
function Splash.estimate(_preset: { [string]: any }): number
	return MAX_FALL + 0.06 + FRAMES / PUDDLE_FPS + 0.3
end

return Splash
