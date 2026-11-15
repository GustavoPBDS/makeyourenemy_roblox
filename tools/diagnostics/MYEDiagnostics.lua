-- Make Your Enemy! - runtime diagnostics for Roblox Studio (read-only).
--
-- HOW TO USE (docs/TOOLKIT.md has the full procedure)
--   1. Start a Play test (or a local server with 2+ players).
--   2. Paste this whole file into the Command Bar and press Enter.
--      View set to Server -> server diagnostics. View set to Client -> client diagnostics.
--   3. Play. Then, in the same Command Bar:
--        _G.MYEDiag.report()        full report in the Output
--        _G.MYEDiag.mark("label")   remember the current instance counts
--        _G.MYEDiag.diff()          what grew / shrank since the mark
--        _G.MYEDiag.stop()          remove every listener this script added
--   Pasting it again replaces the previous run.
--
-- SAFETY: creates no instance, changes no property, fires no remote. It only
-- reads, listens to signals and prints. It refuses to run outside Studio, and it
-- lives in the Command Bar, never in the place file: players cannot reach it.
--
-- LIMITS: it sees the game from outside. Connections and tasks inside modules,
-- ArenaService's private state and per-function timings are not visible here;
-- use the MicroProfiler / Script Performance for those (docs/TOOLKIT.md).
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

if not RunService:IsStudio() then
	return
end

local TAG = "[MYE-DIAG]"
local SAMPLE_INTERVAL = 1 -- seconds between cheap samples (Runtime folder, attributes)
local SLOW_FRAME = 1 / 30 -- frames longer than this are counted as slow
local LEFTOVER_AFTER = 10 -- seconds something must linger before it is reported
local TOP_CLASSES = 12
local TOP_LINES = 12
local LEGAL_TRANSITIONS = {
	["IDLE>RESERVED"] = true,
	["RESERVED>IDLE"] = true,
	["RESERVED>STARTING"] = true,
	["STARTING>ACTIVE"] = true,
	["STARTING>IDLE"] = true,
	["ACTIVE>CLEANUP"] = true,
	["CLEANUP>IDLE"] = true,
}

if _G.MYEDiag and _G.MYEDiag.stop then
	_G.MYEDiag.stop()
end

local isServer = RunService:IsServer()
local side = if isServer then "server" else "client"

-- Read-only copy of the config (the Command Bar gets its own copy of the module).
local GameConfig = nil
pcall(function()
	GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
end)
local World = (GameConfig and GameConfig.World) or { RuntimeFolder = "Runtime", BossesFolder = "Bosses", EffectsFolder = "Effects" }
local Arena = (GameConfig and GameConfig.Arena) or { EmptyTimeout = 30, CleanupDelay = 5 }
local DespawnDelay = (GameConfig and GameConfig.Boss and GameConfig.Boss.DespawnDelay) or 3

local D = {
	startedAt = os.clock(),
	running = true,
	connections = {},
	logCodes = {}, -- [level .. " " .. code] = count
	errors = {}, -- [message] = count (errors that did not come from Shared/Log)
	remotes = {}, -- [name] = { total, second, secondCount = { [userId] = n }, peak, peakUser }
	anomalies = {}, -- [code] = { count, first, last, detail }
	conditions = {}, -- [code] = time the condition started being true
	arena = { state = "?", started = 0, ended = {}, illegal = 0 },
	frames = { count = 0, total = 0, max = 0, slow = 0 },
	runtime = { baseline = nil, max = 0 },
	markCounts = nil,
	markLabel = nil,
	markAt = 0,
}

local function say(text)
	print(TAG .. " " .. text)
end

local function elapsed()
	return os.clock() - D.startedAt
end

local function connect(signal, callback)
	table.insert(D.connections, signal:Connect(callback))
end

local function anomaly(code, detail)
	local entry = D.anomalies[code]
	if not entry then
		entry = { count = 0, first = elapsed() }
		D.anomalies[code] = entry
		say("ANOMALY " .. code .. ": " .. detail)
	end
	entry.count += 1
	entry.last = elapsed()
	entry.detail = detail
end

-- Reports `code` only if the condition stays true for `seconds`.
local function lingering(code, isTrue, seconds, detail)
	if not isTrue then
		D.conditions[code] = nil
		return
	end
	D.conditions[code] = D.conditions[code] or os.clock()
	if os.clock() - D.conditions[code] >= seconds then
		anomaly(code, detail)
	end
end

local function sortedPairs(counts, limit)
	local list = {}
	for key, value in counts do
		table.insert(list, { key = key, value = value })
	end
	table.sort(list, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return tostring(a.key) < tostring(b.key)
	end)
	local parts = {}
	for index = 1, math.min(#list, limit or #list) do
		table.insert(parts, tostring(list[index].key) .. " " .. tostring(list[index].value))
	end
	if limit and #list > limit then
		table.insert(parts, "(+" .. (#list - limit) .. " more)")
	end
	return if #parts > 0 then table.concat(parts, ", ") else "none"
end

------------------------------------------------------------------ instances
local function countByClass(root)
	local counts, total = {}, 0
	if root then
		for _, descendant in root:GetDescendants() do
			counts[descendant.ClassName] = (counts[descendant.ClassName] or 0) + 1
			total += 1
		end
	end
	return counts, total
end

local function getRuntime()
	local runtime = workspace:FindFirstChild(World.RuntimeFolder)
	local bosses = runtime and runtime:FindFirstChild(World.BossesFolder)
	local effects = runtime and runtime:FindFirstChild(World.EffectsFolder)
	return runtime, bosses, effects
end

local function getBossModels()
	local _, bosses = getRuntime()
	local list = {}
	if bosses then
		for _, child in bosses:GetChildren() do
			if child:IsA("Model") then
				table.insert(list, child)
			end
		end
	end
	return list
end

------------------------------------------------------------------ periodic sample (cheap)
local function sample()
	local runtime, _, effects = getRuntime()
	local bosses = getBossModels()
	local runtimeCount = if runtime then #runtime:GetDescendants() else 0
	D.runtime.max = math.max(D.runtime.max, runtimeCount)

	local inArena, positions, waiting = 0, {}, 0
	local duplicated = false
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InArena") == true then
			inArena += 1
		end
		local position = player:GetAttribute("QueuePosition")
		if type(position) == "number" and position > 0 then
			duplicated = duplicated or positions[position] ~= nil
			positions[position] = true
			waiting += 1
		end
	end
	local gap = false
	for position = 1, waiting do
		gap = gap or not positions[position]
	end

	local corpse = false
	for _, model in bosses do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		corpse = corpse or (humanoid ~= nil and humanoid.Health <= 0)
	end

	if #bosses > 1 then
		anomaly("MULTIPLE_BOSSES", #bosses .. " boss models in " .. World.RuntimeFolder .. "." .. World.BossesFolder)
	end
	lingering("QUEUE_POSITIONS", duplicated or gap, 3, "QueuePosition attributes are duplicated or have a gap")
	lingering("BOSS_CORPSE_STUCK", corpse, DespawnDelay + 5, "a dead boss model was not removed")
	lingering("ENCOUNTER_NOT_CANCELLED", isServer and #bosses > 0 and not corpse and inArena == 0, Arena.EmptyTimeout + Arena.CleanupDelay + 10, "a boss is alive with nobody in the arena for longer than EmptyTimeout")

	-- With no boss and nobody fighting, Runtime should be back to what it was at rest.
	local atRest = #bosses == 0
	if atRest and not D.runtime.baseline then
		D.runtime.baseline = runtimeCount
	end
	if isServer then
		lingering("RUNTIME_LEFTOVER", atRest and D.runtime.baseline ~= nil and runtimeCount > D.runtime.baseline, LEFTOVER_AFTER, "Workspace." .. World.RuntimeFolder .. " holds " .. runtimeCount .. " instances at rest (baseline " .. tostring(D.runtime.baseline) .. ")")
	else
		local effectCount = if effects then #effects:GetChildren() else 0
		lingering("VFX_LEFTOVER", atRest and effectCount > 0, LEFTOVER_AFTER, effectCount .. " effect instances remain with no boss alive")
	end

	for _, entry in D.remotes do -- close the one-second window of the remote counters
		for userId, amount in entry.secondCount do
			if amount > entry.peak then
				entry.peak, entry.peakUser = amount, userId
			end
		end
		table.clear(entry.secondCount)
	end
end

------------------------------------------------------------------ listeners
connect(LogService.MessageOut, function(message, messageType)
	if string.sub(message, 1, #TAG) == TAG then
		return
	end
	local level, code = string.match(message, "^%[(%u+)%]%[([%u%d_]+)%]")
	if level then
		local key = level .. " " .. code
		D.logCodes[key] = (D.logCodes[key] or 0) + 1
		if code == "ARENA_STATE" then
			local from, to = string.match(message, "from=(%u+) to=(%u+)")
			if from and to then
				D.arena.state = to
				if not LEGAL_TRANSITIONS[from .. ">" .. to] then
					D.arena.illegal += 1
					anomaly("ILLEGAL_TRANSITION", from .. " -> " .. to)
				end
			end
		elseif code == "ARENA_ENCOUNTER_STARTED" then
			D.arena.started += 1
		elseif code == "ARENA_ENCOUNTER_ENDED" then
			local reason = string.match(message, "reason=(%a+)") or "?"
			D.arena.ended[reason] = (D.arena.ended[reason] or 0) + 1
		end
	elseif messageType == Enum.MessageType.MessageError then
		local key = string.sub(message, 1, 160)
		D.errors[key] = (D.errors[key] or 0) + 1
	end
end)

connect(RunService.Heartbeat, function(deltaTime)
	local frames = D.frames
	frames.count += 1
	frames.total += deltaTime
	frames.max = math.max(frames.max, deltaTime)
	if deltaTime > SLOW_FRAME then
		frames.slow += 1
	end
end)

-- One extra listener per RemoteEvent: counts traffic without touching the game's handlers.
local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if remotesFolder then
	for _, remote in remotesFolder:GetChildren() do
		if remote:IsA("RemoteEvent") then
			local entry = { total = 0, secondCount = {}, peak = 0, peakUser = nil }
			D.remotes[remote.Name] = entry
			if isServer then
				connect(remote.OnServerEvent, function(player)
					entry.total += 1
					entry.secondCount[player.UserId] = (entry.secondCount[player.UserId] or 0) + 1
				end)
			else
				connect(remote.OnClientEvent, function()
					entry.total += 1
					entry.secondCount[0] = (entry.secondCount[0] or 0) + 1
				end)
			end
		end
	end
end

task.spawn(function()
	while D.running do
		local ok, problem = pcall(sample)
		if not ok then
			say("sample failed: " .. tostring(problem))
		end
		task.wait(SAMPLE_INTERVAL)
	end
end)

------------------------------------------------------------------ commands
local function mark(label)
	D.markCounts = countByClass(workspace)
	D.markLabel = label or "mark"
	D.markAt = os.clock()
	say("marked '" .. D.markLabel .. "'")
end

local function diff()
	if not D.markCounts then
		say("no mark yet: call _G.MYEDiag.mark(\"label\") first")
		return
	end
	local now = countByClass(workspace)
	local grew, shrank = {}, {}
	for className, amount in now do
		local delta = amount - (D.markCounts[className] or 0)
		if delta > 0 then
			grew[className] = delta
		end
	end
	for className, amount in D.markCounts do
		local delta = (now[className] or 0) - amount
		if delta < 0 then
			shrank[className] = -delta
		end
	end
	say(string.format("since '%s' (%.0f s ago) Workspace grew: %s", D.markLabel, os.clock() - D.markAt, sortedPairs(grew, TOP_CLASSES)))
	say("  and shrank: " .. sortedPairs(shrank, TOP_CLASSES))
end

local function report()
	local seconds = math.max(elapsed(), 1)
	say(string.format("===== %s report, %.0f s observed =====", side, seconds))

	local counts, total = countByClass(workspace)
	local runtime = getRuntime()
	local bosses = getBossModels()
	say(string.format("instances: Workspace %d | %s %d now, %d peak, %s at rest | bosses %d | players %d", total, World.RuntimeFolder, if runtime then #runtime:GetDescendants() else 0, D.runtime.max, tostring(D.runtime.baseline), #bosses, #Players:GetPlayers()))
	say("top classes: " .. sortedPairs(counts, TOP_CLASSES))
	if runtime then
		say(World.RuntimeFolder .. " by class: " .. sortedPairs((countByClass(runtime)), TOP_CLASSES))
	end
	if D.markCounts then
		diff()
	end

	if isServer then
		local inArena, waiting = 0, 0
		for _, player in Players:GetPlayers() do
			inArena += if player:GetAttribute("InArena") == true then 1 else 0
			waiting += if (player:GetAttribute("QueuePosition") or 0) > 0 then 1 else 0
		end
		local ended = 0
		for _, amount in D.arena.ended do
			ended += amount
		end
		say(string.format("arena: last logged state %s | encounters started %d, ended %d (%s) | open now %d | in arena %d | in queue %d", D.arena.state, D.arena.started, ended, sortedPairs(D.arena.ended), D.arena.started - ended, inArena, waiting))
		for _, model in bosses do
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				say(string.format("  boss %s: %.0f / %.0f hp, encounter %s", model.Name, humanoid.Health, humanoid.MaxHealth, tostring(model:GetAttribute("EncounterId"))))
			end
		end
		say("  (state comes from DEBUG logs: needs GameConfig.DevMode = true; identical lines within 5 s are not logged)")
	end

	local lines = {}
	for code, entry in D.anomalies do
		table.insert(lines, string.format("%s x%d (first %.0f s, last %.0f s): %s", code, entry.count, entry.first, entry.last, entry.detail))
	end
	table.sort(lines)
	say("anomalies: " .. (if #lines == 0 then "none" else ""))
	for _, line in lines do
		say("  " .. line)
	end

	say("remote events " .. (if isServer then "received from clients" else "received from the server") .. ":")
	local names = {}
	for name in D.remotes do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local entry = D.remotes[name]
		if entry.total > 0 then
			say(string.format("  %-12s %6d total, %.2f/s average, peak %d/s%s", name, entry.total, entry.total / seconds, entry.peak, if isServer and entry.peakUser then " by user " .. tostring(entry.peakUser) else ""))
		end
	end
	say("  (RemoteFunctions and traffic in the other direction are not visible from this side)")

	say("log codes: " .. sortedPairs(D.logCodes, TOP_LINES))
	local errors = {}
	for message, amount in D.errors do
		table.insert(errors, { message = message, amount = amount })
	end
	table.sort(errors, function(a, b)
		return a.amount > b.amount
	end)
	say("script errors (not from Shared/Log): " .. (if #errors == 0 then "none" else ""))
	for index = 1, math.min(#errors, TOP_LINES) do
		say(string.format("  x%d %s", errors[index].amount, errors[index].message))
	end

	local frames = D.frames
	if frames.count > 0 then
		say(string.format("frames: %.1f ms average, %.1f ms worst, %d slower than %.0f ms (%.2f%%)", frames.total / frames.count * 1000, frames.max * 1000, frames.slow, SLOW_FRAME * 1000, frames.slow / frames.count * 100))
	end
	local okMemory, memory = pcall(function()
		return Stats:GetTotalMemoryUsageMb()
	end)
	local okInstances, instanceCount = pcall(function()
		return Stats.InstanceCount
	end)
	say(string.format("memory: %s MB total | engine instance count: %s", if okMemory then string.format("%.0f", memory) else "?", if okInstances then tostring(instanceCount) else "?"))
	say("not visible from here: connections/tasks inside modules, ArenaService internals, per-function time -> MicroProfiler, Script Performance (docs/TOOLKIT.md)")
end

local function stop()
	D.running = false
	for _, connection in D.connections do
		connection:Disconnect()
	end
	table.clear(D.connections)
	say("stopped")
end

_G.MYEDiag = { report = report, mark = mark, diff = diff, stop = stop, data = D }
say(side .. " diagnostics running. Commands: _G.MYEDiag.report()  .mark(\"label\")  .diff()  .stop()")
