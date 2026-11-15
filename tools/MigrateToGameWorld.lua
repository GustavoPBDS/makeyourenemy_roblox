-- One-off migration. Run ONCE in Studio Edit mode (Command Bar or Run Script).
-- Renames Workspace.MapBlockout to Workspace.GameWorld and its sector folders IN PLACE.
-- Nothing is copied, rebuilt or destroyed, and nothing outside MapBlockout is touched.
local RENAMES = { Plaza = "SpawnPlaza", Training = "TrainingArea", Expansion = "ExpansionField" }

local map = workspace:FindFirstChild("MapBlockout")
if workspace:FindFirstChild("GameWorld") then
	error("Workspace.GameWorld already exists; nothing was changed.")
elseif not map then
	error("Workspace.MapBlockout not found; nothing was changed.")
end

local before = #map:GetDescendants()
map.Name = "GameWorld"
for oldName, newName in RENAMES do
	local folder = map:FindFirstChild(oldName)
	if folder then
		folder.Name = newName
	end
end
-- The gate belongs to the forest.
local forest, gate = map:FindFirstChild("FrozenForest"), map:FindFirstChild("BossGate")
if forest and gate then
	gate.Parent = forest
end

local after = #map:GetDescendants()
game:GetService("ChangeHistoryService"):SetWaypoint("Migrate MapBlockout to GameWorld")
if after == before then
	print(`GameWorld ready: {after} instances preserved`)
else
	warn(`Instance count changed ({before} -> {after}); undo with Ctrl+Z and report it.`)
end
