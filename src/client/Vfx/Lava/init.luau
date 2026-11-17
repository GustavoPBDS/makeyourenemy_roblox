-- Lava kit (experimental, study V1): magma and incandescent ground as a visual branch of Earth (Lava is not
-- an element). It reuses the Earth kit whole: the 7 rock meshes, the motions, the play, the shared rock pool
-- and the one driver (priority, detail, update budget, BulkMoveTo, cost line EARTH_STUDY_COST); it adds its
-- own atlas (LavaRock: crust with see-through fissures over a hot Color that cools), pools, cracks,
-- splashes, steam and lights (LavaFx). It draws; it never decides damage, hitbox, range or cooldown.
-- Art: docs/art-production/lava/STUDY_V1.md; assets: assets/Lava/publish (manifest.json); lab: Effects/LavaStudy.
--
--   Lava.play(params) -> (stop, seconds)   preset A (magma projectile), B (lava flow), C (eruption);
--                                         params as Earth.play (parent, preset, overrides, tier, seed, origin,
--                                         direction, hand, aim, target, ignore, own, lod)
--   Lava.preset(name, overrides?) / Lava.tune(name, changes) / Lava.reset(name?) / Lava.forceTier(tier?)
--   Lava.setLod(on)                       Lab: false = every next play at the tier's full detail
--   Lava.missing() / Lava.published()     what is not there yet / published ids (the lab preloads them)
--   Lava.duration(name)                   seconds a preset may take at its demo range
--   Lava.lastReport                       the shared driver's last cost report
-- Live: Lava.tune("A", { size = 2.4 }); Lava.tune("A", { look = { rockMaterial = Enum.Material.Neon } }).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local KitTuning = require(script.Parent.KitTuning)
local Quality = require(script.Parent.Quality)
local Library = require(script.Parent.Library)
local EarthPresets = require(script.Parent.Earth.EarthPresets)
local Rocks = require(script.Parent.Earth.EarthRocks)
local Play = require(script.Parent.Earth.EarthPlay)
local Driver = require(script.Parent.Earth.EarthDriver)
local Presets = require(script.LavaPresets)
local Fx = require(script.LavaFx)
local Scenes = require(script.LavaScenes)

local MODULE = "LavaKit"

local Lava = {}

Lava.order = Presets.order

local tuning = KitTuning.new(Presets, "VFX_LAVA_TUNE_REJECTED", MODULE)
local lodOff = false
local warned = false

Lava.preset = tuning.preset
Lava.tune = tuning.tune
Lava.reset = tuning.reset
Lava.forceTier = tuning.forceTier

function Lava.setLod(on: boolean)
	lodOff = on == false
end

function Lava.missing(): { string }
	return Fx.missing(Rocks.missing(), Rocks.NAMES)
end

function Lava.published(): { string }
	local list = {}
	for _, key in Fx.TEXTURES do
		local id, custom = Library.texture(key)
		if custom and id ~= "" then
			table.insert(list, id)
		end
	end
	return list
end

function Lava.duration(name: string): number
	local preset = Lava.preset(name)
	return if preset then Scenes.estimate(preset) else 0
end

local function ready()
	local missing = Lava.missing()
	if #missing > 0 and not warned then
		warned = true
		Log.warn("VFX_LAVA_NOT_READY", MODULE, {
			missing = table.concat(missing, ", "),
			drawn = "plain silhouettes for missing meshes, no layer for missing textures: not ready for an art review",
		})
	end
end

function Lava.play(params: { [string]: any }): (() -> (), number)
	local preset = Lava.preset(params.preset or "A", params.overrides)
	if not preset or typeof(params.origin) ~= "Vector3" or typeof(params.direction) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		return function() end, 0
	end
	ready()
	local tierName = tuning.tier(params.tier) or Quality.tier()
	local tier = EarthPresets.Common.quality[tierName] or EarthPresets.Common.quality.Medium
	if lodOff then
		params.lod = false
	end
	local look = Fx.look()
	if type(preset.look) == "table" then
		for key, value in preset.look do
			look[key] = value
		end
	end
	local play = Play.new(params, preset, tier, look)
	local hand = if typeof(params.hand) == "Vector3" then params.hand else params.origin
	-- where it is and how big it reads, for the first ranking (the scenes refine it)
	if preset.kind == "Projectile" then
		play.focus, play.scale = hand, preset.size
	elseif preset.kind == "Flow" then
		play.focus, play.scale = (params.origin + params.aim) / 2, preset.width
	else
		play.focus, play.scale = params.aim, preset.vent.rocks[1][2]
	end
	Driver.add(play)
	local seconds = Scenes[preset.kind](play, {
		origin = params.origin,
		direction = params.direction,
		hand = hand,
		aim = params.aim,
		target = params.target,
	})
	local stopped = false
	return function()
		if not stopped then
			stopped = true
			Driver.remove(play)
		end
	end, seconds
end

setmetatable(Lava, {
	__index = function(_, key)
		if key == "lastReport" then
			return Driver.lastReport
		end
		return nil
	end,
})

return Lava
