--!strict
-- The game's only authority on time (Game Design V2 §24, contract
-- docs/design-v2/PHASE3_CONTRACT.md section 3). It reads the server's os.time()
-- (UTC Unix seconds) and turns it into stable period ids of the Brasília calendar
-- (Config/Calendar). The client clock is never read; os.date and DateTime are
-- never used (integer arithmetic only). Systems store the last period they
-- processed and never move it backwards (section 3.3).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Calendar = require(ReplicatedStorage.Shared.Config.Calendar)

local OFFSET = Calendar.UtcOffsetSeconds
local DAY = Calendar.DaySeconds
local SLOT = Calendar.MerchantSlotSeconds
local WEEK_SHIFT = 3 -- 1970-01-01 was a Thursday: (dayId + 3) // 7 starts weeks on Monday

export type Period = { kind: string, id: number, startsAt: number, endsAt: number }

local TimeService = {}

local function at(t: number?): number
	return if t ~= nil then t else os.time()
end

function TimeService.now(): number
	return os.time()
end

-- Brasília days since 1970-01-01.
function TimeService.dayId(t: number?): number
	return (at(t) + OFFSET) // DAY
end

function TimeService.dayStart(dayId: number): number
	return dayId * DAY - OFFSET
end

-- 1 = Monday ... 7 = Sunday.
function TimeService.weekday(t: number?): number
	return (TimeService.dayId(t) + WEEK_SHIFT) % 7 + 1
end

function TimeService.weekId(t: number?): number
	return (TimeService.dayId(t) + WEEK_SHIFT) // 7
end

function TimeService.weekStart(weekId: number): number
	return TimeService.dayStart(weekId * 7 - WEEK_SHIFT)
end

-- Fixed slots of `seconds` aligned to Brasília midnight.
function TimeService.slotId(seconds: number, t: number?): number
	return (at(t) + OFFSET) // seconds
end

local function slotStart(seconds: number, id: number): number
	return id * seconds - OFFSET
end

-- Start of period `id` of each kind, and the id containing a moment.
local START: { [string]: (id: number) -> number } = {
	Day = TimeService.dayStart,
	Week = TimeService.weekStart,
	MerchantSlot = function(id)
		return slotStart(SLOT, id)
	end,
}
local ID_AT: { [string]: (t: number) -> number } = {
	Day = TimeService.dayId,
	Week = TimeService.weekId,
	MerchantSlot = function(t)
		return TimeService.slotId(SLOT, t)
	end,
}

local function periodOf(kind: string, id: number): Period
	return { kind = kind, id = id, startsAt = START[kind](id), endsAt = START[kind](id + 1) }
end

-- { kind, id, startsAt, endsAt } of the period containing `t`; nil for an unknown kind.
function TimeService.period(kind: string, t: number?): Period?
	local idAt = ID_AT[kind]
	return if idAt then periodOf(kind, idAt(at(t))) else nil
end

-- The traveling merchant's window in the current slot.
function TimeService.merchantWindow(t: number?): { slotId: number, active: boolean, opensAt: number, closesAt: number }
	local now = at(t)
	local id = TimeService.slotId(SLOT, now)
	local opensAt = slotStart(SLOT, id)
	local closesAt = opensAt + Calendar.MerchantOpenSeconds
	return { slotId = id, active = now < closesAt, opensAt = opensAt, closesAt = closesAt }
end

-- Sunday, or an extra day of Config/Calendar.AwakeningDays (prepared for Phase 9).
function TimeService.isAwakeningDay(t: number?): boolean
	if TimeService.weekday(t) == 7 then
		return true
	end
	local today = TimeService.dayId(t)
	for _, dayId in Calendar.AwakeningDays do
		if dayId == today then
			return true
		end
	end
	return false
end

-- Boundary callbacks: called once per boundary of `kind` on this server, with
-- (newPeriod, previousPeriod). A periodic check (not one long timer), so a clock
-- that jumps is still handled on the next check.
type Watcher = { kind: string, last: number, callback: (Period, Period) -> (), connected: boolean }
local watchers: { Watcher } = {}
local started = false

function TimeService.onBoundary(kind: string, callback: (Period, Period) -> ()): { Disconnect: (any) -> () }
	local current = assert(TimeService.period(kind), `unknown period kind {kind}`)
	local watcher: Watcher = { kind = kind, last = current.id, callback = callback, connected = true }
	table.insert(watchers, watcher)
	return {
		Disconnect = function()
			watcher.connected = false
			local index = table.find(watchers, watcher)
			if index then
				table.remove(watchers, index)
			end
		end,
	}
end

local function check()
	local now = os.time()
	for _, watcher in table.clone(watchers) do
		if watcher.connected then
			local id = ID_AT[watcher.kind](now)
			-- Only forward: a clock that goes back never fires a boundary again.
			if id > watcher.last then
				local period, previous = periodOf(watcher.kind, id), periodOf(watcher.kind, watcher.last)
				watcher.last = id
				task.spawn(watcher.callback, period, previous)
			end
		end
	end
end

function TimeService.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			task.wait(Calendar.BoundaryCheckSeconds)
			check()
		end
	end)
end

return TimeService
