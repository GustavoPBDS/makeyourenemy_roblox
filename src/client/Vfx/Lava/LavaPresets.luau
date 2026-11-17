-- Lava kit presets (study V1): every ARTISTIC number of the Lava demonstrators, and nothing else.
-- Art: docs/art-production/lava/STUDY_V1.md; style: docs/art-production/knowledge/Lava.md. Lava is a visual
-- branch of Earth (same meshes, motions, pool and driver), not an element. NOT skills: no damage, hitbox,
-- range, cooldown or rarity. `speed`, `demoRange` and the distances only move the demonstrator in the lab.
-- Change at run time with Lava.tune(name, changes) (KitTuning); this table is never edited by code.
-- Units: studs, seconds, degrees. Sizes = largest dimension of a rock.
local Presets = {}

Presets.Common = {
	-- Heat: the rock's Color shows through the transparent fissures of LavaRock (the crust is opaque). A
	-- body cools hot -> warm -> cooling -> cold; Color steps at `heatRate` per second (8 = "on 3s").
	heat = {
		hot = Color3.fromRGB(255, 178, 62),
		warm = Color3.fromRGB(240, 96, 32),
		cooling = Color3.fromRGB(150, 42, 24),
		cold = Color3.fromRGB(70, 44, 36),
	},
	heatRate = 8,
	rockMaterial = Enum.Material.SmoothPlastic, -- Lava.tune(..., { look = { rockMaterial = Enum.Material.Neon } }) to compare
	-- Smoke is dark ash high up and pale warm steam low near the lava [FOLHA EL-10]; embers are few.
	ash = Color3.fromRGB(62, 54, 52),
	steam = Color3.fromRGB(226, 196, 172),
	ember = Color3.fromRGB(255, 150, 50),
	emberEmission = 0.3, -- Fire V2: additive only on embers and a short flash, never on the masses
	emberRise = 3, -- upward drift (studs/s^2): embers float, magma drops fall
	debris = Color3.fromRGB(54, 40, 36), -- dark crust chips
	-- Lights: one orange PointLight on what is hottest, only from detail 2, at most `lightsMax` per play.
	light = { color = Color3.fromRGB(255, 120, 40), lightsMax = 2, minDetail = 2 },
	-- Flat layers (LavaPool, LavaCrack) and splashes: self-lit (LightInfluence 0), colours baked.
	splashLife = { 0.55, 0.75 },
	splashGravity = 70,
	poolFade = 0.12, -- last share of a pool's life spent fading out (it has already cooled to crust)
	crackFade = 0.25,
}

-- A: a magma rock. Torn out of glowing ground, held while it drips, pulled back, thrown heavier and
-- slower than Earth, trailing ash and embers; on impact it splashes thick magma along the surface, breaks
-- into hot fragments, and leaves a pool stuck to what it hit (wall or floor) that cools to crust.
Presets.A = {
	kind = "Projectile",
	label = "A - magma projectile",
	rock = "RockChunk1",
	size = 2,
	formation = 0.32,
	overshoot = 0.3,
	tilt = 24,
	exitCrack = 1.6,
	pullBack = { seconds = 0.09, distance = 0.5 },
	accel = 0.1,
	speed = 85, -- demonstrator only
	demoRange = 60, -- demonstrator only
	spin = 0.45,
	trailEvery = 0.05, -- ash puff + ember (detail 2+), a falling drop every third
	trailAsh = 1.4,
	impact = {
		normalShare = 0.45,
		fragments = 7,
		sizes = { 0.55, 0.42, 0.36, 0.3, 0.26, 0.22, 0.18 }, -- shares of `size`
		cone = 70,
		speed = { 8, 18 },
		lift = { 6, 14 },
		splashes = 5,
		splashSize = { 2.4, 3.4 },
		splashSpeed = { 10, 18 },
		pool = 4.2, -- diameter of the pool stuck to the surface
		poolGrow = 0.3,
		poolLife = 4.5,
		crack = 2.2,
		embers = 10,
		ash = 3,
		ashSize = 3,
		cooling = 2.6, -- fragments: warm -> cold
		flash = 3, -- light brightness at impact, then fades with the pool
	},
}

-- B: a viscous current. Its front advances in surges along the ground; a lobe of lava is laid every
-- `spacing` studs and cools by itself (LavaPool), so the tail is crust while the front is yellow. A crust
-- rock rolls half-sunk at the front; crust plates form on the flow, ride it, then break and show the glow.
Presets.B = {
	kind = "Flow",
	label = "B - lava flow",
	demoRange = 26,
	start = 2.5, -- studs in front of the caster
	speed = 9, -- mean speed of the front (studs/s): slow and heavy
	surge = { share = 0.6, period = 0.9 }, -- speed varies +-60% every 0.9 s
	spacing = 1.5,
	width = 2.6, -- lobe diameter
	widthJitter = 0.18,
	grow = 0.35,
	poolLife = 4.2,
	frontRock = { name = "RockChunk2", size = 1.5, sink = 0.45, roll = 0.35 }, -- roll: turns per second
	plates = { every = 4, size = { 1.2, 1.7 }, form = 0.3, ride = 1.1, drift = 1.2, pieces = 3 },
	embersEvery = 0.25,
	ashEvery = 0.4,
	steamEvery = 0.6,
	frontSplashEvery = 0.5,
	splashSize = { 1.4, 2 },
	cooling = 1.8,
}

-- C: a volcanic vent. Glowing cracks spread over the ground, the crust rises and tilts outward, magma is
-- thrown up in heavy clumps (three pulses), hot fragments and embers fly, ash rises, steam rolls; pools
-- are left where it falls and cool to crust; the crust rocks cool and sink.
Presets.C = {
	kind = "Eruption",
	label = "C - volcanic eruption",
	demoRange = 22,
	crack = { radius = 5, grow = 0.6, small = 4, smallRadius = { 1.6, 2.4 }, smallAt = { 0.1, 0.45 }, life = 4.2 },
	tremble = { count = 4, debris = 5, ash = 1 },
	vent = {
		at = 0.6,
		rocks = { { "RockChunk1", 2.8 }, { "RockSpike1", 3.6 }, { "RockChunk2", 2.2 }, { "RockSpike2", 3.2 }, { "RockChunk3", 2 } },
		radius = 2.6,
		lean = 32, -- degrees outward
		rise = 0.3,
		cooling = 3,
		sinkAt = 4.4,
	},
	pulses = { 0.75, 1.05, 1.4 },
	pulse = {
		splashes = 6,
		splashSize = { 3.2, 4.6 },
		speed = { 26, 40 },
		cone = 14,
		fragments = 4,
		fragmentSize = { 0.35, 0.8 },
		fragmentSpeed = { 4, 9 },
		fragmentLift = { 22, 34 },
		embers = 12,
		ash = 2,
		ashSize = 4.5,
		decay = 0.75, -- each pulse is this share of the previous one
	},
	pools = { count = 4, radius = { 2.2, 5 }, size = { 1.8, 3 }, at = { 1, 1.7 }, centre = 3.4, grow = 0.4, life = 4.8 },
	flash = 4,
	steam = 5,
	cooling = 2.4,
}

Presets.order = { "A", "B", "C" }

return Presets
