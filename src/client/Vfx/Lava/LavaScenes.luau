-- Lava kit: the three demonstrator choreographies, built from the Earth play (rocks, motions, fragments,
-- dust = ash, chips = embers) and the Lava layers (LavaFx: heat, lights, pools, cracks, splashes, steam).
-- Each returns the seconds the play may need (it also ends by itself when everything has cooled and gone).
--   Scenes.Projectile(play, p)   A: torn out of glowing ground, thrown heavy, splashes and sticks, cools
--   Scenes.Flow(play, p)         B: a viscous front advancing in surges, crust plates forming and breaking
--   Scenes.Eruption(play, p)     C: cracks glow and spread, the crust opens, magma thrown up, pools cool
--   Scenes.estimate(preset)      seconds for the registry (demoRange, no target)
-- p: origin, direction (unit), hand, aim (Vector3), target (BasePart?).
local EarthPresets = require(script.Parent.Parent.Earth.EarthPresets)
local Motion = require(script.Parent.Parent.Earth.EarthMotion)
local Fx = require(script.Parent.LavaFx)

local Earth = EarthPresets.Common
local UP = Vector3.yAxis

local Scenes = {}

local function flat(vector: Vector3, fallback: Vector3): Vector3
	local v = Vector3.new(vector.X, 0, vector.Z)
	return if v.Magnitude > 1e-3 then v.Unit else fallback
end

local function randomRotation(rng: Random): CFrame
	return CFrame.Angles(rng:NextNumber() * 6.28, rng:NextNumber() * 6.28, rng:NextNumber() * 6.28)
end

local function settleSeconds(lift: number): number
	return 2 * lift / Earth.gravity * 1.35 + Earth.restSeconds + Earth.sinkSeconds + 0.1
end

-- Ends the play once nothing more is scheduled: after `seconds` and after the last flat layer.
local function finishAfter(play, seconds: number)
	play.ending = math.max(play.t + seconds, play.lavaUntil or 0)
end

local function heatAll(play, bodies: { any }, from: string, seconds: number)
	for _, body in bodies do
		Fx.heat(play, body, from, seconds * play:range({ 0.8, 1.2 }))
	end
end

------------------------------------------------------------------------------------------------ A

function Scenes.Projectile(play, p): number
	local o = play.preset
	local imp = o.impact
	local heat = o.heat
	local rng = play.rng
	local dir = p.direction
	local side = dir:Cross(UP)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local holdAt = p.hand + dir * 0.4
	local below = play:ground(holdAt)
	play.focus, play.scale = holdAt, o.size

	-- formation: the ground glows and opens, the hot rock tears out and rises past the hand, dripping
	Fx.crack(play, below.position, below.normal, o.exitCrack, 0.12, o.formation + 0.9)
	Fx.debris(play, below.position, below.normal, 4, 25, 12)
	Fx.steam(play, below.position, below.normal, 2, 2.2, 30, 3)
	local final = CFrame.new(holdAt) * randomRotation(rng)
	local depth = holdAt.Y - below.position.Y + o.size * 0.6
	local rock = play:rock(o.rock, o.size, CFrame.new(-UP * depth) * final)
	rock.part.Color = heat.hot
	local light = Fx.light(play, holdAt, 1.6, 10, math.huge, 0.3, rock)
	play:move(rock, Motion.rise(final, { depth = depth, seconds = o.formation * 0.75, overshoot = o.overshoot, settle = o.formation * 0.25, tilt = math.rad(o.tilt), axis = side }))
	play:at(o.formation * 0.8, function()
		Fx.splash(play, rock.cf.Position - UP * o.size * 0.4, -UP, 1, { 0.8, 1.1 }, { 1, 2 }, 15)
	end)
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
		local pieces = play:fragments(at + normal * 0.3, thrown, imp.fragments, sizes, imp.cone, imp.speed, imp.lift)
		for index, piece in pieces do -- every other piece is fresher inside
			Fx.heat(play, piece, if index % 2 == 1 then "hot" else "warm", imp.cooling * play:range({ 0.8, 1.2 }))
		end
		-- the magma sticks to what it hit: splash along the surface, a pool on it, a drip pool on the floor
		Fx.splash(play, at + normal * 0.4, (thrown + normal).Unit, imp.splashes, imp.splashSize, imp.splashSpeed, 55)
		Fx.pool(play, at, normal, imp.pool, imp.poolGrow, imp.poolLife)
		Fx.crack(play, at, normal, imp.crack, 0.08, imp.poolLife * 0.6)
		if normal.Y < 0.7 then
			local floor = play:ground(at)
			play:at(play.t + 0.25, function()
				Fx.pool(play, floor.position, floor.normal, imp.pool * 0.7, imp.poolGrow + 0.3, imp.poolLife)
			end)
		end
		play:chips(at + normal * 0.4, normal, imp.embers, 60, 14)
		play:dust(at + normal * 0.6, normal + UP * 0.5, imp.ash, imp.ashSize, 40, 6)
		Fx.steam(play, at + normal * 0.3, normal, 2, 2.6, 50, 4)
		Fx.settle(play, light, at + normal * 1.2, imp.flash, 0.12, imp.poolLife * 0.7)
		finishAfter(play, 1.2)
	end

	-- throw: heavier than Earth (slower start and flight), spinning slowly, trailing ash, embers and drops
	local launchAt = o.formation + o.pullBack.seconds
	local distance0 = (p.aim - holdAt).Magnitude
	play:at(launchAt, function()
		local start = rock.cf
		play:dust(start.Position - dir * 0.6, -dir + UP * 0.3, 1, 2.2, 40, 5)
		local path = p.aim - start.Position
		local distance = path.Magnitude
		local heading = if distance > 1e-3 then path.Unit else dir
		local axis = heading:Cross(UP)
		axis = if axis.Magnitude > 1e-3 then axis.Unit else Vector3.xAxis
		local accel = o.speed / math.max(o.accel, 1e-3)
		local nextTrail, trails = 0, 0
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
			if t >= nextTrail then
				nextTrail = t + o.trailEvery
				trails += 1
				local behind = position - heading * o.size * 0.5
				play:chips(behind, -heading + UP * 0.4, 1, 30, 4)
				if play.extras then
					play:dust(behind, -heading + UP * 0.2, 1, o.trailAsh, 20, 2)
					if trails % 3 == 0 then
						Fx.splash(play, position - UP * o.size * 0.3, -UP, 1, { 0.7, 1 }, { 1, 3 }, 20)
					end
				end
			end
			return CFrame.new(position) * rotation, false
		end, function(body)
			play:release(body) -- it broke
		end)
	end)
	return launchAt + o.accel + distance0 / o.speed + math.max(settleSeconds(imp.lift[2] + imp.speed[2] * 0.6), imp.poolLife + 0.3, imp.cooling * 1.2) + 0.3
end

------------------------------------------------------------------------------------------------ B

function Scenes.Flow(play, p): number
	local o = play.preset
	local rng = play.rng
	local dir = flat(p.direction, Vector3.zAxis)
	local source = play:ground(p.origin + dir * o.start)
	local start = source.position
	local finish = play:ground(p.aim).position
	local path = Vector3.new(finish.X - start.X, 0, finish.Z - start.Z)
	local length = math.max(path.Magnitude, o.spacing)
	local heading = if path.Magnitude > 1e-3 then path.Unit else dir
	local side = heading:Cross(UP).Unit
	play.focus, play.scale = start + heading * length / 2, o.width
	local omega = 2 * math.pi / o.surge.period
	local function travelled(t: number): number -- speed varies with the surges; never stops, never goes back
		return o.speed * (t - o.surge.share * (1 - math.cos(omega * t)) / omega)
	end

	-- the source: the ground glows and steams where the flow comes out
	Fx.crack(play, start, source.normal, 1.4, 0.2, length / o.speed + o.poolLife * 0.6)
	Fx.steam(play, start, source.normal, 2, 2.4, 30, 3)

	local front = o.frontRock
	local frontRock = play:rock(front.name, front.size, CFrame.new(start - UP * front.size) * randomRotation(rng))
	frontRock.part.Color = o.heat.hot
	local light = Fx.light(play, start, 1.4, 10, math.huge, 0.3, frontRock)
	local rotation0 = frontRock.cf.Rotation
	local plates = o.plates

	local function plate(ground: { [string]: any })
		local size = play:range(plates.size)
		local turn = CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0)
		local below = CFrame.new(ground.position - UP * 0.3) * turn
		local top = CFrame.new(ground.position + UP * 0.05) * turn
		local body = play:rock("RockSlab", size, below)
		Fx.heat(play, body, "warm", plates.form + plates.ride) -- the crust closes while it rides
		play:move(body, Motion.tween(below, top, plates.form, "out"), function(formed)
			play:move(formed, Motion.tween(top, top + heading * plates.drift, plates.ride), function(riding)
				-- it breaks and shows the glow underneath
				local at = riding.cf.Position
				if play.extras then
					local pieces = play:fragments(at + UP * 0.1, UP, plates.pieces, { size * 0.45, size * 0.35, size * 0.3 }, 60, { 2, 5 }, { 5, 9 }, { "RockSlab", "RockChunk3" })
					heatAll(play, pieces, "cooling", o.cooling)
				end
				play:chips(at, UP, 3, 40, 6)
				Fx.splash(play, at, UP, 1, o.splashSize, { 4, 7 }, 25)
				play:release(riding)
			end)
		end)
	end

	local laid, lobes = 0, 0
	local timers = { embers = 0, ash = 0, steam = 0, splash = 0 }
	local groundY = start.Y
	local travel = 0
	play:move(frontRock, function(_, t: number): (CFrame, boolean)
		travel = math.min(travelled(t), length)
		while laid <= travel do
			local point = start + heading * laid + side * (rng:NextNumber() - 0.5) * o.width * 0.3
			local ground = play:ground(point)
			groundY = ground.position.Y
			local width = o.width * (1 + (rng:NextNumber() - 0.5) * 2 * o.widthJitter)
			Fx.pool(play, ground.position, ground.normal, width, o.grow, o.poolLife)
			lobes += 1
			if lobes % plates.every == 0 then
				plate(ground)
			end
			laid += o.spacing
		end
		local at = start + heading * travel
		local position = Vector3.new(at.X, groundY + front.size * (0.5 - front.sink), at.Z)
		if t >= timers.embers then
			timers.embers = t + o.embersEvery
			play:chips(position, UP + heading * 0.3, 2, 30, 5)
		end
		if t >= timers.ash then
			timers.ash = t + o.ashEvery
			play:dust(position + UP * 0.8, UP, 1, 2, 20, 3)
		end
		if play.extras and t >= timers.steam then
			timers.steam = t + o.steamEvery
			Fx.steam(play, position - heading * 2, UP, 1, 2.2, 30, 2)
		end
		if t >= timers.splash then
			timers.splash = t + o.frontSplashEvery
			Fx.splash(play, position + heading * front.size * 0.4, (heading + UP).Unit, 1, o.splashSize, { 3, 6 }, 30)
		end
		local cf = CFrame.new(position) * CFrame.fromAxisAngle(side, -t * front.roll * math.pi * 2) * rotation0
		return cf, travel >= length
	end, function(body)
		-- the front stops: a wider last lobe, the rock sinks into it, the light fades with the lava
		local ground = play:ground(body.cf.Position)
		Fx.pool(play, ground.position, ground.normal, o.width * 1.35, o.grow + 0.2, o.poolLife)
		Fx.settle(play, light, ground.position + UP * 1.2, 1.4, 0.2, o.poolLife * 0.6)
		play:move(body, Motion.sink(body.cf, front.size, 0.9), function(gone)
			play:release(gone)
		end)
		finishAfter(play, 1)
	end)
	return length / o.speed * (1 + o.surge.share * 0.3) + o.poolLife + 1
end

------------------------------------------------------------------------------------------------ C

function Scenes.Eruption(play, p): number
	local o = play.preset
	local rng = play.rng
	local centre = play:ground(p.aim)
	local C, N = centre.position, centre.normal
	local vent = o.vent
	local pulse = o.pulse
	play.focus, play.scale = C + UP * 3, vent.rocks[1][2]

	-- warning: glowing cracks spread from the vent, the ground trembles, dark chips and ash
	local crack = o.crack
	Fx.crack(play, C, N, crack.radius, crack.grow, crack.life)
	for _ = 1, crack.small do
		local at = play:range(crack.smallAt)
		local angle = rng:NextNumber() * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local spot = C + out * crack.radius * play:range({ 0.55, 0.9 })
		local radius = play:range(crack.smallRadius)
		play:at(at, function()
			local ground = play:ground(spot)
			Fx.crack(play, ground.position, ground.normal, radius, 0.25, crack.life - at)
		end)
	end
	local tremble = o.tremble
	for k = 0, tremble.count - 1 do
		play:at(k * vent.at / tremble.count, function()
			local offset = Vector3.new(rng:NextNumber() - 0.5, 0, rng:NextNumber() - 0.5) * crack.radius
			Fx.debris(play, C + offset, UP, tremble.debris, 30, 9)
			play:dust(C + offset + UP * 0.3, UP, tremble.ash, 2, 30, 3)
		end)
	end
	local light = Fx.light(play, C + UP * 1.5, 1.2, 14, math.huge, 0.3)

	-- the crust opens: rocks rise around the vent and tilt outward, glowing in their fissures
	play:at(vent.at, function()
		Fx.steam(play, C, UP, 2, 3, 50, 4)
		for index, spec in vent.rocks do
			local angle = 2 * math.pi * index / #vent.rocks + rng:NextNumber() * 0.4
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local tangent = out:Cross(UP).Unit
			local ground = play:ground(C + out * vent.radius)
			local size = spec[2]
			local final = CFrame.new(ground.position + UP * size * 0.25) * CFrame.fromAxisAngle(tangent, -math.rad(vent.lean)) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0)
			local body = play:rock(spec[1], size, CFrame.new(-UP * size) * final)
			Fx.heat(play, body, "warm", vent.cooling, 1.2)
			play:move(body, Motion.rise(final, { depth = size, seconds = vent.rise, overshoot = 0.25, settle = 0.15 }))
			play:at(vent.sinkAt + index * 0.08, function()
				if not body.released then
					play:move(body, Motion.sink(body.cf, size * 1.1, 0.6), function(gone)
						play:release(gone)
					end)
				end
			end)
		end
	end)

	-- magma thrown up in heavy clumps, three pulses, each weaker
	for k, at in o.pulses do
		local strength = pulse.decay ^ (k - 1)
		play:at(at, function()
			local speed = { pulse.speed[1] * math.sqrt(strength), pulse.speed[2] * math.sqrt(strength) }
			Fx.splash(play, C + UP * 0.8, UP, math.max(1, math.floor(pulse.splashes * strength + 0.5)), pulse.splashSize, speed, pulse.cone)
			local pieces = play:fragments(C + UP, UP, math.max(1, math.floor(pulse.fragments * strength + 0.5)), pulse.fragmentSize, pulse.cone * 1.6, pulse.fragmentSpeed, pulse.fragmentLift)
			heatAll(play, pieces, "hot", o.cooling)
			play:chips(C + UP, UP, math.floor(pulse.embers * strength + 0.5), 35, 22)
			play:dust(C + UP * 3, UP, pulse.ash, pulse.ashSize * (0.8 + 0.2 * strength), 25, 14)
			if k == 1 then
				Fx.steam(play, C + UP * 0.5, UP, o.steam, 3.4, 80, 7)
				Fx.pool(play, C, N, o.pools.centre, 0.5, o.pools.life + 0.8)
				Fx.settle(play, light, C + UP * 2.5, o.flash, o.pulses[#o.pulses] - at + 0.2, 2.5)
			end
		end)
	end

	-- where it falls: pools that cool to crust
	local pools = o.pools
	for _ = 1, pools.count do
		local at = play:range(pools.at)
		local angle = rng:NextNumber() * math.pi * 2
		local spot = C + Vector3.new(math.cos(angle), 0, math.sin(angle)) * play:range(pools.radius)
		local size = play:range(pools.size)
		play:at(at, function()
			local ground = play:ground(spot)
			Fx.splash(play, ground.position + UP * 0.3, UP, 1, { size * 0.6, size * 0.8 }, { 2, 4 }, 20)
			Fx.pool(play, ground.position, ground.normal, size, pools.grow, pools.life)
		end)
	end

	play:at(vent.sinkAt + 0.9, function()
		finishAfter(play, 0.2)
	end)
	return math.max(vent.sinkAt + 1.2, pools.at[2] + pools.life, o.pulses[1] + pools.life + 0.8) + 0.5
end

------------------------------------------------------------------------------------------------ registry

function Scenes.estimate(o: { [string]: any }): number
	if o.kind == "Projectile" then
		local imp = o.impact
		return o.formation + o.pullBack.seconds + o.accel + o.demoRange / o.speed + math.max(settleSeconds(imp.lift[2] + imp.speed[2] * 0.6), imp.poolLife + 0.3, imp.cooling * 1.2) + 0.3
	elseif o.kind == "Flow" then
		return (o.demoRange - o.start) / o.speed * (1 + o.surge.share * 0.3) + o.poolLife + 1
	end
	return math.max(o.vent.sinkAt + 1.2, o.pools.at[2] + o.pools.life, o.pulses[1] + o.pools.life + 0.8) + 0.5
end

return Scenes
