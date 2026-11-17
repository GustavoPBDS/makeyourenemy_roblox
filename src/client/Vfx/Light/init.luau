-- Light kit (experimental, Light study V1): concentrated light drawn as exact geometry - points gathering
-- energy, four-point stars, thin tapered rays (converging, divergent, thrown back), a structured beam, open
-- refraction arcs and rings, sparkles, one residual light - for any future Light look. It draws; it never
-- decides damage, heal, range or cooldown. Art and decisions: docs/art-production/light/STUDY_V1.md; assets:
-- assets/Light/publish (manifest); lab: Effects/LightStudy.
--
--   Light.play(params) -> (stop, seconds)  params: parent, preset ("A" | "B" | "C"), origin, aim (Vector3),
--                                          target (BasePart?), ignore ({ Instance }), overrides, tier, seed
--   Light.preset(name, overrides?) / Light.tune(name, changes) / Light.reset(name?) / Light.forceTier(tier?)
--                                          live tuning from the Command Bar (this client; nothing saved)
--   Light.missing() / Light.published()    unpublished keys (own and reused) / published ids (preloaded)
--   Light.duration(name)                   seconds of a play with the preset's demo distance
-- Detail: the tier (or the forced one) sets ray segments, how many rays, particles, the secondary layers
-- (echoes, arcs, the second wave) and the light; a play far from the camera, or started while too many
-- ribbon Beams are alive (Light shares the Wind ribbon pool), draws as Low (no PointLight).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local KitTuning = require(script.Parent.KitTuning)
local Library = require(script.Parent.Library)
local Quality = require(script.Parent.Quality)
local Scope = require(script.Parent.Scope)
local Ribbon = require(script.Parent.Wind.WindRibbon)
local Presets = require(script.LightPresets)
local Fx = require(script.LightFx)
local Scenes = require(script.LightScenes)

local MODULE = "LightKit"

local Light = {}

Light.order = Presets.order
Light.TEXTURES = Fx.TEXTURES
Light.SHARED = Fx.SHARED

local tuning = KitTuning.new(Presets, "VFX_LIGHT_TUNE_REJECTED", MODULE)
Light.preset = tuning.preset
Light.tune = tuning.tune
Light.reset = tuning.reset
Light.forceTier = tuning.forceTier

local playing = 0

local function all(): { string }
	local keys = table.clone(Fx.TEXTURES)
	for _, key in Fx.SHARED do
		table.insert(keys, key)
	end
	return keys
end

function Light.missing(): { string }
	return Library.missing(all())
end

function Light.published(): { string }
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

function Light.play(params: { [string]: any }): (() -> (), number)
	local preset = Light.preset(params.preset, params.overrides)
	if not preset or typeof(params.parent) ~= "Instance" or typeof(params.origin) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		Log.debug("VFX_LIGHT_REJECTED", MODULE, { preset = tostring(params.preset) })
		return function() end, 0
	end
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
			Ribbon.drain() -- idle reserve Beams are dropped once nothing plays (Wind does the same)
		end
	end)
	local seconds = Scenes[preset.kind]({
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

function Light.duration(name: string): number
	local preset = Light.preset(name)
	return if preset then Scenes.estimate(preset) else 0
end

-- For tools and tests: ribbon Beams alive (all kits on the Wind pool), idle in the reserve, Light plays
-- running, driver jobs, PointLights alive.
function Light.stats(): { [string]: number }
	return { alive = Ribbon.alive(), reserved = Ribbon.reserved(), playing = playing, jobs = Scenes.driver.count(), lights = Fx.lights() }
end

return Light
