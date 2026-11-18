-- Parameters of the stage E simulation (Game Design V2, Phase 1). NOT game data.
--
-- Substat values, odds, quality, unequipped share and milestone step are NOT
-- here: the simulation reads them from the runtime (Config/Substats, through
-- the test harness). This file only holds what the runtime does not have:
--   HYPOTHESIS   invented for the simulation (rarity mix, starters, scenarios,
--                Passive Loadout); none of it is a decision.
--   PROJECTION   designed in GAME_DESIGN_V2 but not implemented (Mastery).
--   PROVISIONAL  approved but not in the runtime yet (reroll cost, D3: stage C).
local Params = {}

Params.Rarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

-- PROVISIONAL (D3, stage C not implemented): reroll cost per attempt.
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
-- count for the milestones (approved rule) and have no substats. The runtime
-- check (tests/specs/Simulation.spec.luau) passes the real starter count instead.
Params.Starters = { Common = 6 }

-- PROJECTION (V2 section 7; Mastery is NOT implemented): bonus per 5 levels.
Params.Mastery = {
	Water = { stat = "MaxHealth", kind = "percent", value = 0.05 },
	Fire = { stat = "Damage", kind = "flat", value = 0.02 },
	Wind = { stat = "Speed", kind = "flat", value = 0.25 },
	Light = { stat = "HealthRegen", kind = "flat", value = 0.0002 },
	Earth = { stat = "CritChance", kind = "flat", value = 0.005 },
	Darkness = { stat = "CritDamage", kind = "flat", value = 0.03 },
}
Params.MasteryLevels = { 0, 25, 50, 75, 100 } -- the same level in all six elements

-- HYPOTHESIS: share/milestone variants of the current system. `share` = what an
-- owned skill outside the loadout gives; `milestones` scales the milestone bonus.
-- "Atual" uses the runtime's own Config/Substats.UnequippedShare.
Params.Scenarios = {
	{ id = "Atual", share = nil, milestones = 1 },
	{ id = "A", share = 0.15, milestones = 1 },
	{ id = "B", share = 0.10, milestones = 1 },
	{ id = "C", share = 0.05, milestones = 1 },
	{ id = "D", share = 0.20, milestones = 0.5 },
	{ id = "E", share = 0.10, milestones = 0.5 },
}

-- HYPOTHESIS (Passive Loadout, not implemented): 4 actives at 100%, up to N
-- selected passives at PassiveShare, every other skill 0%; milestones unchanged;
-- a skill is never active and passive at once.
Params.PassiveLimits = { 10, 15, 20, 30 }
Params.PassiveShare = 0.2
-- HYPOTHESIS: passive slots unlocked by level (active slots by level come from
-- the runtime, GameConfig.Skills.SlotLevels). Level is treated as independent
-- of collection size.
Params.PassiveByLevel = { { level = 1, slots = 5 }, { level = 10, slots = 10 }, { level = 30, slots = 15 }, { level = 60, slots = 20 } }

-- HYPOTHESIS (2026-11-18, owner's comparison for the Passive Loadout): milestone
-- strength. `curve(n)` = what n milestones of ONE rarity are worth, in runtime
-- milestones; diminishing returns only lower the new ones, never the earlier.
Params.MilestoneVariants = {
	{ id = "Marcos 100%", label = "potência original (runtime)" },
	{ id = "Marcos 50%", label = "metade da potência", scale = 0.5 },
	{
		id = "Decrescente",
		label = "por raridade: marcos 1–5 a 100%, 6–10 a 50%, 11+ a 25%",
		curve = function(n: number): number
			return math.min(n, 5) + 0.5 * math.clamp(n - 5, 0, 5) + 0.25 * math.max(n - 10, 0)
		end,
	},
}
Params.FocusCollections = { 25, 100, 300, 500, 1000 }
Params.FocusPassives = 20 -- level 60: 4 actives (runtime SlotLevels) + 20 passives

-- Selection methods: random; automatic by overall power; player-optimized for a goal.
Params.Goals = { "damage", "crit", "survival", "speed" }

Params.Collections = { 10, 25, 50, 100, 200, 300, 500, 1000 }
Params.SizeClasses = { { label = "pequena", size = 25 }, { label = "média", size = 100 }, { label = "grande", size = 1000 } }
Params.RerollSteps = { 0, 1, 5, 10, 25, 100 }
Params.Slots = { 2, 3, 4 }
Params.Players = 200 -- simulated players per scenario
Params.BaseDamage = 100 -- reference hit for the expected damage

return Params
