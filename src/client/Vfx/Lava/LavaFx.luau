-- Lava kit: the layers only lava has, drawn on an Earth play (Earth/EarthPlay, created with the Lava look).
-- Everything lives under the play's model and goes with it; the play waits for heat and lights (updaters)
-- and for the flat layers (Fx.extend).
--
--   Fx.heat(play, body, from, seconds, delay?)   the rock's Color cools from `from` ("hot" | "warm" |
--                                                "cooling") to "cold", in steps (Common.heatRate per second)
--   Fx.light(play, position, brightness, range, hold, fade, follow?) -> light?   orange PointLight, budgeted
--   Fx.pool(play, position, normal, size, grow, life)   LavaPool: a lobe laid flat on any surface; cools by
--                                                itself (flipbook over its life), then fades
--   Fx.crack(play, position, normal, radius, grow, life)   LavaCrack, glowing, flat
--   Fx.splash(play, position, direction, count, size, speed, cone)   thick magma clumps that fall
--   Fx.steam(play, ...), Fx.debris(play, ...)    pale warm steam low on the lava; dark crust chips
--   (ash = play:dust and embers = play:chips: the play's own emitters with the Lava colours)
--   Fx.missing(rocksMissing)                    the keys and meshes Lava needs that are not there
local Library = require(script.Parent.Parent.Library)
local Presets = require(script.Parent.LavaPresets)
local Play = require(script.Parent.Parent.Earth.EarthPlay)

local Common = Presets.Common
local UP = Vector3.yAxis
local STATES = { "hot", "warm", "cooling", "cold" }
local INDEX = { hot = 1, warm = 2, cooling = 3, cold = 4 }

local Fx = {}

Fx.TEXTURES = { "LavaRock", "LavaPool", "LavaSplash", "LavaCrack", "EarthDust", "EarthChips" }

local function published(key: string): string?
	local id, custom = Library.texture(key)
	return if custom and id ~= "" then id else nil
end

local function ns(points: { { number } }): NumberSequence
	local list = {}
	for _, point in points do
		table.insert(list, NumberSequenceKeypoint.new(point[1], point[2], point[3] or 0))
	end
	return NumberSequence.new(list)
end

local function emitter(parent: Instance, key: string, spec: { [string]: any }): ParticleEmitter?
	local id = published(key)
	if not id then
		return nil -- not published: the layer is not drawn (never a stand-in)
	end
	local item = Instance.new("ParticleEmitter")
	item.Texture = id
	item.Rate = 0
	item.Enabled = false
	item.LightInfluence = 0
	for property, value in spec do
		(item :: any)[property] = value
	end
	item.Parent = parent
	return item
end

local function holder(play): BasePart
	return play.attachment.Parent
end

-- Attachments are placed relative to the play's anchored holder part.
local function place(play, attachment: Attachment, world: CFrame)
	attachment.CFrame = holder(play).CFrame:ToObjectSpace(world)
end

-- The play may not end before `seconds` from now (flat layers live on their own emitters).
function Fx.extend(play, seconds: number)
	play.lavaUntil = math.max(play.lavaUntil or 0, play.t + seconds)
	if play.ending ~= math.huge then
		play.ending = math.max(play.ending, play.lavaUntil)
	end
end

------------------------------------------------------------------------------------------------ heat

local function heatColor(position: number): Color3
	local low = math.clamp(math.floor(position), 1, 4)
	local high = math.min(low + 1, 4)
	return Common.heat[STATES[low]]:Lerp(Common.heat[STATES[high]], position - low)
end

local function heatStep(play, dt: number): boolean
	local list = play.lavaHeat
	play.lavaHeatClock += dt
	local step = 1 / Common.heatRate
	if play.lavaHeatClock < step then
		return #list == 0
	end
	play.lavaHeatClock %= step
	for index = #list, 1, -1 do
		local entry = list[index]
		local body = entry.body
		local u = (play.t - entry.start) / entry.seconds
		if body.released or u >= 1 then
			if not body.released then
				body.part.Color = Common.heat.cold
			end
			table.remove(list, index)
		elseif u >= 0 then
			body.part.Color = heatColor(entry.from + (4 - entry.from) * u)
		end
	end
	if #list == 0 then
		play.lavaHeatRunning = false
		return true
	end
	return false
end

function Fx.heat(play, body, from: string, seconds: number, delay: number?)
	local index = INDEX[from] or 1
	body.part.Color = Common.heat[STATES[index]]
	play.lavaHeat = play.lavaHeat or {}
	play.lavaHeatClock = play.lavaHeatClock or 0
	table.insert(play.lavaHeat, { body = body, from = index, start = play.t + (delay or 0), seconds = math.max(seconds, 0.05) })
	if not play.lavaHeatRunning then
		play.lavaHeatRunning = true
		play:every(heatStep)
	end
end

------------------------------------------------------------------------------------------------ lights

-- hold: seconds at full brightness (math.huge while it follows something: set light.hold later);
-- follow: a body whose position the light keeps until it is released.
function Fx.light(play, position: Vector3, brightness: number, range: number, hold: number, fade: number, follow: any?): { [string]: any }?
	local spec = Common.light
	if play.detail < spec.minDetail or (play.lavaLights or 0) >= spec.lightsMax then
		return nil
	end
	play.lavaLights = (play.lavaLights or 0) + 1
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder(play)
	place(play, attachment, CFrame.new(position))
	local light = Instance.new("PointLight")
	light.Color = spec.color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = attachment
	local handle = { attachment = attachment, light = light, brightness = brightness, born = play.t, hold = hold, fade = math.max(fade, 0.05), follow = follow }
	play:every(function(_, _dt): boolean
		local followed = handle.follow
		if followed and not followed.released then
			place(play, attachment, CFrame.new(followed.cf.Position))
		end
		local age = play.t - handle.born
		if age <= handle.hold then
			return false
		end
		local left = 1 - (age - handle.hold) / handle.fade
		if left <= 0 then
			attachment:Destroy()
			play.lavaLights -= 1
			return true
		end
		light.Brightness = handle.brightness * left
		return false
	end)
	return handle
end

-- Moves a light to a new spot and starts its fade from now.
function Fx.settle(play, handle: { [string]: any }?, position: Vector3, brightness: number, hold: number, fade: number)
	if not handle then
		return
	end
	handle.follow = nil
	place(play, handle.attachment, CFrame.new(position))
	handle.brightness = brightness
	handle.light.Brightness = brightness
	handle.born = play.t
	handle.hold = hold
	handle.fade = math.max(fade, 0.05)
end

------------------------------------------------------------------------------------------------ flat layers

local function flat(play, key: string, position: Vector3, normal: Vector3, sizes: NumberSequence, life: number, transparency: NumberSequence, flipbook: boolean): ParticleEmitter?
	if not published(key) then
		return nil
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = holder(play)
	place(play, attachment, Play.upFrame(position + normal.Unit * 0.06, normal))
	local spec: { [string]: any } = {
		Speed = NumberRange.new(0.01),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Lifetime = NumberRange.new(life),
		Size = sizes,
		Transparency = transparency,
		Rotation = NumberRange.new(0, 360),
		LightEmission = 0,
	}
	if flipbook then
		spec.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		spec.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	local item = emitter(attachment, key, spec)
	if item then
		item:Emit(1)
		Fx.extend(play, life + 0.05)
	end
	return item
end

function Fx.pool(play, position: Vector3, normal: Vector3, size: number, grow: number, life: number): ParticleEmitter?
	local share = math.clamp(grow / life, 0.02, 0.5)
	local fade = 1 - Common.poolFade
	return flat(play, "LavaPool", position, normal, ns({ { 0, size * 0.3 }, { share, size }, { 1, size * 1.05 } }), life, ns({ { 0, 0 }, { fade, 0 }, { 1, 1 } }), true)
end

function Fx.crack(play, position: Vector3, normal: Vector3, radius: number, grow: number, life: number): ParticleEmitter?
	local share = math.clamp(grow / life, 0.02, 0.6)
	local fade = 1 - Common.crackFade
	return flat(play, "LavaCrack", position + normal.Unit * 0.02, normal, ns({ { 0, 0.2 }, { share, radius * 2 }, { 1, radius * 2 } }), life, ns({ { 0, 0 }, { fade, 0 }, { 1, 1 } }), false)
end

------------------------------------------------------------------------------------------------ particles

-- One emitter per size class (a ParticleEmitter's Size applies to the particles already alive).
local function sized(play, kind: string, key: string, size: { number }, make: () -> { [string]: any }): ParticleEmitter?
	play.lavaEmitters = play.lavaEmitters or {}
	local name = kind .. ":" .. size[1] .. ":" .. size[2]
	local item = play.lavaEmitters[name]
	if item == nil then
		local spec = make()
		local mid, half = (size[1] + size[2]) / 2, (size[2] - size[1]) / 2
		spec.Size = ns({ { 0, mid * 0.55, half * 0.55 }, { 0.25, mid, half }, { 1, mid * 0.85, half * 0.85 } })
		item = emitter(play.attachment, key, spec) or false
		play.lavaEmitters[name] = item
	end
	return item or nil
end

local function aim(play, position: Vector3, direction: Vector3)
	play.attachment.WorldCFrame = Play.upFrame(position, direction)
end

function Fx.splash(play, position: Vector3, direction: Vector3, count: number, size: { number }, speed: { number }, cone: number)
	count = play:count(count, "dust")
	local item = count > 0 and sized(play, "splash", "LavaSplash", size, function()
		return {
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			Lifetime = NumberRange.new(Common.splashLife[1], Common.splashLife[2]),
			Acceleration = -UP * Common.splashGravity,
			Drag = 0.6,
			Rotation = NumberRange.new(-20, 20),
			RotSpeed = NumberRange.new(-40, 40),
			Transparency = ns({ { 0, 0 }, { 0.9, 0 }, { 1, 1 } }),
		}
	end)
	if not item then
		return
	end
	aim(play, position, direction)
	item.SpreadAngle = Vector2.new(cone, cone)
	item.Speed = NumberRange.new(speed[1], speed[2])
	item:Emit(count)
	Fx.extend(play, Common.splashLife[2] + 0.05)
end

function Fx.steam(play, position: Vector3, direction: Vector3, count: number, size: number, spread: number, speed: number)
	count = play:count(count, "dust")
	local item = count > 0 and sized(play, "steam", "EarthDust", { size, size }, function()
		return {
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			Lifetime = NumberRange.new(1, 1.3),
			Drag = 3,
			Acceleration = UP * 4,
			Color = ColorSequence.new(Common.steam),
			LightInfluence = 0.2,
			Transparency = ns({ { 0, 0.25 }, { 0.7, 0.35 }, { 1, 1 } }),
			Rotation = NumberRange.new(-15, 15),
			RotSpeed = NumberRange.new(-10, 10),
		}
	end)
	if not item then
		return
	end
	aim(play, position, direction)
	item.SpreadAngle = Vector2.new(spread, spread)
	item.Speed = NumberRange.new(speed * 0.5, speed)
	item:Emit(count)
	Fx.extend(play, 1.35)
end

function Fx.debris(play, position: Vector3, direction: Vector3, count: number, spread: number, speed: number)
	count = play:count(count, "chips")
	local item = count > 0 and sized(play, "debris", "EarthChips", { 0.22, 0.55 }, function()
		return {
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2,
			FlipbookMode = Enum.ParticleFlipbookMode.Random,
			Lifetime = NumberRange.new(0.55, 0.9),
			Acceleration = -UP * 80,
			Drag = 0.4,
			Color = ColorSequence.new(Common.debris),
			LightInfluence = 0.6,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-420, 420),
		}
	end)
	if not item then
		return
	end
	aim(play, position, direction)
	item.SpreadAngle = Vector2.new(spread, spread)
	item.Speed = NumberRange.new(speed * 0.5, speed)
	item:Emit(count)
	Fx.extend(play, 0.95)
end

------------------------------------------------------------------------------------------------ readiness

-- rocksMissing = EarthRocks.missing() (meshes + Earth keys); Lava needs the meshes, not EarthRock/EarthCrack.
function Fx.missing(rocksMissing: { string }, meshNames: { string }): { string }
	local meshes = {}
	for _, name in meshNames do
		meshes[name] = true
	end
	local list = {}
	for _, name in rocksMissing do
		if meshes[name] then
			table.insert(list, name)
		end
	end
	for _, key in Library.missing(Fx.TEXTURES) do
		table.insert(list, key)
	end
	return list
end

-- The look the Earth play is created with (EarthPlay `look`).
function Fx.look(): { [string]: any }
	return {
		name = "LavaStudy",
		rockTexture = "LavaRock",
		rockMaterial = Common.rockMaterial,
		rockColor = Common.heat.warm,
		dustColor = Common.ash,
		dustLight = 0.5,
		chipColor = Common.ember,
		chipLight = 0,
		chipEmission = Common.emberEmission,
		chipAcceleration = UP * Common.emberRise,
	}
end

return Fx
