-- Wind kit numbers (experimental, Wind library V1; docs/art-production/wind/STUDY_V1.md). The kit's logic reads
-- only these; nothing here is gameplay (no damage, knockback, range or cooldown). Times in seconds, sizes in
-- studs, angles in degrees. Wind is line and empty space: thin bright edges, pale bodies, torn insides, no mass.
local Presets = {}

Presets.order = { "A", "B", "C" }

Presets.Common = {
	-- Colours over the white textures: the edge almost white, the body a very light cold green, grey for the
	-- broad bands and the dust. Never saturated green, never neon (LightEmission stays low).
	colors = {
		edge = Color3.fromRGB(250, 253, 255),
		body = Color3.fromRGB(214, 240, 226),
		band = Color3.fromRGB(226, 232, 236),
		dust = Color3.fromRGB(196, 198, 194),
		debris = Color3.fromRGB(150, 146, 136),
	},
	lightEmission = 0.15,
	textureLength = 6, -- studs of strands per texture repeat (ribbons tile along their length)
	gravity = 30,
	quality = {
		Low = { segments = 0.6, ribbons = 0.6, particles = 0.4, secondary = false, trails = false },
		Medium = { segments = 0.8, ribbons = 0.8, particles = 0.7, secondary = true, trails = true },
		High = { segments = 1, ribbons = 1, particles = 1, secondary = true, trails = true },
	},
	-- A play starts as Low when farther than `far` from the camera, or when the wind Beams alive (all plays) are
	-- over `budget`.
	lod = { far = 120, budget = 900 },
	reserve = 600, -- idle Beams and Attachments kept for the next plays (unparented); emptied with the last play
	-- The pressure of a contact: partial arcs opening (never a closed ring), concentration lines, thin dust.
	pressure = {
		arcs = { { radius = { 1.2, 4.6 }, sweep = 130, width = 0.45, tilt = 12 }, { radius = { 0.8, 3.4 }, sweep = 85, width = 0.3, tilt = -28 } },
		open = 0.26,
		steps = 4,
		lines = 14,
		dust = 8,
		debris = 6,
	},
}

-- A: a wind blade. Appears at 70 % and opens in 2 drawings, travels fast as a thin crescent (bright outer edge,
-- pale torn body, sharp tips), two thinner echoes behind, tip streaks; at the contact it splits into streaks,
-- pressure arcs open, and it thins out from the tips.
Presets.A = {
	kind = "Blade",
	label = "A - wind blade",
	speed = 85,
	demoRange = 40,
	radius = 3.2, -- half-span
	depth = 0.45, -- how far the arc bulges forward, share of the radius
	sweep = 150,
	tilt = 18, -- the blade plane rolled around the direction (a diagonal cut reads better than a flat one)
	bow = 0.22, -- the tips bent out of the plane (share of the radius): from behind the blade is a curve
	segments = 8,
	edge = 0.24, -- max width of the bright edge
	body = 0.95, -- max width of the torn body
	bodyBehind = 0.35, -- the body sits this far behind the edge
	open = { from = 0.7, steps = 2, time = 0.08 },
	echoes = { count = 2, behind = 0.9, scale = 0.72, width = 0.12, lag = 0.04 },
	tipTrail = { life = 0.16, width = 0.12 },
	split = 3,
	fade = { time = 0.22, steps = 5 },
	pressureScale = 1,
}

-- B: a wind current. A concentrated flow: a broad grey band and three curved strands winding around it at
-- different radii and speeds, streaks and specks dragged backward; at the contact, a stronger pressure.
Presets.B = {
	kind = "Current",
	label = "B - wind current",
	speed = 55,
	demoRange = 30,
	formation = 0.16,
	life = 0.34, -- seconds of trail (length = speed x life)
	band = { half = 0.75, transparency = 0.72 }, -- faces the camera; never a solid tube
	strands = {
		{ radius = 0.95, turns = 2.2, width = 0.32, phase = 0 },
		{ radius = 1.35, turns = -1.6, width = 0.22, phase = 2.1 },
		{ radius = 0.6, turns = 3.0, width = 0.16, phase = 4.0 },
	},
	streaks = 18, -- per second, dragged off the head
	specks = 6,
	unwind = 0.25, -- after the contact the strands spread and stop
	pressureScale = 1.35,
}

-- C: a vortex. Strands and broad bands wound at different heights and radii, turning at different speeds,
-- widening upward, never closed into rings; dust spun at the base, debris rising; it grows from the ground,
-- holds, then dissipates by stretching (wider, taller, thinner, fainter).
Presets.C = {
	kind = "Vortex",
	label = "C - vortex",
	demoRange = 18,
	height = 9,
	formation = 0.45,
	hold = 2.0,
	dissipate = 0.8,
	segments = 10,
	ribbons = {
		{ from = 0.0, to = 0.35, radius = { 1.4, 2.2 }, sweep = 260, speed = 5.5, width = 0.5, texture = "strands", alpha = 0.15 },
		{ from = 0.15, to = 0.6, radius = { 1.8, 2.9 }, sweep = 220, speed = 4.2, width = 0.85, texture = "band", alpha = 0.55 },
		{ from = 0.35, to = 0.8, radius = { 2.4, 3.6 }, sweep = 240, speed = 3.4, width = 0.4, texture = "strands", alpha = 0.2 },
		{ from = 0.55, to = 1.0, radius = { 3.0, 4.6 }, sweep = 200, speed = 2.6, width = 1.0, texture = "band", alpha = 0.6 },
		{ from = 0.7, to = 1.0, radius = { 3.6, 5.0 }, sweep = 150, speed = 2.1, width = 0.3, texture = "strands", alpha = 0.25 },
	},
	wobble = 0.35, -- studs of radius breathing
	stretch = { radius = 1.6, height = 1.3 },
	dust = { rate = 22, radius = 2.2 },
	debris = { rate = 6 },
}

return Presets
