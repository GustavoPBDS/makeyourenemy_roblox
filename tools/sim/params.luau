-- Parameters of the stage E simulation (Game Design V2, Phase 1). NOT game data.
--
-- PROVISIONAL: a copy of the values the owner approved on 2026-11-18 (D1-D3,
-- docs/GAME_DESIGN_V2.md section 20), only because Config/Substats does not exist
-- yet (it belongs to stage B, Desktop). Once stage B is integrated, substats.luau
-- reads Config/Substats and reports any difference with this copy; this table
-- is then deleted, so the game keeps a single source of values.
--
-- HYPOTHESIS: every rarity distribution and the starter set below are invented
-- for the simulation. The skill catalog does not exist yet.
local Params = {}

Params.Rarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

-- PROVISIONAL (D2): base Common, in the modifier format of Config/PlayerStats.
Params.BaseCommon = {
	MaxHealth = { kind = "percent", value = 0.05 },
	HealthRegen = { kind = "flat", value = 0.0002 }, -- +0.02 percentage points of MaxHealth per second
	Damage = { kind = "flat", value = 0.02 },
	DamageReduction = { kind = "flat", value = 0.002 }, -- D1
	Speed = { kind = "flat", value = 0.25 },
	CritChance = { kind = "flat", value = 0.001 },
	CritDamage = { kind = "flat", value = 0.02 },
}

-- PROVISIONAL (D2): multiplier and substat count { count = probability }.
Params.Rarity = {
	Common = { mult = 1, counts = { { 1, 1 } } },
	Uncommon = { mult = 1.25, counts = { { 1, 0.6 }, { 2, 0.4 } } },
	Rare = { mult = 1.5, counts = { { 2, 0.7 }, { 3, 0.3 } } },
	Epic = { mult = 2, counts = { { 3, 0.75 }, { 4, 0.25 } } },
	Legendary = { mult = 2.5, counts = { { 4, 0.8 }, { 5, 0.2 } } },
	Mythic = { mult = 3, counts = { { 5, 1 } } },
}

Params.QualityMin, Params.QualityMax, Params.QualityOne = 9500, 10500, 10000 -- PROVISIONAL (D2), contract units
Params.UnequippedShare = 0.2 -- D2
Params.MilestoneStep = 10 -- approved rule

-- PROVISIONAL (D3): reroll cost per attempt.
Params.RerollCoins = { Common = 100, Uncommon = 200, Rare = 350, Epic = 600, Legendary = 1000, Mythic = 1500 }
Params.RerollCrystals = 1

-- HYPOTHESIS: rarity shares of the skills a player owns.
Params.Distributions = {
	{ id = "H1-realista", label = "HIPÓTESE H1 (realista): C 40 / U 25 / R 17 / E 10 / L 6 / M 2 %", weights = { 40, 25, 17, 10, 6, 2 } },
	{ id = "H2-rara", label = "HIPÓTESE H2 (catálogo mais avaro): C 55 / U 25 / R 12 / E 5 / L 2,5 / M 0,5 %", weights = { 55, 25, 12, 5, 2.5, 0.5 } },
	{ id = "uniforme", label = "Comparação: uniforme (1/6 cada)", weights = { 1, 1, 1, 1, 1, 1 } },
	{ id = "so-common", label = "Extremo: só Common", weights = { 1, 0, 0, 0, 0, 0 } },
	{ id = "so-mythic", label = "Extremo: só Mythic", weights = { 0, 0, 0, 0, 0, 1 } },
}

-- HYPOTHESIS: the six free starter skills (only Fireball exists, Common). They
-- count for the milestones (approved rule) and have no substats.
Params.Starters = { Common = 6 }

-- V2 section 7 (baseline accepted in concept; Mastery is NOT implemented): bonus per 5 levels.
Params.Mastery = {
	Water = { stat = "MaxHealth", kind = "percent", value = 0.05 },
	Fire = { stat = "Damage", kind = "flat", value = 0.02 },
	Wind = { stat = "Speed", kind = "flat", value = 0.25 },
	Light = { stat = "HealthRegen", kind = "flat", value = 0.0002 },
	Earth = { stat = "CritChance", kind = "flat", value = 0.005 },
	Darkness = { stat = "CritDamage", kind = "flat", value = 0.03 },
}
Params.MasteryLevels = { 0, 25, 50, 75, 100 } -- the same level in all six elements

Params.Collections = { 10, 25, 50, 100, 200, 300, 500, 1000 }
Params.Slots = { 2, 3, 4 }
Params.Players = 200 -- simulated players per scenario
Params.BaseDamage = 100 -- reference hit for the expected damage

return Params
