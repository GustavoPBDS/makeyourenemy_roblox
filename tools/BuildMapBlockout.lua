-- Map blockout builder (V3). Run ONCE in Studio Edit mode (Command Bar or Run Script).
-- Not synced by Rojo. Builds Workspace.GameWorld only (refuses to replace an existing
-- one unless FORCE_REBUILD is set). The single exception is
-- MOVE_EXISTING_SPAWN: an existing SpawnLocation is slid (X/Z only) onto the plaza.
-- North = -Z. All positions are (X, Z); ground level is BASE_Y.
local BASE_Y = 0
local MAP_RADIUS = 400
local PATH_WIDTH = 12
local MAIN_PATH_WIDTH = 18
local MOVE_EXISTING_SPAWN = true

local SECTORS = {
	Plaza = { pos = Vector2.new(0, 80), radius = 60, label = "SPAWN / PLAZA", color = Color3.fromRGB(185, 178, 165) },
	BossGate = { pos = Vector2.new(0, -260), radius = 60, label = "BOSS GATE", color = Color3.fromRGB(238, 243, 252) },
	Ruins = { pos = Vector2.new(-250, 40), radius = 55, label = "RUINS", color = Color3.fromRGB(125, 125, 118) },
	Training = { pos = Vector2.new(-210, 213), radius = 55, label = "TRAINING", color = Color3.fromRGB(190, 155, 115) },
	Collection = { pos = Vector2.new(0, 283), radius = 55, label = "COLLECTION", color = Color3.fromRGB(120, 158, 188) },
	Contracts = { pos = Vector2.new(275, 105), radius = 55, label = "CONTRACTS", color = Color3.fromRGB(150, 138, 180) },
	Expansion = { pos = Vector2.new(205, -10), radius = 65, label = "EXPANSION (reserved)", color = Color3.fromRGB(125, 160, 100) },
	Dock = { pos = Vector2.new(187, 213), label = "DOCK", color = Color3.fromRGB(205, 192, 155) }, -- elongated, built below
}

-- Simple blocks per sector, kept away from the arriving path: { name, dx, dz, sizeX, sizeY, sizeZ }
local BLOCKS = {
	Ruins = {
		{ "Wall", -24, -26, 30, 14, 4 }, { "Wall", -40, -4, 4, 9, 24 }, { "Pillar", 0, -38, 5, 20, 5 },
		{ "Pillar", -30, 26, 5, 11, 5 }, { "Rubble", -12, -12, 10, 3, 8 },
	},
	Training = {
		{ "Shed", -34, 10, 12, 9, 20 }, { "Target", -10, 32, 6, 7, 1 }, { "Target", 2, 34, 6, 7, 1 },
		{ "Dummy", -30, -18, 2, 6, 2 }, { "Dummy", -20, -26, 2, 6, 2 },
	},
	Collection = {
		{ "Gallery", 0, 28, 44, 18, 20 }, { "Pedestal", -30, -4, 4, 3, 4 }, { "Pedestal", 30, -4, 4, 3, 4 }, { "Pedestal", -36, 12, 4, 3, 4 },
	},
	Contracts = { { "Building", 28, 0, 24, 16, 36 }, { "Board", 2, 32, 12, 9, 1 } },
	Expansion = { { "Marker", -40, -40, 2, 6, 2 }, { "Marker", 40, -40, 2, 6, 2 }, { "Marker", -40, 40, 2, 6, 2 }, { "Marker", 40, 40, 2, 6, 2 } },
}

-- Frozen Forest: overlapping lobes form a band across the north half. { x, z, radius }
local FOREST_LOBES = {
	{ 0, -250, 150 }, { -140, -220, 130 }, { 140, -225, 125 }, { -255, -150, 100 }, { 260, -175, 85 },
	{ -95, -320, 65 }, { 100, -318, 68 }, { -235, -235, 68 }, { 235, -240, 64 },
}
local FOREST_COLORS = {
	Color3.fromRGB(214, 226, 242), Color3.fromRGB(200, 218, 238), Color3.fromRGB(222, 232, 245),
	Color3.fromRGB(190, 212, 236), Color3.fromRGB(208, 222, 240),
}
-- Grass bumps that break the perfect circle on the south rim. { x, z, radius }
local EDGE_BUMPS = { { 340, 120, 55 }, { 130, 340, 58 }, { -120, 345, 52 }, { -330, 150, 56 } }

local GATE_HEIGHT = 50
local GATE_APPROACH = 22 -- the main path stops this far in front of the gate
local CLEARING_TREE_GAP = 6 -- trees start this far outside the clearing
local ENTRANCE_HALF_WIDTH = 30 -- tree-free corridor south of the gate
local RIM_TREES = 26 -- denser border around the clearing
local TREE_COUNT = 150
local TREE_SPACING = 18
local TREE_SEED = 7
local DARK = Color3.fromRGB(28, 22, 40)
local GRASS = Color3.fromRGB(95, 140, 85)

local ROOT_NAME = "GameWorld"
local FORCE_REBUILD = false -- true: DESTROYS the existing GameWorld, including manual work inside it
local FOLDER_NAMES = { Plaza = "SpawnPlaza", Training = "TrainingArea", Expansion = "ExpansionField" }

if workspace:FindFirstChild("MapBlockout") then
	error("Old Workspace.MapBlockout found: run tools/MigrateToGameWorld.lua instead. Nothing was changed.")
end
local old = workspace:FindFirstChild(ROOT_NAME)
if old and not FORCE_REBUILD then
	error("Workspace.GameWorld already exists. Set FORCE_REBUILD = true to replace it. Nothing was changed.")
elseif old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = ROOT_NAME

local function part(parent, name, size, cframe, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Flat disc whose top is `top` studs above BASE_Y.
local function disc(parent, name, pos, radius, top, color, material, thickness)
	thickness = thickness or 1
	local p = part(parent, name, Vector3.new(thickness, radius * 2, radius * 2),
		CFrame.new(pos.X, BASE_Y + top - thickness / 2, pos.Y) * CFrame.Angles(0, 0, math.rad(90)), color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Flat strip between two (X, Z) points whose top is `top` studs above BASE_Y.
local function strip(parent, name, from, to, width, top, color, material)
	local y = BASE_Y + top - 0.5
	local a, b = Vector3.new(from.X, y, from.Y), Vector3.new(to.X, y, to.Y)
	return part(parent, name, Vector3.new(width, 1, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, material)
end

-- Block standing on the ground at (x, z).
local function block(parent, name, x, z, size, color, material)
	return part(parent, name, size, CFrame.new(x, BASE_Y + 0.2 + size.Y / 2, z), color, material)
end

-- Small world-space sign (shrinks with distance, hidden behind geometry).
local function label(parent, text, pos, height)
	local anchor = part(parent, "Label", Vector3.one, CFrame.new(pos.X, BASE_Y + height, pos.Y), DARK)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(36, 6)
	gui.MaxDistance = 500
	gui.Parent = anchor
	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundColor3 = Color3.new(0, 0, 0)
	textLabel.BackgroundTransparency = 0.4
	textLabel.TextColor3 = Color3.new(1, 1, 1)
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextScaled = true
	textLabel.Text = text
	textLabel.Parent = gui
end

local function folderIn(parent, name)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- Base ground
do
	local base = folderIn(root, "Base")
	disc(base, "Ground", Vector2.zero, MAP_RADIUS, 0.1, GRASS, Enum.Material.Grass, 4)
	for _, bump in EDGE_BUMPS do
		disc(base, "EdgeBump", Vector2.new(bump[1], bump[2]), bump[3], 0.09, GRASS, Enum.Material.Grass, 4)
	end
end

-- Sectors: floor, label, straight path from the plaza edge, simple blocks
local paths = folderIn(root, "Paths")
local forest = folderIn(root, "FrozenForest")
local folders = {}
local plaza = SECTORS.Plaza
for name, sector in SECTORS do
	local folder = folderIn(name == "BossGate" and forest or root, FOLDER_NAMES[name] or name)
	folders[name] = folder
	label(folder, sector.label, sector.pos, name == "BossGate" and GATE_HEIGHT + 8 or 22)

	if sector.radius then
		disc(folder, "Floor", sector.pos, sector.radius, name == "Plaza" and 0.35 or 0.2, sector.color,
			name == "BossGate" and Enum.Material.Snow or nil)
	end
	if name ~= "Plaza" then
		local dir = (sector.pos - plaza.pos).Unit
		local isMain = name == "BossGate"
		-- The main path stops in front of the gate; the others stop halfway into their area.
		local stop = isMain and sector.pos + Vector2.new(0, GATE_APPROACH) or sector.pos - dir * (sector.radius or 0) / 2
		strip(paths, "To" .. name, plaza.pos + dir * (plaza.radius - 10), stop, isMain and MAIN_PATH_WIDTH or PATH_WIDTH, 0.3,
			Color3.fromRGB(205, 185, 140), Enum.Material.Sand)
	end
	for _, b in BLOCKS[name] or {} do
		block(folder, b[1], sector.pos.X + b[2], sector.pos.Y + b[3], Vector3.new(b[4], b[5], b[6]),
			Color3.fromRGB(150, 150, 150), Enum.Material.Concrete)
	end
end

-- Plaza: low dais with four posts marking the spawn
do
	local folder = folders.Plaza
	disc(folder, "SpawnDais", plaza.pos, 12, 0.6, Color3.fromRGB(225, 215, 190))
	for _, offset in { Vector2.new(-12, -12), Vector2.new(12, -12), Vector2.new(-12, 12), Vector2.new(12, 12) } do
		block(folder, "Post", plaza.pos.X + offset.X, plaza.pos.Y + offset.Y, Vector3.new(3, 14, 3),
			Color3.fromRGB(150, 150, 150), Enum.Material.Concrete)
	end
end

-- Frozen Forest: snow band, entrance posts, dense rim around the clearing, scattered trees
do
	local gate = SECTORS.BossGate.pos
	local treeFree = SECTORS.BossGate.radius + CLEARING_TREE_GAP
	for i, lobe in FOREST_LOBES do
		disc(forest, "Snow", Vector2.new(lobe[1], lobe[2]), lobe[3], 0.1 + i * 0.01,
			FOREST_COLORS[(i - 1) % #FOREST_COLORS + 1], Enum.Material.Snow)
	end
	local entranceZ = FOREST_LOBES[1][2] + FOREST_LOBES[1][3] - 4
	label(forest, "FROZEN FOREST", Vector2.new(0, entranceZ - 20), 26)
	for _, x in { -ENTRANCE_HALF_WIDTH, ENTRANCE_HALF_WIDTH } do
		block(forest, "EntrancePost", x, entranceZ, Vector3.new(4, 16, 4), DARK, Enum.Material.Slate)
	end

	local trees = folderIn(forest, "Trees")
	local random = Random.new(TREE_SEED)
	local placed = {}
	local function tryPlace(pos, spacing)
		local inForest = false
		for _, lobe in FOREST_LOBES do
			if (pos - Vector2.new(lobe[1], lobe[2])).Magnitude < lobe[3] - 8 then
				inForest = true
				break
			end
		end
		if not inForest or pos.Magnitude > MAP_RADIUS - 10 or (pos - gate).Magnitude < treeFree then
			return
		end
		if math.abs(pos.X) < ENTRANCE_HALF_WIDTH and pos.Y > gate.Y then
			return -- keep the entrance and main path open
		end
		for _, other in placed do
			if (pos - other).Magnitude < spacing then
				return
			end
		end
		table.insert(placed, pos)
		local scale = random:NextNumber(0.8, 1.6)
		local turn = CFrame.Angles(0, random:NextNumber(0, math.pi), 0)
		part(trees, "Trunk", Vector3.new(2, 8, 2) * scale, CFrame.new(pos.X, BASE_Y + 0.2 + 4 * scale, pos.Y) * turn,
			Color3.fromRGB(90, 65, 45), Enum.Material.Wood)
		part(trees, "Foliage", Vector3.new(9, 16, 9) * scale, CFrame.new(pos.X, BASE_Y + 0.2 + 14 * scale, pos.Y) * turn,
			Color3.fromRGB(70, 120, 110))
	end

	for i = 1, RIM_TREES do
		local angle = (i + random:NextNumber(-0.3, 0.3)) / RIM_TREES * math.pi * 2
		local distance = treeFree + random:NextNumber(2, 20)
		tryPlace(gate + Vector2.new(math.cos(angle), math.sin(angle)) * distance, 11)
	end
	for _ = 1, TREE_COUNT * 15 do
		if #placed >= TREE_COUNT then
			break
		end
		tryPlace(Vector2.new(random:NextNumber(-MAP_RADIUS, MAP_RADIUS), random:NextNumber(-MAP_RADIUS, -40)), TREE_SPACING)
	end
end

-- Boss Gate: dark gate in the open clearing, with two ice patches off the path
do
	local folder = folders.BossGate
	local gate = SECTORS.BossGate.pos
	disc(folder, "Ice", gate + Vector2.new(-36, 10), 12, 0.25, Color3.fromRGB(150, 210, 240), Enum.Material.Ice)
	disc(folder, "Ice", gate + Vector2.new(34, -24), 10, 0.25, Color3.fromRGB(150, 210, 240), Enum.Material.Ice)

	local gateModel = Instance.new("Model")
	gateModel.Name = "Gate"
	gateModel.Parent = folder
	block(gateModel, "PillarL", gate.X - 18, gate.Y, Vector3.new(10, GATE_HEIGHT, 10), DARK, Enum.Material.Slate)
	block(gateModel, "PillarR", gate.X + 18, gate.Y, Vector3.new(10, GATE_HEIGHT, 10), DARK, Enum.Material.Slate)
	block(gateModel, "ButtressL", gate.X - 28, gate.Y, Vector3.new(10, GATE_HEIGHT * 0.45, 14), DARK, Enum.Material.Slate)
	block(gateModel, "ButtressR", gate.X + 28, gate.Y, Vector3.new(10, GATE_HEIGHT * 0.45, 14), DARK, Enum.Material.Slate)
	part(gateModel, "Lintel", Vector3.new(50, 9, 12), CFrame.new(gate.X, BASE_Y + 0.2 + GATE_HEIGHT - 4.5, gate.Y), DARK, Enum.Material.Slate)
	local portal = block(gateModel, "Portal", gate.X, gate.Y, Vector3.new(26, GATE_HEIGHT - 9, 1), Color3.fromRGB(70, 40, 120), Enum.Material.Neon)
	portal.Transparency = 0.4
end

-- Dock: elongated shore, platform pointing out of the map, small water area
do
	local folder = folders.Dock
	local dock = SECTORS.Dock.pos
	local out = dock.Unit
	local side = Vector2.new(-out.Y, out.X)
	strip(folder, "Shore", dock - side * 50, dock + side * 50, 40, 0.2, SECTORS.Dock.color)
	local water = disc(folder, "Water", dock + out * 65, 50, 0.25, Color3.fromRGB(50, 120, 200), Enum.Material.Glass)
	water.Transparency = 0.3
	strip(folder, "Platform", dock + out * 10, dock + out * 70, 14, 1.2, Color3.fromRGB(140, 100, 60), Enum.Material.WoodPlanks)
	block(folder, "Storage", dock.X - side.X * 34, dock.Y - side.Y * 34, Vector3.new(14, 10, 14), Color3.fromRGB(150, 150, 150), Enum.Material.Concrete)
end

-- Spawn: create one if the place has none; otherwise slide the existing one onto the plaza
do
	local spawns = {}
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			table.insert(spawns, descendant)
		end
	end
	if #spawns == 0 then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Spawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(12, 1, 12)
		spawn.CFrame = CFrame.new(plaza.pos.X, BASE_Y + 0.9, plaza.pos.Y)
		spawn.Parent = folders.Plaza
	elseif #spawns == 1 and MOVE_EXISTING_SPAWN then
		local spawn = spawns[1]
		local shift = Vector3.new(plaza.pos.X - spawn.Position.X, 0, plaza.pos.Y - spawn.Position.Z)
		if shift.Magnitude > 1 then
			spawn.CFrame += shift
			print(`Moved {spawn:GetFullName()} to the plaza (X/Z only)`)
		end
	else
		warn(`{#spawns} SpawnLocations found; none was moved. Plaza center is ({plaza.pos.X}, {plaza.pos.Y}).`)
	end
end

root.Parent = workspace
game:GetService("ChangeHistoryService"):SetWaypoint("Build GameWorld")
print(`GameWorld (blockout V3) built: {#root:GetDescendants()} instances`)
