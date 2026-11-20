-- Server-side cooldowns with a bounded network allowance (Phase 4 contract 5.3).
--
-- Each key keeps the server time at which its next use is scheduled. A use is
-- accepted when it arrives at most `tolerance` seconds before that time; the
-- next one is then scheduled one cooldown after the scheduled time (or after
-- now, if the request came late), never after an early arrival. The allowance
-- absorbs jitter but cannot accumulate: k accepted uses are always at least
-- k * cooldown - tolerance apart, so the long-run rate never beats the cooldown
-- and a pause banks nothing. Rejections change nothing.
--
-- `now` is the server clock (os.clock); the client never sends a time.
local CooldownGate = {}

-- True if a use of `key` at `now` is allowed. Never changes the schedule.
function CooldownGate.ready(schedule: { [any]: number }, key: any, now: number, tolerance: number): boolean
	local readyAt = schedule[key]
	return readyAt == nil or readyAt - now <= tolerance
end

-- Records an accepted use of `key` at `now`.
function CooldownGate.commit(schedule: { [any]: number }, key: any, now: number, cooldown: number)
	schedule[key] = math.max(now, schedule[key] or now) + cooldown
end

return CooldownGate
