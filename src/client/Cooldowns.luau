-- Local cooldown clock shared by the input script (Combat.client) and the slot
-- bar. Keyed by skill id (or "Dash"), like the server, so moving a skill to
-- another slot does not reset what is shown. Display and input gating only:
-- the server enforces the real cooldown.
local Cooldowns = {}

local readyAt: { [string]: number } = {}

function Cooldowns.start(id: string, seconds: number)
	readyAt[id] = os.clock() + seconds
end

-- Seconds left; 0 when ready.
function Cooldowns.remaining(id: string): number
	return math.max(0, (readyAt[id] or 0) - os.clock())
end

function Cooldowns.isReady(id: string): boolean
	return Cooldowns.remaining(id) <= 0
end

return Cooldowns
