-- Projectile of the test skill Energy Blast: a neon ball flying in a straight line.
-- The server simulates the real hit; this only draws the flight and stops at the
-- first target it reaches.
-- ctx: origin, direction (unit, flat), speed (studs/s), range (studs), radius (studs),
--      targets ({ BasePart }, optional: defaults to every boss root)
local RunService = game:GetService("RunService")

local Helpers = require(script.Parent.Parent.Helpers)

local PROJECTILE_COLOR = Color3.fromRGB(110, 220, 255)

return {
	id = "Projectile",
	name = "Energy Blast projectile",
	version = "v1",
	ability = "EnergyBlast",
	components = { "Ball" },
	phases = { { name = "Cast", at = 0 }, { name = "Travel", at = 0.05 } },
	duration = 60 / 80, -- Config/Abilities EnergyBlast range / speed; play returns the real value
	supportsTimeScale = true,
	play = function(ctx)
		local origin, direction = ctx.origin, ctx.direction
		local speed, range, radius = (ctx.speed or 80) * ctx.timeScale, ctx.range or 60, ctx.radius or 3
		if not origin or not direction or not Helpers.wants(ctx, "Ball") then
			return nil, 0
		end
		local ball = Instance.new("Part")
		ball.Name = "Projectile"
		ball.Shape = Enum.PartType.Ball
		ball.Material = Enum.Material.Neon
		ball.Color = PROJECTILE_COLOR
		ball.Size = Vector3.one * radius
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanQuery = false
		ball.CanTouch = false
		ball.CastShadow = false
		ball.Position = origin
		ball.Parent = ctx.parent

		local travelled = 0
		local connection: RBXScriptConnection
		local stop = Helpers.stopper({ ball }, {})
		connection = RunService.Heartbeat:Connect(function(dt)
			travelled += speed * dt
			ball.Position = origin + direction * math.min(travelled, range)
			local done = travelled >= range
			if not done then
				for _, part in Helpers.getTargetParts(ctx) do
					if (part.Position - ball.Position).Magnitude <= radius + 1 then
						done = true
						break
					end
				end
			end
			if done then
				connection:Disconnect()
				stop()
			end
		end)
		return function()
			connection:Disconnect()
			stop()
		end, range / speed
	end,
}
