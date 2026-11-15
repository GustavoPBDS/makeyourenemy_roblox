-- Owner administration: level and XP. Only calls ProgressionService; final stats
-- are never written (they are derived, and shown in the panel as they are).
-- Shape of an action: see AdminService.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Progression = require(ReplicatedStorage.Shared.Config.Progression)
local ProgressionService = require(script.Parent.Parent.ProgressionService)
local AdminConfig = require(script.Parent.AdminConfig)

local function describe(player: Player): string
	return `level {ProgressionService.getLevel(player)}, {ProgressionService.getXp(player)} XP`
end

return {
	category = "Progression",
	actions = {
		{
			name = "SetLevel",
			label = "Set level",
			arg = { kind = "number", min = 1, max = Progression.MaxLevel },
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local before = describe(context.target)
				local ok, reason = ProgressionService.setProgress(context.target, context.value, 0)
				return ok, reason, before, describe(context.target)
			end,
		},
		{
			name = "AddXp",
			label = "Add XP",
			arg = { kind = "number", min = 1, max = AdminConfig.MaxAmount },
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local before = describe(context.target)
				local result = ProgressionService.grantXp(context.target, context.value)
				return result ~= nil, if result then nil else "NotReady", before, describe(context.target)
			end,
		},
		{
			-- Takes XP from the current level only: the level itself is changed with Set level.
			name = "RemoveXp",
			label = "Remove XP (this level)",
			arg = { kind = "number", min = 1, max = AdminConfig.MaxAmount },
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local before = describe(context.target)
				local level, xp = ProgressionService.getLevel(context.target), ProgressionService.getXp(context.target)
				local ok, reason = ProgressionService.setProgress(context.target, level, math.max(0, xp - context.value))
				return ok, reason, before, describe(context.target)
			end,
		},
	},
}
