-- Replaces procedural environment models with imported custom models. Reversible.
-- Run in Studio EDIT mode (Command Bar or Run Script). Not synced by Rojo.
--
-- MODE:
--   "REPORT"  - changes nothing: validates templates and prints the plan.
--   "TEST"    - replaces only the job's test quota (Frozen Forest: 10 trees).
--   "FULL"    - replaces every remaining procedural model. Only after approval.
--   "RESTORE" - puts every original back and removes the custom copies.
--
-- Originals are never destroyed or cloned: they are moved to
-- ServerStorage.EnvironmentBackups.<job> and moved back by RESTORE.
-- Running a mode twice never duplicates: replaced models are tagged.
local MODE = "REPORT"
local JOB = "FrozenForestTrees"

-- Model fields (all measured on the source model, 1 unit = 1 stud):
--   height     top of the model above the ground plane
--   rootsBelow how far the model goes below the ground plane
--   reach      horizontal radius of the canopy
--   footprint  horizontal radius of roots/base at ground level
--   collision  invisible trunk collider { radius, height }
--   triangles  for the report only
-- A new job (rocks, gate, buildings...) is one more entry here; the code below is shared.
local JOBS = {
	FrozenForestTrees = {
		targets = { "GameWorld", "FrozenForest", "Trees" }, -- under Workspace
		templates = { "EnvironmentAssets", "FrozenForest" }, -- under ServerStorage
		models = {
			AncientTree = { height = 62, rootsBelow = 2.1, reach = 30, footprint = 22, triangles = 52356, collision = { 7.0, 20 } },
			ElderTreeB = { height = 38, rootsBelow = 1.7, reach = 28, footprint = 15, triangles = 43818, collision = { 4.3, 12 } },
			ElderTreeA = { height = 40, rootsBelow = 1.2, reach = 15, footprint = 11, triangles = 37994, collision = { 3.0, 18 } },
			ElderTreeC = { height = 50, rootsBelow = 1.0, reach = 12.5, footprint = 10, triangles = 37936, collision = { 2.6, 30 } },
		},
		-- Widest models go to the spots with the most free space.
		testQuota = { AncientTree = 1, ElderTreeB = 3, ElderTreeA = 3, ElderTreeC = 3 },
		fullShare = { AncientTree = 0.08, ElderTreeB = 0.25, ElderTreeA = 0.34, ElderTreeC = 0.33 },
		fallback = "ElderTreeC", -- used when nothing wider fits
		maxReach = 1.0, -- canopy radius allowed, as a fraction of the distance to the nearest neighbour
		minFitScale = 0.85, -- a model may shrink this much to fit before a narrower one is chosen
		-- Things the footprint must stay clear of (resolved under Workspace; skipped with a warning if missing).
		keepClear = {
			{ path = { "GameWorld", "FrozenForest", "Path" }, margin = 6 },
			{ path = { "GameWorld", "FrozenForest", "BossGate" }, margin = 30 },
		},
		-- Clearing around the gate, same values as tools/BuildFrozenForestArt.lua (CLEARING, CLEARING_RADIUS).
		clearings = { { x = 0, z = -238, radius = 80 } },
		-- TEST only picks models at least this far from every keepClear object.
		testMinDistance = 60,
	},
}

local TAG = "ReplacementId" -- on the custom copy and on its stored original
local BACKUP_ROOT = "EnvironmentBackups"

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

if not RunService:IsEdit() then
	error("ReplaceEnvironmentModels runs only in Studio Edit mode. Nothing was changed.")
end
local job = JOBS[JOB]
if not job then
	error(`Unknown JOB "{JOB}". Nothing was changed.`)
end
if not table.find({ "REPORT", "TEST", "FULL", "RESTORE" }, MODE) then
	error(`Unknown MODE "{MODE}". Nothing was changed.`)
end

local function resolve(root, path)
	local current = root
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return current
end

local function flat(v)
	return Vector2.new(v.X, v.Z)
end

local targetFolder = resolve(Workspace, job.targets)
if not targetFolder then
	error(`Workspace.{table.concat(job.targets, ".")} not found. Nothing was changed.`)
end

---------------------------------------------------------------- templates
-- Extents of every BasePart in the model, in the model's pivot space.
local function localBounds(model)
	local inverse = model:GetPivot():Inverse()
	local low = Vector3.one * math.huge
	local high = Vector3.one * -math.huge
	local parts = 0
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			parts += 1
			local half = part.Size / 2
			local cframe = inverse * part.CFrame
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local corner = cframe * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
						low = low:Min(corner)
						high = high:Max(corner)
					end
				end
			end
		end
	end
	return low, high, parts
end

-- Returns a description of a usable template, or nil plus the reason.
local function inspectTemplate(name, spec)
	local folder = resolve(ServerStorage, job.templates)
	local template
	for _, child in folder and folder:GetChildren() or {} do
		-- The procedural generator leaves templates with the same names, marked Generated.
		if child.Name == name and not child:GetAttribute("Generated") then
			template = child
			break
		end
	end
	if not template then
		return nil, "not found (import the GLB and move it here)"
	end
	if not template:IsA("Model") then
		return nil, `is a {template.ClassName}, expected a Model`
	end
	local meshParts = 0
	for _, item in template:GetDescendants() do
		if item:IsA("MeshPart") then
			meshParts += 1
		end
	end
	if meshParts == 0 then
		return nil, "has no MeshPart"
	end
	local low, high = localBounds(template)
	-- Studs per source unit as imported; the model is normalised so that 1 unit = 1 stud.
	local unit = (high.Y - low.Y) / (spec.height + spec.rootsBelow)
	if unit < 0.01 or unit > 100 then
		return nil, `has an implausible size ({high.Y - low.Y} studs tall)`
	end
	local info = {
		template = template,
		spec = spec,
		normalize = template:GetScale() / unit,
		groundY = (low.Y + spec.rootsBelow * unit) / unit, -- ground plane in pivot space, per source unit
		meshParts = meshParts,
		instances = #template:GetDescendants() + 1,
		warnings = {},
	}
	if math.abs(unit - 1) > 0.02 then
		table.insert(info.warnings, `imported at {string.format("%.3f", unit)} studs per unit; scale is corrected automatically`)
	end
	if math.abs(info.groundY) > 0.5 then
		table.insert(info.warnings, `pivot is {string.format("%.1f", -info.groundY)} units above the trunk base; height is corrected automatically`)
	end
	local centre = (flat(low) + flat(high)) / 2 / unit
	if centre.Magnitude > spec.reach * 0.5 then
		table.insert(info.warnings, "pivot is far from the trunk horizontally: reimport with the pivot at the scene origin")
	end
	if meshParts ~= 3 then
		table.insert(info.warnings, `{meshParts} MeshParts (expected 3: Bark, Foliage, Snow)`)
	end
	for _, item in template:GetDescendants() do
		if item:IsA("MeshPart") then
			local c = item.Color
			if math.min(c.R, c.G, c.B) < 0.98 then
				table.insert(info.warnings, `{item.Name}.Color is not white and tints the vertex colours`)
			end
			if item.TextureID ~= "" or item:FindFirstChildOfClass("SurfaceAppearance") then
				table.insert(info.warnings, `{item.Name} has a texture (none expected)`)
			end
		end
	end
	return info
end

local templates = {}
local function printTemplates()
	for name, spec in job.models do
		local info, reason = inspectTemplate(name, spec)
		templates[name] = info
		if info then
			print(`  template {name}: OK, {info.meshParts} MeshParts`)
			for _, warning in info.warnings do
				warn(`  template {name}: {warning}`)
			end
		else
			warn(`  template {name}: UNUSABLE - {reason}`)
		end
	end
end

---------------------------------------------------------------- restore
local function backupFolder(create)
	local root = ServerStorage:FindFirstChild(BACKUP_ROOT)
	if not root and create then
		root = Instance.new("Folder")
		root.Name = BACKUP_ROOT
		root.Parent = ServerStorage
	end
	local folder = root and root:FindFirstChild(JOB)
	if root and not folder and create then
		folder = Instance.new("Folder")
		folder.Name = JOB
		folder.Parent = root
	end
	return folder
end

local function restore()
	local folder = backupFolder(false)
	local originals = folder and folder:GetChildren() or {}
	local custom = {}
	for _, model in targetFolder:GetChildren() do
		local id = model:GetAttribute(TAG)
		if id then
			custom[id] = model
		end
	end
	local restored = 0
	for _, original in originals do
		local id = original:GetAttribute(TAG)
		original:SetAttribute(TAG, nil)
		original.Parent = targetFolder -- back first, only then remove the copy
		if id and custom[id] then
			custom[id]:Destroy()
			custom[id] = nil
		end
		restored += 1
	end
	local orphans = 0
	for _ in custom do
		orphans += 1
	end
	if folder and #folder:GetChildren() == 0 then
		folder:Destroy()
	end
	print(`[{JOB}] RESTORE: {restored} originals back in place.`)
	if orphans > 0 then
		warn(`[{JOB}] {orphans} custom models have no stored original and were left untouched.`)
	end
end

---------------------------------------------------------------- planning
local function collectTargets()
	local originals, replaced = {}, {}
	for _, model in targetFolder:GetChildren() do
		if model:IsA("Model") then
			table.insert(if model:GetAttribute(TAG) then replaced else originals, model)
		end
	end
	return originals, replaced
end

local obstacles = {}
for _, entry in job.keepClear do
	local instance = resolve(Workspace, entry.path)
	if instance then
		local points = {}
		for _, part in instance:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(points, flat(part.Position))
			end
		end
		table.insert(obstacles, { points = points, margin = entry.margin })
	else
		warn(`[{JOB}] keepClear: Workspace.{table.concat(entry.path, ".")} not found, ignored.`)
	end
end

-- Describes each original: position, free space around it and the footprint it can take.
local function survey(originals, replaced)
	local everyone = {}
	for _, model in originals do
		table.insert(everyone, model)
	end
	for _, model in replaced do
		table.insert(everyone, model)
	end
	local positions = {}
	for i, model in everyone do
		positions[i] = flat(model:GetPivot().Position)
	end
	local spots = {}
	for i, model in originals do
		local here = positions[i]
		local nearest = math.huge
		for j, other in positions do
			if j ~= i then
				nearest = math.min(nearest, (other - here).Magnitude)
			end
		end
		local room, clearance = math.huge, math.huge -- footprint limit, raw distance to obstacles
		for _, obstacle in obstacles do
			for _, point in obstacle.points do
				local distance = (point - here).Magnitude
				clearance = math.min(clearance, distance)
				room = math.min(room, distance - obstacle.margin)
			end
		end
		for _, clearing in job.clearings do
			local distance = (Vector2.new(clearing.x, clearing.z) - here).Magnitude - clearing.radius
			clearance = math.min(clearance, distance)
			room = math.min(room, distance)
		end
		table.insert(spots, { model = model, position = here, nearest = nearest, room = room, clearance = clearance, scale = model:GetScale() })
	end
	return spots
end

-- Scale factor (<= 1) a model needs to fit a spot, or nil when it would shrink too much.
local function fit(spot, spec)
	local byCanopy = spot.nearest * job.maxReach / (spec.reach * spot.scale)
	local byFootprint = spot.room / (spec.footprint * spot.scale)
	local factor = math.min(1, byCanopy, byFootprint)
	return if factor >= job.minFitScale then factor else nil
end

-- Spread picks: farthest-point sampling, starting from the roomiest spot.
local function pickSpread(spots, count)
	local pool = {}
	for _, spot in spots do
		if spot.clearance >= job.testMinDistance then
			table.insert(pool, spot)
		end
	end
	table.sort(pool, function(a, b)
		return a.nearest > b.nearest
	end)
	local chosen = {}
	while #chosen < count and #pool > 0 do
		local bestIndex, bestScore = 1, -1
		if #chosen > 0 then
			for i, spot in pool do
				local score = math.huge
				for _, other in chosen do
					score = math.min(score, (other.position - spot.position).Magnitude)
				end
				if score > bestScore then
					bestIndex, bestScore = i, score
				end
			end
		end
		table.insert(chosen, table.remove(pool, bestIndex))
	end
	return chosen
end

-- Gives each spot a model: roomiest spots first, widest model that still fits and has quota left.
local function assign(spots, quota, requireAll)
	local order = {}
	for name in quota do
		if templates[name] then
			table.insert(order, name)
		end
	end
	table.sort(order, function(a, b)
		return job.models[a].reach > job.models[b].reach
	end)
	table.sort(spots, function(a, b)
		return math.min(a.nearest, a.room) > math.min(b.nearest, b.room)
	end)
	local left = table.clone(quota)
	local used = {}
	local plan = {}
	local function set(entry, name, factor)
		if entry.name then
			used[entry.name] -= 1
		end
		entry.name, entry.factor = name, factor
		used[name] = (used[name] or 0) + 1
	end
	for _, spot in spots do
		local entry = { spot = spot }
		for _, name in order do
			local factor = left[name] > 0 and fit(spot, job.models[name])
			if factor then
				left[name] -= 1
				set(entry, name, factor)
				break
			end
		end
		if not entry.name and templates[job.fallback] then
			local spec = job.models[job.fallback]
			set(entry, job.fallback, fit(spot, spec) or job.minFitScale)
		end
		if entry.name then
			table.insert(plan, entry)
		end
	end
	-- TEST must show every model: a missing one takes the roomiest spot whose model is used elsewhere too.
	if requireAll then
		for _, name in order do
			if not used[name] then
				for _, entry in plan do
					if used[entry.name] > 1 then
						set(entry, name, job.minFitScale)
						warn(`[{JOB}] {name} does not fit anywhere at full size; placed at {job.minFitScale}x for the test.`)
						break
					end
				end
			end
		end
	end
	return plan
end

---------------------------------------------------------------- replacing
local function replace(entry, folder, id)
	local info = templates[entry.name]
	local spec = info.spec
	local original = entry.spot.model
	local pivot = original:GetPivot()
	local scale = entry.spot.scale * entry.factor -- in source units -> studs

	local copy = info.template:Clone()
	copy.Name = entry.name
	copy:ScaleTo(info.normalize * scale)
	copy:PivotTo(pivot * CFrame.new(0, -info.groundY * scale, 0))
	for _, part in copy:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		end
	end
	local radius, height = spec.collision[1] * scale, spec.collision[2] * scale
	local collider = Instance.new("Part")
	collider.Name = "Collision"
	collider.Shape = Enum.PartType.Cylinder
	collider.Size = Vector3.new(height + 2, radius * 2, radius * 2)
	collider.CFrame = pivot * CFrame.new(0, height / 2 - 1, 0) * CFrame.Angles(0, 0, math.rad(90))
	collider.Transparency = 1
	collider.Anchored = true
	collider.CanTouch = false
	collider.Parent = copy

	copy:SetAttribute(TAG, id)
	copy:SetAttribute("ReplacedType", original.Name)
	copy:SetAttribute("OriginalPivot", pivot)
	copy:SetAttribute("OriginalScale", entry.spot.scale)
	copy:SetAttribute("FitScale", entry.factor)
	copy.Parent = targetFolder

	-- The copy is in place; only now is the original put away (moved, never destroyed).
	original:SetAttribute(TAG, id)
	original.Parent = folder
	return copy
end

---------------------------------------------------------------- run
local function count(quota)
	local total = 0
	for _, n in quota do
		total += n
	end
	return total
end

local function main()
	if MODE == "RESTORE" then
		restore()
		return
	end

	print(`[{JOB}] {MODE}`)
	printTemplates()
	local originals, replaced = collectTargets()
	local spots = survey(originals, replaced)

	local plan
	if MODE == "FULL" then
		local quota = {}
		for name, share in job.fullShare do
			quota[name] = math.floor(share * #spots + 0.5)
		end
		plan = assign(spots, quota, false)
	else -- TEST, and REPORT previews the test
		local wanted = math.max(count(job.testQuota) - #replaced, 0)
		plan = assign(pickSpread(spots, wanted), job.testQuota, wanted == count(job.testQuota))
	end

	local triangles, meshParts, instances = 0, 0, 0
	local perModel = {}
	for _, entry in plan do
		local info = templates[entry.name]
		triangles += info.spec.triangles
		meshParts += info.meshParts
		instances += info.instances + 1
		perModel[entry.name] = (perModel[entry.name] or 0) + 1
	end

	local created = {}
	if MODE ~= "REPORT" and #plan > 0 then
		local folder = backupFolder(true)
		local stamp = os.time()
		for index, entry in plan do
			table.insert(created, replace(entry, folder, `{JOB}-{stamp}-{index}`))
		end
		Selection:Set(created)
	end

	for _, entry in plan do
		local p = entry.spot.position
		print(string.format("  %-12s <- %-12s at (%d, %d)  scale %.2f  fit %.2f  nearest %.0f",
			entry.name, entry.spot.model.Name, p.X, p.Y, entry.spot.scale * entry.factor, entry.factor, entry.spot.nearest))
	end
	local summary = {}
	for name, n in perModel do
		table.insert(summary, `{name} x{n}`)
	end
	table.sort(summary)
	print(`[{JOB}] models in folder: {#originals + #replaced} | already custom: {#replaced} | `
		.. `{if MODE == "REPORT" then "would replace" else "replaced"}: {#plan} ({table.concat(summary, ", ")})`)
	print(`[{JOB}] added by this run: ~{triangles} triangles, {meshParts} MeshParts, {instances} instances`)
	if #plan == 0 then
		print(`[{JOB}] nothing to replace (missing templates, or the quota is already met).`)
	elseif MODE == "REPORT" then
		print(`[{JOB}] REPORT only: nothing was changed.`)
	else
		print(`[{JOB}] The new models are selected (press F to focus). Undo: Ctrl+Z, or MODE = "RESTORE".`)
	end
end

local recording = MODE ~= "REPORT" and ChangeHistoryService:TryBeginRecording(`ReplaceEnvironmentModels {JOB} {MODE}`)
local ok, message = pcall(main)
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
if not ok then
	error(message, 0)
end
