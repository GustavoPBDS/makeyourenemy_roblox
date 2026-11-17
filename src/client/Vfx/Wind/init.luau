-- Wind kit (experimental, Wind library V1): blades, currents and vortices drawn as line and empty space - thin
-- bright edges, pale torn bodies, sharp tips, pressure arcs that open and never close, concentration lines,
-- thin dust and debris dragged along - for any future Wind look. It draws; it never decides damage, knockback,
-- range or cooldown. Art and decisions: docs/art-production/wind/STUDY_V1.md; assets: assets/Wind/v1/publish
-- (manifest); lab: Effects/WindStudy.
--
--   Wind.play(params) -> (stop, seconds)  params: parent, preset ("A" | "B" | "C"), origin, aim (Vector3),
--                                         target (BasePart?), ignore ({ Instance }), overrides, tier, seed
--   Wind.preset(name, overrides?) / Wind.tune(name, changes) / Wind.reset(name?) / Wind.forceTier(tier?)
--                                         live tuning from the Command Bar (this client; nothing saved)
--   Wind.missing() / Wind.published()     unpublished keys (own and reused) / published ids (preloaded)
--   Wind.duration(name)                   seconds of a play with the preset's demo distance
-- Detail: the tier (or the forced one) sets ribbon segments, how many ribbons, particles, echoes and trails;
-- a play far from the camera, or started while too many wind Beams are alive, draws as Low.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local KitTuning = require(script.Parent.KitTuning)
local Library = require(script.Parent.Library)
local Quality = require(script.Parent.Quality)
local Scope = require(script.Parent.Scope)
local Presets = require(script.WindPresets)
local Ribbon = require(script.WindRibbon)
local Fx = require(script.WindFx)
local Scenes = require(script.WindScenes)

local MODULE = "WindKit"

local Wind = {}

Wind.order = Presets.order
Wind.TEXTURES = Fx.TEXTURES
Wind.SHARED = Fx.SHARED

local tuning = KitTuning.new(Presets, "VFX_WIND_TUNE_REJECTED", MODULE)
Wind.preset = tuning.preset
Wind.tune = tuning.tune
Wind.reset = tuning.reset
Wind.forceTier = tuning.forceTier

local playing = 0

local function all(): { string }
	local keys = table.clone(Fx.TEXTURES)
	for _, key in Fx.SHARED do
		table.insert(keys, key)
	end
	return keys
end

function Wind.missing(): { string }
	return Library.missing(all())
end

function Wind.published(): { string }
	local list = {}
	for _, key in all() do
		local id = Fx.id(key)
		if id ~= "" then
			table.insert(list, id)
		end
	end
	return list
end

local function detail(preset: any, asked: string?, position: Vector3): ({ [string]: any }, string)
	local name = tuning.tier(asked) or Quality.tier()
	local camera = workspace.CurrentCamera
	local far = camera ~= nil and (camera.CFrame.Position - position).Magnitude > preset.lod.far
	if far or Ribbon.alive() > preset.lod.budget then
		name = "Low"
	end
	return preset.quality[name], name
end

function Wind.play(params: { [string]: any }): (() -> (), number)
	local preset = Wind.preset(params.preset, params.overrides)
	if not preset or typeof(params.parent) ~= "Instance" or typeof(params.origin) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		Log.debug("VFX_WIND_REJECTED", MODULE, { preset = tostring(params.preset) })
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
			Ribbon.drain() -- the reserve lives only while something plays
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

function Wind.duration(name: string): number
	local preset = Wind.preset(name)
	return if preset then Scenes.estimate(preset) else 0
end

-- For tools and tests: wind Beams alive now, Beams + Attachments idle in the reserve, plays running, driver jobs.
function Wind.stats(): { [string]: number }
	return { alive = Ribbon.alive(), reserved = Ribbon.reserved(), playing = playing, jobs = Scenes.driver.count() }
end

return Wind
