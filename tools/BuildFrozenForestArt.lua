-- Frozen Forest art pass (v1). Run ONCE in Studio Edit mode (Command Bar or Run Script).
-- Not synced by Rojo. Scope:
--   * Workspace.GameWorld.FrozenForest: replaces only the children named in GENERATED.
--   * Workspace.Terrain: writes snow only inside the forest outline (other voxels are kept).
--   * ServerStorage.EnvironmentAssets.FrozenForest: reusable tree templates. A template you
--     put there yourself (same name, pivot at the trunk base) is used instead of the generated one.
-- North = -Z. The gate faces south (+Z).
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local SEED = 11
local MAP_RADIUS = 400
local GATE = Vector2.new(0, -260)
local CLEARING = Vector2.new(0, -238)
local CLEARING_RADIUS = 80 -- average; the outline is irregular
local SNOW_BASE = 2.2 -- snow depth above the old ground
local TREE_LIMIT = 110
local TREE_SPACING = 27
local TREE_SCALE = { 0.86, 1.04 }
local BUSH_COUNT = 55
local GATE_SCALE = 0.8 -- design is ~22 studs tall; 0.8 gives ~18
local USE_CSG = true -- merge each tree's trunk/roots/branches into one union
local REBUILD_TEMPLATES = true -- regenerate script-made templates (never touches your own)

local GENERATED = { "Snow", "EntrancePost", "Label", "Trees", "BossGate", "Vegetation", "Rocks", "IceShards", "Path" }
-- Forest outline, same lobes as the approved V3 blockout. { x, z, radius }
local LOBES = {
	{ 0, -250, 150 }, { -140, -220, 130 }, { 140, -225, 125 }, { -255, -150, 100 }, { 260, -175, 85 },
	{ -95, -320, 65 }, { 100, -318, 68 }, { -235, -235, 68 }, { 235, -240, 64 },
}
local ICE_PATCHES = { { -45, -228, 13 }, { 38, -272, 10 }, { -150, -190, 12 } }
local TREE_SPECS = {
	{ name = "ElderTreeA", style = "broad", height = 44, radius = 3.0, lean = 0.05, limbs = 5, roots = 7, weight = 4, seed = 101 },
	{ name = "ElderTreeB", style = "tiered", height = 52, radius = 2.7, lean = 0.03, tiers = 5, roots = 6, weight = 4, seed = 202 },
	{ name = "ElderTreeC", style = "broad", height = 36, radius = 2.4, lean = 0.12, limbs = 4, roots = 6, weight = 3, seed = 303 },
	{ name = "AncientTree", style = "broad", height = 58, radius = 4.3, lean = 0.04, limbs = 6, roots = 9, weight = 1, seed = 404 },
}

local SNOW = Color3.fromRGB(244, 247, 252)
local SNOW_SOFT = Color3.fromRGB(226, 234, 243)
local FROST_SHADE = Color3.fromRGB(178, 197, 213)
local FROST = Color3.fromRGB(214, 224, 233)
local BARK = Color3.fromRGB(98, 90, 86)
local BARK_DARK = Color3.fromRGB(72, 66, 65)
local ICE = Color3.fromRGB(205, 227, 242)
local STONE = Color3.fromRGB(62, 60, 68)
local STONE_DARK = Color3.fromRGB(42, 40, 48)
local STONE_LIGHT = Color3.fromRGB(86, 84, 94)
local IRON = Color3.fromRGB(50, 48, 54)
local BRONZE = Color3.fromRGB(96, 84, 60)
local DOOR = Color3.fromRGB(40, 36, 38)
local DOOR_PANEL = Color3.fromRGB(52, 46, 47)
local BLACK = Color3.fromRGB(12, 11, 14)
local RUNE = Color3.fromRGB(132, 146, 162)
local PATH_STONE = Color3.fromRGB(122, 126, 136)

local M = Enum.Material
local UP = Vector3.yAxis
local TURN_X_TO_LOOK = CFrame.Angles(0, math.rad(90), 0) -- after lookAt: local X points at the target
local VERTICAL = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis (X) pointing up
local FACING = CFrame.Angles(0, math.rad(90), 0) -- cylinder axis (X) pointing at the viewer (Z)

local terrain = Workspace.Terrain
local world = Workspace:FindFirstChild("GameWorld")
local forest = world and world:FindFirstChild("FrozenForest")
if not forest then
	error("Workspace.GameWorld.FrozenForest not found. Nothing was changed.")
end

local rng = Random.new(SEED)
local function rand(a, b)
	return rng:NextNumber(a, b)
end

---------------------------------------------------------------- builders
local function make(parent, shape, size, cframe, color, material, collide)
	local p
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
		p.Shape = Enum.PartType[shape]
	end
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.Parent = parent
	return p
end

-- Ellipsoid (visual only).
local function blob(parent, size, cframe, color, material)
	local p = make(parent, "Block", size, cframe, color, material or M.Snow)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function tube(parent, a, b, radius, color, material)
	local length = (b - a).Magnitude
	return make(parent, "Cylinder", Vector3.new(length + radius * 0.6, radius * 2, radius * 2),
		CFrame.lookAt((a + b) / 2, b) * TURN_X_TO_LOOK, color, material)
end

-- Cubic Bezier sampled into n segments.
local function curve(p0, p1, p2, p3, n)
	local points = {}
	for i = 0, n do
		local t = i / n
		local u = 1 - t
		points[i + 1] = p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
	end
	return points
end

-- Tapered tube along a polyline. Returns the created parts.
local function limb(parent, points, r0, r1, c0, c1, material, knotEvery)
	local parts = {}
	local last = #points - 1
	for i = 1, last do
		local t = (i - 1) / last
		local radius = r0 + (r1 - r0) * t
		local color = c0:Lerp(c1, t)
		table.insert(parts, tube(parent, points[i], points[i + 1], radius, color, material))
		if knotEvery and i % knotEvery == 0 then
			table.insert(parts, make(parent, "Ball", Vector3.one * radius * 2.3, CFrame.new(points[i + 1]), color, material))
		end
	end
	return parts
end

local function folderIn(parent, name)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- CSG merge (visual only). On failure the loose parts are kept.
local function merge(parts, name, parent)
	if not USE_CSG or #parts < 2 then
		return false
	end
	local others = table.clone(parts)
	local first = table.remove(others, 1)
	local ok, result = pcall(function()
		return first:UnionAsync(others, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Automatic)
	end)
	if not ok or not result then
		warn(`CSG merge failed for {name} (loose parts kept): {result}`)
		return false
	end
	result.Name = name
	result.Anchored = true
	result.CanCollide = false
	result.CanQuery = false
	result.CanTouch = false
	result.UsePartColor = false
	result.Parent = parent
	for _, p in parts do
		p:Destroy()
	end
	return true
end

---------------------------------------------------------------- shape of the land
local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- > 0 inside the forest (studs from the outline).
local function edgeDistance(x, z)
	local best = -math.huge
	for _, lobe in LOBES do
		local dx, dz = x - lobe[1], z - lobe[2]
		best = math.max(best, lobe[3] - math.sqrt(dx * dx + dz * dz))
	end
	return math.min(best, MAP_RADIUS - math.sqrt(x * x + z * z))
end

-- > 0 inside the clearing (irregular outline).
local function clearingDepth(x, z)
	local dx, dz = x - CLEARING.X, z - CLEARING.Y
	local a = math.atan2(dz, dx)
	local radius = CLEARING_RADIUS + 9 * math.sin(2 * a + 0.6) + 6 * math.sin(3 * a + 1.9) + 4 * math.sin(5 * a)
	return radius - math.sqrt(dx * dx + dz * dz)
end

-- Inner path: enters at the south edge and winds gently to the clearing.
local function pathX(z)
	return 5 * math.sin((z + 100) / 40) * smooth((z + 235) / 40)
end
local function pathDepth(x, z)
	if z < -250 or z > -80 then
		return -math.huge
	end
	return 12 - math.abs(x - pathX(z))
end

local mounds = {}
for _ = 1, 45 do
	table.insert(mounds, { x = rand(-380, 380), z = rand(-390, -60), r = rand(9, 20), h = rand(1.5, 4.5) })
end

-- Snow surface height above the old ground, and whether the spot is ice.
local function height(x, z)
	local d = edgeDistance(x, z) + math.noise(x / 35, z / 35, 3.1) * 10
	if d <= 0 then
		return 0, false
	end
	local open = math.max(smooth((clearingDepth(x, z) + 8) / 22), smooth((pathDepth(x, z) + 4) / 10))
	local rough = 1 - open
	local h = SNOW_BASE + math.noise(x / 55, z / 55, 1.7) * 2.4 * (0.3 + 0.7 * rough) + math.noise(x / 17, z / 17, 9.3) * 0.9 * rough
	if rough > 0.01 then
		for _, m in mounds do
			local dx, dz = x - m.x, z - m.z
			local q = (dx * dx + dz * dz) / (m.r * m.r)
			if q < 3 then
				h += m.h * math.exp(-2.5 * q) * rough
			end
		end
	end
	-- Level ground around the gate.
	local gx, gz = x - GATE.X, z - GATE.Y
	local nearGate = smooth((math.sqrt(gx * gx + gz * gz) - 14) / 14)
	h = SNOW_BASE + (h - SNOW_BASE) * nearGate

	local icy = false
	for _, patch in ICE_PATCHES do
		local dx, dz = x - patch[1], z - patch[2]
		if dx * dx + dz * dz < patch[3] * patch[3] then
			icy = true
			h = SNOW_BASE - 0.4
		end
	end
	return math.max(h, 1.2) * smooth(d / 22), icy
end

---------------------------------------------------------------- 1. clean previous pass / blockout
for _, child in forest:GetChildren() do
	if table.find(GENERATED, child.Name) then
		child:Destroy()
	end
end

---------------------------------------------------------------- 2. snow terrain
do
	local MIN_X, MAX_X, MIN_Z, MAX_Z, MIN_Y, MAX_Y = -404, 404, -404, -36, -4, 16
	local region = Region3.new(Vector3.new(MIN_X, MIN_Y, MIN_Z), Vector3.new(MAX_X, MAX_Y, MAX_Z))
	local materials, occupancy = terrain:ReadVoxels(region, 4)
	local size = materials.Size
	for ix = 1, size.X do
		local x = MIN_X + (ix - 0.5) * 4
		for iz = 1, size.Z do
			local z = MIN_Z + (iz - 0.5) * 4
			local h, icy = height(x, z)
			if h > 0.5 then
				for iy = 1, size.Y do
					local bottom = MIN_Y + (iy - 1) * 4
					local filled = math.clamp((h - bottom) / 4, 0, 1)
					if filled < 0.02 then
						filled = 0
					end
					occupancy[ix][iy][iz] = filled
					materials[ix][iy][iz] = if filled == 0 then M.Air elseif icy then M.Glacier else M.Snow
				end
			end
		end
	end
	terrain:WriteVoxels(region, 4, materials, occupancy)
end

-- Half-buried boulders (terrain rock), some on the rim of the clearing.
local rocks = {}
do
	local function addRock(x, z)
		local radius = rand(3, 6.5)
		local h = height(x, z)
		terrain:FillBall(Vector3.new(x, h - radius * 0.35, z), radius, M.Rock)
		terrain:FillBall(Vector3.new(x + rand(-1, 1) * radius * 0.7, h - radius * 0.5, z + rand(-1, 1) * radius * 0.7), radius * 0.65, M.Rock)
		table.insert(rocks, { x = x, z = z, r = radius, h = h })
	end
	local rim, deep, tries = 0, 0, 0
	while (rim < 14 or deep < 22) and tries < 5000 do
		tries += 1
		local x, z = rand(-390, 390), rand(-395, -50)
		local cd = clearingDepth(x, z)
		if pathDepth(x, z) < -4 and (Vector2.new(x, z) - GATE).Magnitude > 30 then
			if rim < 14 and math.abs(cd) < 8 then
				rim += 1
				addRock(x, z)
			elseif deep < 22 and cd < -12 and edgeDistance(x, z) > 10 then
				deep += 1
				addRock(x, z)
			end
		end
	end
end

task.wait(1) -- let terrain collision update before measuring the ground

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { terrain }
local function groundY(x, z)
	local hit = Workspace:Raycast(Vector3.new(x, 80, z), Vector3.new(0, -100, 0), rayParams)
	return if hit then hit.Position.Y else height(x, z)
end

---------------------------------------------------------------- 3. tree templates
local assetRoot = ServerStorage:FindFirstChild("EnvironmentAssets") or folderIn(ServerStorage, "EnvironmentAssets")
local forestAssets = assetRoot:FindFirstChild("FrozenForest") or folderIn(assetRoot, "FrozenForest")

local function buildTree(spec)
	local r = Random.new(spec.seed)
	local function rn(a, b)
		return r:NextNumber(a, b)
	end
	local model = Instance.new("Model")
	model.Name = spec.name
	model.Parent = forestAssets
	local H, R = spec.height, spec.radius
	local tiered = spec.style == "tiered"
	local wood = {}
	local function woodLimb(points, r0, r1, c0, c1)
		for _, p in limb(model, points, r0, r1, c0, c1, M.Wood) do
			table.insert(wood, p)
		end
	end
	local function flatDir(angle)
		return Vector3.new(math.cos(angle), 0, math.sin(angle))
	end

	-- Trunk: slightly bent, tapering, with a swollen base.
	local lean = flatDir(rn(0, math.pi * 2)) * (spec.lean * H)
	local trunkTop = H * (if tiered then 0.9 else 0.5)
	local trunk = curve(
		Vector3.new(0, -2, 0),
		Vector3.new(rn(0.2, 0.7), trunkTop * 0.35, rn(0.2, 0.7)) - lean * 0.3,
		lean * 0.5 + Vector3.new(rn(-1, 1), trunkTop * 0.7, rn(-1, 1)),
		lean + Vector3.new(0, trunkTop, 0),
		7
	)
	woodLimb(trunk, R, R * (if tiered then 0.3 else 0.55), BARK_DARK, BARK)
	local function trunkAt(t)
		local f = math.clamp(t, 0, 1) * (#trunk - 1) + 1
		local i = math.clamp(math.floor(f), 1, #trunk - 1)
		return trunk[i]:Lerp(trunk[i + 1], f - i)
	end
	table.insert(wood, tube(model, Vector3.new(0, -2, 0), Vector3.new(0.1, R * 1.1, 0.1), R * 1.28, BARK_DARK, M.Wood))
	table.insert(wood, tube(model, Vector3.new(0, -2, 0), Vector3.new(-0.1, R * 0.45, 0.1), R * 1.6, BARK_DARK, M.Wood))

	-- Exposed roots: leave the trunk, arch over the snow and dive back in; tips are frosted.
	for i = 1, spec.roots do
		local dir = flatDir((i + rn(-0.3, 0.3)) / spec.roots * math.pi * 2)
		local side = Vector3.new(-dir.Z, 0, dir.X) * rn(-1, 1) * R
		local length = R * rn(3.2, 5.2)
		woodLimb(curve(
			dir * R * 0.5 + Vector3.new(0, R * 1.5, 0),
			dir * R * 1.7 + Vector3.new(0, R * 1.1, 0),
			dir * length * 0.6 + side * 0.5 + Vector3.new(0, R * 0.55, 0),
			dir * length + side + Vector3.new(0, -1.6, 0),
			4
		), R * 0.52, R * 0.13, BARK_DARK, FROST)
	end

	-- Dead snags low on the trunk.
	for _ = 1, 2 do
		local dir = flatDir(rn(0, math.pi * 2))
		local start = trunkAt(if tiered then rn(0.18, 0.3) else rn(0.3, 0.5))
		local length = H * 0.09
		woodLimb(curve(start, start + dir * length * 0.4 + UP * length * 0.1, start + dir * length * 0.8 + UP * length * 0.15,
			start + dir * length + UP * length * 0.4, 2), R * 0.22, R * 0.09, BARK, FROST)
	end

	-- Canopy pad: frosted underside with a thick load of snow on top.
	local function cluster(center, s, dir)
		local turn = CFrame.Angles(rn(-0.12, 0.12), rn(0, math.pi * 2), rn(-0.12, 0.12))
		blob(model, Vector3.new(2 * s, 0.95 * s, 1.8 * s), CFrame.new(center) * turn, FROST_SHADE)
		blob(model, Vector3.new(1.85 * s, 0.8 * s, 1.65 * s),
			CFrame.new(center + Vector3.new(rn(-0.1, 0.1) * s, 0.36 * s, rn(-0.1, 0.1) * s)) * turn, SNOW)
		if rn(0, 1) < 0.45 then
			blob(model, Vector3.new(1.1 * s, 0.6 * s, 1.0 * s), CFrame.new(center + dir * 0.95 * s - UP * 0.15 * s) * turn, SNOW_SOFT)
		end
	end

	if tiered then
		-- Tall elder: drooping tiers of boughs that shrink toward the top.
		for k = 0, spec.tiers - 1 do
			local start = trunkAt((0.36 + 0.115 * k) / 0.9)
			local tierRadius = H * (0.30 - 0.042 * k)
			local pads = if k < 3 then 4 else 3
			for j = 1, pads do
				local dir = flatDir((j + k * 0.37 + rn(-0.15, 0.15)) / pads * math.pi * 2)
				local center = start + dir * tierRadius * 0.62 - UP * tierRadius * 0.12
				woodLimb({ start, start + dir * tierRadius * 0.3 + UP * tierRadius * 0.05, center }, R * 0.28, R * 0.12, BARK, BARK)
				local cf = CFrame.lookAt(center, center + dir - UP * 0.22) * TURN_X_TO_LOOK
				blob(model, Vector3.new(tierRadius * 1.05, tierRadius * 0.36, tierRadius * 0.8), cf, FROST_SHADE)
				blob(model, Vector3.new(tierRadius * 0.98, tierRadius * 0.3, tierRadius * 0.72), cf + UP * tierRadius * 0.14, SNOW)
			end
		end
		local top = trunk[#trunk]
		blob(model, Vector3.new(H * 0.13, H * 0.1, H * 0.13), CFrame.new(top + UP * H * 0.01), FROST_SHADE)
		blob(model, Vector3.new(H * 0.1, H * 0.1, H * 0.1), CFrame.new(top + UP * H * 0.05), SNOW)
	else
		-- Broad ancient: heavy limbs that curve upward, each carrying snow-laden pads.
		for i = 1, spec.limbs do
			local dir = flatDir((i + rn(-0.25, 0.25)) / spec.limbs * math.pi * 2)
			local start = trunkAt(rn(0.6, 0.98))
			local length = H * rn(0.26, 0.38)
			local points = curve(start, start + dir * length * 0.4 + UP * length * 0.12, start + dir * length * 0.8 + UP * length * 0.4,
				start + dir * length + UP * length * 0.72, 4)
			woodLimb(points, R * 0.42, R * 0.14, BARK, BARK)
			cluster(points[5] + UP * H * 0.03, H * rn(0.15, 0.2), dir)
			blob(model, Vector3.new(length * 0.55, R * 0.35, R * 0.9),
				CFrame.lookAt(points[3] + UP * R * 0.3, points[4] + UP * R * 0.3) * TURN_X_TO_LOOK, SNOW)

			local branchDir = CFrame.Angles(0, if i % 2 == 0 then 0.9 else -0.9, 0) * dir
			local branchStart, branchLength = points[3], length * 0.55
			local branch = curve(branchStart, branchStart + branchDir * branchLength * 0.4 + UP * branchLength * 0.15,
				branchStart + branchDir * branchLength * 0.8 + UP * branchLength * 0.35,
				branchStart + branchDir * branchLength + UP * branchLength * 0.6, 3)
			woodLimb(branch, R * 0.22, R * 0.09, BARK, BARK)
			cluster(branch[4] + UP * H * 0.02, H * rn(0.11, 0.15), branchDir)
		end
		local top = trunk[#trunk]
		local leader = curve(top, top + Vector3.new(rn(0.2, 1), H * 0.1, rn(0.2, 1)), top + Vector3.new(rn(-2, 2), H * 0.22, rn(-2, 2)),
			top + Vector3.new(rn(-2, 2), H * 0.34, rn(-2, 2)), 3)
		woodLimb(leader, R * 0.5, R * 0.16, BARK, BARK)
		cluster(leader[4] + UP * H * 0.02, H * 0.2, Vector3.xAxis)
		cluster(leader[2], H * 0.13, Vector3.zAxis)
	end

	-- Snow piled against the roots.
	blob(model, Vector3.new(R * 4.2, R * 0.9, R * 3.4), CFrame.new(R * 0.8, 0.1, -R * 0.5) * CFrame.Angles(0, rn(0, 3), 0), SNOW)
	blob(model, Vector3.new(R * 3.0, R * 0.7, R * 3.6), CFrame.new(-R * 1.1, 0.1, R * 0.9) * CFrame.Angles(0, rn(0, 3), 0), SNOW)

	local collision = make(model, "Cylinder", Vector3.new(trunkTop + 2, R * 1.9, R * 1.9),
		CFrame.new(lean * 0.5 + Vector3.new(0, trunkTop / 2 - 1, 0)) * VERTICAL, BARK, M.Wood, true)
	collision.Name = "Collision"
	collision.Transparency = 1

	merge(wood, "Wood", model)
	model.WorldPivot = CFrame.new()
	model:SetAttribute("Generated", true)
	return model
end

local templates = {}
for _, spec in TREE_SPECS do
	local template = forestAssets:FindFirstChild(spec.name)
	if template and template:GetAttribute("Generated") and REBUILD_TEMPLATES then
		template:Destroy()
		template = nil
	end
	template = template or buildTree(spec)
	for _ = 1, spec.weight do
		table.insert(templates, template)
	end
end

---------------------------------------------------------------- 4. forest
local treesFolder = folderIn(forest, "Trees")
local trees = {}
do
	local tries = 0
	while #trees < TREE_LIMIT and tries < 8000 do
		tries += 1
		local x, z = rand(-395, 395), rand(-395, -45)
		local cd = clearingDepth(x, z)
		-- Sparser next to the clearing, full density deeper in.
		local free = edgeDistance(x, z) > 14 and cd < -6 and pathDepth(x, z) < -7 and rand(0, 1) < math.clamp(-cd / 70, 0.3, 1)
		if free then
			for _, other in trees do
				if (other - Vector2.new(x, z)).Magnitude < TREE_SPACING then
					free = false
					break
				end
			end
		end
		if free then
			table.insert(trees, Vector2.new(x, z))
			local tree = templates[rng:NextInteger(1, #templates)]:Clone()
			tree:ScaleTo(rand(TREE_SCALE[1], TREE_SCALE[2]))
			tree:PivotTo(CFrame.new(x, groundY(x, z), z) * CFrame.Angles(rand(-0.04, 0.04), rand(0, math.pi * 2), rand(-0.04, 0.04)))
			tree.Parent = treesFolder
		end
	end
end

-- Snow caps on the boulders and ice crystals beside some of them.
do
	local rocksFolder = folderIn(forest, "Rocks")
	local shardsFolder = folderIn(forest, "IceShards")
	for index, rock in rocks do
		blob(rocksFolder, Vector3.new(rock.r * 1.5, rock.r * 0.5, rock.r * 1.4),
			CFrame.new(rock.x, rock.h + rock.r * 0.5, rock.z) * CFrame.Angles(0, rand(0, 3), 0), SNOW)
		if index % 4 == 0 then
			local cx, cz = rock.x + rock.r + 2, rock.z + rand(-2, 2)
			local y = groundY(cx, cz)
			for _ = 1, 5 do
				local tall = rand(3, 7.5)
				local wide = rand(0.8, 1.6)
				local shard = make(shardsFolder, "Block", Vector3.new(wide, tall, wide),
					CFrame.new(cx + rand(-2, 2), y + tall / 2 - 0.8, cz + rand(-2, 2))
						* CFrame.Angles(rand(-0.35, 0.35), rand(0, math.pi), rand(-0.35, 0.35)), ICE, M.Ice)
				shard.Transparency = 0.2
				shard.Reflectance = 0.1
			end
		end
	end
end

-- Low frozen bushes.
do
	local vegetation = folderIn(forest, "Vegetation")
	local count, tries = 0, 0
	while count < BUSH_COUNT and tries < 4000 do
		tries += 1
		local x, z = rand(-390, 390), rand(-395, -50)
		local free = edgeDistance(x, z) > 6 and clearingDepth(x, z) < 4 and pathDepth(x, z) < -2
		if free then
			for _, tree in trees do
				if (tree - Vector2.new(x, z)).Magnitude < 6 then
					free = false
					break
				end
			end
		end
		if free then
			count += 1
			local s = rand(0.8, 1.5)
			local base = Vector3.new(x, groundY(x, z), z)
			blob(vegetation, Vector3.new(3.2, 2.0, 3.0) * s, CFrame.new(base + Vector3.new(0, 0.6 * s, 0)), SNOW_SOFT)
			blob(vegetation, Vector3.new(2.4, 1.7, 2.4) * s, CFrame.new(base + Vector3.new(1.3 * s, 0.9 * s, 0.4 * s)), SNOW)
			blob(vegetation, Vector3.new(2.0, 1.4, 2.2) * s, CFrame.new(base + Vector3.new(-1.1 * s, 0.5 * s, -0.8 * s)), FROST_SHADE)
			for _ = 1, 2 do
				local tip = base + Vector3.new(rand(-1.6, 1.6) * s, rand(2.2, 3.2) * s, rand(-1.6, 1.6) * s)
				tube(vegetation, base + Vector3.new(0, 0.5 * s, 0), tip, 0.09 * s, BARK, M.Wood)
			end
		end
	end
end

-- Inner path: worn stone slabs half-sunk in the snow, from the forest edge to the gate.
do
	local path = folderIn(forest, "Path")
	local index = 0
	for z = -104, -248, -6.5 do
		index += 1
		local x = pathX(z) + (if index % 2 == 0 then 2.3 else -2.3) + rand(-0.8, 0.8)
		make(path, "Block", Vector3.new(rand(3, 4.6), 0.8, rand(2.6, 4)),
			CFrame.new(x, groundY(x, z) + 0.12, z) * CFrame.Angles(rand(-0.04, 0.04), rand(0, math.pi), rand(-0.04, 0.04)),
			PATH_STONE, M.Slate, true)
	end
end

---------------------------------------------------------------- 5. Boss Gate: sealed physical door
local gateFolder = folderIn(forest, "BossGate")
do
	local G = CFrame.new(GATE.X, groundY(GATE.X, GATE.Y), GATE.Y)
	local gate = Instance.new("Model")
	gate.Name = "Gate"
	gate.Parent = gateFolder
	-- Design-space helper: x right, y up, z toward the viewer (south).
	local function g(shape, sx, sy, sz, x, y, z, color, material, collide, rotation)
		return make(gate, shape, Vector3.new(sx, sy, sz), G * CFrame.new(x, y, z) * (rotation or CFrame.identity), color, material, collide)
	end
	local function disc(diameter, thickness, x, y, z, color, material)
		return g("Cylinder", thickness, diameter, diameter, x, y, z, color, material, false, FACING)
	end
	local Y0 = 1.2 -- threshold height

	-- Stepped plinth
	g("Block", 24, 1.4, 13, 0, -0.3, 0, STONE_DARK, M.Basalt, true)
	local threshold = g("Block", 19, 0.8, 9.5, 0, 0.8, 0, STONE, M.Slate, true)
	threshold.Name = "Threshold"

	for _, s in { -1, 1 } do
		-- Pilaster: base, shaft with recessed relief, bands and capital
		g("Block", 3.9, 1.6, 4.6, 6.6 * s, Y0 + 0.8, 0, STONE_DARK, M.Basalt, true)
		g("Block", 3.2, 12.4, 3.8, 6.6 * s, Y0 + 7.8, 0, STONE, M.Slate, true)
		g("Block", 1.6, 10, 0.3, 6.6 * s, Y0 + 7.8, 1.95, STONE_DARK, M.Basalt)
		g("Block", 0.5, 9, 0.2, 6.6 * s, Y0 + 7.8, 2.12, STONE_LIGHT, M.Slate)
		g("Block", 3.5, 0.5, 4.1, 6.6 * s, Y0 + 4.6, 0, STONE_LIGHT, M.Slate)
		g("Block", 3.5, 0.5, 4.1, 6.6 * s, Y0 + 11, 0, STONE_LIGHT, M.Slate)
		g("Block", 4.0, 1.2, 4.8, 6.6 * s, Y0 + 14.6, 0, STONE_LIGHT, M.Slate, true)
		g("Block", 4.5, 0.6, 5.2, 6.6 * s, Y0 + 15.5, 0, STONE_DARK, M.Basalt)
		-- Faint carved marks on the pilaster strip
		local glyphs = { { 0.6, -0.6 }, { 0, 1.57 }, { 0.9, 0 } }
		for i, angles in glyphs do
			for _, angle in angles do
				g("Block", 0.7, 0.12, 0.06, 6.6 * s, Y0 + 3 + i * 2.5, 2.24, RUNE, M.SmoothPlastic, false, CFrame.Angles(0, 0, angle))
			end
		end
		-- Broken buttress beside the pilaster
		g("Block", 2.4, 5.2, 3.4, 9.4 * s, Y0 + 2.2, 0, STONE, M.Slate, true)
		g("Wedge", 3.4, 2.4, 2.4, 9.4 * s, Y0 + 6.0, 0, STONE_DARK, M.Basalt, false, CFrame.lookAt(Vector3.zero, Vector3.new(s, 0, 0)))
		-- Gable half (high side toward the keystone)
		g("Wedge", 4.2, 3.2, 9.0, 4.5 * s, Y0 + 19.7, 0, STONE, M.Slate, true, CFrame.lookAt(Vector3.zero, Vector3.new(s, 0, 0)))

		-- Door leaf
		local cx = 2.5 * s
		g("Block", 5, 14, 1.0, cx, Y0 + 7, -0.4, DOOR, M.WoodPlanks, true)
		g("Block", 0.6, 14, 0.3, 0.3 * s, Y0 + 7, 0.25, DOOR_PANEL, M.Wood)
		g("Block", 0.6, 14, 0.3, 4.7 * s, Y0 + 7, 0.25, DOOR_PANEL, M.Wood)
		g("Block", 5, 0.6, 0.3, cx, Y0 + 0.3, 0.25, DOOR_PANEL, M.Wood)
		g("Block", 5, 0.6, 0.3, cx, Y0 + 13.7, 0.25, DOOR_PANEL, M.Wood)
		for i, py in { 2.9, 7.0, 11.1 } do
			g("Block", 3.2, 3.0, 0.24, cx, Y0 + py, 0.22, DOOR_PANEL, M.Wood)
			if i == 3 then
				disc(1.8, 0.2, cx, Y0 + py, 0.42, IRON, M.Metal) -- seal ring
				disc(1.1, 0.26, cx, Y0 + py, 0.42, DOOR_PANEL, M.Wood)
			else
				g("Block", 1.5, 1.5, 0.2, cx, Y0 + py, 0.4, IRON, M.CorrodedMetal, false, CFrame.Angles(0, 0, math.rad(45)))
			end
		end
		for _, sy in { 0.95, 4.95, 9.05, 13.0 } do
			g("Block", 4.9, 0.55, 0.22, cx, Y0 + sy, 0.42, IRON, M.CorrodedMetal) -- iron strap
			for _, rx in { 0.8, 2.5, 4.2 } do
				g("Ball", 0.34, 0.34, 0.34, rx * s, Y0 + sy, 0.56, IRON, M.Metal) -- rivet
			end
			g("Cylinder", 1.2, 0.8, 0.8, 4.95 * s, Y0 + sy, 0.3, IRON, M.Metal, false, VERTICAL) -- hinge knuckle
		end
		-- Staples holding the bolt
		g("Block", 0.5, 1.5, 1.0, 1.6 * s, Y0 + 9.2, 0.7, IRON, M.Metal)
		g("Block", 0.5, 1.5, 1.0, 3.6 * s, Y0 + 9.2, 0.7, IRON, M.Metal)

		-- Chain from the upper corner of the leaf down to the padlock
		g("Block", 0.7, 0.7, 0.5, 4.2 * s, Y0 + 12.3, 0.45, IRON, M.Metal)
		local from, to = Vector3.new(4.2 * s, Y0 + 12.2, 0.75), Vector3.new(0.9 * s, Y0 + 9.5, 1.4)
		local links = 9
		for i = 0, links - 1 do
			local function point(t)
				return from:Lerp(to, t) + Vector3.new(0, -1.3 * math.sin(math.pi * t), 0.35 * math.sin(math.pi * t))
			end
			local a, b = point(i / links), point((i + 1) / links)
			make(gate, "Block", Vector3.new((b - a).Magnitude + 0.2, 0.42, 0.14),
				G * (CFrame.lookAt((a + b) / 2, b) * TURN_X_TO_LOOK * CFrame.Angles(math.rad(90) * (i % 2), 0, 0)), IRON, M.Metal)
		end

		-- Snow on the gable slope, lintel end, buttress and plinth corner
		blob(gate, Vector3.new(7.8, 0.9, 4.8), G * CFrame.new(4.6 * s, Y0 + 20.2, 0) * CFrame.Angles(0, 0, -0.34 * s), SNOW)
		blob(gate, Vector3.new(2.4, 0.8, 4.6), G * CFrame.new(8.4 * s, Y0 + 18.4, 0), SNOW)
		blob(gate, Vector3.new(2.8, 1.0, 3.6), G * CFrame.new(9.5 * s, Y0 + 5.6, 0.2), SNOW)
		blob(gate, Vector3.new(4.2, 1.1, 3.6), G * CFrame.new(10.4 * s, 0.7, 5.0), SNOW)
		blob(gate, Vector3.new(3.4, 0.9, 3.0), G * CFrame.new(10.8 * s, 0.6, -5.2), SNOW_SOFT)
	end

	-- Transom, lintel, cornice, keystone
	g("Block", 10, 1.8, 3.0, 0, Y0 + 14.9, 0, STONE_DARK, M.Basalt, true)
	g("Block", 17.7, 2.2, 4.4, 0, Y0 + 16.9, 0, STONE, M.Slate, true)
	for x = -7.2, 7.2, 2.4 do
		g("Block", 1.2, 0.7, 0.3, x, Y0 + 16.4, 2.25, STONE_LIGHT, M.Slate) -- dentils
	end
	g("Block", 18.6, 0.4, 5.0, 0, Y0 + 17.9, 0, STONE_LIGHT, M.Slate)
	g("Block", 2.2, 3.9, 4.6, 0, Y0 + 19.9, 0, STONE_LIGHT, M.Slate, true)
	g("Block", 2.8, 0.5, 5.0, 0, Y0 + 22.0, 0, STONE_DARK, M.Basalt)
	disc(1.7, 0.3, 0, Y0 + 20.1, 2.35, IRON, M.Metal) -- old seal on the keystone
	disc(1.0, 0.36, 0, Y0 + 20.1, 2.35, BRONZE, M.Metal)
	g("Block", 0.18, 0.6, 0.4, 0, Y0 + 20.1, 2.36, BLACK, M.SmoothPlastic)

	-- Seam between the leaves and bracing on the back
	g("Block", 0.14, 14, 0.06, 0, Y0 + 7, 0.12, BLACK, M.SmoothPlastic)
	g("Block", 10, 0.8, 0.5, 0, Y0 + 4, -1.05, IRON, M.CorrodedMetal)
	g("Block", 10, 0.8, 0.5, 0, Y0 + 10, -1.05, IRON, M.CorrodedMetal)

	-- Central lock with keyhole (decorative)
	g("Block", 2.4, 3.2, 0.3, 0, Y0 + 3.6, 0.38, BRONZE, M.Metal)
	disc(1.5, 0.25, 0, Y0 + 3.8, 0.6, IRON, M.Metal)
	disc(0.44, 0.3, 0, Y0 + 3.95, 0.66, BLACK, M.SmoothPlastic)
	g("Block", 0.2, 0.6, 0.3, 0, Y0 + 3.6, 0.66, BLACK, M.SmoothPlastic)
	for _, corner in { { -0.95, 2.3 }, { 0.95, 2.3 }, { -0.95, 4.9 }, { 0.95, 4.9 } } do
		g("Ball", 0.3, 0.3, 0.3, corner[1], Y0 + corner[2], 0.56, IRON, M.Metal)
	end

	-- Bolt across both leaves, staple loop and the big padlock hanging from it
	g("Block", 8.4, 0.9, 0.7, 0, Y0 + 9.2, 0.75, IRON, M.CorrodedMetal)
	g("Block", 1.2, 0.35, 1.0, 0, Y0 + 9.85, 1.3, IRON, M.Metal)
	g("Block", 1.2, 0.35, 1.0, 0, Y0 + 8.6, 1.3, IRON, M.Metal)
	g("Block", 1.2, 1.6, 0.3, 0, Y0 + 9.22, 1.8, IRON, M.Metal)
	g("Cylinder", 1.4, 0.42, 0.42, -0.8, Y0 + 8.75, 1.35, IRON, M.Metal, false, VERTICAL) -- shackle
	g("Cylinder", 1.4, 0.42, 0.42, 0.8, Y0 + 8.75, 1.35, IRON, M.Metal, false, VERTICAL)
	g("Cylinder", 1.6, 0.42, 0.42, 0, Y0 + 9.4, 1.35, IRON, M.Metal)
	g("Ball", 0.42, 0.42, 0.42, -0.8, Y0 + 9.4, 1.35, IRON, M.Metal)
	g("Ball", 0.42, 0.42, 0.42, 0.8, Y0 + 9.4, 1.35, IRON, M.Metal)
	g("Block", 2.6, 2.6, 1.1, 0, Y0 + 6.9, 1.35, IRON, M.CorrodedMetal) -- padlock body
	g("Block", 2.8, 0.3, 1.25, 0, Y0 + 7.8, 1.35, STONE_LIGHT, M.Metal)
	g("Block", 2.8, 0.3, 1.25, 0, Y0 + 6.0, 1.35, STONE_LIGHT, M.Metal)
	g("Block", 1.9, 1.3, 0.15, 0, Y0 + 6.9, 1.95, BRONZE, M.Metal)
	disc(0.5, 0.2, 0, Y0 + 7.05, 2.0, BLACK, M.SmoothPlastic) -- key socket
	g("Block", 0.22, 0.6, 0.2, 0, Y0 + 6.7, 2.0, BLACK, M.SmoothPlastic)

	-- Cracks (thin dark slivers in a zigzag)
	local function crack(x, y, z, segments)
		for _ = 1, segments do
			local length = rand(0.8, 1.6)
			local angle = rand(-0.6, 0.6)
			local step = Vector3.new(math.sin(angle), -math.cos(angle), 0) * length
			g("Block", 0.1, length, 0.05, x + step.X / 2, y + step.Y / 2, z, BLACK, M.SmoothPlastic, false, CFrame.Angles(0, 0, angle))
			x += step.X
			y += step.Y
		end
	end
	crack(7.7, Y0 + 12.5, 1.92, 3)
	crack(-5.5, Y0 + 6.5, 1.92, 3)
	crack(3.5, Y0 + 17.9, 2.22, 2)
	crack(-9.4, Y0 + 4.4, 1.72, 2)

	-- Icicles under the transom and rubble at the foot of the plinth
	for _, x in { -4.3, -2.9, -1.4, 0.3, 1.8, 3.1, 4.4 } do
		local length = rand(0.6, 1.7)
		local icicle = g("Cylinder", length, 0.28, 0.28, x, Y0 + 14 - length / 2, 1.2, ICE, M.Ice, false, VERTICAL)
		icicle.Transparency = 0.15
	end
	for _, spot in { { 11.5, 5.8 }, { -11.8, 5.4 }, { 12.6, -3 }, { -12.4, -3.6 }, { 8.5, 6.8 }, { -8.2, 7 }, { -3.5, 7.2 }, { 4.6, -7 } } do
		local size = rand(1.1, 2.2)
		g("Block", size, size * 0.7, size * 0.9, spot[1], 0.2, spot[2], STONE_DARK, M.Basalt, false,
			CFrame.Angles(rand(-0.5, 0.5), rand(0, 3), rand(-0.5, 0.5)))
	end

	-- Ready for a future interaction (nothing is implemented here).
	local interaction = Instance.new("Attachment")
	interaction.Name = "InteractionPoint"
	interaction.Parent = threshold
	interaction.WorldCFrame = G * CFrame.new(0, Y0 + 3.6, 3.5)

	gate.WorldPivot = G
	gate:ScaleTo(GATE_SCALE)

	-- White frozen roots creeping out of the snow and up the lower sides of the gate.
	-- Real studs relative to the gate; they stay clear of the lock and the padlock.
	local roots = Instance.new("Model")
	roots.Name = "FrozenRoots"
	roots.Parent = gateFolder
	local ROOTS = {
		{ { 15, -0.8, 4 }, { 11, 1.2, 5.2 }, { 7.8, 1.5, 2.6 }, { 6.2, 7.8, 1.75 }, 0.8 },
		{ { 13, -0.8, -5 }, { 10.5, 1.6, -3 }, { 8.9, 5.5, -0.6 }, { 7.4, 7.2, 0.2 }, 0.7 },
		{ { 8, -0.8, 10 }, { 7.5, 0.9, 6.5 }, { 6.6, 1.2, 4 }, { 5.2, 4.6, 1.8 }, 0.55 },
		{ { 17, -0.8, -1 }, { 13, 0.8, 0.5 }, { 10.5, 1.0, 1.4 }, { 8.7, 3.4, 1.2 }, 0.6 },
		{ { 11, -0.8, -9 }, { 8, 1.2, -6 }, { 6.4, 2.5, -3.2 }, { 5.6, 9.5, -1.75 }, 0.7 },
		{ { 4.5, -0.8, 8.5 }, { 5.5, 0.6, 6 }, { 4.9, 1.1, 3.2 }, { 4.4, 2.6, 1.7 }, 0.4 },
	}
	for _, s in { -1, 1 } do
		for _, root in ROOTS do
			local lift = rand(0.85, 1.12) -- the two sides are not mirror images
			local points = {}
			for i = 1, 4 do
				local p = root[i]
				points[i] = G * Vector3.new(p[1] * s, if i == 4 then p[2] * lift else p[2], p[3])
			end
			local path = curve(points[1], points[2], points[3], points[4], 6)
			limb(roots, path, root[5], root[5] * 0.25, SNOW, ICE, M.Snow, 2)
			local mid = path[4]
			local tip = mid + Vector3.new(rand(-1.5, 1.5), rand(1.2, 2.4), rand(-1, 1))
			limb(roots, curve(mid, mid:Lerp(tip, 0.4) + Vector3.new(0, 0.4, 0.3), mid:Lerp(tip, 0.8), tip, 3),
				root[5] * 0.45, root[5] * 0.12, SNOW, ICE, M.Snow)
			blob(roots, Vector3.new(root[5] * 4, root[5] * 1.8, root[5] * 3.6), CFrame.new(points[1] + Vector3.new(0, 0.9, 0)), SNOW)
		end
	end
end

game:GetService("ChangeHistoryService"):SetWaypoint("Frozen Forest art pass")
print(`Frozen Forest art pass done: {#trees} trees, {#forest:GetDescendants()} instances in FrozenForest`)
