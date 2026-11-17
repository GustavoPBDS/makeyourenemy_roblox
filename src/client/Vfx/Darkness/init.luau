-- Darkness kit (experimental, Darkness library V1): shadow masses (torn lobes composited into one silhouette with
-- a thin violet rim), writhing tendrils, stains on the ground and flecks pulled inward, for any future Darkness
-- look. It draws; it never decides damage, pull, debuffs, range or cooldown (the absorption is only drawn).
-- Art and decisions: docs/art-production/darkness/STUDY_V1.md; assets: assets/Darkness/v1/publish (manifest);
-- lab: Effects/DarknessStudy.
--
--   Darkness.play(params) -> (stop, seconds)  params: parent, preset ("A" | "B" | "C"), origin, aim (Vector3),
--                                             target (BasePart?), ignore ({ Instance }), overrides, tier, seed
--   Darkness.preset(name, overrides?) / .tune(name, changes) / .reset(name?) / .forceTier(tier?)
--                                             live tuning from the Command Bar (this client; nothing saved)
--   Darkness.missing() / Darkness.published() unpublished keys (own and reused) / published ids (preloaded)
--   Darkness.duration(name)                   seconds of a play with the preset's demo distance
--   Darkness.stats()                          lobe labels and ribbon Beams alive, idle reserves, plays, jobs
-- Detail: the tier (or the forced one) sets lobes per mass, ribbon segments, tendrils, branches, particles, dark
-- lines and satellites; a play far from the camera, or started over the ribbon or label budget, draws as Low.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local KitTuning = require(script.Parent.KitTuning)
local Library = require(script.Parent.Library)
local Quality = require(script.Parent.Quality)
local Scope = require(script.Parent.Scope)
local Ribbon = require(script.Parent.Wind.WindRibbon)
local Presets = require(script.DarknessPresets)
local Mass = require(script.DarknessMass)
local Fx = require(script.DarknessFx)
local Scenes = require(script.DarknessScenes)

local MODULE = "DarknessKit"

local Darkness = {}

Darkness.order = Presets.order
Darkness.TEXTURES = Fx.TEXTURES
Darkness.SHARED = Fx.SHARED

local tuning = KitTuning.new(Presets, "VFX_DARKNESS_TUNE_REJECTED", MODULE)
Darkness.preset = tuning.preset
Darkness.tune = tuning.tune
Darkness.reset = tuning.reset
Darkness.forceTier = tuning.forceTier

local playing = 0

local function all(): { string }
	local keys = table.clone(Fx.TEXTURES)
	for _, key in Fx.SHARED do
		table.insert(keys, key)
	end
	return keys
end

function Darkness.missing(): { string }
	return Library.missing(all())
end

function Darkness.published(): { string }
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
	if far or Ribbon.alive() > preset.lod.beams or Mass.alive() > preset.lod.labels then
		name = "Low"
	end
	return preset.quality[name], name
end

function Darkness.play(params: { [string]: any }): (() -> (), number)
	local preset = Darkness.preset(params.preset, params.overrides)
	if not preset or typeof(params.parent) ~= "Instance" or typeof(params.origin) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		Log.debug("VFX_DARKNESS_REJECTED", MODULE, { preset = tostring(params.preset) })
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
			Mass.drain() -- the reserves live only while something plays
			Ribbon.drain()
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

function Darkness.duration(name: string): number
	local preset = Darkness.preset(name)
	return if preset then Scenes.estimate(preset) else 0
end

function Darkness.stats(): { [string]: number }
	return {
		labels = Mass.alive(),
		canvases = Mass.reserved(),
		beams = Ribbon.alive(),
		ribbons = Ribbon.reserved(),
		playing = playing,
		jobs = Scenes.driver.count(),
	}
end

return Darkness
