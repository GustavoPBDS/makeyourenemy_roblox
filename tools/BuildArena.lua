-- Public arena builder (v1). Run ONCE in Studio Edit mode (Command Bar or Run Script).
-- Not synced by Rojo. Rebuilds Workspace.GameWorld.Arena only (manual edits inside it are lost).
-- The Boss Gate is CLONED from the forest; the original is never modified.
-- The server needs the parts named Center, PlayerSpawn and BossSpawn (see GameConfig.Arena).
local CENTER = Vector3.new(0, 0, 1400) -- far south of the 400-stud map
local FLOOR_RADIUS = 95 -- keep below GameConfig.Arena.Radius (100)
local WALL_HEIGHT = 16
local WALL_SEGMENTS = 28
local GATE_SOURCE = { "GameWorld", "FrozenForest", "BossGate" }
local GATE_OFFSET = Vector3.new(0, 0, 76) -- south edge of the arena
local GATE_YAW = 180 -- degrees; change if the copy faces away from the arena
local GATE_SINK = 0 -- studs to lower the copy if it floats (or raise with a negative value)
local PLAYER_SPAWN_OFFSET = Vector3.new(0, 0, 50)
local BOSS_SPAWN_OFFSET = Vector3.new(0, 0, -25)
local SNOW_RADIUS = 34
local SEED = 5

local FLOOR_COLOR = Color3.fromRGB(96, 98, 108)
local WALL_COLOR = Color3.fromRGB(58, 58, 68)
local SNOW = Color3.fromRGB(244, 247, 252)
local ICE = Color3.fromRGB(205, 227, 242)

local world = workspace:FindFirstChild("GameWorld")
if not world then
	error("Workspace.GameWorld not found. Nothing was changed.")
end
local old = world:FindFirstChild("Arena")
if old then
	old:Destroy()
end
local arena = Instance.new("Folder")
arena.Name = "Arena"
local rng = Random.new(SEED)

local function part(parent, name, size, cframe, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = collide
	p.CanTouch = false
	p.Parent = parent
	return p
end

local function disc(parent, name, position, radius, top, color, material)
	local p = part(parent, name, Vector3.new(4, radius * 2, radius * 2),
		CFrame.new(position.X, CENTER.Y + top - 2, position.Z) * CFrame.Angles(0, 0, math.rad(90)), color, material, true)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Invisible marker lying on the floor; the server reads its Position.
local function marker(name, offset)
	local p = part(arena, name, Vector3.new(4, 0.2, 4), CFrame.new(CENTER + offset), FLOOR_COLOR, Enum.Material.SmoothPlastic, false)
	p.Transparency = 1
	p.CanQuery = false
	return p
end

-- Combat floor and boundary wall
local structure = Instance.new("Folder")
structure.Name = "Structure"
structure.Parent = arena
disc(structure, "Floor", CENTER, FLOOR_RADIUS, 0, FLOOR_COLOR, Enum.Material.Slate)
local segmentWidth = 2 * math.pi * FLOOR_RADIUS / WALL_SEGMENTS + 1
for i = 1, WALL_SEGMENTS do
	local angle = i / WALL_SEGMENTS * math.pi * 2
	local position = CENTER + Vector3.new(math.cos(angle), 0, math.sin(angle)) * FLOOR_RADIUS + Vector3.new(0, WALL_HEIGHT / 2 - 1, 0)
	part(structure, "Wall", Vector3.new(segmentWidth, WALL_HEIGHT, 4),
		CFrame.lookAt(position, Vector3.new(CENTER.X, position.Y, CENTER.Z)), WALL_COLOR, Enum.Material.Basalt, true)
end

marker("Center", Vector3.zero)
marker("PlayerSpawn", PLAYER_SPAWN_OFFSET)
marker("BossSpawn", BOSS_SPAWN_OFFSET)

-- Snowy corner around the gate
local gatePosition = CENTER + GATE_OFFSET
local snow = Instance.new("Folder")
snow.Name = "GateSnow"
snow.Parent = arena
disc(snow, "Snow", gatePosition - Vector3.new(0, 0, 8), SNOW_RADIUS, 0.15, SNOW, Enum.Material.Snow)
for _ = 1, 9 do
	local angle = rng:NextNumber(0, math.pi * 2)
	local spot = gatePosition + Vector3.new(math.cos(angle), 0, math.sin(angle) * 0.6) * rng:NextNumber(12, 26)
	local mound = part(snow, "Mound", Vector3.new(rng:NextNumber(5, 9), rng:NextNumber(1.5, 3), rng:NextNumber(4, 8)),
		CFrame.new(spot.X, CENTER.Y + 0.4, spot.Z) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), SNOW, Enum.Material.Snow, false)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = mound
end
for _, side in { -1, 1 } do
	for _ = 1, 5 do
		local tall = rng:NextNumber(3, 8)
		local wide = rng:NextNumber(0.8, 1.6)
		local shard = part(snow, "IceShard", Vector3.new(wide, tall, wide),
			CFrame.new(gatePosition.X + side * rng:NextNumber(14, 22), CENTER.Y + tall / 2 - 0.6, gatePosition.Z + rng:NextNumber(-6, 4))
				* CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber(0, 3), rng:NextNumber(-0.35, 0.35)), ICE, Enum.Material.Ice, false)
		shard.Transparency = 0.2
	end
end

-- Copy of the existing Boss Gate (decorative here)
local source = workspace
for _, name in GATE_SOURCE do
	source = source and source:FindFirstChild(name)
end
local gateCopied = false
if source then
	local gate = Instance.new("Model")
	gate.Name = "BossGate"
	if source:IsA("Model") or source:IsA("BasePart") then
		source:Clone().Parent = gate
	else
		for _, child in source:GetChildren() do
			child:Clone().Parent = gate
		end
	end
	if gate:FindFirstChildWhichIsA("BasePart", true) then
		for _, descendant in gate:GetDescendants() do
			if descendant:IsA("BaseScript") or descendant:IsA("ProximityPrompt") then
				descendant:Destroy()
			end
		end
		gate.Parent = arena
		local pivot = gate:GetPivot()
		gate:PivotTo(CFrame.new(pivot.Position) * CFrame.Angles(0, math.rad(GATE_YAW), 0) * pivot.Rotation)
		local boxCFrame, boxSize = gate:GetBoundingBox()
		local bottom = boxCFrame.Position.Y - boxSize.Y / 2
		gate:PivotTo(gate:GetPivot() + Vector3.new(gatePosition.X - boxCFrame.Position.X, CENTER.Y - bottom - GATE_SINK, gatePosition.Z - boxCFrame.Position.Z))
		gateCopied = true
	else
		gate:Destroy()
	end
end
if not gateCopied then
	warn("Boss Gate not found at Workspace." .. table.concat(GATE_SOURCE, ".") .. "; the arena was built without the gate copy.")
end

arena.Parent = world
game:GetService("ChangeHistoryService"):SetWaypoint("Build Arena")
print(`Arena built at {CENTER}: {#arena:GetDescendants()} instances, gate copied = {gateCopied}`)
