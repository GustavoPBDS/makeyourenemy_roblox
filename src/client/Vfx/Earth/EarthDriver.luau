-- Earth kit: ONE Heartbeat for every running play (technique of the Lightning study, measured in the
-- Studio: docs/art-production/lightning/PERFORMANCE.md sections 8 and 9).
--   - priority: the local player's own play first, then the nearest to the camera (every few heartbeats)
--   - detail per play = lowest of size on screen (main rock in pixels), rank in the crowd and device tier;
--     detail 3 is everything the preset draws, so a near, isolated play keeps full quality
--   - outlines (Highlight) only for the first Budget.outlinesMax plays at detail 3
--   - past Budget.updateBudgetMs of Lua in a heartbeat, plays ranked after Budget.keep move one heartbeat later
--   - every rock of every play moves with one Workspace:BulkMoveTo
--   - pooled rocks: idle rocks wait unparented between plays and are destroyed when the last play ends
--   - EARTH_STUDY_COST: one line when the last play of a batch ends (overlap, parts, created / reused,
--     Lua per heartbeat, deferrals, detail mix); also Driver.lastReport
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Presets = require(script.Parent.EarthPresets)
local Rocks = require(script.Parent.EarthRocks)

local MODULE = "EarthKit"
local Budget = Presets.Budget

local Driver = {
	active = {} :: { any },
	lastReport = nil :: { [string]: any }?,
}

local active = Driver.active
local connection: RBXScriptConnection? = nil
local heartbeats = 0
local serial = 0
local dirty = false
local batch: { [string]: any } = {}

local function newBatch()
	batch = {
		peakActive = 0,
		partsPeak = 0,
		created = Rocks.stats.created,
		reused = Rocks.stats.reused,
		samples = {},
		deferred = 0,
		detail = { [0] = 0, [1] = 0, [2] = 0, [3] = 0 },
		outlinesPeak = 0,
	}
	Rocks.stats.reservePeak = 0
end

local function report()
	local samples = batch.samples
	table.sort(samples)
	local p95 = samples[math.max(1, math.ceil(#samples * 0.95))] or 0
	local fields = {
		peakActive = batch.peakActive,
		partsPeak = batch.partsPeak,
		created = Rocks.stats.created - batch.created,
		reused = Rocks.stats.reused - batch.reused,
		reservePeak = Rocks.stats.reservePeak,
		luaMsPerHeartbeat = string.format("p95 %.2f / max %.2f", p95, samples[#samples] or 0),
		deferred = batch.deferred,
		detail = string.format("3:%d 2:%d 1:%d 0:%d", batch.detail[3], batch.detail[2], batch.detail[1], batch.detail[0]),
		outlinesPeak = batch.outlinesPeak,
	}
	Driver.lastReport = fields
	Log.info("EARTH_STUDY_COST", MODULE, fields)
end

local function pixelsPerStud(point: Vector3): (number, number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return math.huge, 0
	end
	local distance = math.max((point - camera.CFrame.Position).Magnitude, 1)
	local viewport = camera.ViewportSize
	local height = if typeof(viewport) == "Vector2" and viewport.Y > 0 then viewport.Y else Budget.viewportFallback
	return height / (2 * math.tan(math.rad(camera.FieldOfView) / 2) * distance), distance
end

local function rank()
	for _, play in active do
		local px, distance = pixelsPerStud(play.focus)
		play.distance = distance
		local size = px * play.scale
		local level = 0
		for candidate = 3, 1, -1 do
			if size >= Budget.lodPixels[candidate] then
				level = candidate
				break
			end
		end
		play.sizeLevel = level
	end
	table.sort(active, function(x, y)
		if x.own ~= y.own then
			return x.own
		end
		if x.distance ~= y.distance then
			return x.distance < y.distance
		end
		return x.serial < y.serial
	end)
	local outlines = 0
	for index, play in active do
		local crowd = 0
		for candidate = 3, 1, -1 do
			if index <= Budget.crowd[candidate] then
				crowd = candidate
				break
			end
		end
		local detail = if play.lod then math.min(play.sizeLevel, crowd, play.tier.detail) else play.tier.detail
		if detail ~= play.detail then
			play:setDetail(detail)
		end
		local outline = play.tier.outline and detail >= 3 and outlines < Budget.outlinesMax
		if outline then
			outlines += 1
		end
		play:setOutline(outline)
	end
	batch.outlinesPeak = math.max(batch.outlinesPeak, outlines)
end

local function finish(play)
	batch.detail[play.detail] += 1
	play:destroy()
end

local function stopDriver()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	Rocks.drain()
	report()
end

local function onHeartbeat(dt: number)
	local started = os.clock()
	heartbeats += 1
	if dirty or heartbeats % Budget.rankEvery == 0 then
		dirty = false
		rank()
	end
	local parts, cframes = {}, {}
	for index, play in table.clone(active) do
		if play.destroyed then
			continue
		end
		if index > Budget.keep and play.waited == 0 and (os.clock() - started) * 1000 > Budget.updateBudgetMs then
			play.waited = dt
			batch.deferred += 1
		else
			play:step(dt + play.waited, parts, cframes)
			play.waited = 0
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local total = 0
	for index = #active, 1, -1 do
		local play = active[index]
		if play.finished then
			table.remove(active, index)
			finish(play)
		else
			total += play.parts
		end
	end
	batch.partsPeak = math.max(batch.partsPeak, total)
	if #batch.samples < Budget.heartbeatSamples then
		table.insert(batch.samples, (os.clock() - started) * 1000)
	end
	if #active == 0 then
		stopDriver()
	end
end

function Driver.add(play)
	if #active == 0 then
		newBatch()
	end
	serial += 1
	play.serial = serial
	table.insert(active, play)
	batch.peakActive = math.max(batch.peakActive, #active)
	dirty = true
	if not connection then
		heartbeats = 0
		connection = RunService.Heartbeat:Connect(onHeartbeat)
	end
	rank() -- the first spawns already use the right detail
end

-- Ends a play now (stop()): everything it made goes away immediately.
function Driver.remove(play)
	local index = table.find(active, play)
	if not index then
		play:destroy()
		return
	end
	table.remove(active, index)
	finish(play)
	if #active == 0 then
		stopDriver()
	end
end

return Driver
