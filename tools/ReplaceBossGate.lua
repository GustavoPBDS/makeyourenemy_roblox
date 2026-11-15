-- Replaces the procedural Frozen Forest Boss Gate with the imported custom model. Reversible.
-- Run in Studio EDIT mode (Command Bar or Run Script). Not synced by Rojo.
-- Same safety pattern as ReplaceEnvironmentModels.lua, kept separate so the tree job is untouched.
--
-- MODE:
--   "REPORT"  - changes nothing: validates the template and the old gate, prints the planned transform.
--   "REPLACE" - installs the custom gate. Refuses to run if it is already installed.
--   "UPDATE"  - RESTORE followed by REPLACE (use after re-importing the template or changing the values below).
--   "RESTORE" - removes the custom gate and puts the original objects back.
--
-- What is replaced inside Workspace.GameWorld.FrozenForest.BossGate (see tools/BuildFrozenForestArt.lua):
--   Gate         procedural door (Model). Its pivot (ground level, centre) and facing are reused.
--   FrozenRoots  white roots climbing the old door. The new model has its own frozen vegetation.
-- Both are MOVED to ServerStorage.EnvironmentBackups.FrozenForestBossGate (never destroyed or cloned).
-- Anything else in the BossGate folder, and everything outside it, is left alone.
-- The new model is also named "Gate" and has an invisible part "Threshold" holding the
-- "InteractionPoint" attachment, so BossGate.Gate.Threshold.InteractionPoint stays valid.
local MODE = "REPORT"

local TEMPLATE_PATH = { "EnvironmentAssets", "FrozenForest", "BossGateCustom" } -- under ServerStorage
local GATE_FOLDER = { "GameWorld", "FrozenForest", "BossGate" } -- under Workspace
local BACKUP_PATH = { "EnvironmentBackups", "FrozenForestBossGate" } -- under ServerStorage
local OLD_STRUCTURE = "Gate" -- its pivot defines where the new gate goes
local REPLACED = { "Gate", "FrozenRoots" } -- children of the folder that the new model replaces

-- Source model, in source units (1 unit = 1 stud at SCALE 1). From assets/BossGate/BossGate_report.md.
local SOURCE = {
	height = 18.13, -- top of the snow above the ground plane
	below = 0.6, -- plinth depth below the ground plane
	width = 14.0, -- architecture only (vegetation and snow reach about 16.1)
}
local SCALE = 1.0 -- 1.0 gives about 18.1 studs tall and 14 wide
local SINK = 0.0 -- extra studs to push the gate into the snow (the plinth is already 0.6 below ground)
-- Meshes used to find the centre and the front of the imported model (names from the GLB).
local CENTRE_MESH = "Architecture"
local FRONT_MESH = "Lock"
local FALLBACK_FRONT = Vector3.zAxis -- used only if FRONT_MESH is missing: the GLB front is +Z

-- Invisible colliders, in gate space: x to the gate's right, y up from the ground, z toward the front.
-- { name, centre, size } in source units. The player walks on the plinth and reaches the doors.
local COLLIDERS = {
	{ "Threshold", Vector3.new(0, -0.05, 0), Vector3.new(14.0, 1.1, 3.5) },
	{ "DoorWall", Vector3.new(0, 9.0, 0), Vector3.new(9.6, 17.6, 1.9) },
	{ "ColumnLeft", Vector3.new(-5.75, 8.9, 0), Vector3.new(2.5, 17.8, 3.1) },
	{ "ColumnRight", Vector3.new(5.75, 8.9, 0), Vector3.new(2.5, 17.8, 3.1) },
}
-- InteractionPoint in gate space (source units): in front of the lock, at reach height.
-- Its look direction points away from the doors, toward the player.
local INTERACTION = Vector3.new(0, 4.5, 2.6)

local TAG = "CustomBossGate"

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

if not RunService:IsEdit() then
	error("ReplaceBossGate runs only in Studio Edit mode. Nothing was changed.")
end
if not table.find({ "REPORT", "REPLACE", "UPDATE", "RESTORE" }, MODE) then
	error(`Unknown MODE "{MODE}". Nothing was changed.`)
end

local function resolve(root, path)
	local current = root
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return current
end

local function fmt(v)
	return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z)
end

local folder = resolve(Workspace, GATE_FOLDER)
if not folder then
	error(`Workspace.{table.concat(GATE_FOLDER, ".")} not found. Nothing was changed.`)
end

-- Extents of the BaseParts under `root`, expressed in the space of `frame`.
local function bounds(root, frame)
	local inverse = frame:Inverse()
	local low, high, count = Vector3.one * math.huge, Vector3.one * -math.huge, 0
	local parts = root:GetDescendants()
	table.insert(parts, root)
	for _, part in parts do
		if part:IsA("BasePart") then
			count += 1
			local half = part.Size / 2
			local cframe = inverse * part.CFrame
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local corner = cframe * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz)
						low, high = low:Min(corner), high:Max(corner)
					end
				end
			end
		end
	end
	return low, high, count
end

local function installed()
	for _, child in folder:GetChildren() do
		if child:GetAttribute(TAG) then
			return child
		end
	end
	return nil
end

local function backupFolder(create)
	local current = ServerStorage
	for _, name in BACKUP_PATH do
		local nextFolder = current:FindFirstChild(name)
		if not nextFolder then
			if not create then
				return nil
			end
			nextFolder = Instance.new("Folder")
			nextFolder.Name = name
			nextFolder.Parent = current
		end
		current = nextFolder
	end
	return current
end

---------------------------------------------------------------- template
-- Returns the template description, or nil plus the reason it cannot be used.
local function inspectTemplate()
	local template = resolve(ServerStorage, TEMPLATE_PATH)
	if not template then
		return nil, `ServerStorage.{table.concat(TEMPLATE_PATH, ".")} not found (import BossGate.glb and move it there)`
	end
	if not template:IsA("Model") then
		return nil, `template is a {template.ClassName}, expected a Model`
	end
	local meshParts, names = 0, {}
	for _, item in template:GetDescendants() do
		if item:IsA("MeshPart") then
			meshParts += 1
			names[item.Name] = item
		end
	end
	if meshParts == 0 then
		return nil, "template has no MeshPart"
	end
	local warnings = {}
	local pivot = template:GetPivot()
	local low, high = bounds(template, pivot)
	local unit = (high.Y - low.Y) / (SOURCE.height + SOURCE.below) -- studs per source unit, as imported
	if unit < 0.01 or unit > 100 then
		return nil, `template has an implausible height ({high.Y - low.Y} studs)`
	end
	if math.abs(unit - 1) > 0.02 then
		table.insert(warnings, string.format("imported at %.3f studs per unit; the scale is corrected automatically", unit))
	end

	-- centre: the architecture is symmetric, the vegetation is not
	local centreSource = names[CENTRE_MESH]
	local centre
	if centreSource then
		local cLow, cHigh = bounds(centreSource, pivot)
		centre = (cLow + cHigh) / 2
	else
		centre = (low + high) / 2
		table.insert(warnings, `mesh "{CENTRE_MESH}" not found: centre taken from the whole model (may be off by the vegetation)`)
	end
	local groundY = low.Y + SOURCE.below * unit
	local origin = Vector3.new(centre.X, groundY, centre.Z)
	if Vector3.new(origin.X, 0, origin.Z).Magnitude > 0.5 * unit or math.abs(groundY) > 0.5 * unit then
		table.insert(warnings, `pivot is not at the base centre (offset {fmt(origin)}); position is corrected automatically`)
	end

	-- front: the lock sits on the front face of the doors
	local front
	local frontSource = names[FRONT_MESH]
	if frontSource then
		local fLow, fHigh = bounds(frontSource, pivot)
		local offset = (fLow + fHigh) / 2 - centre
		offset = Vector3.new(offset.X, 0, offset.Z)
		if offset.Magnitude > 0.05 * unit then
			front = if math.abs(offset.X) > math.abs(offset.Z)
				then Vector3.new(math.sign(offset.X), 0, 0)
				else Vector3.new(0, 0, math.sign(offset.Z))
		end
	end
	if not front then
		front = FALLBACK_FRONT
		table.insert(warnings, `front could not be measured from "{FRONT_MESH}"; assuming {fmt(front)}. Check the facing after REPLACE`)
	end
	-- width must run across the front
	local size = high - low
	local across = if math.abs(front.X) > 0.5 then size.Z else size.X
	local deep = if math.abs(front.X) > 0.5 then size.X else size.Z
	if across < deep then
		table.insert(warnings, "the model is deeper than wide along the measured front: the facing is probably wrong")
	end
	for _, name in { "LeftDoor", "RightDoor" } do
		if not names[name] then
			table.insert(warnings, `mesh "{name}" not found: the two door leaves may have been merged or renamed by the import`)
		end
	end
	for _, item in template:GetDescendants() do
		if item:IsA("MeshPart") and item.TextureID == "" and not item:FindFirstChildOfClass("SurfaceAppearance") then
			table.insert(warnings, `{item.Name} has no texture or SurfaceAppearance (the baked colours were not imported)`)
		end
	end
	return {
		template = template,
		meshParts = meshParts,
		unit = unit,
		normalize = template:GetScale() / unit,
		-- gate space inside the template's pivot space: origin on the ground, looking at the front
		frame = CFrame.lookAt(origin, origin + front),
		size = size / unit,
		front = front,
		warnings = warnings,
	}
end

---------------------------------------------------------------- old gate
-- Where the gate stands: pivot of the old structure, facing its InteractionPoint (or its +Z).
local function inspectOld()
	local old = folder:FindFirstChild(OLD_STRUCTURE)
	if not old or old:GetAttribute(TAG) then
		return nil, `{folder:GetFullName()}.{OLD_STRUCTURE} (procedural) not found`
	end
	if not old:IsA("PVInstance") then
		return nil, `{OLD_STRUCTURE} is a {old.ClassName}, expected a Model`
	end
	local pivot = old:GetPivot()
	local attachment = old:FindFirstChild("InteractionPoint", true)
	local front = pivot.ZVector -- the generator builds the door facing +Z of its pivot
	local note = "old pivot +Z"
	if attachment and attachment:IsA("Attachment") then
		local offset = attachment.WorldPosition - pivot.Position
		offset = Vector3.new(offset.X, 0, offset.Z)
		if offset.Magnitude > 0.5 then
			front = offset.Unit
			note = "toward the old InteractionPoint"
		end
	end
	front = Vector3.new(front.X, 0, front.Z).Unit
	local low, high = bounds(old, CFrame.lookAt(pivot.Position, pivot.Position + front))
	return {
		model = old,
		position = pivot.Position,
		front = front,
		frontNote = note,
		size = high - low,
		low = low,
		attachment = if attachment and attachment:IsA("Attachment") then attachment else nil,
	}
end

---------------------------------------------------------------- operations
local function restore()
	local backup = backupFolder(false)
	local originals = backup and backup:GetChildren() or {}
	local custom = installed()
	if #originals == 0 then
		if custom then
			warn("[BossGate] RESTORE: the custom gate is installed but the backup is empty. Nothing was changed.")
		else
			print("[BossGate] RESTORE: nothing to restore.")
		end
		return false
	end
	for _, original in originals do
		original.Parent = folder -- originals were only moved, so pivot, scale and children are intact
	end
	if custom then
		custom:Destroy()
	end
	backup:Destroy()
	print(`[BossGate] RESTORE: {#originals} original objects back in {folder:GetFullName()}.`)
	return true
end

local function report(info, old)
	print(`  template: {info.meshParts} MeshParts, {string.format("%.2f x %.2f x %.2f", info.size.X, info.size.Y, info.size.Z)} source units (x, y, z), front {fmt(info.front)} in its own space`)
	for _, warning in info.warnings do
		warn(`  template: {warning}`)
	end
	local k = SCALE
	print(string.format("  new gate: about %.1f studs tall above the snow, %.1f wide (architecture), scale factor %.3f",
		SOURCE.height * k - SINK, SOURCE.width * k, info.normalize * k))
	print(`  old gate: position {fmt(old.position)}, front {fmt(old.front)} ({old.frontNote}), size {fmt(old.size)}, lowest point {string.format("%.2f", old.low.Y)} below pivot`)
	local target = CFrame.lookAt(old.position, old.position + old.front)
	local point = target * (Vector3.new(-INTERACTION.X, INTERACTION.Y, -INTERACTION.Z) * k)
	print(`  InteractionPoint: new {fmt(point)}{if old.attachment then `, old {fmt(old.attachment.WorldPosition)}` else " (the old gate has none)"}`)
	local kept = {}
	for _, child in folder:GetChildren() do
		if not table.find(REPLACED, child.Name) then
			table.insert(kept, child.Name)
		end
	end
	print(`  moved to backup: {table.concat(REPLACED, ", ")} | left in place: {if #kept > 0 then table.concat(kept, ", ") else "(nothing else in the folder)"}`)
end

local function replace(info, old)
	local k = SCALE
	local ground = old.position - Vector3.new(0, SINK, 0)
	-- gate space in the world: origin on the snow at the old pivot, looking where the old gate faced
	local target = CFrame.lookAt(ground, ground + old.front)
	-- gate-space helper: x to the gate's right, y up, z toward the front (lookAt looks along -Z)
	local function place(v)
		return target * CFrame.new(-v.X * k, v.Y * k, -v.Z * k)
	end

	local gate = info.template:Clone()
	gate.Name = OLD_STRUCTURE
	gate:ScaleTo(info.normalize * k)
	local scaledFrame = CFrame.lookAt(info.frame.Position * (k / info.unit), info.frame.Position * (k / info.unit) + info.front)
	gate:PivotTo(target * scaledFrame:Inverse())
	for _, part in gate:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		end
	end

	local threshold
	for _, spec in COLLIDERS do
		local part = Instance.new("Part")
		part.Name = spec[1]
		part.Size = spec[3] * k
		part.CFrame = place(spec[2])
		part.Transparency = 1
		part.Anchored = true
		part.CanTouch = false
		part.Parent = gate
		if spec[1] == "Threshold" then
			threshold = part
		end
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "InteractionPoint"
	attachment.Parent = threshold
	local point = place(INTERACTION).Position
	attachment.WorldCFrame = CFrame.lookAt(point, point + old.front)
	if old.attachment then
		for name, value in old.attachment:GetAttributes() do
			attachment:SetAttribute(name, value)
		end
	end

	gate.WorldPivot = target -- same convention as the old gate: ground level, centre, facing the path
	gate:SetAttribute(TAG, true)
	gate:SetAttribute("OriginalPivot", old.model:GetPivot())
	gate.Parent = folder

	-- the new gate is in place; only now are the old objects put away (moved, never destroyed)
	local backup = backupFolder(true)
	local moved = 0
	for _, child in folder:GetChildren() do
		if child ~= gate and table.find(REPLACED, child.Name) then
			child.Parent = backup
			moved += 1
		end
	end
	Selection:Set({ gate })
	print(`[BossGate] REPLACE done: {moved} original objects moved to ServerStorage.{table.concat(BACKUP_PATH, ".")}.`)
	print(`[BossGate] The new gate is selected (press F). Undo: Ctrl+Z, or MODE = "RESTORE".`)
end

local function main()
	print(`[BossGate] {MODE}`)
	if MODE == "RESTORE" then
		restore()
		return
	end
	if MODE == "UPDATE" then
		-- validate the template before touching anything
		local check, reason = inspectTemplate()
		if not check then
			warn(`[BossGate] UPDATE cancelled, nothing was changed: {reason}`)
			return
		end
		if installed() and not restore() then
			return
		end
	elseif installed() then
		if MODE == "REPLACE" then
			warn('[BossGate] The custom gate is already installed. Nothing was changed. Use MODE = "UPDATE" to reinstall or "RESTORE" to undo.')
		else
			print('[BossGate] The custom gate is already installed. REPORT describes the template only; use "RESTORE" to see the old gate again.')
			local info, reason = inspectTemplate()
			if info then
				for _, warning in info.warnings do
					warn(`  template: {warning}`)
				end
				print(`  template OK: {info.meshParts} MeshParts`)
			else
				warn(`  template UNUSABLE: {reason}`)
			end
		end
		return
	end

	local info, reason = inspectTemplate()
	if not info then
		warn(`[BossGate] Template unusable, nothing was changed: {reason}`)
		return
	end
	local old, oldReason = inspectOld()
	if not old then
		warn(`[BossGate] Old gate unusable, nothing was changed: {oldReason}`)
		return
	end
	local backup = backupFolder(false)
	if backup and #backup:GetChildren() > 0 then
		warn('[BossGate] The backup folder already holds objects but no custom gate is installed. Nothing was changed; run "RESTORE" first.')
		return
	end
	report(info, old)
	if MODE == "REPORT" then
		print("[BossGate] REPORT only: nothing was changed.")
		return
	end
	replace(info, old)
end

local recording = MODE ~= "REPORT" and ChangeHistoryService:TryBeginRecording(`ReplaceBossGate {MODE}`)
local ok, message = pcall(main)
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
if not ok then
	error(message, 0)
end
