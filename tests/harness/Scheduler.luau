-- Virtual clock + a `task` library that runs on it. Nothing here waits in real
-- time: tests move the clock with advance(), so a 60 s timeout costs nothing.
-- Errors raised inside spawned threads are collected in `errors`; the runner
-- fails the test that produced them.
local Scheduler = {}
Scheduler.__index = Scheduler

local FRAME = 1 / 60 -- what task.wait() with no argument waits
local START = 1000 -- os.clock() never starts at 0 in a real server

function Scheduler.new()
	local self = setmetatable({ now = START, errors = {}, _seq = 0, _timers = {} }, Scheduler)

	local function resume(thread: thread, ...)
		local ok, err = coroutine.resume(thread, ...)
		if not ok then
			table.insert(self.errors, debug.traceback(thread, tostring(err)))
		end
	end

	local function schedule(delay: number, thread: thread, args: { any }?, isWait: boolean?)
		self._seq += 1
		table.insert(self._timers, { at = self.now + delay, seq = self._seq, thread = thread, args = args, start = self.now, isWait = isWait })
	end

	self._resume = resume
	self.task = {
		spawn = function(callback, ...)
			local thread = if type(callback) == "thread" then callback else coroutine.create(callback)
			resume(thread, ...)
			return thread
		end,
		defer = function(callback, ...)
			local thread = if type(callback) == "thread" then callback else coroutine.create(callback)
			schedule(0, thread, table.pack(...))
			return thread
		end,
		delay = function(delay: number?, callback, ...)
			local thread = if type(callback) == "thread" then callback else coroutine.create(callback)
			schedule(math.max(delay or 0, 0), thread, table.pack(...))
			return thread
		end,
		wait = function(delay: number?)
			schedule(math.max(delay or 0, FRAME), coroutine.running(), nil, true)
			return coroutine.yield()
		end,
		cancel = function(thread: thread)
			for index = #self._timers, 1, -1 do
				if self._timers[index].thread == thread then
					table.remove(self._timers, index)
				end
			end
			if coroutine.status(thread) == "suspended" then
				coroutine.close(thread)
			end
		end,
	}
	return self
end

-- Runs the earliest timer that is due at or before `limit`. Returns false if none.
function Scheduler:_step(limit: number): boolean
	local best, bestIndex = nil, 0
	for index, timer in self._timers do
		if timer.at <= limit and (not best or timer.at < best.at or (timer.at == best.at and timer.seq < best.seq)) then
			best, bestIndex = timer, index
		end
	end
	if not best then
		return false
	end
	table.remove(self._timers, bestIndex)
	self.now = math.max(self.now, best.at)
	if coroutine.status(best.thread) == "suspended" then
		if best.isWait then
			self._resume(best.thread, self.now - best.start)
		else
			self._resume(best.thread, table.unpack(best.args, 1, best.args.n))
		end
	end
	return true
end

-- Moves the clock forward, running every timer that falls due on the way.
function Scheduler:advance(seconds: number)
	local limit = self.now + seconds
	while self:_step(limit) do
	end
	self.now = limit
end

-- Runs timers in order until `thread` is no longer suspended (used by the runner
-- when a test body itself yields). Returns false if `budget` seconds pass first.
function Scheduler:runUntilResumed(thread: thread, budget: number): boolean
	local limit = self.now + budget
	while coroutine.status(thread) == "suspended" do
		if not self:_step(limit) then
			return false
		end
	end
	return true
end

-- Timers still waiting. Used to detect tasks that outlive what created them.
function Scheduler:pending(): number
	return #self._timers
end

return Scheduler
