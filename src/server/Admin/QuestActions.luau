-- Owner administration: quests. Completion and reset live in QuestService, so
-- objectives, steps, completion and the once-only reward stay consistent.
local QuestService = require(script.Parent.Parent.QuestService)

local function status(player: Player, questId: string): string
	for _, view in QuestService.getAdminViews(player) do
		if view.id == questId then
			return view.status .. (if view.rewardTaken then " (reward taken)" else "")
		end
	end
	return "?"
end

return {
	category = "Quests",
	actions = {
		{
			-- Completes it as playing would; the reward is still claimed normally.
			name = "CompleteQuest",
			label = "Complete quest",
			arg = { kind = "quest" },
			persistent = true,
			run = function(context)
				local before = status(context.target, context.value)
				local ok, reason = QuestService.forceComplete(context.target, context.value)
				return ok, reason, before, status(context.target, context.value)
			end,
		},
		{
			-- Erases the progress; a reward already taken is never given again.
			name = "ResetQuest",
			label = "Reset quest",
			arg = { kind = "quest" },
			destructive = true,
			persistent = true,
			run = function(context)
				local before = status(context.target, context.value)
				local ok, reason = QuestService.reset(context.target, context.value)
				return ok, reason, before, status(context.target, context.value)
			end,
		},
	},
}
