-- Darkness kit: a tendril = a tapering dark ribbon laid along a spine, shown by a window of it (it grows by its
-- tip, retracts back to its root, or slides along the spine), with a travelling wave so it writhes and a
-- per-vertex width jitter held for a drawing so its edge stays torn. The ribbon is the Vfx kits' camera-facing
-- Beam polyline (Wind/WindRibbon), reused unchanged: its Beams count in the shared ribbon budget and reserve.
--   Tendril.new(fx, spec) -> tendril   spec: width, segments, wave = { amp, waves, speed, lift }, anchored (the
--                                      root, s = 0, stays thick and still), peak (where it is widest, 0..1 of
--                                      the window), roll (radians: turns the wave's plane), seed
--   tendril:spine(points)              a polyline (world points); s = 0 at the root, 1 at the far end
--   tendril:draw(clock, from, to, fade, step)   window of the spine (0..1), fade 0 dense .. 1 gone, step = the
--                                      held drawing (the jitter changes only when it changes)
--   tendril:point(s, clock) -> Vector3 where the drawn tendril passes at s (a branch roots there)
--   tendril:detach()                   the root lets go: from now on both ends taper (a withdrawing current)
--   tendril:hide() / tendril:destroy()
local Ribbon = require(script.Parent.Parent.Wind.WindRibbon)
local Fx = require(script.Parent.DarknessFx)

local Tendril = {}
Tendril.__index = Tendril

local WHITE = Color3.new(1, 1, 1)

function Tendril.new(fx: any, spec: { [string]: any }): any
	local look = fx.look
	Fx.ready("DarknessTendril")
	local ribbon = Ribbon.new(fx.holder, {
		textureLength = look.tendril.textureLength,
		lightEmission = 0, -- alpha blended: a real dark, not an additive glow
		reserve = look.reserve.ribbons,
	}, { texture = "DarknessTendril", color = WHITE, speed = 0, zOffset = look.tendril.zOffset })
	local segments = math.max(3, math.floor(spec.segments * fx.tier.segments + 0.5))
	return setmetatable({ ribbon = ribbon, spec = spec, look = look, segments = segments, nodes = {}, lengths = {}, total = 0 }, Tendril)
end

function Tendril.spine(self: any, points: { Vector3 })
	self.nodes = points
	local lengths = { 0 }
	local total = 0
	for index = 2, #points do
		total += (points[index] - points[index - 1]).Magnitude
		lengths[index] = total
	end
	self.lengths = lengths
	self.total = total
end

-- Position and tangent at s (0..1 of the spine's length).
local function sample(self: any, s: number): (Vector3, Vector3)
	local nodes, lengths = self.nodes, self.lengths
	local n = #nodes
	if n == 0 then
		return Vector3.zero, Vector3.zAxis
	elseif n == 1 or self.total <= 1e-6 then
		return nodes[1], Vector3.zAxis
	end
	local at = math.clamp(s, 0, 1) * self.total
	local index = 2
	while index < n and lengths[index] < at do
		index += 1
	end
	local a, b = nodes[index - 1], nodes[index]
	local piece = lengths[index] - lengths[index - 1]
	local t = if piece > 1e-6 then (at - lengths[index - 1]) / piece else 0
	local tangent = b - a
	return a:Lerp(b, t), if tangent.Magnitude > 1e-6 then tangent.Unit else Vector3.zAxis
end

local function frame(self: any, tangent: Vector3): (Vector3, Vector3)
	local side = tangent:Cross(Vector3.yAxis)
	side = if side.Magnitude > 1e-3 then side.Unit else tangent:Cross(Vector3.xAxis).Unit
	local up = side:Cross(tangent).Unit
	local roll = self.spec.roll or 0
	if roll ~= 0 then
		side, up = side * math.cos(roll) + up * math.sin(roll), up * math.cos(roll) - side * math.sin(roll)
	end
	return side, up
end

-- The writhing: a wave travelling along the spine, zero at an anchored root, swelling toward the free end.
local function offset(self: any, s: number, u: number, tangent: Vector3, clock: number): Vector3
	local wave = self.spec.wave
	if not wave or wave.amp == 0 then
		return Vector3.zero
	end
	local envelope = if self.spec.anchored then math.min(1, s / 0.35) else math.sin(math.pi * u)
	local seed = self.spec.seed or 0
	local phase = math.pi * 2 * (wave.waves * s - wave.speed * clock) + seed
	local side, up = frame(self, tangent)
	return side * (wave.amp * envelope * math.sin(phase)) + up * (wave.amp * (wave.lift or 0) * envelope * math.cos(phase * 0.8 + seed * 1.3))
end

function Tendril.point(self: any, s: number, clock: number): Vector3
	local position, tangent = sample(self, s)
	return position + offset(self, s, s, tangent, clock)
end

local function taper(self: any, u: number): number
	local peak = self.spec.peak or 0.15
	if u < peak then
		return if self.spec.anchored and not self.loose then 0.8 + 0.2 * u / peak else (u / peak) ^ 0.6
	end
	return ((1 - u) / (1 - peak)) ^ 0.85
end

function Tendril.draw(self: any, clock: number, from: number, to: number, fade: number, step: number)
	from, to = math.clamp(from, 0, 1), math.clamp(to, 0, 1)
	if to - from < 1e-3 or fade >= 1 or self.total <= 1e-6 then
		self.ribbon:hide()
		return
	end
	local n = self.segments
	local width = self.spec.width
	-- a stub just born is not drawn at full width: it grows into it
	local stub = math.clamp((to - from) * self.total / (width * 4), 0.3, 1)
	local jitter = self.look.tendril.jitter
	local seed = self.spec.seed or 0
	local points, widths, alphas = {}, {}, {}
	for k = 0, n do
		local u = k / n
		local s = from + (to - from) * u
		local position, tangent = sample(self, s)
		points[k + 1] = position + offset(self, s, u, tangent, clock)
		local torn = 1 + jitter * math.sin(k * 12.9898 + step * 78.233 + seed * 3.7)
		widths[k + 1] = width * stub * taper(self, u) * torn
		alphas[k + 1] = math.clamp(fade + 0.15 * u ^ 4, 0, 1)
	end
	self.ribbon:set(points, widths, alphas)
end

function Tendril.detach(self: any)
	self.loose = true
end

function Tendril.hide(self: any)
	self.ribbon:hide()
end

function Tendril.destroy(self: any)
	self.ribbon:destroy()
end

return Tendril
