-- Ice kit numbers (experimental, Ice library V1; docs/art-production/ice/STUDY_V1.md). The kit's logic reads
-- only these; nothing here is gameplay (no damage, range, cooldown or freeze state: those belong to a skill the
-- owner has not defined). Times in seconds, sizes in studs, angles in degrees.
local Presets = {}

Presets.order = { "A", "B", "C" }

Presets.Common = {
	-- Flat anime tones: every face of a crystal takes one, chosen by how it faces a fixed drawn light (not the
	-- sun), so the light / dark split reads the same at noon and at night. `facet` = the narrow bright face.
	palette = {
		facet = Color3.fromRGB(238, 251, 255),
		light = Color3.fromRGB(165, 221, 247),
		mid = Color3.fromRGB(92, 166, 222),
		shadow = Color3.fromRGB(44, 102, 170),
		deep = Color3.fromRGB(22, 54, 108),
	},
	-- Transparency per tone: opaque, dark core and edges; the light faces let a little through (controlled).
	opacity = { facet = 0, light = 0.22, mid = 0.12, shadow = 0.05, deep = 0 },
	lightDir = Vector3.new(-0.45, 0.85, 0.35),
	material = "SmoothPlastic", -- "Glass" can be tried with Ice.tune (costs more, and is opaque on Low)
	thickness = 0.04, -- of each triangle plate
	growSteps = 5, -- growth in held drawings, not a smooth tween (anime on twos; KA-05 / ES-12)
	gravity = 70,
	-- Cracks drawn on the two widest faces of each crystal before it breaks (Decals), 2 drawings.
	crack = { first = "IceCrack1", second = "IceCrack2", transparency = 0.1 },
	-- Breaking: the crystal's own triangle plates fly apart (no new instance), plus small shard particles.
	shatter = { speed = { 6, 15 }, up = { 3, 9 }, spin = { 5, 13 }, fadeFrom = 0.35 },
	quality = {
		Low = { needles = 0.5, decals = false, flying = false, particles = 0.4, glints = false, light = false },
		Medium = { needles = 0.75, decals = true, flying = true, particles = 0.7, glints = true, light = false },
		High = { needles = 1, decals = true, flying = true, particles = 1, glints = true, light = true },
	},
	-- Dynamic detail: a play starts as Low when it is farther than `far` from the camera, or when the crystal
	-- plates alive (all plays) are over `budget` (the next plays draw less instead of piling up).
	lod = { far = 110, budget = 1400 },
	reserve = 1600, -- idle plates kept for the next plays (unparented); emptied when the last play ends
	flash = { brightness = 2.2, range = 14, seconds = 0.12, color = Color3.fromRGB(200, 240, 255) },
}

-- A: a concentrated lance. Forms point first at the hand (ES-05: a point of light, then the shaft along a
-- line), flies rolling slowly so its faces flash light / dark, sticks into what it meets, a small crown of
-- spikes bursts around it, then it cracks and breaks.
Presets.A = {
	kind = "Lance",
	label = "A - concentrated lance",
	formation = 0.42,
	speed = 95,
	demoRange = 42,
	length = 6.5,
	tail = 0.3, -- share of the length behind the widest point
	radius = 0.58,
	roll = 0.35, -- turns per second in flight
	embed = 0.28, -- share of the length that goes into the surface
	hold = 0.5,
	crackGap = 0.1, -- between the two crack drawings
	shatterTime = 0.75,
	crown = { count = 5, height = { 1.6, 3.2 }, radius = { 0.36, 0.62 }, lean = { 25, 55 }, ring = 0.7, grow = 0.22, stagger = 0.03 },
	frost = 6, -- frost patch diameter at the contact
	mist = { hand = 3, flight = 10, impact = 6 },
	shards = 14,
	streak = { width = 0.9, life = 0.16 },
}

-- B: offensive crystals rising toward the target. A line of small spikes runs along the floor from the caster
-- (KA-05: they shoot up from below, each a beat after the previous) and ends in a big fan of crystals under the
-- target (ES-12: a fan of blades, the tallest off-centre, the outer ones leaning out).
Presets.B = {
	kind = "Rise",
	label = "B - crystals rising toward the target",
	formation = 0.2,
	demoRange = 24,
	run = 0.42, -- seconds for the line to reach the target
	path = { spacing = 2.4, start = 3, height = { 0.9, 2.8 }, radius = { 0.32, 0.56 }, side = 0.9, lean = { 10, 26 }, frostEvery = 2, frost = 2.4 },
	cluster = { count = 7, height = { 3.2, 7.8 }, radius = { 0.8, 1.5 }, spread = 3.0, lean = { 6, 34 } },
	grow = 0.34,
	stagger = 0.045,
	hold = 0.9,
	crackGap = 0.12,
	shatterTime = 0.85,
	ripple = 0.18, -- the line breaks from the caster to the target
	frost = 9,
	mist = { path = 2, cluster = 12 },
	shards = 26,
	glints = 3, -- only the tallest tips flash, once
}

-- C: an area freezes. The frost spreads from the centre in steps, spikes erupt in rings behind its front
-- (leaning out, the tallest near the centre), the ground cracks, and everything breaks in a wave outward.
Presets.C = {
	kind = "Field",
	label = "C - area freezing, spikes and fragmentation",
	demoRange = 22,
	radius = 11,
	spread = 0.6, -- seconds for the frost front to reach the edge
	rings = {
		{ at = 0.12, count = 3, height = { 4.2, 6.8 }, radius = { 0.9, 1.4 } },
		{ at = 0.5, count = 6, height = { 2.4, 4.2 }, radius = { 0.6, 0.95 } },
		{ at = 0.86, count = 9, height = { 0.9, 2.4 }, radius = { 0.36, 0.6 } },
	},
	lean = { 8, 38 },
	grow = 0.3,
	hold = 1.0,
	crackGap = 0.14,
	shatterTime = 0.8,
	ripple = 0.35, -- the break runs from the centre to the edge in this time
	frost = 1.0, -- frost patch diameter = 2 x radius x this
	mist = 18,
	shards = 40,
	glints = 4,
}

return Presets
