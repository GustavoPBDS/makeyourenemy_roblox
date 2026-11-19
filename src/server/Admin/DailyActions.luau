-- Owner administration: daily missions and the 7-day cycle (Phase 3, X-A).
-- Rules stay in DailyService. Two kinds of action:
--   * real profile: show, complete a mission of today's set (same once-only
--     reward path as playing) and a duplication probe that retries every reward;
--   * sandbox: an in-memory copy of the target's daily state with its own clock,
--     to see day changes, misses, cycle resets and rewards without touching the
--     real calendar or the saved profile (nothing is saved or granted).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Daily = require(ReplicatedStorage.Shared.Config.Daily)
local DailyService = require(script.Parent.Parent.Daily.DailyService)
local AdminConfig = require(script.Parent.AdminConfig)

local MISSION = { kind = "number", min = 1, max = Daily.Missions }

local function sandbox(name: string, label: string, arg: any, call: (Player, any) -> (boolean, string?))
	return {
		name = name,
		label = label,
		arg = arg,
		run = function(context)
			local before = DailyService.adminSandboxSummary(context.target)
			local ok, reason = call(context.target, context.value)
			return ok, reason, before, DailyService.adminSandboxSummary(context.target)
		end,
	}
end

return {
	category = "Daily",
	actions = {
		{
			name = "ShowDaily",
			label = "Show daily state",
			run = function(context)
				local now = DailyService.adminSummary(context.target)
				return true, nil, now, now
			end,
		},
		{
			name = "CompleteDailyMission",
			label = "Complete daily mission #",
			arg = MISSION,
			persistent = true,
			run = function(context)
				local before = DailyService.adminSummary(context.target)
				local ok, reason = DailyService.adminCompleteMission(context.target, context.value)
				return ok, reason, before, DailyService.adminSummary(context.target)
			end,
		},
		{
			-- Must pay nothing that was already paid ("paid 0 counted false").
			name = "RetryDailyRewards",
			label = "Retry daily rewards (duplication probe)",
			persistent = true,
			run = function(context)
				local before = DailyService.adminSummary(context.target)
				local ok, result = DailyService.adminRetryRewards(context.target)
				if not ok then
					return false, result, before, before
				end
				return true, nil, before, `{result} | {DailyService.adminSummary(context.target)}`
			end,
		},
		sandbox("DailySandboxStart", "Sandbox: start from current state", nil, DailyService.adminSandboxStart),
		sandbox("DailySandboxAdvance", "Sandbox: advance clock (hours)", { kind = "number", min = 0, max = AdminConfig.SandboxMaxHours }, DailyService.adminSandboxAdvance),
		sandbox("DailySandboxComplete", "Sandbox: complete mission #", MISSION, DailyService.adminSandboxComplete),
		sandbox("DailySandboxEnd", "Sandbox: discard", nil, DailyService.adminSandboxEnd),
	},
}
