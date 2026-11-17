--!strict
-- Lightning study: the instances of one discharge, created once and reused every drawing.
-- One invisible anchored holder Part under ctx.parent owns everything (Attachments, Beams, the
-- flipbook BillboardGuis, lights, the spark emitter): destroying it removes the whole effect.
--   pool:begin() ... pool:beam(...) for every piece segment ... pool:finish()
--       Beams are taken in order from the pool and created only when the pool is short; the ones
--       not used this drawing are disabled (never destroyed mid-effect).
--   pool:flipbook(name, adornee, size, rimTexture, coreTexture)  two stacked ImageLabels (a tinted
--       rim layer and a white core layer), cell chosen by ImageRectOffset
--   pool:destroy()
local Pool = {}
Pool.__index = Pool

export type BeamEntry = { beam: Beam, a0: Attachment, a1: Attachment, texture: string, color: Color3?, length: number, zOffset: number }

local Settings = require(script.Parent.Settings)

local GRID = Settings.FLIPBOOK_GRID
local CELL = Settings.FLIPBOOK_CELL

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
	local self = setmetatable({
		holder = holder,
		origin = origin,
		beams = {} :: { BeamEntry },
		used = 0,
		peak = 0,
		created = 0,
	}, Pool)
	return self
end

-- An attachment at a world position (the holder is axis-aligned at `origin`).
function Pool.attachment(self: any, name: string, position: Vector3, look: Vector3?): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = if look then CFrame.lookAt(position - self.origin, position - self.origin + look) else CFrame.new(position - self.origin)
	attachment.Parent = self.holder
	return attachment
end

function Pool.begin(self: any)
	self.used = 0
end

local function newEntry(self: any): BeamEntry
	local a0 = Instance.new("Attachment")
	a0.Name = "A0"
	a0.Parent = self.holder
	local a1 = Instance.new("Attachment")
	a1.Name = "A1"
	a1.Parent = self.holder
	local beam = Instance.new("Beam")
	beam.Name = "Segment"
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.FaceCamera = true
	beam.Segments = 1
	beam.CurveSize0 = 0
	beam.CurveSize1 = 0
	beam.LightEmission = 0
	beam.LightInfluence = 0
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureSpeed = 0
	beam.Parent = self.holder
	self.created += 1
	return { beam = beam, a0 = a0, a1 = a1, texture = "", color = nil, length = -1, zOffset = 0 }
end

-- One segment of a piece as a Beam from a to b with a width at each end (studs).
function Pool.beam(self: any, texture: string, a: Vector3, b: Vector3, width0: number, width1: number, color: Color3, textureLength: number, zOffset: number)
	self.used += 1
	local entry = self.beams[self.used]
	if not entry then
		entry = newEntry(self)
		self.beams[self.used] = entry
	end
	entry.a0.Position = a - self.origin
	entry.a1.Position = b - self.origin
	local beam = entry.beam
	if entry.texture ~= texture then
		beam.Texture = texture
		entry.texture = texture
	end
	if entry.color ~= color then
		beam.Color = ColorSequence.new(color)
		entry.color = color
	end
	if entry.length ~= textureLength then
		beam.TextureLength = textureLength
		entry.length = textureLength
	end
	if entry.zOffset ~= zOffset then
		beam.ZOffset = zOffset
		entry.zOffset = zOffset
	end
	beam.Width0 = width0
	beam.Width1 = width1
	beam.Enabled = true
end

-- Disables the Beams this drawing did not use.
function Pool.finish(self: any)
	for index = self.used + 1, #self.beams do
		local beam = self.beams[index].beam
		if beam.Enabled then
			beam.Enabled = false
		end
	end
	if self.used > self.peak then
		self.peak = self.used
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
	return { gui = gui, layers = layers, size = size, cell = -1 }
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
	local size = book.size * (scale or 1)
	book.gui.Size = UDim2.fromScale(size, size)
	book.gui.Enabled = true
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
	return { gui = gui, image = image, size = size, alpha = -1 }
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
	local size = glow.size * (scale or 1)
	glow.gui.Size = UDim2.fromScale(size, size)
	glow.gui.Enabled = true
end

function Pool.destroy(self: any)
	if self.holder.Parent then
		self.holder:Destroy()
	end
	table.clear(self.beams)
end

return Pool
