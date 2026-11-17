--!strict
-- Lightning study: the instances of one discharge, reused every drawing.
-- One invisible anchored holder Part under ctx.parent owns everything (Beams, Attachments, flipbook
-- BillboardGuis, lights, the spark emitter): destroying it removes the whole effect.
--
-- Layers (2026-11-17, after the Studio stress runs): each part of the effect (charge arcs, channel, small
-- arcs, surface arcs...) draws into its own Layer and is rewritten only when its content changes (its
-- key): a held drawing costs nothing. A Layer that shrinks or hides gives its Beams and Attachments back
-- to the discharge's free lists, so the discharge never holds much more than one frame needs.
--   local layer = pool:layer("Channel")
--   if layer:wants(key) then layer:begin(key) ... layer:point(position) / layer:beam(...) ... layer:finish() end
--   layer:hide()
-- Attachments are separate from Beams: the band and the core of a segment, and two segments meeting at
-- a straight joint, use the same Attachment.
-- Shared reserve (between discharges): a discharge past its pulses gives its idle Beams and Attachments
-- to Pool.shared (unparented: nothing is drawn, nothing is left in the lab folder); the next discharge
-- takes them back before creating new ones (overlapping waves stop doubling the instances). The effect
-- empties it (Pool.drain) when the last discharge ends.
-- Counters for LIGHTNING_STUDY_COST: beams / attachments held now, created, taken from the reserve,
-- beams enabled (now and peak), property writes, seconds spent creating instances.
local Settings = require(script.Parent.Settings)

local GRID = Settings.FLIPBOOK_GRID
local CELL = Settings.FLIPBOOK_CELL

local Pool = {}
Pool.__index = Pool

local Layer = {}
Layer.__index = Layer

Pool.shared = { beams = {} :: { any }, points = {} :: { any }, enabled = true }

type BeamEntry = {
	beam: Beam,
	enabled: boolean,
	texture: string,
	color: Color3?,
	length: number,
	z: number,
	w0: number,
	w1: number,
	a0: Attachment?,
	a1: Attachment?,
}
type PointEntry = { attachment: Attachment, position: Vector3? }

function Pool.new(parent: Instance, origin: Vector3)
	local holder = Instance.new("Part")
	holder.Name = "LightningStudy"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(origin)
	holder.Parent = parent
	return setmetatable({
		holder = holder,
		origin = origin,
		freeBeams = {} :: { BeamEntry },
		freePoints = {} :: { PointEntry },
		layers = {} :: { [string]: any },
		beams = 0, -- Beam instances held now (created here or taken from the shared reserve)
		attachments = 0, -- Attachment instances held now for the pieces
		createdBeams = 0,
		createdPoints = 0,
		reusedBeams = 0, -- taken from the shared reserve
		reusedPoints = 0,
		enabled = 0, -- Beams enabled now
		peakEnabled = 0,
		writes = 0, -- property writes on Beams and Attachments
		createSeconds = 0,
	}, Pool)
end

local function newBeam(self: any): BeamEntry
	local started = os.clock()
	local beam = Instance.new("Beam")
	beam.Name = "Segment"
	beam.Enabled = false
	beam.FaceCamera = true
	beam.Segments = 1
	beam.CurveSize0 = 0
	beam.CurveSize1 = 0
	beam.LightEmission = 0
	beam.LightInfluence = 0
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureSpeed = 0
	beam.Parent = self.holder
	self.createSeconds += os.clock() - started
	self.beams += 1
	self.createdBeams += 1
	return { beam = beam, enabled = false, texture = "", color = nil, length = -1, z = 0, w0 = -1, w1 = -1, a0 = nil, a1 = nil }
end

local function newPoint(self: any): PointEntry
	local started = os.clock()
	local attachment = Instance.new("Attachment")
	attachment.Name = "P"
	attachment.Parent = self.holder
	self.createSeconds += os.clock() - started
	self.attachments += 1
	self.createdPoints += 1
	return { attachment = attachment, position = nil }
end

local function takeBeam(self: any): any
	local entry = table.remove(self.freeBeams)
	if entry then
		return entry
	end
	entry = table.remove(Pool.shared.beams)
	if entry then
		entry.beam.Parent = self.holder
		self.beams += 1
		self.reusedBeams += 1
		return entry
	end
	return newBeam(self)
end

local function takePoint(self: any): any
	local entry = table.remove(self.freePoints)
	if entry then
		return entry
	end
	entry = table.remove(Pool.shared.points)
	if entry then
		entry.position = nil -- relative to another holder before
		entry.attachment.Parent = self.holder
		self.attachments += 1
		self.reusedPoints += 1
		return entry
	end
	return newPoint(self)
end

-- Makes sure `beams` / `attachments` idle instances are ready ahead of need (the charge spreads this over
-- its frames instead of creating everything on the frame the first pulse lands): from the shared reserve
-- first, created only when it is empty.
function Pool.reserve(self: any, beams: number, attachments: number)
	for _ = #self.freeBeams + 1, beams do
		table.insert(self.freeBeams, takeBeam(self))
	end
	for _ = #self.freePoints + 1, attachments do
		table.insert(self.freePoints, takePoint(self))
	end
end

-- Gives this discharge's idle instances to the shared reserve (up to its cap; the rest stays here and
-- goes with the holder).
function Pool.donate(self: any)
	local shared = Pool.shared
	if not shared.enabled then
		return
	end
	while #self.freeBeams > 0 and #shared.beams < Settings.SHARED_RESERVE_MAX do
		local entry = table.remove(self.freeBeams)
		entry.beam.Parent = nil
		table.insert(shared.beams, entry)
		self.beams -= 1
	end
	while #self.freePoints > 0 and #shared.points < Settings.SHARED_RESERVE_MAX do
		local entry = table.remove(self.freePoints)
		entry.attachment.Parent = nil
		table.insert(shared.points, entry)
		self.attachments -= 1
	end
end

-- Destroys the shared reserve (the effect calls it when no discharge is left).
function Pool.drain()
	for _, entry in Pool.shared.beams do
		entry.beam:Destroy()
	end
	for _, entry in Pool.shared.points do
		entry.attachment:Destroy()
	end
	table.clear(Pool.shared.beams)
	table.clear(Pool.shared.points)
end

-- Frees every layer (before donating everything at the end of a discharge).
function Pool.releaseAll(self: any)
	for _, layer in self.layers do
		layer:hide()
	end
end

-- A fixed attachment at a world position (the hand, the target), not part of the free lists.
function Pool.attachment(self: any, name: string, position: Vector3, look: Vector3?): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = if look then CFrame.lookAt(position - self.origin, position - self.origin + look) else CFrame.new(position - self.origin)
	attachment.Parent = self.holder
	return attachment
end

function Pool.layer(self: any, name: string)
	local layer = self.layers[name]
	if not layer then
		layer = setmetatable({ pool = self, name = name, beams = {}, points = {}, usedBeams = 0, usedPoints = 0, key = nil }, Layer)
		self.layers[name] = layer
	end
	return layer
end

-- true when the layer must be rewritten for `key` (its content changed).
function Layer.wants(self: any, key: any): boolean
	return self.key ~= key
end

function Layer.begin(self: any, key: any)
	self.key = key
	self.usedBeams = 0
	self.usedPoints = 0
end

-- An attachment of this drawing at a world position.
function Layer.point(self: any, position: Vector3): Attachment
	local pool = self.pool
	self.usedPoints += 1
	local entry = self.points[self.usedPoints]
	if not entry then
		entry = takePoint(pool)
		self.points[self.usedPoints] = entry
	end
	local relative = position - pool.origin
	if entry.position ~= relative then
		entry.attachment.Position = relative
		entry.position = relative
		pool.writes += 1
	end
	return entry.attachment
end

-- A segment between two attachments of this drawing, with a width at each end (studs).
function Layer.beam(self: any, a0: Attachment, a1: Attachment, texture: string, width0: number, width1: number, color: Color3, textureLength: number, zOffset: number)
	local pool = self.pool
	self.usedBeams += 1
	local entry = self.beams[self.usedBeams]
	if not entry then
		entry = takeBeam(pool)
		self.beams[self.usedBeams] = entry
	end
	local beam = entry.beam
	local writes = 0
	if entry.a0 ~= a0 then
		beam.Attachment0 = a0
		entry.a0 = a0
		writes += 1
	end
	if entry.a1 ~= a1 then
		beam.Attachment1 = a1
		entry.a1 = a1
		writes += 1
	end
	if entry.texture ~= texture then
		beam.Texture = texture
		entry.texture = texture
		writes += 1
	end
	if entry.color ~= color then
		beam.Color = ColorSequence.new(color)
		entry.color = color
		writes += 1
	end
	if entry.length ~= textureLength then
		beam.TextureLength = textureLength
		entry.length = textureLength
		writes += 1
	end
	if entry.z ~= zOffset then
		beam.ZOffset = zOffset
		entry.z = zOffset
		writes += 1
	end
	if entry.w0 ~= width0 then
		beam.Width0 = width0
		entry.w0 = width0
		writes += 1
	end
	if entry.w1 ~= width1 then
		beam.Width1 = width1
		entry.w1 = width1
		writes += 1
	end
	if not entry.enabled then
		beam.Enabled = true
		entry.enabled = true
		pool.enabled += 1
		writes += 1
	end
	pool.writes += writes
end

-- Gives back what this layer holds beyond `beams` / `points` (disabled, to the discharge's free lists).
local function release(self: any, beams: number, points: number)
	local pool = self.pool
	for index = #self.beams, beams + 1, -1 do
		local entry = table.remove(self.beams, index) :: BeamEntry
		if entry.enabled then
			entry.beam.Enabled = false
			entry.enabled = false
			pool.enabled -= 1
			pool.writes += 1
		end
		table.insert(pool.freeBeams, entry)
	end
	for index = #self.points, points + 1, -1 do
		table.insert(pool.freePoints, table.remove(self.points, index))
	end
end

function Layer.finish(self: any)
	release(self, self.usedBeams, self.usedPoints)
	local pool = self.pool
	if pool.enabled > pool.peakEnabled then
		pool.peakEnabled = pool.enabled
	end
end

-- Hides the layer and frees everything it holds.
function Layer.hide(self: any)
	if self.key ~= nil or #self.beams > 0 then
		release(self, 0, 0)
		self.key = nil
	end
end

-- A flipbook: a BillboardGui on `adornee` with a tinted rim layer and a white core layer.
function Pool.flipbook(self: any, name: string, adornee: Attachment, size: number, rimTexture: string, coreTexture: string, rimColor: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Adornee = adornee
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local layers = {}
	for index, spec in { { rimTexture, rimColor }, { coreTexture, Color3.new(1, 1, 1) } } do
		if spec[1] ~= "" then
			local image = Instance.new("ImageLabel")
			image.Name = if index == 1 then "Rim" else "Core"
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			image.Image = spec[1]
			image.ImageColor3 = spec[2]
			image.ImageRectSize = Vector2.new(CELL, CELL)
			image.ZIndex = index
			image.Parent = gui
			table.insert(layers, image)
		end
	end
	gui.Parent = self.holder
	return { gui = gui, layers = layers, size = size, cell = -1, scale = -1 }
end

-- Shows one cell (nil hides the flipbook); `transparency` fades both layers.
function Pool.showCell(book: any, cell: number?, scale: number?, transparency: number?)
	if cell == nil or #book.layers == 0 then
		if book.gui.Enabled then
			book.gui.Enabled = false
		end
		return
	end
	if book.cell ~= cell then
		local offset = Vector2.new((cell % GRID) * CELL, math.floor(cell / GRID) * CELL)
		for _, image in book.layers do
			image.ImageRectOffset = offset
		end
		book.cell = cell
	end
	local fade = transparency or 0
	if book.fade ~= fade then
		for _, image in book.layers do
			image.ImageTransparency = fade
		end
		book.fade = fade
	end
	local wanted = scale or 1
	if book.scale ~= wanted then
		local size = book.size * wanted
		book.gui.Size = UDim2.fromScale(size, size)
		book.scale = wanted
	end
	if not book.gui.Enabled then
		book.gui.Enabled = true
	end
end

-- A soft local glow (one tinted ImageLabel on a BillboardGui); nil while its texture is unpublished.
function Pool.glow(self: any, name: string, adornee: Attachment, size: number, texture: string, color: Color3)
	if texture == "" then
		return nil
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Adornee = adornee
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local image = Instance.new("ImageLabel")
	image.Name = "Glow"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = texture
	image.ImageColor3 = color
	image.Parent = gui
	gui.Parent = self.holder
	return { gui = gui, image = image, size = size, alpha = -1, scale = -1 }
end

-- alpha 0 hides it; the glow is never opaque (it adds a little light, it does not draw).
function Pool.showGlow(glow: any, alpha: number, scale: number?)
	if glow == nil then
		return
	end
	if alpha <= 0 then
		if glow.gui.Enabled then
			glow.gui.Enabled = false
		end
		return
	end
	if glow.alpha ~= alpha then
		glow.image.ImageTransparency = 1 - math.clamp(alpha, 0, 1)
		glow.alpha = alpha
	end
	local wanted = scale or 1
	if glow.scale ~= wanted then
		local size = glow.size * wanted
		glow.gui.Size = UDim2.fromScale(size, size)
		glow.scale = wanted
	end
	if not glow.gui.Enabled then
		glow.gui.Enabled = true
	end
end

function Pool.destroy(self: any)
	if self.holder.Parent then
		self.holder:Destroy()
	end
	table.clear(self.freeBeams)
	table.clear(self.freePoints)
	table.clear(self.layers)
	self.enabled = 0
end

return Pool
