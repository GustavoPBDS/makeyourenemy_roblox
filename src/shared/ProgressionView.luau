--!strict
-- What the level / XP display shows for the progression attributes of a Player
-- (Level, Xp, XpNeeded, Stage, written by ProgressionService once the profile is
-- loaded). Pure, so it is covered by tests; the panel only draws the result.
--
-- The attributes do not exist until the profile is loaded. Missing or invalid
-- values mean "loading", never the maximum level: MAX is shown only when the
-- level itself reached Config/Progression.MaxLevel.
local Progression = require(script.Parent.Config.Progression)

export type View = {
	loaded: boolean,
	title: string,
	label: string,
	fill: number, -- 0..1
}

local LOADING_TEXT = "Loading..."
local MAX_LEVEL_TEXT = "MAX"

local ProgressionView = {}

local function isCount(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value ~= math.huge
end

function ProgressionView.describe(level: any, xp: any, needed: any, stage: any): View
	if not isCount(level) or level < 1 or not isCount(xp) or not isCount(needed) or type(stage) ~= "string" or stage == "" then
		return { loaded = false, title = LOADING_TEXT, label = "", fill = 0 }
	end
	local title = `Lv {level}  ·  {stage}`
	if level >= Progression.MaxLevel then
		return { loaded = true, title = title, label = MAX_LEVEL_TEXT, fill = 1 }
	elseif needed <= 0 then -- not at the maximum, yet nothing to reach: inconsistent data
		return { loaded = false, title = LOADING_TEXT, label = "", fill = 0 }
	end
	return { loaded = true, title = title, label = `{xp} / {needed} XP`, fill = math.clamp(xp / needed, 0, 1) }
end

return ProgressionView
