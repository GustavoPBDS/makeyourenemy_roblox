-- Owner administration: the public arena. Uses the arena's own clean-up paths:
-- an encounter ended here is "not defeated" (no reward, boss destroyed, queue
-- advances), and a reservation is released like any other.
local ArenaService = require(script.Parent.Parent.ArenaService)

return {
	category = "Arena",
	actions = {
		{
			name = "EndEncounter",
			label = "End current encounter / reservation",
			needsTarget = false,
			destructive = true,
			run = function()
				local before = ArenaService.getStatus().state
				local ok, reason = ArenaService.forceEnd()
				return ok, reason, before, ArenaService.getStatus().state
			end,
		},
		{
			name = "ClearQueue",
			label = "Clear summon queue",
			needsTarget = false,
			destructive = true,
			run = function()
				local removed = ArenaService.clearQueue()
				return removed > 0, if removed > 0 then nil else "QueueEmpty", removed, 0
			end,
		},
	},
}
