-- Ice kit: faceted crystals built from triangle plates (two WedgeParts per triangle), so the gelo has real
-- faces from every camera, each face in one flat tone (light / mid / shadow / deep, plus a narrow bright
-- facet). No mesh to import, no texture on the body.
--   Crystal.needle(parent, base, spec, look) -> needle   base: CFrame at the root, axis = base.UpVector
--     spec: height, radius, rng, tail? (a second point behind: a lance), tip? (apex offset, share of radius)
--   needle:draw(scale, base?)   scale 0..1 of the length (radius follows at a slower rate); same scale and base
--                               = no write (held drawings cost nothing)
--   needle:tip() / needle:center()
--   needle:crack(textureId)     Decals with the crack drawing on the two widest faces (rachaduras internas)
--   needle:shatter(rng, look, flying) -> seconds   its own plates fly apart (or vanish on Low), back to the reserve
--   needle:destroy()            plates back to the reserve now
--   Crystal.drive(job) -> stop  one Heartbeat for every Ice play; job(dt) returns true when done
--   Crystal.alive() / Crystal.drain() / Crystal.reserved()
-- Reserve (pooling between plays): released plates are unparented and kept, up to Presets.Common.reserve;
-- the kit drains it when its last play ends.
local RunService = game:GetService("RunService")

local Crystal = {}
Crystal.__index = Crystal

local reserve: { BasePart } = {}
local alive = 0

local jobs: { (number) -> boolean } = {}
local connection: RBXScriptConnection? = nil

local function step(dt: number)
	for index = #jobs, 1, -1 do
		local job = jobs[index]
		if job(dt) then
			local at = table.find(jobs, job)
			if at then
				table.remove(jobs, at)
			end
		end
	end
	if #jobs == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

function Crystal.drive(job: (number) -> boolean): () -> ()
	table.insert(jobs, job)
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
	return function()
		local at = table.find(jobs, job)
		if at then
			table.remove(jobs, at)
		end
		if #jobs == 0 and connection then
			connection:Disconnect()
			connection = nil
		end
	end
end

local function newPlate(): BasePart
	local plate = Instance.new("WedgePart")
	plate.Name = "IcePlate"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.TopSurface = Enum.SurfaceType.Smooth
	plate.BottomSurface = Enum.SurfaceType.Smooth
	return plate
end

local function take(parent: Instance, look: any): BasePart
	local plate = table.remove(reserve) or newPlate()
	alive += 1
	plate.Material = Enum.Material[look.material] or Enum.Material.SmoothPlastic
	plate.Transparency = 0
	plate.Parent = parent
	return plate
end

local function give(plate: BasePart, look: any)
	alive -= 1
	for _, child in plate:GetChildren() do
		child:Destroy()
	end
	if #reserve < look.reserve then
		plate.Parent = nil
		table.insert(reserve, plate)
	else
		plate:Destroy()
	end
end

function Crystal.alive(): number
	return alive
end

function Crystal.reserved(): number
	return #reserve
end

function Crystal.drain()
	for _, plate in reserve do
		plate:Destroy()
	end
	table.clear(reserve)
end

-- The classic two-wedge triangle: any triangle a, b, c as two right-angled wedges.
local function triangle(w1: BasePart, w2: BasePart, a: Vector3, b: Vector3, c: Vector3, thickness: number)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	w1.Size = Vector3.new(thickness, height, math.abs(ab:Dot(back)))
	w1.CFrame = CFrame.fromMatrix((a + b) / 2, right, up, back)
	w2.Size = Vector3.new(thickness, height, math.abs(ac:Dot(back)))
	w2.CFrame = CFrame.fromMatrix((a + c) / 2, -right, up, -back)
end

-- Cross-section: 5 points around the axis, irregular angles and radii, one very short edge (the bright facet).
local function section(rng: Random): ({ Vector3 }, number)
	local angles = { 0, 0.32 + rng:NextNumber() * 0.12 }
	local rest = { 1.55, 2.95, 4.35 }
	for _, angle in rest do
		table.insert(angles, angle + (rng:NextNumber() - 0.5) * 0.5)
	end
	local points = {}
	for index, angle in angles do
		local r = if index <= 2 then 0.9 + rng:NextNumber() * 0.1 else 0.55 + rng:NextNumber() * 0.45
		table.insert(points, Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r))
	end
	return points, 1 -- face 1 (points 1 -> 2) is the narrow facet
end

function Crystal.needle(parent: Instance, base: CFrame, spec: { [string]: any }, look: { [string]: any })
	local rng: Random = spec.rng
	local points, facet = section(rng)
	local tipShift = spec.tip or 0.25
	local self = setmetatable({
		parent = parent,
		base = base,
		height = spec.height,
		radius = spec.radius,
		tail = spec.tail,
		look = look,
		points = points,
		facet = facet,
		apex = Vector3.new((rng:NextNumber() - 0.5) * tipShift, 1, (rng:NextNumber() - 0.5) * tipShift),
		faces = {},
		scale = -1,
		drawnBase = nil :: CFrame?,
		gone = false,
	}, Crystal)
	local count = #points * (if spec.tail then 2 else 1)
	for _ = 1, count do
		table.insert(self.faces, { take(parent, look), take(parent, look), tone = "" })
	end
	return self
end

-- World corners of face `index` at `scale`, plus whether it is on the tail side.
local function corners(self: any, base: CFrame, scale: number, index: number): (Vector3, Vector3, Vector3)
	local n = #self.points
	local r = self.radius * (0.45 + 0.55 * scale)
	local i = ((index - 1) % n) + 1
	local p1 = self.points[i] * r
	local p2 = self.points[(i % n) + 1] * r
	if index <= n then
		local apex = Vector3.new(self.apex.X * r, self.height * scale, self.apex.Z * r)
		return base:PointToWorldSpace(p1), base:PointToWorldSpace(p2), base:PointToWorldSpace(apex)
	end
	local tail = Vector3.new(-self.apex.X * r, -self.tail * scale, -self.apex.Z * r)
	return base:PointToWorldSpace(p2), base:PointToWorldSpace(p1), base:PointToWorldSpace(tail)
end

local function toneOf(self: any, normal: Vector3, index: number, rank: number): string
	local i = ((index - 1) % #self.points) + 1
	local lit = normal:Dot(self.look.lightDir.Unit)
	if i == self.facet then
		return if lit > -0.1 then "facet" else "deep"
	end
	return if rank == 1 then "light" elseif rank == 2 then "mid" elseif rank == 3 then "shadow" else "deep"
end

function Crystal.draw(self: any, scale: number, base: CFrame?)
	if self.gone then
		return
	end
	base = base or self.base
	scale = math.clamp(scale, 0, 1)
	if scale == self.scale and base == self.drawnBase then
		return
	end
	self.scale, self.drawnBase, self.base = scale, base, base
	if scale < 0.05 then
		for _, face in self.faces do
			face[1].Transparency, face[2].Transparency = 1, 1
		end
		self.toned = false
		return
	end
	local center = (base :: CFrame).Position
	local normals = {}
	for index, face in self.faces do
		local a, b, c = corners(self, base :: CFrame, scale, index)
		triangle(face[1], face[2], a, b, c, self.look.thickness)
		local normal = (b - a):Cross(c - a)
		normal = if normal.Magnitude > 1e-6 then normal.Unit else Vector3.yAxis
		local axis = (base :: CFrame).UpVector
		local outward = (a + b + c) / 3 - center
		outward -= axis * outward:Dot(axis)
		if normal:Dot(outward) < 0 then
			normal = -normal
		end
		normals[index] = normal
		face.centroid = (a + b + c) / 3
		face.normal = normal
	end
	-- Rank the non-facet faces of each side by how they face the light: light, mid, shadow, deep.
	local order = {}
	for index in self.faces do
		table.insert(order, index)
	end
	table.sort(order, function(x, y)
		return normals[x]:Dot(self.look.lightDir.Unit) > normals[y]:Dot(self.look.lightDir.Unit)
	end)
	local ranks = {}
	local seen = { [true] = 0, [false] = 0 }
	for _, index in order do
		local tailSide = index > #self.points
		if ((index - 1) % #self.points) + 1 ~= self.facet then
			seen[tailSide] += 1
		end
		ranks[index] = seen[tailSide]
	end
	for index, face in self.faces do
		local tone = toneOf(self, normals[index], index, ranks[index])
		if tone ~= face.tone or not self.toned then
			face.tone = tone
			local color = self.look.palette[tone]
			local alpha = self.look.opacity[tone]
			face[1].Color, face[2].Color = color, color
			face[1].Transparency, face[2].Transparency = alpha, alpha
		end
	end
	self.toned = true
end

function Crystal.tip(self: any): Vector3
	local scale = math.max(self.scale, 0)
	return self.base:PointToWorldSpace(Vector3.new(self.apex.X * self.radius, self.height * scale, self.apex.Z * self.radius))
end

function Crystal.center(self: any): Vector3
	return self.base:PointToWorldSpace(Vector3.new(0, self.height * math.max(self.scale, 0) * 0.4, 0))
end

-- Decals on the two widest lit faces (both plates of each), on the plate side that faces out.
function Crystal.crack(self: any, texture: string, transparency: number)
	if self.gone or texture == "" or self.scale < 0.05 then
		return
	end
	if not self.cracked then
		local widest = {}
		for index, face in self.faces do
			if face.tone == "light" or face.tone == "mid" then
				table.insert(widest, index)
			end
		end
		table.sort(widest, function(x, y)
			return self.faces[x][1].Size.Z + self.faces[x][2].Size.Z > self.faces[y][1].Size.Z + self.faces[y][2].Size.Z
		end)
		self.cracked = {}
		for n = 1, math.min(2, #widest) do
			local face = self.faces[widest[n]]
			for p = 1, 2 do
				local plate = face[p]
				local decal = Instance.new("Decal")
				decal.Name = "IceCrack"
				decal.Face = if plate.CFrame.RightVector:Dot(face.normal) >= 0 then Enum.NormalId.Right else Enum.NormalId.Left
				decal.Parent = plate
				table.insert(self.cracked, decal)
			end
		end
	end
	for _, decal in self.cracked do
		decal.Texture = texture
		decal.Transparency = transparency
	end
end

function Crystal.destroy(self: any)
	if self.gone then
		return
	end
	self.gone = true
	if self.stopFlight then
		self.stopFlight()
		self.stopFlight = nil
	end
	for _, face in self.faces do
		give(face[1], self.look)
		give(face[2], self.look)
	end
	table.clear(self.faces)
end

-- The crystal breaks: each plate becomes a shard thrown out from the axis, spinning, falling, fading.
function Crystal.shatter(self: any, rng: Random, seconds: number, flying: boolean): number
	if self.gone then
		return 0
	end
	if not flying or self.scale < 0.05 then
		self:destroy()
		return 0
	end
	local rules = self.look.shatter
	local center = self:center()
	local gravity = Vector3.new(0, -self.look.gravity, 0)
	local shards = {}
	for _, face in self.faces do
		for p = 1, 2 do
			local plate = face[p]
			local out = plate.Position - center
			out = if out.Magnitude > 1e-3 then out.Unit else Vector3.xAxis
			local speed = rules.speed[1] + (rules.speed[2] - rules.speed[1]) * rng:NextNumber()
			local up = rules.up[1] + (rules.up[2] - rules.up[1]) * rng:NextNumber()
			local axis = Vector3.new(rng:NextNumber() - 0.5, rng:NextNumber() - 0.5, rng:NextNumber() - 0.5)
			axis = if axis.Magnitude > 1e-3 then axis.Unit else Vector3.yAxis
			table.insert(shards, {
				plate = plate,
				velocity = out * speed + Vector3.yAxis * up,
				axis = axis,
				spin = rules.spin[1] + (rules.spin[2] - rules.spin[1]) * rng:NextNumber(),
				alpha = plate.Transparency,
			})
		end
	end
	local age = 0
	self.stopFlight = Crystal.drive(function(dt: number): boolean
		age += dt
		local t = math.clamp(age / seconds, 0, 1)
		local fade = math.clamp((t - rules.fadeFrom) / (1 - rules.fadeFrom), 0, 1)
		for _, shard in shards do
			shard.velocity += gravity * dt
			local cf = shard.plate.CFrame
			shard.plate.CFrame = CFrame.fromAxisAngle(shard.axis, shard.spin * dt) * (cf - cf.Position) + cf.Position + shard.velocity * dt
			shard.plate.Transparency = shard.alpha + (1 - shard.alpha) * fade
		end
		if t >= 1 then
			self.stopFlight = nil
			self:destroy()
			return true
		end
		return false
	end)
	return seconds
end

return Crystal
