-- Blue Fire kit: the three studies, composed from BlueFireFx (the impostor body, tongues, bursts, trails,
-- fragments, soot, one light). Each play runs on one timeline, a job of the shared kit driver; what the scene
-- moves or scales is set on 24 drawings per second (stepped, never smooth).
-- Rhythm (knowledge/Fire.md, blue variation): squeeze (the mass pulses, tongues lick into it) -> release fast
-- and directional -> the masses expand and tear -> they cool to a dark rim and burn out.
--   Scenes[kind](play) -> seconds    play: parent, scope, preset, tier, rng, origin, aim, target, raycast
--   Scenes.estimate(preset) -> seconds
--   Scenes.driver                    the shared heartbeat (Vfx/KitDriver)
local KitDriver = require(script.Parent.Parent.KitDriver)
local Fx = require(script.Parent.BlueFireFx)

local Scenes = {}

local driver = KitDriver.new()
Scenes.driver = driver

local FPS = 24
local FLOOR_PROBE = 40
local TARGET_DEPTH = 1 -- a shot stops this far before the target's centre
local PARTICLE_TAIL = 0.8 -- the last tongues and fragments burn out after the last event
local FADE_STEPS = 4 -- the light goes down in steps too
local TAU = 2 * math.pi

local function stepped(t: number, steps: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return math.ceil(t * steps) / steps
end

local function tangent(normal: Vector3): (Vector3, Vector3)
	local reference = if math.abs(normal.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local u = normal:Cross(reference).Unit
	return u, normal:Cross(u).Unit
end

local function timeline(play: any)
	local tl = { events = {}, jobs = {} }
	local clock = 0

	function tl.at(time: number, fn: () -> ())
		table.insert(tl.events, { time = time, fn = fn })
	end

	-- fn(drawn) -> true when finished; `drawn` = the clock on the last drawing (1 / 24 s steps)
	function tl.every(fn: (number) -> boolean)
		table.insert(tl.jobs, fn)
	end

	local stop = driver.drive(function(dt: number): boolean
		clock += dt
		while true do
			local first, at = nil, nil
			for index, event in tl.events do
				if event.time <= clock and (first == nil or event.time < first.time) then
					first, at = event, index
				end
			end
			if not first then
				break
			end
			table.remove(tl.events, at)
			first.fn()
		end
		local drawn = math.floor(clock * FPS) / FPS
		for index = #tl.jobs, 1, -1 do
			if tl.jobs[index](drawn) then
				table.remove(tl.jobs, index)
			end
		end
		return false
	end)
	play.scope:add(stop)
	return tl
end

local function floor(play: any, position: Vector3, fallbackY: number): (Vector3, Vector3)
	local hit = workspace:Raycast(position + Vector3.yAxis * 3, Vector3.new(0, -FLOOR_PROBE, 0), play.raycast)
	if hit then
		return hit.Position, hit.Normal
	end
	return Vector3.new(position.X, fallbackY, position.Z), Vector3.yAxis
end

-- Where a shot or a stream stops: the target, else the first surface ahead, else its range (no normal).
local function reach(play: any, origin: Vector3, forward: Vector3, range: number): (number, Vector3?)
	local travel, normal = range, nil :: Vector3?
	if play.target then
		travel, normal = math.max((play.aim - origin).Magnitude - TARGET_DEPTH, 0), -forward
	end
	local hit = workspace:Raycast(origin, forward * travel, play.raycast)
	if hit then
		travel, normal = hit.Distance, hit.Normal
	end
	return travel, normal
end

local function aimOf(play: any): Vector3
	local toAim = play.aim - play.origin
	return if toAim.Magnitude > 0.5 then toAim.Unit else Vector3.zAxis
end

local function bodyPart(play: any, at: Vector3, look: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = "BlueFireBody"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.lookAt(at, at + look)
	part.Parent = play.parent
	play.scope:add(part)
	return part
end

local function fadeLight(tl: any, light: PointLight?, start: number, seconds: number, brightness: number)
	if not light then
		return
	end
	tl.every(function(clock: number): boolean
		local t = (clock - start) / seconds
		if t < 0 then
			return false
		end
		light.Brightness = brightness * (1 - stepped(math.min(t, 1), FADE_STEPS))
		return t >= 1
	end)
end

-- The squeeze: the mass grows from scale[1] to scale[2] in `pulses` beats, each beat squeezing it by `pulse`
-- (compression and release, faster at the end), while tongues lick into it from around.
local function squeeze(play: any, tl: any, fx: any, impostor: any, center: Vector3, axis: Vector3, G: any)
	local rng = play.rng
	tl.every(function(clock: number): boolean
		local t = clock / G.seconds
		if t >= 1 then
			return true
		end
		local beat = (t ^ 0.8 * G.pulses) % 1 -- the beats come faster
		local squeezeBy = if beat < 0.35 then G.pulse else 0
		if impostor then
			impostor:setScale((G.scale[1] + (G.scale[2] - G.scale[1]) * t) * (1 - squeezeBy))
		end
		return false
	end)
	local u, v = tangent(axis)
	local beats = math.max(1, G.tongues // 2)
	for b = 0, beats - 1 do
		tl.at(b * G.seconds * 0.75 / beats, function()
			for _ = 1, 2 do
				local spin = rng:NextNumber() * TAU
				local from = center + (u * math.cos(spin) + v * math.sin(spin)) * G.radius + axis * (rng:NextNumber() - 0.3) * G.radius * 0.5
				fx:tongues(from, center - from, 1, { size = G.tongueSize, cone = 4, speed = { G.radius * 2.2, G.radius * 2.8 }, life = { 0.3, 0.38 }, drag = 0 })
			end
		end)
	end
end

-- A: squeezed in the hand, a fast small shot with two helix trails, a directional impact.
function Scenes.Projectile(play: any): number
	local P = play.preset
	local C, Tv, Tr, I = P.charge, P.travel, P.trails, P.impact
	local forward = aimOf(play)
	local hand = play.origin
	local fx = Fx.new(play.scope, play.parent, hand, play.tier, P)
	local tl = timeline(play)
	local part = bodyPart(play, hand, forward)
	local body = fx:body(part, Tv.scale)
	squeeze(play, tl, fx, body, hand, forward, C)

	local launch = C.seconds
	local travel, normal = reach(play, hand, forward, P.demoRange)
	local flight = travel / P.speed
	local hit = hand + forward * travel
	-- trails: two pairs of attachments on the body part, orbiting the flight axis (the width = their distance)
	local ribbons = {}
	for index = 1, math.min(play.tier.trails, #Tr.list) do
		local spec = Tr.list[index]
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Parent, a1.Parent = part, part
		ribbons[index] = { spec = spec, a0 = a0, a1 = a1, trail = nil :: Trail? }
	end
	local shed = Instance.new("Attachment") -- tongues and fragments torn off behind the head
	shed.CFrame = CFrame.new(0, 0, 0.9)
	shed.Parent = part
	local shedding = fx:stream(shed, { size = 0.9, cone = 25, speed = { 2, 5 }, life = { 0.2, 0.3 }, drag = 3 })
	tl.at(launch, function()
		for _, pair in ribbons do
			pair.trail = fx:trail(pair.a0, pair.a1, pair.spec.life)
		end
		if shedding then
			shedding.Rate = Tv.shed * play.tier.particles
		end
		if body then
			body:setScale(1)
		end
	end)
	tl.every(function(clock: number): boolean
		local t = clock - launch
		if t < 0 then
			return false
		end
		local at = hand + forward * math.min(t * P.speed, travel)
		part.CFrame = CFrame.lookAt(at, at + forward)
		local radiusScale = 1 + Tr.breathe * math.sin(TAU * Tr.breatheHz * t)
		for _, pair in ribbons do
			local S = pair.spec
			local angle = TAU * Tr.turns * t + math.rad(S.phase)
			local out = Vector3.new(math.cos(angle), math.sin(angle), 0) * (S.radius * radiusScale)
			local side = Vector3.new(-math.sin(angle), math.cos(angle), 0) * (S.width * 0.5)
			pair.a0.CFrame = CFrame.new(out - side + Vector3.new(0, 0, S.back))
			pair.a1.CFrame = CFrame.new(out + side + Vector3.new(0, 0, S.back))
		end
		return t >= flight
	end)
	tl.at(launch + flight, function()
		if body then
			body:destroy()
		end
		for _, pair in ribbons do
			if pair.trail then
				pair.trail.Enabled = false -- the ribbon burns out over its own life
			end
		end
		if shedding then
			shedding.Rate = 0
		end
		if not normal then -- out of range: the shot just bursts small
			fx:burst(hit, I.size * 0.4, I.life * 0.7)
			return
		end
		-- directional: thrown off the surface between its normal and the reflection of the shot
		local reflected = forward - normal * (2 * forward:Dot(normal))
		local out = (normal * (1 - I.lean) + reflected.Unit * I.lean).Unit
		fx:burst(hit + normal * 0.2, I.size, I.life, out)
		fx:tongues(hit + normal * 0.3, out, I.tongues, { size = I.tongueSize, cone = I.cone, speed = I.speed, life = { 0.3, 0.45 }, drag = 4 })
		fx:fragments(hit + normal * 0.3, out, I.fragments, I.cone + 15, { 14, 26 })
		fadeLight(tl, fx:light(hit + normal * 1.5, I.light, I.range), launch + flight, I.fade, I.light)
	end)
	return Scenes.estimate(P, flight)
end

-- B: a continuous stream of overlapping masses, a hot inner layer, combustion where it ends.
function Scenes.Stream(play: any): number
	local P = play.preset
	local O, Inn, E, L = P.outer, P.inner, P.ends, P.glow
	local forward = aimOf(play)
	local hand = play.origin
	local fx = Fx.new(play.scope, play.parent, hand, play.tier, P)
	local tl = timeline(play)
	local nozzle = Instance.new("Attachment")
	nozzle.CFrame = CFrame.fromMatrix(Vector3.zero, if math.abs(forward.Y) < 0.95 then forward:Cross(Vector3.yAxis).Unit else Vector3.xAxis, forward)
	nozzle.Parent = fx.holder
	local function layer(spec: any): ParticleEmitter?
		local emitter = fx:stream(nozzle, { size = 1, cone = spec.spread, speed = spec.speed, life = spec.life, drag = spec.drag, rise = spec.rise })
		if emitter then -- the masses grow as they travel: they overlap and deform into one stream
			emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, spec.size[1]), NumberSequenceKeypoint.new(0.35, spec.size[2] * 0.75), NumberSequenceKeypoint.new(1, spec.size[2]) })
		end
		return emitter
	end
	local outer = layer(O)
	local inner = if play.tier.secondary then layer(Inn) else nil
	local close = P.open + P.hold
	tl.every(function(clock: number): boolean
		local open = stepped(clock / P.open, 3)
		local on = clock < close
		if outer then
			outer.Rate = if on then O.rate * open * play.tier.particles else 0
		end
		if inner then
			inner.Rate = if on then Inn.rate * open * play.tier.particles else 0
		end
		return not on
	end)
	-- where the stream ends: a surface, else about where the masses slow down
	local length, normal = reach(play, hand, forward, P.demoRange)
	local endAt = hand + forward * length
	local up = normal or forward
	tl.at(P.open, function()
		fadeLight(tl, fx:light(endAt + up * 1.5, L.brightness, L.range), close, L.fade, L.brightness)
	end)
	for time = P.open + 0.1, close, E.every do
		tl.at(time, function()
			fx:burst(endAt + up * 0.3, E.size, E.life, if normal then up else nil)
			fx:fragments(endAt, up, E.fragments, 50, { 8, 16 })
		end)
	end
	return Scenes.estimate(P)
end

-- C: squeezed above the ground, three masses erupt into one, tongues rise, fragments, residual combustion.
function Scenes.Eruption(play: any): number
	local P, rng = play.preset, play.rng
	local G, B, R, F, Re, L = P.gather, P.burst, P.rising, P.fragments, P.residual, P.glow
	local ground, normal = floor(play, play.origin, play.origin.Y - 3)
	local core = ground + normal * P.height
	local u, v = tangent(normal)
	local fx = Fx.new(play.scope, play.parent, core, play.tier, P)
	local tl = timeline(play)
	local part = bodyPart(play, core, -normal) -- moving "down": the trail, the cell's up, is the world up
	local body = fx:body(part, 1)
	squeeze(play, tl, fx, body, core, normal, G)

	local burst = G.seconds
	tl.at(burst, function()
		if body then
			body:destroy()
		end
		fx:burst(core + normal * (B.size * 0.25), B.size, B.life)
		fx:tongues(core, normal, R.count, { size = R.size, cone = R.cone, speed = R.speed, life = R.life, drag = 2, rise = 4 })
		fx:fragments(core, normal, F.count, F.cone, F.speed)
		fadeLight(tl, fx:light(core + normal * 2, L.brightness, L.range), burst + 0.1, L.fade, L.brightness)
	end)
	if play.tier.secondary then
		for _, side in B.sides do
			tl.at(burst + side[3], function()
				fx:burst(core + u * side[1] + normal * (B.size * side[2] * 0.22), B.size * side[2], B.life * 0.9)
			end)
		end
	end
	local start = burst + B.life * 0.35
	for time = start, start + Re.seconds, Re.every do
		tl.at(time, function() -- residual combustion: small tongues licking up from the ground, thinning out
			local left = 1 - (time - start) / Re.seconds
			if rng:NextNumber() > left * 0.9 + 0.1 then
				return
			end
			local spin, r = rng:NextNumber() * TAU, Re.radius * math.sqrt(rng:NextNumber())
			local at = ground + (u * math.cos(spin) + v * math.sin(spin)) * r
			fx:tongues(at, normal, 1, { size = Re.size * (0.6 + 0.4 * left), cone = 10, speed = { 3, 6 }, life = Re.life, drag = 1, rise = 2 })
		end)
	end
	tl.at(start + Re.seconds * 0.3, function()
		fx:soot(core, Re.soot)
	end)
	return Scenes.estimate(P)
end

function Scenes.estimate(P: any, flight: number?): number
	if P.kind == "Projectile" then
		local I = P.impact
		return P.charge.seconds + (flight or P.demoRange / P.speed) + math.max(I.life, I.fade) + PARTICLE_TAIL
	elseif P.kind == "Stream" then
		return P.open + P.hold + math.max(P.outer.life[2], P.ends.life, P.glow.fade) + PARTICLE_TAIL
	end
	return P.gather.seconds + P.burst.life * 0.35 + P.residual.seconds + math.max(P.residual.life[2], 1.4) + PARTICLE_TAIL
end

return Scenes
