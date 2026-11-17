-- Earth kit: how solid things move. The weight is in the curves, not in the size: a rock leaves fast and
-- brakes (rise), starts slow and gets fast (throw, fall), stops dead on contact, bounces once and lies
-- still before sinking. Nothing floats (docs/art-production/knowledge/Earth.md).
--
-- A motion is a function (body, seconds since it started, dt) -> (CFrame, finished). The play keeps the
-- last CFrame when a motion finishes and calls the body's onDone, which usually starts the next motion.
--   Motion.hold                                  stays where it is
--   Motion.rise(final, o)                        out of the ground: o.depth (studs below `final` where it
--                                                starts), o.seconds, o.overshoot (studs above), o.settle,
--                                                o.tilt (radians it turns while coming out), o.axis
--   Motion.tween(from, to, seconds, easing)      "in" (accelerates: falls, throws), "out" (brakes), "inout"
--   Motion.shake(base, seconds, degrees, rate, seed)   tension before a release; ends on `base`
--   Motion.sink(from, depth, seconds)            back into the ground, accelerating
--   Motion.ballistic(start, velocity, spin, groundY, radius, common)
--                                                a fragment: gravity, one bounce, rest; finished after rest
local Motion = {}

local UP = Vector3.yAxis

function Motion.hold(body: any): (CFrame, boolean)
	return body.cf, false
end

local function ease(u: number, easing: string?): number
	u = math.clamp(u, 0, 1)
	if easing == "in" then
		return u * u
	elseif easing == "out" then
		return 1 - (1 - u) * (1 - u)
	end
	return u * u * (3 - 2 * u)
end
Motion.ease = ease

function Motion.rise(final: CFrame, o: { [string]: any })
	local axis = o.axis or Vector3.xAxis
	local seconds = math.max(o.seconds, 1e-3)
	local settle = math.max(o.settle or 0, 1e-3)
	local overshoot = o.overshoot or 0
	return function(_, t: number): (CFrame, boolean)
		if t < seconds then
			local k = 1 - (1 - t / seconds) ^ 4 -- leaves fast, brakes hard
			local y = -o.depth + (o.depth + overshoot) * k
			return CFrame.new(UP * y) * final * CFrame.fromAxisAngle(axis, (o.tilt or 0) * (1 - k)), false
		end
		local s = (t - seconds) / settle
		if s < 1 then
			return CFrame.new(UP * overshoot * (1 - ease(s))) * final, false
		end
		return final, true
	end
end

function Motion.tween(from: CFrame, to: CFrame, seconds: number, easing: string?)
	seconds = math.max(seconds, 1e-3)
	return function(_, t: number): (CFrame, boolean)
		local u = t / seconds
		return from:Lerp(to, ease(u, easing)), u >= 1
	end
end

function Motion.shake(base: CFrame, seconds: number, degrees: number, rate: number, seed: number)
	local amount = math.rad(degrees)
	return function(_, t: number): (CFrame, boolean)
		if t >= seconds then
			return base, true
		end
		local fade = 1 - t / seconds * 0.5
		local a = math.sin((t * rate + seed) * math.pi * 2) * amount * fade
		local b = math.sin((t * rate * 1.37 + seed * 2.1) * math.pi * 2) * amount * fade
		return base * CFrame.Angles(a, 0, b), false
	end
end

function Motion.sink(from: CFrame, depth: number, seconds: number)
	seconds = math.max(seconds, 1e-3)
	return function(_, t: number): (CFrame, boolean)
		local u = t / seconds
		return CFrame.new(-UP * depth * ease(u, "in")) * from, u >= 1
	end
end

-- `spin`: rotation axis * radians per second. Integrated with the heartbeat's dt (capped, so a long
-- hitch never throws a fragment through the ground).
function Motion.ballistic(start: CFrame, velocity: Vector3, spin: Vector3, groundY: number, radius: number, common: { [string]: any })
	local position, rotation = start.Position, start.Rotation
	local spinRate, spinAxis = spin.Magnitude, if spin.Magnitude > 1e-6 then spin.Unit else Vector3.xAxis
	local bounced, restAt = false, nil :: number?
	local cf = start
	return function(_, t: number, dt: number): (CFrame, boolean)
		if restAt then
			return cf, t - restAt >= common.restSeconds
		end
		dt = math.min(dt, 1 / 20)
		velocity -= UP * common.gravity * dt
		position += velocity * dt
		rotation = CFrame.fromAxisAngle(spinAxis, spinRate * dt) * rotation
		if position.Y - radius <= groundY and velocity.Y < 0 then
			position = Vector3.new(position.X, groundY + radius, position.Z)
			if bounced or -velocity.Y < 6 then
				restAt = t
			else
				bounced = true
				velocity = Vector3.new(velocity.X * common.friction, -velocity.Y * common.bounce, velocity.Z * common.friction)
				spinRate *= 0.5
			end
		end
		cf = CFrame.new(position) * rotation
		if t > 4 then -- fell off the world: stop here
			restAt = t
		end
		return cf, false
	end
end

return Motion
