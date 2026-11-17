-- Earth kit presets (study V1): every ARTISTIC number of the Earth demonstrators, and nothing else.
-- Art: docs/art-production/earth/STUDY_V1.md; style: docs/art-production/knowledge/Earth.md. These are
-- NOT skills: no damage, hitbox, range, cooldown or rarity lives here. `speed`, `demoRange` and the
-- distances only move the demonstrator in the VFX Lab; a future skill reads its numbers from Config/Abilities.
--
-- Change at run time (Studio, VFX Lab) with Earth.tune(name, changes); the table below is the default and
-- is never edited by code. Units: studs, seconds, degrees. Sizes = largest dimension of a rock.
local Presets = {}

Presets.Common = {
	-- Colours. Rocks and dust take part of the colour of the ground they come out of (map), so the same
	-- rock reads as sand, stone or soil; these are used where the ground gives none.
	rock = Color3.fromRGB(150, 134, 114),
	dust = Color3.fromRGB(206, 190, 164),
	chips = Color3.fromRGB(112, 98, 84),
	groundShare = 0.55, -- share of the ground's colour in the rock (0 = always `rock`)
	dustGroundShare = 0.4,
	gravity = 80, -- stylised and heavy (studs/s^2): things fall fast and stop dead
	bounce = 0.28, -- vertical speed kept by a fragment's one bounce
	friction = 0.5, -- horizontal speed kept by the bounce
	restSeconds = 0.35, -- a fragment lies still this long, then sinks into the ground
	sinkSeconds = 0.4,
	outline = { color = Color3.fromRGB(34, 24, 18), transparency = 0.3 }, -- Highlight around the near plays
	-- Device tiers (Vfx/Quality): ceilings applied over the detail level the driver computes.
	quality = {
		Low = { detail = 1, shadows = false, outline = false },
		Medium = { detail = 2, shadows = true, outline = false },
		High = { detail = 3, shadows = true, outline = true },
	},
	-- Detail levels (driver: the lowest of size on screen, priority and tier). Shares of the counts of each
	-- preset; `extras` = slabs, crumbling tops and the small dust of every rock. Detail 3 is everything.
	detail = {
		[3] = { fragments = 1, chips = 1, dust = 1, extras = true },
		[2] = { fragments = 0.65, chips = 0.6, dust = 0.75, extras = true },
		[1] = { fragments = 0.4, chips = 0.35, dust = 0.5, extras = false },
		[0] = { fragments = 0.2, chips = 0, dust = 0.34, extras = false },
	},
	-- Particle looks (EarthDust 4x4 OneShot over the lifetime, EarthChips 2x2 Random).
	dustLife = { 0.85, 1.1 },
	dustDrag = 4,
	dustRise = 1.5, -- upward drift of dust (studs/s^2)
	chipLife = { 0.55, 0.9 },
	chipSize = { 0.22, 0.55 },
}

-- Crowd and cost (same technique as the Lightning study, docs/art-production/lightning/PERFORMANCE.md 9).
Presets.Budget = {
	lodPixels = { [3] = 48, [2] = 20, [1] = 8 }, -- main rock size on screen (px) for detail 3 / 2 / 1
	viewportFallback = 1080,
	crowd = { [3] = 3, [2] = 8, [1] = 16 }, -- priority rank (own play first, then nearest) per detail
	outlinesMax = 4, -- Highlights at once (the engine allows 31 for everything)
	rankEvery = 6, -- heartbeats between two rankings
	keep = 3, -- plays never deferred by the update budget
	updateBudgetMs = 2, -- Lua per heartbeat past which the other plays move one heartbeat later
	reserveMax = 120, -- idle rocks kept per mesh between plays (unparented)
	heartbeatSamples = 6000,
}

-- A: a concentrated rock thrown fast. The rock is torn out of the ground in front of the hand, rises with
-- an overshoot, is pulled back (anticipation), starts slow and reaches full speed (weight), then breaks on
-- what it meets into fragments of very different sizes thrown back and up, with chips, dust and a crack.
Presets.A = {
	kind = "Projectile",
	label = "A - concentrated rock projectile, fast",
	rock = "RockChunk1",
	size = 1.9,
	formation = 0.26, -- seconds from the ground to the hand
	overshoot = 0.35, -- studs above the hand at the top of the rise
	tilt = 30, -- the rock turns this much while it comes out
	exitCrack = 1.2,
	exitChips = 4,
	pullBack = { seconds = 0.07, distance = 0.45 },
	accel = 0.07, -- seconds to full speed
	speed = 115, -- demonstrator only
	demoRange = 70, -- demonstrator only: where it lands when there is no target
	spin = 0.9, -- turns per second in flight
	trailEvery = 0.045, -- seconds between the small dust puffs left in flight (detail 2+)
	trailSize = 1.3,
	launchDust = 2,
	impact = {
		fragments = 9,
		sizes = { 0.55, 0.44, 0.36, 0.3, 0.26, 0.22, 0.2, 0.17, 0.15 }, -- shares of `size`
		cone = 38, -- degrees around the thrown direction
		normalShare = 0.45, -- the thrown direction: reflection mixed with the surface normal
		speed = { 14, 30 },
		lift = { 3, 9 },
		chips = 18,
		dust = 3,
		dustSize = 3.2,
		crack = 1.9,
		crackHold = 1.2,
	},
}

-- B: rocks rise out of the ground in a cluster (staggered, with overshoot and settle), hang for a moment,
-- shake, and come down hard: a ground impact with a wide crack, a ring of dust, chips; the small rocks break
-- apart, the big one stays embedded and sinks with the rest.
Presets.B = {
	kind = "Elevation",
	label = "B - rocks rise, then a ground impact",
	demoRange = 22,
	warn = { seconds = 0.24, crack = 2.2, chips = 3, tremble = 3 },
	-- { mesh, size, distance from the centre, height of its centre above the ground at the peak }
	rocks = {
		{ "RockChunk1", 3.2, 0.0, 2.9 },
		{ "RockChunk2", 2.4, 1.7, 2.0 },
		{ "RockChunk3", 1.9, 1.9, 1.5 },
		{ "RockChunk2", 1.4, 2.4, 1.1 },
		{ "RockChunk3", 1.1, 2.6, 0.8 },
	},
	rocksAt = { [3] = 5, [2] = 4, [1] = 3, [0] = 2 },
	slabs = { count = 2, size = 2.6, radius = 2.7, tilt = 28 },
	stagger = 0.05,
	rise = 0.2,
	overshoot = 0.3,
	settle = 0.12,
	tilt = 25,
	hold = 0.22,
	shake = { seconds = 0.14, degrees = 2.5, rate = 28 },
	fall = 0.13,
	impact = {
		crack = 4.6,
		dust = 7,
		dustSize = 4.2,
		dustRadius = 2.6,
		chips = 22,
		fragmentsPerRock = 2,
		fragmentScale = 0.42,
		speed = { 10, 22 },
		lift = { 8, 16 },
		embed = 0.4, -- share of a rock's size that ends below the ground
	},
	rest = 0.5,
	sink = 0.45,
}

-- C: the strongest. A crack runs from the caster to the target; spikes erupt one after another along it,
-- growing, leaning forward and out; at the end a ring of pillars and spikes bursts up with a column of
-- fragments, a ring of dust and chips. Then the tops crumble and everything sinks back.
Presets.C = {
	kind = "Eruption",
	label = "C - powerful, wide ground eruption",
	demoRange = 30,
	startAhead = 2.5,
	runSpeed = 55, -- studs/s of the running crack
	line = {
		names = { "RockSpike1", "RockSpike2" },
		spacing = 3.0,
		height = { 2.4, 5.0 }, -- first and last spike
		side = { 0.4, 1.0 },
		lean = { 12, 20 }, -- forward
		outward = { 8, 15 },
		lead = 0.05, -- crack before the spike
		rise = 0.12,
		overshoot = 0.08, -- share of the height
		settle = 0.1,
		crack = 1.4,
		dust = 1,
		dustSize = 3.0,
		chips = 6,
		hold = 0.85,
	},
	finale = {
		count = 5,
		countAt = { [3] = 5, [2] = 4, [1] = 3, [0] = 2 },
		names = { "RockPillar", "RockSpike1", "RockSpike2" },
		height = { 6, 8.5 },
		radius = 2.8,
		lean = { 18, 28 }, -- outward
		warn = 0.14,
		stagger = 0.03,
		rise = 0.16,
		overshoot = 0.06,
		settle = 0.12,
		crack = 5.0,
		dust = 7,
		dustSize = 4.6,
		dustRadius = 3.2,
		chips = 26,
		fragments = 10,
		fragmentSizes = { 0.9, 1.6 },
		speed = { 6, 14 },
		lift = { 20, 32 },
		hold = 0.6,
	},
	crumble = { fragments = 2, sizeShare = 0.28 },
	sink = 0.5,
}

Presets.order = { "A", "B", "C" }

return Presets
