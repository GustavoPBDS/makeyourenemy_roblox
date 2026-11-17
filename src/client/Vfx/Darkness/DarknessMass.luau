-- Darkness kit: a shadow mass = torn lobes laid over each other on ONE GUI canvas, in three layers: every lobe's
-- dilated cell tinted rim, then every lobe's body cell tinted band, then every lobe's eroded cell tinted core.
-- The union reads as a single silhouette: a thin rim only on its outside, a deep-violet band inside the edge,
-- a near-black core, with no seams between the lobes. In the air the canvas is a BillboardGui (it faces the
-- camera: the same mass from any side); on a surface it is a SurfaceGui lying on it (a stain read from above
-- and at a slant). LightInfluence 0: the colours are the drawing's, so the rim keeps the mass legible on a dark
-- map without lighting anything. The lobes move only on held drawings (the scenes call draw on their steps).
--   Mass.layout(rng, count, style) -> lobes          style "orb" (bunched, smearable back lobes) | "pool" (wide)
--   Mass.billboard(fx, span, lobes) / Mass.ground(fx, cframe, span, lobes) -> mass   (Null: texture unpublished)
--   Mass.surface(position, normal, lift) -> CFrame   a ground canvas lying on that surface
--   mass:draw(p)   p: radius, spread, grow, swirl, trail (0..1), trailDir (Vector2, canvas axes), boil (step),
--                  alpha, rim (opacity share), rimColor, frag (0..1: the lobes fly apart, shrink, vanish one by
--                  one), lobes (how many drawn)
--   mass:place(position | cframe)  mass:hide()  mass:destroy()
--   Mass.alive() (lobe labels shown, all plays) / Mass.reserved() (idle canvases) / Mass.drain()
local Fx = require(script.Parent.DarknessFx)

local Mass = {}
Mass.__index = Mass

local CELL = 256 -- DarknessMass: 4x4 cells of 256, row by row
local SHAPES = 5 -- cells 0-4 dilated (rim), 5-9 body (band), 10-14 eroded (core)
local GOLDEN = 2.39996
local WHITE = Color3.new(1, 1, 1)

local reserve = { billboard = {} :: { any }, ground = {} :: { any } }
local alive = 0

local Null = setmetatable({}, {
	__index = function()
		return function() end
	end,
})

local function cellOffset(index: number): Vector2
	return Vector2.new((index % 4) * CELL, math.floor(index / 4) * CELL)
end

function Mass.layout(rng: Random, count: number, style: string): { any }
	local lobes = {}
	local base = rng:NextNumber() * math.pi * 2
	local bias = rng:NextNumber() * math.pi * 2 -- one side reaches further: never a round outline
	for index = 1, count do
		local angle = base + (index - 1) * GOLDEN + (rng:NextNumber() - 0.5) * 0.6
		local reach = if index == 1 then 0.08 else 0.3 + rng:NextNumber() * 0.34
		local size = if index == 1 then 1.05 else 0.58 + rng:NextNumber() * 0.32
		reach *= 1 + 0.35 * math.cos(angle - bias)
		if style == "pool" then
			reach *= 1.25
			size *= 0.95
		end
		table.insert(lobes, {
			angle = angle,
			reach = reach,
			size = size,
			shape = rng:NextInteger(0, SHAPES - 1),
			turn = rng:NextNumber() * 360,
			seed = rng:NextNumber() * 100,
			fly = 0.8 + rng:NextNumber() * 1.2,
			fadeAt = rng:NextNumber() * 0.5,
			tail = if style == "orb" and count >= 4 and index > count - 3 then index - (count - 3) else nil,
		})
	end
	return lobes
end

local function newCanvas(kind: string): any
	local canvas = { kind = kind, labels = {}, tints = {} }
	if kind == "billboard" then
		local gui = Instance.new("BillboardGui")
		gui.Name = "DarknessMass"
		gui.LightInfluence = 0
		gui.Brightness = 1
		gui.AlwaysOnTop = false
		gui.ClipsDescendants = false
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		canvas.gui = gui
	else
		local part = Instance.new("Part")
		part.Name = "DarknessStain"
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		local gui = Instance.new("SurfaceGui")
		gui.Name = "DarknessStain"
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.LightInfluence = 0
		gui.Brightness = 1
		gui.AlwaysOnTop = false
		gui.ClipsDescendants = true
		gui.ZOffset = 1
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.Parent = part
		canvas.part, canvas.gui = part, gui
	end
	return canvas
end

local function label(gui: Instance, z: number): ImageLabel
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.ImageRectSize = Vector2.new(CELL, CELL)
	image.ZIndex = z
	image.Visible = false
	image.Parent = gui
	return image
end

function Mass.alive(): number
	return alive
end

function Mass.reserved(): number
	return #reserve.billboard + #reserve.ground
end

function Mass.drain()
	for _, list in reserve do
		for _, canvas in list do
			(canvas.part or canvas.gui):Destroy()
		end
		table.clear(list)
	end
end

function Mass.surface(position: Vector3, normal: Vector3, lift: number): CFrame
	local up = if normal.Magnitude > 1e-3 then normal.Unit else Vector3.yAxis
	local reference = if math.abs(up.Y) < 0.95 then Vector3.yAxis else Vector3.xAxis
	return CFrame.fromMatrix(position + up * lift, reference:Cross(up).Unit, up)
end

local function new(fx: any, kind: string, span: number, lobes: { any }): any
	if not Fx.ready("DarknessMass") then
		return Null
	end
	local canvas = table.remove(reserve[kind]) or newCanvas(kind)
	local self = setmetatable({ fx = fx, look = fx.look, kind = kind, canvas = canvas, span = span, lobes = lobes, shown = 0 }, Mass)
	local image = Fx.id("DarknessMass")
	-- one triple of labels per lobe (rim z1, band z2, core z3), each on its lobe's cells
	for index, lobe in lobes do
		local triple = canvas.labels[index]
		if not triple then
			triple = { label(canvas.gui, 1), label(canvas.gui, 2), label(canvas.gui, 3) }
			canvas.labels[index] = triple
		end
		for version = 1, 3 do
			local item = triple[version]
			item.Image = image
			item.ImageRectOffset = cellOffset((version - 1) * SHAPES + lobe.shape)
			item.ImageColor3 = WHITE
		end
		canvas.tints[index] = nil
	end
	if kind == "billboard" then
		local attachment = Instance.new("Attachment")
		attachment.Name = "DarknessMass"
		attachment.Parent = fx.holder
		self.attachment = attachment
		canvas.gui.Size = UDim2.fromScale(span, span)
		canvas.gui.Parent = attachment
	else
		canvas.part.Size = Vector3.new(span, 0.05, span)
		canvas.gui.PixelsPerStud = fx.look.canvas.pixelsPerStud
		canvas.part.Parent = fx.holder
	end
	return self
end

function Mass.billboard(fx: any, span: number, lobes: { any }): any
	return new(fx, "billboard", span, lobes)
end

function Mass.ground(fx: any, cframe: CFrame, span: number, lobes: { any }): any
	local mass = new(fx, "ground", span, lobes)
	mass:place(cframe)
	return mass
end

function Mass.place(self: any, where: Vector3 | CFrame)
	if self.gone then
		return
	end
	if self.kind == "billboard" then
		self.attachment.Position = (where :: Vector3) - self.fx.holder.Position
	else
		self.canvas.part.CFrame = where :: CFrame
	end
end

local function show(self: any, count: number)
	if count == self.shown then
		return
	end
	for index, triple in self.canvas.labels do
		local visible = index <= count
		for version = 1, 3 do
			triple[version].Visible = visible
		end
	end
	alive += (count - self.shown) * 3
	self.shown = count
end

function Mass.draw(self: any, p: { [string]: any })
	if self.gone then
		return
	end
	local look = self.look
	local R = p.radius
	local S = self.span
	local count = math.min(p.lobes or #self.lobes, #self.lobes)
	local boil = p.boil or 0
	local spread = p.spread or 1
	local grow = p.grow or 1
	local alpha = math.clamp(p.alpha or 1, 0, 1)
	local frag = math.clamp(p.frag or 0, 0, 1)
	local trail = p.trail or 0
	local trailDir: Vector2 = p.trailDir or Vector2.new(-1, 0)
	local trailTurn = math.deg(math.atan2(trailDir.Y, trailDir.X))
	local rimColor = p.rimColor or look.colors.rim
	local rimShare = p.rim or 1
	local wander = look.boil
	local swirl = p.swirl or 0
	local opacity = { look.opacity.rim * rimShare, look.opacity.band, look.opacity.core }
	if R <= 0 or alpha <= 0 then
		show(self, 0)
		return
	end
	show(self, count)
	for index = 1, count do
		local lobe = self.lobes[index]
		local triple = self.canvas.labels[index]
		local a = lobe.angle + swirl
		local reach = lobe.reach * spread
		local x = (math.cos(a) * reach + math.sin(boil * 1.7 + lobe.seed) * wander) * R
		local y = (math.sin(a) * reach + math.cos(boil * 1.3 + lobe.seed * 1.7) * wander) * R
		local size = lobe.size * grow * R * 2 * (1 + 0.08 * math.sin(boil * 2.1 + lobe.seed))
		local sx, sy = size, size
		local turn = lobe.turn + math.deg(swirl) + 7 * math.sin(boil * 0.9 + lobe.seed) -- a turning pool turns its lobes
		if trail > 0 and lobe.tail then
			-- the back lobes leave the mass along the screen motion, stretched: the smear of a heavy body
			local j = lobe.tail
			x = x * (1 - trail) + trailDir.X * R * (0.55 + 0.5 * j) * trail
			y = y * (1 - trail) + trailDir.Y * R * (0.55 + 0.5 * j) * trail
			local shrink = 1 - 0.12 * j * trail
			sx = size * shrink * (1 + 0.45 * j * trail)
			sy = size * shrink * (1 - 0.22 * trail)
			turn = trailTurn + 6 * math.sin(boil * 1.1 + lobe.seed)
		end
		local lobeAlpha = alpha
		if frag > 0 then
			x += math.cos(a) * R * lobe.fly * frag
			y += math.sin(a) * R * lobe.fly * frag
			local shrink = 1 - 0.6 * frag
			sx *= shrink
			sy *= shrink
			lobeAlpha *= math.clamp(1 - (frag - lobe.fadeAt) / (1 - lobe.fadeAt), 0, 1)
		end
		local position = UDim2.fromScale(0.5 + x / S, 0.5 + y / S)
		local dimensions = UDim2.fromScale(sx / S, sy / S)
		for version = 1, 3 do
			local item = triple[version]
			item.Position = position
			item.Size = dimensions
			item.Rotation = turn
			item.ImageTransparency = 1 - math.clamp(lobeAlpha * opacity[version], 0, 1)
		end
		if self.canvas.tints[index] ~= rimColor then
			triple[1].ImageColor3 = rimColor
			triple[2].ImageColor3 = look.colors.band
			triple[3].ImageColor3 = look.colors.core
			self.canvas.tints[index] = rimColor
		end
	end
end

function Mass.hide(self: any)
	if not self.gone then
		show(self, 0)
	end
end

function Mass.destroy(self: any)
	if self.gone then
		return
	end
	show(self, 0)
	self.gone = true
	local canvas = self.canvas
	local list = reserve[self.kind]
	if canvas.part then
		canvas.part.Parent = nil
	else
		canvas.gui.Parent = nil
	end
	if #list < self.look.reserve.canvases then
		table.insert(list, canvas)
	else
		(canvas.part or canvas.gui):Destroy()
	end
end

return Mass
