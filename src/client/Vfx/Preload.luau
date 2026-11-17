-- Preload: fetches VFX assets before they are drawn, with a limited number of attempts.
-- A published id can fail for a while right after the upload (Studio 2026-11-17: "No asset content
-- representation found"); a failed layer then draws nothing. Each id is asked for once per session;
-- a failure is tried again GameConfig.Vfx.Preload.Attempts times in all, then reported once
-- (VFX_ASSET_PRELOAD_FAILED, with its Config/VfxAssets key). Never yields the caller.
-- Used by: SkillEffects (textures of each look's active version, at start), Vfx.preload (registry
-- `assets`), Impostor (sheets) and the VFX Lab. A new element only declares its ids there.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Log = require(Shared:WaitForChild("Log"))
local Rules = require(Config:WaitForChild("GameConfig")).Vfx.Preload
local VfxAssets = require(Config:WaitForChild("VfxAssets"))

local MODULE = "VfxPreload"

local Preload = {}
local state: { [string]: string } = {} -- id -> "pending" | "loaded" | "failed"

local function keyOf(id: string): string
	for _, group in VfxAssets do
		if type(group) == "table" then
			for key, value in group do
				if value == id then
					return key
				end
			end
		end
	end
	return "?"
end

local function attempt(list: { string }, label: string, try: number)
	local failed = {}
	local ok = pcall(function()
		ContentProvider:PreloadAsync(list, function(id: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
				table.insert(failed, id)
			end
		end)
	end)
	if not ok then
		failed = table.clone(list)
	end
	for _, id in list do
		if not table.find(failed, id) then
			state[id] = "loaded"
		end
	end
	if #failed == 0 then
		return
	end
	if try < Rules.Attempts then
		Log.debug("VFX_ASSET_PRELOAD_RETRY", MODULE, { label = label, attempt = try, assets = table.concat(failed, ", ") })
		task.delay(Rules.RetrySeconds * try, attempt, failed, label, try + 1)
		return
	end
	for _, id in failed do
		state[id] = "failed"
		Log.warn("VFX_ASSET_PRELOAD_FAILED", MODULE, { label = label, asset = id, key = keyOf(id), attempts = try })
	end
end

-- Content ids ("rbxassetid://..."); empty and already asked ids are skipped. Returns how many were queued.
function Preload.ids(ids: { any }, label: string?): number
	local list = {}
	for _, id in ids do
		if type(id) == "string" and id ~= "" and state[id] == nil then
			state[id] = "pending"
			table.insert(list, id)
		end
	end
	if #list > 0 then
		task.spawn(attempt, list, label or "?", 1)
	end
	return #list
end

-- Config/VfxAssets.Textures keys; unpublished keys are skipped (they draw nothing, by design).
function Preload.textures(keys: { any }?, label: string?): number
	local ids = {}
	for _, key in keys or {} do
		if type(key) == "string" then
			local id = VfxAssets.Textures[key]
			if type(id) == "string" and id ~= "" then
				table.insert(ids, id)
			end
		end
	end
	return Preload.ids(ids, label)
end

-- "pending" | "loaded" | "failed" | nil (never asked). For tools and tests.
function Preload.status(id: string): string?
	return state[id]
end

return Preload
