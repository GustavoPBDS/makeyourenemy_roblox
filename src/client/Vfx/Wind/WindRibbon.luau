-- Wind kit: a ribbon = a polyline of camera-facing Beams through shared Attachments (one per vertex), each
-- vertex with its own width and transparency, so a curve can taper to sharp tips and fade by parts. Beams face
-- the camera around their own axis: a curved ribbon reads from the front, the side and above (only a straight
-- ribbon seen exactly end-on collapses, and the kit never draws a straight one alone).
--   Ribbon.new(holder, look, spec) -> ribbon   spec: texture ("WindStrands" | "WindBand"), color, speed (texture
--                                              flow, studs/s), zOffset; an unpublished texture = a ribbon that
--                                              draws nothing (no stand-in)
--   ribbon:set(points, widths, alphas)         world points; a vertex count change takes/gives Beams; unchanged
--                                              values are not written
--   ribbon:hide() / ribbon:destroy()
--   Ribbon.arc(center, u, v, radius, depth, from, to, n) -> points   a flattened arc (crescents, pressure arcs)
--   Ribbon.taper(n, peak, power) -> { 0..1 }   envelope: 0 at both tips, 1 at `peak` (asymmetric crescents)
--   Ribbon.alive() / Ribbon.reserved() / Ribbon.drain()
-- Reserve (pooling between plays): released Beams and Attachments are unparented and kept, up to look.reserve.
local Library = require(script.Parent.Parent.Library)

local Ribbon = {}
Ribbon.__index = Ribbon

local reserve = { beams = {} :: { Beam }, points = {} :: { Attachment } }
local alive = 0

local Null = setmetatable({}, {
	__index = function()
		return function() end
	end,
})

local function takePoint(holder: BasePart): Attachment
	local point = table.remove(reserve.points) or Instance.new("Attachment")
	point.Name = "WindPoint"
	point.Parent = holder
	return point
end

local function takeBeam(holder: BasePart, self: any): Beam
	local beam = table.remove(reserve.beams)
	if not beam then
		beam = Instance.new("Beam")
		beam.Name = "WindRibbon"
		beam.FaceCamera = true
		beam.Segments = 1
		beam.LightInfluence = 0
		beam.TextureMode = Enum.TextureMode.Wrap
	end
	alive += 1
	beam.Texture = self.texture
	beam.TextureLength = self.look.textureLength
	beam.TextureSpeed = self.spec.speed or 0
	beam.LightEmission = self.look.lightEmission
	beam.Color = ColorSequence.new(self.spec.color)
	beam.ZOffset = self.spec.zOffset or 0
	beam.Enabled = true
	beam.Parent = holder
	return beam
end

local function give(list: { any }, item: any, cap: number)
	item.Parent = nil
	if #list < cap then
		table.insert(list, item)
	else
		item:Destroy()
	end
end

function Ribbon.alive(): number
	return alive
end

function Ribbon.reserved(): number
	return #reserve.beams + #reserve.points
end

function Ribbon.drain()
	for _, beam in reserve.beams do
		beam:Destroy()
	end
	for _, point in reserve.points do
		point:Destroy()
	end
	table.clear(reserve.beams)
	table.clear(reserve.points)
end

function Ribbon.new(holder: BasePart, look: { [string]: any }, spec: { [string]: any }): any
	local id, custom = Library.texture(spec.texture)
	if not custom or id == "" then
		return Null
	end
	return setmetatable({ holder = holder, look = look, spec = spec, texture = id, points = {}, beams = {}, last = {} }, Ribbon)
end

local function sequence(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, math.clamp(a, 0, 1)), NumberSequenceKeypoint.new(1, math.clamp(b, 0, 1)) })
end

function Ribbon.set(self: any, points: { Vector3 }, widths: { number }, alphas: { number })
	if self.gone then
		return
	end
	local n = #points
	while #self.points < n do
		table.insert(self.points, takePoint(self.holder))
	end
	while #self.points > n do
		give(reserve.points, table.remove(self.points), self.look.reserve)
	end
	while #self.beams < n - 1 do
		table.insert(self.beams, takeBeam(self.holder, self))
		table.insert(self.last, {})
	end
	while #self.beams > math.max(n - 1, 0) do
		alive -= 1
		table.remove(self.last)
		give(reserve.beams, table.remove(self.beams), self.look.reserve)
	end
	local origin = self.holder.Position
	for index, point in self.points do
		local position = points[index] - origin
		if point.Position ~= position then
			point.Position = position
		end
	end
	for index, beam in self.beams do
		local last = self.last[index]
		if beam.Attachment0 ~= self.points[index] then
			beam.Attachment0 = self.points[index]
		end
		if beam.Attachment1 ~= self.points[index + 1] then
			beam.Attachment1 = self.points[index + 1]
		end
		local w0, w1 = widths[index], widths[index + 1]
		if last.w0 ~= w0 or last.w1 ~= w1 then
			beam.Width0, beam.Width1 = w0, w1
			last.w0, last.w1 = w0, w1
		end
		local a0, a1 = math.floor(alphas[index] * 50 + 0.5), math.floor(alphas[index + 1] * 50 + 0.5) -- 2 % steps
		if last.a0 ~= a0 or last.a1 ~= a1 then
			beam.Transparency = sequence(a0 / 50, a1 / 50)
			last.a0, last.a1 = a0, a1
		end
	end
end

function Ribbon.hide(self: any)
	if not self.gone then
		self:set({}, {}, {})
	end
end

function Ribbon.destroy(self: any)
	if self.gone then
		return
	end
	self:hide()
	self.gone = true
end

-- Points on an arc in the plane (u, v) around `center`: u * sin(a) * radius + v * cos(a) * radius * depth.
function Ribbon.arc(center: Vector3, u: Vector3, v: Vector3, radius: number, depth: number, from: number, to: number, n: number): { Vector3 }
	local points = {}
	for k = 0, n do
		local a = math.rad(from + (to - from) * k / n)
		table.insert(points, center + u * (math.sin(a) * radius) + v * (math.cos(a) * radius * depth))
	end
	return points
end

-- 0 at both tips, 1 at `peak` (0..1 along the ribbon), sharpened by `power` (< 1 = fuller body).
function Ribbon.taper(n: number, peak: number, power: number?): { number }
	local out = {}
	for k = 0, n do
		local t = k / n
		local s = if t <= peak then t / math.max(peak, 1e-3) else (1 - t) / math.max(1 - peak, 1e-3)
		table.insert(out, math.clamp(s, 0, 1) ^ (power or 0.7))
	end
	return out
end

return Ribbon
