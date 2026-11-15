--!strict
-- Player attributes. All values are PROVISIONAL (not the final balance).
-- Percentages are stored as fractions: 0.05 = 5%.
--
-- Meaning of each stat:
--   MaxHealth        health points
--   HealthRegen      fraction of MaxHealth recovered per second
--   Damage           bonus to damage dealt:      dealt = base * (1 + Damage)
--   DamageReduction  cut from damage received:   taken = amount * (1 - DamageReduction)
--   Speed            walk speed, studs per second
--   CritChance       chance of a critical hit
--   CritDamage       EXTRA damage of a critical: crit = normal * (1 + CritDamage)
--                    (1.0 = 100% = a critical deals twice the normal damage)
--
-- A modifier is { stat, kind, value }. Final value of a stat:
--   (Base + sum of "flat") * (1 + sum of "percent") * product of "multiplier"
-- then clamped to Limits. Which kinds a stat accepts is listed in Kinds:
--   MaxHealth, Speed: "flat" adds points, "percent" adds a share of the base
--     (+10% and +5% Max HP = base * 1.15).
--   The other five are already fractions, so their bonuses are "flat", in
--     percentage points (CritChance 0.05 + flat 0.02 = 7%; "+5% Damage" = flat 0.05).
--   "multiplier" scales the result and is meant for temporary effects.
return {
	-- Order used wherever the seven stats are listed.
	Order = { "MaxHealth", "HealthRegen", "Damage", "DamageReduction", "Speed", "CritChance", "CritDamage" },

	Base = {
		MaxHealth = 100,
		HealthRegen = 0.0001, -- 0.01% of MaxHealth per second: tiny on purpose
		Damage = 0,
		DamageReduction = 0,
		Speed = 16,
		CritChance = 0.05,
		CritDamage = 1,
	},

	Limits = {
		MaxHealth = { min = 1, max = 1e9 },
		HealthRegen = { min = 0, max = 0.05 },
		Damage = { min = -0.9, max = 100 },
		DamageReduction = { min = 0, max = 0.75 },
		Speed = { min = 0, max = 32 },
		CritChance = { min = 0, max = 1 },
		CritDamage = { min = 0, max = 100 },
	},

	Kinds = {
		MaxHealth = { "flat", "percent", "multiplier" },
		Speed = { "flat", "percent", "multiplier" },
		HealthRegen = { "flat", "multiplier" },
		Damage = { "flat", "multiplier" },
		DamageReduction = { "flat", "multiplier" },
		CritChance = { "flat", "multiplier" },
		CritDamage = { "flat", "multiplier" },
	},

	RegenInterval = 1, -- seconds between regeneration steps on the server
}
