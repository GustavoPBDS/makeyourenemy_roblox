-- Light kit: the three studies, composed from the Wind ribbons (Wind/WindRibbon: tapered camera-facing
-- polylines, pooled) drawing LightRay / LightBeam, and LightFx (stars, rings, pulses, sparkles, one light).
-- Each play runs on one timeline, a job of the shared kit driver; every ray is redrawn on 24 drawings per
-- second (stepped, never smooth). Hierarchy: the core (stars, the beam body) is the brightest and the only
-- wide thing; the structures (rays, arcs, rings) are thin; the residual light is one PointLight and sparkles.
-- Rhythm (knowledge/Light.md): opens in 1-2 drawings, holds, closes by thinning, ends as sparse dots.
--   Scenes[kind](play) -> seconds    play: parent, scope, preset, tier, rng, origin, aim, target, raycast
--   Scenes.estimate(preset) -> seconds
--   Scenes.driver                    the shared heartbeat (Vfx/KitDriver)
local KitDriver = require(script.Parent.Parent.KitDriver)
local Ribbon = require(script.Parent.Parent.Wind.WindRibbon)
local Fx = require(script.Parent.LightFx)

local Scenes = {}

local driver = KitDriver.new()
Scenes.driver = driver

local WHITE = Color3.new(1, 1, 1) -- the strips carry their tones
local FLOOR_PROBE = 40
local TARGET_DEPTH = 1 -- a projectile stops this far before the target's centre
local PARTICLE_TAIL = 0.6 -- the last sparkles die out after the last drawing
local GAP = 50 -- degrees left open in a drawn ring: light rings are arcs, never a closed neon circle
local FADE_STEPS = 4 -- the residual light goes down in steps too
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

local function count(n: number, share: number): number
	return math.max(1, math.floor(n * share + 0.5))
end

local function segments(play: any, n: number): number
	return math.max(2, math.floor(n * play.tier.segments + 0.5))
end

local envelopes: { [string]: { number } } = {}
local function envelope(n: number, peak: number, power: number): { number }
	local key = n .. ":" .. peak .. ":" .. power
	local found = envelopes[key]
	if not found then
		found = Ribbon.taper(n, peak, power)
		envelopes[key] = found
	end
	return found
end

local function timeline(play: any)
	local tl = { events = {}, jobs = {}, ribbons = {} }
	local fps = play.preset.fps
	local clock = 0

	function tl.at(time: number, fn: () -> ())
		table.insert(tl.events, { time = time, fn = fn })
	end

	-- fn(drawn) -> true when finished; `drawn` = the clock on the last drawing (1 / fps steps)
	function tl.every(fn: (number) -> boolean)
		table.insert(tl.jobs, fn)
	end

	function tl.ribbon(holder: BasePart, spec: { [string]: any }, look: { [string]: any }?): any
		Fx.ready(spec.texture) -- an unpublished strip is said once (and draws nothing)
		local ribbon = Ribbon.new(holder, look or play.preset, spec)
		table.insert(tl.ribbons, ribbon)
		return ribbon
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
		local drawn = math.floor(clock * fps) / fps
		for index = #tl.jobs, 1, -1 do
			if tl.jobs[index](drawn) then
				table.remove(tl.jobs, index)
			end
		end
		return false
	end)
	play.scope:add(stop)
	play.scope:add(function()
		for _, ribbon in tl.ribbons do
			ribbon:destroy()
		end
	end)
	return tl
end

local function floor(play: any, position: Vector3, fallbackY: number): (Vector3, Vector3)
	local hit = workspace:Raycast(position + Vector3.yAxis * 3, Vector3.new(0, -FLOOR_PROBE, 0), play.raycast)
	if hit then
		return hit.Position, hit.Normal
	end
	return Vector3.new(position.X, fallbackY, position.Z), Vector3.yAxis
end

-- Where a projectile or beam stops: the target, else the first surface ahead, else its range (no normal).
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

-- A random direction within `cone` degrees of `axis`.
local function within(rng: Random, axis: Vector3, cone: number): Vector3
	local u, v = tangent(axis)
	local spin, off = rng:NextNumber() * TAU, math.rad(cone) * math.sqrt(rng:NextNumber())
	return (axis * math.cos(off) + (u * math.cos(spin) + v * math.sin(spin)) * math.sin(off)).Unit
end

-- One straight ray from a to b: `n` segments, widest at `peak` (0..1 from a), sharp at both tips; `bend` bows
-- its middle (thin curved lines read as drawn, Frieren LD-03).
local function drawRay(ribbon: any, a: Vector3, b: Vector3, width: number, n: number, peak: number, alpha: number, bend: Vector3?)
	local shape = envelope(n, peak, 0.6)
	local points, widths, alphas = table.create(n + 1), table.create(n + 1), table.create(n + 1)
	for k = 0, n do
		local s = k / n
		local p = a:Lerp(b, s)
		if bend then
			p += bend * math.sin(math.pi * s)
		end
		points[k + 1] = p
		widths[k + 1] = width * shape[k + 1]
		alphas[k + 1] = alpha
	end
	ribbon:set(points, widths, alphas)
end

-- Rays closing on a point: each starts out at `radius`, slides in and shortens to nothing, slightly bowed.
local function converge(play: any, tl: any, fx: any, center: Vector3, dirs: { Vector3 }, radius: number, width: number, seconds: number)
	local n = segments(play, 4)
	for index, d in dirs do
		local ribbon = tl.ribbon(fx.holder, { texture = "LightRay", color = WHITE })
		local bend = tangent(d) * (radius * 0.12 * (if index % 2 == 0 then 1 else -1))
		local start = (index - 1) / #dirs * seconds * 0.35
		local life = seconds * 0.65
		tl.every(function(clock: number): boolean
			local t = (clock - start) / life
			if t < 0 then
				return false
			elseif t >= 1 then
				ribbon:hide()
				return true
			end
			drawRay(ribbon, center + d * (radius * (1 - 0.8 * t)), center + d * (radius * 0.55 * (1 - t)), width * (1 - 0.5 * t), n, 0.65, 0.15 * (1 - t), bend * (1 - t))
			return false
		end)
	end
end

-- A ring drawn as an open arc in the plane (u, v), its radius going from r[1] to r[2] while it turns.
local function closing(play: any, tl: any, fx: any, center: Vector3, u: Vector3, v: Vector3, r: { number }, width: number, seconds: number, spin: number)
	local ribbon = tl.ribbon(fx.holder, { texture = "LightRay", color = WHITE, zOffset = 0.5 })
	local n = segments(play, 14)
	local shape = envelope(n, 0.5, 0.35)
	local from = play.rng:NextNumber() * 360
	local widths, alphas = table.create(n + 1), table.create(n + 1)
	tl.every(function(clock: number): boolean
		local t = clock / seconds
		if t >= 1 then
			ribbon:hide()
			return true
		end
		local a = from + spin * t
		for k = 1, n + 1 do
			widths[k] = width * shape[k]
			alphas[k] = 0.1 + 0.5 * t * t
		end
		ribbon:set(Ribbon.arc(center, u, v, r[1] + (r[2] - r[1]) * t, 1, a, a + 360 - GAP, n), widths, alphas)
		return false
	end)
end

-- Short rays thrown off a point within `cone` of `axis`: they shoot out in 2 drawings, then thin out while
-- their inner end slides outward (the light leaves the point; nothing explodes).
local function thrown(play: any, tl: any, fx: any, at: Vector3, axis: Vector3, cone: number, n: number, lengths: { number }, width: number, start: number, seconds: number)
	local seg = segments(play, 3)
	local rng = play.rng
	for _ = 1, n do
		local d = within(rng, axis, cone)
		local length = lengths[1] + (lengths[2] - lengths[1]) * rng:NextNumber()
		local ribbon = tl.ribbon(fx.holder, { texture = "LightRay", color = WHITE, zOffset = 1 })
		tl.every(function(clock: number): boolean
			local t = (clock - start) / seconds
			if t < 0 then
				return false
			elseif t >= 1 then
				ribbon:hide()
				return true
			end
			local out = stepped(t / 0.3, 2)
			local leave = math.max(0, (t - 0.35) / 0.65)
			drawRay(ribbon, at + d * (0.3 + length * 0.8 * leave), at + d * (0.3 + length * out), width * (1 - leave), seg, 0.25, 0)
			return false
		end)
	end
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

-- Directions around `axis` (one per ray), evenly spread with a little jitter, leaning by `lean` along it.
local function around(rng: Random, axis: Vector3, n: number, lean: { number }): { Vector3 }
	local u, v = tangent(axis)
	local dirs = {}
	for k = 1, n do
		local a = (k - 1 + rng:NextNumber() * 0.6) / n * TAU
		local along = lean[1] + (lean[2] - lean[1]) * rng:NextNumber()
		dirs[k] = (u * math.cos(a) + v * math.sin(a) + axis * along).Unit
	end
	return dirs
end

-- A: concentration on the hand, a fast point with a sharp trail, an exact impact.
function Scenes.Projectile(play: any): number
	local P, rng = play.preset, play.rng
	local C, H, TR, I = P.charge, P.head, P.trail, P.impact
	local forward = aimOf(play)
	local u, v = tangent(forward)
	local hand = play.origin
	local fx = Fx.new(play.scope, play.parent, hand, play.tier, P)
	local tl = timeline(play)

	converge(play, tl, fx, hand, around(rng, forward, count(C.rays, play.tier.rays), { -0.3, 0.4 }), C.radius, C.width, C.seconds)
	closing(play, tl, fx, hand, u, v, C.ring, C.width * 0.8, C.seconds, 90)
	tl.at(C.seconds * 0.55, function()
		fx:star(hand, C.star, C.seconds * 0.45 + 0.1)
	end)

	local launch = C.seconds
	local travel, normal = reach(play, hand, forward, P.demoRange)
	local flight = travel / P.speed
	local hit = hand + forward * travel
	local trail = tl.ribbon(fx.holder, { texture = "LightRay", color = WHITE, zOffset = 1 })
	local echoes = {}
	if play.tier.secondary then
		for k = 1, TR.echoes do
			echoes[k] = tl.ribbon(fx.holder, { texture = "LightRay", color = WHITE, zOffset = 0.5 })
		end
	end
	local n, ne = segments(play, TR.segments), segments(play, 10)
	local echoShape = envelope(ne, 0.3, 0.6)
	local stars = -1
	tl.every(function(clock: number): boolean
		local t = clock - launch
		if t < 0 then
			return false
		end
		local head = math.min(t * P.speed, travel)
		local tail = math.clamp(t * P.speed - TR.length, 0, travel)
		if tail >= travel - 1e-3 then -- the tail has caught up with the impact
			trail:hide()
			for _, echo in echoes do
				echo:hide()
			end
			return true
		end
		local front, back = hand + forward * head, hand + forward * tail
		drawRay(trail, front, back, TR.width, n, 0.12, 0)
		local beat = math.floor(t / H.every)
		if t < flight and beat > stars then
			stars = beat
			fx:star(front, H.star, H.life)
		end
		for k, echo in echoes do
			local points, widths, alphas = table.create(ne + 1), table.create(ne + 1), table.create(ne + 1)
			for i = 0, ne do
				local s = i / ne
				local phase = s * TR.turns * TAU + k * math.pi + t * 12
				points[i + 1] = front:Lerp(back, s) + (u * math.cos(phase) + v * math.sin(phase)) * (TR.echoRadius * math.sin(math.pi * s))
				widths[i + 1] = TR.echoWidth * echoShape[i + 1]
				alphas[i + 1] = 0.2
			end
			echo:set(points, widths, alphas)
		end
		return false
	end)

	tl.at(launch + flight, function()
		if not normal then -- ran out of range: the point just closes
			fx:star(hit, H.star * 1.4, I.starLife * 0.6)
			return
		end
		fx:star(hit + normal * 0.3, I.star, I.starLife)
		fx:ring(hit + normal * 0.08, I.ring, I.ringLife, normal)
		fx:motes(hit, normal, I.motes, 60, { 6, 12 })
		fadeLight(tl, fx:light(hit + normal * 1.5, I.flash, I.ring * 2), launch + flight, I.flashFade, I.flash)
		thrown(play, tl, fx, hit, normal, 80, count(I.rays, play.tier.rays), I.rayLength, I.rayWidth, launch + flight, I.raySeconds)
	end)
	return Scenes.estimate(P, flight)
end

-- B: rays converge, a structured beam holds, the light is thrown back where it hits, the beam thins to dots.
function Scenes.Beam(play: any): number
	local P, rng = play.preset, play.rng
	local Pr, Bm, Ar, Pu, I, E = P.prepare, P.beam, P.arcs, P.pulses, P.impact, P.ending
	local forward = aimOf(play)
	local u, v = tangent(forward)
	local hand = play.origin
	local fx = Fx.new(play.scope, play.parent, hand, play.tier, P)
	local tl = timeline(play)

	converge(play, tl, fx, hand, around(rng, forward, count(Pr.rays, play.tier.rays), { -0.7, 0.1 }), Pr.radius, Pr.width, Pr.seconds)
	closing(play, tl, fx, hand + forward * 0.4, u, v, Pr.ring, Pr.width, Pr.seconds, 120)
	tl.at(Pr.seconds - 0.12, function()
		fx:star(hand, Pr.star, 0.3)
	end)

	local open = Pr.seconds
	local close = open + Bm.open + Bm.hold
	local finish = close + Bm.close
	local length, normal = reach(play, hand, forward, P.demoRange)
	local hit = hand + forward * length
	local look = { textureLength = Bm.textureLength, lightEmission = P.lightEmission, reserve = P.reserve }
	local beam = tl.ribbon(fx.holder, { texture = "LightBeam", color = WHITE, speed = Bm.flow, zOffset = 0.5 }, look)
	local arcs = {}
	if play.tier.secondary then
		for k = 1, Ar.count do
			arcs[k] = tl.ribbon(fx.holder, { texture = "LightRay", color = WHITE, zOffset = 1 })
		end
	end
	local nb, na = segments(play, 6), segments(play, Ar.segments)
	local arcShape = envelope(na, 0.5, 0.5)
	tl.every(function(clock: number): boolean
		if clock < open then
			return false
		elseif clock >= finish then
			beam:hide()
			for _, arc in arcs do
				arc:hide()
			end
			return true
		end
		local size = if clock < open + Bm.open then stepped((clock - open) / Bm.open, 2) elseif clock < close then 1 else 1 - stepped((clock - close) / Bm.close, 3)
		local points, widths, alphas = table.create(nb + 1), table.create(nb + 1), table.create(nb + 1)
		for k = 0, nb do
			local s = k / nb
			points[k + 1] = hand:Lerp(hit, s)
			widths[k + 1] = (Bm.width[1] + (Bm.width[2] - Bm.width[1]) * s) * size * (if k == 0 then 0.5 else 1)
			alphas[k + 1] = 0
		end
		beam:set(points, widths, alphas)
		for k, arc in arcs do -- short helices travelling along the beam (highlights wrapped like tape, Yoshida p.196)
			local span = math.min(Ar.span, length)
			local x = ((clock - open) * Ar.speed + (k - 1) * length / Ar.count) % math.max(length - span, 1e-3)
			local ap, aw, aa = table.create(na + 1), table.create(na + 1), table.create(na + 1)
			for i = 0, na do
				local s = i / na
				local phase = s * Ar.turns * TAU + k * math.pi
				ap[i + 1] = hand + forward * (x + span * s) + (u * math.cos(phase) + v * math.sin(phase)) * (Ar.radius * size)
				aw[i + 1] = Ar.width * size * arcShape[i + 1]
				aa[i + 1] = 0.15
			end
			arc:set(ap, aw, aa)
		end
		return false
	end)
	local pulseLife = math.min(Pu.life, length / Pu.speed)
	for time = open + Bm.open, close - pulseLife * 0.5, Pu.every do
		tl.at(time, function()
			fx:pulse(hand + forward, forward, Pu.size, pulseLife, Pu.speed)
		end)
	end

	if normal then
		local back = forward - normal * (2 * forward:Dot(normal))
		back = if back.Magnitude > 1e-3 then back.Unit else normal
		tl.at(open + Bm.open, function()
			fadeLight(tl, fx:light(hit + normal * 1.5, I.flash, 12), close, Bm.close + 0.2, I.flash)
		end)
		for time = open + Bm.open, close, I.every do
			tl.at(time, function()
				fx:star(hit + normal * 0.3, I.star, I.every * 1.6)
				fx:motes(hit, back, I.motes, 35, { 8, 14 })
				thrown(play, tl, fx, hit, back, I.cone, count(I.rays, play.tier.rays), I.rayLength, I.rayWidth, time, I.every * 1.2)
			end)
		end
		for time = open + Bm.open, close, I.ringEvery do
			tl.at(time, function()
				fx:ring(hit + normal * 0.08, I.ring, 0.35, normal)
			end)
		end
	end
	tl.at(close + Bm.close * 0.5, function() -- the beam ends as a line of sparse sparkles, then nothing
		for _ = 1, count(E.motes, play.tier.particles) do
			fx:motes(hand:Lerp(hit, rng:NextNumber()), forward, 1, 20, { 0.5, 1.5 }, 0, true)
		end
	end)
	return Scenes.estimate(P)
end

-- C: hard concentration above the ground, a short flash, divergent rays, waves on the ground, layered ending.
function Scenes.Expansion(play: any): number
	local P, rng = play.preset, play.rng
	local G, F, R, M, Re = P.gather, P.flash, P.rays, P.motes, P.residual
	local ground, normal = floor(play, play.origin, play.origin.Y - 3)
	local core = ground + normal * P.height
	local u, v = tangent(normal)
	local fx = Fx.new(play.scope, play.parent, core, play.tier, P)
	local tl = timeline(play)

	converge(play, tl, fx, core, around(rng, normal, count(G.rays, play.tier.rays), { -0.3, 1.2 }), G.radius, G.width, G.seconds)
	closing(play, tl, fx, ground + normal * 0.15, u, v, G.ring, G.width, G.seconds, 120)
	local gathered, bursts = count(G.motes, play.tier.particles), 6
	for b = 0, bursts - 1 do
		tl.at(b * G.seconds * 0.8 / bursts, function()
			for _ = 1, math.ceil(gathered / bursts) do
				local from = core + within(rng, normal, 100) * (G.radius * 0.9)
				fx:motes(from, core - from, 1, 4, { G.radius, G.radius * 1.4 }, 0, true)
			end
		end)
	end
	tl.at(G.seconds * 0.5, function()
		fx:star(core, G.star, G.seconds * 0.5)
	end)

	local burst = G.seconds
	tl.at(burst, function()
		fx:star(core, F.star, F.life)
		fx:motes(core, normal, M.burst, M.spread, M.speed)
		fadeLight(tl, fx:light(core, F.light, F.range), burst + 0.1, F.fade, F.light)
	end)
	local nr = segments(play, 4)
	for k, d in around(rng, normal, count(R.count, play.tier.rays), { -0.1, 0.7 }) do
		local long = k % 2 == 1
		local span = if long then R.long else R.short
		local length = span[1] + (span[2] - span[1]) * rng:NextNumber()
		local width = if long then R.width[1] else R.width[2]
		local ribbon = tl.ribbon(fx.holder, { texture = "LightRay", color = WHITE, zOffset = 1 })
		tl.every(function(clock: number): boolean
			local t = clock - burst
			if t < 0 then
				return false
			end
			local thin = math.max(0, (t - R.open - R.hold) / R.thin)
			if thin >= 1 then
				ribbon:hide()
				return true
			end
			local out = stepped(t / R.open, 2)
			drawRay(ribbon, core + d * (0.4 + length * R.slide * thin), core + d * (0.4 + length * out), width * (1 - stepped(thin, 4)), nr, 0.15, 0)
			return false
		end)
	end
	for _, W in P.waves do
		if not W.secondary or play.tier.secondary then
			tl.at(burst + W.at, function()
				fx:ring(ground + normal * 0.1, W.size, W.life, normal)
			end)
		end
	end
	local rising, steps = count(M.rising, play.tier.particles), 6
	for b = 0, steps - 1 do
		tl.at(burst + 0.2 + b * M.riseFor / steps, function()
			for _ = 1, math.ceil(rising / steps) do
				local spin, r = rng:NextNumber() * TAU, P.waves[1].size * 0.35 * math.sqrt(rng:NextNumber())
				fx:motes(ground + (u * math.cos(spin) + v * math.sin(spin)) * r, normal, 1, 15, { 1, 3 }, 2.5, true)
			end
		end)
	end
	tl.at(burst + Re.at, function()
		fx:star(core, Re.star, Re.life)
	end)
	return Scenes.estimate(P)
end

function Scenes.estimate(P: any, flight: number?): number
	if P.kind == "Projectile" then
		local I = P.impact
		return P.charge.seconds + (flight or P.demoRange / P.speed) + math.max(I.raySeconds, I.ringLife, I.starLife, I.flashFade) + PARTICLE_TAIL
	elseif P.kind == "Beam" then
		return P.prepare.seconds + P.beam.open + P.beam.hold + P.beam.close + P.ending.life + PARTICLE_TAIL
	end
	local lasting = math.max(P.rays.open + P.rays.hold + P.rays.thin, P.flash.fade + 0.1, P.residual.at + P.residual.life, 0.2 + P.motes.riseFor)
	for _, W in P.waves do
		lasting = math.max(lasting, W.at + W.life)
	end
	return P.gather.seconds + lasting + PARTICLE_TAIL
end

return Scenes
