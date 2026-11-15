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

	-- PROVISIONAL curve (the time to reach level 100 has not been decided):
	-- XP to go from level L to L + 1 = Base + Growth * (L - 1).
	Xp = { Base = 100, Growth = 20 },
}
