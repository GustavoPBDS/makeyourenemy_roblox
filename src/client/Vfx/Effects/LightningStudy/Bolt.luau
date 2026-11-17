--!strict
-- Lightning study: the procedural discharge as geometry (no instances here). Port of the approved
-- generator of iteration 2 (assets/Lightning/prototype/v2/bolt2.py), with the owner's corrections:
--   - the first stretch from the hand is short and turns early (it was too straight);
--   - knots have shoulders (pinch - shoulder - peak - shoulder - pinch), not sharp triangles;
--   - every free end (branch, leg, small arc) narrows to a point.
-- A piece = { points = { Vector3 }, halves = { number }, level = 0 | 1 | 2 | 3 }:
--   0 main channel, 1 secondary discharge, 2 small arc, 3 arc running over a surface.
-- `rng` is a Random; the same seed gives the same drawing (the lab compares like with like).
local Bolt = {}

export type Piece = { points: { Vector3 }, halves: { number }, level: number }

local function unit(v: Vector3): Vector3
	local m = v.Magnitude
	return if m > 1e-9 then v / m else Vector3.zero
end

-- Two directions across `direction`.
local function across(direction: Vector3): (Vector3, Vector3, Vector3)
	local d = unit(direction)
	local helper = if math.abs(d.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	local u = unit(d:Cross(helper))
	return d, u, d:Cross(u)
end

local function randomUnit(rng: Random): Vector3
	local z = rng:NextNumber(-1, 1)
	local a = rng:NextNumber(0, 2 * math.pi)
	local r = math.sqrt(math.max(0, 1 - z * z))
	return Vector3.new(r * math.cos(a), z, r * math.sin(a))
end

Bolt.unit = unit
Bolt.randomUnit = randomUnit

export type PathOptions = {
	segments: { number }, -- { min, max } segments (max included)
	vTurns: { number }, -- { min, max } V turns per drawing
	maxOffset: number, -- studs of sideways reach
	steep: { number }, -- slope range of an ordinary segment
	snap: { number }, -- slope of a V turn (against the previous segment)
	earlyTurn: boolean?, -- a short first segment that turns (the start from the hand)
}

-- Vertices from a to b whose slopes are chosen per segment (uncorrelated): every turn snaps.
-- Returns points and a turn strength per vertex (0..1).
function Bolt.path(a: Vector3, b: Vector3, rng: Random, options: PathOptions): ({ Vector3 }, { number })
	local length = (b - a).Magnitude
	local d, u, w = across(b - a)
	local n = rng:NextInteger(options.segments[1], options.segments[2])
	local lens, total = {}, 0
	for k = 1, n do
		lens[k] = rng:NextNumber(0.5, 1.7)
		total += lens[k]
	end
	if options.earlyTurn and n >= 3 then
		-- the first stretch is short (5-10% of the way): the channel turns right after the hand
		local share = rng:NextNumber(0.05, 0.1)
		local rest = total - lens[1]
		lens[1] = share * rest / (1 - share)
		total = rest + lens[1]
	end
	for k = 1, n do
		lens[k] /= total
	end
	local vAt = {}
	if n > 2 then
		for _ = 1, rng:NextInteger(options.vTurns[1], options.vTurns[2]) do
			vAt[rng:NextInteger(2, n - 1)] = true
		end
	end
	if options.earlyTurn and n >= 3 then
		vAt[2] = true -- the snap right after the hand
	end
	local ox, oy, t = { 0 }, { 0 }, { 0 }
	local px, py, prevX, prevY, acc = 0, 0, 0, 0, 0
	for k = 1, n do
		local angle = rng:NextNumber(0, 2 * math.pi)
		local magnitude = rng:NextNumber(options.steep[1], options.steep[2])
		local sx, sy = math.cos(angle) * magnitude, math.sin(angle) * magnitude
		if vAt[k] then
			local snap = rng:NextNumber(options.snap[1], options.snap[2])
			local pm = math.sqrt(prevX * prevX + prevY * prevY)
			if pm > 1e-6 then
				sx, sy = -prevX / pm * snap, -prevY / pm * snap
			else
				sx, sy = sx / magnitude * snap, sy / magnitude * snap
			end
		end
		prevX, prevY = sx, sy
		px += sx * lens[k] * length
		py += sy * lens[k] * length
		acc += lens[k]
		ox[k + 1], oy[k + 1], t[k + 1] = px, py, acc
	end
	-- land exactly on the target, then cap the sideways reach
	local endX, endY = ox[n + 1], oy[n + 1]
	local reach = 0
	for k = 1, n + 1 do
		ox[k] -= t[k] * endX
		oy[k] -= t[k] * endY
		reach = math.max(reach, math.sqrt(ox[k] * ox[k] + oy[k] * oy[k]))
	end
	local scale = if reach > options.maxOffset then options.maxOffset / reach else 1
	local points = table.create(n + 1)
	for k = 1, n + 1 do
		points[k] = a + d * (length * t[k]) + u * (ox[k] * scale) + w * (oy[k] * scale)
	end
	local turn = table.create(n + 1, 0)
	for k = 2, n do
		local p, q = unit(points[k] - points[k - 1]), unit(points[k + 1] - points[k])
		turn[k] = math.acos(math.clamp(p:Dot(q), -1, 1)) / math.pi
	end
	return points, turn
end

-- Half-width per vertex: thin at the hand, knots at the sharpest turns from 35% of the way on
-- (thin near the caster's camera, strong far: depth and force, Yoshida p.252), threads between,
-- strong at the landing.
function Bolt.widths(points: { Vector3 }, turn: { number }, settings: any, rng: Random): { number }
	local n = #points
	local halves = table.create(n, 0)
	for k = 1, n do
		halves[k] = settings.half * settings.pinch * rng:NextNumber(0.75, 1.25)
	end
	local along, total = { 0 }, 0
	for k = 2, n do
		total += (points[k] - points[k - 1]).Magnitude
		along[k] = total
	end
	local candidates = {}
	for k = 2, n - 1 do
		if along[k] / math.max(total, 1e-9) > 0.35 then
			table.insert(candidates, k)
		end
	end
	table.sort(candidates, function(i, j)
		return turn[i] > turn[j]
	end)
	for index = 1, math.min(settings.knots, #candidates) do
		halves[candidates[index]] = settings.half * settings.knot * rng:NextNumber(0.85, 1.15)
	end
	halves[1] = settings.half * 0.3
	halves[n] = settings.half * 1.3
	return halves
end

-- Every knot becomes a SHORT lozenge with shoulders: on each side of a vertex wider than its
-- neighbours, a shoulder (82% of the knot) close to it and then the pinch. Not a long triangle.
function Bolt.localize(points: { Vector3 }, halves: { number }, size: number): ({ Vector3 }, { number })
	local outP, outH = { points[1] }, { halves[1] }
	for k = 2, #points do
		local a, b = points[k - 1], points[k]
		local ha, hb = halves[k - 1], halves[k]
		local seg = (b - a).Magnitude
		local thin = math.min(ha, hb)
		if ha > thin * 1.4 and seg > ha * size * 2.4 then -- leaving a knot
			table.insert(outP, a:Lerp(b, ha * size * 0.35 / seg))
			table.insert(outH, ha * 0.82)
			table.insert(outP, a:Lerp(b, ha * size / seg))
			table.insert(outH, thin)
		end
		if hb > thin * 1.4 and seg > hb * size * 2.4 then -- arriving at a knot
			table.insert(outP, a:Lerp(b, 1 - hb * size / seg))
			table.insert(outH, thin)
			table.insert(outP, a:Lerp(b, 1 - hb * size * 0.35 / seg))
			table.insert(outH, hb * 0.82)
		end
		table.insert(outP, b)
		table.insert(outH, hb)
	end
	return outP, outH
end

local SECONDARY_PATH: PathOptions = { segments = { 3, 4 }, vTurns = { 0, 1 }, maxOffset = 1, steep = { 0.12, 0.5 }, snap = { 0.9, 1.5 } }
local LEG_PATH: PathOptions = { segments = { 2, 2 }, vTurns = { 0, 1 }, maxOffset = 0.4, steep = { 0.12, 0.5 }, snap = { 0.9, 1.5 } }
local SMALL_PATH: PathOptions = { segments = { 2, 3 }, vTurns = { 0, 1 }, maxOffset = 0.5, steep = { 0.2, 0.7 }, snap = { 0.9, 1.5 } }

-- A secondary discharge with a knot of its own, tapering to a point; it may fork into two legs.
-- shoulders = false (far / crowded discharges) keeps the knot without the shoulder vertices.
function Bolt.secondary(root: Vector3, direction: Vector3, length: number, half: number, rng: Random, fork: boolean, shoulders: boolean?): { Piece }
	local options = table.clone(SECONDARY_PATH)
	options.maxOffset = length * 0.25
	local points, turn = Bolt.path(root, root + unit(direction) * length, rng, options)
	local n = #points
	local halves = table.create(n, 0)
	for k = 1, n do
		halves[k] = half * (1 - 0.92 * (k - 1) / (n - 1))
	end
	halves[n] = 0
	if n > 2 then
		local best, bestTurn = 2, -1
		for k = 2, n - 1 do
			if turn[k] > bestTurn then
				best, bestTurn = k, turn[k]
			end
		end
		halves[best] = math.max(halves[best], half * 1.4)
	end
	if shoulders ~= false then
		points, halves = Bolt.localize(points, halves, 2)
	end
	local pieces: { Piece } = { { points = points, halves = halves, level = 1 } }
	if fork and n > 2 then
		local base = points[#points - 1]
		local side = unit(unit(direction):Cross(randomUnit(rng)))
		for _, sign in { 1, -1 } do
			local legEnd = base + unit(unit(direction) + side * (sign * rng:NextNumber(0.4, 0.8))) * (length * rng:NextNumber(0.2, 0.35))
			local legOptions = table.clone(LEG_PATH)
			legOptions.maxOffset = length * 0.1
			local legPoints = Bolt.path(base, legEnd, rng, legOptions)
			local legHalves = table.create(#legPoints, 0)
			for k = 1, #legPoints do
				legHalves[k] = halves[#halves - 1] * 0.8 * (1 - (k - 1) / (#legPoints - 1))
			end
			table.insert(pieces, { points = legPoints, halves = legHalves, level = 1 })
		end
	end
	return pieces
end

-- A small arc near the channel; a detached one starts away from it and does not touch it.
function Bolt.smallArc(anchor: Vector3, direction: Vector3, length: number, half: number, rng: Random, detached: boolean): Piece
	local start = anchor
	if detached then
		start += randomUnit(rng) * rng:NextNumber(0.25, 0.6)
	end
	local finish = start + unit(direction + randomUnit(rng) * 0.6) * length
	local options = table.clone(SMALL_PATH)
	options.maxOffset = length * 0.4
	local points = Bolt.path(start, finish, rng, options)
	local halves = table.create(#points, 0)
	for k = 1, #points do
		halves[k] = half * rng:NextNumber(0.7, 1.2)
	end
	halves[1] = half * (if detached then 0.5 else 0.8)
	halves[#points] = 0 -- a point, never a cut end
	return { points = points, halves = halves, level = 2 }
end

local MAIN_PATH: PathOptions = { segments = { 5, 7 }, vTurns = { 1, 2 }, maxOffset = 1.4, steep = { 0.12, 0.5 }, snap = { 0.9, 1.5 }, earlyTurn = true }

-- One drawing of the discharge from a (hand) to b (where it lands). caps: secondaries, forks, shoulders.
function Bolt.discharge(a: Vector3, b: Vector3, settings: any, rng: Random, caps: any, maxOffset: number): { Piece }
	local options = table.clone(MAIN_PATH)
	options.maxOffset = maxOffset
	local points, turn = Bolt.path(a, b, rng, options)
	local halves = Bolt.widths(points, turn, settings, rng)
	local mainPoints, mainHalves = points, halves
	if caps.shoulders ~= false then
		mainPoints, mainHalves = Bolt.localize(points, halves, 1.6)
	end
	local pieces: { Piece } = { { points = mainPoints, halves = mainHalves, level = 0 } }
	local direction = unit(b - a)
	local length = (b - a).Magnitude
	-- secondaries leave from the widest vertices (the knots)
	local order = {}
	for k = 2, #points - 1 do
		table.insert(order, k)
	end
	table.sort(order, function(i, j)
		return halves[i] > halves[j]
	end)
	local count = math.min(rng:NextInteger(settings.secondaries[1], settings.secondaries[2]), caps.secondaries, #order)
	for j = 1, count do
		local k = order[j]
		local outward = unit(direction:Cross(randomUnit(rng)))
		local angle = math.rad(rng:NextNumber(25, 48))
		local dir = unit(direction * math.cos(angle) + outward * math.sin(angle))
		local secLength = length * rng:NextNumber(settings.secLength[1], settings.secLength[2])
		local fork = j <= math.min(settings.forks, caps.forks)
		for _, piece in Bolt.secondary(points[k], dir, secLength, math.max(halves[k] * 0.45, settings.half * 0.6), rng, fork, caps.shoulders) do
			table.insert(pieces, piece)
		end
	end
	return pieces
end

-- The small arcs of one frame along the channel (they are redrawn every frame).
function Bolt.smallArcs(mainPoints: { Vector3 }, settings: any, rng: Random, share: number): { Piece }
	local pieces = {}
	local count = math.floor(rng:NextInteger(settings.small[1], settings.small[2]) * share + 0.5)
	for _ = 1, count do
		local k = rng:NextInteger(2, math.max(2, #mainPoints - 1))
		local detached = rng:NextNumber() < settings.detached
		table.insert(pieces, Bolt.smallArc(mainPoints[k], randomUnit(rng), rng:NextNumber(0.5, 1.6), settings.half * 0.32, rng, detached))
	end
	return pieces
end

-- An arc running over a surface: a smooth wave hugging it (iteration 1's surface arcs, kept).
function Bolt.crawl(origin: Vector3, normal: Vector3, rng: Random, length: number, width: number, lift: number?): Piece
	local _, u, v = across(normal)
	local angle = rng:NextNumber(0, 2 * math.pi)
	local direction = u * math.cos(angle) + v * math.sin(angle)
	local side = normal:Cross(direction)
	local waves = rng:NextNumber(0.8, 1.8)
	local amplitude = rng:NextNumber(0.15, 0.35) * length / 3
	local phase = rng:NextNumber(0, 2 * math.pi)
	local start = origin + direction * rng:NextNumber(0, 0.5)
	local samples = 8
	local points, halves = table.create(samples), table.create(samples)
	for k = 1, samples do
		local s = (k - 1) / (samples - 1)
		points[k] = start + direction * (length * s) + side * (amplitude * math.sin(2 * math.pi * waves * s + phase) * math.sin(math.pi * s)) + normal * (lift or 0.12)
		halves[k] = width * 0.5 * math.sin(math.pi * math.clamp(s * 0.92 + 0.04, 0, 1)) ^ 0.6
	end
	halves[samples] = 0
	return { points = points, halves = halves, level = 3 }
end

-- Short jagged arcs jumping around the hand while it charges (thin, with a point at each end).
function Bolt.prepArcs(centre: Vector3, radius: number, rng: Random, count: number): { Piece }
	local pieces = {}
	for _ = 1, count do
		local p = centre + randomUnit(rng) * (radius * rng:NextNumber(0.4, 1))
		local q = centre + randomUnit(rng) * (radius * rng:NextNumber(0.4, 1))
		local options = table.clone(SMALL_PATH)
		options.maxOffset = radius * 0.5
		local points = Bolt.path(p, q, rng, options)
		local halves = table.create(#points, 0)
		for k = 2, #points - 1 do
			halves[k] = 0.05 * rng:NextNumber(0.8, 1.2)
		end
		table.insert(pieces, { points = points, halves = halves, level = 2 })
	end
	return pieces
end

return Bolt
