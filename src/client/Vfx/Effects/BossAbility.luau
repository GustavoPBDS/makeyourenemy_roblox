-- Boss ability telegraph: the danger area appears on the ground in the element
-- colour, gets stronger during the windup and flashes when the hit lands.
-- One variant per entry of Config/BossAbilities (abilityId, name, element).
-- ctx: abilityId, anchor (Vector3), direction (unit, flat), model (boss Model, optional:
--      cancels the warning if it dies; also carries the name popup), quiet (true: no popup),
--      ignore ({ Instance } the ground ray skips)
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local BossAbilities = require(Config:WaitForChild("BossAbilities"))
local Elements = require(Config:WaitForChild("Elements"))
local Helpers = require(script.Parent.Parent.Helpers)

local WARNING_COLOR = Color3.fromRGB(255, 60, 60)
local AREA_THICKNESS = 0.3
local AREA_START_TRANSPARENCY = 0.85
local AREA_END_TRANSPARENCY = 0.4
local AREA_FLASH_TIME = 0.25

local variants = {}
for abilityId, def in BossAbilities do
	variants[abilityId] = { abilityId = abilityId, label = def.name, element = def.element, ability = abilityId }
end

return {
	id = "BossAbility",
	name = "Boss ability telegraph",
	version = "v1",
	components = { "Area", "Popup", "Burst" },
	phases = { { name = "Windup", at = 0 }, { name = "Impact", at = 0.9 }, { name = "Dissipate", at = 0.9 + AREA_FLASH_TIME } },
	duration = 1.3 + AREA_FLASH_TIME + 0.1,
	variants = variants,
	supportsTimeScale = true,
	play = function(ctx)
		local def = BossAbilities[ctx.abilityId]
		if not def or not ctx.anchor or not ctx.direction then
			return nil, 0
		end
		local windup = def.windup / ctx.timeScale
		local flash = AREA_FLASH_TIME / ctx.timeScale
		local color = Elements[def.element] or WARNING_COLOR
		local ground = Helpers.findGround(ctx, ctx.anchor)
		local direction = ctx.direction
		local model = ctx.model
		local created, connections = {}, {}

		local area
		if Helpers.wants(ctx, "Area") then
			area = Instance.new("Part")
			area.Name = "Area"
			area.Material = Enum.Material.Neon
			area.Color = color
			area.Transparency = AREA_START_TRANSPARENCY
			area.Anchored = true
			area.CanCollide = false
			area.CanQuery = false
			area.CanTouch = false
			area.CastShadow = false
			if def.kind == "Line" then
				area.Size = Vector3.new(def.width, AREA_THICKNESS, def.length)
				area.CFrame = CFrame.lookAt(ground + direction * (def.length / 2), ground + direction * def.length)
			else
				area.Shape = Enum.PartType.Cylinder
				area.Size = Vector3.new(AREA_THICKNESS, def.radius * 2, def.radius * 2)
				area.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
			end
			area.Parent = ctx.parent
			table.insert(created, area)
			TweenService:Create(area, TweenInfo.new(windup, Enum.EasingStyle.Linear), { Transparency = AREA_END_TRANSPARENCY }):Play()
		end

		if not ctx.quiet and model and model.PrimaryPart and Helpers.wants(ctx, "Popup") then
			table.insert(created, Helpers.popup(ctx, model.PrimaryPart, def.name .. "!", color))
		end

		local stop = Helpers.stopper(created, connections)
		local cancelled = false
		local function cancel()
			cancelled = true
			stop()
		end
		if model then
			table.insert(connections, model.Destroying:Connect(cancel))
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				table.insert(connections, humanoid.Died:Connect(cancel))
			end
		end

		task.delay(windup, function()
			for _, connection in connections do
				connection:Disconnect()
			end
			if cancelled or not area or not area.Parent then
				return
			end
			area.Transparency = 0
			local goal: { [string]: any } = { Transparency = 1 }
			if def.burstHeight and def.kind ~= "Line" and Helpers.wants(ctx, "Burst") then
				-- Eruption/bolt: the disc shoots up into a pillar (cylinder height is its X size).
				goal.Size = Vector3.new(def.burstHeight, area.Size.Y, area.Size.Z)
				goal.CFrame = area.CFrame + Vector3.new(0, def.burstHeight / 2, 0)
			end
			TweenService:Create(area, TweenInfo.new(flash), goal):Play()
			task.delay(flash + 0.1, stop)
		end)
		return stop, windup + flash + 0.1
	end,
}
