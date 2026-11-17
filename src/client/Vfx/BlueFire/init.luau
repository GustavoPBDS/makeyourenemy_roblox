-- Blue Fire kit (experimental, Blue Fire study V1): a visual variation of Fire, hotter and harder - a small
-- squeezed mass drawn on 1s (Vfx/Impostor), white-blue core, pale cyan and azure, deep blue edge; tongues
-- licking, thrown and rising; tight helix trails; directional bursts; fragments; a cooling dark rim with a
-- cyan outline - for any future Blue Fire look. It draws; it never decides damage, burn, range or cooldown.
-- Art and decisions: docs/art-production/bluefire/STUDY_V1.md; assets: assets/BlueFire/publish (manifest);
-- lab: Effects/BlueFireStudy. Fireball V2 and Burn are not used nor changed.
--
--   BlueFire.play(params) -> (stop, seconds)  params: parent, preset ("A" | "B" | "C"), origin, aim (Vector3),
--                                             target (BasePart?), ignore ({ Instance }), overrides, tier, seed
--   BlueFire.preset(name, overrides?) / BlueFire.tune(name, changes) / BlueFire.reset(name?) /
--   BlueFire.forceTier(tier?)                 live tuning from the Command Bar (this client; nothing saved)
--   BlueFire.missing() / BlueFire.published() unpublished keys (own and reused) / published ids (preloaded)
--   BlueFire.duration(name)                   seconds of a play with the preset's demo distance
-- Detail: the tier (or the forced one) sets particles, trails, the secondary layers (inner stream, side
-- masses) and the light; a play far from the camera, or started while `lod.plays` Blue Fire plays already
-- run, draws as Low (no PointLight).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local KitTuning = require(script.Parent.KitTuning)
local Library = require(script.Parent.Library)
local Quality = require(script.Parent.Quality)
local Scope = require(script.Parent.Scope)
local Presets = require(script.BlueFirePresets)
local Fx = require(script.BlueFireFx)
local Scenes = require(script.BlueFireScenes)

local MODULE = "BlueFireKit"

local BlueFire = {}

BlueFire.order = Presets.order
BlueFire.TEXTURES = Fx.TEXTURES
BlueFire.SHARED = Fx.SHARED

local tuning = KitTuning.new(Presets, "VFX_BLUEFIRE_TUNE_REJECTED", MODULE)
BlueFire.preset = tuning.preset
BlueFire.tune = tuning.tune
BlueFire.reset = tuning.reset
BlueFire.forceTier = tuning.forceTier

local playing = 0

local function all(): { string }
	local keys = table.clone(Fx.TEXTURES)
	for _, key in Fx.SHARED do
		table.insert(keys, key)
	end
	return keys
end

function BlueFire.missing(): { string }
	return Library.missing(all())
end

function BlueFire.published(): { string }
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
	if far or playing >= preset.lod.plays then
		name = "Low"
	end
	return preset.quality[name], name
end

function BlueFire.play(params: { [string]: any }): (() -> (), number)
	local preset = BlueFire.preset(params.preset, params.overrides)
	if not preset or typeof(params.parent) ~= "Instance" or typeof(params.origin) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		Log.debug("VFX_BLUEFIRE_REJECTED", MODULE, { preset = tostring(params.preset) })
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

function BlueFire.duration(name: string): number
	local preset = BlueFire.preset(name)
	return if preset then Scenes.estimate(preset) else 0
end

-- For tools and tests: Blue Fire plays running, driver jobs, PointLights alive.
function BlueFire.stats(): { [string]: number }
	return { playing = playing, jobs = Scenes.driver.count(), lights = Fx.lights() }
end

return BlueFire
