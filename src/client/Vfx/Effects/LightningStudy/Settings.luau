--!strict
-- Lightning study (visual branch of Fire): every number of the experimental discharge in one place.
-- ART STUDY, NOT A SKILL: there is no Lightning ability in Config/Abilities; nothing here is damage,
-- range, cooldown or a mechanic. The values come from the approved iteration 2
-- (docs/art-production/lightning/ITERATION_2.md and LAB_TEST.md).
--
--   Settings.INTENSITY[A|B|C]   artistic settings of the same generator (not power levels)
--   Settings.EXPOSURE[on1|on2|on3]  frames a pulse is held, frames of empty gap, break-up frames
--   Settings.PALETTE[cyan|amber|violet]  colour of the rim and the light (the core is always white)
--   Settings.QUALITY[Low|Medium|High]  how much of it a device draws
--   Settings.TEXTURES             the Config/VfxAssets.Textures keys it draws with (all required)
local Settings = {}

Settings.FPS = 24 -- the drawing clock (Yoshida's 24 frames per second)

Settings.INTENSITY = {
	-- half: half-width of the main band (studs); knot: gain of a knot over it; knots per drawing;
	-- pinch: width of the threads between knots; core: white core share of a band where it is thick
	A = { label = "A fine", half = 0.12, knot = 1.8, knots = 1, pinch = 0.6, core = 0.62, secondaries = { 0, 1 }, secLength = { 0.22, 0.35 }, forks = 0, small = { 2, 3 }, detached = 0.4, impact = 0.85, crawl = 2, floor = 0, light = 0.8 },
	B = { label = "B medium", half = 0.2, knot = 2.1, knots = 2, pinch = 0.52, core = 0.64, secondaries = { 1, 2 }, secLength = { 0.3, 0.48 }, forks = 1, small = { 3, 5 }, detached = 0.5, impact = 1.1, crawl = 3, floor = 2, light = 1.0 },
	C = { label = "C intense", half = 0.28, knot = 2.5, knots = 3, pinch = 0.46, core = 0.66, secondaries = { 2, 3 }, secLength = { 0.34, 0.55 }, forks = 2, small = { 5, 7 }, detached = 0.55, impact = 1.4, crawl = 4, floor = 3, light = 1.25 },
}

Settings.EXPOSURE = {
	on1 = { hold = 1, gap = 1, breakup = 2 },
	on2 = { hold = 2, gap = 1, breakup = 3 }, -- the owner's choice for the start
	on3 = { hold = 3, gap = 2, breakup = 3 },
}

Settings.PALETTE = {
	cyan = { rim = Color3.fromRGB(96, 206, 255), light = Color3.fromRGB(110, 200, 255) },
	amber = { rim = Color3.fromRGB(255, 190, 64), light = Color3.fromRGB(255, 176, 70) },
	violet = { rim = Color3.fromRGB(190, 120, 255), light = Color3.fromRGB(176, 120, 255) },
}

Settings.QUALITY = {
	-- smallShare: share of the small arcs drawn; the others: on/off or a cap
	High = { smallShare = 1, secondaries = 3, forks = 2, crawl = 4, floor = 3, prepArcs = 3, lights = true, sparks = 16 },
	Medium = { smallShare = 0.6, secondaries = 2, forks = 1, crawl = 3, floor = 1, prepArcs = 2, lights = true, sparks = 10 },
	Low = { smallShare = 0, secondaries = 1, forks = 0, crawl = 1, floor = 0, prepArcs = 1, lights = false, sparks = 0 },
}

-- Texture keys (Config/VfxAssets.Textures, block "Lightning study"). All are required for an art
-- review. While one is empty the play logs VFX_LOOK_NOT_READY once and draws without it, never with
-- a stand-in: Beams without their texture are flat silhouettes (geometry, joints, timing and cost
-- can be checked, the look cannot); flipbooks, glows and sparks without theirs are not drawn.
Settings.TEXTURES = {
	"LightningStudyBand", -- Beam: the band of every piece, white body + dark sawtooth contour; tinted by the palette
	"LightningStudyCore", -- Beam: the white core laid over the thick pieces (knots); never tinted
	"LightningStudyCrackle", -- 4x4 flipbook, the preparation's fragments, rim layer (tinted)
	"LightningStudyCrackleCore", -- 4x4 flipbook, the same fragments' white core layer
	"LightningStudyShards", -- 4x4 flipbook, the impact's wedges, rim layer (tinted)
	"LightningStudyShardsCore", -- 4x4 flipbook, the impact's white core layer
	"LightningStudySpark", -- particle: a straight spark (VelocityParallel)
	"LightningStudyGlow", -- soft local glow behind the impact and the charge (tinted, low opacity)
}

-- Sizes in studs and texture tiling.
Settings.BAND_TEXTURE_LENGTH = 1.6 -- Beam TextureMode Wrap: one repeat of the sawtooth per 1.6 studs
Settings.CORE_TEXTURE_LENGTH = 1.2
Settings.JOINT_OVERLAP = 0.35 -- each segment Beam extends this share of its width past an inner vertex (closes the joint)
Settings.CORE_Z_OFFSET = 0.05 -- the core Beam is drawn a little towards the camera, over the band
Settings.CRACKLE_SIZE = 4.2 -- studs across the preparation's flipbook (bigger than iteration 2's 2.6: read from the gameplay camera)
Settings.FOCUS_DISTANCE = 0.9 -- studs in front of the hand where the energy gathers
Settings.SHARDS_SIZE = 7.0 -- studs across the impact flipbook x intensity.impact (iteration 2: 6.4; a little more force)
Settings.GLOW_SIZE = 7.0 -- x intensity.impact at the target, half of it at the hand
Settings.IMPACT_OFFSET = 0.35 -- studs from the surface along its normal
Settings.MAX_OFFSET = 1.4 -- studs: sideways reach of the channel (from behind, a bigger detour reads as a hook)
Settings.MISS_DISTANCE = 26 -- studs the bolt travels when there is no target (study only)
Settings.FLIPBOOK_GRID = 4 -- every flipbook is 4x4 cells of 256 px (1024 x 1024)
Settings.FLIPBOOK_CELL = 256
Settings.HAND_FORWARD = 1.3 -- studs in front of the root where the hand is, when there is no character
Settings.HAND_UP = 0.4
Settings.PREP_RADIUS = 1.2 -- studs: reach of the arcs jumping around the hand while it charges
Settings.KNOT_SIZE = 0.45 -- studs: the bright knot at the hand in the last frames of the charge
Settings.FLOOR_REACH = 6 -- studs below the landing point within which the floor gets arcs
Settings.HAND_LIGHT_RANGE = 8
Settings.TARGET_LIGHT_RANGE = 14
Settings.DURATION_MARGIN = 0.1 -- seconds past the last frame in the declared duration

-- The flipbooks' cells. Crackle: cells 0-7 = the 8 drawings of the charge tightening, cells 8-15 =
-- a second drawing of each (the hold on 2s alternates them, so the charge never freezes).
-- Shards: cells 0-5 = the impact's drawings, played 0, 1, 2 on 1s then 2, 3, 3, 4, 4, 5, 5 on 2s.
Settings.CRACKLE_DRAWINGS = 8
Settings.SHARDS_CELLS = { 0, 1, 2, 2, 3, 3, 4, 4, 5, 5 } -- cell per frame from the first pulse
-- More force at the impact (owner, 2026-11-16): the wedges kick bigger on the frame each pulse lands.
Settings.IMPACT_KICK = { 1.3, 1.12, 1.2 } -- size gain on pulse 1, 2, 3
Settings.SPARK = { speed = { 18, 34 }, lifetime = { 0.12, 0.25 }, size = 0.16, spread = 70, drag = 6 }

Settings.FRAMES = {
	prep = 10, -- 0..9 preparation
	prepOnOnes = 6, -- the charge is drawn on 2s, then on 1s from this frame (it tightens)
	prepArcsFrom = 2, -- the arcs around the hand start here
	knotFrom = 7, -- the bright knot at the hand from this frame
	surfaceUntil = 34,
	residual = { from = 24, to = 36, every = 4, lit = 2 }, -- lit `lit` frames out of `every`
	floorFrom = 3, -- frames after the first pulse
	floorUntil = 28,
	onTwosAfterBreakup = 2, -- surface arcs are redrawn every frame until this many frames past the break-up
	finish = 40, -- nothing is drawn from here on
}

-- Light per frame (shape of iteration 2; PointLight.Brightness = value x intensity.light x brightness).
Settings.LIGHT = {
	brightness = 1.6,
	prepBase = 0.1,
	prepGain = 0.06, -- per frame of the charge
	prepFlicker = 0.55, -- every third frame of the charge is dimmer
	pulseHand = 0.9,
	pulseTarget = { 1.8, 1.8, 2.1 }, -- per pulse
	pulseGlow = 0.55,
	gap = { hand = 0.2, target = 0.35, glow = 0.2 }, -- the empty frames between pulses
	breakTarget = 0.6,
	breakGlow = 0.25,
	residual = 0.22,
	handGlow = { 0.15, 0.5 }, -- glow at the hand from the first to the last frame of the charge
}

-- How the pieces are drawn.
Settings.CORE_TEXTURE_FIT = 0.935 -- the core texture's body (92%) is wider than the band's (86%): the core Beam is
-- narrowed by their ratio so the white keeps its iteration 2 share of the VISIBLE band (publish_lab.py)
Settings.CORE_FROM = 0.9 -- channel/secondaries: the core shows only where the half-width is >= this x half
Settings.CORE_SMALL = 0.45 -- core share of the small arcs (drawn along)
Settings.CORE_CRAWL = 0.5 -- core share of the surface arcs
Settings.MIN_WIDTH = 0.01 -- studs: a segment narrower than this at both ends is not drawn
Settings.LEVEL_Z = { [0] = 0.03, [1] = 0.02, [2] = 0.01, [3] = 0 } -- ZOffset per level: the channel over its branches
Settings.CHARGE_SCALE = { 0.7, 1 } -- preparation size from the first to the last frame of the charge
Settings.BREAKUP = { keepMin = 0.35, widthMin = 0.55 } -- the last drawing splits: share of segments kept, width
Settings.SURFACE = { length = { 1.4, 2.6 }, width = 1.1 } -- width x the band width
Settings.FLOOR = { length = { 1.6, 3.0 }, width = 1.3, lift = 0.08 }
Settings.RESIDUAL = { target = { 2, 3 }, length = { 0.5, 1.1 }, half = 0.35, handLength = 0.5 } -- half x intensity half
Settings.OFFSET_SHARE = 0.055 -- the sideways reach never passes this share of the distance (short shots)

-- Cost (2026-11-17, after the Studio stress runs). The art of a discharge that is near and alone is
-- untouched (detail 3 = everything High draws). What it draws beyond that depends on its size on screen
-- (LOD) and on its priority among the discharges running (CROWD): own discharge first, then nearest.
Settings.JOINT_SHARE_ANGLE = 20 -- degrees: a joint turning less shares one Attachment (no overlap needed there)
Settings.LOD = {
	bandPixels = { [3] = 6, [2] = 3, [1] = 1.5 }, -- on-screen width of the band at which a discharge keeps detail 3 / 2 / 1
	viewportFallback = 1080, -- px, when the camera has no ViewportSize
}
Settings.CROWD = { [3] = 3, [2] = 8, [1] = 16 } -- priority rank up to which a discharge keeps detail 3 / 2 / 1
Settings.DETAIL = {
	-- caps per detail level (the device's Settings.QUALITY still applies on top); thinCore: white core on the
	-- thin arcs (small, surface, floor, charge); shoulders: the knots' shoulder vertices; smallEvery: frames
	-- between two drawings of the small arcs
	[3] = { smallShare = 1, secondaries = 3, forks = 2, crawl = 4, floor = 3, prepArcs = 3, sparks = 1, thinCore = true, shoulders = true, smallEvery = 1 },
	[2] = { smallShare = 0.6, secondaries = 2, forks = 1, crawl = 3, floor = 2, prepArcs = 2, sparks = 0.6, thinCore = true, shoulders = true, smallEvery = 1 },
	[1] = { smallShare = 0.35, secondaries = 2, forks = 0, crawl = 2, floor = 1, prepArcs = 1, sparks = 0.4, thinCore = false, shoulders = true, smallEvery = 2 },
	[0] = { smallShare = 0, secondaries = 1, forks = 0, crawl = 1, floor = 0, prepArcs = 1, sparks = 0, thinCore = false, shoulders = false, smallEvery = 2 },
}
Settings.LIGHTS_MAX = 4 -- only the first discharges by priority light the scene (PointLights are costly)
Settings.RANK_EVERY = 6 -- heartbeats between two rankings (camera distance, priority, detail)
Settings.UPDATE_BUDGET_MS = 3 -- Lua ms per heartbeat; past it, the lower-priority discharges draw one heartbeat later
Settings.RESERVE = { fromFrame = 4, pointsPerBeam = 0.7 } -- the charge creates the Beams the pulses need from this frame on
Settings.ESTIMATE = { smallSegments = 2.5, crawlSegments = 7 } -- segments of a small arc / a surface arc (reserve)
Settings.SHARED_RESERVE_MAX = 4000 -- idle Beams (and as many Attachments) kept between discharges
Settings.DONATE_AFTER_BREAKUP = 1 -- frames after the break-up from which a discharge gives its idle instances away
Settings.HEARTBEAT_SAMPLES = 6000 -- heartbeats kept for the p95 of the cost line

Settings.REPORT_COST = true -- log LIGHTNING_STUDY_COST (update times, peak Beams) once per play

return Settings
