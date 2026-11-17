-- Water kit: what the current, the splash and the healing share.
--   Common.TEXTURES             Config/VfxAssets.Textures keys of the Water library V1, by layer
--   Common.ready(stage, keys)   true when every key is published; else logs VFX_WATER_NOT_READY once
--                               per stage and the layer is NOT drawn (no stand-in, as Fireball V2)
--   Common.ids(keys)            published ids, in order
--   Common.holder(parent, at, name)  invisible anchored part, never collides or is queried
--   Common.tier(params)         quality rules of the tier (WaterPresets.Common.quality)
--   Common.brightness()         Brightness for strips and particles (night lift)
--   Common.beam(a0, a1, props)  a Beam with the kit defaults (unlit, camera-facing)
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Library = require(script.Parent.Parent.Library)
local Quality = require(script.Parent.Parent.Quality)
local Presets = require(script.Parent.WaterPresets)

local MODULE = "WaterKit"

local Common = {}

Common.TEXTURES = {
	flow = { "WaterFlow1", "WaterFlow2", "WaterFlow3", "WaterFlow4" },
	film = { "WaterFilm" },
	curl = { "WaterCurl" },
	crest = { "WaterCrest" },
	sheets = { "WaterSheet1", "WaterSheet2", "WaterSheet3" },
	jets = { "WaterJets" },
	puddle = { "WaterPuddle" },
	drops = { "WaterDropMoving", "WaterDropRound", "WaterPiece" },
	foam = { "WaterFoam" },
	healFlow = { "HealFlow1", "HealFlow2", "HealFlow3", "HealFlow4" },
	healPuddle = { "HealPuddle" },
	glint = { "HealGlint" },
}

local warned: { [string]: boolean } = {}

function Common.ready(stage: string, keys: { string }): boolean
	local missing = Library.missing(keys)
	if #missing == 0 then
		return true
	end
	if not warned[stage] then
		warned[stage] = true
		Log.warn("VFX_WATER_NOT_READY", MODULE, { stage = stage, missing = table.concat(missing, ", "), drawn = "nothing (no stand-in): not ready for an art review" })
	end
	return false
end

-- Every key a preset kind draws by default.
local function keysOf(kind: string): { string }
	local keys = {}
	local layers = if kind == "Heal" then { "healFlow", "healPuddle", "glint" } else { "flow", "film", "curl", "crest", "sheets", "jets", "puddle", "drops", "foam" }
	for _, layer in layers do
		for _, key in Common.TEXTURES[layer] do
			table.insert(keys, key)
		end
	end
	if kind == "Heal" then
		table.insert(keys, "WaterDropRound") -- the rising beads (tinted)
	end
	return keys
end

-- Every unpublished key a preset kind draws by default (for tools and reports).
function Common.missing(kind: string): { string }
	return Library.missing(keysOf(kind))
end

-- The published ids a preset kind draws with (registry `assets`: the VFX Lab preloads them, as it does
-- for the Lightning study, so the first play is not judged on textures still loading).
function Common.published(kind: string): { string }
	local list = {}
	for _, key in keysOf(kind) do
		local id, custom = Library.texture(key)
		if custom and id ~= "" then
			table.insert(list, id)
		end
	end
	return list
end

function Common.ids(keys: { string }): { string }
	local list = {}
	for _, key in keys do
		table.insert(list, (Library.texture(key)))
	end
	return list
end

function Common.holder(parent: Instance, at: Vector3 | CFrame, name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = if typeof(at) == "CFrame" then at else CFrame.new(at)
	part.Parent = parent
	return part
end

function Common.tier(params: { [string]: any }): { [string]: any }
	local name = if type(params.tier) == "string" and Presets.Common.quality[params.tier] then params.tier else Quality.tier()
	return Presets.Common.quality[name]
end

function Common.brightness(): number
	local night = Presets.Common.night
	local hour = Lighting.ClockTime
	local isNight = if night.from > night.to then (hour >= night.from or hour < night.to) else (hour >= night.from and hour < night.to)
	return if isNight then night.brightness else 1
end

function Common.beam(a0: Attachment, a1: Attachment, props: { [string]: any }): Beam
	local beam = Instance.new("Beam")
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Brightness = Common.brightness()
	for property, value in props do
		(beam :: any)[property] = value
	end
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Parent = a0.Parent
	return beam
end

-- A deterministic number in [min, max] for item `index` of a cast (variety without global random state).
function Common.pick(rng: Random, range: { number }): number
	return range[1] + (range[2] - range[1]) * rng:NextNumber()
end

return Common
