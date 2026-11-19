--!strict
-- The 7-day cycle of daily missions, exact rules of contract section 7.4. Pure
-- functions over the saved `cycle` table: no services, no yields.
--   number     the current cycle (from 1)
--   n          days completed in it (0-6)
--   missed     missed days in it (0-2)
--   lastDayId  last day already processed (only moves forward)
--   countedDay last day counted (3 missions done that day)
--   resets     cycles restarted by a 3rd missed day (history only)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Daily = require(ReplicatedStorage.Shared.Config.Daily)

export type Cycle = { number: number, n: number, missed: number, lastDayId: number?, countedDay: number?, resets: number }

local DailyCycle = {}

local function whole(value: any, min: number, max: number?): number?
	if type(value) ~= "number" or value ~= value or value % 1 ~= 0 or value < min or (max and value > max) then
		return nil
	end
	return value
end

-- Saved value -> usable cycle (never trusts the stored shape).
function DailyCycle.read(raw: any): Cycle
	raw = if type(raw) == "table" then raw else {}
	return {
		number = whole(raw.number, 1) or 1,
		n = whole(raw.n, 0, Daily.CycleLength - 1) or 0,
		missed = whole(raw.missed, 0, Daily.MaxMissed) or 0,
		lastDayId = whole(raw.lastDayId, 0),
		countedDay = whole(raw.countedDay, 0),
		resets = whole(raw.resets, 0) or 0,
	}
end

-- Closes every day from lastDayId to today - 1. Missed days count only while a
-- cycle is running (n > 0); a skipped day (catalog too short) is not a miss.
-- Returns true if the cycle was restarted by this call.
function DailyCycle.advance(cycle: Cycle, today: number, skipped: { [number]: boolean }?): boolean
	local last = cycle.lastDayId
	if last == nil then
		cycle.lastDayId = today
		return false
	elseif today <= last then
		return false -- the clock never goes back for the cycle
	end
	local misses = today - last
	if cycle.countedDay == last or (skipped and skipped[last]) then
		misses -= 1
	end
	misses = math.min(misses, Daily.MaxMissed + 1)
	cycle.lastDayId = today
	if cycle.n == 0 or misses <= 0 then
		return false
	end
	if cycle.missed + misses > Daily.MaxMissed then
		cycle.n, cycle.missed = 0, 0
		cycle.resets += 1
		return true
	end
	cycle.missed += misses
	return false
end

-- Counts `dayId` (its 3rd mission is done). Returns nil if that day was already
-- counted, else { day = 1..7, completed = cycle number closed by day 7 or nil }.
function DailyCycle.count(cycle: Cycle, dayId: number): { day: number, completed: number? }?
	if cycle.countedDay ~= nil and dayId <= cycle.countedDay then
		return nil
	end
	cycle.countedDay = dayId
	cycle.n += 1
	local day = cycle.n
	if day >= Daily.CycleLength then
		local completed = cycle.number
		cycle.number += 1
		cycle.n, cycle.missed = 0, 0
		return { day = Daily.CycleLength, completed = completed }
	end
	return { day = day, completed = nil }
end

return DailyCycle
