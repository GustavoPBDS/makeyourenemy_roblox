-- Ice kit: the three studies, composed from IceCrystal (faceted crystals) and IceFx (mist, shards, glints,
-- frost, cracks, streak). Each play runs on one timeline (a job of the shared Ice driver): events by time,
-- crystals growing in held steps, motion. Rhythm (knowledge/Ice.md): born in steps, held still, cracks in 2
-- drawings, breaks; nothing on a crystal moves while it stands (no boil, no loop).
--   Scenes[kind](play) -> seconds    play: parent, scope, preset, tier, rng, origin, aim, target, raycast
--   Scenes.estimate(preset) -> seconds (registry duration, before anything is played)
local Crystal = require(script.Parent.IceCrystal)
local Fx = require(script.Parent.IceFx)

local Scenes = {}

local FLOOR_PROBE = 40
local ROOT_HEIGHT = 3 -- a character root stands about this far above the floor
local MIST_FADE = 0.7 -- the last mist dies out after the last break
local TARGET_DEPTH = 1 -- the lance stops this far before the target's centre (its surface, roughly)

local function pick(rng: Random, range: { number }): number
	return range[1] + (range[2] - range[1]) * rng:NextNumber()
end

-- Growth in held drawings: 1/steps, 2/steps, ... 1.
local function stepped(t: number, steps: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return math.ceil(t * steps) / steps
end

local function count(n: number, tier: { [string]: any }): number
	return math.max(1, math.floor(n * tier.needles + 0.5))
end

local Slot = {}
Slot.__index = Slot

function Slot.build(self: any): boolean
	if self.cancelled then
		return false
	end
	if not self.needle then
		self.needle = Crystal.needle(self.parent, self.base, self.spec, self.look)
	end
	return not self.needle.gone
end

function Slot.draw(self: any, scale: number, base: CFrame?)
	if self.needle then
		self.needle:draw(scale, base)
	end
end

function Slot.crack(self: any, texture: string, transparency: number)
	if self.needle then
		self.needle:crack(texture, transparency)
	end
end

function Slot.shatter(self: any, rng: Random, seconds: number, flying: boolean): number
	self.cancelled = true
	return if self.needle then self.needle:shatter(rng, seconds, flying) else 0
end

function Slot.destroy(self: any)
	self.cancelled = true
	if self.needle then
		self.needle:destroy()
	end
end

function Slot.isGone(self: any): boolean
	return self.needle == nil or self.needle.gone
end

function Slot.tip(self: any): Vector3
	return if self.needle then self.needle:tip() else self.base.Position
end

function Slot.center(self: any): Vector3
	return if self.needle then self.needle:center() else self.base.Position
end

local function timeline(play: any)
	local tl = { clock = 0, events = {}, growers = {}, movers = {}, needles = {} }

	function tl.at(time: number, fn: () -> ())
		table.insert(tl.events, { time = time, fn = fn })
	end

	-- A crystal to come: built only when it starts growing (creation spread over the play, not all in the
	-- first frame). Until then, and after it is gone, every call on it does nothing.
	function tl.needle(base: CFrame, spec: { [string]: any }): any
		local slot = setmetatable({ base = base, spec = spec, height = spec.height, parent = play.parent, look = play.preset }, Slot)
		table.insert(tl.needles, slot)
		return slot
	end

	-- Draws `needle` growing from `born` over `grow` seconds; `done` once it stands complete.
	function tl.grow(needle: any, born: number, grow: number, done: (() -> ())?)
		table.insert(tl.growers, { needle = needle, born = born, grow = grow, done = done })
	end

	function tl.move(fn: (number, number) -> boolean)
		table.insert(tl.movers, fn)
	end

	local steps = play.preset.growSteps
	local stop = Crystal.drive(function(dt: number): boolean
		tl.clock += dt
		while true do
			local first, at = nil, nil
			for index, event in tl.events do
				if event.time <= tl.clock and (first == nil or event.time < first.time) then
					first, at = event, index
				end
			end
			if not first then
				break
			end
			table.remove(tl.events, at)
			first.fn()
		end
		for index = #tl.growers, 1, -1 do
			local grower = tl.growers[index]
			local t = (tl.clock - grower.born) / grower.grow
			if t >= 0 and grower.needle:build() then
				grower.needle:draw(stepped(t, steps))
				if t >= 1 then
					table.remove(tl.growers, index)
					if grower.done then
						grower.done()
					end
				end
			end
		end
		for index = #tl.movers, 1, -1 do
			if tl.movers[index](tl.clock, dt) then
				table.remove(tl.movers, index)
			end
		end
		return false
	end)
	play.scope:add(stop)
	play.scope:add(function()
		for _, needle in tl.needles do
			needle:destroy()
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

-- Root frame of a crystal standing at `position` along `axis`, turned at random, sunk `sink` studs.
local function rooted(position: Vector3, axis: Vector3, rng: Random, sink: number): CFrame
	local up = axis.Unit
	local reference = if math.abs(up.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local right = up:Cross(reference).Unit
	return CFrame.fromMatrix(position, right, up, right:Cross(up)) * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0) * CFrame.new(0, -sink, 0)
end

local function leaning(up: Vector3, outward: Vector3, degrees: number): Vector3
	local out = outward - up * outward:Dot(up)
	if out.Magnitude < 1e-3 then
		return up
	end
	local angle = math.rad(degrees)
	return (up * math.cos(angle) + out.Unit * math.sin(angle)).Unit
end

local function tangent(normal: Vector3): (Vector3, Vector3)
	local reference = if math.abs(normal.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local u = normal:Cross(reference).Unit
	return u, normal:Cross(u).Unit
end

-- Cracks in 2 drawings, then the break.
local function breakAll(play: any, tl: any, needles: { any }, at: number, delays: { number }?)
	local look = play.preset
	local tier = play.tier
	if tier.decals then
		local first, second = Fx.id(look.crack.first), Fx.id(look.crack.second)
		tl.at(at, function()
			for _, needle in needles do
				needle:crack(first, look.crack.transparency)
			end
		end)
		tl.at(at + play.preset.crackGap, function()
			for _, needle in needles do
				needle:crack(second, look.crack.transparency)
			end
		end)
	end
	local start = at + 2 * play.preset.crackGap
	for index, needle in needles do
		tl.at(start + (if delays then delays[index] else 0), function()
			needle:shatter(play.rng, play.preset.shatterTime, tier.flying)
		end)
	end
	return start
end

-- A: lance --------------------------------------------------------------------------------------------
local function lanceFrame(at: Vector3, forward: Vector3, roll: number): CFrame
	local reference = if math.abs(forward.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	local right = forward:Cross(reference).Unit
	return CFrame.fromMatrix(at, right, forward, right:Cross(forward)) * CFrame.Angles(0, roll, 0)
end

function Scenes.Lance(play: any): number
	local P, rng, tier = play.preset, play.rng, play.tier
	local origin: Vector3 = play.origin
	local toAim = play.aim - origin
	local forward = if toAim.Magnitude > 0.5 then toAim.Unit else Vector3.zAxis
	local fx = Fx.new(play.scope, play.parent, origin, tier, P)
	local tl = timeline(play)
	local front, back = P.length * (1 - P.tail), P.length * P.tail

	-- Where it sticks: the target (its point), else the first surface ahead, else nowhere (breaks in the air).
	local travel, normal = P.demoRange, nil :: Vector3?
	if play.target then
		travel, normal = math.max(toAim.Magnitude - TARGET_DEPTH, 0), -forward
	end
	local hit = workspace:Raycast(origin, forward * travel, play.raycast)
	if hit then
		travel, normal = hit.Distance, hit.Normal
	end
	local stuck = math.max(travel + P.length * P.embed - front, 0)
	local flight = stuck / P.speed
	local hitAt = P.formation + flight
	local impact = origin + forward * travel

	local lance = tl.needle(lanceFrame(origin, forward, 0), { height = front, tail = back, radius = P.radius, rng = rng, tip = 0.08 })
	tl.grow(lance, 0, P.formation)
	tl.at(0, function()
		fx:glint(origin)
	end)
	tl.at(0.05, function()
		fx:mist(origin, P.mist.hand, 0.5)
	end)

	-- Flight: the head part carries the streak; the lance rolls so its faces flash light / dark.
	local head = Instance.new("Part")
	head.Name = "IceLanceHead"
	head.Size = Vector3.new(0.2, 0.2, 0.2)
	head.Transparency = 1
	head.Anchored, head.CanCollide, head.CanQuery, head.CanTouch, head.CastShadow = true, false, false, false, false
	head.CFrame = lanceFrame(origin, forward, 0)
	head.Parent = play.parent
	play.scope:add(head)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-P.streak.width / 2, 0, 0)
	a0.Parent = head
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(P.streak.width / 2, 0, 0)
	a1.Parent = head
	local streak: Trail? = nil
	local shed = 0
	tl.at(P.formation, function()
		streak = fx:streak(a0, a1, P.streak.life)
	end)
	tl.move(function(clock: number, dt: number): boolean
		if clock < P.formation then
			return false
		end
		local age = math.min(clock - P.formation, flight)
		local center = origin + forward * (age * P.speed)
		local frame = lanceFrame(center, forward, age * P.roll * math.pi * 2)
		lance:draw(1, frame)
		head.CFrame = CFrame.fromMatrix(center, frame.RightVector, frame.UpVector, frame.LookVector)
		shed += dt
		if shed >= flight / math.max(P.mist.flight, 1) and age < flight then
			shed = 0
			fx:mist(center, 1, 0.35)
		end
		return age >= flight
	end)

	local needles = { lance }
	local crownDone = 0
	tl.at(hitAt, function()
		if streak then
			streak.Enabled = false
		end
	end)
	if normal then
		local u, v = tangent(normal)
		local C = P.crown
		local n = count(C.count, tier)
		for index = 1, n do
			local angle = (index / n + rng:NextNumber() * 0.15) * math.pi * 2
			local out = u * math.cos(angle) + v * math.sin(angle)
			local radius = pick(rng, C.radius)
			local needle = tl.needle(rooted(impact + out * C.ring * (0.7 + rng:NextNumber() * 0.5), leaning(normal, out, pick(rng, C.lean)), rng, radius * 0.4), { height = pick(rng, C.height), radius = radius, rng = rng })
			tl.grow(needle, hitAt + C.stagger * index, C.grow)
			table.insert(needles, needle)
		end
		crownDone = C.stagger * n + C.grow
		tl.at(hitAt, function()
			fx:frost(impact, normal :: Vector3, P.frost, C.grow * 2, crownDone + P.hold + 2 * P.crackGap + P.shatterTime)
			fx:mist(impact, P.mist.impact, 0.8)
			fx:shards(impact, 5, 0.6)
			fx:flash(impact)
		end)
		tl.at(hitAt + crownDone, function()
			fx:glint(lance:tip())
		end)
	end
	local crackAt = hitAt + crownDone + (if normal then P.hold else 0.05)
	local start = breakAll(play, tl, needles, crackAt)
	tl.at(start, function()
		local at = if normal then impact else lance:center()
		fx:shards(at, P.shards)
		fx:mist(at, P.mist.impact, 0.7)
		fx:flash(at)
	end)
	return start + P.shatterTime + MIST_FADE
end

-- B: crystals rising toward the target ----------------------------------------------------------------
function Scenes.Rise(play: any): number
	local P, rng, tier = play.preset, play.rng, play.tier
	local origin: Vector3 = play.origin
	local fallbackY = origin.Y - ROOT_HEIGHT
	local flatAim = Vector3.new(play.aim.X, origin.Y, play.aim.Z) - origin
	local d = if flatAim.Magnitude > 0.5 then flatAim.Unit else Vector3.zAxis
	local perp = d:Cross(Vector3.yAxis).Unit
	local startPoint = floor(play, origin + d * P.path.start, fallbackY)
	local endPoint, endNormal = floor(play, if play.target then play.aim else origin + d * P.demoRange, fallbackY)
	local run = Vector3.new(endPoint.X - startPoint.X, 0, endPoint.Z - startPoint.Z)
	local distance = math.max(run.Magnitude, 1)
	local fx = Fx.new(play.scope, play.parent, startPoint, tier, P)
	local tl = timeline(play)
	local C = P.cluster

	local seconds = 0 -- known once the break is placed; read by the path frost when it is emitted
	local pathNeedles, delays = {}, {}
	local steps = math.max(1, math.floor((distance - C.spread) / P.path.spacing))
	local stride = if tier.needles < 1 then math.max(1, math.floor(1 / tier.needles + 0.5)) else 1
	for index = 1, steps, stride do
		local along = index * P.path.spacing
		local s = along / distance
		local sign = if index % 2 == 0 then 1 else -1
		local position, normal = floor(play, startPoint + d * along + perp * sign * P.path.side * (0.6 + rng:NextNumber() * 0.6), fallbackY)
		local height = (P.path.height[1] + (P.path.height[2] - P.path.height[1]) * s) * (0.85 + rng:NextNumber() * 0.3)
		local radius = pick(rng, P.path.radius)
		local axis = leaning(normal, d * 0.75 + perp * sign * 0.65, pick(rng, P.path.lean))
		local needle = tl.needle(rooted(position, axis, rng, radius * 0.4), { height = height, radius = radius, rng = rng })
		local born = P.formation + P.run * s
		tl.grow(needle, born, P.grow * 0.7)
		table.insert(pathNeedles, needle)
		table.insert(delays, P.ripple * s)
		tl.at(born, function()
			fx:mist(position, P.mist.path, 0.5)
		end)
		if index % P.path.frostEvery == 0 then
			tl.at(born, function()
				fx:frost(position, normal, P.path.frost, P.grow, math.max(seconds - born, 0.1))
			end)
		end
	end

	-- The fan under the target: tallest off-centre, the outer blades leaning out.
	local clusterAt = P.formation + P.run
	local n = count(C.count, tier)
	local heights = {}
	for index = 1, n do
		heights[index] = C.height[1] + (C.height[2] - C.height[1]) * (1 - (index - 1) / math.max(n - 1, 1)) * (0.9 + rng:NextNumber() * 0.2)
	end
	local u, v = tangent(endNormal)
	local clusterNeedles = {}
	for index = 1, n do
		-- index 1 (the tallest) sits off-centre; the rest spiral out
		local r = if index == 1 then C.spread * 0.35 else C.spread * math.sqrt((index - 1) / n) * (0.8 + rng:NextNumber() * 0.4)
		local angle = index * 2.4 + rng:NextNumber() * 0.4
		local out = u * math.cos(angle) + v * math.sin(angle)
		local lean = C.lean[1] + (C.lean[2] - C.lean[1]) * math.clamp(r / C.spread, 0, 1) * (0.8 + rng:NextNumber() * 0.4)
		local radius = C.radius[1] + (C.radius[2] - C.radius[1]) * (heights[index] - C.height[1]) / math.max(C.height[2] - C.height[1], 1e-3)
		local needle = tl.needle(rooted(endPoint + out * r, leaning(endNormal, out + d * 0.3, lean), rng, radius * 0.5), { height = heights[index], radius = radius, rng = rng })
		local born = clusterAt + P.stagger * (index - 1)
		local glints = index <= P.glints
		tl.grow(needle, born, P.grow, if glints then function()
			fx:glint(needle:tip())
		end else nil)
		table.insert(clusterNeedles, needle)
	end
	local standing = clusterAt + P.stagger * (n - 1) + P.grow
	local crackAt = standing + P.hold
	local all, allDelays = {}, {}
	for index, needle in pathNeedles do
		table.insert(all, needle)
		table.insert(allDelays, delays[index])
	end
	for _, needle in clusterNeedles do
		table.insert(all, needle)
		table.insert(allDelays, P.ripple)
	end
	local start = breakAll(play, tl, all, crackAt, allDelays)
	seconds = start + P.ripple + P.shatterTime + MIST_FADE
	tl.at(clusterAt, function()
		fx:frost(endPoint, endNormal, P.frost, P.grow, seconds - clusterAt)
		fx:mist(endPoint, P.mist.cluster, 1.1)
		fx:shards(endPoint, 6, 0.5)
	end)
	tl.at(crackAt, function()
		fx:groundCrack(endPoint, endNormal, P.frost * 0.8, seconds - crackAt)
	end)
	tl.at(start + P.ripple, function()
		fx:shards(endPoint + endNormal * 2, P.shards)
		fx:mist(endPoint, P.mist.cluster, 1)
		fx:flash(endPoint + endNormal * 2)
	end)
	return seconds
end

-- C: an area freezing --------------------------------------------------------------------------------
function Scenes.Field(play: any): number
	local P, rng, tier = play.preset, play.rng, play.tier
	local origin: Vector3 = play.origin
	local fallbackY = origin.Y - ROOT_HEIGHT
	local flatAim = Vector3.new(play.aim.X, origin.Y, play.aim.Z) - origin
	local d = if flatAim.Magnitude > 0.5 then flatAim.Unit else Vector3.zAxis
	local center, normal = floor(play, if play.target then play.aim else origin + d * P.demoRange, fallbackY)
	local fx = Fx.new(play.scope, play.parent, center, tier, P)
	local tl = timeline(play)
	local R = P.radius
	local u, v = tangent(normal)

	local needles, delays, standing = {}, {}, 0
	local ringOffset = rng:NextNumber() * math.pi * 2
	for ringIndex, ring in P.rings do
		local n = count(ring.count, tier)
		for index = 1, n do
			local angle = ringOffset + ringIndex * 0.7 + (index + (rng:NextNumber() - 0.5) * 0.5) / n * math.pi * 2
			local out = u * math.cos(angle) + v * math.sin(angle)
			local r = R * ring.at * (0.85 + rng:NextNumber() * 0.3)
			local position, here = floor(play, center + out * r, center.Y)
			local radius = pick(rng, ring.radius)
			local lean = P.lean[1] + (P.lean[2] - P.lean[1]) * ring.at * (0.8 + rng:NextNumber() * 0.4)
			local needle = tl.needle(rooted(position, leaning(here, out, lean), rng, radius * 0.45), { height = pick(rng, ring.height), radius = radius, rng = rng })
			local born = P.spread * ring.at + rng:NextNumber() * 0.06
			tl.grow(needle, born, P.grow)
			standing = math.max(standing, born + P.grow)
			table.insert(needles, needle)
			table.insert(delays, P.ripple * math.clamp(r / R, 0, 1))
		end
	end
	local crackAt = standing + P.hold
	local start = breakAll(play, tl, needles, crackAt, delays)
	local seconds = start + P.ripple + P.shatterTime + MIST_FADE

	tl.at(0, function()
		fx:frost(center, normal, 2 * R * P.frost, P.spread, seconds)
		fx:mist(center, P.mist * 0.25, 1.2)
	end)
	for k = 1, 3 do
		tl.at(P.spread * k / 3, function()
			for j = 1, 4 do
				local angle = ringOffset + j * math.pi / 2 + k
				fx:mist(center + (u * math.cos(angle) + v * math.sin(angle)) * R * k / 3, P.mist / 16, 0.9)
			end
		end)
	end
	-- Glints: one at a time on the tallest tips while they stand (pontual).
	local byHeight = table.clone(needles)
	table.sort(byHeight, function(a, b)
		return a.height > b.height
	end)
	for index = 1, math.min(P.glints, #byHeight) do
		local needle = byHeight[index]
		tl.at(standing + P.hold * (index - 0.5) / P.glints, function()
			fx:glint(needle:tip())
		end)
	end
	tl.at(crackAt, function()
		fx:groundCrack(center, normal, 2 * R * 0.85, seconds - crackAt)
	end)
	tl.at(start, function()
		fx:flash(center + normal * 3)
	end)
	for index, needle in needles do
		tl.at(start + delays[index], function()
			if not needle:isGone() then
				local at = needle:center()
				fx:shards(at, P.shards / #needles + 1)
				fx:mist(at, 1, 0.6)
			end
		end)
	end
	return seconds
end

function Scenes.estimate(P: any): number
	local tail = 2 * P.crackGap + P.shatterTime + MIST_FADE
	if P.kind == "Lance" then
		local flight = math.max(P.demoRange + P.length * P.embed - P.length * (1 - P.tail), 0) / P.speed
		return P.formation + flight + P.crown.stagger * P.crown.count + P.crown.grow + P.hold + tail
	elseif P.kind == "Rise" then
		return P.formation + P.run + P.stagger * (P.cluster.count - 1) + P.grow + P.hold + P.ripple + tail
	end
	local last = P.rings[#P.rings]
	return P.spread * last.at + 0.06 + P.grow + P.hold + P.ripple + tail
end

return Scenes
