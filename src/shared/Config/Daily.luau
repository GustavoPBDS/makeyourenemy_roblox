--!strict
-- Daily missions and the 7-day cycle (Game Design V2 §24/§25 B2/B3; contract
-- docs/design-v2/PHASE3_CONTRACT.md section 7). Rules: server/Daily/*.
-- Rewards are fixed (never multiplied by potions or blessings) and PROVISIONAL.
--
-- Pool entry:
--   name           text shown to the player; "{n}" becomes the target
--   objective      { type, ...filters } of Quests/ObjectiveTypes (Counter types only:
--                  combat facts that already exist)
--   targetByStage  { Early, Mid, End } target of the objective at the player's stage
--   minutes        estimated solo minutes (the day's four sum 5-10)
--   group          at most one mission of a group per day
--   requires       { tag }? content tags (Config/Mastery.Content) or combat
--                  capabilities (Combat/CombatFacts.Capabilities) that must be on
--   requirements   player requirements (Quests/Requirements)?
--   weight         draw weight (default 1)
-- A mission whose `skills` / `element` filters name skills is only drawn for a
-- player who owns them (the collection, never the loadout).
local Daily = {
	-- Changes the daily seed: raise only when the catalog changes incompatibly.
	Revision = 1,
	Missions = 4,
	Required = 3, -- missions that count the day in the cycle
	MinMinutes = 5,
	MaxMinutes = 10,
	DrawAttempts = 24, -- tries to fit the minutes window before taking the closest set

	CycleLength = 7,
	MaxMissed = 2, -- the third missed day restarts the cycle

	-- Each of the day's missions (the 4th, optional, included). Stage = at generation.
	MissionReward = {
		Early = { coins = 25, xp = 65 },
		Mid = { coins = 100, xp = 85 },
		End = { coins = 310, xp = 120 },
	},
	-- Days 1-6 of the cycle, granted with the day's 3rd completed mission.
	DayBonus = {
		Early = { coins = 40, xp = 100 },
		Mid = { coins = 150, xp = 130 },
		End = { coins = 470, xp = 180 },
	},
	DayItems = { [2] = "ExperienceBasic", [4] = "FortuneBasic", [6] = "WealthBasic" },
	-- Day 7: the cycle reward (rule).
	CycleReward = { ReforgeCrystal = 1 },

	-- Official catalog (owner's content). Empty = no daily missions outside DevMode.
	Pool = {} :: { [string]: any },

	-- PROVISIONAL catalog, DevMode only, to validate the system (B3). Every entry
	-- is doable solo with the starter skill (Fireball) and the starter items.
	DevPool = {
		DevDefeat = {
			name = "Defeat {n} bosses",
			objective = { type = "DefeatBoss" },
			targetByStage = { Early = 2, Mid = 2, End = 1 },
			minutes = 3,
			group = "Defeat",
		},
		DevDamage = {
			name = "Deal damage worth {n} bosses",
			objective = { type = "DealDamage", normalized = true },
			targetByStage = { Early = 1.5, Mid = 1.5, End = 1 },
			minutes = 2,
			group = "Damage",
		},
		DevFinalBlow = {
			name = "Land the final blow on {n} boss",
			objective = { type = "FinalBlow" },
			targetByStage = { Early = 1, Mid = 1, End = 1 },
			minutes = 2,
			group = "FinalBlow",
		},
		DevFireball = {
			name = "Deal damage worth {n} bosses with Fireball",
			objective = { type = "DealDamage", normalized = true, skills = { "Fireball" } },
			targetByStage = { Early = 0.5, Mid = 0.5, End = 0.5 },
			minutes = 2,
			group = "Skill",
		},
		DevBurn = {
			name = "Burn bosses for {n} of a boss's health",
			objective = { type = "DealDamage", normalized = true, status = "Burn", skills = { "Fireball" } },
			targetByStage = { Early = 0.1, Mid = 0.1, End = 0.1 },
			minutes = 2,
			group = "Status",
		},
		DevWaterBoss = {
			name = "Defeat {n} Water boss",
			objective = { type = "DefeatBoss", element = "Water" },
			targetByStage = { Early = 1, Mid = 1, End = 1 },
			minutes = 3,
			group = "Element",
		},
		DevEarthBoss = {
			name = "Defeat {n} Earth boss",
			objective = { type = "DefeatBoss", element = "Earth" },
			targetByStage = { Early = 1, Mid = 1, End = 1 },
			minutes = 3,
			group = "Element",
		},
	} :: { [string]: any },
}

return Daily
