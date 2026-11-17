-- Earth kit (experimental, study V1): reusable solid-rock effects for any future Earth look, and the base of
-- Lava (same meshes, motions and pool; its own atlas, palette and glow). It is NOT a skill: it draws, and
-- never decides damage, hitbox, range, cooldown or rarity. Art: docs/art-production/earth/STUDY_V1.md;
-- assets: assets/Earth/publish (manifest.json); lab: docs/VFX_LAB.md.
--
--   Earth.play(params) -> (stop, seconds)   a demonstrator: preset A (projectile), B (elevation), C (eruption)
--   Earth.preset(name, overrides?)          a fresh merged copy of a preset (defaults + tune + overrides)
--   Earth.tune(name, changes) / Earth.reset(name?)   live tuning from the Command Bar (this client only)
--   Earth.forceTier(tier?)                  Lab: draw every next play as "Low" | "Medium" | "High"
--   Earth.setLod(on)                        Lab: false = every next play at the tier's full detail (compare)
--   Earth.missing()                         meshes not imported and texture keys not published
--   Earth.published()                       published texture ids (the lab preloads them)
--   Earth.duration(name)                    seconds a preset may take at its demo range
--   Earth.lastReport                        numbers of the last EARTH_STUDY_COST line
-- Components, for new looks: EarthRocks (meshes + pool), EarthMotion (rise, throw, fall, shake, ballistic,
-- sink), EarthPlay (cracks, dust, chips, fragments, ground colour), EarthDriver (one heartbeat, priority,
-- detail, outlines, update budget, BulkMoveTo, cost line).
--
-- params: parent (Instance), preset (name), overrides ({ ... } merged over the preset), tier, seed,
--   origin (caster root), direction (unit), hand (Vector3: where a thrown rock is held), aim (Vector3),
--   target (BasePart?), ignore ({ Instance }), own (boolean: the local player's play, drawn first),
--   lod (false = always the tier's full detail: comparison mode)
-- stop() removes everything now (interruption); the kit also removes everything by itself at the end.
local Quality = require(script.Parent.Quality)
local Library = require(script.Parent.Library)
local Presets = require(script.EarthPresets)
local Rocks = require(script.EarthRocks)
local Play = require(script.EarthPlay)
local Scenes = require(script.EarthScenes)
local Driver = require(script.EarthDriver)

local Earth = {}

Earth.order = Presets.order

local tuned: { [string]: { [string]: any } } = {}
local forcedTier: string? = nil
local lodOff = false

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = copy(item)
	end
	return out
end

-- Nested tables merged key by key; arrays (ranges, lists) replaced.
local function merge(target: { [string]: any }, changes: { [string]: any })
	for key, value in changes do
		if type(value) == "table" and type(target[key]) == "table" and value[1] == nil then
			merge(target[key], value)
		else
			target[key] = copy(value)
		end
	end
end

function Earth.preset(name: string, overrides: { [string]: any }?): { [string]: any }?
	local base = Presets[name]
	if type(base) ~= "table" or base.kind == nil then
		return nil
	end
	local preset = copy(base)
	if tuned[name] then
		merge(preset, tuned[name])
	end
	if type(overrides) == "table" then
		merge(preset, overrides)
	end
	return preset
end

function Earth.tune(name: string, changes: { [string]: any }): boolean
	if not Earth.preset(name) or type(changes) ~= "table" then
		return false
	end
	tuned[name] = tuned[name] or {}
	merge(tuned[name], changes)
	return true
end

function Earth.reset(name: string?)
	if name then
		tuned[name] = nil
	else
		table.clear(tuned)
	end
end

function Earth.forceTier(tier: string?)
	forcedTier = if tier and Presets.Common.quality[tier] then tier else nil
end

function Earth.setLod(on: boolean)
	lodOff = on == false
end

function Earth.missing(): { string }
	return Rocks.missing()
end

function Earth.published(): { string }
	local list = {}
	for _, key in Rocks.TEXTURES do
		local id, custom = Library.texture(key)
		if custom and id ~= "" then
			table.insert(list, id)
		end
	end
	return list
end

function Earth.duration(name: string): number
	local preset = Earth.preset(name)
	return if preset then Scenes.estimate(preset) else 0
end

function Earth.play(params: { [string]: any }): (() -> (), number)
	local preset = Earth.preset(params.preset or "B", params.overrides)
	if not preset or typeof(params.origin) ~= "Vector3" or typeof(params.direction) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		return function() end, 0
	end
	Rocks.ready() -- says once what is missing; the play still draws timing and scale
	local tierName = forcedTier or (if type(params.tier) == "string" and Presets.Common.quality[params.tier] then params.tier else Quality.tier())
	if lodOff then
		params.lod = false
	end
	local play = Play.new(params, preset, Presets.Common.quality[tierName])
	local hand = if typeof(params.hand) == "Vector3" then params.hand else params.origin
	-- where it is and how big it reads, so the first ranking (and the counts the scene reads) is right
	if preset.kind == "Projectile" then
		play.focus, play.scale = hand, preset.size
	elseif preset.kind == "Elevation" then
		play.focus, play.scale = params.aim, preset.rocks[1][2]
	else
		play.focus, play.scale = (params.origin + params.aim) / 2, preset.finale.height[2]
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

setmetatable(Earth, {
	__index = function(_, key)
		if key == "lastReport" then
			return Driver.lastReport
		end
		return nil
	end,
})

return Earth
