-- TimeService (Phase 3, contract section 3): Brasília calendar from the server's
-- UTC clock, stable period ids, the traveling merchant window, Sundays and
-- celebration days, and boundary callbacks fired once per boundary. The clock is
-- moved with env.setTime / env.jumpClock: no waiting for real hours.
return function(T)
	-- Verified examples (contract 3.2): Brasília midnight of these days.
	local THU_19 = 1795057200 -- 2026-11-19 00h, Thursday
	local SUN_22 = 1795316400
	local MON_23 = 1795402800

	local function service()
		local env = T.env()
		return env, env.server("TimeService"), env.shared("Config.Calendar")
	end

	T.test("period ids of the contract examples", function()
		local _, Time = service()
		T.eq({ Time.dayId(THU_19), Time.weekId(THU_19), Time.weekday(THU_19), Time.slotId(14400, THU_19) }, { 20776, 2968, 4, 124656 })
		T.eq(Time.slotId(14400, THU_19 + 4 * 3600), 124657)
		T.eq({ Time.dayId(SUN_22), Time.weekId(SUN_22), Time.weekday(SUN_22) }, { 20779, 2968, 7 })
		T.eq({ Time.dayId(MON_23), Time.weekId(MON_23), Time.weekday(MON_23) }, { 20780, 2969, 1 })
		T.eq(Time.dayStart(20776), THU_19)
		T.eq(Time.weekStart(2969), MON_23)
	end)

	T.test("days turn at Brasília midnight (03h UTC), weeks on Monday", function()
		local _, Time = service()
		T.eq(Time.dayId(THU_19 - 1), 20775, "23:59:59 is still the day before")
		T.eq(Time.dayId(THU_19), 20776)
		T.eq(Time.weekId(MON_23 - 1), 2968, "Sunday 23:59:59 is still the old week")
		T.eq(Time.weekId(MON_23), 2969)
		local day = Time.period("Day", THU_19 + 3600) :: any
		T.eq({ day.id, day.startsAt, day.endsAt }, { 20776, THU_19, THU_19 + 86400 })
		local week = Time.period("Week", SUN_22) :: any
		T.eq({ week.startsAt, week.endsAt }, { MON_23 - 7 * 86400, MON_23 })
		T.eq(Time.period("Year"), nil)
	end)

	T.test("reads the server clock (os.time), moved by the harness", function()
		local env, Time = service()
		env.setTime(SUN_22 + 5)
		T.eq(Time.now(), SUN_22 + 5)
		T.eq(Time.dayId(), 20779)
		env.jumpClock(86400)
		T.eq(Time.weekday(), 1)
	end)

	T.test("traveling merchant: slots at 00h, 04h ... 20h, open 30 minutes", function()
		local _, Time, Calendar = service()
		local open = Time.merchantWindow(THU_19 + 8 * 3600)
		T.eq({ open.active, open.opensAt, open.closesAt }, { true, THU_19 + 8 * 3600, THU_19 + 8 * 3600 + Calendar.MerchantOpenSeconds })
		T.eq(Time.merchantWindow(THU_19 + 8 * 3600 + 1799).active, true)
		T.eq(Time.merchantWindow(THU_19 + 8 * 3600 + 1800).active, false)
		T.eq(Time.merchantWindow(THU_19 + 11 * 3600).slotId, Time.merchantWindow(THU_19 + 8 * 3600).slotId, "same slot until 12h")
		T.eq(Time.merchantWindow(THU_19 + 20 * 3600).active, true)
		local slot = Time.period("MerchantSlot", THU_19 + 13 * 3600) :: any
		T.eq({ slot.startsAt, slot.endsAt }, { THU_19 + 12 * 3600, THU_19 + 16 * 3600 })
	end)

	T.test("Awakening day: every Sunday, plus configured celebration days", function()
		local _, Time, Calendar = service()
		T.eq(Time.isAwakeningDay(SUN_22), true)
		T.eq(Time.isAwakeningDay(SUN_22 + 86399), true)
		T.eq(Time.isAwakeningDay(MON_23), false)
		T.eq(Time.isAwakeningDay(THU_19), false)
		table.insert(Calendar.AwakeningDays, 20776)
		T.eq(Time.isAwakeningDay(THU_19), true)
	end)

	T.test("boundaries fire once per crossing, forward only, after a clock jump", function()
		local env, Time = service()
		env.setTime(THU_19 - 10)
		Time.start()
		local days, slots = {}, 0
		local connection = Time.onBoundary("Day", function(period, previous)
			table.insert(days, { period.id, previous.id })
		end)
		Time.onBoundary("MerchantSlot", function()
			slots += 1
		end)
		env.advance(5)
		T.eq(#days, 0)
		env.advance(10) -- crosses midnight
		T.eq(days, { { 20776, 20775 } })
		env.advance(5)
		T.eq(#days, 1, "once per boundary")
		T.eq(slots, 1)
		env.jumpClock(3 * 86400) -- offline-like jump: one callback with the skipped range
		env.advance(2)
		T.eq(days[2], { 20779, 20776 })
		env.jumpClock(-2 * 86400) -- a clock that goes back fires nothing
		env.advance(2)
		T.eq(#days, 2)
		connection:Disconnect()
		env.jumpClock(10 * 86400)
		env.advance(2)
		T.eq(#days, 2, "disconnected")
	end)
end
