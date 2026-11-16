-- Draws a projectile the server is simulating: a holder part that follows the
-- same straight path (origin + direction * speed * time) with whatever the look
-- hangs on it. It decides nothing: it ends when the server says where the
-- projectile stopped, or by itself shortly after the end of its range.
--
--   local visual = ProjectileVisual.launch({
--       origin, direction, speed, range,       -- the server's path
--       from = handPosition,                    -- optional: where it visibly starts; it joins the path within `blend` seconds
--       build = function(holder, scope) ... return step end,   -- the look; `step(dt, holder)` is optional
--   })
--   visual:finish(position)     -- stop (at `position`, if given) and fade out. Idempotent.
--   visual:destroy()            -- remove at once, no fade (VFX Lab stop). Idempotent.
--
-- The holder's CFrame looks along the direction, so "behind the projectile" is
-- its local +Z (EmissionDirection = Back).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("GameConfig")).Vfx
local Particles = require(script.Parent.Particles)
local Scope = require(script.Parent.Scope)

local BLEND_TIME = 0.12

local ProjectileVisual = {}
ProjectileVisual.__index = ProjectileVisual

function ProjectileVisual.launch(options)
	local origin: Vector3, direction: Vector3 = options.origin, options.direction
	local offset = if options.from then options.from - origin else Vector3.zero
	local scope = Scope.new()
	local holder = scope:add(Particles.holder(CFrame.lookAt(origin + offset, origin + offset + direction), "Projectile"))
	local self = setmetatable({ _scope = scope, _holder = holder, _finished = false }, ProjectileVisual)

	local step = options.build(holder, scope)
	local elapsed = 0
	local lifetime = options.range / options.speed + Rules.ImpactGrace
	scope:add(RunService.RenderStepped:Connect(function(dt: number)
		elapsed += dt
		if elapsed >= lifetime then
			self:finish(nil)
			return
		end
		local blend = math.clamp(elapsed / (options.blend or BLEND_TIME), 0, 1)
		local position = origin + direction * math.min(elapsed * options.speed, options.range) + offset * (1 - blend * blend * (3 - 2 * blend))
		holder.CFrame = CFrame.lookAt(position, position + direction)
		if step then
			step(dt, holder)
		end
	end))
	return self
end

function ProjectileVisual:finish(position: Vector3?)
	if self._finished then
		return
	end
	self._finished = true
	if position then
		self._holder.CFrame = self._holder.CFrame.Rotation + position
	end
	self._scope:fade()
end

function ProjectileVisual:destroy()
	self._finished = true
	self._scope:destroy()
end

return ProjectileVisual
