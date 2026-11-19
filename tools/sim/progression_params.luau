-- HYPOTHESES of the Phase 2 progression simulation (player XP and Mastery XP;
-- contract docs/design-v2/PHASE2_CONTRACT.md section 8). Nothing here is a game
-- value: XP per win, category multipliers, curves, MXP sources and boss scaling
-- are read from the runtime by progression.luau. Only invented numbers live here,
-- until real content and telemetry exist. Results never change the game by
-- themselves (decision of the owner).
return {
	-- Reference fight of each category for a player whose power matches the boss
	-- (relative strength 1): win rate, seconds per win, seconds per defeat, and
	-- fixed seconds per attempt (queue, gate, summon, travel, respawn).
	Categories = {
		Standard = { p = 0.8, win = 90, loss = 60, fixed = 60 },
		Enhanced = { p = 0.6, win = 180, loss = 120, fixed = 60 },
		Ascended = { p = 0.5, win = 300, loss = 180, fixed = 90 },
		Guardian = { p = 0.6, win = 360, loss = 240, fixed = 240 }, -- finding and summoning
	},

	-- Share of play time per category in each stage (decision A1).
	StageMix = {
		Early = { Standard = 1 },
		Mid = { Standard = 0.5, Enhanced = 0.5 },
		End = { Enhanced = 0.3, Ascended = 0.5, Guardian = 0.2 },
	},

	-- Player profiles: multipliers on the reference fight.
	Profiles = {
		{ id = "casual", p = -0.1, win = 1.15, fixed = 1.5 },
		{ id = "efficient", p = 0, win = 1, fixed = 1 },
		{ id = "optimized", p = 0.1, win = 0.8, fixed = 0.6 },
	},
	WinRateBounds = { min = 0.05, max = 0.98 },

	-- Relative strength s = player power / boss health multiplier (EncounterScaling):
	-- a win takes win / s seconds; win rate moves by SlopeP * ln(s).
	SlopeP = 0.15,
	Powers = { 1, 2, 5, 11, 20, 50 }, -- solo player power for the weak-enemy check

	-- Mastery: "frequent use" of one element.
	ElementShare = 0.8, -- share of the player's damage dealt by skills of the element
	FinalBlowShare = 0.8, -- wins whose killing blow is a skill of the element
	LossDamage = 0.5, -- share of the boss's (solo) health removed before a defeat
}
