-- Burn V2 (Fireball iteration C2): the burn Fireball V2 leaves on a target. Art direction
-- APPROVED by the owner in Studio (2026-11-16), NOT ACTIVE yet: Config/VfxLooks keeps Burn v1
-- active; played by the VFX Lab (Fireball/v2) or, with GameConfig.DevMode, when made active.
-- Parameters frozen (docs/art-production/fireball/V2_STUDIO_RECORD.md): a visual change is v3.
--
-- Every number below comes from the art session's contract, not from this module:
--   docs/art-production/fireball/V2_ASSET_CONTRACT.md sections 8-10 and
--   assets/Fireball/v2/publish/manifest.json ("FireballV2BurnLoop", "FireballV2BurnLick", light.burn);
--   where the contract gives a curve in words, the formula of its mock-up
--   (assets/VfxLibrary/prototypes/fire/scene_c.py / scene_c2.py) is used and named.
--
-- It is ONE fire clinging to the target plus a few loose tongues, not a cloud of particles:
--   clinging fire  impostor billboard (FireballV2BurnLoop) at the impact point on the target,
--                  0.6 stud below it, held by an attachment on the model: loop 0-11 on 2s for the
--                  status, its size 1.0 -> 0.6; when the status ends, the end clip 12-15 (2,2,3,3)
--   licks          ParticleEmitter (FireballV2BurnLick, OneShot flipbook) within 2 studs,
--                  about 6 per second at the start falling to 1 at the end
--   light          PointLight that flickers and fades to 0 over the status
-- Server timeline (contract section 10): the burn starts 3 frames after the contact.
-- Missing textures are NEVER replaced by a stand-in: that piece is not drawn and
-- VFX_LOOK_NOT_READY is logged (the version is not ready for an art review).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Impostor = require(script.Parent.Parent.Parent.Impostor)
local Library = require(script.Parent.Parent.Parent.Library)
local Particles = require(script.Parent.Parent.Parent.Particles)
local Quality = require(script.Parent.Parent.Parent.Quality)

local ns, range = Particles.ns, Particles.range

local FPS = 24 -- frames per second of every timing in the contract
local LOOP_SHEET = "FireballV2BurnLoop"
local LICK_SHEET = "FireballV2BurnLick"
local START_DELAY = 3 / FPS -- contract section 10: BossStatus plays at contact + 3 frames
local BELOW_IMPACT = 0.6 -- studs under the impact point (contract section 8)
local HIT_MEMORY = 0.5 -- seconds a Fireball V2 hit position is used by the burn that follows it
local CLINGING = { -- manifest FireballV2BurnLoop
	angles = { 0 },
	sheets = { LOOP_SHEET },
	grid = { columns = 4, rows = 4 },
	cellPixels = 256,
	fps = FPS,
	size = 6.6,
	anchor = Vector2.new(0.5, 0.8), -- the base of the fire
	rotate = false, -- up = world up
	loop = { from = 0, count = 12, holds = table.create(12, 2) },
	outro = { from = 12, count = 4, holds = { 2, 2, 3, 3 } },
}
local END_SCALE = 0.6 -- size at the end of the status (1.0 at its start)
-- Licks (manifest FireballV2BurnLick.particle). Particles are drawn around their centre; the
-- manifest anchor (0.5, 0.79) is the base of the tongue, so the emitter is lifted by
-- (0.79 - 0.5) x the mean size for the base to sit where the mock-up put it.
local LICK = {
	radius = 2, -- "within 2 studs of the clinging fire"
	rateStart = 6, -- per second at the start of the status
	rateEnd = 1, -- per second at its end
	lift = (0.7916666666666666 - 0.5) * 3.0,
}
local LIGHT = { -- manifest light.burn; flicker and fade as in scene_c.py (amplitude 0.2, 1.7 rad per frame)
	color = Color3.new(1, 0.5, 0.15),
	range = 9,
	brightness = 0.25,
	flicker = 0.2,
	flickerRate = 1.7 * FPS, -- radians per second
	fadeExtraFrames = 6,
	offsetNormal = 1, -- studs along the impact normal
	offsetUp = 1,
}

local Burn = {}

-- Version v2 of Looks/Burn: experimental (Config/VfxLooks does not approve it).
Burn.textures = { "FireballV2BurnLoop", "FireballV2BurnLick" } -- required (literal: read by tools/vfx/check_assets.py)
Burn.optionalTextures = {}
Burn.strictTextures = true -- no stand-ins: a missing texture means "not ready", never a fallback
-- After the status ends: end clip 10 frames (0.42 s), licks live up to 1.0 s, + the 3-frame start delay and a margin.
Burn.settle = 1.3
-- Lab switches (Looks/Fireball/v2 setOptions forwards them).
Burn.options = { licks = true, lights = true, alwaysOnTop = false }

local lastHit: { position: Vector3, normal: Vector3, at: number }? = nil
local warned: { [string]: boolean } = {}

-- Fireball V2's impact tells where it hit, so the clinging fire starts on that spot.
function Burn.markHit(position: Vector3, normal: Vector3)
	lastHit = { position = position, normal = normal, at = os.clock() }
end

local function ready(stage: string, keys: { string }): boolean
	local missing = Library.missing(keys)
	if #missing == 0 then
		return true
	end
	local tag = stage .. ":" .. table.concat(missing, ",")
	if not warned[tag] then
		warned[tag] = true
		Log.warn("VFX_LOOK_NOT_READY", "BurnV2", { stage = stage, missing = table.concat(missing, ", "), drawn = "nothing (no stand-in): not ready for an art review" })
	end
	return false
end

function Burn.status(model: Model, scope)
	local root = model.PrimaryPart
	if not root then
		return nil
	end
	local options = Burn.options
	local hit = if lastHit and os.clock() - lastHit.at <= HIT_MEMORY then lastHit else nil
	local impactPoint = if hit then hit.position else root.Position
	local normal = if hit then hit.normal else Vector3.zero
	local point = impactPoint - Vector3.new(0, BELOW_IMPACT, 0)
	local seat = root.CFrame:PointToObjectSpace(point)

	-- Created now (inside the VFX Lab's redirection), switched on after the start delay.
	local licks: ParticleEmitter? = nil
	local lickHolder: BasePart? = nil
	if options.licks and ready("burn licks", { LICK_SHEET }) then
		local holder = scope:add(Particles.holder(impactPoint + Vector3.new(0, LICK.lift, 0), "FireballV2BurnLicks"))
		holder.Size = Vector3.one * LICK.radius * 2
		lickHolder = holder
		licks = Particles.emitter(holder, {
			texture = LICK_SHEET,
			flipbook = { layout = "Grid4x4", mode = "OneShot" },
			Enabled = false,
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			EmissionDirection = Enum.NormalId.Top,
			Orientation = Enum.ParticleOrientation.FacingCamera,
			Rate = LICK.rateStart,
			Lifetime = range(0.7, 1.0),
			Size = ns({ { 0, 3.0, 0.6 }, { 1, 3.0, 0.6 } }), -- 2.4-3.6
			Rotation = range(-12, 12),
			Speed = range(0.8, 1.6),
			SpreadAngle = Vector2.new(10, 10),
		})
	end

	local light: PointLight? = nil
	if options.lights and Quality.atLeast("Medium") then
		local lightAt = root.CFrame:PointToObjectSpace(impactPoint + normal * LIGHT.offsetNormal + Vector3.new(0, LIGHT.offsetUp, 0))
		local holder = scope:add(Particles.attachment(root, lightAt))
		local made = Instance.new("PointLight")
		made.Color = LIGHT.color
		made.Range = LIGHT.range
		made.Brightness = 0
		made.Shadows = false
		made.Enabled = false
		made.Parent = holder
		light = made
	end

	local clinging = nil
	local started: number? = nil
	local statusSeconds = 0
	scope:after(START_DELAY, function()
		started = os.clock()
		if ready("burn", { LOOP_SHEET }) then
			-- The attachment belongs to the impostor: it must outlive a fading scope until the end clip is over.
			local seatAttachment = Particles.attachment(root, seat)
			seatAttachment.Name = "FireballV2Burn"
			local spec = table.clone(CLINGING)
			spec.alwaysOnTop = options.alwaysOnTop
			clinging = Impostor.attach(seatAttachment, spec, scope)
			if clinging then
				clinging:own(seatAttachment)
			else
				seatAttachment:Destroy()
			end
		end
		if licks then
			licks.Enabled = true
		end
		if light then
			light.Enabled = true
		end
	end)
	if light or lickHolder then
		scope:add(RunService.RenderStepped:Connect(function()
			if lickHolder then
				lickHolder.CFrame = CFrame.new(root.CFrame:PointToWorldSpace(seat) + Vector3.new(0, BELOW_IMPACT + LICK.lift, 0))
			end
			if light and started then
				local frames = (os.clock() - started) * FPS + START_DELAY * FPS -- frames since the contact
				local fade = math.max(0, 1 - frames / (statusSeconds * FPS + LIGHT.fadeExtraFrames))
				light.Brightness = LIGHT.brightness * (1 + LIGHT.flicker * math.sin((os.clock() - started) * LIGHT.flickerRate)) * fade
			end
		end))
	end

	return function(remaining: number, duration: number)
		statusSeconds = duration
		local share = math.clamp(remaining / math.max(duration, 1e-3), 0, 1)
		if clinging then
			clinging:setScale(END_SCALE + (1 - END_SCALE) * share)
		end
		if licks then
			licks.Rate = (LICK.rateEnd + (LICK.rateStart - LICK.rateEnd) * share) * Quality.scale()
		end
	end
end

return Burn
