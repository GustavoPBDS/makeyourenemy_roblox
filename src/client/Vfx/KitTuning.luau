-- Presets with live tuning for an element kit (Vfx/Ice; meant for the next kits too). A kit keeps its
-- numbers in a presets module ({ Common = {...}, A = { kind = ... }, ... }) and asks here for a fresh copy:
-- defaults <- Common <- tune(...) <- per-play overrides. Nothing is saved; the presets module never changes.
--   local tuning = KitTuning.new(Presets, "VFX_ICE_TUNE_REJECTED", "IceKit")
--   tuning.preset(name, overrides?) -> copy | nil      tuning.tune(name, changes) -> boolean
--   tuning.reset(name?)                                tuning.forceTier(tier?) -> boolean ; tuning.tier()
-- Nested tables merge key by key; arrays ({ min, max }) are replaced whole.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Log"))

local KitTuning = {}

local TIERS = { Low = true, Medium = true, High = true }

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

local function merge(target: { [string]: any }, changes: { [string]: any })
	for key, value in changes do
		if type(value) == "table" and type(target[key]) == "table" and value[1] == nil then
			merge(target[key], value)
		else
			target[key] = copy(value)
		end
	end
end

KitTuning.copy = copy
KitTuning.merge = merge

function KitTuning.new(presets: { [string]: any }, rejectCode: string, module: string)
	local tuned: { [string]: { [string]: any } } = {}
	local forced: string? = nil
	local self = {}

	local function valid(name: any): boolean
		return type(name) == "string" and type(presets[name]) == "table" and presets[name].kind ~= nil
	end

	function self.preset(name: string, overrides: { [string]: any }?): { [string]: any }?
		if not valid(name) then
			return nil
		end
		local preset = copy(presets[name])
		for key, value in presets.Common or {} do
			if preset[key] == nil then
				preset[key] = copy(value)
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

	function self.tune(name: string, changes: { [string]: any }): boolean
		if not valid(name) or type(changes) ~= "table" then
			Log.debug(rejectCode, module, { preset = tostring(name) })
			return false
		end
		tuned[name] = tuned[name] or {}
		merge(tuned[name], changes)
		return true
	end

	function self.reset(name: string?)
		if name then
			tuned[name] = nil
		else
			table.clear(tuned)
		end
	end

	function self.forceTier(tier: string?): boolean
		if tier ~= nil and not TIERS[tier] then
			Log.debug(rejectCode, module, { tier = tostring(tier) })
			return false
		end
		forced = tier
		return true
	end

	-- The tier a play asked for, else the forced one (lab), else nil (the caller uses Vfx/Quality).
	function self.tier(asked: string?): string?
		if type(asked) == "string" and TIERS[asked] then
			return asked
		end
		return forced
	end

	return self
end

return KitTuning
