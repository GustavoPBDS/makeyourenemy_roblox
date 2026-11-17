-- Ice kit (experimental, Ice library V1): faceted crystals that grow in steps, stand still, crack and break,
-- with cold mist, shards, glints and frost, for any future Ice look (Ice is a visual branch of Water, not an
-- element). It draws; it never decides damage, freezing, range or cooldown. Art and decisions:
-- docs/art-production/ice/STUDY_V1.md; assets: assets/Ice/v1/publish (manifest); lab: Effects/IceStudy.
--
--   Ice.play(params) -> (stop, seconds)   params: parent, preset ("A" | "B" | "C"), origin, aim (Vector3),
--                                         target (BasePart?), ignore ({ Instance }), overrides, tier, seed
--   Ice.preset(name, overrides?) / Ice.tune(name, changes) / Ice.reset(name?) / Ice.forceTier(tier?)
--                                         live tuning from the Command Bar (this client; nothing saved)
--   Ice.missing() / Ice.published()       unpublished keys / published ids (registry `assets`, preloaded)
--   Ice.duration(name)                    seconds of a play with the preset's demo distance
-- Detail: the tier (or the forced one) sets how many crystals, cracks, flying plates, particles and glints;
-- a play far from the camera, or started while too many crystal plates are alive, draws as Low.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local KitTuning = require(script.Parent.KitTuning)
local Library = require(script.Parent.Library)
local Quality = require(script.Parent.Quality)
local Scope = require(script.Parent.Scope)
local Presets = require(script.IcePresets)
local Crystal = require(script.IceCrystal)
local Fx = require(script.IceFx)
local Scenes = require(script.IceScenes)

local MODULE = "IceKit"

local Ice = {}

Ice.order = Presets.order
Ice.TEXTURES = Fx.TEXTURES

local tuning = KitTuning.new(Presets, "VFX_ICE_TUNE_REJECTED", MODULE)
Ice.preset = tuning.preset
Ice.tune = tuning.tune
Ice.reset = tuning.reset
Ice.forceTier = tuning.forceTier

local playing = 0

function Ice.missing(): { string }
	return Library.missing(Fx.TEXTURES)
end

function Ice.published(): { string }
	local list = {}
	for _, key in Fx.TEXTURES do
		local id = Fx.id(key)
		if id ~= "" then
			table.insert(list, id)
		end
	end
	return list
end

-- Tier rules for a play at `position`: asked / forced / the player's, lowered to Low when far or over budget.
local function detail(preset: any, asked: string?, position: Vector3): ({ [string]: any }, string)
	local name = tuning.tier(asked) or Quality.tier()
	local camera = workspace.CurrentCamera
	local far = camera ~= nil and (camera.CFrame.Position - position).Magnitude > preset.lod.far
	if far or Crystal.alive() > preset.lod.budget then
		name = "Low"
	end
	return preset.quality[name], name
end

function Ice.play(params: { [string]: any }): (() -> (), number)
	local preset = Ice.preset(params.preset, params.overrides)
	if not preset or typeof(params.parent) ~= "Instance" or typeof(params.origin) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		Log.debug("VFX_ICE_REJECTED", MODULE, { preset = tostring(params.preset) })
		return function() end, 0
	end
	local scene = Scenes[preset.kind]
	local raycast = RaycastParams.new()
	raycast.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = { params.parent }
	for _, item in params.ignore or {} do
		if typeof(item) == "Instance" then
			table.insert(ignored, item)
		end
	end
	raycast.FilterDescendantsInstances = ignored
	local tier, tierName = detail(preset, params.tier, params.aim)
	local scope = Scope.new()
	playing += 1
	scope:add(function()
		playing -= 1
		if playing == 0 then
			Crystal.drain() -- the reserve lives only while something plays
		end
	end)
	local seconds = scene({
		parent = params.parent,
		scope = scope,
		preset = preset,
		tier = tier,
		tierName = tierName,
		rng = if type(params.seed) == "number" then Random.new(params.seed) else Random.new(),
		origin = params.origin,
		aim = params.aim,
		target = params.target,
		raycast = raycast,
	})
	scope:after(seconds, function()
		scope:destroy()
	end)
	return function()
		scope:destroy()
	end, seconds
end

function Ice.duration(name: string): number
	local preset = Ice.preset(name)
	return if preset then Scenes.estimate(preset) else 0
end

-- For tools and tests: crystal plates alive now, idle in the reserve, plays running.
function Ice.stats(): { [string]: number }
	return { alive = Crystal.alive(), reserved = Crystal.reserved(), playing = playing }
end

return Ice
