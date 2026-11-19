-- One isolated fake game per test: builds the instance tree described by
-- default.project.json, loads the real modules from src/ with fake globals and
-- offers helpers to drive it (players, remotes, the gate, the clock).
-- Must be run from the project root.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Fake = require("./Fake")
local Scheduler = require("./Scheduler")

local PROJECT_FILE = "default.project.json"
local EPOCH = 1_700_000_000
local SCRIPT_CLASSES = { server = "Script", client = "LocalScript" }

local Vector3, CFrame = roblox.Vector3, roblox.CFrame

-- Fixed test map. Far apart so "in the arena" is never ambiguous.
local MAP = {
	gate = Vector3.new(0, 3, 0),
	hub = Vector3.new(0, 0, -300),
	center = Vector3.new(0, 0, 1000),
	playerSpawn = Vector3.new(0, 0, 1030),
	bossSpawn = Vector3.new(0, 0, 970),
}

-- Everything is read from disk once, up front and on the main thread: Lune's fs
-- calls are asynchronous and must not run inside the coroutines the tests use.
local sources: { [string]: string } = {}
local listings: { [string]: { string } } = {}
local function snapshot(path: string)
	if fs.isFile(path) then
		if string.match(path, "%.luau?$") or string.match(path, "%.json$") then
			sources[path] = fs.readFile(path)
		end
	elseif fs.isDir(path) then
		local entries = fs.readDir(path)
		table.sort(entries)
		listings[path] = entries
		for _, entry in entries do
			snapshot(path .. "/" .. entry)
		end
	end
end

assert(fs.isFile(PROJECT_FILE), "run the tests from the project root (default.project.json not found)")
snapshot(PROJECT_FILE)
local project = serde.decode("json", sources[PROJECT_FILE])
local function snapshotTree(node)
	for key, child in node do
		if key == "$path" then
			snapshot(child)
		elseif type(child) == "table" then
			snapshotTree(child)
		end
	end
end
snapshotTree(project.tree)

-- Extra file outside the Rojo tree (e.g. a tools/ script) that a spec wants to
-- run with env.runFile. Call it while the spec file loads, not inside a test.
local function preload(path: string)
	snapshot(path)
	assert(sources[path], `file not found: {path}`)
end

local function readSource(path: string): string
	return assert(sources[path], `source not loaded: {path}`)
end

local Env = {}
Env.MAP = MAP
Env.preload = preload

-- What several fake servers share: one clock and the DataStores. Pass the same
-- cloud to two T.env({ cloud = cloud }) calls to get two servers of one game.
function Env.newCloud()
	-- clockOffset: seconds added to os.time() by env.jumpClock / env.setTime (shared by all servers of the cloud).
	return { scheduler = Scheduler.new(), dataStores = {}, guids = 0, servers = 0, clockOffset = 0 }
end

function Env.new(options: { cloud: any }?)
	local cloud = (options and options.cloud) or Env.newCloud()
	local scheduler = cloud.scheduler
	local world = Fake.new(scheduler, cloud)
	local Instance = world.Instance
	local game, Workspace, Players = world.game, world.Workspace, world.Players

	local env = {
		scheduler = scheduler,
		world = world,
		game = game,
		output = {}, -- { level = "print" | "warn", text }
		random = { queue = {}, force = nil :: number? }, -- controls every Random created by the code under test
		MAP = MAP,
	}

	---------------------------------------------------------------- tree from the Rojo project
	local function fromPath(path: string, name: string)
		if sources[path] then
			local stem, kind = string.match(name, "^(.-)%.(%a+)%.luau?$")
			if not stem then
				stem = string.match(name, "^(.-)%.luau?$")
			end
			if not stem then
				return nil -- not a script
			end
			local inst = Instance.new(SCRIPT_CLASSES[kind] or "ModuleScript")
			inst.Name = stem
			inst.SourcePath = path
			return inst
		end
		if not listings[path] then
			return nil -- not a script or folder we load
		end
		local init = if sources[path .. "/init.luau"] then path .. "/init.luau" elseif sources[path .. "/init.lua"] then path .. "/init.lua" else nil
		local inst = Instance.new(if init then "ModuleScript" else "Folder")
		inst.Name = name
		inst.SourcePath = init
		for _, entry in listings[path] do
			if not string.match(entry, "^init%.luau?$") then
				local child = fromPath(path .. "/" .. entry, entry)
				if child then
					child.Parent = inst
				end
			end
		end
		return inst
	end

	local function mount(node, inst)
		for key, child in node do
			if string.sub(key, 1, 1) ~= "$" then
				local childInst = inst:FindFirstChild(key)
				if child["$path"] then
					childInst = fromPath(child["$path"], key)
					childInst.Name = key
				elseif not childInst then
					childInst = Instance.new(child["$className"] or key)
					childInst.Name = key
				end
				childInst.Parent = inst
				mount(child, childInst)
			end
		end
	end
	mount(project.tree, game)

	---------------------------------------------------------------- module loader
	local function capture(level: string)
		return function(...)
			local parts = {}
			for index = 1, select("#", ...) do
				parts[index] = tostring((select(index, ...)))
			end
			local text = table.concat(parts, " ")
			table.insert(env.output, { level = level, text = text })
			local logService = game:FindFirstChildOfClass("LogService")
			if logService then -- only exists once something asked for it
				logService.MessageOut:Fire(text, if level == "warn" then roblox.Enum.MessageType.MessageWarning else roblox.Enum.MessageType.MessageOutput)
			end
		end
	end

	local function newRandom()
		local state = 12345
		local function next01(): number
			if env.random.force then
				return env.random.force
			elseif #env.random.queue > 0 then
				return table.remove(env.random.queue, 1)
			end
			state = (state * 48271) % 2147483647
			return state / 2147483647
		end
		local random = {}
		function random:NextNumber(min: number?, max: number?): number
			local value = next01()
			return if min and max then min + value * (max - min) else value
		end
		function random:NextInteger(min: number, max: number): number
			return math.min(max, min + math.floor(next01() * (max - min + 1)))
		end
		return random
	end

	local cache = {}
	local globals
	local function compile(scriptInst)
		local path = scriptInst.SourcePath
		assert(path, `{scriptInst:GetFullName()} has no source file`)
		local scope = table.clone(globals)
		scope.script = scriptInst
		return luau.load(readSource(path), { debugName = path, environment = scope })
	end

	local function requireModule(module)
		if not world.isInstance(module) or module.ClassName ~= "ModuleScript" then
			error(`require: expected a ModuleScript, got {tostring(module)}`, 2)
		end
		local entry = cache[module]
		if entry then
			if entry.loading then
				error(`require: {module:GetFullName()} was required recursively`, 2)
			end
			return entry.value
		end
		entry = { loading = true }
		cache[module] = entry
		local ok, value = pcall(compile(module))
		if not ok then
			cache[module] = nil
			error(value, 0)
		end
		entry.loading = false
		entry.value = value
		return value
	end

	globals = {
		game = game,
		workspace = Workspace,
		Instance = Instance,
		task = scheduler.task,
		os = {
			clock = function()
				return scheduler.now
			end,
			time = function()
				return EPOCH + math.floor(scheduler.now) + cloud.clockOffset
			end,
			date = function()
				return "2023-11-14 22:13:20" -- EPOCH, fixed: reports are compared as text
			end,
		},
		Random = { new = newRandom },
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		Vector3 = Vector3,
		CFrame = CFrame,
		Vector2 = roblox.Vector2,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		-- Datatypes the client VFX use; a plain table stands in when Lune lacks one.
		TweenInfo = roblox.TweenInfo or { new = function(time, ...)
			return { Time = time or 1 }
		end },
		NumberSequence = roblox.NumberSequence or { new = function(...)
			return { ... }
		end },
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint or { new = function(...)
			return { ... }
		end },
		ColorSequence = roblox.ColorSequence or { new = function(...)
			return { ... }
		end },
		ColorSequenceKeypoint = roblox.ColorSequenceKeypoint or { new = function(...)
			return { ... }
		end },
		NumberRange = roblox.NumberRange or { new = function(...)
			return { ... }
		end },
		typeof = function(value: any): string
			if world.isInstance(value) then
				return "Instance"
			elseif type(value) == "table" and value._isConnection == true then
				return "RBXScriptConnection"
			end
			return typeof(value)
		end,
		print = capture("print"),
		warn = capture("warn"),
		require = requireModule,
		_G = {},
	}
	env.globals = globals

	-- Runs a preloaded file (Env.preload) with the same fake globals, like pasting
	-- a script into the Command Bar of this fake game.
	function env.runFile(path: string)
		local scope = table.clone(globals)
		scheduler.task.spawn(luau.load(readSource(path), { debugName = path, environment = scope }))
	end

	-- Finds an instance by dotted path from the DataModel, e.g. "ServerScriptService.Server.Boss".
	function env.find(path: string)
		local node = game
		for name in string.gmatch(path, "[^%.]+") do
			node = node:FindFirstChild(name)
			assert(node, `instance not found: {path} (at {name})`)
		end
		return node
	end

	function env.server(name: string)
		return requireModule(env.find("ServerScriptService.Server." .. name))
	end

	-- Requires any ModuleScript instance of this fake game (e.g. a client module).
	env.require = requireModule

	-- Makes `userId` the local player of a fake client: Players.LocalPlayer, a
	-- PlayerGui and a PlayerScripts.Client copied from StarterPlayerScripts (the
	-- client modules can then be required with env.client). Sets RunService to
	-- answer as a client.
	function env.makeLocalPlayer(userId: number)
		local player = env.addPlayer(userId)
		world.localPlayer = player
		world.config.isClient = true
		local gui = Instance.new("PlayerGui")
		gui.Name = "PlayerGui"
		gui.Parent = player
		local scripts = Instance.new("PlayerScripts")
		scripts.Name = "PlayerScripts"
		scripts.Parent = player
		env.find("StarterPlayer.StarterPlayerScripts.Client"):Clone().Parent = scripts
		return player
	end

	function env.client(name: string)
		assert(world.localPlayer, "call env.makeLocalPlayer first")
		local node = world.localPlayer.PlayerScripts.Client
		for part in string.gmatch(name, "[^%.]+") do
			node = node:FindFirstChild(part)
			assert(node, `client module not found: {name} (at {part})`)
		end
		return requireModule(node)
	end

	-- Advances the clock in frames of `dt`, firing RunService.RenderStepped and then
	-- Heartbeat each frame, as a client frame does (the scheduler alone fires neither).
	-- Nothing on the server listens to RenderStepped.
	function env.tick(seconds: number, dt: number?)
		local step = dt or 1 / 60
		local runService = game:GetService("RunService")
		local heartbeat, render = runService.Heartbeat, runService.RenderStepped
		local passed = 0
		while passed < seconds - 1e-9 do
			render:Fire(step)
			heartbeat:Fire(step)
			scheduler:advance(step)
			passed += step
		end
	end

	function env.shared(name: string)
		return requireModule(env.find("ReplicatedStorage.Shared." .. name))
	end

	-- Replaces a module before anything requires it (isolation of one unit).
	function env.stub(path: string, value: any)
		cache[env.find(path)] = { loading = false, value = value }
	end

	---------------------------------------------------------------- world
	local GameConfig = env.shared("Config.GameConfig")
	env.GameConfig = GameConfig

	local function folderAt(names: { string })
		local node = Workspace
		for _, name in names do
			local child = node:FindFirstChild(name)
			if not child then
				child = Instance.new("Folder")
				child.Name = name
				child.Parent = node
			end
			node = child
		end
		return node
	end

	local function partAt(name: string, position, parent, className: string?)
		local part = Instance.new(className or "Part")
		part.Name = name
		part.Position = position
		part.Parent = parent
		return part
	end

	-- Map pieces the server looks up in Workspace (they are not managed by Rojo).
	-- options.arena = false / options.gate = false leave that piece out.
	function env.buildWorld(options: { arena: boolean?, gate: boolean? }?)
		local spawn = partAt("SpawnLocation", MAP.hub, Workspace, "SpawnLocation")
		spawn.Size = Vector3.new(12, 1, 12)
		if not options or options.gate ~= false then
			local gate = folderAt(GameConfig.Arena.GatePath)
			partAt("Frame", MAP.gate, gate)
		end
		if not options or options.arena ~= false then
			local arena = folderAt(GameConfig.Arena.ArenaPath)
			partAt("Center", MAP.center, arena)
			partAt("PlayerSpawn", MAP.playerSpawn, arena)
			partAt("BossSpawn", MAP.bossSpawn, arena)
		end
	end

	-- Runs Server/Main.server (requires every service and starts the arena).
	function env.startServer()
		scheduler.task.spawn(compile(env.find("ServerScriptService.Server.Main")))
	end

	-- Map + server in one call. options.ai = false replaces BossAI with an inert
	-- stub, for tests about the arena rules where a boss fighting back is noise.
	function env.boot(options: { ai: boolean?, arena: boolean?, gate: boolean? }?)
		if options and options.ai == false then
			env.stub("ServerScriptService.Server.BossAI", {
				new = function()
					return { Destroy = function() end }
				end,
			})
		end
		env.buildWorld(options)
		env.startServer()
	end

	-- Gate + CreateBoss for a player who can get the reservation right now.
	function env.summon(player, itemIds: { string }?, familyId: string?)
		env.pressGate(player)
		return env.invoke("CreateBoss", player, familyId or GameConfig.DefaultFamily, itemIds or { GameConfig.StarterItems[1] })
	end

	-- The Boss object this player may attack (nil unless they are a participant).
	function env.arenaBoss(player)
		return env.server("ArenaService").getBossFor(player)
	end

	-- Puts a skill in one of the player's slots (nil empties it) through the real
	-- remote, waiting out the loadout rate limit first. Fails the test if refused.
	function env.equip(player, slot: number, abilityId: string?)
		env.advance(GameConfig.Skills.EquipCooldown + 0.01)
		local result = env.invoke("EquipSkill", player, slot, abilityId)
		assert(result.ok, `EquipSkill refused: {tostring(result.reason)}`)
	end

	-- Puts the player within basic-attack range of the boss.
	function env.nextToBoss(player)
		local model = env.bossModels()[1]
		env.place(player, model.PrimaryPart.Position + Vector3.new(3, 0, 0))
	end

	---------------------------------------------------------------- players
	function env.spawnCharacter(player, position: any?)
		local old = player.Character
		if old then
			old:Destroy()
		end
		local character = world.makeRig(player.Name)
		character.PrimaryPart = character.HumanoidRootPart
		character:PivotTo(CFrame.new(position or (MAP.hub + Vector3.new(0, 3, 0))))
		character.Parent = Workspace
		player.Character = character
		player.CharacterAdded:Fire(character)
		return character
	end

	function env.addPlayer(userId: number, name: string?)
		local player = Instance.new("Player")
		player.Name = name or ("Player" .. userId)
		player.DisplayName = player.Name
		player.UserId = userId
		player.Parent = Players
		Players.PlayerAdded:Fire(player)
		env.spawnCharacter(player)
		return player
	end

	-- A kicked player leaves like any other. env.kickMessage(player) tells why.
	world.onKick = function(player)
		if player.Parent then
			env.removePlayer(player)
		end
	end

	function env.kickMessage(player): string?
		return player.KickMessage
	end

	function env.removePlayer(player)
		Players.PlayerRemoving:Fire(player)
		if player.Character then
			player.Character:Destroy()
		end
		player:Destroy()
	end

	function env.root(player)
		return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	end

	function env.humanoid(player)
		return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	end

	function env.place(player, position)
		player.Character:PivotTo(CFrame.new(position))
	end

	function env.kill(player)
		env.humanoid(player).Health = 0
	end

	-- Enough health to survive any boss for the length of a test.
	function env.sturdy(player)
		local humanoid = env.humanoid(player)
		humanoid.MaxHealth = 1e6
		humanoid.Health = 1e6
	end

	env.respawn = env.spawnCharacter

	---------------------------------------------------------------- remotes and gate
	function env.remote(name: string)
		return env.find("ReplicatedStorage.Remotes." .. name)
	end

	-- Client -> server RemoteEvent.
	function env.fire(name: string, player, ...)
		env.remote(name).OnServerEvent:Fire(player, ...)
	end

	-- Client -> server RemoteFunction. Yields if the handler yields.
	function env.invoke(name: string, player, ...)
		local handler = env.remote(name).OnServerInvoke
		assert(handler, `RemoteFunction {name} has no OnServerInvoke`)
		return handler(player, ...)
	end

	-- Argument lists the server sent to `player` (or to anyone) through a remote.
	-- `kind` (optional) keeps only calls whose first argument equals it. Each
	-- list also carries `.at`, the virtual time of the call.
	function env.sent(name: string, player: any?, kind: any?): { { any } }
		local list = {}
		for _, call in world.sent do
			if call.remote == name and (player == nil or call.player == player) and (kind == nil or call.args[1] == kind) then
				call.args.at = call.at
				table.insert(list, call.args)
			end
		end
		return list
	end

	function env.clearSent()
		table.clear(world.sent)
	end

	function env.gatePrompt()
		local runtime = Workspace:FindFirstChild(GameConfig.World.RuntimeFolder)
		local part = runtime and runtime:FindFirstChild("BossGatePrompt")
		return part and part:FindFirstChildOfClass("ProximityPrompt")
	end

	-- Moves the player to the gate (unless `stay`) and triggers the prompt.
	function env.pressGate(player, stay: boolean?)
		if not stay then
			env.place(player, MAP.gate + Vector3.new(0, 0, 5))
		end
		env.gatePrompt().Triggered:Fire(player)
	end

	---------------------------------------------------------------- world objects (test fixtures)
	-- An interactive object as a map author would make it: a part with the tag
	-- and its id. `attributes` (optional) are extra attributes of the object.
	function env.questObject(objectId: any, position: any, attributes: { [string]: any }?)
		local part = Instance.new("Part")
		part.Name = "QuestObject_" .. tostring(objectId)
		part.Anchored = true
		part.CFrame = CFrame.new(position)
		part:SetAttribute(GameConfig.Quests.ObjectIdAttribute, objectId)
		for name, value in attributes or {} do
			part:SetAttribute(name, value)
		end
		part.Parent = Workspace
		part:AddTag(GameConfig.Quests.ObjectTag)
		return part
	end

	-- A region: a part whose volume is the place.
	function env.questRegion(regionId: any, position: any, size: any?)
		local part = Instance.new("Part")
		part.Name = "QuestRegion_" .. tostring(regionId)
		part.Anchored = true
		part.Size = size or Vector3.new(20, 20, 20)
		part.CFrame = CFrame.new(position)
		part:SetAttribute(GameConfig.Quests.RegionIdAttribute, regionId)
		part.Parent = Workspace
		part:AddTag(GameConfig.Quests.RegionTag)
		return part
	end

	-- Walks to the object (unless `stay`), waits out the interaction rate limit
	-- and uses its prompt, as pressing E does.
	function env.interact(player, object, stay: boolean?)
		if not stay then
			env.place(player, object.Position + Vector3.new(3, 0, 0))
		end
		env.advance(GameConfig.Quests.InteractCooldown + 0.01)
		local prompt = object:FindFirstChildOfClass("ProximityPrompt")
		assert(prompt, "this object has no prompt: it was not registered by the server")
		prompt.Triggered:Fire(player)
	end

	-- Walks into the region (unless `stay`) and touches it.
	function env.enterRegion(player, region, stay: boolean?)
		if not stay then
			env.place(player, region.Position)
		end
		env.advance(GameConfig.Quests.RegionCooldown + 0.01)
		region.Touched:Fire(env.root(player))
	end

	-- Boss models currently in Workspace.Runtime.Bosses.
	function env.bossModels()
		local runtime = Workspace:FindFirstChild(GameConfig.World.RuntimeFolder)
		local folder = runtime and runtime:FindFirstChild(GameConfig.World.BossesFolder)
		return if folder then folder:GetChildren() else {}
	end

	---------------------------------------------------------------- clock, logs, data
	function env.advance(seconds: number)
		scheduler:advance(seconds)
	end

	-- Moves os.time() forward (or back) without running frames: calendar boundaries
	-- (days, weeks, merchant slots) are tested without waiting. Timers and os.clock
	-- are untouched; call env.advance afterwards to let periodic checks run.
	function env.jumpClock(seconds: number)
		cloud.clockOffset += math.floor(seconds)
	end

	-- Sets os.time() to `unix` (same rules as jumpClock).
	function env.setTime(unix: number)
		cloud.clockOffset += math.floor(unix) - (EPOCH + math.floor(scheduler.now) + cloud.clockOffset)
	end

	-- Captured Log lines carrying this code, e.g. env.logs("REWARD_DUPLICATE_BLOCKED").
	function env.logs(code: string): { string }
		local lines = {}
		for _, entry in env.output do
			if string.find(entry.text, "[" .. code .. "]", 1, true) then
				table.insert(lines, entry.text)
			end
		end
		return lines
	end

	function env.dataStore()
		return game:GetService("DataStoreService"):GetDataStore(GameConfig.Data.StoreName)
	end

	-- Server shutdown: runs every game:BindToClose callback to completion.
	function env.close()
		for _, callback in world.closeCallbacks do
			scheduler.task.spawn(callback)
		end
	end

	-- Unhandled errors from spawned threads so far (and forgets them).
	function env.takeErrors(): { string }
		local errors = scheduler.errors
		scheduler.errors = {}
		return errors
	end

	return env
end

return Env
