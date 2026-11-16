-- How much of an effect this device should draw. Looks ask here instead of
-- reading settings themselves:
--   Quality.scale()            share of particles to emit (GameConfig.Vfx.Quality)
--   Quality.atLeast("Medium")  whether an optional layer (lights, smoke, meshes) is drawn
--   Quality.visible(position)  false for something too far from the camera to matter
--   Quality.level()            the player's graphics setting read by tier() (0 = Automatic)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("GameConfig")).Vfx

local ORDER = { Low = 1, Medium = 2, High = 3 }

local Quality = {}

-- The player's graphics setting, 1..10; 0 = Automatic (or unreadable).
local function savedLevel(): number
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	return if ok and type(level) == "number" then level else 0
end

Quality.level = savedLevel

function Quality.tier(): string
	local level = savedLevel()
	if level == 0 then
		return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "Medium" else "High"
	elseif level <= Rules.LowUpTo then
		return "Low"
	elseif level <= Rules.MediumUpTo then
		return "Medium"
	end
	return "High"
end

function Quality.scale(): number
	return Rules.Quality[Quality.tier()]
end

function Quality.atLeast(tier: string): boolean
	return ORDER[Quality.tier()] >= ORDER[tier]
end

function Quality.visible(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera == nil or (camera.CFrame.Position - position).Magnitude <= Rules.MaxDistance
end

return Quality
