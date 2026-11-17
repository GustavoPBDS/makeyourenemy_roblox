-- Darkness kit: the three studies, composed from DarknessMass (lobed masses on GUI canvases), DarknessTendril
-- (writhing tapered ribbons) and DarknessFx (flecks and dark lines pulled inward). Each play runs on one timeline,
-- a job of the shared kit driver (Vfx/KitDriver). Rhythm (knowledge/Darkness.md): slow and heavy, a pause before
-- acting, everything pulled in; masses boil on threes, tendrils move on twos, bursts go on ones; dissipation is
-- retraction, fragmentation and loss of density, never an outward explosion that stays.
--   Scenes[kind](play) -> seconds    play: parent, scope, preset, tier, rng, origin, aim, target, raycast
--   Scenes.estimate(preset) -> seconds
--   Scenes.driver                    the shared heartbeat
local KitDriver = require(script.Parent.Parent.KitDriver)
local Mass = require(script.Parent.DarknessMass)
local Tendril = require(script.Parent.DarknessTendril)
local Fx = require(script.Parent.DarknessFx)

local Scenes = {}

local driver = KitDriver.new()
Scenes.driver = driver

local FLOOR_PROBE = 40
local ROOT_HEIGHT = 3
local TARGET_DEPTH = 1 -- a projectile stops this far before the target's centre
local UP = Vector3.yAxis
local TAU = math.pi * 2

local function stepped(t: number, steps: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return math.ceil(t * steps) / steps
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function count(n: number, share: number): number
	return math.max(1, math.floor(n * share + 0.5))
end

local function pick(range: { number }, rng: Random): number
	return range[1] + (range[2] - range[1]) * rng:NextNumber()
end

local function tangent(normal: Vector3): (Vector3, Vector3)
	local reference = if math.abs(normal.Y) < 0.95 then UP else Vector3.xAxis
	local u = normal:Cross(reference).Unit
	return u, normal:Cross(u).Unit
end

-- Calls back only when a held drawing changes: the masses and tendrils are redrawn on steps, not every frame.
local function stepper(fps: number): (number) -> number?
	local last = nil
	return function(clock: number): number?
		local k = math.floor(clock * fps)
		if k ~= last then
			last = k
			return k
		end
		return nil
	end
end

local function timeline(play: any)
	local tl = { events = {}, jobs = {}, owned = {} }
	local clock = 0

	function tl.at(time: number, fn: () -> ())
		table.insert(tl.events, { time = time, fn = fn })
	end

	-- fn(clock) -> true when finished
	function tl.every(fn: (number) -> boolean)
		table.insert(tl.jobs, fn)
	end

	-- masses and tendrils: destroyed with the play (their canvases and Beams go back to the reserves)
	function tl.own(item: any): any
		table.insert(tl.owned, item)
		return item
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
		for index = #tl.jobs, 1, -1 do
			if tl.jobs[index](clock) then
				table.remove(tl.jobs, index)
			end
		end
		return false
	end)
	play.scope:add(stop)
	play.scope:add(function()
		for _, item in tl.owned do
			item:destroy()
		end
	end)
	return tl
end

local function floor(play: any, position: Vector3, fallbackY: number): (Vector3, Vector3)
	local hit = workspace:Raycast(position + UP * 3, Vector3.new(0, -FLOOR_PROBE, 0), play.raycast)
	if hit then
		return hit.Position, hit.Normal
	end
	return Vector3.new(position.X, fallbackY, position.Z), UP
end

-- Where a projectile stops: the target, else the first surface ahead, else the end of its range (no normal).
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

local function flatAim(play: any): Vector3
	local flat = Vector3.new(play.aim.X - play.origin.X, 0, play.aim.Z - play.origin.Z)
	return if flat.Magnitude > 0.5 then flat.Unit else Vector3.zAxis
end

-- A direction as seen on the screen, in the canvas axes of a BillboardGui (x right, y down): where the back
-- lobes of a moving mass smear to, and how much of the motion is across the screen (0 = straight at the camera).
local function screenTrail(direction: Vector3): (Vector2, number)
	local camera = workspace.CurrentCamera
	if not camera or direction.Magnitude < 1e-6 then
		return Vector2.new(-1, 0), 0
	end
	local x = direction.Unit:Dot(camera.CFrame.RightVector)
	local y = -direction.Unit:Dot(camera.CFrame.UpVector)
	local m = math.sqrt(x * x + y * y)
	if m < 1e-3 then
		return Vector2.new(-1, 0), 0
	end
	return Vector2.new(-x / m, -y / m), math.min(m, 1)
end

-- A: shadow projectile ---------------------------------------------------------------------------------------
function Scenes.Bolt(play: any): number
	local P, tier, look, rng = play.preset, play.tier, play.preset, play.rng
	local I = P.impact
	local origin: Vector3 = play.origin
	local toAim = play.aim - origin
	local forward = if toAim.Magnitude > 0.5 then toAim.Unit else Vector3.zAxis
	local travel, normal = reach(play, origin, forward, P.demoRange)
	local launch = P.charge.time + P.pause
	local hit = launch + travel / P.speed
	local retractStart = I.expand.time + I.hold
	local finish = retractStart + I.retract.time
	local impact = origin + forward * travel
	local hitNormal = normal or -forward

	local fx = Fx.new(play.scope, play.parent, origin, tier, look)
	local tl = timeline(play)
	local orb = tl.own(Mass.billboard(fx, P.span, Mass.layout(rng, tier.lobes, "orb")))
	orb:place(origin)

	-- three tendrils swimming behind, each on its own side and plane, of uneven length
	local right = forward:Cross(if math.abs(forward.Y) < 0.95 then UP else Vector3.xAxis).Unit
	local up = right:Cross(forward)
	local T = P.tendrils
	local trailing = {}
	local n = count(T.count, tier.tendrils)
	for j = 1, n do
		local angle = (j - 1) / n * TAU + rng:NextNumber() * 0.8
		table.insert(trailing, {
			tendril = tl.own(Tendril.new(fx, { width = T.width * (0.8 + 0.4 * rng:NextNumber()), segments = T.segments, wave = T.wave, anchored = true, peak = 0.12, roll = angle, seed = rng:NextNumber() * 10 })),
			radial = right * math.cos(angle) + up * math.sin(angle),
			length = pick(T.length, rng),
		})
	end
	local function drawTrailing(head: Vector3, waveClock: number, grow: number, step: number)
		for _, item in trailing do
			local L = item.length
			item.tendril:spine({
				head + item.radial * T.root,
				head - forward * (L * 0.5) + item.radial * (T.root + T.fan * 0.5),
				head - forward * L + item.radial * (T.root + T.fan),
			})
			item.tendril:draw(waveClock, 0, grow, 0, step)
		end
	end

	local C = P.charge.converge
	tl.at(0, function()
		fx:converge(origin, C.radius, C.flecks, C.lines, C.time)
	end)

	-- gathering at the hand, the pause, the flight
	local boilStep, moveStep = stepper(look.fps.boil), stepper(look.fps.move)
	tl.every(function(clock: number): boolean
		if clock >= hit then
			return true
		end
		if clock < launch then
			local k = boilStep(clock)
			if k then
				local p = stepped(clock / P.charge.time, P.charge.steps)
				orb:draw({ radius = P.radius, spread = lerp(P.charge.spread, 1, p), grow = lerp(P.charge.grow, 1, p), alpha = lerp(0.45, 1, p), rim = lerp(0.4, 1, p), boil = k, lobes = tier.lobes })
			end
			return false
		end
		local age = clock - launch
		local head = origin + forward * (age * P.speed)
		orb:place(head)
		local k = moveStep(clock)
		if k then
			local trailDir, amount = screenTrail(forward)
			orb:draw({ radius = P.radius, trail = amount * P.trail, trailDir = trailDir, boil = math.floor(clock * look.fps.boil) })
		end
		local held = math.floor(clock * look.fps.move)
		drawTrailing(head, held / look.fps.move, math.clamp(age / T.grow, 0, 1), held)
		return false
	end)

	-- the contact: expansion on ones, tendrils over the surface and a stain, a hold, then all of it retracts
	local stain, splay = nil, {}
	tl.at(hit, function()
		orb:place(impact)
		fx:burst(impact, normal, I.flecks)
		if normal then
			stain = tl.own(Mass.ground(fx, Mass.surface(impact, normal, look.canvas.lift), I.stain.span, Mass.layout(rng, tier.lobes + 2, "pool")))
		end
		local u, v = tangent(hitNormal)
		local S = I.tendrils
		local m = count(S.count, tier.tendrils)
		for j = 1, m do
			local angle = (j - 1) / m * TAU + (rng:NextNumber() - 0.5) * 0.9
			local dir = u * math.cos(angle) + v * math.sin(angle)
			local curl = hitNormal:Cross(dir).Unit * (if rng:NextNumber() < 0.5 then -S.curl else S.curl)
			local L = pick(S.length, rng)
			local tendril = tl.own(Tendril.new(fx, { width = S.width * (0.8 + 0.4 * rng:NextNumber()), segments = S.segments, wave = S.wave, anchored = true, peak = 0.1, roll = rng:NextNumber() * 3, seed = rng:NextNumber() * 10 }))
			tendril:spine({
				impact + hitNormal * 0.25,
				impact + dir * (L * 0.35) + hitNormal * 0.55,
				impact + dir * (L * 0.7) + hitNormal * 0.35 + curl * 0.4,
				impact + dir * L + hitNormal * 0.1 + curl,
			})
			table.insert(splay, tendril)
		end
	end)
	tl.at(hit + retractStart, function()
		fx:converge(impact, I.converge.radius, I.converge.flecks, I.converge.lines, I.converge.time)
	end)
	local burstStep = stepper(look.fps.burst)
	tl.every(function(clock: number): boolean
		local e = clock - hit
		if e < 0 or not burstStep(clock) then
			return false
		end
		local boil = math.floor(clock * look.fps.boil)
		local held = math.floor(clock * look.fps.move)
		local waveClock = held / look.fps.move
		local open = stepped(e / I.expand.time, 2)
		local back = if e > retractStart then stepped((e - retractStart) / I.retract.time, I.retract.steps) else 0
		drawTrailing(impact, waveClock, math.clamp(1 - e / 0.1, 0, 1), held)
		if back >= 1 then
			orb:hide()
		else
			orb:draw({
				radius = P.radius,
				spread = lerp(lerp(1, I.expand.spread, open), I.retract.spread, back),
				grow = lerp(lerp(1, I.expand.grow, open), I.retract.grow, back),
				alpha = lerp(1, 0.55, back),
				boil = if back > 0 then held else boil,
			})
		end
		local grow = stepped(e / I.tendrils.grow, 3)
		for _, tendril in splay do
			tendril:draw(waveClock, 0, grow * (1 - back), back * 0.6, held)
		end
		if stain then
			stain:draw({ radius = I.stain.radius * lerp(0.45, 1, open) * (1 - back), alpha = lerp(1, 0.6, back), boil = boil })
		end
		return e >= finish
	end)
	return hit + finish + look.particleTail
end

-- B: shadow current ------------------------------------------------------------------------------------------
local function branchSpine(root: Vector3, heading: Vector3, length: number, curl: number): { Vector3 }
	local points = { root }
	local position, direction = root, heading
	for i = 1, 5 do
		direction = CFrame.fromAxisAngle(UP, curl * 0.2 * (i / 5)):VectorToWorldSpace(direction)
		position += direction * (length / 5)
		table.insert(points, position + UP * (0.05 * math.sin(i * 1.3)))
	end
	return points
end

function Scenes.Current(play: any): number
	local P, tier, look, rng = play.preset, play.tier, play.preset, play.rng
	local T, B = P.tendrils, P.branches
	local origin: Vector3 = play.origin
	local fallbackY = origin.Y - ROOT_HEIGHT
	local d = flatAim(play)
	local side = d:Cross(UP).Unit
	local startGround, startNormal = floor(play, origin + d * 1.2, fallbackY)
	local endGround, endNormal = floor(play, if play.target then play.aim else origin + d * P.demoRange, fallbackY)
	local massAt = endGround + UP * P.mass.height

	local fx = Fx.new(play.scope, play.parent, origin, tier, look)
	local tl = timeline(play)
	local casterPool = tl.own(Mass.ground(fx, Mass.surface(startGround, startNormal, look.canvas.lift), P.pools.caster.span, Mass.layout(rng, tier.lobes, "pool")))
	local targetPool = tl.own(Mass.ground(fx, Mass.surface(endGround, endNormal, look.canvas.lift), P.pools.target.span, Mass.layout(rng, tier.lobes + 2, "pool")))
	local gathered = tl.own(Mass.billboard(fx, P.mass.span, Mass.layout(rng, math.max(3, tier.lobes - 2), "orb")))
	gathered:place(massAt)

	-- each current on its own path over the floor (bowed left or right), then climbing around the target
	local currents = {}
	local n = count(T.count, tier.tendrils)
	local base = rng:NextNumber() * TAU
	local lastArrive, firstGround = 0, math.huge
	for j = 1, n do
		local bow = (if n == 1 then 0.4 else lerp(-1, 1, (j - 1) / (n - 1))) * T.bow * (0.75 + 0.5 * rng:NextNumber())
		local phase = rng:NextNumber() * TAU
		local ring = base + (j - 1) / n * TAU
		local ringPoint = endGround + Vector3.new(math.cos(ring), 0, math.sin(ring)) * P.coil.radius
		local points = {}
		for i = 0, T.samples do
			local s = i / T.samples
			local flatPoint = startGround:Lerp(ringPoint, s) + side * (bow * math.sin(math.pi * s) * (1 + 0.25 * math.sin(math.pi * 3 * s + phase)))
			local ground = floor(play, flatPoint, lerp(startGround.Y, endGround.Y, s))
			table.insert(points, ground + UP * T.lift)
		end
		local groundCount = #points
		local turn = if j % 2 == 0 then 1 else -1
		for i = 1, P.coil.samples do
			local u = i / P.coil.samples
			local angle = ring + turn * P.coil.turns * TAU * u
			table.insert(points, endGround + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (P.coil.radius * (1 - 0.2 * u)) + UP * (T.lift + P.coil.height * u))
		end
		local tendril = tl.own(Tendril.new(fx, { width = T.width * (0.85 + 0.3 * rng:NextNumber()), segments = T.segments, wave = T.wave, anchored = true, peak = 0.08, seed = rng:NextNumber() * 10 }))
		tendril:spine(points)
		local groundShare = tendril.lengths[groundCount] / math.max(tendril.total, 1e-3)
		local start = P.emerge * 0.6 + P.stagger * (j - 1)
		lastArrive = math.max(lastArrive, start + tendril.total / P.speed)
		firstGround = math.min(firstGround, start + groundShare * tendril.total / P.speed)
		local branches = {}
		for b = 1, tier.branches do
			local s = (0.2 + 0.5 * rng:NextNumber()) * groundShare
			local sign = if (j + b) % 2 == 0 then 1 else -1
			table.insert(branches, {
				s = s,
				born = start + s * tendril.total / P.speed + 0.04,
				side = sign,
				length = pick(B.length, rng),
				curl = sign * B.curl,
				tendril = tl.own(Tendril.new(fx, { width = B.width, segments = B.segments, wave = B.wave, anchored = true, peak = 0.15, seed = rng:NextNumber() * 10 })),
			})
		end
		table.insert(currents, { tendril = tendril, start = start, branches = branches })
	end
	local gatherAt = math.max(lastArrive - P.mass.gather, firstGround)
	local release = lastArrive + P.hold
	local finish = release + P.release

	tl.at(gatherAt, function()
		fx:converge(massAt, P.converge.radius, P.converge.flecks, P.converge.lines, P.converge.time)
	end)
	tl.at(release, function()
		for _, c in currents do
			c.tendril:detach()
		end
	end)

	local branchLife = B.grow + B.hold + B.retract
	local moveStep = stepper(look.fps.move)
	tl.every(function(clock: number): boolean
		local k = moveStep(clock)
		if not k then
			return false
		end
		if clock >= finish then
			for _, item in { casterPool, targetPool, gathered } do
				item:hide()
			end
			for _, c in currents do
				c.tendril:hide()
				for _, b in c.branches do
					b.tendril:hide()
				end
			end
			return true
		end
		local waveClock = k / look.fps.move
		local boil = math.floor(clock * look.fps.boil)
		local rel = math.clamp((clock - release) / P.release, 0, 1)
		local casterClose = stepped(math.clamp(rel / 0.4, 0, 1), 3)
		casterPool:draw({ radius = P.pools.caster.radius * lerp(0.3, 1, stepped(clock / P.emerge, 3)) * (1 - casterClose), alpha = 1 - 0.4 * casterClose, boil = boil })
		if clock >= firstGround then
			local close = stepped(math.clamp((rel - 0.4) / 0.6, 0, 1), 4)
			targetPool:draw({ radius = P.pools.target.radius * lerp(0.3, 1, stepped((clock - firstGround) / 0.25, 3)) * (1 - close), alpha = 1 - 0.4 * close, boil = boil })
		end
		if clock >= gatherAt then
			local g = stepped((clock - gatherAt) / P.mass.gather, 3)
			gathered:draw({ radius = P.mass.radius, spread = lerp(2.2, 1, g), grow = lerp(0.3, 1, g), alpha = lerp(0.5, 1, g), frag = stepped(rel, 6), boil = boil })
		end
		local from = stepped(rel, 6) * 0.98
		for _, c in currents do
			local to = math.clamp((clock - c.start) * P.speed / c.tendril.total, 0, 1)
			c.tendril:draw(waveClock, from, to, (rel ^ 1.5) * 0.8, k)
			for _, b in c.branches do
				local e = clock - b.born
				if e < 0 then
					continue
				end
				if e >= branchLife or rel > 0 then
					b.tendril:hide()
					continue
				end
				if not b.heading then
					local ahead = c.tendril:point(math.min(b.s + 0.02, 1), 0) - c.tendril:point(b.s, 0)
					local flat = Vector3.new(ahead.X, 0, ahead.Z)
					b.heading = CFrame.fromAxisAngle(UP, b.side * 0.9):VectorToWorldSpace(if flat.Magnitude > 1e-3 then flat.Unit else d)
				end
				b.tendril:spine(branchSpine(c.tendril:point(b.s, waveClock), b.heading, b.length, b.curl))
				local grow = if e < B.grow then stepped(e / B.grow, 3) elseif e < B.grow + B.hold then 1 else 1 - (e - B.grow - B.hold) / B.retract
				b.tendril:draw(waveClock, 0, grow, 0, k)
			end
		end
		return false
	end)
	return finish + look.particleTail
end

-- C: shadow vortex -------------------------------------------------------------------------------------------
function Scenes.Vortex(play: any): number
	local P, tier, look, rng = play.preset, play.tier, play.preset, play.rng
	local S, SAT, BT = P.streams, P.satellites, P.burstTendrils
	local origin: Vector3 = play.origin
	local d = flatAim(play)
	local center, centerNormal = floor(play, if play.target then play.aim else origin + d * P.demoRange, origin.Y - ROOT_HEIGHT)
	local corePosition = center + UP * P.height
	local gatherStart = P.open
	local compressStart = gatherStart + P.gather
	local burstStart = compressStart + P.compress
	local fadeStart = burstStart + P.burst
	local finish = fadeStart + P.fade

	local fx = Fx.new(play.scope, play.parent, center, tier, look)
	local tl = timeline(play)
	local pool = tl.own(Mass.ground(fx, Mass.surface(center, centerNormal, look.canvas.lift), P.pool.span, Mass.layout(rng, tier.lobes + 2, "pool")))
	local core = tl.own(Mass.billboard(fx, P.core.span, Mass.layout(rng, tier.lobes, "orb")))
	core:place(corePosition)

	-- streams spiralling in from far, all turning the same way, at different heights; each one slides along its
	-- spiral and is swallowed by the core, then comes again
	local streams = {}
	local n = count(S.count, tier.tendrils)
	local base = rng:NextNumber() * TAU
	for j = 1, n do
		local angle0 = base + (j - 1) / n * TAU + (rng:NextNumber() - 0.5) * 0.4
		local h0 = lerp(S.heights[1], S.heights[2], (j * 0.618) % 1)
		local points = {}
		for i = 0, S.samples do
			local u = i / S.samples
			local r = S.radius[1] * (S.radius[2] / S.radius[1]) ^ u
			local a = angle0 + S.turns * TAU * u
			table.insert(points, center + Vector3.new(math.cos(a) * r, lerp(h0, P.height, u ^ 1.5), math.sin(a) * r))
		end
		local tendril = tl.own(Tendril.new(fx, { width = S.width * (0.8 + 0.4 * rng:NextNumber()), segments = S.segments, wave = S.wave, anchored = false, peak = 0.72, roll = rng:NextNumber() * 3, seed = rng:NextNumber() * 10 }))
		tendril:spine(points)
		local runs = {}
		for r = 1, S.runs do
			local slot = (P.gather - S.travel) * ((r - 1) / math.max(S.runs - 1, 1))
			table.insert(runs, gatherStart + slot * 0.95 + (j - 1) / n * 0.25 + rng:NextNumber() * 0.08)
		end
		table.insert(streams, { tendril = tendril, runs = runs })
	end

	-- small masses drifting in, faster as they near the core, smeared toward it, swallowed
	local satellites = {}
	local lastPulse = -1
	for k = 1, tier.satellites do
		local mass = tl.own(Mass.billboard(fx, SAT.span, Mass.layout(rng, if tier.lobes <= 4 then 3 else 4, "orb")))
		table.insert(satellites, {
			mass = mass,
			from = pick(SAT.from, rng),
			angle = base + k * 2.4 + rng:NextNumber() * 0.5,
			height = pick(SAT.heights, rng),
			start = gatherStart + (k - 1) / tier.satellites * P.gather * 0.45,
		})
	end
	local function satellitePosition(item: any, e: number): Vector3
		local r = item.from * (1 - e)
		local a = item.angle + 1.6 * math.pi * e
		return center + Vector3.new(math.cos(a) * r, lerp(item.height, P.height, e), math.sin(a) * r)
	end

	local burst = {}
	tl.at(gatherStart, function()
		fx:converge(corePosition, P.converge.radius, P.converge.flecks, P.converge.lines, P.converge.time)
	end)
	tl.at(gatherStart + P.gather * 0.5, function()
		fx:converge(corePosition, P.converge.radius * 0.8, P.converge.flecks * 0.5, P.converge.lines * 0.5, P.converge.time)
	end)
	tl.at(burstStart, function()
		fx:burst(corePosition, nil, P.burstFlecks)
		local m = count(BT.count, tier.tendrils)
		for j = 1, m do
			local angle = (j - 1) / m * TAU + rng:NextNumber() * 0.6
			local dir = Vector3.new(math.cos(angle), 0.25 + 0.3 * rng:NextNumber(), math.sin(angle)).Unit
			local L = pick(BT.length, rng)
			local tendril = tl.own(Tendril.new(fx, { width = BT.width * (0.8 + 0.4 * rng:NextNumber()), segments = BT.segments, wave = BT.wave, anchored = true, peak = 0.1, roll = rng:NextNumber() * 3, seed = rng:NextNumber() * 10 }))
			tendril:spine({ corePosition, corePosition + dir * (L * 0.4), corePosition + dir * (L * 0.75) - UP * (BT.droop * 0.4), corePosition + dir * L - UP * BT.droop })
			table.insert(burst, tendril)
		end
	end)
	tl.at(fadeStart, function()
		fx:converge(corePosition, P.residue.radius, P.residue.flecks, 0, P.residue.time)
	end)

	local colors = look.colors
	local function coreShape(clock: number): { [string]: any }
		if clock < gatherStart then
			local o = stepped(clock / P.open, 3)
			return { radius = P.core.radius, spread = 2.6, grow = lerp(0.1, 0.2, o), alpha = lerp(0.2, 0.45, o), rim = 0.5, boil = math.floor(clock * look.fps.boil) }
		elseif clock < compressStart then
			local g = stepped((clock - gatherStart) / P.gather, 8)
			local pulse = if clock - lastPulse < 1 / look.fps.boil then 0.14 else 0
			return { radius = P.core.radius, spread = lerp(2.6, 1, g), grow = lerp(0.2, 1, g) + pulse, alpha = lerp(0.45, 1, g), rim = lerp(0.5, 1, g), boil = math.floor(clock * look.fps.boil) }
		elseif clock < burstStart then
			local c = stepped((clock - compressStart) / P.compress, 4)
			return { radius = P.core.radius * lerp(1, P.core.compress, c), spread = lerp(1, 0.55, c), rimColor = if c >= 0.5 then colors.rimHot else nil, boil = math.floor(clock * look.fps.move) }
		elseif clock < fadeStart then
			local b = stepped((clock - burstStart) / P.burst, 2)
			return { radius = P.core.radius * lerp(P.core.compress, 1.15, b), spread = lerp(0.55, P.core.spread, b), grow = lerp(1, 1.3, b), boil = math.floor(clock * look.fps.burst) }
		end
		local f = stepped((clock - fadeStart) / P.fade, 8)
		return { radius = P.core.radius * 1.15, spread = P.core.spread, grow = 1.3, frag = f, alpha = 1 - 0.3 * f, boil = math.floor(clock * look.fps.boil) }
	end
	local function poolShape(clock: number): { [string]: any }
		local radius, alpha = 1, 1
		if clock < gatherStart then
			radius = lerp(0.15, 1, stepped(clock / P.open, 4))
		elseif clock >= fadeStart then
			local f = stepped((clock - fadeStart) / P.fade, 5)
			radius, alpha = 1.35 * (1 - f), 1 - 0.4 * f
		elseif clock >= burstStart then
			radius = lerp(0.82, 1.35, stepped((clock - burstStart) / P.burst, 2))
		elseif clock >= compressStart then
			radius = lerp(1, 0.82, stepped((clock - compressStart) / P.compress, 4))
		end
		local swirl = P.pool.swirl * clock + P.pool.spin * math.max(0, clock - gatherStart) ^ 2
		return { radius = P.pool.radius * radius, alpha = alpha, swirl = swirl, boil = math.floor(clock * look.fps.boil) }
	end

	local burstStep, boilStep = stepper(look.fps.burst), stepper(look.fps.boil)
	tl.every(function(clock: number): boolean
		-- satellites follow their path every frame (smooth), redraw on held drawings
		local boilChanged = boilStep(clock)
		for _, item in satellites do
			if item.gone then
				continue
			end
			local u = (clock - item.start) / SAT.travel
			if u < 0 then
				continue
			end
			if u >= 1 then
				item.gone = true
				item.mass:hide()
				lastPulse = clock
				continue
			end
			local e = u ^ 1.6
			local position = satellitePosition(item, e)
			item.mass:place(position)
			if boilChanged or not item.drawn then
				item.drawn = true
				local trailDir, amount = screenTrail(position - satellitePosition(item, math.max(e - 0.05, 0)))
				item.mass:draw({ radius = lerp(SAT.radius, 0.18, e), alpha = lerp(0.85, 1, e), trail = amount * 0.7, trailDir = trailDir, boil = math.floor(clock * look.fps.boil) })
			end
		end
		if not burstStep(clock) then
			return false
		end
		if clock >= finish then
			core:hide()
			pool:hide()
			for _, s in streams do
				s.tendril:hide()
			end
			for _, tendril in burst do
				tendril:hide()
			end
			return true
		end
		local held = math.floor(clock * look.fps.move)
		local waveClock = held / look.fps.move
		core:draw(coreShape(clock))
		if boilChanged then
			pool:draw(poolShape(clock))
		end
		for _, s in streams do
			local q = nil
			for _, start in s.runs do
				local t = (clock - start) / S.travel
				if t >= 0 and t <= 1 and clock < burstStart then
					q = t
				end
			end
			if q then
				local head = q * (1 + S.length)
				s.tendril:draw(waveClock, math.clamp(head - S.length, 0, 1), math.min(head, 1), 0, held)
			else
				s.tendril:hide()
			end
		end
		for _, tendril in burst do
			local e = clock - burstStart
			local back = math.clamp((clock - fadeStart) / BT.retract, 0, 1)
			tendril:draw(waveClock, 0, if e < BT.grow then stepped(e / BT.grow, 2) else 1 - back, back * 0.5, held)
		end
		return false
	end)
	return finish + look.particleTail
end

function Scenes.estimate(P: any): number
	if P.kind == "Bolt" then
		local I = P.impact
		return P.charge.time + P.pause + P.demoRange / P.speed + I.expand.time + I.hold + I.retract.time + P.particleTail
	elseif P.kind == "Current" then
		local coil = math.sqrt((P.coil.turns * TAU * P.coil.radius * 0.9) ^ 2 + P.coil.height ^ 2)
		return P.emerge * 0.6 + P.stagger * (P.tendrils.count - 1) + (P.demoRange * 1.15 + coil) / P.speed + P.hold + P.release + P.particleTail
	end
	return P.open + P.gather + P.compress + P.burst + P.fade + P.particleTail
end

return Scenes
