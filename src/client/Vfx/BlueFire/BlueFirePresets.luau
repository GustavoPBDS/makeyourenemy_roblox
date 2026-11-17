-- Blue Fire kit numbers (experimental, Blue Fire study V1; docs/art-production/bluefire/STUDY_V1.md). A visual
-- variation of Fire, not a new element. The kit's logic reads only these; nothing here is gameplay (no damage,
-- burn, range or cooldown). Times in seconds, sizes in studs, angles in degrees. Blue fire is Fire hotter and
-- harder: a smaller mass, drawn on 1s (24 per second, V2 is on 2s), squeezed before it is released, fast and
-- directional, cooling to a dark navy rim with a cyan outline (never grey smoke).
local Presets = {}

Presets.order = { "A", "B", "C" }

Presets.Common = {
	-- The images carry their tones (white-blue core, pale cyan, azure, deep blue edge): Color stays white.
	-- LightEmission stays low: flat colour is the identity; additive blue over the light floor turns neon.
	lightEmission = 0.1,
	fragment = Color3.fromRGB(150, 225, 255), -- EarthChips tint: incandescent blue fragments
	soot = Color3.fromRGB(44, 56, 104), -- EarthDust tint: thin deep blue-grey soot (dissipation, C only)
	quality = {
		Low = { particles = 0.4, trails = 1, secondary = false, lights = false },
		Medium = { particles = 0.7, trails = 2, secondary = true, lights = true },
		High = { particles = 1, trails = 2, secondary = true, lights = true },
	},
	-- A play starts as Low when farther than `far` from the camera or when `plays` Blue Fire plays already run.
	lod = { far = 140, plays = 4 },
	-- PointLights: the residual light. One per play at most, `maxAlive` for all Blue Fire plays; none on Low.
	light = { color = Color3.fromRGB(110, 186, 255), perPlay = 1, maxAlive = 4 },
	-- The flight body (Vfx/Impostor): BlueFireFlight is one 8x8 atlas of 128, 5 rows x 12 drawings, on 1s.
	flight = { angles = { 0, 45, 90, 135, 180 }, cellPixels = 128, drawings = 12, fps = 24, size = 4.6, hysteresis = 8 },
}

-- A: a small, very hot shot. The mass squeezes in the hand (it pulses smaller and bigger, tongues lick into
-- it), leaves fast with two tight helix trails and shed fragments, and hits in one direction: the burst
-- thrown off the surface along the reflection, tongues sprayed the same way, fragments, a short light.
Presets.A = {
	kind = "Projectile",
	label = "A - concentrated blue fire shot",
	speed = 120, -- demonstrator only
	demoRange = 60,
	charge = { seconds = 0.32, scale = { 0.3, 0.75 }, pulse = 0.18, pulses = 3, tongues = 8, radius = 2.4, tongueSize = 1.1 },
	travel = { scale = 0.8, shed = 14, fragments = 10 },
	-- Two Trails in Stretch + FaceCamera on a helix (Fireball V2 technique), tighter and faster than V2's.
	trails = {
		list = {
			{ life = 0.14, width = 0.55, radius = 0.32, back = 0.4, phase = 0 },
			{ life = 0.1, width = 0.35, radius = 0.24, back = 0.35, phase = 160 },
		},
		turns = 3.5,
		breathe = 0.25,
		breatheHz = 2.2,
	},
	impact = { size = 7, life = 0.55, lean = 0.6, tongues = 10, cone = 35, speed = { 14, 24 }, tongueSize = 1.6, fragments = 14, light = 3, range = 14, fade = 0.4 },
}

-- B: a continuous stream. Masses (tongues born white-hot, licking, cooling) are thrown along the aim, slowed
-- by drag so they overlap and grow; a faster, smaller inner layer keeps the hot core near the hand; where
-- the stream ends (a surface, or its reach) the masses burst and burn out.
Presets.B = {
	kind = "Stream",
	label = "B - blue fire stream",
	demoRange = 18,
	open = 0.12, -- the emitters reach full rate in 3 drawings
	hold = 1.6,
	outer = { rate = 34, speed = { 26, 34 }, spread = 7, life = { 0.55, 0.7 }, size = { 0.9, 3.4 }, drag = 1.6, rise = 3 },
	inner = { rate = 22, speed = { 34, 42 }, spread = 4, life = { 0.25, 0.32 }, size = { 0.6, 1.5 }, drag = 1 },
	ends = { every = 0.14, size = 4.2, life = 0.45, fragments = 4 },
	glow = { brightness = 2.2, range = 14, fade = 0.3 },
}

-- C: an eruption. The mass gathers squeezed above the ground (tongues lick into it, it pulses), then three
-- masses expand into one silhouette, tongues shoot up, fragments fly and fall; residual combustion licks on
-- the ground and thins out while a little soot rises.
Presets.C = {
	kind = "Eruption",
	label = "C - blue fire eruption",
	demoRange = 0,
	height = 1.2,
	gather = { seconds = 0.6, scale = { 0.45, 1.3 }, pulse = 0.15, pulses = 4, tongues = 14, radius = 5, tongueSize = 1.4 },
	burst = { size = 13, life = 0.8, sides = { { -2.4, 0.7, 0.06 }, { 2.2, 0.6, 0.12 } } }, -- side: offset, scale, delay
	rising = { count = 12, cone = 22, speed = { 14, 26 }, size = 2.6, life = { 0.5, 0.75 } },
	fragments = { count = 22, speed = { 16, 30 }, cone = 45 },
	residual = { seconds = 1.4, every = 0.09, radius = 3.5, size = 1.7, life = { 0.4, 0.6 }, soot = 8 },
	glow = { brightness = 4, range = 22, fade = 1.6 },
}

return Presets
