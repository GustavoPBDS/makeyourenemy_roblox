-- Fireball V2 (iteration C2). Art direction APPROVED by the owner in Studio (2026-11-16), NOT ACTIVE
-- yet: Config/VfxLooks keeps v1 active until the owner authorises the switch; until then this
-- version is played by the VFX Lab (entry Fireball/v2) or, with GameConfig.DevMode, when made active.
-- Parameters frozen (docs/art-production/fireball/V2_STUDIO_RECORD.md): a visual change is v3. Purely visual: damage, cooldown, castTime,
-- hitboxes, animation and the server are untouched (the animation is v1's).
--
-- Every artistic number comes from the art session's contract, not from this module:
--   docs/art-production/fireball/V2_ASSET_CONTRACT.md and assets/Fireball/v2/publish/manifest.json.
-- Where the contract gives a curve in words, the formula of its mock-up
-- (assets/VfxLibrary/prototypes/fire/scene_c.py / scene_c2.py) is used and named.
-- Coordinates: the contract's mock-up is z-up; "Acceleration (0, 0, 1)" is Roblox's (0, 1, 0).
--
-- Stages (contract section 10, 24 frames per second):
--   SkillCast        charge in the palm (FireballV2Hand 0-7, holds 2,2,2,1,1,1,1,1) + charge light
--   SkillProjectile  residue at the hand (8-13, holds 2,2,2,3,3,3); the flight impostor (launch 0-2
--                    on 1s, then the loop from drawing 4 on 2s; 5 or 7 rows; Atlas5 at Low quality);
--                    two helix Trails and the fragments from flight frame 2; the ball light
--   SkillImpact      Hit/Surface: impostor at contact + normal x 2.13, rows by the horizontal angle to
--                    the surface, mirrored on the other side; one shot of 30 frames (fire and smoke are
--                    in the same cells); impact light. Trails switched off, left to fade. Expired: nothing
--   BossStatus       Looks/Burn/v2 (clinging fire + licks + light), started on the hit point
-- Missing textures are NEVER replaced by a stand-in: that stage is not drawn and
-- VFX_LOOK_NOT_READY is logged once (the version is not ready for an art review).
-- Floor impacts: the impact sheets were drawn for a roughly vertical surface (the boss's face);
-- on a floor (normal up) the front view is shown standing up. A proper floor impact needs
-- another set of views from the art session (contract section 7).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Burn = require(script.Parent.Parent:WaitForChild("Burn"):WaitForChild("v2"))
local Impostor = require(script.Parent.Parent.Parent.Impostor)
local Library = require(script.Parent.Parent.Parent.Library)
local Particles = require(script.Parent.Parent.Parent.Particles)
local Quality = require(script.Parent.Parent.Parent.Quality)
local Scope = require(script.Parent.Parent.Parent.Scope)

local ns, cs, range = Particles.ns, Particles.cs, Particles.range

local FPS = 24
local CENTRE = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)

---------------------------------------------------------------- assets (Config/VfxAssets.Textures keys)
local HAND_SHEET = "FireballV2Hand"
local TRAIL_TEXTURE = "FireballV2Trail"
local FRAGMENT_TEXTURE = "FireballV2Fragment"
local ATLAS5 = "FireballV2FlightAtlas5"
local IMPACT_SHEETS = { "FireballV2ImpactA0", "FireballV2ImpactA45", "FireballV2ImpactA90" }
local ROW_SETS = { -- contract section 3 / manifest impostor.rowSets
	["5"] = { angles = { 0, 45, 90, 135, 180 }, hysteresis = 8 },
	["7"] = { angles = { 0, 15, 32, 55, 90, 135, 165 }, hysteresis = 6 },
}
local function sheetsOf(rows: string): { string }
	local list = {}
	for _, angle in ROW_SETS[rows].angles do
		table.insert(list, "FireballV2FlightA" .. angle)
	end
	return list
end

---------------------------------------------------------------- flight (contract section 3)
local FLIGHT_SIZE = 8.8 -- studs per cell; the ball is about 3 studs
local LAUNCH = { from = 0, count = 3 } -- one frame each
local LOOP_HOLDS = table.create(12, 2) -- "on 2s": 12 drawings per second
local MIN_TRAIL = 0.25 -- keep the turn when the projected wake is under a quarter of the sprite
local FLIGHT_EXTRAS_AT = 2 / FPS -- Trails and fragments from frame 2 of the flight (section 10)

-- Hand (contract section 4): 6.6 studs, anchor = the palm, never turned.
local HAND = { angles = { 0 }, sheets = { HAND_SHEET }, grid = { columns = 4, rows = 4 }, cellPixels = 256, fps = FPS, size = 6.6, anchor = Vector2.new(0.5, 2 / 3), rotate = false, once = true }
local CHARGE_CELLS = { from = 0, count = 8, holds = { 2, 2, 2, 1, 1, 1, 1, 1 } } -- 11 frames = castTime
local RESIDUE_CELLS = { from = 8, count = 6, holds = { 2, 2, 2, 3, 3, 3 } } -- 15 frames, then nothing
local RESIDUE_SECONDS = 15 / FPS

-- Trails (contract section 5, manifest FireballV2Trail.trail).
local TRAILS = {
	{ lifetime = 0.22, width = 1.25, radius = 0.9, turns = 2.5, behind = 0.8, phase = 0 }, -- main
	{ lifetime = 0.16, width = 0.85, radius = 0.65, turns = 2.5, behind = 0.7, phase = 160 }, -- second
}
local TRAIL_BREATHE = 0.25 -- +-25% of the orbit radius
local TRAIL_BREATHE_HZ = 1.7
local TRAIL_WIDTH_SCALE = ns({ { 0, 0.8 }, { 0.15, 1.0 }, { 1, 0.3 } })
local TRAIL_COLOR = cs({ { 0, WHITE }, { 0.6, Color3.new(1, 0.8, 0.68) }, { 1, Color3.new(0.62, 0.34, 0.3) } })
local TRAIL_TRANSPARENCY = ns({ { 0, 0 }, { 0.55, 0.12 }, { 1, 1 } })

-- Fragments (contract section 6). Direction: any (the mock-up throws them in a random direction).
local FRAGMENT_BEHIND = 1.3

-- Impact (contract section 7).
local IMPACT_OFFSET = 2.13 -- studs from the contact along the normal: the centre of the burst
local IMPACT_SIZE = 21.33
local IMPACT_HOLDS = { 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3 }
local IMPACT_SECONDS = 30 / FPS

-- Lights (contract section 9, manifest "light"). Only at Medium quality and above, as every look.
local BALL_LIGHT = { color = Color3.new(1, 0.5, 0.15), range = 12, brightness = 0.55 }
local CHARGE_LIGHT = { color = Color3.new(1, 0.6, 0.2), range = 8, from = 0.12, to = 0.52 }
local IMPACT_LIGHT = {
	flashColor = Color3.new(1, 0.9, 0.6), -- first 3 frames
	color = Color3.new(1, 0.55, 0.2),
	range = 16,
	flash = { 1.5, 1.15, 0.9 },
	decay = 0.8, -- then 0.8 x e^(-(frame - 3) / 6)
	decayFrames = 6,
	lastFrame = 26,
	offset = 1.5, -- studs along the normal from the contact
}

local Fireball = {}

Fireball.animation = "FireballCast" -- v1's: animations are not part of this version
-- Literal lists (tools/vfx/check_assets.py reads them from this file).
-- Required: what the default settings draw (5 rows, 256 px sheets, every stage).
Fireball.textures = { "FireballV2FlightA0", "FireballV2FlightA45", "FireballV2FlightA90", "FireballV2FlightA135", "FireballV2FlightA180", "FireballV2Hand", "FireballV2ImpactA0", "FireballV2ImpactA45", "FireballV2ImpactA90", "FireballV2Trail", "FireballV2Fragment" }
-- Optional: only the 7-row set (lab option rows = "7") and the compact atlas (Low quality, lab option compact).
Fireball.optionalTextures = { "FireballV2FlightA15", "FireballV2FlightA32", "FireballV2FlightA55", "FireballV2FlightA165", "FireballV2FlightAtlas5" }
Fireball.strictTextures = true -- no stand-ins: a missing texture means "not ready", never a fallback
-- Seconds from the impact until its last instance is gone (one shot 1.25 s + margin; Trails 0.22, fragments 0.45).
Fireball.settle = 1.4

-- VFX Lab settings (setOptions). Defaults = the contract.
local DEFAULTS = {
	rows = "5", -- "5" | "7": which row set of 256 px sheets
	compact = false, -- true: the 8x8 atlas of 128 px (what Low quality always uses)
	hysteresis = false, -- false = the contract's (8 for 5 rows, 6 for 7) | degrees
	trails = true,
	fragments = true,
	lights = true,
	licks = true, -- Burn/v2
	alwaysOnTop = false, -- true: impostors drawn over walls (occlusion comparison only)
}
Fireball.options = table.clone(DEFAULTS)
local FORWARDED = { lights = true, licks = true, alwaysOnTop = true } -- also Burn/v2's

-- Changes lab settings; nil resets them. Returns the problems (unknown key, bad value).
function Fireball.setOptions(changes: { [string]: any }?): { string }
	local problems = {}
	if changes == nil then
		Fireball.options = table.clone(DEFAULTS)
		for key in FORWARDED do
			Burn.options[key] = DEFAULTS[key]
		end
		return problems
	end
	for key, value in changes do
		local valid = false
		if key == "rows" then
			value = tostring(value)
			valid = ROW_SETS[value] ~= nil
		elseif key == "hysteresis" then
			valid = value == false or (type(value) == "number" and value >= 0 and value <= 45)
		elseif DEFAULTS[key] ~= nil then
			valid = type(value) == "boolean"
		end
		if valid then
			Fireball.options[key] = value
			if FORWARDED[key] then
				Burn.options[key] = value
			end
		else
			table.insert(problems, `{key} = {tostring(value)}`)
		end
	end
	return problems
end

local warned: { [string]: boolean } = {}
local function ready(stage: string, keys: { string }): boolean
	local missing = Library.missing(keys)
	if #missing == 0 then
		return true
	end
	local tag = stage .. ":" .. table.concat(missing, ",")
	if not warned[tag] then
		warned[tag] = true
		Log.warn("VFX_LOOK_NOT_READY", "FireballV2", { stage = stage, missing = table.concat(missing, ", "), drawn = "nothing (no stand-in): not ready for an art review" })
	end
	return false
end

-- The flight spec for the current settings and quality tier.
function Fireball.flightSpec()
	local options = Fireball.options
	if options.compact or Quality.tier() == "Low" then
		return { -- Atlas5: row x 12 + drawing, no launch cells: the loop from drawing 0
			angles = ROW_SETS["5"].angles,
			sheets = { ATLAS5 },
			packing = "Packed",
			grid = { columns = 8, rows = 8 },
			cellPixels = 128,
			cellsPerAngle = 12,
			loop = { from = 0, count = 12, holds = LOOP_HOLDS },
			fps = FPS,
			size = FLIGHT_SIZE,
			anchor = CENTRE,
			hysteresis = if options.hysteresis then options.hysteresis else ROW_SETS["5"].hysteresis,
			minTrail = MIN_TRAIL,
			alwaysOnTop = options.alwaysOnTop,
		}
	end
	local rows = ROW_SETS[options.rows] and options.rows or DEFAULTS.rows
	return {
		angles = ROW_SETS[rows].angles,
		sheets = sheetsOf(rows),
		packing = "PerAngle",
		grid = { columns = 4, rows = 4 },
		cellPixels = 256,
		intro = LAUNCH,
		loop = { from = 3, count = 12, holds = LOOP_HOLDS, startAt = 4 }, -- enters at cell 7 (drawing 4)
		fps = FPS,
		size = FLIGHT_SIZE,
		anchor = CENTRE, -- the head, on the projectile; the sprite turns around it
		hysteresis = if options.hysteresis then options.hysteresis else ROW_SETS[rows].hysteresis,
		minTrail = MIN_TRAIL,
		alwaysOnTop = options.alwaysOnTop,
	}
end

local function handSpec(cells)
	local spec = table.clone(HAND)
	spec.loop = cells
	spec.alwaysOnTop = Fireball.options.alwaysOnTop
	return spec
end

local function pointLight(parent: Instance, color: Color3, lightRange: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = lightRange
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

---------------------------------------------------------------- charge and residue
function Fireball.charge(palm: Attachment, duration: number, scope)
	if ready("charge", { HAND_SHEET }) then
		Impostor.attach(palm, handSpec(CHARGE_CELLS), scope)
	end
	if Fireball.options.lights and Quality.atLeast("Medium") then
		local light = scope:add(pointLight(palm, CHARGE_LIGHT.color, CHARGE_LIGHT.range, CHARGE_LIGHT.from))
		TweenService:Create(light, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Brightness = CHARGE_LIGHT.to }):Play()
	end
end

-- At the release (SkillEffects calls it when the projectile leaves the hand, never on a cancel).
function Fireball.release(palm: Attachment, scope): number?
	local hand = palm.Parent
	if not hand or not ready("residue", { HAND_SHEET }) then
		return nil
	end
	local seat = scope:add(Particles.attachment(hand, palm.CFrame))
	seat.Name = "FireballV2Residue"
	if not Impostor.attach(seat, handSpec(RESIDUE_CELLS), scope) then
		return nil
	end
	return RESIDUE_SECONDS
end

---------------------------------------------------------------- projectile
-- `holder` looks along the flight: behind the ball is its local +Z.
function Fireball.projectile(holder: BasePart, scope)
	local options = Fireball.options
	local spec = Fireball.flightSpec()
	if ready("flight", spec.sheets) then
		Impostor.attach(holder, spec, scope)
	end

	local ribbons = {}
	if options.trails and ready("trails", { TRAIL_TEXTURE }) then
		for _, shape in TRAILS do
			local a0 = Particles.attachment(holder, Vector3.new(0, 0, shape.behind))
			local a1 = Particles.attachment(holder, Vector3.new(0, 0, shape.behind))
			local trail = Particles.trail(a0, a1, {
				texture = TRAIL_TEXTURE,
				TextureMode = Enum.TextureMode.Stretch, -- U = 0 at the newest end (to confirm in the lab)
				FaceCamera = true,
				Lifetime = shape.lifetime,
				WidthScale = TRAIL_WIDTH_SCALE,
				Color = TRAIL_COLOR,
				Transparency = TRAIL_TRANSPARENCY,
				LightEmission = 0,
				LightInfluence = 0,
				Enabled = false,
			})
			table.insert(ribbons, { a0 = a0, a1 = a1, trail = trail, shape = shape })
		end
	end

	-- Quality Low: no fragments (docs/art-production/fireball/ITERATION_C.md, "qualidade baixa").
	local fragments: ParticleEmitter? = nil
	if options.fragments and Quality.atLeast("Medium") and ready("fragments", { FRAGMENT_TEXTURE }) then
		fragments = Particles.emitter(Particles.attachment(holder, Vector3.new(0, 0, FRAGMENT_BEHIND)), {
			texture = FRAGMENT_TEXTURE,
			flipbook = { layout = "Grid2x2", mode = "Loop", fps = { 12, 12 } },
			Enabled = false,
			Rate = 18,
			Lifetime = range(0.25, 0.45),
			Size = ns({ { 0, 0.55 }, { 1, 0.15 } }),
			Speed = range(1.5, 4),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 3,
			Acceleration = Vector3.new(0, 1, 0), -- contract (0, 0, 1) in its z-up mock-up: rises a little
			VelocityInheritance = 0, -- the bits stay where they tore off
			Color = cs({ { 0, WHITE }, { 1, Color3.new(1, 0.35, 0.2) } }),
		})
	end

	if #ribbons > 0 or fragments then
		scope:after(FLIGHT_EXTRAS_AT, function()
			for _, ribbon in ribbons do
				ribbon.trail.Enabled = true
			end
			if fragments then
				fragments.Enabled = true
			end
		end)
	end

	local light: PointLight? = nil
	if options.lights and Quality.atLeast("Medium") then
		light = pointLight(holder, BALL_LIGHT.color, BALL_LIGHT.range, BALL_LIGHT.brightness)
	end

	local elapsed = 0
	local function step(dt: number)
		elapsed += dt
		for _, ribbon in ribbons do
			local shape = ribbon.shape
			local phase = math.rad(shape.phase)
			local angle = phase + 2 * math.pi * shape.turns * elapsed
			local orbit = shape.radius * (1 + TRAIL_BREATHE * math.sin(2 * math.pi * TRAIL_BREATHE_HZ * elapsed + phase))
			local radial = Vector3.new(math.cos(angle), math.sin(angle), 0)
			local centre = radial * orbit + Vector3.new(0, 0, shape.behind)
			-- Width of the ribbon = distance between its two attachments.
			ribbon.a0.Position = centre + radial * (shape.width / 2)
			ribbon.a1.Position = centre - radial * (shape.width / 2)
		end
		if light then
			light.Brightness = BALL_LIGHT.brightness * (1 + 0.15 * math.sin(2 * math.pi * 7.3 * elapsed) + 0.08 * math.sin(2 * math.pi * 13.1 * elapsed))
		end
	end
	step(0)
	return step
end

---------------------------------------------------------------- impact
function Fireball.impactSpec()
	return {
		angles = { 0, 45, 90 },
		sheets = IMPACT_SHEETS,
		packing = "PerAngle",
		grid = { columns = 4, rows = 4 },
		cellPixels = 256,
		fps = FPS,
		size = IMPACT_SIZE,
		anchor = Vector2.new(0.5, 0.6875), -- the centre of the burst
		rotate = false, -- up = world up
		once = true,
		angleMode = "surface", -- horizontal angle to the normal, > 90 uses 90, mirrored on the other side
		hysteresis = 0, -- one shot: the row is picked per drawing, nearest
		loop = { from = 0, count = 12, holds = IMPACT_HOLDS },
		alwaysOnTop = Fireball.options.alwaysOnTop,
	}
end

-- `normal` points away from what was hit. `radius` (blastRadius 6) is already the size the
-- sheets were drawn for (21.33 studs: the biggest drawing has the radius of the blow).
function Fireball.impact(position: Vector3, normal: Vector3, outcome: string, _radius: number)
	if outcome == "Expired" then
		return -- burns out at its range: nothing (contract section 7)
	end
	if outcome == "Hit" then
		Burn.markHit(position, normal)
	end
	local up = if math.abs(normal.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local centre = position + normal * IMPACT_OFFSET
	local scope = Scope.new()
	local holder = scope:add(Particles.holder(CFrame.lookAt(centre, centre + normal, up), "FireballV2Impact"))
	if ready("impact", IMPACT_SHEETS) then
		Impostor.attach(holder, Fireball.impactSpec(), scope)
	end
	if Fireball.options.lights and Quality.atLeast("Medium") then
		-- local +Z is away from the normal: the light sits at contact + normal x 1.5
		local light = pointLight(Particles.attachment(holder, Vector3.new(0, 0, IMPACT_OFFSET - IMPACT_LIGHT.offset)), IMPACT_LIGHT.flashColor, IMPACT_LIGHT.range, IMPACT_LIGHT.flash[1])
		local elapsed = 0
		scope:add(RunService.RenderStepped:Connect(function(dt: number)
			elapsed += dt
			local frame = math.floor(elapsed * FPS)
			if frame < #IMPACT_LIGHT.flash then
				light.Color = IMPACT_LIGHT.flashColor
				light.Brightness = IMPACT_LIGHT.flash[frame + 1]
			elseif frame < IMPACT_LIGHT.lastFrame then
				light.Color = IMPACT_LIGHT.color
				light.Brightness = IMPACT_LIGHT.decay * math.exp(-(frame - #IMPACT_LIGHT.flash) / IMPACT_LIGHT.decayFrames)
			else
				light.Enabled = false
			end
		end))
	end
	-- Removed by the lab (stop) or at the end of the one shot.
	scope:add(holder.Destroying:Connect(function()
		scope:destroy()
	end))
	scope:after(IMPACT_SECONDS, function()
		scope:destroy()
	end)
end

return Fireball
