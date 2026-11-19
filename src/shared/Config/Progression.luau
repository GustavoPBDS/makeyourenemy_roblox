--!strict
-- Player level: the stage of the journey. A level unlocks content; it gives no
-- stat points and does not raise attributes by itself.
return {
	MaxLevel = 100,

	-- Official stages, by the first level of each. Order matters.
	Stages = {
		{ id = "Early", name = "Early Game", minLevel = 1 },
		{ id = "Mid", name = "Mid Game", minLevel = 30 },
		{ id = "End", name = "Endgame", minLevel = 60 },
	},

	-- PROVISIONAL curve (Game Design V2 §22, Phase 2 contract section 7): XP needed
	-- in total to reach each anchor level, from level 1. Between two anchors every
	-- level costs the same (server/Progression/StepCurve), unless the anchor that
	-- ends the segment has a `slope`. Smoothing approved by the owner (2026-11-19):
	-- 50-60 and 60-70 form one ramp of -51 XP per level (about 5230 at 50 down to
	-- 4261 at 69) instead of a 10% drop at 60; every anchor total is unchanged. Calibrated on 2026-11-19
	-- (decision A1) for the planned content of each stage (Early: Standard; Mid:
	-- Standard + Enhanced; End: Enhanced, Ascended, Guardians), from the duration
	-- goals and the hypotheses of tools/sim/progression_params.luau. Durations are
	-- goals, not results. The last anchor must be MaxLevel.
	-- Changing the curve keeps each player's level and clamps their XP; the one
	-- conversion from the V3 curve is the profile migration to V4 (Data/ProfileSchema).
	Xp = {
		Anchors = {
			{ level = 1, total = 0 },
			{ level = 10, total = 1000 }, -- 1 h
			{ level = 20, total = 3000 }, -- 3 h
			{ level = 30, total = 6000 }, -- 6 h
			{ level = 40, total = 24750 }, -- 21 h
			{ level = 50, total = 56000 }, -- 46 h
			{ level = 60, total = 106000, slope = -51 }, -- 86 h; 50-60 ramps down (see below)
			{ level = 70, total = 150900, slope = -51 }, -- 111 h; 60-70 continues the ramp
			{ level = 80, total = 213750 }, -- 146 h
			{ level = 90, total = 303540 }, -- 196 h
			{ level = 100, total = 429250 }, -- 266 h
		},
	},
}
