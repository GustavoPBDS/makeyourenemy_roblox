-- ReportVfxAssets: do the VFX assets of Config/VfxAssets really load in this place?
-- Paste the whole file in the Studio Command Bar (Edit mode or during Play). Read-only:
-- it creates nothing and changes nothing. With rojo serve connected, so Config is current.
--
-- For every texture, animation and sound it prints one line:
--   LOADED     published and the engine fetched it
--   FAILED     an id is configured but did not load (wrong id, not owned by the game's creator, moderated)
--   EMPTY      no id: the game is drawing a built-in stand-in, or skipping the layer
-- and for the optional meshes and the animation preview, whether they are in ReplicatedStorage.Assets.
-- The last line is the verdict to paste into a review record (docs/ART_PIPELINE.md, section 12):
-- an effect is not reviewed as art while anything it uses is EMPTY or FAILED.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local VfxAssets = require(Config.VfxAssets:Clone()) -- a clone: never a stale cached copy
local Vfx = require(Config.GameConfig:Clone()).Vfx

local STAND_INS = { FlameSheet = true, Ember = true, Smoke = true, Glow = true } -- client/Vfx/Library BUILT_IN
local counts = { LOADED = 0, FAILED = 0, EMPTY = 0 }
local lines = {}

local function check(kind: string, name: string, id: string, class: string, property: string)
	local state, note = "EMPTY", ""
	if id ~= "" then
		local probe = Instance.new(class)
		probe[property] = id
		local status = Enum.AssetFetchStatus.Failure
		pcall(function()
			ContentProvider:PreloadAsync({ probe }, function(_, fetchStatus)
				status = fetchStatus
			end)
		end)
		probe:Destroy()
		state = if status == Enum.AssetFetchStatus.Success then "LOADED" else "FAILED"
		note = if state == "FAILED" then "(" .. status.Name .. ") " .. id else id
	elseif kind == "texture" then
		note = if STAND_INS[name] then "built-in Roblox particle in its place" else "layer skipped"
	elseif kind == "animation" then
		note = "plays only in Studio, from ReplicatedStorage.Assets.Animations"
	else
		note = "silent"
	end
	counts[state] += 1
	table.insert(lines, string.format("  %-7s %-10s %-22s %s", state, kind, name, note))
end

local function sorted(dictionary)
	local keys = {}
	for key in dictionary do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

for _, name in sorted(VfxAssets.Textures) do
	check("texture", name, VfxAssets.Textures[name], "Decal", "Texture")
end
for _, name in sorted(VfxAssets.Animations) do
	check("animation", name, VfxAssets.Animations[name], "Animation", "AnimationId")
end
for _, group in sorted(VfxAssets.Sounds) do
	for _, name in sorted(VfxAssets.Sounds[group]) do
		check("sound", group .. "." .. name, VfxAssets.Sounds[group][name].id, "Sound", "SoundId")
	end
end

local function find(path)
	local node = ReplicatedStorage
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return node
end
local meshes, previews = find(Vfx.MeshesPath), find(Vfx.AnimationSourcesPath)
table.insert(lines, "  -- optional, imported by hand (ReplicatedStorage.Assets)")
if meshes then
	for _, look in meshes:GetChildren() do
		local names = {}
		for _, mesh in look:GetChildren() do
			table.insert(names, mesh.Name)
		end
		table.insert(lines, string.format("  PRESENT meshes     %-22s %s", look.Name, table.concat(names, ", ")))
	end
else
	table.insert(lines, "  ABSENT  meshes     (none imported: mesh layers are skipped)")
end
for _, name in sorted(VfxAssets.Animations) do
	local preview = previews and previews:FindFirstChild(name)
	table.insert(lines, string.format("  %-7s preview    %-22s %s", if preview then "PRESENT" else "ABSENT", name, if preview then "KeyframeSequence for Studio preview" else ""))
end

print("VFX ASSET REPORT (" .. os.date("%Y-%m-%d %H:%M") .. ")")
for _, line in lines do
	print(line)
end
print(string.format("VERDICT: %d loaded, %d failed, %d empty. %s", counts.LOADED, counts.FAILED, counts.EMPTY, if counts.FAILED + counts.EMPTY == 0 then "Every configured asset is the published one." else "NOT VALID FOR AN ART REVIEW: stand-ins or missing layers are on screen."))
