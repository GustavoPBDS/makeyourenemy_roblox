--!strict
-- Skill substats and collection milestones (Game Design V2 §4, §6, §20 D1/D2).
-- Every value here is PROVISIONAL: it can change without migrating anything,
-- because a saved roll keeps only the stat and its quality, never the value.
--
--   value of one substat = Base[stat].value * Rarities[r].multiplier
--                          * quality / Quality.One * (1 equipped | UnequippedShare)
--   milestone weight     = sum over rarities of floor(owned[r] / MilestoneStep) * multiplier[r]
--   milestone bonus      = Base[stat].value * weight, for each of the seven stats
--
-- Rules (who rolls, when, what counts) live in server/ProgressionService and
-- server/Progression/SubstatRoller; formulas in server/Progression/SubstatMath.
-- The switch of the whole system is GameConfig.Substats.
return {
	-- Version of the rolling rule written in every roll (`v`). Raise it only when the
	-- way a roll is drawn changes; balance changes below do not need it.
	RuleVersion = 1,

	-- Common value of each substat, as a modifier of Config/PlayerStats (kind + value).
	Base = {
		MaxHealth = { kind = "percent", value = 0.05 }, -- +5% Max HP
		HealthRegen = { kind = "flat", value = 0.0002 }, -- +0.02 percentage points of Max HP per second
		Damage = { kind = "flat", value = 0.02 }, -- +2% damage
		DamageReduction = { kind = "flat", value = 0.002 }, -- +0.2 percentage points (D1)
		Speed = { kind = "flat", value = 0.25 }, -- +0.25 studs per second
		CritChance = { kind = "flat", value = 0.001 }, -- +0.1 percentage points
		CritDamage = { kind = "flat", value = 0.02 }, -- +2 percentage points of extra critical damage
	},

	-- Per rarity: multiplier of the base, and how many substats a skill gets
	-- (each count with its weight; the weights of a rarity add up to 100).
	Rarities = {
		Common = { multiplier = 1, counts = { { count = 1, weight = 100 } } },
		Uncommon = { multiplier = 1.25, counts = { { count = 1, weight = 60 }, { count = 2, weight = 40 } } },
		Rare = { multiplier = 1.5, counts = { { count = 2, weight = 70 }, { count = 3, weight = 30 } } },
		Epic = { multiplier = 2, counts = { { count = 3, weight = 75 }, { count = 4, weight = 25 } } },
		Legendary = { multiplier = 2.5, counts = { { count = 4, weight = 80 }, { count = 5, weight = 20 } } },
		Mythic = { multiplier = 3, counts = { { count = 5, weight = 100 } } },
	},

	-- Quality of each substat, drawn uniformly as a whole number in ten-thousandths:
	-- 10000 = 100% of the raw value. Same range as the saved profile accepts.
	Quality = { Min = 9500, Max = 10500, One = 10000 },

	UnequippedShare = 0.2, -- an owned skill outside the loadout gives 20% of its substats
	MilestoneStep = 10, -- a milestone every 10 owned skills of the same rarity
}
