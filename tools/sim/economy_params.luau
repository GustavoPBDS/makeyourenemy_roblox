-- HYPOTHESES and PROPOSALS of the Phase 3 economy simulation (contract
-- docs/design-v2/PHASE3_CONTRACT.md section 9). Nothing here is a game value and
-- nothing here changes the game: the current coin formula, XP, drop chances,
-- curves and boss scaling are read from the runtime by economy.luau; fights
-- (win rate, seconds, profiles, stage mix) come from progression_params.luau.
-- Values marked PROPOSAL are what the contract suggests to the owner.
return {
	-- Boss items a player of each stage typically puts in a Standard boss (real
	-- ids of Config/Items; the runtime coin formula reads their health/rarity).
	Composition = {
		Early = { "TideOrb", "StoneFist", "GlowShard" },
		Mid = { "ShadowFang", "MagmaHeart", "StoneFist" },
		End = { "StormCrown", "MagmaHeart", "ShadowFang" },
	},

	-- PROPOSAL: coins per win = floor(current formula * Scale * CategoryMult).
	-- The current formula stays (base + health + item rarity); only these two
	-- factors are new. Calibrated by this simulation on the owner's targets.
	CoinProposal = {
		Scale = 0.5,
		CategoryMult = { Standard = 1, Enhanced = 10, Ascended = 30, Guardian = 45 },
	},

	-- Owner's preliminary coin targets per hour (2026-11-19).
	Targets = {
		Early = { 200, 500 },
		Mid = { 800, 2000 },
		End = { 3000, 6000 },
		EndOptimized = { 8000, 12000 },
	},

	-- Play pattern per profile: hours per play day, chance of playing a given day,
	-- weekly contract completion (End only).
	Play = {
		casual = { hours = 1, dayChance = 0.55, contract = 0.3 },
		efficient = { hours = 2.5, dayChance = 0.85, contract = 0.8 },
		optimized = { hours = 5, dayChance = 1, contract = 1 },
	},
	-- Automated farm: optimized fight profile, Standard only (no mechanics), all day.
	-- Never a balance target (owner): only measured.
	Bot = { hours = 24, category = "Standard", winTimeMult = 1.2, pDelta = -0.15 },

	-- PROPOSAL: daily missions. Rewards are minutes of the stage's efficient
	-- income (coins and XP), converted and rounded by economy.luau.
	Daily = {
		Missions = 4,
		Required = 3,
		MissionMinutes = 4, -- each of the 4 missions
		DayBonusMinutes = 6, -- days 1-6 of the cycle, granted when the 3rd mission completes
		CycleLength = 7,
		MaxMissed = 2,
		-- Potion of each cycle day (1-6); day 7 = 1 Reforge Crystal (rule).
		DayPotions = { [2] = "ExperienceBasic", [4] = "FortuneBasic", [6] = "WealthBasic" },
	},

	-- PROPOSAL: weekly contract coins (level 60+), on top of the guaranteed crystal.
	ContractCoins = 6000,

	-- Crystal sources besides the two guaranteed ones (OPEN: rates not decided).
	CrystalDrop = { Standard = 0, Enhanced = 0.002, Ascended = 0.005, Guardian = 0.02 },

	-- Owner's proposed reroll prices (not final) and the current runtime ones are
	-- compared; one crystal per attempt stays.
	RerollProposal = { Common = 100, Uncommon = 250, Rare = 500, Epic = 1250, Legendary = 5000, Mythic = 15000 },
	-- Rarity a player of each stage would usually reroll (hypothesis).
	RerollRarity = { Early = { "Common", "Uncommon" }, Mid = { "Rare", "Epic" }, End = { "Legendary", "Mythic" } },

	-- Consumables (owner's provisional bonuses; 30 minutes).
	Potions = {
		Experience = { 0.10, 0.25, 0.50 },
		Fortune = { 0.05, 0.15, 0.25 },
		Wealth = { 0.10, 0.25, 0.50 },
		Mastery = { 0.10, 0.20, 0.35 },
	},
	PotionMinutes = 30,
	TierStage = { "Early", "Mid", "End" }, -- basic, advanced, superior
	-- PROPOSAL: price = PriceShare * bonus * (potion minutes of the tier stage's
	-- efficient coin income), rounded. An efficient player keeps the rest.
	PriceShare = 0.6,
	-- PROPOSAL: most a potion can add per activation (Experience, Wealth, Mastery) =
	-- GainCapShare * bonus * potion minutes of the tier stage's OPTIMIZED income.
	-- A cheap potion stays useful in its stage and harmless above it.
	GainCapShare = 1.5,
	-- Boosts that stack on an optimized End player (Wealth: superior potion + Weekly Blessing).
	EndBoost = 0.5 + 0.2,

	-- Solo powers of the weak-content check (advanced player farming Standard).
	Powers = { 1, 2, 5, 11, 20, 50 },

	Seed = 20261119,
	MonteCarloDays = 3650,
}
