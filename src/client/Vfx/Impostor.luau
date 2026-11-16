-- Multi-angle impostor: a mass drawn in 3D, shown as one animated sprite per band
-- of view angle (method and numbers: docs/art-production/methods/IMPOSTOR.md).
-- A kit piece like Particles: a look calls it from its projectile(holder, scope).
-- Technical support only: it draws whatever atlas it is given and decides nothing
-- artistic.
--
--   local impostor, missing = Impostor.attach(holder, spec, scope)
--       holder: a BasePart (looks along the flight / the surface normal) or an
--       Attachment (a hand). nil (+ the missing texture keys) when a sheet is not
--       published: the look then draws its fallback. Ends with the scope, the
--       holder, or :destroy().
--   impostor:finish()          plays the `outro` clip (if any), then removes itself. A scope
--                              that fades calls it (:fade); a scope destroyed removes at once
--   impostor:setScale(scale)   resizes (1 = spec.size), e.g. a burn shrinking over time
--   impostor:own(instance)     removed together with the impostor (a holder that must
--                              outlive a fading scope until the outro ends)
--   Impostor.stats() / Impostor.resetStats()     counters for the VFX Lab report; stats().sheets =
--                                                drawings per sheet key, stats().formats = how each
--                                                sheet was read (which atlas was really drawn)
--   Impostor.resetPeak()                         peak = what is active now (the lab calls it per run)
--   Impostor.check(spec) -> reason?              validation (nil = usable)
--   Impostor.missing(spec) -> { key }            sheets without a published id
--
-- Conventions (IMPOSTOR.md section 1):
--   view angle  degrees between "towards the camera" and the trail (the opposite of
--               the motion): 0 = seen from behind, 90 = side, 180 = from the front.
--   cell "up"   is always the projected trail: the sprite is turned on screen to align
--               with it; looking along the flight (no visible trail) it keeps its last turn.
--   anchor      the pixel of the cell that sits on the holder (the head of the mass);
--               the sprite turns around it.
--   rows        a row changes only when the drawing changes, with hysteresis; no cross-fade.
--
-- spec:
--   angles         { deg, ... } view angle of each row, ascending, 0..180
--   sheets         { tex, ... } Config/VfxAssets.Textures keys, or literal ids
--                  ("rbxassetid://<n>", "rbxasset://...") for lab probes
--   packing        "PerAngle": sheet i holds row i from its first cell.
--                  "Packed": rows one after another across the sheets.
--                  Default: PerAngle when #sheets == #angles, else Packed.
--   grid           { columns = 4, rows = 4 } cells per sheet
--   cellPixels     pixel size of one square cell (256, 128, ...)
--   cellsPerAngle  Packed only: cells of one row (default: end of the loop)
--   loop           { from = 3, count = 12, holds = { 2, ... }?, startAt = 4? } cells of the
--                  drawing cycle in a row (default: every cell of the row); `startAt` = the
--                  loop drawing (0-based) played first after the intro
--   intro          { from = 0, count = 3, holds = ...? } played once before the loop (optional)
--   outro          { from, count, holds? } played by :finish(), then the impostor ends (optional)
--   once           true: the loop plays once and holds its last drawing
--   fps            base frame rate; a drawing lasts holds[i] frames of it (default 1)
--   size           studs: world width of one cell
--   anchor         Vector2, fraction of the cell (default 0.5, 0.5)
--   rotate         false: never turned (up = screen up: hand, impact, burn). Default true
--   angleMode      "trail" (default): rows by the angle to the trail (flight).
--                  "surface": rows by the horizontal angle between (camera - holder) and the
--                  holder's LookVector (a surface normal), capped at the last row; seen from
--                  the other side the cell is mirrored (`mirror = false` to disable,
--                  `mirrorInvert = true` to swap the side)
--   hysteresis     degrees past the midpoint between two rows before switching
--   minTrail       0..1: below this projected trail length relative to the sprite, the
--                  turn is kept (default 0.25: a quarter of the sprite)
--   color, transparency, brightness, lightInfluence (0), alwaysOnTop (false),
--   maxDistance (GameConfig.Vfx.MaxDistance)
--   low            a whole spec used instead at the Low quality tier (fewer rows, smaller atlas)
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Rules = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig")).Vfx
local Log = require(Shared:WaitForChild("Log"))
local Library = require(script.Parent.Library)
local Quality = require(script.Parent.Quality)

local MODULE = "VfxImpostor"
local DEFAULT_FPS = 12
local DEFAULT_HYSTERESIS = 6 -- degrees (IMPOSTOR.md section 3: 6-8)
local DEFAULT_MIN_TRAIL = 0.25 -- a quarter of the sprite (Fireball V2 manifest), about 14 degrees off the line of sight
local OUTRO_KEY = 1e6 -- drawing keys of the outro start here (never equal to an intro / loop key)
local TRAIL_PROBE = 1 -- studs behind the holder used to find the projected trail
local NEAR = 0.05 -- studs in front of the camera below which nothing is projected

local Impostor = {}

local active: { [any]: boolean } = {}
local activeCount = 0
local loop: RBXScriptConnection? = nil
local preloaded: { [string]: boolean } = {}
local reported: { [string]: boolean } = {}
local stats = { created = 0, destroyed = 0, missing = 0, switches = 0, drawings = 0, frames = 0, updateSeconds = 0, peak = 0 }
local sheetDrawings: { [string]: number } = {} -- drawings per sheet key (counters only: nothing reads them to draw)
local sheetFormats: { [string]: string } = {} -- "Packed 8x8 @128 px" per sheet key

---------------------------------------------------------------- pure parts (tested one by one)

local function isLiteral(texture: string): boolean
	return string.match(texture, "^rbxassetid://") ~= nil or string.match(texture, "^rbxasset://") ~= nil or string.match(texture, "^https?://") ~= nil
end

-- (id, published?) of one sheet.
local function resolveTexture(texture: string): (string, boolean)
	if isLiteral(texture) then
		return texture, true
	end
	local id, custom = Library.texture(texture)
	return id, custom
end

local function packingOf(spec): string
	return spec.packing or (if #spec.sheets == #spec.angles then "PerAngle" else "Packed")
end

local function perSheet(spec): number
	return spec.grid.columns * spec.grid.rows
end

local function loopOf(spec)
	if spec.loop then
		return spec.loop
	end
	local count = if packingOf(spec) == "PerAngle" then perSheet(spec) else spec.cellsPerAngle
	return { from = 0, count = count }
end

local function cellsPerAngle(spec): number
	if packingOf(spec) == "PerAngle" then
		return perSheet(spec)
	end
	local clip = loopOf(spec)
	return spec.cellsPerAngle or clip.from + clip.count
end

function Impostor.check(spec: any): string?
	if type(spec) ~= "table" then
		return "spec is not a table"
	end
	if type(spec.angles) ~= "table" or #spec.angles == 0 then
		return "angles must be a non-empty list"
	end
	local last = -1
	for _, angle in spec.angles do
		if type(angle) ~= "number" or angle < 0 or angle > 180 or angle <= last then
			return "angles must ascend within 0..180"
		end
		last = angle
	end
	if type(spec.sheets) ~= "table" or #spec.sheets == 0 then
		return "sheets must be a non-empty list"
	end
	for _, sheet in spec.sheets do
		if type(sheet) ~= "string" or sheet == "" then
			return "sheets must be texture keys or ids"
		end
	end
	if type(spec.grid) ~= "table" or type(spec.grid.columns) ~= "number" or type(spec.grid.rows) ~= "number" or spec.grid.columns < 1 or spec.grid.rows < 1 then
		return "grid must be { columns, rows }"
	end
	if type(spec.cellPixels) ~= "number" or spec.cellPixels <= 0 then
		return "cellPixels must be positive"
	end
	if type(spec.size) ~= "number" or spec.size <= 0 then
		return "size must be positive (studs)"
	end
	local packing = packingOf(spec)
	if packing ~= "PerAngle" and packing ~= "Packed" then
		return "packing must be PerAngle or Packed"
	end
	if packing == "PerAngle" and #spec.sheets ~= #spec.angles then
		return "PerAngle needs one sheet per angle"
	end
	if packing == "Packed" and spec.loop == nil and spec.cellsPerAngle == nil then
		return "Packed needs loop or cellsPerAngle"
	end
	local rowCells = cellsPerAngle(spec)
	for _, clip in { loopOf(spec), spec.intro or false, spec.outro or false } do
		if clip == false then
			continue
		end
		if type(clip.from) ~= "number" or type(clip.count) ~= "number" or clip.from < 0 or clip.count < 1 or clip.from + clip.count > rowCells then
			return "loop / intro / outro must be { from, count } inside one row"
		end
		if clip.holds ~= nil and (type(clip.holds) ~= "table" or #clip.holds ~= clip.count) then
			return "holds must have one entry per drawing"
		end
		for _, hold in clip.holds or {} do
			if type(hold) ~= "number" or hold <= 0 then
				return "holds must be positive"
			end
		end
	end
	if packing == "PerAngle" and rowCells > perSheet(spec) then
		return "a row does not fit in one sheet"
	end
	if packing == "Packed" and #spec.angles * rowCells > #spec.sheets * perSheet(spec) then
		return "the rows do not fit in the sheets"
	end
	local startAt = loopOf(spec).startAt
	if startAt ~= nil and (type(startAt) ~= "number" or startAt < 0 or startAt >= loopOf(spec).count or startAt % 1 ~= 0) then
		return "loop.startAt must be a drawing of the loop (0-based)"
	end
	if spec.angleMode ~= nil and spec.angleMode ~= "trail" and spec.angleMode ~= "surface" then
		return "angleMode must be trail or surface"
	end
	if spec.fps ~= nil and (type(spec.fps) ~= "number" or spec.fps <= 0) then
		return "fps must be positive"
	end
	if spec.hysteresis ~= nil and (type(spec.hysteresis) ~= "number" or spec.hysteresis < 0) then
		return "hysteresis must be >= 0"
	end
	if spec.low ~= nil then
		local reason = Impostor.check(spec.low)
		if reason then
			return "low: " .. reason
		end
	end
	return nil
end

-- Keys of the sheets that have no published id (literal ids always count as published).
function Impostor.missing(spec: any): { string }
	local list = {}
	for _, sheet in spec.sheets do
		local _, published = resolveTexture(sheet)
		if not published then
			table.insert(list, sheet)
		end
	end
	return list
end

-- Sheet index and pixel offset of cell `index` (0-based, inside the row) of `row` (1-based).
function Impostor.cell(spec: any, row: number, index: number): (number, Vector2)
	local sheet, linear
	if packingOf(spec) == "PerAngle" then
		sheet, linear = row, index
	else
		local absolute = (row - 1) * cellsPerAngle(spec) + index
		sheet = absolute // perSheet(spec) + 1
		linear = absolute % perSheet(spec)
	end
	local column = linear % spec.grid.columns
	local line = linear // spec.grid.columns
	return sheet, Vector2.new(column * spec.cellPixels, line * spec.cellPixels)
end

-- The row to show: stays on `current` until the angle passes the midpoint to a
-- neighbour by more than `margin` degrees (nil current = the nearest row).
function Impostor.pickRow(angles: { number }, current: number?, viewAngle: number, margin: number): number
	if current == nil then
		local best, bestError = 1, math.huge
		for index, angle in angles do
			local error = math.abs(angle - viewAngle)
			if error < bestError then
				best, bestError = index, error
			end
		end
		return best
	end
	local row = current
	while row < #angles and viewAngle > (angles[row] + angles[row + 1]) / 2 + margin do
		row += 1
	end
	while row > 1 and viewAngle < (angles[row - 1] + angles[row]) / 2 - margin do
		row -= 1
	end
	return row
end

-- View angle in degrees (0 = camera behind the mass, looking where it goes).
function Impostor.viewAngle(cameraPosition: Vector3, position: Vector3, direction: Vector3): number
	local toCamera = cameraPosition - position
	if toCamera.Magnitude < 1e-6 or direction.Magnitude < 1e-6 then
		return 90
	end
	local cosine = math.clamp(toCamera.Unit:Dot(-direction.Unit), -1, 1)
	return math.deg(math.acos(cosine))
end

-- "surface" mode: horizontal angle (degrees, 0..cap) between (camera - position) and
-- the surface normal, and whether the camera is on the mirrored side.
function Impostor.surfaceAngle(cameraPosition: Vector3, position: Vector3, normal: Vector3, cap: number): (number, boolean)
	local toCamera = cameraPosition - position
	local flatCamera = Vector3.new(toCamera.X, 0, toCamera.Z)
	local flatNormal = Vector3.new(normal.X, 0, normal.Z)
	if flatCamera.Magnitude < 1e-6 or flatNormal.Magnitude < 1e-6 then
		return 0, false -- straight above or a floor: the front view
	end
	local cosine = math.clamp(flatCamera.Unit:Dot(flatNormal.Unit), -1, 1)
	return math.min(math.deg(math.acos(cosine)), cap), flatNormal:Cross(flatCamera).Y < 0
end

-- Clockwise screen turn (degrees, as GuiObject.Rotation) that puts the cell's "up"
-- on the projected trail; `last` when the trail is too short to tell.
function Impostor.screenRotation(camera: CFrame, position: Vector3, direction: Vector3, last: number, minTrail: number): number
	local right, up, forward = camera.RightVector, camera.UpVector, camera.LookVector
	local function project(point: Vector3): (number?, number?, number)
		local relative = point - camera.Position
		local depth = relative:Dot(forward)
		if depth <= NEAR then
			return nil, nil, depth
		end
		return relative:Dot(right) / depth, relative:Dot(up) / depth, depth
	end
	local x1, y1, depth = project(position)
	local x2, y2 = project(position - direction.Unit * TRAIL_PROBE)
	if not x1 or not x2 then
		return last
	end
	local dx, dy = (x2 :: number) - x1, (y2 :: number) - (y1 :: number)
	-- Relative length: 1 = the trail lies across the line of sight, 0 = along it.
	if math.sqrt(dx * dx + dy * dy) * depth / TRAIL_PROBE < minTrail then
		return last
	end
	return math.deg(math.atan2(dx, dy))
end

-- Where the sprite goes inside its billboard so that the anchor stays on the holder
-- when it turns: returns the billboard side (studs), the label size (share of
-- the side) and the label centre (share of the side).
function Impostor.placement(anchor: Vector2, size: number, rotation: number): (number, number, Vector2)
	local reachX, reachY = math.max(anchor.X, 1 - anchor.X), math.max(anchor.Y, 1 - anchor.Y)
	local box = 2 * math.sqrt(reachX * reachX + reachY * reachY) * size
	local cx, cy = (0.5 - anchor.X) * size, (0.5 - anchor.Y) * size -- anchor -> centre, y down
	local angle = math.rad(rotation)
	local rx = cx * math.cos(angle) - cy * math.sin(angle)
	local ry = cx * math.sin(angle) + cy * math.cos(angle)
	return box, size / box, Vector2.new(0.5 + rx / box, 0.5 + ry / box)
end

-- Drawing sequence: { { cell, seconds } } for the intro then the loop.
local function timeline(spec)
	local fps = spec.fps or DEFAULT_FPS
	local function clip(source)
		local list, total = {}, 0
		if source then
			for index = 1, source.count do
				local seconds = (if source.holds then source.holds[index] else 1) / fps
				table.insert(list, { cell = source.from + index - 1, seconds = seconds })
				total += seconds
			end
		end
		return list, total
	end
	local intro, introTotal = clip(spec.intro)
	local cycle, cycleTotal = clip(loopOf(spec))
	local outro, outroTotal = clip(spec.outro)
	local offset = 0 -- seconds of the loop drawings skipped by startAt
	for index = 1, loopOf(spec).startAt or 0 do
		offset += cycle[index].seconds
	end
	return intro, introTotal, cycle, cycleTotal, offset, outro, outroTotal
end

-- (drawing key, cell) at `elapsed` seconds. The key changes exactly when the drawing does.
function Impostor.drawingAt(spec: any, elapsed: number): (number, number)
	local intro, introTotal, cycle, cycleTotal, offset = timeline(spec)
	if elapsed < introTotal then
		local t = elapsed
		for index, drawing in intro do
			if t < drawing.seconds then
				return index, drawing.cell
			end
			t -= drawing.seconds
		end
	end
	local t = elapsed - introTotal + offset
	local round = math.floor(t / cycleTotal)
	if spec.once and round >= 1 then
		return #intro + #cycle, cycle[#cycle].cell
	end
	t -= round * cycleTotal
	for index, drawing in cycle do
		if t < drawing.seconds then
			return #intro + round * #cycle + index, drawing.cell
		end
		t -= drawing.seconds
	end
	return #intro + round * #cycle + #cycle, cycle[#cycle].cell
end

-- (drawing key, cell) of the outro `t` seconds after :finish(); nil once it is over.
function Impostor.outroAt(spec: any, t: number): (number?, number?)
	local _, _, _, _, _, outro = timeline(spec)
	for index, drawing in outro do
		if t < drawing.seconds then
			return OUTRO_KEY + index, drawing.cell
		end
		t -= drawing.seconds
	end
	return nil, nil
end

---------------------------------------------------------------- runtime

local Controller = {}
Controller.__index = Controller

local function step(dt: number)
	local started = os.clock()
	for controller in table.clone(active) do
		controller:update(dt)
	end
	stats.frames += 1
	stats.updateSeconds += os.clock() - started
end

function Controller:update(dt: number)
	if self.destroyed then
		return
	end
	local holder, spec = self.holder, self.spec
	self.elapsed += dt
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local frame = if holder:IsA("Attachment") then holder.WorldCFrame else holder.CFrame
	local position, direction = frame.Position, frame.LookVector
	local key, cell
	if self.finishedAt then
		key, cell = Impostor.outroAt(spec, self.elapsed - self.finishedAt)
		if not key then
			self:destroy() -- the outro is over
			return
		end
	else
		key, cell = Impostor.drawingAt(spec, self.elapsed)
	end
	if key ~= self.drawing then
		self.drawing = key
		local angle, mirrored = 0, false
		if spec.angleMode == "surface" then
			angle, mirrored = Impostor.surfaceAngle(camera.CFrame.Position, position, direction, spec.angles[#spec.angles])
			mirrored = spec.mirror ~= false and (mirrored ~= (spec.mirrorInvert == true))
		else
			angle = Impostor.viewAngle(camera.CFrame.Position, position, direction)
		end
		local row = Impostor.pickRow(spec.angles, self.row, angle, spec.hysteresis or DEFAULT_HYSTERESIS)
		if self.row ~= nil and row ~= self.row then
			self.switches += 1
			stats.switches += 1
		end
		self.row = row
		local sheet, offset = Impostor.cell(spec, row, cell)
		if sheet ~= self.sheet then
			self.sheet = sheet
			self.image.Image = self.ids[sheet]
		end
		-- A negative rect width draws the cell mirrored (U flipped).
		self.image.ImageRectOffset = if mirrored then offset + Vector2.new(spec.cellPixels, 0) else offset
		self.image.ImageRectSize = Vector2.new(if mirrored then -spec.cellPixels else spec.cellPixels, spec.cellPixels)
		self.mirrored = mirrored
		stats.drawings += 1
		local sheetKey = tostring(spec.sheets[sheet]) -- the Config/VfxAssets key (or literal id) of that sheet
		sheetDrawings[sheetKey] = (sheetDrawings[sheetKey] or 0) + 1
		if not sheetFormats[sheetKey] then
			sheetFormats[sheetKey] = string.format("%s %dx%d @%d px", packingOf(spec), spec.grid.columns, spec.grid.rows, spec.cellPixels)
		end
	end
	if spec.rotate ~= false then
		self.rotation = Impostor.screenRotation(camera.CFrame, position, direction, self.rotation, spec.minTrail or DEFAULT_MIN_TRAIL)
	end
	local _, _, centre = Impostor.placement(self.anchor, spec.size, self.rotation)
	self.image.Rotation = self.rotation
	self.image.Position = UDim2.fromScale(centre.X, centre.Y)
end

-- Plays the outro (if the spec has one) and then removes the impostor.
function Controller:finish()
	if self.destroyed or self.finishedAt then
		return
	end
	if not self.spec.outro then
		self:destroy()
		return
	end
	self.finishedAt = self.elapsed
	self:update(0)
end

-- Graceful end requested by a fading Scope: the outro, if any.
function Controller:fade()
	self:finish()
end

function Controller:own(instance: Instance)
	if self.destroyed then
		instance:Destroy()
	else
		table.insert(self.owned, instance)
	end
end

function Controller:setScale(scale: number)
	if self.destroyed or type(scale) ~= "number" or scale <= 0 then
		return
	end
	self.scale = scale
	local box = Impostor.placement(self.anchor, self.spec.size, 0)
	self.gui.Size = UDim2.new(box * scale, 0, box * scale, 0)
end

function Controller:destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	active[self] = nil
	activeCount -= 1
	stats.destroyed += 1
	self.watch:Disconnect()
	self.gui:Destroy()
	for _, instance in self.owned do
		instance:Destroy()
	end
	table.clear(self.owned)
	if activeCount == 0 and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function preload(ids: { string })
	local list = {}
	for _, id in ids do
		if not preloaded[id] then
			preloaded[id] = true
			table.insert(list, id)
		end
	end
	if #list > 0 then
		task.spawn(function()
			local ok, problem = pcall(function()
				ContentProvider:PreloadAsync(list)
			end)
			if not ok then
				Log.debug("VFX_IMPOSTOR_PRELOAD_FAILED", MODULE, { error = tostring(problem) })
			end
		end)
	end
end

function Impostor.attach(holder: BasePart | Attachment, spec: any, scope: any?): (any?, { string }?)
	if spec and spec.low and Quality.tier() == "Low" then
		spec = spec.low
	end
	local reason = Impostor.check(spec)
	if reason then
		Log.warn("VFX_IMPOSTOR_INVALID", MODULE, { reason = reason })
		return nil, nil
	end
	local missing = Impostor.missing(spec)
	if #missing > 0 then
		stats.missing += 1
		for _, key in missing do
			if not reported[key] then
				reported[key] = true
				Log.debug("VFX_IMPOSTOR_MISSING", MODULE, { texture = key })
			end
		end
		return nil, missing
	end
	local ids = {}
	for index, sheet in spec.sheets do
		ids[index] = (resolveTexture(sheet))
	end
	preload(ids)

	local anchor = spec.anchor or Vector2.new(0.5, 0.5)
	local box, share = Impostor.placement(anchor, spec.size, 0)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Impostor"
	gui.Adornee = holder
	gui.Size = UDim2.new(box, 0, box, 0) -- studs: shrinks with distance like the world
	gui.LightInfluence = spec.lightInfluence or 0
	gui.Brightness = spec.brightness or 1
	gui.AlwaysOnTop = spec.alwaysOnTop == true -- false: hidden by walls and the boss
	gui.MaxDistance = spec.maxDistance or Rules.MaxDistance
	gui.ClipsDescendants = false
	local image = Instance.new("ImageLabel")
	image.Name = "Cell"
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Size = UDim2.fromScale(share, share)
	image.ImageRectSize = Vector2.new(spec.cellPixels, spec.cellPixels)
	image.ImageColor3 = spec.color or Color3.new(1, 1, 1)
	image.ImageTransparency = spec.transparency or 0
	image.Parent = gui
	gui.Parent = holder

	local controller = setmetatable({
		holder = holder,
		spec = spec,
		ids = ids,
		gui = gui,
		image = image,
		anchor = anchor,
		elapsed = 0,
		rotation = 0,
		switches = 0,
		scale = 1,
		mirrored = false,
		finishedAt = nil,
		drawing = nil,
		row = nil,
		sheet = nil,
		owned = {},
		destroyed = false,
	}, Controller)
	controller.watch = holder.Destroying:Connect(function()
		controller:destroy()
	end)
	active[controller] = true
	activeCount += 1
	stats.created += 1
	stats.peak = math.max(stats.peak, activeCount)
	if not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
	if scope then
		scope:add(controller) -- destroy() with the scope; fade() plays the outro first
	end
	controller:update(0) -- the first drawing is set now: never a blank frame
	return controller, nil
end

function Impostor.stats()
	local copy = table.clone(stats)
	copy.active = activeCount
	copy.sheets = table.clone(sheetDrawings)
	copy.formats = table.clone(sheetFormats)
	return copy
end

function Impostor.resetStats()
	for key in stats do
		stats[key] = 0
	end
	stats.peak = activeCount
	table.clear(sheetDrawings)
end

-- The peak restarts from what is active now: a per-run peak instead of one since the Play started.
function Impostor.resetPeak()
	stats.peak = activeCount
end

return Impostor
