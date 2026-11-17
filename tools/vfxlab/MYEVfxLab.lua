-- Make Your Enemy! - MYE VFX Lab (Roblox Studio only, Play mode, CLIENT view).
--
-- An isolated stage to play, loop, stress, compare, capture and measure the
-- game's visual effects without the combat flow. It plays the SAME effect
-- definitions the game uses (client/Vfx, one module per effect) - no second runtime.
--
-- HOW TO USE (docs/VFX_LAB.md has the full procedure)
--   1. Press Play. Set the Studio view to CLIENT ("Current: Server" -> click to switch).
--   2. Paste this whole file into the Command Bar and press Enter. The lab UI appears
--      and the character is moved to the lab stage, far from the map.
--   3. Pick an effect, press Play / Loop / Capture... Every button has a command:
--        _G.MYEVfxLab.list()                      effects and versions available
--        _G.MYEVfxLab.set({ distance = 25 })      any setting (see SETTINGS below)
--        _G.MYEVfxLab.play("Projectile")          one cast (count casts, really)
--        _G.MYEVfxLab.loop("Projectile")          cast every `interval` seconds
--        _G.MYEVfxLab.stop()                      stop the loop and every running effect
--        _G.MYEVfxLab.clear()                     stop + remove every effect instance
--        _G.MYEVfxLab.report()                    print and return the technical report
--        _G.MYEVfxLab.capture("Projectile")       standardised capture (countdown, phases, report)
--        _G.MYEVfxLab.compare("A", "B", "sequential" | "simultaneous")
--        _G.MYEVfxLab.ui(false)                   hide / show the interface (F7)
--        _G.MYEVfxLab.lookOptions("Fireball/v2", { rows = "7" })   settings a look version offers
--                                                 (Fireball/v2: rows, compact, hysteresis, trails, fragments,
--                                                 lights, licks, alwaysOnTop; nil resets; docs/VFX_LAB.md)
--        _G.MYEVfxLab.impostorProbe("5", { "rbxassetid://..." })   PROVISIONAL impostor test
--                                                 (technical check only, never art: docs/VFX_LAB.md section 10)
--        _G.MYEVfxLab.stopLab()                   remove everything the lab created, restore lighting and camera
--      Keys: F6 capture the selected effect, F7 toggle the UI, F8 stop + clear.
--   Pasting the file again replaces the previous lab.
--
-- SAFETY: client-side only. It creates nothing on the server, fires no remote,
-- changes no game rule and lives in the Command Bar, never in the place file:
-- players cannot reach it. It refuses to run outside Studio, outside Play or on
-- the server view.
--
-- MEASURED vs NOT MEASURED: every number in the report is read from the engine
-- (Heartbeat frame times, Stats memory, instance counts, os.clock around the
-- effect code). Nothing is estimated; what cannot be read is listed as such
-- (triangles, GPU time, connections inside modules).
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")

if not RunService:IsStudio() or not RunService:IsRunning() or not RunService:IsClient() then
	warn("[VFXLAB] Run this in Studio, during Play, with the view on the CLIENT.")
	return
end
if _G.MYEVfxLab and _G.MYEVfxLab.stopLab then
	_G.MYEVfxLab.stopLab()
end

local TAG = "[VFXLAB]"
local OPTIONS = _G.MYEVfxLab_Options or {} -- { headless = true } runs without UI (tests, automation)
local STAGE_ORIGIN = Vector3.new(0, 0, -7000) -- far from the map (radius 400) and the arena (z 1400)
local STAGE_SIZE = 160
local ROOM_SIZE, ROOM_HEIGHT = 120, 34
local GRID_STEP = 10
local MAX_COUNT = 200 -- hard cap for simultaneous casts
local SETTLE_GRACE = 1.0 -- seconds after the expected end before leftovers are reported
local UNKNOWN_DURATION = 5 -- seconds assumed when an effect declares no duration
local FRAME_HISTORY = 1800 -- frames kept for the live status
local DEFAULT_PARTICLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local BUILT_IN_PARTICLES = "^rbxasset://textures/particles/" -- stand-ins that ship with Roblox (the kit's fallback)
local PROBE_ID = "LabImpostorProbe"
local ATTACHED_CLASSES = { "ParticleEmitter", "Trail", "Beam", "Light", "BillboardGui", "Attachment" } -- what effects hang on characters
local DEGRADATION_RATIO, DEGRADATION_MS = 1.3, 2 -- p95 frame time growth that counts as degradation (heuristic, stated in the report)

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local GameConfig = require(Config:WaitForChild("GameConfig"))
local Abilities = require(Config:WaitForChild("Abilities"))
local BossAbilities = require(Config:WaitForChild("BossAbilities"))
local Elements = require(Config:WaitForChild("Elements"))

local okVfx, Vfx = pcall(function()
	return require(player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Vfx"))
end)
if not okVfx then
	warn(TAG .. " client/Vfx not found (" .. tostring(Vfx) .. "). Is rojo serve running with the content branch?")
	return
end

-- Optional pieces of client/Vfx (the kit; absent on older branches: the lab still works).
local vfxFolder = player.PlayerScripts.Client.Vfx
local function optionalModule(parent, name)
	local module = parent and parent:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		local ok, value = pcall(require, module)
		if ok then
			return value
		end
	end
	return nil
end
local Impostor = optionalModule(vfxFolder, "Impostor")
local Quality = optionalModule(vfxFolder, "Quality")
local Particles = optionalModule(vfxFolder, "Particles")
local ProjectileVisual = optionalModule(vfxFolder, "ProjectileVisual")
local VfxAssets = optionalModule(Config, "VfxAssets")

-- The version set of a look (Vfx/Looks/<id>), or nil.
local function lookSet(id)
	local value = optionalModule(vfxFolder:FindFirstChild("Looks"), tostring(id))
	return if type(value) == "table" and value.isVersionSet then value else nil
end

local function say(text)
	print(TAG .. " " .. text)
end

-- SETTINGS (change with set { name = value }; the UI edits the same table) ----------
local S = {
	distance = 20, -- studs from the caster to the target
	angle = 0, -- degrees; 0 = stage forward, positive = to the right
	pitch = 0, -- degrees the cast points down (0 = level; about 15-30 hits the floor: floor impacts)
	targetMode = "Static", -- "Static" | "Moving" | "None"
	targetSpeed = 6, -- studs/s of the moving target (side to side, amplitude 8)
	scenario = "Open", -- "Open" | "Closed"
	background = "Neutral", -- "Neutral" | "Light" | "Dark"
	lighting = "Day", -- "Day" | "Night"
	camera = "Gameplay", -- "Free" | "Front" | "Side" | "Top" | "Gameplay"
	count = 1, -- simultaneous casts per play (1..MAX_COUNT)
	spread = 4, -- studs between simultaneous casts
	interval = 1.5, -- seconds between loop iterations
	timeScale = 1, -- 1 = normal speed (effects that support it)
	only = nil, -- nil = every component, or { [component] = true }
	selected = nil, -- entry key ("Projectile", "BossAbility/FireBurst", ...)
	compareA = nil,
	compareB = nil,
	captureCamera = "Gameplay",
	search = "",
	elementFilter = "All",
}
local OPTIONS_OF = {
	targetMode = { "Static", "Moving", "None" },
	scenario = { "Open", "Closed" },
	background = { "Neutral", "Light", "Dark" },
	lighting = { "Day", "Night" },
	camera = { "Free", "Front", "Side", "Top", "Gameplay" },
	captureCamera = { "Front", "Side", "Top", "Gameplay" },
}
local BACKGROUNDS = {
	Neutral = { wall = Color3.fromRGB(128, 128, 128), fog = Color3.fromRGB(128, 128, 128), floor = Color3.fromRGB(110, 110, 110), line = Color3.fromRGB(80, 80, 80) },
	Light = { wall = Color3.fromRGB(232, 232, 232), fog = Color3.fromRGB(232, 232, 232), floor = Color3.fromRGB(200, 200, 200), line = Color3.fromRGB(150, 150, 150) },
	Dark = { wall = Color3.fromRGB(22, 22, 26), fog = Color3.fromRGB(22, 22, 26), floor = Color3.fromRGB(34, 34, 38), line = Color3.fromRGB(70, 70, 76) },
}

-- STATE ---------------------------------------------------------------------------
local L = {
	running = true,
	connections = {},
	stage = nil, -- Workspace.VfxLab
	effects = nil, -- Workspace.VfxLab.Effects (ctx.parent of every cast)
	target = nil, -- { model, root, base, moving }
	markers = {},
	lightingBackup = {},
	cameraBackup = nil,
	characterBackup = nil,
	hiddenGuis = {},
	capturing = false, -- true while a capture / comparison runs (the screen stays clean)
	active = {}, -- { handle, entry, startedAt, castSeconds }
	loopThread = nil,
	loopKey = nil,
	frames = {}, -- ring buffer of dt
	frameIndex = 0,
	run = nil, -- current measured run
	history = {}, -- finished runs (for growth / degradation)
	warnings = {}, -- [code] = { count, detail }
	optionLooks = {}, -- looks whose options the lab changed (reset by stopLab)
	lastReport = "",
	ui = nil,
	overlay = nil,
}

local function connect(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(L.connections, connection)
	return connection
end

-- `subject` (optional) keeps one line per thing inside a code (ASSET_LOAD_FAILED: one per asset), so the
-- report never hides which assets failed behind one count; each new subject is announced once.
local function warning(code, detail, subject, effect)
	local entry = L.warnings[code]
	if not entry then
		entry = { count = 0 }
		L.warnings[code] = entry
		if subject == nil then
			say("WARNING " .. code .. ": " .. detail)
		end
	end
	entry.count += 1
	entry.detail = detail
	if subject ~= nil then
		entry.subjects = entry.subjects or {}
		local item = entry.subjects[subject]
		if not item then
			item = { count = 0, detail = detail, effects = {} }
			entry.subjects[subject] = item
			say("WARNING " .. code .. ": " .. detail)
		end
		item.count += 1
		if effect and not table.find(item.effects, effect) then
			table.insert(item.effects, effect)
		end
	end
end

-- Config/VfxAssets key of a content id ("WaterFoam"), or nil.
local function assetKeyOf(contentId)
	for _, group in VfxAssets or {} do
		if type(group) == "table" then
			for key, id in group do
				if id == contentId then
					return key
				end
			end
		end
	end
	return nil
end

-- A failed load (PreloadAsync, or the engine's own Output line), recorded on the run that asked for it.
local function assetFailed(run, contentId, how)
	contentId = tostring(contentId)
	local key = assetKeyOf(contentId)
	local name = if key then key .. " " .. contentId else contentId
	if run then
		run.loadFailed = run.loadFailed or {}
		run.loadFailed[name] = (run.loadFailed[name] or 0) + 1
	end
	warning("ASSET_LOAD_FAILED", name .. " did not load (" .. how .. ")", contentId, run and run.key)
end

local function memoryMb()
	local ok, value = pcall(function()
		return Stats:GetTotalMemoryUsageMb()
	end)
	return if ok and type(value) == "number" then value else nil
end

local function memoryTag(tagName)
	local ok, value = pcall(function()
		return Stats:GetMemoryUsageMbForTag(Enum.DeveloperMemoryTag[tagName])
	end)
	return if ok and type(value) == "number" then value else nil
end

local function engineInstances()
	local ok, value = pcall(function()
		return Stats.InstanceCount
	end)
	return if ok and type(value) == "number" then value else nil
end

local function fmt(value, digits)
	if value == nil then
		return "n/a"
	end
	return string.format("%." .. (digits or 1) .. "f", value)
end

-- STAGE ---------------------------------------------------------------------------
local FORWARD = Vector3.new(0, 0, -1) -- stage forward (a character facing it looks -Z)
local RIGHT = Vector3.new(1, 0, 0)
local FLOOR_TOP = STAGE_ORIGIN.Y + 0.5
local CASTER = STAGE_ORIGIN + Vector3.new(0, 3.5, 0) -- root height of a default rig

local function part(parent, name, size, cframe, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function label3d(parent, text, position, size)
	local anchor = part(parent, "Label", Vector3.one, CFrame.new(position), Color3.new(1, 1, 1))
	anchor.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size or 4, 2)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 400
	gui.Parent = anchor
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundTransparency = 1
	textLabel.TextScaled = true
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.TextStrokeTransparency = 0.3
	textLabel.Text = text
	textLabel.Parent = gui
	return anchor
end

local function direction()
	return (CFrame.Angles(0, -math.rad(S.angle), 0) * FORWARD).Unit
end

-- Direction of a cast: the stage direction tilted down by `pitch` (the target stays on the floor).
local function castDirection()
	local flat = direction()
	local tilt = math.rad(S.pitch or 0)
	return (flat * math.cos(tilt) - Vector3.yAxis * math.sin(tilt)).Unit
end

local function targetPosition()
	return CASTER + direction() * S.distance
end

local function colors()
	return BACKGROUNDS[S.background] or BACKGROUNDS.Neutral
end

local function buildFloor()
	local c = colors()
	local floor = L.stage:FindFirstChild("Floor")
	if floor then
		floor:Destroy()
	end
	floor = Instance.new("Model")
	floor.Name = "Floor"
	floor.Parent = L.stage
	local ground = part(floor, "Ground", Vector3.new(STAGE_SIZE, 1, STAGE_SIZE), CFrame.new(STAGE_ORIGIN), c.floor)
	ground.CanCollide = true
	ground.CanQuery = true
	local half = STAGE_SIZE / 2
	for offset = -half, half, GRID_STEP do
		part(floor, "GridX", Vector3.new(STAGE_SIZE, 0.05, 0.15), CFrame.new(STAGE_ORIGIN + Vector3.new(0, 0.53, offset)), c.line)
		part(floor, "GridZ", Vector3.new(0.15, 0.05, STAGE_SIZE), CFrame.new(STAGE_ORIGIN + Vector3.new(offset, 0.53, 0)), c.line)
	end
	-- distance marks along the forward axis and a 5-stud post (character height) for scale
	for studs = 10, 70, 10 do
		label3d(floor, tostring(studs), STAGE_ORIGIN + FORWARD * studs + Vector3.new(0, 1.5, 0), 3)
		part(floor, "Mark", Vector3.new(2, 0.08, 0.3), CFrame.new(STAGE_ORIGIN + FORWARD * studs + Vector3.new(0, 0.55, 0)), Color3.fromRGB(240, 200, 80))
	end
	part(floor, "ScalePost", Vector3.new(0.6, 5, 0.6), CFrame.new(STAGE_ORIGIN + Vector3.new(-12, 3, 6)), Color3.fromRGB(240, 200, 80))
	label3d(floor, "5 studs", STAGE_ORIGIN + Vector3.new(-12, 6.5, 6), 3)
	part(floor, "CasterMark", Vector3.new(3, 0.08, 3), CFrame.new(STAGE_ORIGIN + Vector3.new(0, 0.55, 0)), Color3.fromRGB(90, 200, 255))
end

local function buildRoom()
	local room = L.stage:FindFirstChild("Room")
	if room then
		room:Destroy()
	end
	if S.scenario ~= "Closed" then
		return
	end
	local c = colors()
	room = Instance.new("Model")
	room.Name = "Room"
	room.Parent = L.stage
	local half, h = ROOM_SIZE / 2, ROOM_HEIGHT
	local mid = STAGE_ORIGIN + Vector3.new(0, h / 2, 0)
	part(room, "Ceiling", Vector3.new(ROOM_SIZE, 1, ROOM_SIZE), CFrame.new(STAGE_ORIGIN + Vector3.new(0, h, 0)), c.wall)
	part(room, "WallN", Vector3.new(ROOM_SIZE, h, 1), CFrame.new(mid + Vector3.new(0, 0, -half)), c.wall)
	part(room, "WallS", Vector3.new(ROOM_SIZE, h, 1), CFrame.new(mid + Vector3.new(0, 0, half)), c.wall)
	part(room, "WallE", Vector3.new(1, h, ROOM_SIZE), CFrame.new(mid + Vector3.new(half, 0, 0)), c.wall)
	part(room, "WallW", Vector3.new(1, h, ROOM_SIZE), CFrame.new(mid + Vector3.new(-half, 0, 0)), c.wall)
end

local LIGHTING_PROPS = { "ClockTime", "Brightness", "FogColor", "FogStart", "FogEnd", "Ambient", "OutdoorAmbient", "GlobalShadows" }

local function applyLighting()
	local c = colors()
	local night = S.lighting == "Night"
	local function set(name, value)
		pcall(function()
			Lighting[name] = value
		end)
	end
	set("ClockTime", if night then 0 else 14)
	set("Brightness", if night then 1 else 2)
	set("GlobalShadows", true)
	set("Ambient", if night then Color3.fromRGB(60, 60, 70) else Color3.fromRGB(70, 70, 70))
	set("OutdoorAmbient", if night then Color3.fromRGB(70, 70, 90) else Color3.fromRGB(128, 128, 128))
	-- Fog hides the rest of the world and paints the background in the open scenario.
	set("FogColor", c.fog)
	set("FogStart", if S.scenario == "Closed" then 0 else 220)
	set("FogEnd", if S.scenario == "Closed" then 100000 else 300)
end

local function buildTarget()
	if L.target then
		L.target.model:Destroy()
		L.target = nil
	end
	if S.targetMode == "None" then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Target"
	local base = targetPosition()
	local look = CFrame.lookAt(base, base - direction())
	local root = part(model, "HumanoidRootPart", Vector3.new(2, 2, 1), look, Color3.fromRGB(200, 90, 90))
	root.Transparency = 1
	local body = part(model, "Body", Vector3.new(4, 5, 2), look * CFrame.new(0, 0.5, 0), Color3.fromRGB(190, 80, 80))
	body.CanQuery = true
	local head = part(model, "Head", Vector3.new(2, 2, 2), look * CFrame.new(0, 4, 0), Color3.fromRGB(210, 110, 110))
	head.CanQuery = true
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = 1e6
	humanoid.Health = 1e6
	humanoid.Parent = model
	local glow = Instance.new("Highlight")
	glow.Name = "ElementGlow"
	glow.FillColor = Color3.fromRGB(255, 255, 255)
	glow.FillTransparency = 0.6
	glow.OutlineColor = Color3.fromRGB(255, 255, 255)
	glow.OutlineTransparency = 0.2
	glow.Parent = model
	model.PrimaryPart = root
	model.Parent = L.stage
	L.target = { model = model, root = root, base = base, moving = S.targetMode == "Moving", phase = 0 }
end

local function updateTarget(dt)
	local target = L.target
	if not target or not target.moving or not target.model.Parent then
		return
	end
	target.phase += dt * S.targetSpeed / 8
	local side = CFrame.Angles(0, -math.rad(S.angle), 0) * RIGHT
	local position = target.base + side * math.sin(target.phase) * 8
	target.model:PivotTo(CFrame.lookAt(position, position - direction()))
end

local function placeCharacter()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	if not L.characterBackup then
		L.characterBackup = root.CFrame
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(CASTER, CASTER + direction())
end

local function characterRoot()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function applyCamera(mode)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not L.cameraBackup then
		L.cameraBackup = { type = camera.CameraType, subject = camera.CameraSubject, cframe = camera.CFrame, fov = camera.FieldOfView }
	end
	local dir = direction()
	local side = CFrame.Angles(0, -math.rad(S.angle), 0) * RIGHT
	local mid = CASTER + dir * (S.distance / 2)
	local span = math.max(S.distance, 12)
	if mode == "Free" then
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 60
	if mode == "Front" then -- from the target side, looking back at the caster
		camera.CFrame = CFrame.lookAt(CASTER + dir * (S.distance + span * 0.9) + Vector3.new(0, 4, 0), mid + Vector3.new(0, 2, 0))
	elseif mode == "Side" then
		camera.CFrame = CFrame.lookAt(mid + side * (span * 1.15) + Vector3.new(0, 5, 0), mid + Vector3.new(0, 2, 0))
	elseif mode == "Top" then
		camera.CFrame = CFrame.lookAt(mid + Vector3.new(0, span * 1.3 + 10, 0.01), mid)
	else -- Gameplay: behind and above the character, like the default third-person camera
		camera.CFrame = CFrame.lookAt(CASTER - dir * 11 + Vector3.new(0, 6, 0), CASTER + dir * 8)
	end
end

local function rebuildStage()
	buildFloor()
	buildRoom()
	applyLighting()
	buildTarget()
	placeCharacter()
	applyCamera(S.camera)
end

local function initStage()
	for _, name in LIGHTING_PROPS do
		pcall(function()
			L.lightingBackup[name] = Lighting[name]
		end)
	end
	local old = workspace:FindFirstChild("VfxLab")
	if old then
		old:Destroy()
	end
	L.stage = Instance.new("Folder")
	L.stage.Name = "VfxLab"
	L.stage.Parent = workspace
	L.effects = Instance.new("Folder")
	L.effects.Name = "Effects"
	L.effects.Parent = L.stage
	rebuildStage()
end

-- ENTRIES -------------------------------------------------------------------------
local function entries()
	return Vfx.entries()
end

local function findEntry(key)
	if type(key) ~= "string" then
		return nil
	end
	for _, entry in entries() do
		if entry.key == key then
			return entry
		end
	end
	return nil
end

local function filteredEntries()
	local list = {}
	local search = string.lower(S.search or "")
	for _, entry in entries() do
		local text = string.lower(entry.key .. " " .. entry.label .. " " .. tostring(entry.ability or "") .. " " .. tostring(entry.element or ""))
		local matches = search == "" or string.find(text, search, 1, true) ~= nil
		local element = S.elementFilter == "All" or (entry.element or "None") == S.elementFilter
		if matches and element then
			table.insert(list, entry)
		end
	end
	return list
end

-- CONTEXT of a cast: what the effect modules document, built from the stage ----------
local function buildContext(entry, index, total, lateral)
	local dir = direction()
	local side = CFrame.Angles(0, -math.rad(S.angle), 0) * RIGHT
	local cols = math.max(1, math.ceil(math.sqrt(total)))
	local col = (index - 1) % cols - (cols - 1) / 2
	local row = math.floor((index - 1) / cols)
	local offset = side * (col * S.spread + (lateral or 0)) - dir * (row * S.spread * 0.5)
	local origin = CASTER + offset
	local target = L.target
	local ctx = {
		parent = L.effects,
		timeScale = S.timeScale,
		only = S.only,
		origin = origin,
		direction = castDirection(),
		anchor = (if target then target.root.Position else origin + dir * S.distance) + offset,
		model = target and target.model,
		root = characterRoot(),
		targets = if target then { target.root } else {},
		damage = 10,
		windup = GameConfig.BossAI.AttackWindup,
		ignore = { player.Character },
		-- Skill looks (FireballSkill): the hand that charges. One character, so only the
		-- first, centred copy charges; the others start at their origin.
		caster = if index == 1 and (lateral or 0) == 0 then player else nil,
	}
	if entry.ability and Abilities[entry.ability] then
		for _, field in { "speed", "range", "radius", "damage" } do
			if Abilities[entry.ability][field] ~= nil then
				ctx[field] = Abilities[entry.ability][field]
			end
		end
	end
	return ctx
end

-- The look module an entry plays (versioned looks only), or nil.
local function lookOf(entry)
	local set = entry.ability and lookSet(entry.ability)
	local variant = entry.def.variants and entry.variant and entry.def.variants[entry.variant]
	local version = variant and variant.lookVersion
	return if set and version then set.get(version) else nil
end

-- The status look (Looks/<status id>) of the same version, when the ability has a status
-- and that version exists (Fireball/v2 -> Burn/v2), or nil.
local function statusLookOf(entry)
	local def = entry.ability and Abilities[entry.ability]
	local set = def and def.status and lookSet(def.status.id)
	local variant = entry.def.variants and entry.variant and entry.def.variants[entry.variant]
	local version = variant and variant.lookVersion
	return if set and version and table.find(set.versions, version) then set.get(version) else nil
end

-- Texture keys of a versioned entry and which are unpublished: required (what the default
-- settings draw, the status look of the same version included) and optional (alternative
-- settings). nil for entries that are not versioned looks.
local function textureState(entry)
	local look = lookOf(entry)
	if not look or type(look.textures) ~= "table" or not VfxAssets or not VfxAssets.Textures then
		return nil
	end
	local state = { required = {}, optional = {}, emptyRequired = {}, emptyOptional = {}, strict = look.strictTextures == true }
	local function add(list, empty, keys)
		for _, key in keys or {} do
			if not table.find(list, key) then
				table.insert(list, key)
				local id = VfxAssets.Textures[key]
				if type(id) ~= "string" or id == "" then
					table.insert(empty, key)
				end
			end
		end
	end
	add(state.required, state.emptyRequired, look.textures)
	add(state.optional, state.emptyOptional, look.optionalTextures)
	local status = statusLookOf(entry)
	if status then
		add(state.required, state.emptyRequired, status.textures)
		add(state.optional, state.emptyOptional, status.optionalTextures)
		state.strict = state.strict or status.strictTextures == true
	end
	return state
end

-- MEASUREMENT ---------------------------------------------------------------------
local function countEffects()
	local byClass, total, emitters, beams, trails, meshes, billboards = {}, 0, 0, 0, 0, 0, 0
	if L.effects then
		for _, item in L.effects:GetDescendants() do
			total += 1
			byClass[item.ClassName] = (byClass[item.ClassName] or 0) + 1
			if item:IsA("ParticleEmitter") then
				if item.Enabled then
					emitters += 1
				end
			elseif item:IsA("Beam") then
				beams += 1
			elseif item:IsA("Trail") then
				trails += 1
			elseif item:IsA("MeshPart") or item:IsA("SpecialMesh") then
				meshes += 1
			elseif item:IsA("BillboardGui") then
				billboards += 1
			end
		end
	end
	return { total = total, byClass = byClass, emitters = emitters, beams = beams, trails = trails, meshes = meshes, billboards = billboards }
end

-- Effect instances hung on the local character and on the target (a charge in the
-- hand, a burn on the enemy): they live outside the effects folder, so each run
-- compares them with what was there when it started.
local function countAttached()
	local total = 0
	for _, root in { player.Character or false, L.target and L.target.model or false } do
		if root then
			for _, item in root:GetDescendants() do
				for _, className in ATTACHED_CLASSES do
					if item:IsA(className) then
						total += 1
						break
					end
				end
			end
		end
	end
	return total
end

-- Impostor counters since `before` (nil when the kit has no Impostor).
local function impostorDelta(before)
	if not Impostor or not before then
		return nil
	end
	local now = Impostor.stats()
	local delta = { active = now.active, peak = now.peak, sheets = {}, formats = now.formats or {} }
	for _, key in { "created", "destroyed", "missing", "switches", "drawings", "frames", "updateSeconds" } do
		delta[key] = (now[key] or 0) - (before[key] or 0)
	end
	for sheet, amount in now.sheets or {} do
		local drawn = amount - ((before.sheets or {})[sheet] or 0)
		if drawn > 0 then
			delta.sheets[sheet] = drawn
		end
	end
	return delta
end

-- The quality tier the looks read (Vfx/Quality) and the graphics level behind it; nil without the module.
local function qualityNow()
	if not Quality then
		return nil
	end
	local ok, tier = pcall(Quality.tier)
	local level = if Quality.level then Quality.level() else nil
	return { tier = if ok then tier else "unreadable", level = level }
end

local function qualityText(state)
	if not state then
		return "n/a"
	end
	local level = state.level
	local levelText = if level == nil then "level n/a" elseif level == 0 then "graphics level 0 (automatic)" else "graphics level " .. level .. " (manual)"
	return "tier " .. tostring(state.tier) .. ", " .. levelText
end

local function isAssetId(id)
	return type(id) == "string" and (string.match(id, "^rbxassetid://[1-9]%d*$") ~= nil or string.match(id, "^rbxasset://") ~= nil or string.match(id, "^https?://") ~= nil)
end

-- Looks at what an effect created: missing textures, default particles, unset ids.
local function auditAssets(run)
	local checks = { { "ParticleEmitter", "Texture" }, { "Beam", "Texture" }, { "Trail", "Texture" }, { "Decal", "Texture" }, { "Texture", "Texture" }, { "ImageLabel", "Image" }, { "MeshPart", "MeshId" }, { "SpecialMesh", "MeshId" } }
	local toPreload = {}
	local queued = {} -- one load per content id per run (the same texture on 50 emitters is one asset)
	for _, item in L.effects:GetDescendants() do
		for _, check in checks do
			local className, property = check[1], check[2]
			if item:IsA(className) then
				local ok, id = pcall(function()
					return item[property]
				end)
				id = if ok then id else nil
				local where = run.key .. " -> " .. item.Name .. " (" .. className .. ")"
				if className == "ParticleEmitter" and id == DEFAULT_PARTICLE_TEXTURE then
					warning("DEFAULT_PARTICLE_TEXTURE", where .. " uses Roblox's default sparkles texture")
				elseif className == "ParticleEmitter" and type(id) == "string" and string.match(id, BUILT_IN_PARTICLES) then
					warning("BUILT_IN_PARTICLE_TEXTURE", where .. " uses the built-in stand-in " .. id .. " (a Config/VfxAssets texture is not published)")
				elseif id == nil or id == "" then
					if className == "ParticleEmitter" or className == "MeshPart" or className == "SpecialMesh" or className == "Decal" or className == "ImageLabel" then
						warning("ASSET_MISSING", where .. "." .. property .. " is empty")
					else
						run.notes[#run.notes + 1] = where .. " has no " .. property .. " (plain beam/trail)"
					end
				elseif not isAssetId(id) then
					warning("ASSET_ID_UNSET", where .. "." .. property .. " = " .. tostring(id))
				else
					if not queued[id] then
						queued[id] = true
						table.insert(toPreload, item)
					end
				end
			end
		end
	end
	-- Versioned looks: which Config/VfxAssets keys this version draws with, and which are empty.
	local textures = textureState(run.entry)
	if textures and #textures.emptyRequired > 0 then
		local empty = textures.emptyRequired
		warning("ASSET_KEY_EMPTY", string.format("%s uses %d unpublished Config/VfxAssets.Textures key(s): %s. Not an art evaluation until published (python -I -X utf8 tools/vfx/check_assets.py; tools/vfx/ReportVfxAssets.lua)", run.key, #empty, table.concat(empty, ", ")))
		if textures.strict then
			-- Looks that refuse stand-ins (Fireball V2) skip the stages whose textures are missing.
			warning("LOOK_NOT_READY", string.format("%s is NOT READY for an art review: %d required texture(s) unpublished (%s); the stages that need them were not drawn (no stand-ins)", run.key, #empty, table.concat(empty, ", ")))
		end
	end
	for _, id in run.entry.def.assets or {} do
		if isAssetId(id) then
			if not queued[id] then
				queued[id] = true
				table.insert(toPreload, id)
			end
		else
			warning("ASSET_ID_UNSET", run.key .. " declares asset " .. tostring(id))
		end
	end
	if #toPreload > 0 then
		task.spawn(function()
			local ok, problem = pcall(function()
				ContentProvider:PreloadAsync(toPreload, function(contentId, status)
					if status == Enum.AssetFetchStatus.Failure then
						assetFailed(run, contentId, "PreloadAsync Failure, " .. run.key)
					end
				end)
			end)
			if not ok then
				run.notes[#run.notes + 1] = "PreloadAsync failed: " .. tostring(problem)
			end
		end)
	end
end

local function percentile(sorted, p)
	if #sorted == 0 then
		return nil
	end
	local index = math.clamp(math.ceil(p * #sorted), 1, #sorted)
	return sorted[index]
end

local function frameStats(samples)
	if #samples == 0 then
		return nil
	end
	local sorted = table.clone(samples)
	table.sort(sorted)
	local total = 0
	for _, dt in sorted do
		total += dt
	end
	return {
		frames = #sorted,
		avgMs = total / #sorted * 1000,
		p50Ms = percentile(sorted, 0.5) * 1000,
		p95Ms = percentile(sorted, 0.95) * 1000,
		p99Ms = percentile(sorted, 0.99) * 1000,
		maxMs = sorted[#sorted] * 1000,
		avgFps = #sorted / total,
		minFps = 1 / sorted[#sorted],
	}
end

local function liveFrameStats()
	local samples = {}
	for _, dt in L.frames do
		table.insert(samples, dt)
	end
	return frameStats(samples)
end

local function beginRun(entry, kind)
	if L.run then
		return L.run -- a loop keeps adding to the open run until it settles
	end
	local run = {
		key = entry.key,
		entry = entry,
		kind = kind,
		startedAt = os.clock(),
		endsAt = os.clock(),
		settleAt = nil,
		samples = {},
		casts = 0,
		castSeconds = 0,
		memoryBefore = memoryMb(),
		instancesBefore = engineInstances(),
		workspaceBefore = #workspace:GetDescendants(),
		peak = { total = 0 },
		attachedBefore = countAttached(),
		attachedPeak = 0,
		impostorBefore = Impostor and (function()
			if Impostor.resetPeak then
				Impostor.resetPeak() -- the peak of this run, not of the whole Play session
			end
			return Impostor.stats()
		end)() or nil,
		qualityBefore = qualityNow(),
		notes = {},
		audited = false,
		cleanupSeconds = nil,
		leftover = nil,
		conditions = {
			distance = S.distance, angle = S.angle, pitch = S.pitch, targetMode = S.targetMode, scenario = S.scenario, background = S.background,
			lighting = S.lighting, camera = S.camera, count = S.count, interval = S.interval, timeScale = S.timeScale,
			only = S.only and table.concat((function()
				local names = {}
				for name in S.only do
					table.insert(names, name)
				end
				table.sort(names)
				return names
			end)(), ",") or "all",
		},
	}
	L.run = run
	return run
end

local function finishRun(run)
	run.frame = frameStats(run.samples)
	run.memoryAfter = memoryMb()
	run.instancesAfter = engineInstances()
	run.workspaceAfter = #workspace:GetDescendants()
	run.memoryInstances = memoryTag("Instances")
	run.memoryParticles = memoryTag("GraphicsParticles")
	run.memoryGui = memoryTag("Gui")
	local after = countEffects()
	run.leftover = after
	run.attachedLeft = math.max(0, countAttached() - run.attachedBefore)
	run.impostor = impostorDelta(run.impostorBefore)
	run.qualityAfter = qualityNow()
	if run.attachedLeft > 0 then
		warning("EFFECT_LEFTOVER_ATTACHED", run.key .. ": " .. run.attachedLeft .. " effect instance(s) still on the character or the target " .. SETTLE_GRACE .. " s after the expected end")
	end
	if run.impostor and run.impostor.missing > 0 then
		warning("IMPOSTOR_TEXTURE_MISSING", run.key .. ": " .. run.impostor.missing .. " impostor(s) not drawn: a sheet has no published id (log VFX_IMPOSTOR_MISSING names it)")
	end
	if after.total > 0 then
		local classes = {}
		for className, amount in after.byClass do
			table.insert(classes, className .. " " .. amount)
		end
		table.sort(classes)
		warning("EFFECT_LEFTOVER", run.key .. ": " .. after.total .. " instance(s) still in the effects folder " .. SETTLE_GRACE .. " s after the expected end: " .. table.concat(classes, ", "))
	end
	for _, cast in L.active do
		if cast.run == run and not cast.handle.isDone() then
			warning("EFFECT_NOT_FINISHED", run.key .. ": a handle is not done " .. SETTLE_GRACE .. " s after its declared duration")
		end
	end
	table.insert(L.history, run)
	if #L.history >= 3 then
		local first, last = L.history[1].frame, run.frame
		if first and last and last.p95Ms > first.p95Ms * DEGRADATION_RATIO and last.p95Ms - first.p95Ms > DEGRADATION_MS then
			warning("PERF_DEGRADATION", string.format("p95 frame time grew from %.1f ms (run 1) to %.1f ms (run %d); heuristic threshold x%.1f and +%d ms", first.p95Ms, last.p95Ms, #L.history, DEGRADATION_RATIO, DEGRADATION_MS))
		end
	end
	L.run = nil
	say(string.format("run %d done: %s, %d cast(s), %s", #L.history, run.key, run.casts, if run.frame then string.format("avg %.1f ms, p95 %.1f ms, min %.0f fps", run.frame.avgMs, run.frame.p95Ms, run.frame.minFps) else "no frames"))
	if L.ui then
		L.ui.refreshReport()
	end
end

-- Called every frame: frame samples, peak counts, settle / cleanup detection.
local function onHeartbeat(dt)
	L.frameIndex = L.frameIndex % FRAME_HISTORY + 1
	L.frames[L.frameIndex] = dt
	updateTarget(dt)
	local run = L.run
	if not run then
		return
	end
	table.insert(run.samples, dt)
	local now = os.clock()
	local counts = countEffects()
	if counts.total > run.peak.total then
		run.peak = counts
	end
	local attached = countAttached() - run.attachedBefore
	run.attachedPeak = math.max(run.attachedPeak, attached)
	if counts.total > 0 and not run.audited then
		run.audited = true
		auditAssets(run)
	end
	if now >= run.endsAt and run.cleanupSeconds == nil and counts.total == 0 and attached <= 0 then
		run.cleanupSeconds = math.max(0, now - run.endsAt)
	end
	for index = #L.active, 1, -1 do
		local cast = L.active[index]
		if cast.handle.isDone() and now - cast.startedAt > (cast.handle.duration or UNKNOWN_DURATION) + SETTLE_GRACE then
			table.remove(L.active, index)
		end
	end
	if now >= run.endsAt + SETTLE_GRACE and not L.loopThread then
		finishRun(run)
	end
end

-- PLAYBACK ------------------------------------------------------------------------
local function cast(entry, index, total, kind, lateral)
	local run = beginRun(entry, kind)
	local ctx = buildContext(entry, index, total, lateral)
	local before = os.clock()
	local handle = Vfx.play(entry.key, ctx)
	local seconds = os.clock() - before
	run.casts += 1
	run.castSeconds += seconds
	if handle.failed then
		warning("EFFECT_FAILED", entry.key .. ": play failed or the effect is unknown (see VFX_* logs in the Output)")
	end
	local duration = handle.duration or UNKNOWN_DURATION
	run.endsAt = math.max(run.endsAt, os.clock() + duration)
	table.insert(L.active, { handle = handle, entry = entry, startedAt = os.clock(), run = run })
	return handle
end

local function play(key, kind)
	local entry = findEntry(key or S.selected)
	if not entry then
		say("unknown effect '" .. tostring(key or S.selected) .. "'. _G.MYEVfxLab.list() shows the keys.")
		return nil
	end
	local total = math.clamp(math.floor(tonumber(S.count) or 1), 1, MAX_COUNT)
	for index = 1, total do
		cast(entry, index, total, kind or "play")
	end
	return entry
end

local function stop()
	if L.loopThread then
		task.cancel(L.loopThread)
		L.loopThread = nil
		L.loopKey = nil
	end
	for _, item in L.active do
		item.handle.stop()
	end
	table.clear(L.active)
	if L.run then
		L.run.endsAt = math.min(L.run.endsAt, os.clock())
	end
end

local function clear()
	stop()
	if L.run then
		finishRun(L.run)
	end
	if L.effects then
		for _, child in L.effects:GetChildren() do
			child:Destroy()
		end
	end
	say("cleared")
end

local function loop(key)
	stop()
	local entry = findEntry(key or S.selected)
	if not entry then
		say("unknown effect '" .. tostring(key or S.selected) .. "'")
		return
	end
	L.loopKey = entry.key
	L.loopThread = task.spawn(function()
		while L.running do
			play(entry.key, "loop")
			task.wait(math.max(0.05, tonumber(S.interval) or 1))
		end
	end)
	say("looping " .. entry.key .. " every " .. tostring(S.interval) .. " s (stop() ends it)")
end

-- REPORT --------------------------------------------------------------------------
local function describeEntry(entry)
	local def = entry.def
	local lines = {
		"effect: " .. entry.key .. " (" .. entry.label .. ") version " .. tostring(entry.version),
		"  ability: " .. tostring(entry.ability or "-") .. " | element: " .. tostring(entry.element or "-") .. " | declared duration: " .. tostring(def.duration or "-") .. " s | time scale: " .. (if def.supportsTimeScale then "supported" else "not supported"),
		"  components: " .. (if def.components and #def.components > 0 then table.concat(def.components, ", ") else "-") .. " | declared assets: " .. (if def.assets and #def.assets > 0 then #def.assets else 0),
	}
	local set = entry.ability and lookSet(entry.ability)
	if set then
		local labels = {}
		for _, version in set.versions do
			table.insert(labels, set.label(version))
		end
		table.insert(lines, "  look versions (Config/VfxLooks): " .. table.concat(labels, ", "))
		local look = lookOf(entry)
		local textures = textureState(entry)
		if textures then
			table.insert(lines, string.format("  textures of this version: %d key(s), %d published: %s", #textures.required, #textures.required - #textures.emptyRequired, table.concat(textures.required, ", ")))
			if #textures.optional > 0 then
				table.insert(lines, string.format("  optional textures (alternative settings only): %d key(s), %d published: %s", #textures.optional, #textures.optional - #textures.emptyOptional, table.concat(textures.optional, ", ")))
			end
			if textures.strict then
				table.insert(lines, if #textures.emptyRequired == 0
					then "  readiness: every required texture has an id (confirm they load: tools/vfx/ReportVfxAssets.lua)"
					else "  readiness: NOT READY for an art review - unpublished: " .. table.concat(textures.emptyRequired, ", "))
			end
		end
		if look and type(look.options) == "table" then
			local parts = {}
			for name, value in look.options do
				table.insert(parts, name .. "=" .. tostring(value))
			end
			table.sort(parts)
			table.insert(lines, "  look options (lookOptions): " .. table.concat(parts, " "))
		end
	end
	if def.phases and #def.phases > 0 then
		local phases = {}
		for _, phase in def.phases do
			table.insert(phases, string.format("%s @ %.2fs", phase.name, phase.at))
		end
		table.insert(lines, "  phases: " .. table.concat(phases, ", "))
	end
	local ability = entry.ability and (Abilities[entry.ability] or BossAbilities[entry.ability])
	if ability then
		local fields = {}
		for _, field in { "damage", "cooldown", "range", "speed", "radius", "windup", "length", "width", "count", "damageMult" } do
			if ability[field] ~= nil then
				table.insert(fields, field .. "=" .. tostring(ability[field]))
			end
		end
		table.insert(lines, "  ability data: " .. table.concat(fields, " "))
	end
	return lines
end

local function report()
	local lines = { "===== MYE VFX Lab report (" .. os.date("%Y-%m-%d %H:%M:%S") .. ") =====" }
	local selected = findEntry(S.selected)
	if selected then
		for _, line in describeEntry(selected) do
			table.insert(lines, line)
		end
	end
	table.insert(lines, string.format("conditions: distance %d studs | angle %d deg | pitch %d deg | target %s | scenario %s | background %s | lighting %s | camera %s | count %d | interval %.2f s | time scale %.2f | components %s",
		S.distance, S.angle, S.pitch, S.targetMode, S.scenario, S.background, S.lighting, S.camera, S.count, S.interval, S.timeScale, (L.history[#L.history] and L.history[#L.history].conditions.only) or "all"))
	local live = liveFrameStats()
	if live then
		table.insert(lines, string.format("live (last %d frames, measured): %.1f ms avg, p95 %.1f ms, max %.1f ms, %.0f fps avg | memory %s MB | engine instances %s", live.frames, live.avgMs, live.p95Ms, live.maxMs, live.avgFps, fmt(memoryMb(), 0), tostring(engineInstances() or "n/a")))
	end
	table.insert(lines, "runs (measured; one run = casts until " .. SETTLE_GRACE .. " s after the last declared end):")
	if #L.history == 0 then
		table.insert(lines, "  none yet")
	end
	for index, run in L.history do
		local f = run.frame
		table.insert(lines, string.format("  #%d %s [%s] casts %d | frames %s: avg %s ms, p50 %s, p95 %s, p99 %s, max %s ms, min %s fps | create %.2f ms/cast | cleanup %s | peak instances %d (emitters %d, beams %d, trails %d, meshes %d) | leftover %d | memory %s -> %s MB (%s) | engine instances %s -> %s | workspace %d -> %d",
			index, run.key, run.kind, run.casts, f and f.frames or 0, f and fmt(f.avgMs) or "n/a", f and fmt(f.p50Ms) or "n/a", f and fmt(f.p95Ms) or "n/a", f and fmt(f.p99Ms) or "n/a", f and fmt(f.maxMs) or "n/a", f and fmt(f.minFps, 0) or "n/a",
			if run.casts > 0 then run.castSeconds / run.casts * 1000 else 0, if run.cleanupSeconds then fmt(run.cleanupSeconds * 1000, 0) .. " ms after the declared end" else "never empty",
			run.peak.total, run.peak.emitters or 0, run.peak.beams or 0, run.peak.trails or 0, run.peak.meshes or 0, run.leftover and run.leftover.total or 0,
			fmt(run.memoryBefore, 0), fmt(run.memoryAfter, 0), if run.memoryBefore and run.memoryAfter then string.format("%+.1f", run.memoryAfter - run.memoryBefore) else "n/a",
			tostring(run.instancesBefore or "n/a"), tostring(run.instancesAfter or "n/a"), run.workspaceBefore, run.workspaceAfter))
		table.insert(lines, string.format("     on character/target (outside the folder): peak %d, left %d | billboards peak %d", run.attachedPeak or 0, run.attachedLeft or 0, run.peak.billboards or 0))
		if run.qualityBefore then
			local before, after = qualityText(run.qualityBefore), qualityText(run.qualityAfter)
			table.insert(lines, "     quality (measured): " .. (if before == after then before else before .. " at the start -> " .. after .. " at the end (changed during the run)"))
		end
		local imp = run.impostor
		if imp and imp.created > 0 then
			table.insert(lines, string.format("     impostor (measured): created %d, destroyed %d, still active %d, peak %d (this run), not drawn (missing sheet) %d | drawings %d, row switches %d | update %.3f ms/frame over %d frames",
				imp.created, imp.destroyed, imp.active, imp.peak, imp.missing, imp.drawings, imp.switches, if imp.frames > 0 then imp.updateSeconds / imp.frames * 1000 else 0, imp.frames))
			local drawn = {}
			for sheet, amount in imp.sheets or {} do
				table.insert(drawn, { sheet = sheet, amount = amount })
			end
			table.sort(drawn, function(a, b)
				return if a.amount == b.amount then a.sheet < b.sheet else a.amount > b.amount
			end)
			local parts = {}
			for _, item in drawn do
				table.insert(parts, string.format("%s %d (%s)", item.sheet, item.amount, imp.formats[item.sheet] or "?"))
			end
			if #parts > 0 then
				table.insert(lines, "     impostor sheets drawn (measured, drawings per sheet): " .. table.concat(parts, ", "))
			end
		end
		if run.peak.byClass and next(run.peak.byClass) then
			local classes = {}
			for className, amount in run.peak.byClass do
				table.insert(classes, className .. " " .. amount)
			end
			table.sort(classes)
			table.insert(lines, "     peak by class: " .. table.concat(classes, ", "))
		end
		if run.loadFailed then
			local failed = {}
			for name, amount in run.loadFailed do
				table.insert(failed, name .. " x" .. amount)
			end
			table.sort(failed)
			table.insert(lines, "     load failed (this run): " .. table.concat(failed, ", "))
		end
		for _, note in run.notes do
			table.insert(lines, "     note: " .. note)
		end
	end
	if #L.history >= 2 then
		local first, last = L.history[1], L.history[#L.history]
		table.insert(lines, string.format("growth across %d runs (measured): memory %s -> %s MB | engine instances %s -> %s | workspace descendants %d -> %d | leftovers %d -> %d",
			#L.history, fmt(first.memoryAfter, 0), fmt(last.memoryAfter, 0), tostring(first.instancesAfter or "n/a"), tostring(last.instancesAfter or "n/a"), first.workspaceAfter, last.workspaceAfter, first.leftover and first.leftover.total or 0, last.leftover and last.leftover.total or 0))
	end
	local codes = {}
	for code in L.warnings do
		table.insert(codes, code)
	end
	table.sort(codes)
	table.insert(lines, "warnings: " .. (if #codes == 0 then "none" else ""))
	for _, code in codes do
		local entry = L.warnings[code]
		if entry.subjects then
			local subjects = {}
			for subject, item in entry.subjects do
				table.insert(subjects, { subject = subject, item = item })
			end
			table.sort(subjects, function(a, b)
				return a.item.detail < b.item.detail
			end)
			table.insert(lines, string.format("  %s x%d, %d distinct:", code, entry.count, #subjects))
			for _, row in subjects do
				table.insert(lines, string.format("     %s | x%d | effects: %s", row.item.detail, row.item.count, if #row.item.effects > 0 then table.concat(row.item.effects, ", ") else "none open"))
			end
		else
			table.insert(lines, string.format("  %s x%d: %s", code, entry.count, entry.detail))
		end
	end
	local problems = Vfx.problems()
	if #problems > 0 then
		table.insert(lines, "effect definitions refused at load: " .. table.concat(problems, "; "))
	end
	if _G.MYEDiag and _G.MYEDiag.data and _G.MYEDiag.data.anomalies then
		local list = {}
		for code, entry in _G.MYEDiag.data.anomalies do
			table.insert(list, code .. " x" .. entry.count)
		end
		table.sort(list)
		table.insert(lines, "MYEDiagnostics anomalies (client): " .. (if #list == 0 then "none" else table.concat(list, ", ")))
	else
		table.insert(lines, "MYEDiagnostics: not running on this client (paste tools/diagnostics/MYEDiagnostics.lua for VFX_LEFTOVER / remote traffic)")
	end
	table.insert(lines, "not measured here: triangles and draw calls (View > Stats > Render), GPU/CPU time per function (MicroProfiler), connections and tasks inside the effect modules (harness tests), artistic quality (a human).")
	local text = table.concat(lines, "\n")
	L.lastReport = text
	for _, line in lines do
		print("[VFXLAB-REPORT] " .. line)
	end
	if L.ui then
		L.ui.refreshReport()
	end
	return text
end

-- CAPTURE (standardised recording) and COMPARE -----------------------------------
local function overlayText(text)
	if L.overlay then
		L.overlay.label.Text = text
		L.overlay.gui.Enabled = text ~= ""
	end
end

local function waitOrStop(seconds)
	local deadline = os.clock() + seconds
	while L.running and os.clock() < deadline do
		task.wait()
	end
	if not L.running then
		L.capturing = false
	end
	return L.running
end

local function playPhased(entry, lateral, kind)
	local total = math.clamp(math.floor(tonumber(S.count) or 1), 1, MAX_COUNT)
	local longest = 0
	for index = 1, total do
		local handle = cast(entry, index, total, kind, lateral)
		longest = math.max(longest, handle.duration or UNKNOWN_DURATION)
	end
	local phases = entry.def.phases or {}
	local started = os.clock()
	local title = entry.key .. " " .. tostring(entry.version)
	local phaseIndex = 1
	while L.running and os.clock() - started < longest + SETTLE_GRACE do
		local elapsed = (os.clock() - started) * S.timeScale
		local current = "playing"
		while phases[phaseIndex + 1] and phases[phaseIndex + 1].at <= elapsed do
			phaseIndex += 1
		end
		if phases[phaseIndex] and phases[phaseIndex].at <= elapsed then
			current = phases[phaseIndex].name
		end
		overlayText(string.format("%s\n%s  %.2f s", title, current, elapsed))
		task.wait()
	end
	return longest
end

local captureThread = nil

local function capture(keys, mode)
	if captureThread then
		task.cancel(captureThread)
	end
	local list = {}
	for _, key in (if type(keys) == "table" then keys else { keys or S.selected }) do
		local entry = findEntry(key)
		if not entry then
			say("unknown effect '" .. tostring(key) .. "'")
			return
		end
		table.insert(list, entry)
	end
	captureThread = task.spawn(function()
		stop()
		clear()
		local uiWasOn = L.ui and L.ui.isVisible()
		L.capturing = true
		if L.ui then
			L.ui.setVisible(false)
		end
		applyCamera(S.captureCamera)
		for countdown = 3, 1, -1 do
			overlayText(string.format("%s\nrecording in %d", table.concat((function()
				local names = {}
				for _, entry in list do
					table.insert(names, entry.key)
				end
				return names
			end)(), " vs "), countdown))
			if not waitOrStop(1) then
				return
			end
		end
		if mode == "simultaneous" and #list == 2 then
			local longest = 0
			for index, entry in list do
				local lateral = if index == 1 then -6 else 6
				local total = math.clamp(math.floor(tonumber(S.count) or 1), 1, MAX_COUNT)
				for castIndex = 1, total do
					local handle = cast(entry, castIndex, total, "compare-simultaneous", lateral)
					longest = math.max(longest, handle.duration or UNKNOWN_DURATION)
				end
			end
			local started = os.clock()
			while L.running and os.clock() - started < longest + SETTLE_GRACE do
				overlayText(string.format("%s (left)  vs  %s (right)\n%.2f s", list[1].key, list[2].key, os.clock() - started))
				task.wait()
			end
		else
			for index, entry in list do
				playPhased(entry, 0, if #list > 1 then "compare-sequential" else "capture")
				if index < #list then
					overlayText("next: " .. list[index + 1].key)
					if not waitOrStop(1) then
						return
					end
				end
			end
		end
		overlayText("done")
		waitOrStop(1.5)
		overlayText("")
		L.capturing = false
		if L.ui then
			L.ui.setVisible(uiWasOn)
		end
		applyCamera(S.camera)
		captureThread = nil
		report()
	end)
end

local function compare(a, b, mode)
	local keyA, keyB = a or S.compareA, b or S.compareB
	if not keyA or not keyB then
		say("choose A and B first (set { compareA = ..., compareB = ... } or the A / B buttons)")
		return
	end
	capture({ keyA, keyB }, mode or "sequential")
end

-- IMPOSTOR PROBE (PROVISIONAL, technical only) --------------------------------------
-- Flies an impostor along the Fireball path with the given sheets, to check atlas
-- layout, angle rows, hysteresis, rotation, occlusion, cleanup and cost in Studio.
-- The sheets are test assets (tools/vfxlab/impostor_probe) or the art session's
-- sheets: this is never an art evaluation and never enters the game.
-- Layouts and timing of the Fireball V2 publish set (assets/Fireball/v2/publish/manifest.json,
-- iteration C2): 24 fps base, loop drawings held 2 frames, launch on 1s, loop entered at
-- drawing 4 (cell 7), cell centre as anchor, 8.8 studs per cell.
local LOOP_HOLDS = table.create(12, 2)
local PROBE_PRESETS = {
	-- FireballV2FlightAtlas5: low-memory 5-row fallback, loop only, packed 8x8 atlas of 128 px
	["5"] = { angles = { 0, 45, 90, 135, 180 }, packing = "Packed", grid = { columns = 8, rows = 8 }, cellPixels = 128, cellsPerAngle = 12, loop = { from = 0, count = 12, holds = LOOP_HOLDS }, fps = 24, hysteresis = 8 },
	-- FireballV2FlightA0/45/90/135/180: 5 rows, one 4x4 sheet of 256 px per row
	["5x256"] = { angles = { 0, 45, 90, 135, 180 }, packing = "PerAngle", grid = { columns = 4, rows = 4 }, cellPixels = 256, intro = { from = 0, count = 3 }, loop = { from = 3, count = 12, holds = LOOP_HOLDS, startAt = 4 }, fps = 24, hysteresis = 8 },
	-- FireballV2FlightA0/15/32/55/90/135/165: 7 rows dense near the flight axis
	["7"] = { angles = { 0, 15, 32, 55, 90, 135, 165 }, packing = "PerAngle", grid = { columns = 4, rows = 4 }, cellPixels = 256, intro = { from = 0, count = 3 }, loop = { from = 3, count = 12, holds = LOOP_HOLDS, startAt = 4 }, fps = 24, hysteresis = 6 },
}
local PROBE_SIZE = 8.8 -- studs per cell (manifest)
local PROBE_ANCHOR = Vector2.new(0.5, 0.5) -- the flight sheets turn around the cell centre (manifest)

local function impostorProbe(presetName, sheets, overrides)
	if not Impostor or not ProjectileVisual or not Particles then
		say("this branch has no client/Vfx/Impostor: nothing to probe")
		return nil
	end
	local spec = table.clone(PROBE_PRESETS[tostring(presetName)] or {})
	spec.size, spec.anchor = PROBE_SIZE, PROBE_ANCHOR
	for key, value in overrides or {} do
		spec[key] = value
	end
	spec.sheets = sheets
	local reason = Impostor.check(spec)
	if reason then
		say("impostor probe refused: " .. reason .. " (presets: \"5\" = one 8x8 atlas of 128 px; \"5x256\" / \"7\" = one 4x4 sheet of 256 px per angle, in angle order)")
		return nil
	end
	local fireball = Abilities.Fireball or { speed = 70, range = 70, spawnOffset = 2 }
	local flight = fireball.range / fireball.speed + GameConfig.Vfx.ImpactGrace
	local literal = {}
	for _, sheet in sheets do
		if isAssetId(sheet) then
			table.insert(literal, sheet)
		end
	end
	Vfx.unregister(PROBE_ID)
	Vfx.register({
		id = PROBE_ID,
		name = "Impostor probe " .. tostring(presetName) .. " angles [PROVISIONAL TEST ASSET - not art]",
		version = "probe",
		phases = { { name = "Travel", at = 0 } },
		duration = flight + 0.2,
		components = { "Impostor" },
		assets = literal,
		play = function(ctx)
			local visual = nil
			local made = Particles.within(ctx.parent, function()
				visual = ProjectileVisual.launch({
					origin = ctx.origin + ctx.direction * (fireball.spawnOffset or 2),
					direction = ctx.direction,
					speed = fireball.speed,
					range = fireball.range,
					build = function(holder, scope)
						Impostor.attach(holder, spec, scope)
					end,
				})
			end)
			return function()
				if visual then
					visual:destroy()
				end
				for _, holder in made do
					holder:Destroy()
				end
			end, flight + 0.2
		end,
	})
	S.selected = PROBE_ID
	if L.ui then
		L.ui.refresh()
	end
	say("impostor probe ready (" .. tostring(presetName) .. " angles, " .. #sheets .. " sheet(s)). PROVISIONAL: checks the technique, not the art. play() / loop() / report().")
	return PROBE_ID
end

-- LOOK OPTIONS (settings a look version offers to the lab: Fireball/v2 setOptions) ----
local function lookOptions(key, changes)
	local entry = findEntry(key or S.selected)
	local look = entry and lookOf(entry)
	if not look or type(look.setOptions) ~= "function" then
		say("lookOptions: " .. tostring(key or S.selected) .. " offers no options (versioned looks with setOptions, e.g. Fireball/v2)")
		return nil
	end
	local problems = look.setOptions(changes)
	L.optionLooks[look] = true
	if #problems > 0 then
		say("lookOptions refused: " .. table.concat(problems, ", "))
	end
	local parts = {}
	for name, value in look.options do
		table.insert(parts, name .. "=" .. tostring(value))
	end
	table.sort(parts)
	say(entry.key .. " options: " .. table.concat(parts, " ") .. (if changes == nil then " (defaults)" else ""))
	return look.options, problems
end

-- SETTINGS API --------------------------------------------------------------------
local NUMERIC = { distance = { 1, 120 }, angle = { -180, 180 }, pitch = { 0, 60 }, targetSpeed = { 0, 60 }, count = { 1, MAX_COUNT }, spread = { 0, 40 }, interval = { 0.05, 60 }, timeScale = { 0.1, 10 } }
local STAGE_KEYS = { distance = true, angle = true, targetMode = true, targetSpeed = true, scenario = true, background = true, lighting = true, camera = true }

local function set(changes)
	local rebuild = false
	for name, value in changes or {} do
		if NUMERIC[name] then
			local number = tonumber(value)
			if number then
				S[name] = math.clamp(number, NUMERIC[name][1], NUMERIC[name][2])
				if name == "count" then
					S.count = math.floor(S.count)
				end
			end
		elseif OPTIONS_OF[name] then
			if table.find(OPTIONS_OF[name], value) then
				S[name] = value
			end
		elseif name == "only" then -- a table of components, or false for every component
			S.only = if type(value) == "table" and next(value) then value else nil
		elseif name == "selected" or name == "compareA" or name == "compareB" then
			S[name] = if findEntry(value) then value else nil
		elseif name == "search" or name == "elementFilter" then
			S[name] = tostring(value)
		end
		if STAGE_KEYS[name] then
			rebuild = true
		end
	end
	if rebuild then
		rebuildStage()
	end
	if L.ui then
		L.ui.refresh()
	end
	return S
end

local function list()
	local keys = {}
	for _, entry in entries() do
		table.insert(keys, entry.key)
		say(string.format("%-32s %-10s %-9s %s", entry.key, tostring(entry.element or "-"), tostring(entry.version), entry.label))
	end
	return keys
end

local function preset(count)
	set({ count = count })
end

-- UI ------------------------------------------------------------------------------
local function buildUi()
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "MYEVfxLab"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local FONT = Enum.Font.Gotham
	local BG = Color3.fromRGB(28, 30, 36)
	local PANEL = Color3.fromRGB(40, 43, 52)
	local ACCENT = Color3.fromRGB(90, 160, 255)
	local TEXT = Color3.fromRGB(230, 232, 236)

	local function frame(parent, name, position, size, color)
		local f = Instance.new("Frame")
		f.Name = name
		f.Position = position
		f.Size = size
		f.BackgroundColor3 = color or PANEL
		f.BorderSizePixel = 0
		f.Parent = parent
		return f
	end

	local function text(parent, value, position, size, bold)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = position
		t.Size = size
		t.Font = if bold then Enum.Font.GothamBold else FONT
		t.TextSize = 13
		t.TextColor3 = TEXT
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Text = value
		t.Parent = parent
		return t
	end

	local function button(parent, value, position, size, callback, color)
		local b = Instance.new("TextButton")
		b.Position = position
		b.Size = size
		b.BackgroundColor3 = color or Color3.fromRGB(62, 66, 78)
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamBold
		b.TextSize = 13
		b.TextColor3 = TEXT
		b.Text = value
		b.AutoButtonColor = true
		b.Parent = parent
		table.insert(L.connections, b.MouseButton1Click:Connect(function()
			local ok, problem = pcall(callback)
			if not ok then
				warn(TAG .. " " .. tostring(problem))
			end
		end))
		return b
	end

	local function numberField(parent, name, position)
		text(parent, name, position, UDim2.fromOffset(90, 22))
		local box = Instance.new("TextBox")
		box.Position = position + UDim2.fromOffset(95, 0)
		box.Size = UDim2.fromOffset(70, 22)
		box.BackgroundColor3 = BG
		box.BorderSizePixel = 0
		box.Font = FONT
		box.TextSize = 13
		box.TextColor3 = TEXT
		box.ClearTextOnFocus = false
		box.Text = tostring(S[name])
		box.Parent = parent
		table.insert(L.connections, box.FocusLost:Connect(function()
			set({ [name] = box.Text })
			box.Text = tostring(S[name])
		end))
		return box
	end

	local function optionField(parent, name, position)
		text(parent, name, position, UDim2.fromOffset(90, 22))
		local b = button(parent, tostring(S[name]), position + UDim2.fromOffset(95, 0), UDim2.fromOffset(130, 22), function()
			local options = OPTIONS_OF[name]
			local index = (table.find(options, S[name]) or 0) % #options + 1
			set({ [name] = options[index] })
		end)
		return b
	end

	-- left: effects
	local left = frame(gui, "Effects", UDim2.fromOffset(10, 10), UDim2.new(0, 300, 1, -200), BG)
	text(left, "MYE VFX Lab - effects", UDim2.fromOffset(8, 4), UDim2.new(1, -16, 0, 22), true)
	local search = Instance.new("TextBox")
	search.Position = UDim2.fromOffset(8, 30)
	search.Size = UDim2.new(1, -16, 0, 24)
	search.BackgroundColor3 = PANEL
	search.BorderSizePixel = 0
	search.Font = FONT
	search.TextSize = 13
	search.TextColor3 = TEXT
	search.PlaceholderText = "search by name, ability or element"
	search.ClearTextOnFocus = false
	search.Text = ""
	search.Parent = left
	local filters = frame(left, "Filters", UDim2.fromOffset(8, 58), UDim2.new(1, -16, 0, 48), BG)
	local filterButtons = {}
	local names = { "All" }
	for _, element in { "Fire", "Water", "Wind", "Earth", "Light", "Darkness", "None" } do
		table.insert(names, element)
	end
	for index, name in names do
		local col, row = (index - 1) % 4, math.floor((index - 1) / 4)
		filterButtons[name] = button(filters, name, UDim2.fromOffset(col * 71, row * 24), UDim2.fromOffset(68, 22), function()
			set({ elementFilter = name })
		end)
	end
	local listFrame = Instance.new("ScrollingFrame")
	listFrame.Position = UDim2.fromOffset(8, 110)
	listFrame.Size = UDim2.new(1, -16, 1, -118)
	listFrame.BackgroundColor3 = PANEL
	listFrame.BorderSizePixel = 0
	listFrame.ScrollBarThickness = 6
	listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
	listFrame.Parent = left
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 2)
	listLayout.Parent = listFrame

	-- right: settings
	local right = frame(gui, "Settings", UDim2.new(1, -330, 0, 10), UDim2.new(0, 320, 1, -200), BG)
	text(right, "stage and playback", UDim2.fromOffset(8, 4), UDim2.new(1, -16, 0, 22), true)
	local y = 30
	local rows = {}
	for _, name in { "distance", "angle", "pitch", "count", "spread", "interval", "timeScale", "targetSpeed" } do
		rows[name] = numberField(right, name, UDim2.fromOffset(8, y))
		y += 26
	end
	for _, name in { "targetMode", "scenario", "background", "lighting", "camera", "captureCamera" } do
		rows[name] = optionField(right, name, UDim2.fromOffset(8, y))
		y += 26
	end
	text(right, "presets", UDim2.fromOffset(8, y), UDim2.fromOffset(90, 22))
	for index, amount in { 1, 5, 10, 20, 50 } do
		button(right, tostring(amount), UDim2.fromOffset(95 + (index - 1) * 44, y), UDim2.fromOffset(40, 22), function()
			preset(amount)
		end)
	end
	y += 30
	text(right, "components", UDim2.fromOffset(8, y), UDim2.fromOffset(200, 22), true)
	y += 24
	local componentsFrame = frame(right, "Components", UDim2.fromOffset(8, y), UDim2.new(1, -16, 0, 80), BG)
	y += 86
	text(right, "compare", UDim2.fromOffset(8, y), UDim2.fromOffset(90, 22), true)
	local labelA = text(right, "A: -", UDim2.fromOffset(8, y + 24), UDim2.new(1, -16, 0, 20))
	local labelB = text(right, "B: -", UDim2.fromOffset(8, y + 46), UDim2.new(1, -16, 0, 20))
	button(right, "set A", UDim2.fromOffset(200, y), UDim2.fromOffset(52, 22), function()
		set({ compareA = S.selected })
	end)
	button(right, "set B", UDim2.fromOffset(256, y), UDim2.fromOffset(52, 22), function()
		set({ compareB = S.selected })
	end)

	-- bottom: actions, status, report
	local bottom = frame(gui, "Bottom", UDim2.new(0, 10, 1, -180), UDim2.new(1, -20, 0, 170), BG)
	local actions = { { "Play", function()
		play(S.selected, "play")
	end, ACCENT }, { "Loop", function()
		loop(S.selected)
	end }, { "Stop", stop }, { "Clear", clear }, { "Capture (F6)", function()
		capture(S.selected)
	end }, { "Compare seq", function()
		compare(nil, nil, "sequential")
	end }, { "Compare sim", function()
		compare(nil, nil, "simultaneous")
	end }, { "Report", report }, { "Hide UI (F7)", function()
		L.ui.setVisible(false)
	end }, { "Return & exit", function()
		_G.MYEVfxLab.stopLab()
	end } }
	for index, action in actions do
		button(bottom, action[1], UDim2.fromOffset(8 + (index - 1) * 108, 6), UDim2.fromOffset(104, 26), action[2], action[3])
	end
	local status = text(bottom, "", UDim2.fromOffset(8, 36), UDim2.new(1, -16, 0, 20))
	local reportBox = Instance.new("TextBox")
	reportBox.Position = UDim2.fromOffset(8, 58)
	reportBox.Size = UDim2.new(1, -16, 1, -64)
	reportBox.BackgroundColor3 = PANEL
	reportBox.BorderSizePixel = 0
	reportBox.Font = Enum.Font.Code
	reportBox.TextSize = 12
	reportBox.TextColor3 = TEXT
	reportBox.TextXAlignment = Enum.TextXAlignment.Left
	reportBox.TextYAlignment = Enum.TextYAlignment.Top
	reportBox.TextWrapped = true
	reportBox.MultiLine = true
	reportBox.ClearTextOnFocus = false
	reportBox.TextEditable = false
	reportBox.Text = "Report appears here after a run (select all + Ctrl+C to copy). Everything is also printed to the Output with the prefix [VFXLAB-REPORT]."
	reportBox.Parent = bottom

	-- overlay for captures (separate gui: stays visible when the UI is hidden)
	local overlayGui = Instance.new("ScreenGui")
	overlayGui.Name = "MYEVfxLabOverlay"
	overlayGui.ResetOnSpawn = false
	overlayGui.DisplayOrder = 1001
	overlayGui.Enabled = false
	-- tiny "show again" button: the only thing on screen while the UI is hidden
	-- (never during a capture, which must stay clean)
	local showGui = Instance.new("ScreenGui")
	showGui.Name = "MYEVfxLabShow"
	showGui.ResetOnSpawn = false
	showGui.DisplayOrder = 1002
	showGui.Enabled = false
	local showButton = Instance.new("TextButton")
	showButton.Position = UDim2.new(1, -118, 1, -34)
	showButton.Size = UDim2.fromOffset(110, 26)
	showButton.BackgroundColor3 = Color3.fromRGB(62, 66, 78)
	showButton.BackgroundTransparency = 0.3
	showButton.BorderSizePixel = 0
	showButton.Font = Enum.Font.GothamBold
	showButton.TextSize = 12
	showButton.TextColor3 = TEXT
	showButton.Text = "Show UI (F7)"
	showButton.Parent = showGui
	showGui.Parent = playerGui
	local overlayLabel = Instance.new("TextLabel")
	overlayLabel.BackgroundTransparency = 1
	overlayLabel.Position = UDim2.new(0.5, -300, 0, 20)
	overlayLabel.Size = UDim2.fromOffset(600, 60)
	overlayLabel.Font = Enum.Font.GothamBold
	overlayLabel.TextSize = 20
	overlayLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	overlayLabel.TextStrokeTransparency = 0.2
	overlayLabel.Text = ""
	overlayLabel.Parent = overlayGui
	overlayGui.Parent = playerGui
	L.overlay = { gui = overlayGui, label = overlayLabel }

	gui.Parent = playerGui

	local ui = { gui = gui, rows = rows }
	local listButtons = {}

	function ui.refreshList()
		for _, child in listFrame:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		table.clear(listButtons)
		local visible = filteredEntries()
		for index, entry in visible do
			local b = button(listFrame, string.format("%s  [%s] %s", entry.key, tostring(entry.element or "-"), tostring(entry.version)), UDim2.fromOffset(0, 0), UDim2.new(1, -8, 0, 24), function()
				set({ selected = entry.key })
			end, if S.selected == entry.key then ACCENT else nil)
			b.LayoutOrder = index
			b.TextXAlignment = Enum.TextXAlignment.Left
			listButtons[entry.key] = b
		end
		listFrame.CanvasSize = UDim2.fromOffset(0, #visible * 26)
		for name, b in filterButtons do
			b.BackgroundColor3 = if S.elementFilter == name then ACCENT else Color3.fromRGB(62, 66, 78)
		end
	end

	function ui.refreshComponents()
		for _, child in componentsFrame:GetChildren() do
			child:Destroy()
		end
		local entry = findEntry(S.selected)
		local components = entry and entry.def.components or {}
		if #components == 0 then
			text(componentsFrame, "(this effect declares no components)", UDim2.fromOffset(4, 2), UDim2.new(1, -8, 0, 20))
			return
		end
		for index, name in components do
			local on = S.only == nil or S.only[name] == true
			local col, row = (index - 1) % 3, math.floor((index - 1) / 3)
			button(componentsFrame, (if on then "[x] " else "[ ] ") .. name, UDim2.fromOffset(4 + col * 100, 2 + row * 24), UDim2.fromOffset(96, 22), function()
				local only = {}
				for _, other in components do
					only[other] = S.only == nil or S.only[other] == true
				end
				only[name] = not only[name]
				local all = true
				for _, flag in only do
					all = all and flag
				end
				set({ only = if all then false else only })
			end, if on then ACCENT else nil)
		end
	end

	function ui.refresh()
		for name, row in rows do
			if row:IsA("TextBox") then
				row.Text = tostring(S[name])
			else
				row.Text = tostring(S[name])
			end
		end
		labelA.Text = "A: " .. tostring(S.compareA or "-")
		labelB.Text = "B: " .. tostring(S.compareB or "-")
		ui.refreshList()
		ui.refreshComponents()
	end

	function ui.refreshReport()
		reportBox.Text = L.lastReport ~= "" and L.lastReport or reportBox.Text
	end

	function ui.setStatus(value)
		status.Text = value
	end

	-- Shows / hides the lab UI together with the game's own interface (clean
	-- recordings). Hiding keeps every control and its state: showing again is the
	-- same gui, re-enabled. A focused text box is released so the keys reach the lab.
	function ui.setVisible(visible)
		if visible == gui.Enabled then
			ui.refreshShowButton()
			return
		end
		pcall(function()
			local focused = UserInputService:GetFocusedTextBox()
			if focused then
				focused:ReleaseFocus()
			end
		end)
		gui.Enabled = visible
		if not visible then
			for _, child in playerGui:GetChildren() do
				if child:IsA("ScreenGui") and child ~= gui and child ~= overlayGui and child ~= showGui and child.Enabled then
					child.Enabled = false
					table.insert(L.hiddenGuis, child)
				end
			end
		else
			for _, child in L.hiddenGuis do
				if child.Parent then
					child.Enabled = true
				end
			end
			table.clear(L.hiddenGuis)
		end
		ui.refreshShowButton()
	end

	function ui.isVisible()
		return gui.Enabled
	end

	-- The small "Show UI" button exists only while the UI is hidden outside a capture.
	function ui.refreshShowButton()
		showGui.Enabled = not gui.Enabled and not L.capturing
	end

	function ui.destroy()
		gui:Destroy()
		overlayGui:Destroy()
		showGui:Destroy()
	end

	table.insert(L.connections, showButton.MouseButton1Click:Connect(function()
		ui.setVisible(true)
	end))

	table.insert(L.connections, search.FocusLost:Connect(function()
		set({ search = search.Text })
	end))
	ui.refresh()
	return ui
end

-- LIFECYCLE -----------------------------------------------------------------------
local function stopLab()
	L.running = false
	stop()
	if captureThread then
		task.cancel(captureThread)
		captureThread = nil
	end
	L.capturing = false
	for _, connection in L.connections do
		connection:Disconnect()
	end
	table.clear(L.connections)
	if L.ui then
		L.ui.setVisible(true) -- gives the game its interface back
		L.ui.destroy()
	end
	if L.stage then
		L.stage:Destroy()
	end
	Vfx.unregister(PROBE_ID) -- the probe never outlives the lab
	for look in L.optionLooks do
		look.setOptions(nil) -- lab settings never outlive the lab
	end
	table.clear(L.optionLooks)
	for name, value in L.lightingBackup do
		pcall(function()
			Lighting[name] = value
		end)
	end
	local camera = workspace.CurrentCamera
	if camera and L.cameraBackup then
		camera.CameraType = L.cameraBackup.type
		camera.CameraSubject = L.cameraBackup.subject
		camera.FieldOfView = L.cameraBackup.fov
		if L.cameraBackup.type == Enum.CameraType.Scriptable then
			camera.CFrame = L.cameraBackup.cframe
		end
	end
	local root = characterRoot()
	if root and L.characterBackup then
		root.CFrame = L.characterBackup
	end
	if _G.MYEVfxLab and _G.MYEVfxLab._state == L then
		_G.MYEVfxLab = nil
	end
	say("stopped: stage removed, lighting, camera and character restored")
end

initStage()
if Vfx.preload then
	Vfx.preload() -- every registered effect's assets, with limited retries (Vfx/Preload), before the first run
end
if not OPTIONS.headless then
	L.ui = buildUi()
end
connect(RunService.Heartbeat, onHeartbeat)
-- The engine's own load errors ("ContentId: rbxassetid://N failed due to: ..."): they also cover textures
-- that a PreloadAsync reported as fine and then failed to draw. Recorded on the open run, by asset.
connect(game:GetService("LogService").MessageOut, function(message, messageType)
	if messageType == Enum.MessageType.MessageOutput or string.find(message, TAG, 1, true) then
		return
	end
	local contentId, reason = string.match(message, "(rbxassetid://%d+) failed due to: (.+)$")
	if contentId then
		assetFailed(L.run, contentId, "engine: " .. reason)
	end
end)
if L.ui then
	task.spawn(function()
		while L.running do
			local live = liveFrameStats()
			local counts = countEffects()
			L.ui.setStatus(string.format("live: %s fps avg | %s ms avg, p95 %s ms | memory %s MB | effects instances %d (emitters %d, beams %d, trails %d, meshes %d) | active handles %d | %s",
				live and fmt(live.avgFps, 0) or "n/a", live and fmt(live.avgMs) or "n/a", live and fmt(live.p95Ms) or "n/a", fmt(memoryMb(), 0),
				counts.total, counts.emitters, counts.beams, counts.trails, counts.meshes, #L.active, if L.loopKey then "looping " .. L.loopKey else (L.run and "measuring" or "idle")))
			task.wait(0.5)
		end
	end)
	-- The lab keys are function keys: they never type text, so they are honoured
	-- even when the engine marks the input as processed (a focused text box, a
	-- hidden interface). The listener lives on UserInputService, not on the gui,
	-- so it keeps working while the interface is disabled.
	connect(UserInputService.InputBegan, function(input)
		local key = input.KeyCode
		if key == Enum.KeyCode.F6 then
			capture(S.selected)
		elseif key == Enum.KeyCode.F7 then
			L.ui.setVisible(not L.ui.isVisible())
		elseif key == Enum.KeyCode.F8 then
			clear()
		end
	end)
end

_G.MYEVfxLab = {
	list = list,
	set = set,
	play = function(key)
		return play(key, "play")
	end,
	loop = loop,
	stop = stop,
	clear = clear,
	report = report,
	capture = function(key)
		return capture(key, "capture")
	end,
	compare = compare,
	preset = preset,
	ui = function(visible)
		if L.ui then
			L.ui.setVisible(visible ~= false)
		end
		return L.ui ~= nil and L.ui.isVisible()
	end,
	stopLab = stopLab,
	impostorProbe = impostorProbe,
	lookOptions = lookOptions,
	help = function()
		say("list() set{} play(key) loop(key) stop() clear() report() capture(key) compare(a, b, mode) preset(n) ui(bool) lookOptions(key, options?) impostorProbe(preset, sheets, overrides?) stopLab(); keys: F6 capture, F7 UI, F8 stop+clear")
	end,
	settings = S,
	_state = L,
}
local firstKey = entries()[1] and entries()[1].key
if firstKey and not S.selected then
	set({ selected = firstKey })
end
say("ready: " .. #entries() .. " effect(s). Selected: " .. tostring(S.selected) .. ". _G.MYEVfxLab.help() lists the commands.")
