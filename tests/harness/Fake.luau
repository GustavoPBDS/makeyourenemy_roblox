-- A small fake of the Roblox API: just enough Instance / service behaviour for
-- the server modules in src/ to run unmodified under Lune.
--
-- What is faithful: the instance tree, Destroy (fires Destroying, disconnects,
-- locks Parent), Clone, attributes, signals, Humanoid health/death, part and
-- model CFrames, remotes (calls are recorded), DataStore (in memory, with
-- failure / latency / conflict injection and a "can this be stored" check).
-- What is NOT simulated: physics, movement, replication, streaming, animation,
-- rendering. Reading a property that does not exist returns nil instead of
-- raising, so a misspelled property name is not caught here.
local roblox = require("@lune/roblox")

local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local SUPER = {
	Part = "BasePart",
	MeshPart = "BasePart",
	WedgePart = "BasePart",
	SpawnLocation = "Part",
	BasePart = "PVInstance",
	Model = "PVInstance",
	ModuleScript = "LuaSourceContainer",
	Script = "LuaSourceContainer",
	LocalScript = "LuaSourceContainer",
	TextButton = "GuiButton",
	ImageButton = "GuiButton",
	GuiButton = "GuiObject",
	TextBox = "GuiObject",
	TextLabel = "GuiObject",
	ImageLabel = "GuiObject",
	Frame = "GuiObject",
	ScrollingFrame = "GuiObject",
}

local EVENTS = {
	Instance = { "Destroying", "ChildAdded", "ChildRemoved" },
	Humanoid = { "Died", "HealthChanged", "Running", "MoveToFinished" },
	Players = { "PlayerAdded", "PlayerRemoving" },
	Player = { "CharacterAdded", "CharacterRemoving" },
	ProximityPrompt = { "Triggered" },
	RemoteEvent = { "OnServerEvent", "OnClientEvent" },
	BasePart = { "Touched" },
	RunService = { "Heartbeat", "Stepped", "RenderStepped" },
	LogService = { "MessageOut" },
	GuiButton = { "MouseButton1Click", "Activated" },
	TextBox = { "FocusLost" },
	UserInputService = { "InputBegan", "InputEnded" },
}

local DEFAULTS = {
	BasePart = function()
		return { CFrame = CFrame.identity, Position = Vector3.zero, Size = Vector3.new(4, 1, 2), Anchored = false, AssemblyLinearVelocity = Vector3.zero, Transparency = 0 }
	end,
	Humanoid = function()
		return { Health = 100, MaxHealth = 100, WalkSpeed = 16, MoveDirection = Vector3.zero }
	end,
	Attachment = function()
		return { CFrame = CFrame.identity }
	end,
	Player = function()
		return { UserId = 0, DisplayName = "Player" }
	end,
	-- Client-side things the VFX modules and the VFX Lab touch (values as Roblox's defaults).
	Lighting = function()
		return { ClockTime = 14, Brightness = 2, FogStart = 0, FogEnd = 100000, GlobalShadows = true, EnvironmentDiffuseScale = 1, EnvironmentSpecularScale = 1 }
	end,
	Camera = function()
		return { CFrame = CFrame.identity, FieldOfView = 70, CameraType = roblox.Enum.CameraType.Custom }
	end,
	ParticleEmitter = function()
		return { Enabled = true, Texture = "rbxasset://textures/particles/sparkles_main.dds", Rate = 20, TimeScale = 1, Lifetime = roblox.NumberRange.new(5, 10) }
	end,
	Beam = function()
		return { Enabled = true, Texture = "" }
	end,
	Trail = function()
		return { Enabled = true, Texture = "", Lifetime = 2 }
	end,
	MeshPart = function()
		return { MeshId = "", TextureID = "" }
	end,
	GuiObject = function()
		return { Visible = true, Text = "" }
	end,
	ScreenGui = function()
		return { Enabled = true }
	end,
}

local function classChain(className: string): { string }
	local chain = {}
	local current: string? = className
	while current do
		table.insert(chain, current)
		current = SUPER[current]
	end
	table.insert(chain, "Instance")
	return chain
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

-- Mirrors what a real DataStore refuses to save.
local function assertStorable(value: any, path: string)
	local kind = type(value)
	if kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			error(`fake DataStore: cannot store non-finite number at {path}`, 0)
		end
	elseif kind == "table" then
		local count, arrayLike = 0, true
		for key in value do
			count += 1
			if type(key) ~= "string" then
				arrayLike = arrayLike and type(key) == "number"
				if type(key) ~= "number" then
					error(`fake DataStore: invalid key type {type(key)} at {path}`, 0)
				end
			else
				arrayLike = false
			end
		end
		if arrayLike and count ~= #value then
			error(`fake DataStore: array with holes at {path}`, 0)
		end
		for key, item in value do
			if not arrayLike and type(key) ~= "string" then
				error(`fake DataStore: mixed table keys at {path}`, 0)
			end
			assertStorable(item, `{path}.{tostring(key)}`)
		end
	elseif kind ~= "string" and kind ~= "boolean" and kind ~= "nil" then
		error(`fake DataStore: cannot store {kind} at {path}`, 0)
	end
end

local Fake = {}

-- `cloud` is what several fake servers share: the DataStores and a GUID counter
-- (see Env.newCloud). Each Fake.new is one server.
function Fake.new(scheduler, cloud)
	local task = scheduler.task
	local world = {
		task = task,
		connections = 0, -- live signal connections (leak checks)
		sent = {}, -- server -> client remote calls: { remote, player, args, at }
		closeCallbacks = {}, -- game:BindToClose
		storeViews = {}, -- this server's view of each shared DataStore
		dataStores = cloud.dataStores,
		config = {
			isStudio = false,
			isClient = false, -- true: RunService answers as a client (set by Env.makeLocalPlayer)
			memoryMb = 100, -- what Stats:GetTotalMemoryUsageMb returns
			failAssets = nil, -- { [contentId] = true } ids ContentProvider:PreloadAsync reports as failed
			streamDelay = 0, -- seconds Player:RequestStreamAroundAsync yields
			rigDelay = 0, -- seconds Players:CreateHumanoidModelFromDescription yields
			rigFails = false,
			dataBudget = 1000, -- what DataStoreService:GetRequestBudgetForRequestType returns
			dataOutage = false, -- true: this server's DataStore requests fail (others keep working)
			raycast = nil :: ((origin: any, direction: any, params: any) -> any)?,
		},
	}
	local records = setmetatable({}, { __mode = "k" })
	local meta = {}

	------------------------------------------------------------------ signals
	local Signal = {}
	Signal.__index = Signal

	local function newSignal()
		return setmetatable({ _handlers = {} }, Signal)
	end

	function Signal:Connect(callback)
		local handlers = self._handlers
		local connection = { Connected = true, _callback = callback, _isConnection = true } -- typeof() = "RBXScriptConnection" (Env)
		function connection:Disconnect()
			if connection.Connected then
				connection.Connected = false
				local index = table.find(handlers, connection)
				if index then
					table.remove(handlers, index)
				end
				world.connections -= 1
			end
		end
		table.insert(handlers, connection)
		world.connections += 1
		return connection
	end

	function Signal:Once(callback)
		local connection
		connection = self:Connect(function(...)
			connection:Disconnect()
			callback(...)
		end)
		return connection
	end

	-- Each handler runs in its own thread, like Roblox's immediate signal mode.
	function Signal:Fire(...)
		for _, connection in table.clone(self._handlers) do
			if connection.Connected then
				task.spawn(connection._callback, ...)
			end
		end
	end

	function Signal:DisconnectAll()
		for _, connection in table.clone(self._handlers) do
			connection:Disconnect()
		end
	end

	world.newSignal = newSignal

	------------------------------------------------------------------ instances
	local methods, getters, setters = {}, {}, {}

	local function lookup(tableByClass, record, key)
		for _, className in record.chain do
			local group = tableByClass[className]
			if group and group[key] ~= nil then
				return group[key]
			end
		end
		return nil
	end

	local function isEvent(record, key): boolean
		for _, className in record.chain do
			local list = EVENTS[className]
			if list and table.find(list, key) then
				return true
			end
		end
		return false
	end

	local function getSignal(record, key)
		local signal = record.signals[key]
		if not signal then
			signal = newSignal()
			record.signals[key] = signal
		end
		return signal
	end

	local function fireIfExists(record, key, ...)
		local signal = record.signals[key]
		if signal then
			signal:Fire(...)
		end
	end

	local function setParent(inst, record, parent, force: boolean?)
		if record.destroyed and not force then
			error(`The Parent property of {record.props.Name} is locked (the instance was destroyed)`, 3)
		end
		local old = record.parent
		if old == parent then
			return
		end
		if old then
			local siblings = records[old].children
			local index = table.find(siblings, inst)
			if index then
				table.remove(siblings, index)
			end
			fireIfExists(records[old], "ChildRemoved", inst)
		end
		record.parent = parent
		if parent then
			table.insert(records[parent].children, inst)
			fireIfExists(records[parent], "ChildAdded", inst)
		end
	end

	meta.__index = function(inst, key)
		local record = records[inst]
		if key == "ClassName" then
			return record.class
		elseif key == "Parent" then
			return record.parent
		end
		local getter = lookup(getters, record, key)
		if getter then
			return getter(inst, record)
		end
		local value = record.props[key]
		if value ~= nil then
			return value
		end
		local method = lookup(methods, record, key)
		if method then
			return method
		end
		if record.signals[key] or isEvent(record, key) then
			return getSignal(record, key)
		end
		for _, child in record.children do
			if records[child].props.Name == key then
				return child
			end
		end
		return nil
	end

	meta.__newindex = function(inst, key, value)
		local record = records[inst]
		if key == "Parent" then
			setParent(inst, record, value)
			return
		end
		local setter = lookup(setters, record, key)
		if setter then
			setter(inst, record, value)
		else
			record.props[key] = value
		end
		local changed = record.propSignals[key]
		if changed then
			changed:Fire()
		end
	end

	meta.__tostring = function(inst)
		return records[inst].props.Name
	end

	local function isInstance(value: any): boolean
		return type(value) == "table" and records[value] ~= nil
	end

	local function create(className: string, parent: any?)
		local chain = classChain(className)
		local record = {
			class = className,
			chain = chain,
			props = { Name = className },
			children = {},
			signals = {},
			propSignals = {},
			attributeSignals = {},
			attributes = {},
			parent = nil,
			destroyed = false,
		}
		for index = #chain, 1, -1 do
			local defaults = DEFAULTS[chain[index]]
			if defaults then
				for key, value in defaults() do
					record.props[key] = value
				end
			end
		end
		local inst = setmetatable({}, meta)
		records[inst] = record
		if parent then
			setParent(inst, record, parent)
		end
		return inst
	end

	local function isA(inst, className: string): boolean
		return table.find(records[inst].chain, className) ~= nil
	end

	local function collectDescendants(inst, into)
		for _, child in records[inst].children do
			table.insert(into, child)
			collectDescendants(child, into)
		end
		return into
	end

	local function findFirst(inst, recursive: boolean?, predicate)
		for _, child in records[inst].children do
			if predicate(child) then
				return child
			end
		end
		if recursive then
			for _, child in records[inst].children do
				local found = findFirst(child, true, predicate)
				if found then
					return found
				end
			end
		end
		return nil
	end

	-- Tags (CollectionService). Simplification: the "instance added" signal fires
	-- when the tag is added, so tests parent an instance first and tag it after.
	local tagged: { [string]: { any } } = {}
	local tagSignals: { [string]: any } = {}

	methods.CollectionService = {
		GetTagged = function(_, tag: string)
			local list = {}
			for _, inst in tagged[tag] or {} do
				if not records[inst].destroyed and inst:IsDescendantOf(world.game) then
					table.insert(list, inst)
				end
			end
			return list
		end,
		GetInstanceAddedSignal = function(_, tag: string)
			tagSignals[tag] = tagSignals[tag] or newSignal()
			return tagSignals[tag]
		end,
	}

	methods.Instance = {
		IsA = isA,
		AddTag = function(inst, tag: string)
			local record = records[inst]
			record.tags = record.tags or {}
			if not record.tags[tag] then
				record.tags[tag] = true
				tagged[tag] = tagged[tag] or {}
				table.insert(tagged[tag], inst)
				if tagSignals[tag] then
					tagSignals[tag]:Fire(inst)
				end
			end
		end,
		RemoveTag = function(inst, tag: string)
			local record = records[inst]
			if record.tags and record.tags[tag] then
				record.tags[tag] = nil
				table.remove(tagged[tag], table.find(tagged[tag], inst))
			end
		end,
		HasTag = function(inst, tag: string)
			local tags = records[inst].tags
			return tags ~= nil and tags[tag] == true
		end,
		GetChildren = function(inst)
			return table.clone(records[inst].children)
		end,
		GetDescendants = function(inst)
			return collectDescendants(inst, {})
		end,
		FindFirstChild = function(inst, name: string, recursive: boolean?)
			return findFirst(inst, recursive, function(child)
				return records[child].props.Name == name
			end)
		end,
		FindFirstChildOfClass = function(inst, className: string)
			return findFirst(inst, false, function(child)
				return records[child].class == className
			end)
		end,
		FindFirstChildWhichIsA = function(inst, className: string, recursive: boolean?)
			return findFirst(inst, recursive, function(child)
				return isA(child, className)
			end)
		end,
		-- Polls on the virtual clock. Returns nil after `timeout` (default 5 s).
		WaitForChild = function(inst, name: string, timeout: number?)
			local deadline = scheduler.now + (timeout or 5)
			while true do
				local child = inst:FindFirstChild(name)
				if child or scheduler.now >= deadline then
					return child
				end
				task.wait(0.05)
			end
		end,
		IsDescendantOf = function(inst, ancestor)
			local current = records[inst].parent
			while current do
				if current == ancestor then
					return true
				end
				current = records[current].parent
			end
			return false
		end,
		GetFullName = function(inst)
			local names = {}
			local current = inst
			while current and records[current].class ~= "DataModel" do
				table.insert(names, 1, records[current].props.Name)
				current = records[current].parent
			end
			return table.concat(names, ".")
		end,
		SetAttribute = function(inst, name: string, value: any)
			local record = records[inst]
			if record.attributes[name] ~= value then
				record.attributes[name] = value
				record.attributeWrites = (record.attributeWrites or 0) + 1
				local signal = record.attributeSignals[name]
				if signal then
					signal:Fire()
				end
			end
		end,
		GetAttribute = function(inst, name: string)
			return records[inst].attributes[name]
		end,
		GetAttributes = function(inst)
			return table.clone(records[inst].attributes)
		end,
		GetAttributeChangedSignal = function(inst, name: string)
			local record = records[inst]
			record.attributeSignals[name] = record.attributeSignals[name] or newSignal()
			return record.attributeSignals[name]
		end,
		GetPropertyChangedSignal = function(inst, name: string)
			local record = records[inst]
			record.propSignals[name] = record.propSignals[name] or newSignal()
			return record.propSignals[name]
		end,
		Destroy = function(inst)
			local record = records[inst]
			if record.destroyed then
				return
			end
			fireIfExists(record, "Destroying")
			record.destroyed = true
			setParent(inst, record, nil, true)
			for _, child in table.clone(record.children) do
				child:Destroy()
			end
			for _, group in { record.signals, record.propSignals, record.attributeSignals } do
				for _, signal in group do
					signal:DisconnectAll()
				end
			end
		end,
		Clone = function(inst)
			local map = {}
			local function copy(source, parent)
				local sourceRecord = records[source]
				local clone = create(sourceRecord.class, nil)
				local cloneRecord = records[clone]
				for key, value in sourceRecord.props do
					cloneRecord.props[key] = value
				end
				cloneRecord.attributes = table.clone(sourceRecord.attributes)
				map[source] = clone
				for _, child in sourceRecord.children do
					copy(child, clone)
				end
				if parent then
					setParent(clone, cloneRecord, parent)
				end
				return clone
			end
			local root = copy(inst, nil)
			for _, clone in map do -- references inside the copied tree follow the copy
				local props = records[clone].props
				for key, value in props do
					if map[value] then
						props[key] = map[value]
					end
				end
			end
			return root
		end,
	}

	setters.BasePart = {
		CFrame = function(_, record, value)
			record.props.CFrame = value
			record.props.Position = value.Position
		end,
		Position = function(_, record, value)
			record.props.Position = value
			record.props.CFrame = CFrame.new(value) * record.props.CFrame.Rotation
		end,
	}
	-- As in Roblox, an attachment's Position and CFrame are one value.
	setters.Attachment = {
		CFrame = function(_, record, value)
			record.props.CFrame = value
			record.props.Position = value.Position
		end,
		Position = function(_, record, value)
			record.props.Position = value
			record.props.CFrame = CFrame.new(value) * (record.props.CFrame or CFrame.identity).Rotation
		end,
	}
	-- Emit only counts: no particle is simulated.
	methods.ParticleEmitter = {
		Emit = function(inst, count: number?)
			local record = records[inst]
			record.props.Emitted = (record.props.Emitted or 0) + (count or 1)
		end,
	}

	methods.BasePart = {
		SetNetworkOwner = function() end,
	}

	getters.Attachment = {
		WorldCFrame = function(_, record)
			local parent = record.parent
			return (if parent then parent.CFrame else CFrame.identity) * record.props.CFrame
		end,
	}

	local function getPivot(inst)
		local root = records[inst].props.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
		return if root then root.CFrame else CFrame.identity
	end
	methods.Model = {
		GetPivot = getPivot,
		PivotTo = function(inst, target)
			local inverse = getPivot(inst):Inverse()
			for _, descendant in collectDescendants(inst, {}) do
				if isA(descendant, "BasePart") then
					descendant.CFrame = target * (inverse * descendant.CFrame)
				end
			end
		end,
		-- Fixed-size box around the pivot; override with the BoundsSize property.
		GetBoundingBox = function(inst)
			return getPivot(inst), records[inst].props.BoundsSize or Vector3.new(4, 6, 2)
		end,
		GetScale = function(inst)
			return records[inst].props.Scale or 1
		end,
		ScaleTo = function(inst, scale: number)
			records[inst].props.Scale = scale
		end,
	}

	setters.Humanoid = {
		Health = function(_, record, value)
			local old = record.props.Health
			value = math.clamp(value, 0, record.props.MaxHealth)
			record.props.Health = value
			if value ~= old then
				fireIfExists(record, "HealthChanged", value)
			end
			if value <= 0 and not record.dead then
				record.dead = true
				fireIfExists(record, "Died")
			end
		end,
		MaxHealth = function(inst, record, value)
			record.props.MaxHealth = value
			if record.props.Health > value then
				inst.Health = value
			end
		end,
	}
	methods.Humanoid = {
		TakeDamage = function(inst, amount: number)
			inst.Health = inst.Health - amount
		end,
		MoveTo = function(inst, position)
			local record = records[inst]
			record.props.LastMoveTo = position
			record.props.MoveToCount = (record.props.MoveToCount or 0) + 1
		end,
	}

	methods.Animator = {
		LoadAnimation = function()
			local track = { IsPlaying = false }
			function track:Play()
				track.IsPlaying = true
			end
			function track:Stop()
				track.IsPlaying = false
			end
			return track
		end,
	}

	methods.RemoteEvent = {
		FireClient = function(inst, player, ...)
			table.insert(world.sent, { remote = records[inst].props.Name, player = player, args = table.pack(...), at = scheduler.now })
		end,
		FireAllClients = function(inst, ...)
			for _, player in world.Players:GetPlayers() do
				table.insert(world.sent, { remote = records[inst].props.Name, player = player, args = table.pack(...), at = scheduler.now, broadcast = true })
			end
		end,
	}

	methods.Player = {
		RequestStreamAroundAsync = function()
			if world.config.streamDelay > 0 then
				task.wait(world.config.streamDelay)
			end
		end,
		-- Records the message; the player leaves on the next scheduler step.
		Kick = function(inst, message: string?)
			if records[inst].props.KickMessage == nil then
				records[inst].props.KickMessage = message or ""
				if world.onKick then
					task.defer(world.onKick, inst)
				end
			end
		end,
	}

	-- A plain R15-shaped rig: what Boss needs (Humanoid, root, a joint) plus the
	-- parts the accessory slots look for.
	function world.makeRig(name: string?)
		local model = create("Model")
		model.Name = name or "Rig"
		local root = create("Part", model)
		root.Name = "HumanoidRootPart"
		for _, partName in { "Head", "UpperTorso", "RightLowerArm", "LeftLowerArm", "RightLowerLeg", "LeftLowerLeg" } do
			local part = create("Part", model)
			part.Name = partName
		end
		create("Motor6D", model.UpperTorso).Name = "Waist"
		create("Humanoid", model)
		return model
	end

	-- World placement of an attachment: its parent part's CFrame times its own.
	local function attachmentWorld(inst, record)
		local parent = record.parent
		local base = if parent and records[parent] and parent.CFrame then parent.CFrame else CFrame.identity
		return base * (record.props.CFrame or CFrame.identity)
	end
	getters.Attachment = {
		WorldCFrame = attachmentWorld,
		WorldPosition = function(inst, record)
			return attachmentWorld(inst, record).Position
		end,
	}

	getters.Players = {
		LocalPlayer = function()
			return world.localPlayer
		end,
	}
	methods.Players = {
		GetPlayers = function(inst)
			local list = {}
			for _, child in records[inst].children do
				if records[child].class == "Player" then
					table.insert(list, child)
				end
			end
			return list
		end,
		GetPlayerFromCharacter = function(inst, character)
			for _, player in inst:GetPlayers() do
				if character ~= nil and player.Character == character then
					return player
				end
			end
			return nil
		end,
		GetPlayerByUserId = function(inst, userId: number)
			for _, player in inst:GetPlayers() do
				if player.UserId == userId then
					return player
				end
			end
			return nil
		end,
		CreateHumanoidModelFromDescription = function()
			if world.config.rigDelay > 0 then
				task.wait(world.config.rigDelay)
			end
			if world.config.rigFails then
				error("fake Players: CreateHumanoidModelFromDescription failed", 0)
			end
			return world.makeRig("Placeholder")
		end,
	}

	methods.Workspace = {
		Raycast = function(_, origin, direction, params)
			return if world.config.raycast then world.config.raycast(origin, direction, params) else nil
		end,
		BulkMoveTo = function(_, parts, cframes)
			for index, part in parts do
				part.CFrame = cframes[index]
			end
		end,
	}

	methods.RunService = {
		IsStudio = function()
			return world.config.isStudio
		end,
		IsServer = function()
			return not world.config.isClient
		end,
		IsClient = function()
			return world.config.isClient
		end,
		IsRunning = function()
			return true
		end,
		IsEdit = function()
			return false
		end,
	}

	-- Tweens jump to their goal when their time is up (no interpolation is simulated).
	methods.TweenService = {
		Create = function(_, inst, info, goals)
			local tween = { PlaybackState = "Begin", Completed = newSignal() }
			local thread = nil
			function tween:Play()
				tween.PlaybackState = "Playing"
				thread = task.delay((type(info) == "table" and info.Time) or 1, function()
					if not records[inst].destroyed then
						for key, value in goals do
							inst[key] = value
						end
					end
					tween.PlaybackState = "Completed"
					tween.Completed:Fire("Completed")
				end)
			end
			function tween:Cancel()
				if thread then
					task.cancel(thread)
				end
				tween.PlaybackState = "Cancelled"
			end
			tween.Destroy = tween.Cancel
			return tween
		end,
	}

	methods.Debris = {
		AddItem = function(_, inst, lifetime: number?)
			task.delay(lifetime or 10, function()
				if not records[inst].destroyed then
					inst:Destroy()
				end
			end)
		end,
	}

	methods.Stats = {
		GetTotalMemoryUsageMb = function()
			return world.config.memoryMb
		end,
		GetMemoryUsageMbForTag = function()
			return 1
		end,
	}
	getters.Stats = {
		InstanceCount = function()
			return #collectDescendants(world.game, {})
		end,
	}

	-- Every asset "loads" except the ids listed in world.config.failAssets.
	methods.ContentProvider = {
		PreloadAsync = function(_, list, callback)
			local Enum = roblox.Enum
			for _, item in list do
				local id = if isInstance(item) then (item.Texture or item.MeshId or item.Image or item.TextureID or "") else tostring(item)
				if callback then
					local fails = world.config.failAssets and world.config.failAssets[id]
					callback(id, if fails then Enum.AssetFetchStatus.Failure else Enum.AssetFetchStatus.Success)
				end
			end
		end,
	}

	methods.TextBox = {
		CaptureFocus = function() end,
		ReleaseFocus = function() end,
	}

	methods.UserInputService = {
		GetMouseLocation = function()
			return roblox.Vector2.new(0, 0)
		end,
	}

	getters.Workspace = {
		CurrentCamera = function()
			return world.camera
		end,
	}

	-- In-memory DataStore. Per store: `data`, `calls`, `latency` (seconds each call
	-- yields), `failures` (next N calls raise), `failing` (every call raises),
	-- `beforeWrite(key)` (runs after the transform; returning true means "someone
	-- else wrote meanwhile", so the transform runs again, like a real conflict).
	local function newStore()
		-- `ghostFailures`: the next N UpdateAsync calls DO write and then raise, as a
		-- real failed request may ("a failed write doesn't guarantee it didn't occur").
		-- `writes` counts values actually stored; `userIds[key]` is what the last write tagged.
		local store = { data = {}, calls = { GetAsync = 0, UpdateAsync = 0 }, writes = 0, userIds = {}, latency = 0, failures = 0, ghostFailures = 0, failing = false, beforeWrite = nil }
		local function gate(method: string)
			store.calls[method] += 1
			if store.latency > 0 then
				task.wait(store.latency)
			end
			if store.failing or store.failures > 0 then
				store.failures = math.max(0, store.failures - 1)
				-- `failing` may be the message itself, e.g. a real DataStore error code
				error(if type(store.failing) == "string" then store.failing else `fake DataStore: {method} failed`, 0)
			end
		end
		function store:GetAsync(key: string)
			gate("GetAsync")
			return deepCopy(store.data[key])
		end
		function store:UpdateAsync(key: string, transform)
			gate("UpdateAsync")
			local keyInfo = { Version = tostring(store.writes) }
			local value, userIds = transform(deepCopy(store.data[key]), keyInfo)
			if store.beforeWrite and store.beforeWrite(key) then
				value, userIds = transform(deepCopy(store.data[key]), keyInfo)
			end
			if value ~= nil then
				assertStorable(value, key)
				store.data[key] = deepCopy(value)
				store.userIds[key] = userIds
				store.writes += 1
			end
			if store.ghostFailures > 0 then
				store.ghostFailures -= 1
				error("fake DataStore: UpdateAsync failed after writing", 0)
			end
			return value, keyInfo
		end
		return store
	end

	methods.DataStoreService = {
		-- Returns this server's view of the shared store: same data and settings
		-- (fields read and write through), but requests from THIS server fail
		-- while world.config.dataOutage is true. The other servers are unaffected.
		GetDataStore = function(_, name: string)
			world.dataStores[name] = world.dataStores[name] or newStore()
			local shared = world.dataStores[name]
			world.storeViews[name] = world.storeViews[name]
				or setmetatable({
					UpdateAsync = function(_, key: string, transform)
						if world.config.dataOutage then
							shared.calls.UpdateAsync += 1
							error("fake DataStore: this server cannot reach the DataStore", 0)
						end
						return shared:UpdateAsync(key, transform)
					end,
					GetAsync = function(_, key: string)
						if world.config.dataOutage then
							error("fake DataStore: this server cannot reach the DataStore", 0)
						end
						return shared:GetAsync(key)
					end,
				}, { __index = shared, __newindex = shared })
			return world.storeViews[name]
		end,
		GetRequestBudgetForRequestType = function()
			return world.config.dataBudget
		end,
	}

	methods.HttpService = {
		GenerateGUID = function()
			cloud.guids += 1
			return string.format("FAKE-GUID-%06d", cloud.guids)
		end,
	}

	methods.DataModel = {
		GetService = function(inst, name: string)
			local service = inst:FindFirstChildOfClass(name)
			if not service then
				service = create(name, inst)
				service.Name = name
			end
			return service
		end,
		BindToClose = function(_, callback)
			table.insert(world.closeCallbacks, callback)
		end,
	}

	------------------------------------------------------------------ data model
	local game = create("DataModel")
	game.Name = "game"
	cloud.servers += 1
	game.JobId = "fake-server-" .. cloud.servers
	game.PlaceId = 1
	for _, name in { "Workspace", "Players", "ReplicatedStorage", "ServerStorage", "ServerScriptService", "StarterPlayer", "RunService", "DataStoreService" } do
		create(name, game).Name = name
	end
	world.camera = create("Camera", game.Workspace)
	world.camera.Name = "Camera"

	world.game = game
	world.Workspace = game.Workspace
	world.Players = game.Players
	world.localPlayer = nil -- Players.LocalPlayer (set by Env.makeLocalPlayer)
	world.isInstance = isInstance
	world.records = records
	world.Instance = {
		new = function(className: string, parent: any?)
			return create(className, parent)
		end,
	}
	return world
end

return Fake
