-- Earth kit: one running effect (a "play"). Scenes (EarthScenes) build it from a few calls; the driver
-- (EarthDriver) steps every play in one heartbeat and moves all their rocks with one BulkMoveTo.
--
--   play:at(seconds, fn)                      run fn(play) at that time of the play
--   play:rock(name, size, cframe) -> body     a rock from the pool (body.part, body.cf, body.size)
--   play:move(body, motion, onDone?)          give a body a motion (EarthMotion); onDone(body) when it ends
--   play:release(body)                        the rock goes back to the pool
--   play:fragments(at, direction, count, sizes, cone, speed, lift)   breaks something into ballistic rocks
--   play:crack(cframe, radius, grow, hold, fade)   EarthCrack Decal on a thin plate (UpVector = surface normal)
--   play:dust(at, direction, count, size, spread, speed, exact?)   EarthDust lumps
--   play:chips(at, direction, count, spread, speed)        EarthChips
--   play:ground(position) -> { position, normal, color }    the surface under a point (one raycast)
--   play:count(base, layer) -> number         `base` scaled by the current detail (0 = skip the layer)
--   play:every(fn)                            fn(play, dt) each step until it returns true (the play waits for it)
--   play.detail, play.caps, play.extras       detail level 0..3 (driver), its shares, whether extras draw
-- Play.new(params, preset, tier, look?): `look` lets another look (Lava) reuse the play with its own rock
-- texture, material and colour and its own dust and chip colours; nil = Earth, exactly as before:
--   name, rockTexture (key), rockMaterial, rockColor (fixed: the ground colour is not used), dustColor,
--   dustLight (LightInfluence), chipColor, chipLight, chipEmission, chipAcceleration (Vector3)
-- play:fragments returns the bodies it threw (so a look can heat them).
-- Every instance lives under play.model (under ctx.parent), except the pooled rocks between plays.
local Workspace = game:GetService("Workspace")

local Library = require(script.Parent.Parent.Library)
local Presets = require(script.Parent.EarthPresets)
local Rocks = require(script.Parent.EarthRocks)
local Motion = require(script.Parent.EarthMotion)

local Common = Presets.Common
local UP = Vector3.yAxis
local WHITE = Color3.new(1, 1, 1)

local Play = {}
Play.__index = Play

-- A CFrame at `position` whose UpVector is `up` (cracks on any surface, emitters pointing anywhere).
function Play.upFrame(position: Vector3, up: Vector3): CFrame
	up = if up.Magnitude > 1e-6 then up.Unit else UP
	local right = up:Cross(Vector3.zAxis)
	if right.Magnitude < 0.1 then
		right = up:Cross(Vector3.xAxis)
	end
	right = right.Unit
	return CFrame.fromMatrix(position, right, up)
end

local function published(key: string): string?
	local id, custom = Library.texture(key)
	return if custom then id else nil
end

local function emitter(parent: Instance, key: string, spec: { [string]: any }): ParticleEmitter?
	local id = published(key)
	if not id then
		return nil
	end
	local item = Instance.new("ParticleEmitter")
	item.Texture = id
	item.Rate = 0
	item.Enabled = false
	for property, value in spec do
		(item :: any)[property] = value
	end
	item.Parent = parent
	return item
end

function Play.new(params: { [string]: any }, preset: { [string]: any }, tier: { [string]: any }, look: { [string]: any }?)
	local self = setmetatable({}, Play)
	look = look or {}
	self.look = look
	self.preset = preset
	self.tier = tier
	self.updaters = {}
	self.rng = Random.new(params.seed or math.floor(os.clock() * 1e6) % 2147483647)
	self.t = 0
	self.events = {}
	self.bodies = {}
	self.cracks = {}
	self.parts = 0
	self.partsPeak = 0
	self.own = params.own == true
	self.lod = params.lod ~= false
	self.waited = 0
	self.ending = math.huge
	self.focus = params.origin
	self.scale = 2
	local model = Instance.new("Model")
	model.Name = look.name or "EarthStudy"
	model.Parent = params.parent
	self.model = model
	local ignore = { params.parent }
	for _, item in params.ignore or {} do
		table.insert(ignore, item)
	end
	self.raycast = RaycastParams.new()
	self.raycast.FilterType = Enum.RaycastFilterType.Exclude
	self.raycast.FilterDescendantsInstances = ignore
	self:setDetail(tier.detail)
	-- colours from the ground under the caster (one raycast)
	local ground = self:ground(params.origin)
	self.rockColor = look.rockColor or Common.rock:Lerp(ground.color or Common.rock, if ground.color then Common.groundShare else 0)
	self.dustColor = look.dustColor or Common.dust:Lerp((ground.color or Common.dust):Lerp(WHITE, 0.35), if ground.color then Common.dustGroundShare else 0)
	-- the particle layers: one invisible plate and one attachment that moves to each emission
	local holder = Instance.new("Part")
	holder.Name = "Emitters"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(params.origin)
	holder.Parent = model
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder
	self.attachment = attachment
	self.dustEmitter = emitter(attachment, "EarthDust", {
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Lifetime = NumberRange.new(Common.dustLife[1], Common.dustLife[2]),
		Drag = Common.dustDrag,
		Acceleration = UP * Common.dustRise,
		Color = ColorSequence.new(self.dustColor),
		LightInfluence = look.dustLight or 0.35,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }),
		Rotation = NumberRange.new(-15, 15),
		RotSpeed = NumberRange.new(-12, 12),
	})
	self.chipEmitter = emitter(attachment, "EarthChips", {
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2,
		FlipbookMode = Enum.ParticleFlipbookMode.Random,
		Lifetime = NumberRange.new(Common.chipLife[1], Common.chipLife[2]),
		Acceleration = look.chipAcceleration or -UP * Common.gravity,
		Drag = 0.4,
		Color = ColorSequence.new(look.chipColor or Common.chips:Lerp(self.rockColor, 0.4)),
		LightInfluence = look.chipLight or 0.6,
		LightEmission = look.chipEmission or 0,
		Size = NumberSequence.new(Common.chipSize[1], Common.chipSize[2]),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-420, 420),
	})
	return self
end

function Play:setDetail(level: number)
	self.detail = level
	self.caps = Common.detail[level]
	self.extras = self.caps.extras
end

function Play:setOutline(on: boolean)
	if on and not self.outline then
		local highlight = Instance.new("Highlight")
		highlight.FillTransparency = 1
		highlight.OutlineColor = Common.outline.color
		highlight.OutlineTransparency = Common.outline.transparency
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = self.model
		highlight.Parent = self.model
		self.outline = highlight
	elseif not on and self.outline then
		self.outline:Destroy()
		self.outline = nil
	end
end

function Play:count(base: number, layer: string): number
	local share = self.caps[layer] or 1
	if base <= 0 or share <= 0 then
		return 0
	end
	return math.max(1, math.floor(base * share + 0.5))
end

function Play:range(range: { number }): number
	return range[1] + (range[2] - range[1]) * self.rng:NextNumber()
end

function Play:ground(position: Vector3): { [string]: any }
	local hit = Workspace:Raycast(position + UP * 3, -UP * 40, self.raycast)
	if not hit then
		return { position = position, normal = UP }
	end
	local color = nil
	local instance = hit.Instance
	if typeof(instance) == "Instance" then
		if instance:IsA("Terrain") then
			color = (instance :: any):GetMaterialColor(hit.Material)
		elseif instance:IsA("BasePart") then
			color = (instance :: BasePart).Color
		end
	end
	return { position = hit.Position, normal = hit.Normal or UP, color = color }
end

-- A raycast between two points that ignores the effect itself (and whatever the play was told to ignore).
function Play:cast(from: Vector3, delta: Vector3): RaycastResult?
	if delta.Magnitude < 1e-4 then
		return nil
	end
	return Workspace:Raycast(from, delta, self.raycast)
end

function Play:at(seconds: number, fn: (any) -> ())
	local events = self.events
	local index = #events + 1
	while index > 1 and events[index - 1].at > seconds do
		index -= 1
	end
	table.insert(events, index, { at = seconds, fn = fn })
end

function Play:rock(name: string, size: number, cframe: CFrame): { [string]: any }
	local part = Rocks.take(name, size, self.rockColor, self.model, self.look.rockTexture, self.look.rockMaterial)
	if not self.tier.shadows then
		part.CastShadow = false
	end
	part.CFrame = cframe
	local body = { part = part, cf = cframe, size = size, motion = Motion.hold, since = self.t }
	table.insert(self.bodies, body)
	self.parts += 1
	self.partsPeak = math.max(self.partsPeak, self.parts)
	return body
end

function Play:move(body: { [string]: any }, motion: any, onDone: ((any) -> ())?)
	body.motion = motion
	body.since = self.t
	body.onDone = onDone
end

function Play:release(body: { [string]: any })
	if body.released then
		return
	end
	body.released = true
	self.parts -= 1
	Rocks.give(body.part)
end

-- Ballistic fragments thrown from `at` around `direction`. sizes: a list (index by fragment) or a range.
function Play:fragments(at: Vector3, direction: Vector3, count: number, sizes: { number }, cone: number, speed: { number }, lift: { number }, names: { string }?): { any }
	count = self:count(count, "fragments")
	local thrownBodies = {}
	if count == 0 then
		return thrownBodies
	end
	local floor = self:ground(at).position.Y
	local names = names or { "RockChunk1", "RockChunk2", "RockChunk3" }
	local base = if direction.Magnitude > 1e-6 then direction.Unit else UP
	for index = 1, count do
		local size = if #sizes > 2 then sizes[math.min(index, #sizes)] else self:range(sizes)
		local spread = math.rad(cone) * math.sqrt(self.rng:NextNumber())
		local around = self.rng:NextNumber() * math.pi * 2
		local frame = Play.upFrame(Vector3.zero, base)
		local thrown = (frame * CFrame.Angles(0, around, 0) * CFrame.Angles(spread, 0, 0)).UpVector
		local velocity = thrown * self:range(speed) + UP * self:range(lift)
		local rotation = CFrame.Angles(self.rng:NextNumber() * 6.28, self.rng:NextNumber() * 6.28, self.rng:NextNumber() * 6.28)
		local start = CFrame.new(at + thrown * size * 0.4) * rotation
		local body = self:rock(names[self.rng:NextInteger(1, #names)], size, start)
		table.insert(thrownBodies, body)
		local spin = Vector3.new(self.rng:NextNumber() - 0.5, self.rng:NextNumber() - 0.5, self.rng:NextNumber() - 0.5) * (math.pi * 2 * self:range({ 1.5, 4 }))
		self:move(body, Motion.ballistic(start, velocity, spin, floor, size * 0.3, Common), function(rested)
			self:move(rested, Motion.sink(rested.cf, size * 0.8, Common.sinkSeconds), function(gone)
				self:release(gone)
			end)
		end)
	end
	return thrownBodies
end

function Play:every(fn: (any, number) -> boolean)
	table.insert(self.updaters, fn)
end

function Play:crack(cframe: CFrame, radius: number, grow: number, hold: number, fade: number)
	local id = published("EarthCrack")
	if not id then
		return
	end
	local plate = Instance.new("Part")
	plate.Name = "Crack"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.Transparency = 1
	plate.Size = Vector3.new(0.2, 0.05, 0.2)
	plate.CFrame = cframe * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, self.rng:NextNumber() * math.pi * 2, 0)
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = id
	decal.Parent = plate
	plate.Parent = self.model
	table.insert(self.cracks, { plate = plate, decal = decal, born = self.t, radius = radius, grow = math.max(grow, 1e-3), hold = hold, fade = math.max(fade, 1e-3) })
end

-- exact = true: `count` is already scaled (a ring of single lumps).
function Play:dust(at: Vector3, direction: Vector3, count: number, size: number, spread: number, speed: number, exact: boolean?)
	count = if exact then count else self:count(count, "dust")
	local item = self.dustEmitter
	if count == 0 or not item then
		return
	end
	self.attachment.WorldCFrame = Play.upFrame(at, direction)
	item.SpreadAngle = Vector2.new(spread, spread)
	item.Speed = NumberRange.new(speed * 0.55, speed)
	item.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.55), NumberSequenceKeypoint.new(0.35, size), NumberSequenceKeypoint.new(1, size * 1.15) })
	item:Emit(count)
end

function Play:chips(at: Vector3, direction: Vector3, count: number, spread: number, speed: number)
	count = self:count(count, "chips")
	local item = self.chipEmitter
	if count == 0 or not item then
		return
	end
	self.attachment.WorldCFrame = Play.upFrame(at, direction)
	item.SpreadAngle = Vector2.new(spread, spread)
	item.Speed = NumberRange.new(speed * 0.5, speed)
	item:Emit(count)
end

-- One heartbeat: events due, every body's motion (CFrames appended for the driver's BulkMoveTo), cracks.
function Play:step(dt: number, parts: { BasePart }, cframes: { CFrame })
	self.t += dt
	local t = self.t
	while self.events[1] and self.events[1].at <= t do
		local event = table.remove(self.events, 1)
		event.fn(self)
	end
	local updaters = self.updaters
	for u = #updaters, 1, -1 do
		if updaters[u](self, dt) then
			table.remove(updaters, u)
		end
	end
	local bodies = self.bodies
	local index = 1
	while index <= #bodies do
		local body = bodies[index]
		if not body.released then
			local cf, finished = body.motion(body, t - body.since, dt)
			body.cf = cf
			if not body.released then
				table.insert(parts, body.part)
				table.insert(cframes, cf)
			end
			if finished then
				local done = body.onDone
				body.motion, body.onDone = Motion.hold, nil
				if done then
					done(body)
				end
			end
		end
		if body.released then
			table.remove(bodies, index)
		else
			index += 1
		end
	end
	for c = #self.cracks, 1, -1 do
		local crack = self.cracks[c]
		local age = t - crack.born
		local grown = Motion.ease(age / crack.grow, "out")
		local width = math.max(0.2, crack.radius * 2 * grown)
		if crack.width ~= width then
			crack.width = width
			crack.plate.Size = Vector3.new(width, 0.05, width)
		end
		local fading = (age - crack.grow - crack.hold) / crack.fade
		if fading > 0 then
			crack.decal.Transparency = math.min(1, fading)
			if fading >= 1 then
				crack.plate:Destroy()
				table.remove(self.cracks, c)
			end
		end
	end
	if t >= self.ending and #self.events == 0 and #bodies == 0 and #self.cracks == 0 and #updaters == 0 then
		self.finished = true
	end
end

function Play:destroy()
	if self.destroyed then
		return
	end
	self.destroyed = true
	for _, body in self.bodies do
		self:release(body)
	end
	table.clear(self.bodies)
	table.clear(self.events)
	table.clear(self.cracks)
	table.clear(self.updaters)
	self.model:Destroy()
end

return Play
