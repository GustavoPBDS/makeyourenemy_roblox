-- Quest System V1: temporary test objects for the manual tests in Studio.
--
-- HOW TO USE: press Play, switch the Studio view to the SERVER (button
-- "Current: Client" in the Test tab), paste this whole file in the Command Bar
-- and press Enter. Run it again to remove what it created.
--
-- It creates, 12 studs in front of the first player:
--   a yellow pillar  -> quest object "TestBeacon" (last step of the test quest
--                       "Test Trial"); walk to it and press E
--   a green slab     -> quest region "TestRegion" (no quest uses it: it only
--                       shows in the server Output that regions are reported)
-- Everything lives in Workspace.Runtime.QuestTestObjects and exists only during
-- this Play session: nothing is saved in the place, nothing of the map is touched.
-- It refuses to run outside Studio or in Edit mode.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "QuestTestObjects"

if not RunService:IsStudio() or not RunService:IsRunning() or not RunService:IsServer() then
	warn("[QuestTestObjects] Run this in Studio, during Play, with the view on the Server.")
	return
end

local parent = workspace:FindFirstChild("Runtime") or workspace
local existing = parent:FindFirstChild(FOLDER_NAME)
if existing then
	existing:Destroy()
	print("[QuestTestObjects] removed.")
	return
end

local player = Players:GetPlayers()[1]
local root = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
if not root then
	warn("[QuestTestObjects] No player character found.")
	return
end

local folder = Instance.new("Folder")
folder.Name = FOLDER_NAME
folder.Parent = parent

local ahead = root.CFrame * CFrame.new(0, 0, -12)

local beacon = Instance.new("Part")
beacon.Name = "TestBeacon"
beacon.Anchored = true
beacon.Size = Vector3.new(2, 6, 2)
beacon.Material = Enum.Material.Neon
beacon.Color = Color3.fromRGB(255, 220, 80)
beacon.CFrame = ahead
beacon:SetAttribute("QuestObjectId", "TestBeacon")
beacon:SetAttribute("ObjectText", "Test Beacon")
beacon:SetAttribute("ActionText", "Touch")
beacon.Parent = folder
CollectionService:AddTag(beacon, "QuestObject")

local region = Instance.new("Part")
region.Name = "TestRegion"
region.Anchored = true
region.CanCollide = false
region.Size = Vector3.new(16, 12, 16)
region.Transparency = 0.8
region.Color = Color3.fromRGB(90, 220, 120)
region.CFrame = ahead * CFrame.new(24, 3, 0)
region:SetAttribute("QuestRegionId", "TestRegion")
region.Parent = folder
CollectionService:AddTag(region, "QuestRegion")

print("[QuestTestObjects] created: yellow pillar = TestBeacon (press E), green slab = TestRegion. Run again to remove.")
