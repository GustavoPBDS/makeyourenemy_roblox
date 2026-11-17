-- One Heartbeat for every play of an element kit (Vfx/Wind; meant for the next kits too), instead of one
-- connection per play: connected while something runs, disconnected when the last job ends.
--   local driver = KitDriver.new()
--   local stop = driver.drive(function(dt) ... return true when done end)
--   driver.count() -> jobs running
local RunService = game:GetService("RunService")

local KitDriver = {}

function KitDriver.new()
	local jobs: { (number) -> boolean } = {}
	local connection: RBXScriptConnection? = nil
	local self = {}

	local function disconnectIfIdle()
		if #jobs == 0 and connection then
			connection:Disconnect()
			connection = nil
		end
	end

	local function step(dt: number)
		for index = #jobs, 1, -1 do
			local job = jobs[index]
			if job and job(dt) then
				local at = table.find(jobs, job)
				if at then
					table.remove(jobs, at)
				end
			end
		end
		disconnectIfIdle()
	end

	function self.drive(job: (number) -> boolean): () -> ()
		table.insert(jobs, job)
		if not connection then
			connection = RunService.Heartbeat:Connect(step)
		end
		return function()
			local at = table.find(jobs, job)
			if at then
				table.remove(jobs, at)
			end
			disconnectIfIdle()
		end
	end

	function self.count(): number
		return #jobs
	end

	return self
end

return KitDriver
