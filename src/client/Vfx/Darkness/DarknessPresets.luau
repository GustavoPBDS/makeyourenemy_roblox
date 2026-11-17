-- Darkness kit numbers (experimental, Darkness library V1; docs/art-production/darkness/STUDY_V1.md). The kit's
-- logic reads only these; nothing here is gameplay (no damage, pull, debuff, range or cooldown: the absorption is
-- drawn, never applied). Times in seconds, sizes in studs. Darkness takes light away: near-black masses whose
-- only lit line is a thin violet rim on their outside, slow and heavy, pulling in rather than pushing out.
local Presets = {}

Presets.order = { "A", "B", "C" }

Presets.Common = {
	-- Mass layers (DarknessMass is a white mask; these tint it). The rim is the only light in the drawing and it
	-- stays thin and low: it recuts the black on a dark map without becoming a light source.
	colors = {
		core = Color3.fromRGB(9, 7, 14),
		band = Color3.fromRGB(30, 17, 50),
		rim = Color3.fromRGB(128, 88, 186),
		rimHot = Color3.fromRGB(168, 128, 222), -- C at the peak of the compression, briefly
		lines = Color3.fromRGB(52, 34, 80), -- suction lines: dark, never bright
	},
	opacity = { core = 1, band = 0.95, rim = 0.75 },
	-- Held drawings: the masses boil "on threes", tendrils move "on twos", bursts "on ones".
	fps = { boil = 8, move = 12, burst = 24 },
	boil = 0.06, -- lobe wander per held drawing, share of the mass radius
	canvas = { pixelsPerStud = 24, lift = 0.04 }, -- ground canvases: resolution, height over the surface
	tendril = { textureLength = 4, jitter = 0.22, zOffset = -0.5 }, -- behind the masses in the sort order
	quality = {
		Low = { lobes = 4, segments = 0.6, tendrils = 0.5, branches = 0, particles = 0.35, lines = false, satellites = 2 },
		Medium = { lobes = 6, segments = 0.8, tendrils = 0.75, branches = 1, particles = 0.65, lines = true, satellites = 3 },
		High = { lobes = 8, segments = 1, tendrils = 1, branches = 2, particles = 1, lines = true, satellites = 4 },
	},
	-- A play starts as Low when farther than `far` from the camera, or when the kits' ribbon Beams alive are over
	-- `beams`, or the mass lobe labels alive (all Darkness plays) are over `labels`.
	lod = { far = 120, beams = 900, labels = 420 },
	reserve = { ribbons = 600, canvases = 24 }, -- kept for the next plays (unparented); emptied with the last play
	particleTail = 0.7,
}

-- A: shadow projectile. Lobes gather into an irregular mass at the hand while flecks and dark lines are pulled
-- in; a pause; it flies heavy, its back lobes smeared along the screen motion and three tendrils swimming
-- behind it; at the contact it expands (on ones), throws tendrils over the surface and a stain, holds, then
-- everything retracts into the point and collapses, the flecks falling back in.
Presets.A = {
	kind = "Bolt",
	label = "A - shadow projectile",
	speed = 46,
	demoRange = 34,
	radius = 0.95,
	span = 7, -- canvas side (studs): the expansion and the smear must fit
	charge = { time = 0.5, steps = 4, spread = 2.6, grow = 0.25, converge = { radius = 3.2, flecks = 14, lines = 10, time = 0.45 } },
	pause = 0.12,
	trail = 1,
	tendrils = { count = 3, length = { 2.6, 4.2 }, width = 0.34, segments = 9, grow = 0.16, root = 0.22, fan = 0.7, wave = { amp = 0.5, waves = 1.4, speed = 2.2, lift = 0.6 } },
	impact = {
		expand = { time = 0.08, spread = 2.1, grow = 1.45 },
		hold = 0.14,
		retract = { time = 0.45, steps = 4, spread = 0.35, grow = 0.3 },
		tendrils = { count = 5, length = { 2.2, 3.8 }, width = 0.3, segments = 7, grow = 0.12, curl = 0.9, wave = { amp = 0.25, waves = 1.2, speed = 1.4, lift = 0.4 } },
		stain = { radius = 2.2, span = 8 },
		flecks = 12,
		converge = { radius = 2.4, flecks = 10, lines = 6, time = 0.42 },
	},
}

-- B: shadow current. A stain opens at the caster's feet; tendrils creep out of it along the floor on their own
-- curving paths (one bowed left, one right...), budding short branches that curl and pull back, and converge
-- on the target: a stain opens under it, the tips climb around it and a mass gathers there. Then the tails let
-- go of the caster and the current withdraws into the target, which breaks into pieces.
Presets.B = {
	kind = "Current",
	label = "B - shadow current",
	demoRange = 24,
	emerge = 0.3,
	speed = 24, -- studs per second of the tips
	stagger = 0.07,
	tendrils = { count = 4, width = 0.42, segments = 16, bow = 3.0, lift = 0.22, samples = 18, wave = { amp = 0.35, waves = 2.2, speed = 1.1, lift = 0.25 } },
	coil = { radius = 1.15, height = 2.4, turns = 1.15, samples = 10 },
	branches = { length = { 1.4, 2.6 }, width = 0.2, segments = 6, grow = 0.22, hold = 0.25, retract = 0.3, curl = 2.2, wave = { amp = 0.12, waves = 1, speed = 1.5, lift = 0.3 } },
	hold = 0.55,
	release = 0.7,
	pools = { caster = { radius = 1.6, span = 6 }, target = { radius = 2.1, span = 8 } },
	mass = { radius = 0.7, span = 5, height = 1.3, gather = 0.3 },
	converge = { radius = 2.6, flecks = 10, lines = 6, time = 0.4 },
}

-- C: shadow vortex. A stain opens and starts turning; streams of shadow spiral in from far at different heights
-- and small masses drift in, all swallowed by a core that grows; the core compresses (smaller, denser, its rim
-- briefly lit), bursts on ones (lobes and tendrils thrown out, the stain flung wide), then breaks into pieces
-- that drift and fade while the stain retracts and the flecks fall back in.
Presets.C = {
	kind = "Vortex",
	label = "C - shadow vortex",
	demoRange = 16,
	height = 2.3, -- the core over the ground
	open = 0.35,
	gather = 1.5,
	compress = 0.45,
	burst = 0.1,
	fade = 0.9,
	pool = { radius = 3.4, span = 16, swirl = 0.9, spin = 0.5 },
	core = { radius = 1.25, span = 9, compress = 0.6, spread = 2.4 },
	streams = { count = 6, runs = 2, radius = { 6.5, 0.45 }, turns = 0.85, heights = { 0.3, 3.8 }, width = 0.4, segments = 11, length = 0.45, travel = 0.75, samples = 16, wave = { amp = 0.3, waves = 2, speed = 1.3, lift = 0.5 } },
	satellites = { radius = 0.55, span = 4, from = { 5.5, 7.5 }, heights = { 0.8, 3.5 }, travel = 0.82 },
	burstTendrils = { count = 6, length = { 2.8, 4.4 }, width = 0.36, segments = 7, grow = 0.1, retract = 0.4, droop = 0.8, wave = { amp = 0.3, waves = 1.2, speed = 1.8, lift = 0.5 } },
	converge = { radius = 6, flecks = 26, lines = 16, time = 0.7 },
	burstFlecks = 14,
	residue = { radius = 2.6, flecks = 10, time = 0.8 },
}

return Presets
