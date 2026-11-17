-- Light kit numbers (experimental, Light study V1; docs/art-production/light/STUDY_V1.md). The kit's logic reads
-- only these; nothing here is gameplay (no damage, heal, buff, range or cooldown). Times in seconds, sizes in
-- studs, angles in degrees. Light is exact geometry: a point, four-point stars, thin tapered rays, thin rings;
-- it opens in 1-2 drawings, holds, and closes by THINNING (knowledge/Light.md). 24 drawings per second.
local Presets = {}

Presets.order = { "A", "B", "C" }

Presets.Common = {
	-- The textures carry their tones (white core, pale yellow, gold, amber contour): every Color stays white.
	-- LightEmission stays low: at 0.4 the amber contour washed out over the light floor (preview, by day); the
	-- self-lit textures (LightInfluence 0) already read at night.
	lightEmission = 0.2,
	textureLength = 8, -- studs per repeat of LightRay along a ray (it is uniform along its length)
	fps = 24, -- drawings per second of every ray (stepped, never smooth)
	reserve = 300, -- idle Beams and Attachments kept by the shared ribbon reserve (WindRibbon)
	quality = {
		Low = { rays = 0.5, particles = 0.4, segments = 0.6, secondary = false, lights = false },
		Medium = { rays = 0.75, particles = 0.7, segments = 0.8, secondary = true, lights = true },
		High = { rays = 1, particles = 1, segments = 1, secondary = true, lights = true },
	},
	-- A play starts as Low when farther than `far` from the camera, or when the ribbon Beams alive (all kits
	-- sharing WindRibbon) are over `budget`.
	lod = { far = 140, budget = 900 },
	-- PointLights: the residual light on the scene. One per play at most, `maxAlive` for all Light plays.
	light = { color = Color3.fromRGB(255, 214, 140), perPlay = 1, maxAlive = 4 },
	mote = { life = { 0.5, 0.9 }, size = { 0.18, 0.42 } }, -- IceGlint sparkles, tinted pale yellow
	pale = Color3.fromRGB(255, 238, 170),
}

-- A: a point of light. The light gathers on the hand (short rays close on it, a ring closes to a point), it
-- leaves fast as a bright point with a sharp tapered trail and two thinner ones winding round it, and it
-- hits exactly: a held star, a ring flat on the surface, short rays thrown off it, a few sparkles.
Presets.A = {
	kind = "Projectile",
	label = "A - light projectile",
	speed = 140, -- demonstrator only
	demoRange = 60,
	charge = { seconds = 0.28, rays = 5, radius = 2.2, width = 0.12, ring = { 2.6, 0.5 }, star = 1.6 },
	head = { star = 1.5, every = 1 / 12, life = 0.16 },
	trail = { length = 6, width = 0.5, segments = 6, echoes = 2, echoWidth = 0.16, echoRadius = 0.45, turns = 1.4 },
	impact = { star = 5.5, starLife = 0.4, ring = 6, ringLife = 0.4, rays = 6, rayLength = { 2.2, 4 }, rayWidth = 0.16, raySeconds = 0.25, motes = 8, flash = 3, flashFade = 0.35 },
}

-- B: a beam with an inside. Rays converge on the hand while a ring closes; the beam opens in 2 drawings and
-- holds: a structured body (core nodes that travel, filaments, wrapped highlights), two refraction arcs
-- winding round it, rings travelling along it as pulses. On the surface it hits, the light is thrown back
-- in one direction. It closes by thinning and ends as a line of sparkles.
Presets.B = {
	kind = "Beam",
	label = "B - light beam",
	demoRange = 40,
	prepare = { seconds = 0.45, rays = 8, radius = 3, width = 0.14, ring = { 3.5, 1 }, star = 2.4 },
	beam = { width = { 1.3, 0.9 }, open = 0.08, hold = 1.2, close = 0.18, flow = 18, textureLength = 6 },
	arcs = { count = 2, radius = 0.9, width = 0.12, turns = 1.2, span = 9, segments = 12, speed = 24 }, -- short helices travelling along
	pulses = { every = 0.18, speed = 40, size = 2.2, life = 0.45 },
	impact = { star = 4, every = 0.2, rays = 5, rayLength = { 2.5, 5 }, cone = 35, rayWidth = 0.18, ring = 4, ringEvery = 0.3, motes = 3, flash = 2.2 },
	ending = { motes = 14, life = 0.5 },
}

-- C: light gathering hard, then spreading. Rays and sparkles converge on a point above the ground while a
-- ring closes; a short flash; long and short divergent rays shoot out; two waves spread on the ground; the
-- light leaves in layers: the rays thin out, the waves break into arcs, sparkles rise, the light fades.
Presets.C = {
	kind = "Expansion",
	label = "C - light expansion",
	demoRange = 22,
	height = 2.5,
	gather = { seconds = 0.6, rays = 10, radius = 6, width = 0.14, ring = { 5, 0.8 }, motes = 18, star = 3 },
	flash = { star = 9, life = 0.45, light = 4, range = 24, fade = 1.4 },
	rays = { count = 12, long = { 9, 13 }, short = { 4, 6 }, width = { 0.42, 0.24 }, open = 0.08, hold = 0.1, thin = 0.3, slide = 0.5 },
	waves = { { at = 0.02, size = 24, life = 0.7 }, { at = 0.2, size = 15, life = 0.6, secondary = true } },
	motes = { burst = 24, rising = 10, spread = 80, speed = { 8, 16 }, riseFor = 0.8 },
	residual = { star = 2, life = 0.5, at = 0.4 },
}

return Presets
