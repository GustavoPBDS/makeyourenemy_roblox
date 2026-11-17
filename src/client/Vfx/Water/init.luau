-- Water kit (experimental, Water library V1): reusable water currents, splashes and restoration for any
-- future Water look. It is NOT a skill: it draws, and never decides damage, healing, range, cooldown or
-- rarity. Art: docs/art-production/water/ITERATION_2.md; assets: V1_ASSET_CONTRACT.md; lab: docs/VFX_LAB.md.
--
--   Water.current(params) -> (stop, seconds)   an offensive current (presets A, B, C)
--   Water.heal(params)    -> (stop, seconds)   restoration around a character (presets H1, H2)
--   Water.preset(name, overrides?)             a fresh merged copy of a preset (defaults + tune + overrides)
--   Water.tune(name, changes) / Water.reset(name?)   live tuning from the Command Bar (this client only;
--                                              nothing is saved, the defaults in WaterPresets never change)
--   Water.missing(kind)                        unpublished Config/VfxAssets keys of "Stream" or "Heal"
--   Water.forceTier(tier?)                     Lab: draw every next play as "Low" | "Medium" | "High" (nil = the
--                                              player's graphics level, Vfx/Quality); this client only
--
-- params: parent (Instance), preset (name), overrides ({ ... } merged over the preset), tier
-- ("Low" | "Medium" | "High"; default Vfx/Quality), seed (number; default random), ignore ({ Instance });
--   current: origin, aim (Vector3), target (BasePart?)
--   heal:    root (BasePart) or position (Vector3)
-- stop() removes everything now (interruption); the kit also removes everything by itself at the end.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))
local Scope = require(script.Parent.Scope)
local Presets = require(script.WaterPresets)
local Common = require(script.WaterCommon)
local Current = require(script.WaterCurrent)
local Healing = require(script.WaterHealing)
local Splash = require(script.WaterSplash)

local MODULE = "WaterKit"

local Water = {}

Water.order = Presets.order

local tuned: { [string]: { [string]: any } } = {}
local forcedTier: string? = nil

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

-- Merges `changes` into `target` (nested tables merged key by key; arrays such as { min, max } replaced).
local function merge(target: { [string]: any }, changes: { [string]: any })
	for key, value in changes do
		if type(value) == "table" and type(target[key]) == "table" and value[1] == nil then
			merge(target[key], value)
		else
			target[key] = copy(value)
		end
	end
end

function Water.preset(name: string, overrides: { [string]: any }?): { [string]: any }?
	local base = Presets[name]
	if type(base) ~= "table" or base.kind == nil then
		return nil
	end
	local preset = copy(base)
	for key, value in Presets.Common do
		if preset[key] == nil and key ~= "quality" and key ~= "night" then
			preset[key] = value
		end
	end
	if tuned[name] then
		merge(preset, tuned[name])
	end
	if type(overrides) == "table" then
		merge(preset, overrides)
	end
	return preset
end

function Water.tune(name: string, changes: { [string]: any }): boolean
	if type(Presets[name]) ~= "table" or Presets[name].kind == nil or type(changes) ~= "table" then
		Log.debug("VFX_WATER_TUNE_REJECTED", MODULE, { preset = tostring(name) })
		return false
	end
	tuned[name] = tuned[name] or {}
	merge(tuned[name], changes)
	return true
end

function Water.reset(name: string?)
	if name then
		tuned[name] = nil
	else
		table.clear(tuned)
	end
end

function Water.forceTier(tier: string?): boolean
	if tier ~= nil and tier ~= "Low" and tier ~= "Medium" and tier ~= "High" then
		Log.debug("VFX_WATER_TUNE_REJECTED", MODULE, { tier = tostring(tier) })
		return false
	end
	forcedTier = tier
	return true
end

function Water.missing(kind: string): { string }
	return Common.missing(kind)
end

-- Published texture ids of "Stream" or "Heal" (the demonstrators declare them as registry `assets`).
function Water.published(kind: string): { string }
	return Common.published(kind)
end

local function start(params: { [string]: any }, kind: string, run: (any) -> number): (() -> (), number)
	local preset = Water.preset(params.preset, params.overrides)
	if not preset or preset.kind ~= kind or typeof(params.parent) ~= "Instance" then
		Log.debug("VFX_WATER_REJECTED", MODULE, { preset = tostring(params.preset), kind = kind })
		return function() end, 0
	end
	local scope = Scope.new()
	local seconds = run({
		parent = params.parent,
		scope = scope,
		preset = preset,
		tier = Common.tier({ tier = params.tier or forcedTier }),
		rng = if type(params.seed) == "number" then Random.new(params.seed) else Random.new(),
		origin = params.origin,
		aim = params.aim,
		target = params.target,
		root = params.root,
		position = params.position,
		ignore = params.ignore,
	})
	-- Hard guarantee: whatever is still there at the end is removed.
	scope:after(seconds, function()
		scope:destroy()
	end)
	return function()
		scope:destroy()
	end, seconds
end

function Water.current(params: { [string]: any }): (() -> (), number)
	if typeof(params.origin) ~= "Vector3" or typeof(params.aim) ~= "Vector3" then
		return function() end, 0
	end
	return start(params, "Stream", Current.play)
end

function Water.heal(params: { [string]: any }): (() -> (), number)
	if typeof(params.root) ~= "Instance" and typeof(params.position) ~= "Vector3" then
		return function() end, 0
	end
	return start(params, "Heal", Healing.play)
end

-- Seconds a call with this preset lasts (registry `duration`, before anything is played).
function Water.duration(name: string, distance: number?): number
	local preset = Water.preset(name)
	if not preset then
		return 0
	end
	if preset.kind == "Heal" then
		return Healing.estimate(preset)
	end
	local travel = (distance or preset.demoRange) / preset.speed
	return preset.formation + travel + math.max(preset.lag, Splash.estimate(preset)) + 0.3
end

return Water
