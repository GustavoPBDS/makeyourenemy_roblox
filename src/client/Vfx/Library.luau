-- Where looks get their assets. Everything is optional: an asset that was not
-- published or imported yet has a fallback or is simply absent, so an effect
-- never fails for lack of art.
--   Library.texture(name)      -> id, isCustom      (Config/VfxAssets.Textures)
--   Library.missing(names)     -> { name }          the unpublished ones (no fallback)
--   Library.mesh(look, name)   -> clone or nil      (ReplicatedStorage.Assets.Vfx.<look>.<name>)
--   Library.animation(name)    -> id or nil         (Config/VfxAssets.Animations)
--   Library.sound(group, name) -> cue or nil        (Config/VfxAssets.Sounds)
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Rules = require(Config:WaitForChild("GameConfig")).Vfx
local VfxAssets = require(Config:WaitForChild("VfxAssets"))
local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))

-- Particles that ship with every Roblox client. "" = no stand-in: the layer is skipped.
local BUILT_IN = {
	FlameSheet = "rbxasset://textures/particles/fire_main.dds",
	Ember = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Glow = "rbxasset://textures/particles/sparkles_main.dds",
}

local Library = {}
local previewIds: { [string]: string } = {}
local reported: { [string]: boolean } = {}

local function find(path: { string }): Instance?
	local node: Instance? = ReplicatedStorage
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- (texture id, true) for a published texture; (built-in stand-in or "", false) otherwise.
function Library.texture(name: string): (string, boolean)
	local id = VfxAssets.Textures[name]
	if type(id) == "string" and id ~= "" then
		return id, true
	end
	-- Said once per texture (DEBUG log): a recording made while this appears in the
	-- Output shows stand-ins, not the art. Full report: tools/vfx/ReportVfxAssets.lua.
	if not reported[name] then
		reported[name] = true
		Log.debug("VFX_TEXTURE_FALLBACK", "VfxLibrary", { texture = name, drawn = if BUILT_IN[name] then "built-in" else "nothing" })
	end
	return BUILT_IN[name] or "", false
end

-- Keys of `names` with no published id in Config/VfxAssets.Textures (no fallback, no
-- log): for looks that refuse stand-ins (Fireball V2) and must say they are not ready.
function Library.missing(names: { string }): { string }
	local list = {}
	for _, name in names do
		local id = VfxAssets.Textures[name]
		if type(id) ~= "string" or id == "" then
			table.insert(list, name)
		end
	end
	return list
end

-- A copy of an imported mesh, ready to be used as a visual (never collides, never queried).
function Library.mesh(look: string, name: string): BasePart?
	local folder = find(Rules.MeshesPath)
	local source = folder and folder:FindFirstChild(look)
	local mesh = source and source:FindFirstChild(name)
	if not mesh or not mesh:IsA("BasePart") then
		return nil
	end
	local copy = mesh:Clone()
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.CastShadow = false
	return copy
end

-- Published id; or, in Studio only, a temporary id for the KeyframeSequence in
-- ReplicatedStorage.Assets.Animations.<name>, so an animation can be seen in a
-- play test before it is published. A live server needs the published id.
function Library.animation(name: string): string?
	local id = VfxAssets.Animations[name]
	if type(id) == "string" and id ~= "" then
		return id
	end
	if previewIds[name] then
		return previewIds[name]
	end
	if RunService:IsStudio() then
		local folder = find(Rules.AnimationSourcesPath)
		local sequence = folder and folder:FindFirstChild(name)
		if sequence and sequence:IsA("KeyframeSequence") then
			local ok, temporary = pcall(function()
				return KeyframeSequenceProvider:RegisterKeyframeSequence(sequence)
			end)
			if ok and type(temporary) == "string" then
				previewIds[name] = temporary
				return temporary
			end
		end
	end
	return nil
end

-- The cue table, or nil while it has no sound id.
function Library.sound(group: string, name: string): any?
	local cue = VfxAssets.Sounds[group] and VfxAssets.Sounds[group][name]
	return if cue and type(cue.id) == "string" and cue.id ~= "" then cue else nil
end

return Library
