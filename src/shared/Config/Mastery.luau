--!strict
-- Elemental Mastery (Game Design V2 §7 and §22; contract
-- docs/design-v2/PHASE2_CONTRACT.md sections 4 to 6). Values are PROVISIONAL.
-- The official proofs are the owner's content: none is invented here.
--
-- Two isolated tracks (decision A3): with DevMode the test track runs (saved in
-- mastery.test, proofs from TestProofs, stat source "MasteryTest") and the
-- official one receives nothing; without DevMode only the official track runs,
-- and only when Enabled. A track that is not running keeps its data and gives
-- no stat.
return {
	Enabled = false, -- official track (production): off until the owner turns it on
	DevTrack = true, -- with DevMode, run the test track

	MaxLevel = 100,
	Step = 5, -- a proof of mastery and a stat bonus every 5 levels
	Elements = { "Fire", "Water", "Wind", "Earth", "Light", "Darkness" },

	-- Mastery XP (MXP) needed in total to reach each anchor level, from level 0.
	-- RefRate = 1000 MXP per hour of frequent use of the element, so each total
	-- is the duration goal of §22 in hours * 1000 (goals, not results).
	Curve = {
		RefRate = 1000,
		Anchors = {
			{ level = 0, total = 0 },
			{ level = 5, total = 500 }, -- 0.5 h
			{ level = 10, total = 2000 }, -- 2 h
			{ level = 20, total = 5000 }, -- 5 h
			{ level = 30, total = 12000 }, -- 12 h
			{ level = 40, total = 25000 }, -- 25 h
			{ level = 50, total = 45000 }, -- 45 h
			{ level = 60, total = 75000 }, -- 75 h
			{ level = 70, total = 110000 }, -- 110 h
			{ level = 80, total = 160000 }, -- 160 h
			{ level = 90, total = 230000 }, -- 230 h
			{ level = 100, total = 320000 }, -- 320 h
		},
	},

	-- MXP multiplier by boss category (decision A4; values of Proposal A, approved
	-- 2026-11-19 after docs/design-v2/SIMULATION_F2_F3_2026-11-19.md), on the MXP of
	-- effective contributions in an encounter. Independent of
	-- RewardConfig.Xp.CategoryMult (player XP). An unknown or missing category counts as 1.
	CategoryMult = { Standard = 1, Enhanced = 2, Ascended = 3.5, Guardian = 5 },

	-- Sources of MXP (contract 4.3). A fact without an element (basic attack,
	-- Energy Blast, test skills) gives nothing; a cast without effect is no fact.
	Sources = {
		-- DamageDealt: MXP per 1.0 of `normalized` damage (the health the boss would
		-- have against the author alone). One rule per fact: the first that matches.
		Damage = {
			{ id = "Burn", element = "Fire", status = "Burn", xp = 50 },
			{ id = "Explosion", element = "Fire", delivery = "Area", xp = 50 },
			{ id = "Damage", xp = 50 }, -- any element: effective damage of its skills
		},
		-- Bonus per killing blow dealt by a skill of the element.
		FinalBlow = { Fire = 5 },
		-- Wind, per credited dodge (decision A2): the dodge came from a Wind skill,
		-- or the author landed an effective Wind hit within WindDodgeWindow seconds
		-- after it. One hit credits at most one dodge; a dodge is credited once.
		Dodge = 3,
	},
	WindDodgeWindow = 3, -- seconds

	ReadCooldown = 0.5, -- seconds between two GetMastery reads of one player

	-- Mastery stages by level (Game Design V2 §22 / contract 6.1): a level belongs
	-- to the first stage whose `upTo` is >= it. Display only (GetMastery `stage`).
	Stages = {
		{ upTo = 20, name = "Apprentice" },
		{ upTo = 40, name = "Adept" },
		{ upTo = 60, name = "Expert" },
		{ upTo = 80, name = "Master" },
		{ upTo = 100, name = "Grandmaster" },
	},

	-- Permanent bonus per milestone (every Step levels), as stat modifiers
	-- (Config/PlayerStats). Damage Reduction belongs to no Mastery.
	Buffs = {
		Fire = { stat = "Damage", kind = "flat", value = 0.02 },
		Water = { stat = "MaxHealth", kind = "percent", value = 0.05 },
		Wind = { stat = "Speed", kind = "flat", value = 0.25 },
		Earth = { stat = "CritChance", kind = "flat", value = 0.005 },
		Light = { stat = "HealthRegen", kind = "flat", value = 0.0002 },
		Darkness = { stat = "CritDamage", kind = "flat", value = 0.03 },
	},

	-- Content a proof may need (`requires`). A proof that needs content still
	-- false is unavailable: shown as such and never completed.
	Content = {
		Guardians = false,
		Relics = false,
		Enhanced = false,
		Ascended = false,
		Simultaneous = false,
		Modifiers = false,
		SupremeTrial = false,
	},

	-- Official proofs (owner content): Proofs[element][milestone] = {
	--   id, name, description?, objectives = { { id, type, scope, ... } },
	--   requires = { contentTag | capability }?   off = unavailable for everyone
	--   requirements = { level?, abilities?, equipped?, quests?, mastery = { [element] = level }? }?
	--                                              the player's conditions (Quests/Requirements)
	--   solo = false (with `soloReason`)?, supreme = true (milestone 100) }
	-- Capabilities are those of server/Combat/CombatFacts.Capabilities (Heal, Absorb...).
	-- No cycle between proofs and the Mastery a skill asks for (contract 6.3):
	-- a proof of milestone G of E may ask for a skill whose Mastery of E is < G.
	-- Objective types are those of server/Quests/ObjectiveTypes (not Live).
	-- scope: "cumulative" (counts since the activation of the track),
	-- "open" (only while the proof is open), "encounter" (within one encounter).
	-- A milestone without a proof is unavailable ("not defined yet").
	Proofs = {},

	-- DevMode only (decision A3): temporary proofs to validate the engine in the
	-- Studio with the Fireball. Never official, never read without DevMode.
	TestProofs = {
		Fire = {
			[5] = {
				id = "TestFire05",
				name = "Test: Fire damage",
				objectives = { { id = "damage", type = "DealDamage", element = "Fire", normalized = true, count = 1, scope = "cumulative" } },
			},
			[10] = {
				id = "TestFire10",
				name = "Test: Fire final blows",
				objectives = { { id = "blows", type = "FinalBlow", element = "Fire", count = 2, scope = "open" } },
			},
			[15] = {
				id = "TestFire15",
				name = "Test: Burn in one encounter",
				objectives = { { id = "burn", type = "DealDamage", element = "Fire", status = "Burn", normalized = true, count = 0.1, scope = "encounter" } },
			},
			[20] = {
				id = "TestFire20",
				name = "Test: an Enhanced boss (unavailable)",
				requires = { "Enhanced" },
				objectives = { { id = "enhanced", type = "DefeatBoss", category = "Enhanced", scope = "open" } },
			},
		},
	},
}
