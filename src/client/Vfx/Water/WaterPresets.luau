-- Water kit presets: every ARTISTIC number of the Water demonstrators, and nothing else.
-- Art source: docs/art-production/water/ITERATION_2.md (variants A/B/C, H1/H2, owner's choice:
-- B = main offensive configuration, H2 = main healing configuration) and the asset contract
-- docs/art-production/water/V1_ASSET_CONTRACT.md. These are NOT skills: no damage, healing,
-- range, cooldown or rarity lives here. `speed` and `demoRange` only move the demonstrator in the
-- VFX Lab; a future official skill reads its own numbers from Config/Abilities.
--
-- Change at run time (Studio, VFX Lab) with Water.tune(name, changes); the table below is the
-- default and is never edited by code. Units: studs, seconds, 0..1 for transparencies.
local WHITE = Color3.new(1, 1, 1)
local HEAL_DROP = Color3.fromRGB(150, 245, 230) -- tints WaterDropRound turquoise for the healing beads

local Presets = {}

-- Shared by every preset.
Presets.Common = {
	fps = 12, -- drawings per second of the swapped strips (WaterFlow1..4, HealFlow1..4)
	gravity = 45, -- stylised fall of drops and torn pieces (studs/s^2)
	-- Night lift: textures are unlit (LightInfluence 0, their own colours day and night); at night
	-- the strips and particles get a little more Brightness so the dark water keeps its edge.
	night = { from = 18, to = 6, brightness = 1.3 },
	-- Quality tiers (Vfx/Quality): what each tier draws. Particle counts also follow
	-- GameConfig.Vfx.Quality through the kit (Particles.emitter / burst).
	quality = {
		Low = { film = false, foam = false, lip = true, sheetsShare = 0.5, runs = 1, glintLight = false },
		Medium = { film = true, foam = true, lip = true, sheetsShare = 0.75, runs = 2, glintLight = true },
		High = { film = true, foam = true, lip = true, sheetsShare = 1, runs = 3, glintLight = true },
	},
}

-- Offensive currents. Same technique; only these numbers change.
local function stream(label: string, values: { [string]: any }): { [string]: any }
	local preset = {
		kind = "Stream",
		label = label,
		width = 2.3, -- head width of the body Trail
		lag = 0.32, -- Trail Lifetime: body length = speed x lag
		speed = 34, -- demonstrator only
		demoRange = 60, -- demonstrator only: where the water ends when it hits nothing
		formation = 0.45, -- seconds the water winds up in the hand before it leaves
		arc = 2.4, -- how far the path rises above the straight line
		curve = 0.35, -- sideways bend of the path (share of `arc`)
		sway = 0.22, -- lateral wave of the head (share of `width`); the Trail carries it down the body
		heave = 0.12, -- vertical wave of the head (share of `width`)
		breathe = 0.16, -- head swell: compress (wider) / stretch (narrower)
		breatheRate = 2.3, -- swells per second
		color = WHITE, -- Trail/Beam Color (the colours are in the textures)
		transparency = 0.05,
		taper = 0.7, -- WidthScale at the tail (the drawing tapers too)
		film = { width = 0.42, radius = 0.3, transparency = 0.45, turnsPerSecond = 3.2, lag = 0.9 }, -- reflection layer (share of width / lag)
		lip = { length = 0.6, height = 0.45, width = 0.26 }, -- crest on the head (share of width): half an arc, never a ring
		foam = { size = 0.42, rate = 14 },
		-- Front of the mass. Studio 2026-11-17: without it the head read hollow from the front (the body Trail
		-- collapses seen end-on); with one big camera-facing drop it read as a jellyfish / a blue ball with a tail.
		-- mode: "off" | "reduced" (nose ribbons only) | "intermediate" (nose ribbons + a small cluster of 2 drops).
		-- intermediate = default, approved by the owner in the Studio (2026-11-17); the others stay for reuse.
		-- nose: short WaterCurl ribbons from a tip just ahead of the head back into the body, turning slowly
		--   (share of width): length = how far behind the tip they join the body, ahead = tip in front of the
		--   head, rim = radius where they join (share of half the width), width0/width1 = at the tip / at the
		--   body, flat = height of the rim against its width (1 round, < 1 a flatter front), spin = turns/s.
		-- cluster: visible diameters of the 2 drops (share of width; the old single drop was 0.95).
		head = {
			mode = "intermediate",
			nose = { ribbons = 3, length = 0.6, ahead = 0.15, rim = 0.85, width0 = 0.12, width1 = 0.5, flat = 1, spin = 0.6, speed = 1.6 },
			cluster = { sizes = { 0.45, 0.32 }, life = { 0.14, 0.22 }, rate = 18 },
		},
		crest = false, -- wave crest standing on the current (C)
		crestHeight = 0.55,
		drops = { shed = 10, size = { 0.18, 0.32 } }, -- fragmentation in flight
		impact = {
			scale = 1, -- size of everything the impact throws
			sheets = 6, -- sheets thrown along the surface (fragmentation)
			sheetLength = { 1.2, 3.6 }, -- along the flow / against it
			sheetWidth = { 0.6, 1.3 },
			sheetLife = { 0.3, 0.42 },
			peel = 0.22, -- how much a sheet leaves the surface (share of its length)
			jets = 2.8, -- contact jets size (0 = none)
			jetRotation = 0, -- degrees: Lab check of VelocityParallel (0 if the jets point along the flow)
			runs = 3, -- water running down a wall (the quality tier caps it)
			runWidth = { 0.4, 0.6 }, -- share of width
			runGravity = { 26, 40 },
			floorJets = 3.6,
			puddle = 5.5,
			thrown = 18, -- drops and torn pieces thrown out of the contact
			floorDrops = 10,
		},
	}
	for key, value in values do
		if type(value) == "table" and type(preset[key]) == "table" then
			for inner, item in value do
				preset[key][inner] = item
			end
		else
			preset[key] = value
		end
	end
	return preset
end

-- A/B/C differ in how the water moves and how much of it there is, not only in size:
--   A taut and quick (little sway, fast short breaths, a long pointed nose that spins fast);
--   B heavy and rolling (the reference);
--   C broad and slow (a wave that heaves more than it sways; a blunt, flat front under the crest).
Presets.A = stream("A - fine and concentrated", {
	width = 1.25,
	lag = 0.26,
	sway = 0.12,
	heave = 0.07,
	breathe = 0.1,
	breatheRate = 3.4,
	curve = 0.2,
	head = {
		mode = "intermediate",
		nose = { ribbons = 3, length = 0.95, ahead = 0.3, rim = 0.8, width0 = 0.1, width1 = 0.45, flat = 1, spin = 1.3, speed = 2.4 },
		cluster = { sizes = { 0.42, 0.3 }, life = { 0.12, 0.18 }, rate = 18 },
	},
	film = { width = 0.4, transparency = 0.5 },
	foam = { size = 0.38, rate = 10 },
	drops = { shed = 6, size = { 0.14, 0.24 } },
	impact = { scale = 0.65, sheets = 4, runs = 2, thrown = 12, floorDrops = 6 },
})

Presets.B = stream("B - voluminous (main offensive configuration)", {})

Presets.C = stream("C - wide, wave-like", {
	width = 3.4,
	lag = 0.4,
	arc = 0.8,
	curve = 0.6,
	crest = true,
	sway = 0.1,
	heave = 0.2,
	breathe = 0.12,
	breatheRate = 1.6,
	head = {
		mode = "intermediate",
		nose = { ribbons = 4, length = 0.4, ahead = 0.08, rim = 0.9, width0 = 0.16, width1 = 0.5, flat = 0.55, spin = 0.25, speed = 1.1 },
		cluster = { sizes = { 0.38, 0.3 }, life = { 0.16, 0.24 }, rate = 16 },
	},
	drops = { shed = 13, size = { 0.2, 0.36 } },
	impact = { scale = 1.45, sheets = 8, thrown = 24, floorDrops = 13 },
})

-- Healing: the same water, converging and rising, slower, lighter, more see-through.
local function heal(label: string, values: { [string]: any }): { [string]: any }
	local preset = {
		kind = "Heal",
		label = label,
		ribbons = 2, -- currents that come in along the floor and wrap the body
		width = 1.3,
		widthBreathe = 0.3, -- the width breathes along the motion
		lag = 0.7, -- Trail Lifetime
		transparency = 0.28,
		color = WHITE,
		farRadius = { 3.6, 4.6 }, -- where a current starts on the floor
		radius = { 1.55, 1.85 }, -- around the body (never closer than minRadius)
		minRadius = 1.35,
		height = { 4.6, 5.8 }, -- how high a current climbs
		turnSpeed = { 2.0, 2.8 }, -- radians per second, drifting (no regular helix)
		life = { 1.85, 2.15 }, -- seconds a current lives before it stretches away
		stagger = 0.12, -- seconds between the starts of the currents
		merge = true, -- the first two meet halfway up and part again
		lowWave = false, -- a low wave that wraps the legs (H2)
		puddle = 4.6, -- water gathering at the feet (flipbook size)
		drops = 5, -- beads rising (no glow)
		dropColor = HEAL_DROP,
		glint = false, -- closing reflection over the water and the character (H2)
		glintAt = 2.0, -- seconds from the start
		glintTime = 0.55,
		glintLight = { range = 7, brightness = 0.8, color = Color3.fromRGB(190, 255, 245) },
		duration = 2.9,
	}
	for key, value in values do
		preset[key] = value
	end
	return preset
end

Presets.H1 = heal("H1 - soft, translucent (discreet restoration)", {})

Presets.H2 = heal("H2 - enveloping (main healing configuration)", {
	ribbons = 3,
	width = 1.6,
	lag = 0.8,
	transparency = 0.1,
	radius = { 1.75, 2.05 },
	lowWave = true,
	puddle = 6.2,
	drops = 10,
	glint = true,
})

Presets.order = { "A", "B", "C", "H1", "H2" }

return Presets
