--!strict
-- Owner administration. Server only: nothing here is replicated to clients.
--
-- HOW TO ENABLE: put the numeric UserId of the game owner in OwnerUserId.
-- (Your UserId is the number in the address of your Roblox profile page:
-- roblox.com/users/<UserId>/profile.) While it is 0 the administration is off:
-- every administrative request is refused and the Owner Panel never opens.
--
-- Only this exact UserId is authorized. A username, DevMode, being a friend, a
-- group rank or owning a private server never grants anything.
return {
	OwnerUserId = 1055963329,

	ActionCooldown = 0.15, -- seconds between administrative requests
	LogSize = 100, -- administrative actions kept in memory (oldest dropped)
	LogShown = 12, -- most recent ones sent to the panel
	MaxAmount = 1e9, -- largest coin / XP amount accepted in one action
	WarnInterval = 30, -- seconds between warnings about the same unauthorized player
	SaveTimeout = 15, -- seconds "Save now" waits for the DataStore to confirm
	SandboxMaxHours = 720, -- largest single move of the daily sandbox clock (30 days)
	CalendarMaxHours = 720, -- furthest "Show calendar" looks ahead
}
