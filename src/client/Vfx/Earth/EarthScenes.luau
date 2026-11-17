-- Earth kit: the three demonstrator choreographies, built only from the play's calls (EarthPlay) and the
-- motions (EarthMotion). Each returns the seconds the play may need (the play also ends by itself when
-- every rock has sunk, every crack has faded and the dust has had time to die).
--   Scenes.Projectile(play, p)   A: torn out of the ground, thrown, breaks on what it meets
--   Scenes.Elevation(play, p)    B: a cluster rises, hangs, comes down hard
--   Scenes.Eruption(play, p)     C: a running crack, a line of spikes, a ring of pillars at the end
--   Scenes.estimate(preset)      seconds for the registry (demoRange, no target)
-- p: origin (caster root), direction (unit), hand (where a thrown rock is held), aim (Vector3: the target
-- point, or the end of the demo range), target (BasePart?).
local Presets = require(script.Parent.EarthPresets)
local Motion = require(script.Parent.EarthMotion)
local Play = require(script.Parent.EarthPlay)

local Common = Presets.Common
local UP = Vector3.yAxis
local upFrame = Play.upFrame

local Scenes = {}

local function flat(vector: Vector3, fallback: Vector3): Vector3
	local v = Vector3.new(vector.X, 0, vector.Z)
	return if v.Magnitude > 1e-3 then v.Unit else fallback
end

local function randomRotation(rng: Random): CFrame
	return CFrame.Angles(rng:NextNumber() * 6.28, rng:NextNumber() * 6.28, rng:NextNumber() * 6.28)
end

-- Air time of a fragment thrown up at `lift` + rest + sink, with a margin for its one bounce.
local function settleSeconds(lift: number): number
	return 2 * lift / Common.gravity * 1.35 + Common.restSeconds + Common.sinkSeconds + 0.1
end

-- A ring of single dust lumps rolling outward around `centre`.
local function dustRing(play, centre: Vector3, count: number, radius: number, size: number)
	count = play:count(count, "dust")
	for index = 1, count do
		local angle = (index + play.rng:NextNumber() * 0.5) / count * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		play:dust(centre + out * radius * 0.6 + UP * 0.4, out + UP * 0.35, 1, size * play:range({ 0.85, 1.15 }), 12, 9, true)
	end
end

------------------------------------------------------------------------------------------------ A

function Scenes.Projectile(play, p): number
	local o = play.preset
	local imp = o.impact
	local rng = play.rng
	local dir = p.direction
	local side = dir:Cross(UP)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local holdAt = p.hand + dir * 0.4
	local below = play:ground(holdAt)
	play.focus, play.scale = holdAt, o.size

	-- formation: a crack under the hand, the rock tears out and rises past the hand, settles
	local final = CFrame.new(holdAt) * randomRotation(rng)
	local depth = holdAt.Y - below.position.Y + o.size * 0.6
	play:crack(upFrame(below.position, below.normal), o.exitCrack, 0.08, o.formation + 0.3, 0.3)
	play:chips(below.position, below.normal, o.exitChips, 25, 14)
	local rock = play:rock(o.rock, o.size, CFrame.new(-UP * depth) * final)
	play:move(rock, Motion.rise(final, { depth = depth, seconds = o.formation * 0.75, overshoot = o.overshoot, settle = o.formation * 0.25, tilt = math.rad(o.tilt), axis = side }))

	-- anticipation: pulled back
	play:at(o.formation, function()
		play:move(rock, Motion.tween(rock.cf, CFrame.new(-dir * o.pullBack.distance) * rock.cf, o.pullBack.seconds, "out"))
	end)

	local function impact(at: Vector3, normal: Vector3, heading: Vector3)
		local reflected = heading - 2 * heading:Dot(normal) * normal
		local thrown = reflected * (1 - imp.normalShare) + normal * imp.normalShare
		thrown = if thrown.Magnitude > 1e-3 then thrown.Unit else normal
		local sizes = {}
		for index, share in imp.sizes do
			sizes[index] = share * o.size
		end
		play:fragments(at + normal * 0.3, thrown, imp.fragments, sizes, imp.cone, imp.speed, imp.lift)
		play:chips(at + normal * 0.2, thrown, imp.chips, imp.cone + 10, 28)
		play:dust(at + normal * 0.5, thrown, imp.dust, imp.dustSize, 50, 9)
		play:crack(upFrame(at, normal), imp.crack, 0.07, imp.crackHold, 0.4)
		play.ending = play.t + Common.dustLife[2]
	end

	-- throw: slow start, full speed after `accel`, spinning; breaks on the first thing in the way or at the aim
	local launchAt = o.formation + o.pullBack.seconds
	local distance0 = (p.aim - holdAt).Magnitude
	play:at(launchAt, function()
		local start = rock.cf
		play:dust(start.Position - dir * 0.6, -dir + UP * 0.3, o.launchDust, 2.2, 40, 6)
		local path = p.aim - start.Position
		local distance = path.Magnitude
		local heading = if distance > 1e-3 then path.Unit else dir
		local axis = heading:Cross(UP)
		axis = if axis.Magnitude > 1e-3 then axis.Unit else Vector3.xAxis
		local accel = o.speed / math.max(o.accel, 1e-3)
		local nextTrail = 0
		local landing = if p.target then -heading else play:ground(p.aim).normal
		play:move(rock, function(body, t: number): (CFrame, boolean)
			local s = if t < o.accel then 0.5 * accel * t * t else 0.5 * o.speed * o.accel + o.speed * (t - o.accel)
			local position = start.Position + heading * math.min(s, distance)
			local rotation = CFrame.fromAxisAngle(axis, -t * o.spin * math.pi * 2) * start.Rotation
			local hit = play:cast(body.cf.Position, position - body.cf.Position)
			if hit then
				impact(hit.Position, hit.Normal, heading)
				return CFrame.new(hit.Position) * rotation, true
			end
			if s >= distance then
				impact(position, landing, heading)
				return CFrame.new(position) * rotation, true
			end
			if play.extras and t >= nextTrail then
				nextTrail = t + o.trailEvery
				play:dust(position - heading * o.size * 0.5, -heading + UP * 0.2, 1, o.trailSize, 20, 2)
			end
			return CFrame.new(position) * rotation, false
		end, function(body)
			play:release(body) -- it broke
		end)
	end)
	return launchAt + o.accel + distance0 / o.speed + math.max(settleSeconds(imp.lift[2] + imp.speed[2] * 0.6), imp.crackHold + 0.5, Common.dustLife[2]) + 0.2
end

------------------------------------------------------------------------------------------------ B

function Scenes.Elevation(play, p): number
	local o = play.preset
	local imp = o.impact
	local rng = play.rng
	local centre = play:ground(p.aim)
	local C = centre.position
	play.focus, play.scale = C + UP * 2, o.rocks[1][2]

	-- warning: the ground cracks and trembles
	local warn = o.warn
	play:crack(upFrame(C, centre.normal), warn.crack, warn.seconds, 0.6, 0.3)
	for k = 0, warn.tremble - 1 do
		play:at(k * warn.seconds / warn.tremble, function()
			local offset = Vector3.new(rng:NextNumber() - 0.5, 0, rng:NextNumber() - 0.5) * warn.crack
			play:chips(C + offset, UP, warn.chips, 30, 10)
		end)
	end

	-- the cluster rises, staggered: out fast, a little past its place, settles
	local count = math.min(o.rocksAt[play.detail] or #o.rocks, #o.rocks)
	local rocks = {}
	for index = 1, count do
		local name, size, reach, height = table.unpack(o.rocks[index])
		local angle = index * 2.399 + rng:NextNumber() * 0.4
		local base = play:ground(C + Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach).position
		local final = CFrame.new(base + UP * height) * randomRotation(rng)
		local axis = Vector3.new(math.cos(angle + 1.57), 0, math.sin(angle + 1.57))
		play:at(warn.seconds + (index - 1) * o.stagger, function()
			local depth = height + size * 0.9
			local body = play:rock(name, size, CFrame.new(-UP * depth) * final)
			play:move(body, Motion.rise(final, { depth = depth, seconds = o.rise, overshoot = o.overshoot, settle = o.settle, tilt = math.rad(o.tilt), axis = axis }))
			if index == 1 or play.extras then
				play:dust(base + UP * 0.3, UP, 1, size * 1.4, 70, 7)
			end
			play:chips(base, UP, 4, 35, 16)
			rocks[index] = { body = body, base = base, size = size }
		end)
	end
	local slabs = {}
	if play.extras then
		for index = 1, o.slabs.count do
			local angle = rng:NextNumber() * math.pi * 2
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local ground = play:ground(C + out * o.slabs.radius)
			local final = CFrame.new(ground.position + UP * 0.25) * CFrame.fromAxisAngle(UP:Cross(out).Unit, math.rad(o.slabs.tilt)) * CFrame.Angles(0, angle, 0)
			play:at(warn.seconds + (index - 1) * o.stagger * 2, function()
				local body = play:rock("RockSlab", o.slabs.size, CFrame.new(-UP * 1.2) * final)
				play:move(body, Motion.rise(final, { depth = 1.2, seconds = o.rise * 0.8, overshoot = 0.15, settle = o.settle }))
				slabs[index] = { body = body, at = ground.position, yaw = angle }
			end)
		end
	end

	-- hang, shake, come down accelerating
	local peak = warn.seconds + (count - 1) * o.stagger + o.rise + o.settle + o.hold
	play:at(peak, function()
		for index, rec in rocks do
			play:move(rec.body, Motion.shake(rec.body.cf, o.shake.seconds, o.shake.degrees, o.shake.rate, index * 0.37))
		end
	end)
	local fallAt = peak + o.shake.seconds
	play:at(fallAt, function()
		for _, rec in rocks do
			local landed = CFrame.new(rec.base + UP * rec.size * (0.5 - imp.embed)) * rec.body.cf.Rotation * CFrame.Angles(rng:NextNumber() * 0.4 - 0.2, 0, rng:NextNumber() * 0.4 - 0.2)
			play:move(rec.body, Motion.tween(rec.body.cf, landed, o.fall, "in"))
		end
	end)

	-- the impact: a wide crack, a ring of dust, chips; the small rocks break, the big one stays embedded
	local hitAt = fallAt + o.fall
	play:at(hitAt, function()
		play:crack(upFrame(C, centre.normal), imp.crack, 0.08, o.rest + o.sink, 0.4)
		dustRing(play, C, imp.dust, imp.dustRadius, imp.dustSize)
		play:chips(C + UP * 0.3, UP, imp.chips, 55, 30)
		for index, rec in rocks do
			local position = rec.body.cf.Position
			local out = flat(rec.base - C, Vector3.new(rng:NextNumber() - 0.5, 0, rng:NextNumber() - 0.5).Unit)
			if index == 1 then
				play:fragments(position + UP * rec.size * 0.3, UP + out * 0.4, imp.fragmentsPerRock, { rec.size * 0.18, rec.size * 0.28 }, 60, imp.speed, imp.lift)
			else
				play:fragments(position, out + UP * 0.8, imp.fragmentsPerRock + 1, { rec.size * imp.fragmentScale * 0.6, rec.size * imp.fragmentScale }, 50, imp.speed, imp.lift)
				play:release(rec.body)
				rocks[index] = nil
			end
		end
		for _, slab in slabs do
			local down = CFrame.new(slab.at + UP * 0.12) * CFrame.Angles(0, slab.yaw, 0)
			play:move(slab.body, Motion.tween(slab.body.cf, down, o.fall, "in"))
		end
		play.ending = play.t + o.rest + o.sink + Common.dustLife[2]
	end)
	play:at(hitAt + o.rest, function()
		for _, rec in rocks do
			play:move(rec.body, Motion.sink(rec.body.cf, rec.size * 1.1, o.sink), function(body)
				play:release(body)
			end)
		end
		for _, slab in slabs do
			play:move(slab.body, Motion.sink(slab.body.cf, 1, o.sink), function(body)
				play:release(body)
			end)
		end
	end)
	return hitAt + math.max(o.rest + o.sink, settleSeconds(imp.lift[2] + imp.speed[2] * 0.6), Common.dustLife[2]) + 0.2
end

------------------------------------------------------------------------------------------------ C

function Scenes.Eruption(play, p): number
	local o = play.preset
	local line, fin = o.line, o.finale
	local rng = play.rng
	local dir = flat(p.direction, Vector3.zAxis)
	local startGround = play:ground(p.origin + dir * o.startAhead)
	local endGround = play:ground(p.aim)
	local P0, P1 = startGround.position, endGround.position
	local along = Vector3.new(P1.X - P0.X, 0, P1.Z - P0.Z)
	local length = along.Magnitude
	along = if length > 1e-3 then along.Unit else dir
	local right = along:Cross(UP).Unit
	play.focus, play.scale = (P0 + P1) / 2, fin.height[2]

	local function erupt(ground, height: number, name: string, orient: CFrame, rise: number, overshoot: number, settle: number, hold: number, dustSize: number, withDust: boolean)
		local final = CFrame.new(ground.position) * orient * CFrame.new(0, height * 0.35, 0) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0)
		local body = play:rock(name, height, CFrame.new(-UP * height * 1.05) * final)
		play:move(body, Motion.rise(final, { depth = height * 1.05, seconds = rise, overshoot = height * overshoot, settle = settle }))
		if withDust then
			play:dust(ground.position + UP * 0.3, UP, line.dust, dustSize, 75, 8)
		end
		play:chips(ground.position, UP, line.chips, 35, 22)
		play:at(play.t + rise + settle + hold, function()
			if play.extras then -- the top breaks off and falls
				local top = (body.cf * CFrame.new(0, height * 0.35, 0)).Position
				local share = o.crumble.sizeShare * height
				play:fragments(top, UP + along * 0.3, o.crumble.fragments, { share * 0.6, share }, 50, { 4, 9 }, { 3, 8 })
			end
			play:move(body, Motion.sink(body.cf, height * 1.1, o.sink), function(gone)
				play:release(gone)
			end)
		end)
	end

	-- the running crack and the line of spikes (half of them from detail 1 down, none at detail 0)
	local last = 0
	if play.detail > 0 then
		local spacing = line.spacing * (if play.detail <= 1 then 2 else 1)
		local count = math.max(0, math.floor((length - fin.radius) / spacing))
		for index = 1, count do
			local distance = index * spacing
			local frac = if count > 1 then (index - 1) / (count - 1) else 1
			local sign = if index % 2 == 0 then 1 else -1
			local ground = play:ground(P0 + along * distance + right * sign * play:range(line.side))
			local crackAt = distance / o.runSpeed
			play:at(crackAt, function()
				play:crack(upFrame(ground.position, ground.normal), line.crack, 0.06, line.hold + 0.3, 0.3)
				play:chips(ground.position, UP, 3, 30, 12)
			end)
			local height = line.height[1] + (line.height[2] - line.height[1]) * frac
			local orient = CFrame.fromAxisAngle(right, -math.rad(play:range(line.lean))) * CFrame.fromAxisAngle(along, sign * math.rad(play:range(line.outward)))
			local name = line.names[(index - 1) % #line.names + 1]
			play:at(crackAt + line.lead, function()
				erupt(ground, height, name, orient, line.rise, line.overshoot, line.settle, line.hold, line.dustSize, true)
			end)
			last = math.max(last, crackAt + line.lead + line.rise + line.settle + line.hold)
		end
	end

	-- the finale: the crack opens wide, a ring of pillars bursts outward with a column of fragments
	local arrive = length / o.runSpeed
	play:at(arrive, function()
		play:crack(upFrame(P1, endGround.normal), fin.crack, fin.warn + 0.05, fin.hold + 0.8, 0.4)
		play:chips(P1, UP, 8, 40, 14)
	end)
	local riseAt = arrive + fin.warn
	local count = fin.countAt[play.detail] or fin.count
	for index = 1, count do
		local angle = (index + rng:NextNumber() * 0.4) / count * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local ground = play:ground(P1 + out * fin.radius)
		local height = play:range(fin.height)
		local orient = CFrame.fromAxisAngle(UP:Cross(out).Unit, math.rad(play:range(fin.lean)))
		local name = fin.names[(index - 1) % #fin.names + 1]
		play:at(riseAt + (index - 1) * fin.stagger, function()
			erupt(ground, height, name, orient, fin.rise, fin.overshoot, fin.settle, fin.hold, fin.dustSize, index == 1 or play.extras)
		end)
	end
	play:at(riseAt, function()
		play:fragments(P1 + UP * 0.5, UP, fin.fragments, fin.fragmentSizes, 25, fin.speed, fin.lift)
		dustRing(play, P1, fin.dust, fin.dustRadius, fin.dustSize)
		play:chips(P1 + UP * 0.3, UP, fin.chips, 45, 34)
	end)
	local crumbleAt = math.max(last, riseAt + (count - 1) * fin.stagger + fin.rise + fin.settle + fin.hold)
	play.ending = crumbleAt + o.sink
	return math.max(crumbleAt + o.sink + settleSeconds(9), riseAt + settleSeconds(fin.lift[2]), riseAt + Common.dustLife[2]) + 0.2
end

-- Registry duration: the longest a preset can take with no target, at the demo range.
function Scenes.estimate(preset: { [string]: any }): number
	if preset.kind == "Projectile" then
		local imp = preset.impact
		return preset.formation + preset.pullBack.seconds + preset.accel + preset.demoRange / preset.speed + math.max(settleSeconds(imp.lift[2] + imp.speed[2] * 0.6), imp.crackHold + 0.5, Common.dustLife[2]) + 0.3
	elseif preset.kind == "Elevation" then
		local hit = preset.warn.seconds + (#preset.rocks - 1) * preset.stagger + preset.rise + preset.settle + preset.hold + preset.shake.seconds + preset.fall
		return hit + math.max(preset.rest + preset.sink, settleSeconds(preset.impact.lift[2] + preset.impact.speed[2] * 0.6), Common.dustLife[2]) + 0.3
	end
	local fin, line = preset.finale, preset.line
	local length = preset.demoRange - preset.startAhead
	local riseAt = length / preset.runSpeed + fin.warn
	local last = length / preset.runSpeed + line.lead + line.rise + line.settle + line.hold
	local crumbleAt = math.max(last, riseAt + (fin.count - 1) * fin.stagger + fin.rise + fin.settle + fin.hold)
	return math.max(crumbleAt + preset.sink + settleSeconds(9), riseAt + settleSeconds(fin.lift[2])) + 0.3
end

return Scenes
