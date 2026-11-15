-- Installs the Central HUB art pass ("Sanctuary of the Six") on the spawn plaza. Reversible.
-- Run in Studio EDIT mode (Command Bar or Run Script). Not synced by Rojo.
-- Same safety pattern as ReplaceEnvironmentModels.lua / ReplaceBossGate.lua.
--
-- MODE:
--   "REPORT"  - changes nothing: validates the templates, prints the plan (items, triangles, missing assets).
--   "INSTALL" - builds Workspace.GameWorld.SpawnPlaza.HubArt. Refuses to run if it is already installed.
--   "UPDATE"  - RESTORE followed by INSTALL (after re-importing templates or changing the layout).
--   "RESTORE" - removes HubArt and puts every stored original back.
--
-- What it touches, and nothing else:
--   Workspace.GameWorld.SpawnPlaza           new Model "HubArt" (paving, sanctuary, gateways, balustrade, greenery).
--   SpawnPlaza children named in HIDDEN      blockout placeholders (dais, posts, label) MOVED to
--                                            ServerStorage.EnvironmentBackups.HubArt (never destroyed or cloned).
--   SpawnLocation (if ALIGN_SPAWN)           lowered so its top meets the new floor; the original CFrame is stored
--                                            as an attribute and put back by RESTORE. Its X/Z never change.
--   Workspace.GameWorld.Paths, Floor, Terrain, every other region: untouched.
-- Templates: import each assets/Hub/exports/<Asset>.glb and move it to ServerStorage.EnvironmentAssets.Hub.<Asset>
-- (a MeshPart or a Model of MeshParts, 1 unit = 1 stud, origin on the ground, front = +Z of the GLB).
local MODE = "REPORT"

local TEMPLATE_PATH = { "EnvironmentAssets", "Hub" } -- under ServerStorage
local TARGET_PATH = { "GameWorld", "SpawnPlaza" } -- under Workspace
local BACKUP_PATH = { "EnvironmentBackups", "HubArt" } -- under ServerStorage
local HIDDEN = { "SpawnDais", "Post", "Label" } -- blockout children of SpawnPlaza moved to the backup folder
local ROOT_NAME = "HubArt"
local TAG = "HubArtVersion"
local VERSION = 1

local PLAZA_CENTRE = Vector3.new(0, 0, 80) -- tools/BuildMapBlockout.lua: SECTORS.Plaza
local PLAZA_RADIUS = 60
local BASE_Y = 0 -- ground level of the blockout
local ALIGN_SPAWN = true -- lower the SpawnLocation onto the seal (Y only); false leaves it where it is
local ADD_LIGHTS = true -- PointLights in lanterns and braziers
local ADD_FIRE = true -- Fire effect in the braziers
local FRONT_IS_POSITIVE_Z = true -- the imported meshes face +Z (GLB front). Set false if the emblems face inward.

-- Paving layers (Parts, not meshes): the sanctuary stands a little higher than the rest of the plaza.
local PAVING = {
	{ name = "PlazaPaving", radius = PLAZA_RADIUS, top = 0.4, thickness = 1, color = Color3.fromRGB(176, 162, 140), material = Enum.Material.Sandstone },
	{ name = "SanctuaryPaving", radius = 21.5, top = 0.5, thickness = 1, color = Color3.fromRGB(142, 128, 108), material = Enum.Material.Slate },
}
-- Height of the ground each group stands on (above BASE_Y); groups not listed use PlazaPaving.
local GROUND = { Sanctuary = 0.5 }
local EMBLEM_MOUNT = { radial = 0.8, height = 7.3 } -- plaque centre from the pillar axis, in pillar studs
local LANTERN_LIGHT = { offset = Vector3.new(0, 4.1, 0), color = Color3.fromRGB(255, 214, 150), brightness = 1.4, range = 16 }
local BRAZIER_LIGHT = { offset = Vector3.new(0, 1.9, 0), color = Color3.fromRGB(255, 160, 80), brightness = 2.2, range = 22 }
local GLOW_MATERIAL = Enum.Material.Neon -- lantern glass and embers (small surfaces only)
-- Invisible colliders in asset space (x right, y up, z front), studs at scale 1: { shape, centre, size }.
-- Arches, lintels, braziers, emblems and shrubs have none (overhead or soft).
local COLLIDERS = {
	HubPillar = { { "Cylinder", Vector3.new(0, 5.5, 0), Vector3.new(11, 3.3, 3.3) } },
	HubLantern = { { "Block", Vector3.new(0, 2.9, 0), Vector3.new(1.3, 5.8, 1.3) } },
	HubBalustrade = { { "Block", Vector3.new(0, 1.45, 0), Vector3.new(6, 2.9, 0.9) } },
	HubBalusterPost = { { "Block", Vector3.new(0, 2.05, 0), Vector3.new(1.2, 4.1, 1.2) } },
	HubPlanter = { { "Cylinder", Vector3.new(0, 0.65, 0), Vector3.new(1.3, 4.6, 4.6) } },
	HubBench = { { "Block", Vector3.new(0, 0.8, 0), Vector3.new(4.8, 1.6, 1.5) } },
	HubSeal = { { "Cylinder", Vector3.new(0, 0.2, 0), Vector3.new(0.4, 40, 40) } },
}
local SEAL_BASE = 0.3 -- flat centre of the seal above its origin (the reliefs around it rise to 0.54)

-- BEGIN GENERATED (assets/Hub/hub_layout.py --write-lua; do not edit by hand)
-- Positions in studs relative to the plaza centre; face = direction of the front, degrees, 0 = +X, 90 = -Z.
local LAYOUT = {
	{ asset = "HubSeal", x = 0.000, y = 0.000, z = 0.000, face = 90.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubPillar", x = 16.000, y = 0.000, z = -0.000, face = 0.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "Light" },
	{ asset = "HubEmblem_Light", x = 16.000, y = 0.000, z = -0.000, face = 0.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "EmblemMount" },
	{ asset = "HubBrazier", x = 16.000, y = 11.000, z = -0.000, face = 0.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubPillar", x = 8.000, y = 0.000, z = -13.856, face = 60.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "Wind" },
	{ asset = "HubEmblem_Wind", x = 8.000, y = 0.000, z = -13.856, face = 60.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "EmblemMount" },
	{ asset = "HubBrazier", x = 8.000, y = 11.000, z = -13.856, face = 60.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubPillar", x = -8.000, y = 0.000, z = -13.856, face = 120.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "Water" },
	{ asset = "HubEmblem_Water", x = -8.000, y = 0.000, z = -13.856, face = 120.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "EmblemMount" },
	{ asset = "HubBrazier", x = -8.000, y = 11.000, z = -13.856, face = 120.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubPillar", x = -16.000, y = 0.000, z = -0.000, face = 180.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "Darkness" },
	{ asset = "HubEmblem_Darkness", x = -16.000, y = 0.000, z = -0.000, face = 180.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "EmblemMount" },
	{ asset = "HubBrazier", x = -16.000, y = 11.000, z = -0.000, face = 180.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubPillar", x = -8.000, y = 0.000, z = 13.856, face = 240.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "Earth" },
	{ asset = "HubEmblem_Earth", x = -8.000, y = 0.000, z = 13.856, face = 240.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "EmblemMount" },
	{ asset = "HubBrazier", x = -8.000, y = 11.000, z = 13.856, face = 240.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubPillar", x = 8.000, y = 0.000, z = 13.856, face = 300.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "Fire" },
	{ asset = "HubEmblem_Fire", x = 8.000, y = 0.000, z = 13.856, face = 300.000, scale = 1.000, sx = 1.000, group = "Sanctuary", tag = "EmblemMount" },
	{ asset = "HubBrazier", x = 8.000, y = 11.000, z = 13.856, face = 300.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubArch", x = 12.000, y = 0.000, z = -6.928, face = 30.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubArch", x = 0.000, y = 0.000, z = -13.856, face = 90.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubArch", x = -12.000, y = 0.000, z = -6.928, face = 150.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubArch", x = -12.000, y = 0.000, z = 6.928, face = 210.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubArch", x = -0.000, y = 0.000, z = 13.856, face = 270.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubArch", x = 12.000, y = 0.000, z = 6.928, face = 330.000, scale = 1.000, sx = 1.000, group = "Sanctuary" },
	{ asset = "HubLantern", x = 27.000, y = 0.000, z = -0.000, face = 0.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = 13.500, y = 0.000, z = -23.383, face = 60.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = -13.500, y = 0.000, z = -23.383, face = 120.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = -27.000, y = 0.000, z = -0.000, face = 180.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = -13.500, y = 0.000, z = 23.383, face = 240.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = 13.500, y = 0.000, z = 23.383, face = 300.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubPillar", x = 10.000, y = 0.000, z = -52.000, face = 270.000, scale = 1.000, sx = 1.000, group = "Gateway_BossGate" },
	{ asset = "HubPillar", x = -10.000, y = 0.000, z = -52.000, face = 270.000, scale = 1.000, sx = 1.000, group = "Gateway_BossGate" },
	{ asset = "HubLintel", x = 0.000, y = 11.000, z = -52.000, face = 90.000, scale = 1.000, sx = 1.300, group = "Gateway_BossGate" },
	{ asset = "HubLantern", x = 13.000, y = 0.000, z = -45.000, face = 90.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = -13.000, y = 0.000, z = -45.000, face = 90.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubPillar", x = -7.000, y = 0.000, z = 52.000, face = 90.000, scale = 0.850, sx = 1.000, group = "Gateway_Collection" },
	{ asset = "HubPillar", x = 7.000, y = 0.000, z = 52.000, face = 90.000, scale = 0.850, sx = 1.000, group = "Gateway_Collection" },
	{ asset = "HubLintel", x = -0.000, y = 9.350, z = 52.000, face = 270.000, scale = 0.850, sx = 1.000, group = "Gateway_Collection" },
	{ asset = "HubLantern", x = -10.000, y = 0.000, z = 45.000, face = 270.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = 10.000, y = 0.000, z = 45.000, face = 270.000, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubPillar", x = 51.153, y = 0.000, z = 11.679, face = 174.806, scale = 0.850, sx = 1.000, group = "Gateway_Contracts" },
	{ asset = "HubPillar", x = 52.420, y = 0.000, z = -2.263, face = 174.806, scale = 0.850, sx = 1.000, group = "Gateway_Contracts" },
	{ asset = "HubLintel", x = 51.786, y = 9.350, z = 4.708, face = 354.806, scale = 0.850, sx = 1.000, group = "Gateway_Contracts" },
	{ asset = "HubLantern", x = 43.910, y = 0.000, z = 14.033, face = 354.806, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = 45.721, y = 0.000, z = -5.885, face = 354.806, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubPillar", x = -50.241, y = 0.000, z = -15.128, face = 350.910, scale = 0.850, sx = 1.000, group = "Gateway_Ruins" },
	{ asset = "HubPillar", x = -52.453, y = 0.000, z = -1.303, face = 350.910, scale = 0.850, sx = 1.000, group = "Gateway_Ruins" },
	{ asset = "HubLintel", x = -51.347, y = 9.350, z = -8.216, face = 170.910, scale = 0.850, sx = 1.000, group = "Gateway_Ruins" },
	{ asset = "HubLantern", x = -42.855, y = 0.000, z = -16.984, face = 170.910, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = -46.015, y = 0.000, z = 2.765, face = 170.910, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubPillar", x = -47.676, y = 0.000, z = 21.909, face = 32.347, scale = 0.850, sx = 1.000, group = "Gateway_Training" },
	{ asset = "HubPillar", x = -40.185, y = 0.000, z = 33.736, face = 32.347, scale = 0.850, sx = 1.000, group = "Gateway_Training" },
	{ asset = "HubLintel", x = -43.931, y = 9.350, z = 27.823, face = 212.347, scale = 0.850, sx = 1.000, group = "Gateway_Training" },
	{ asset = "HubLantern", x = -43.367, y = 0.000, z = 15.629, face = 212.347, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = -32.666, y = 0.000, z = 32.526, face = 212.347, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubPillar", x = 38.318, y = 0.000, z = 35.843, face = 144.578, scale = 0.850, sx = 1.000, group = "Gateway_Dock" },
	{ asset = "HubPillar", x = 46.432, y = 0.000, z = 24.434, face = 144.578, scale = 0.850, sx = 1.000, group = "Gateway_Dock" },
	{ asset = "HubLintel", x = 42.375, y = 9.350, z = 30.139, face = 324.578, scale = 0.850, sx = 1.000, group = "Gateway_Dock" },
	{ asset = "HubLantern", x = 30.875, y = 0.000, z = 34.231, face = 324.578, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = 42.467, y = 0.000, z = 17.932, face = 324.578, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubPillar", x = 50.427, y = 0.000, z = -14.494, face = 203.703, scale = 0.850, sx = 1.000, group = "Gateway_Expansion" },
	{ asset = "HubPillar", x = 44.800, y = 0.000, z = -27.313, face = 203.703, scale = 0.850, sx = 1.000, group = "Gateway_Expansion" },
	{ asset = "HubLintel", x = 47.613, y = 9.350, z = -20.903, face = 23.703, scale = 0.850, sx = 1.000, group = "Gateway_Expansion" },
	{ asset = "HubLantern", x = 45.224, y = 0.000, z = -8.933, face = 23.703, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubLantern", x = 37.184, y = 0.000, z = -27.246, face = 23.703, scale = 1.000, sx = 1.000, group = "Lanterns" },
	{ asset = "HubBalustrade", x = 56.298, y = 0.000, z = -8.917, face = 9.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 56.688, y = 0.000, z = -5.958, face = 6.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 55.754, y = 0.000, z = -11.851, face = 12.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 44.297, y = 0.000, z = -35.871, face = 39.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 46.114, y = 0.000, z = -33.504, face = 36.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 40.305, y = 0.000, z = -40.305, face = 45.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 35.871, y = 0.000, z = -44.297, face = 51.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 31.044, y = 0.000, z = -47.804, face = 57.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 25.877, y = 0.000, z = -50.787, face = 63.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 28.500, y = 0.000, z = -49.363, face = 60.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 20.427, y = 0.000, z = -53.214, face = 69.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 14.753, y = 0.000, z = -55.058, face = 75.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 11.851, y = 0.000, z = -55.754, face = 78.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -14.753, y = 0.000, z = -55.058, face = 105.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -11.851, y = 0.000, z = -55.754, face = 102.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -20.427, y = 0.000, z = -53.214, face = 111.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -25.877, y = 0.000, z = -50.787, face = 117.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -31.044, y = 0.000, z = -47.804, face = 123.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -28.500, y = 0.000, z = -49.363, face = 120.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -35.871, y = 0.000, z = -44.297, face = 129.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -40.305, y = 0.000, z = -40.305, face = 135.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -44.297, y = 0.000, z = -35.871, face = 141.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -47.804, y = 0.000, z = -31.044, face = 147.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -50.787, y = 0.000, z = -25.877, face = 153.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -49.363, y = 0.000, z = -28.500, face = 150.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -53.214, y = 0.000, z = -20.427, face = 159.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -54.210, y = 0.000, z = -17.614, face = 162.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -56.922, y = 0.000, z = 2.983, face = 183.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -57.000, y = 0.000, z = -0.000, face = 180.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -56.298, y = 0.000, z = 8.917, face = 189.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -55.058, y = 0.000, z = 14.753, face = 195.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -53.214, y = 0.000, z = 20.427, face = 201.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -52.072, y = 0.000, z = 23.184, face = 204.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -40.305, y = 0.000, z = 40.305, face = 225.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -42.359, y = 0.000, z = 38.140, face = 222.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -35.871, y = 0.000, z = 44.297, face = 231.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -31.044, y = 0.000, z = 47.804, face = 237.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -25.877, y = 0.000, z = 50.787, face = 243.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -28.500, y = 0.000, z = 49.363, face = 240.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -20.427, y = 0.000, z = 53.214, face = 249.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = -14.753, y = 0.000, z = 55.058, face = 255.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = -11.851, y = 0.000, z = 55.754, face = 258.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 14.753, y = 0.000, z = 55.058, face = 285.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 11.851, y = 0.000, z = 55.754, face = 282.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 20.427, y = 0.000, z = 53.214, face = 291.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 25.877, y = 0.000, z = 50.787, face = 297.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 31.044, y = 0.000, z = 47.804, face = 303.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 28.500, y = 0.000, z = 49.363, face = 300.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 35.871, y = 0.000, z = 44.297, face = 309.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 38.140, y = 0.000, z = 42.359, face = 312.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalustrade", x = 53.214, y = 0.000, z = 20.427, face = 339.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 52.072, y = 0.000, z = 23.184, face = 336.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubBalusterPost", x = 54.210, y = 0.000, z = 17.614, face = 342.000, scale = 1.000, sx = 1.000, group = "Balustrade" },
	{ asset = "HubPlanter", x = 37.529, y = 0.000, z = -33.791, face = 42.000, scale = 1.000, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = 37.529, y = 0.950, z = -33.791, face = 82.000, scale = 1.150, sx = 1.000, group = "Greenery" },
	{ asset = "HubBench", x = 29.977, y = 0.000, z = -41.260, face = 234.000, scale = 1.000, sx = 1.000, group = "Furniture" },
	{ asset = "HubPlanter", x = 20.540, y = 0.000, z = -46.134, face = 66.000, scale = 1.000, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = 20.540, y = 0.950, z = -46.134, face = 106.000, scale = 1.150, sx = 1.000, group = "Greenery" },
	{ asset = "HubBench", x = -20.744, y = 0.000, z = -46.591, face = 294.000, scale = 1.000, sx = 1.000, group = "Furniture" },
	{ asset = "HubPlanter", x = -29.683, y = 0.000, z = -40.855, face = 126.000, scale = 1.000, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = -29.683, y = 0.950, z = -40.855, face = 166.000, scale = 1.150, sx = 1.000, group = "Greenery" },
	{ asset = "HubBench", x = -37.900, y = 0.000, z = -34.126, face = 318.000, scale = 1.000, sx = 1.000, group = "Furniture" },
	{ asset = "HubPlanter", x = -43.734, y = 0.000, z = -25.250, face = 150.000, scale = 1.000, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = -43.734, y = 0.950, z = -25.250, face = 190.000, scale = 1.150, sx = 1.000, group = "Greenery" },
	{ asset = "HubBench", x = -50.721, y = 0.000, z = 5.331, face = 6.000, scale = 1.000, sx = 1.000, group = "Furniture" },
	{ asset = "HubPlanter", x = -29.683, y = 0.000, z = 40.855, face = 234.000, scale = 1.000, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = -29.683, y = 0.950, z = 40.855, face = 274.000, scale = 1.150, sx = 1.000, group = "Greenery" },
	{ asset = "HubBench", x = -20.744, y = 0.000, z = 46.591, face = 66.000, scale = 1.000, sx = 1.000, group = "Furniture" },
	{ asset = "HubPlanter", x = 20.540, y = 0.000, z = 46.134, face = 294.000, scale = 1.000, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = 20.540, y = 0.950, z = 46.134, face = 334.000, scale = 1.150, sx = 1.000, group = "Greenery" },
	{ asset = "HubBench", x = 29.977, y = 0.000, z = 41.260, face = 126.000, scale = 1.000, sx = 1.000, group = "Furniture" },
	{ asset = "HubShrubA", x = 28.369, y = 0.000, z = 2.732, face = 0.000, scale = 0.650, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = 28.369, y = 0.000, z = -2.732, face = 0.000, scale = 0.850, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = 16.550, y = 0.000, z = -23.202, face = 180.000, scale = 0.650, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = 11.819, y = 0.000, z = -25.934, face = 180.000, scale = 0.850, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = -11.819, y = 0.000, z = -25.934, face = 0.000, scale = 0.650, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = -16.550, y = 0.000, z = -23.202, face = 0.000, scale = 0.850, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = -28.369, y = 0.000, z = -2.732, face = 180.000, scale = 0.650, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = -28.369, y = 0.000, z = 2.732, face = 180.000, scale = 0.850, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = -16.550, y = 0.000, z = 23.202, face = 0.000, scale = 0.650, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = -11.819, y = 0.000, z = 25.934, face = 0.000, scale = 0.850, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubA", x = 11.819, y = 0.000, z = 25.934, face = 180.000, scale = 0.650, sx = 1.000, group = "Greenery" },
	{ asset = "HubShrubB", x = 16.550, y = 0.000, z = 23.202, face = 180.000, scale = 0.850, sx = 1.000, group = "Greenery" },
}
-- Source bounds in Blender axes (x right, y depth with the front at -y, z up), studs, origin on the ground.
local ASSET_INFO = {
	HubArch = { triangles = 1936, meshes = 1, min = Vector3.new(-7.711, -1.140, 11.079), max = Vector3.new(7.711, 1.140, 15.738) },
	HubBalusterPost = { triangles = 284, meshes = 1, min = Vector3.new(-0.600, -0.600, 0.000), max = Vector3.new(0.600, 0.600, 4.150) },
	HubBalustrade = { triangles = 1168, meshes = 1, min = Vector3.new(-3.000, -0.450, 0.000), max = Vector3.new(3.000, 0.450, 2.900) },
	HubBench = { triangles = 204, meshes = 1, min = Vector3.new(-2.400, -0.740, 0.000), max = Vector3.new(2.400, 0.740, 1.550) },
	HubBrazier = { triangles = 1220, meshes = 2, min = Vector3.new(-1.380, -1.380, 0.000), max = Vector3.new(1.380, 1.380, 1.540) },
	HubEmblem_Darkness = { triangles = 1678, meshes = 1, min = Vector3.new(-1.500, -0.560, -1.500), max = Vector3.new(1.500, 0.000, 1.500) },
	HubEmblem_Earth = { triangles = 1948, meshes = 1, min = Vector3.new(-1.500, -0.440, -1.500), max = Vector3.new(1.500, 0.000, 1.500) },
	HubEmblem_Fire = { triangles = 1078, meshes = 1, min = Vector3.new(-1.500, -0.491, -1.500), max = Vector3.new(1.500, 0.000, 1.500) },
	HubEmblem_Light = { triangles = 1384, meshes = 1, min = Vector3.new(-1.500, -0.580, -1.500), max = Vector3.new(1.500, 0.000, 1.500) },
	HubEmblem_Water = { triangles = 2274, meshes = 1, min = Vector3.new(-1.500, -0.440, -1.500), max = Vector3.new(1.500, 0.000, 1.500) },
	HubEmblem_Wind = { triangles = 2802, meshes = 1, min = Vector3.new(-1.500, -0.440, -1.500), max = Vector3.new(1.500, 0.000, 1.500) },
	HubLantern = { triangles = 496, meshes = 2, min = Vector3.new(-0.924, -0.924, 0.000), max = Vector3.new(0.924, 0.924, 5.780) },
	HubLintel = { triangles = 2172, meshes = 1, min = Vector3.new(-8.300, -1.060, 0.000), max = Vector3.new(8.300, 1.060, 5.560) },
	HubPillar = { triangles = 4938, meshes = 1, min = Vector3.new(-1.650, -1.650, 0.000), max = Vector3.new(1.650, 1.650, 11.000) },
	HubPlanter = { triangles = 208, meshes = 1, min = Vector3.new(-2.236, -2.236, 0.000), max = Vector3.new(2.236, 2.236, 1.300) },
	HubSeal = { triangles = 7690, meshes = 1, min = Vector3.new(-20.000, -20.000, 0.000), max = Vector3.new(20.000, 20.000, 0.540) },
	HubShrubA = { triangles = 2600, meshes = 1, min = Vector3.new(-1.789, -1.402, 0.082), max = Vector3.new(1.834, 1.039, 2.396) },
	HubShrubB = { triangles = 2598, meshes = 1, min = Vector3.new(-1.682, -1.457, 0.080), max = Vector3.new(2.024, 1.789, 2.262) },
}
-- END GENERATED

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

if not RunService:IsEdit() then
	error("InstallHubArt runs only in Studio Edit mode. Nothing was changed.")
end
if not table.find({ "REPORT", "INSTALL", "UPDATE", "RESTORE" }, MODE) then
	error(`Unknown MODE "{MODE}". Nothing was changed.`)
end

local function resolve(root, path)
	local current = root
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return current
end

local function ensureFolder(root, path)
	local current = root
	for _, name in path do
		local child = current:FindFirstChild(name)
		if not child then
			child = Instance.new("Folder")
			child.Name = name
			child.Parent = current
		end
		current = child
	end
	return current
end

local target = resolve(Workspace, TARGET_PATH)
if not target then
	error(`Workspace.{table.concat(TARGET_PATH, ".")} not found. Nothing was changed.`)
end

local function installed()
	local root = target:FindFirstChild(ROOT_NAME)
	return root and root:GetAttribute(TAG) and root or nil
end

-- Extents of every BasePart of `model` in its pivot space.
local function localBounds(model)
	local inverse = model:GetPivot():Inverse()
	local low, high, count = Vector3.one * math.huge, Vector3.one * -math.huge, 0
	local parts = model:GetDescendants()
	table.insert(parts, model)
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

---------------------------------------------------------------- templates
local templates = {}

-- Returns a description of the template, or nil plus the reason it cannot be used.
local function inspectTemplate(name)
	local info = ASSET_INFO[name]
	if not info then
		return nil, "unknown asset (regenerate the layout)"
	end
	local folder = resolve(ServerStorage, TEMPLATE_PATH)
	local template = folder and folder:FindFirstChild(name)
	if not template then
		return nil, `ServerStorage.{table.concat(TEMPLATE_PATH, ".")}.{name} not found (import exports/{name}.glb and move it there)`
	end
	if not (template:IsA("Model") or template:IsA("MeshPart")) then
		return nil, `is a {template.ClassName}, expected a Model or MeshPart`
	end
	local meshParts = template:IsA("MeshPart") and 1 or 0
	for _, item in template:GetDescendants() do
		if item:IsA("MeshPart") then
			meshParts += 1
		end
	end
	if meshParts == 0 then
		return nil, "has no MeshPart"
	end
	local low, high = localBounds(template)
	local expectedHeight = info.max.Z - info.min.Z -- Blender z (up) -> Roblox Y
	local unit = (high.Y - low.Y) / expectedHeight
	if unit < 0.01 or unit > 100 then
		return nil, `has an implausible size ({high.Y - low.Y} studs tall, expected {expectedHeight})`
	end
	local result = { template = template, info = info, unit = unit, meshParts = meshParts, warnings = {} }
	if math.abs(unit - 1) > 0.02 then
		table.insert(result.warnings, `imported at {string.format("%.3f", unit)} studs per unit; scale is corrected automatically`)
	end
	if meshParts ~= info.meshes then
		table.insert(result.warnings, `{meshParts} MeshParts (expected {info.meshes})`)
	end
	local parts = template:GetDescendants()
	table.insert(parts, template)
	for _, part in parts do
		if part:IsA("MeshPart") then
			local c = part.Color
			if math.min(c.R, c.G, c.B) < 0.98 then
				table.insert(result.warnings, `{part.Name}.Color is not white and tints the vertex colours`)
			end
			if part.TextureID ~= "" or part:FindFirstChildOfClass("SurfaceAppearance") then
				table.insert(result.warnings, `{part.Name} has a texture (none expected)`)
			end
		end
	end
	return result
end

local function loadTemplates()
	local needed = {}
	for _, item in LAYOUT do
		needed[item.asset] = true
	end
	local missing = 0
	for name in needed do
		local result, reason = inspectTemplate(name)
		templates[name] = result
		if result then
			print(`  template {name}: OK, {result.meshParts} MeshPart(s)`)
			for _, warning in result.warnings do
				warn(`  template {name}: {warning}`)
			end
		else
			missing += 1
			warn(`  template {name}: UNUSABLE - {reason}`)
		end
	end
	return missing
end

---------------------------------------------------------------- backup / restore
local function backupFolder(create)
	return create and ensureFolder(ServerStorage, BACKUP_PATH) or resolve(ServerStorage, BACKUP_PATH)
end

local function findSpawn()
	for _, descendant in target:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			return descendant
		end
	end
	return nil
end

local function restore()
	local root = installed()
	local folder = backupFolder(false)
	local restored = 0
	for _, original in folder and folder:GetChildren() or {} do
		original:SetAttribute("HubArtBackup", nil)
		original.Parent = target
		restored += 1
	end
	if folder and #folder:GetChildren() == 0 then
		folder:Destroy()
	end
	local spawn = findSpawn()
	if spawn and spawn:GetAttribute("HubArtOriginalCFrame") then
		spawn.CFrame = spawn:GetAttribute("HubArtOriginalCFrame")
		spawn:SetAttribute("HubArtOriginalCFrame", nil)
	end
	if root then
		root:Destroy()
	end
	print(`[HubArt] RESTORE: {restored} originals back in place; HubArt {root and "removed" or "was not installed"}.`)
end

---------------------------------------------------------------- placement
local function direction(faceDegrees)
	local a = math.rad(faceDegrees)
	return Vector3.new(math.cos(a), 0, -math.sin(a)) -- Blender angle -> Roblox XZ (north = -Z)
end

local function facing(position, dir)
	local cframe = CFrame.lookAt(position, position + dir)
	return FRONT_IS_POSITIVE_Z and cframe * CFrame.Angles(0, math.pi, 0) or cframe
end

local function groundOf(group)
	return BASE_Y + (GROUND[group] or PAVING[1].top)
end

-- World position of an item's asset origin (the Blender origin: ground centre of the asset).
local function itemOrigin(item)
	local dir = direction(item.face)
	local position = PLAZA_CENTRE + Vector3.new(item.x, groundOf(item.group) + item.y, item.z)
	if item.tag == "EmblemMount" then
		position += dir * EMBLEM_MOUNT.radial * item.scale + Vector3.new(0, EMBLEM_MOUNT.height * item.scale, 0)
	end
	return position, dir
end

local function makeCollider(parent, spec, frame, scale)
	local part = Instance.new("Part")
	part.Name = "Collision"
	part.Shape = Enum.PartType[spec[1]]
	part.Size = spec[3] * scale
	part.CFrame = frame * CFrame.new(spec[2] * scale)
	if spec[1] == "Cylinder" then
		part.CFrame = part.CFrame * CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis (X) pointing up
	end
	part.Transparency = 1
	part.Anchored = true
	part.CanTouch = false
	part.Parent = parent
	return part
end

local function addLight(parent, frame, spec, scale)
	local anchor = Instance.new("Part")
	anchor.Name = "LightPoint"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = frame * CFrame.new(spec.offset * scale)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	local light = Instance.new("PointLight")
	light.Color = spec.color
	light.Brightness = spec.brightness
	light.Range = spec.range * math.max(scale, 0.6)
	light.Shadows = false
	light.Parent = anchor
	anchor.Parent = parent
	return anchor
end

local function place(item, index, folder)
	local entry = templates[item.asset]
	local position, dir = itemOrigin(item)
	local frame = facing(position, dir)
	local scale = item.scale / entry.unit

	local copy = entry.template:Clone()
	local model = copy
	if copy:IsA("BasePart") then
		model = Instance.new("Model")
		model.Name = item.asset
		copy.Parent = model
		model.PrimaryPart = copy
	end
	model.Name = item.asset
	model:ScaleTo(model:GetScale() * scale)
	local parts = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
		end
	end
	if item.sx ~= 1 then
		if #parts == 1 then
			parts[1].Size = parts[1].Size * Vector3.new(item.sx, 1, 1)
		else
			warn(`[HubArt] {item.asset} #{index}: cannot stretch a multi-part template (sx = {item.sx} ignored)`)
		end
	end
	-- Put the pivot at the mesh centre, then move the model so its base lands on the asset origin:
	-- the Blender bounds say how far the mesh bottom sits above the origin.
	local low, high = localBounds(model)
	model.WorldPivot = model:GetPivot() * CFrame.new((low + high) / 2)
	local info = entry.info
	local centre = Vector3.new(0, info.min.Z + (info.max.Z - info.min.Z) / 2, 0) * item.scale
	model:PivotTo(frame * CFrame.new(centre))
	for _, part in parts do
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = item.asset ~= "HubSeal"
		if part.Name == "HubLantern_Glass" or part.Name == "HubBrazier_Embers" then
			part.Material = GLOW_MATERIAL
		end
	end
	for _, spec in COLLIDERS[item.asset] or {} do
		makeCollider(model, spec, frame, item.scale)
	end
	if ADD_LIGHTS and item.asset == "HubLantern" then
		addLight(model, frame, LANTERN_LIGHT, item.scale)
	elseif ADD_LIGHTS and item.asset == "HubBrazier" then
		local anchor = addLight(model, frame, BRAZIER_LIGHT, item.scale)
		if ADD_FIRE then
			local fire = Instance.new("Fire")
			fire.Size = 4 * item.scale
			fire.Heat = 6
			fire.Color = Color3.fromRGB(255, 150, 60)
			fire.SecondaryColor = Color3.fromRGB(150, 40, 20)
			fire.Parent = anchor
		end
	end
	model:SetAttribute("HubArtItem", index)
	model:SetAttribute("HubArtTag", item.tag)
	model.Parent = folder
	return model
end

local function buildPaving(root)
	local folder = Instance.new("Folder")
	folder.Name = "Paving"
	for _, spec in PAVING do
		local part = Instance.new("Part")
		part.Name = spec.name
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(spec.thickness, spec.radius * 2, spec.radius * 2)
		part.CFrame = CFrame.new(PLAZA_CENTRE + Vector3.new(0, BASE_Y + spec.top - spec.thickness / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		part.Color = spec.color
		part.Material = spec.material
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanTouch = false
		part.Parent = folder
	end
	folder.Parent = root
end

local function install()
	if installed() then
		error("[HubArt] already installed: use MODE = \"UPDATE\" or \"RESTORE\". Nothing was changed.")
	end
	local backup = backupFolder(true)
	local hidden = 0
	for _, child in target:GetChildren() do
		if table.find(HIDDEN, child.Name) then
			child:SetAttribute("HubArtBackup", true)
			child.Parent = backup
			hidden += 1
		end
	end
	local root = Instance.new("Model")
	root.Name = ROOT_NAME
	root:SetAttribute(TAG, VERSION)
	buildPaving(root)
	local folders = {}
	local created, skipped = 0, 0
	for index, item in LAYOUT do
		if templates[item.asset] then
			local folder = folders[item.group]
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = item.group
				folder.Parent = root
				folders[item.group] = folder
			end
			place(item, index, folder)
			created += 1
		else
			skipped += 1
		end
	end
	root.Parent = target
	local spawn = findSpawn()
	if spawn and ALIGN_SPAWN then
		local sealTop = BASE_Y + (GROUND.Sanctuary or PAVING[1].top) + SEAL_BASE
		local wanted = sealTop + 0.05 - spawn.Size.Y / 2 -- top of the spawn pad 0.05 above the seal's flat centre
		if math.abs(spawn.Position.Y - wanted) > 0.01 then
			spawn:SetAttribute("HubArtOriginalCFrame", spawn.CFrame)
			spawn.CFrame = CFrame.new(spawn.Position.X, wanted, spawn.Position.Z) * spawn.CFrame.Rotation
			print(`[HubArt] SpawnLocation lowered to Y = {string.format("%.2f", wanted)} (X/Z unchanged; RESTORE puts it back).`)
		end
	end
	Selection:Set({ root })
	print(`[HubArt] INSTALL: {created} items placed, {skipped} skipped (missing templates), {hidden} blockout parts moved to the backup folder.`)
	print("[HubArt] HubArt is selected (press F to focus). Undo: Ctrl+Z, or MODE = \"RESTORE\".")
end

local function report()
	local missing = loadTemplates()
	local perAsset, triangles, instances = {}, 0, 0
	for _, item in LAYOUT do
		perAsset[item.asset] = (perAsset[item.asset] or 0) + 1
		local info = ASSET_INFO[item.asset]
		if info then
			triangles += info.triangles
			instances += info.meshes + 1 + #(COLLIDERS[item.asset] or {})
		end
	end
	local names = {}
	for name in perAsset do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		print(string.format("  %-20s x%-3d %s", name, perAsset[name], templates[name] and "" or "(MISSING)"))
	end
	print(`[HubArt] plan: {#LAYOUT} items, ~{triangles} triangles, ~{instances} instances, {#PAVING} paving parts; {missing} template(s) missing.`)
	print(`[HubArt] currently {installed() and "INSTALLED" or "not installed"}; blockout children to hide: {table.concat(HIDDEN, ", ")}.`)
	return missing
end

local function main()
	if MODE == "RESTORE" then
		restore()
		return
	end
	print(`[HubArt] {MODE}`)
	if MODE == "UPDATE" then
		restore()
	end
	local missing = report()
	if MODE == "REPORT" then
		print("[HubArt] REPORT only: nothing was changed.")
		return
	end
	if missing > 0 then
		warn(`[HubArt] {missing} template(s) missing: those items are skipped. Import them and run UPDATE to complete.`)
	end
	install()
end

local recording = MODE ~= "REPORT" and ChangeHistoryService:TryBeginRecording(`InstallHubArt {MODE}`)
local ok, message = pcall(main)
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
if not ok then
	error(message, 0)
end
