-- Adapter: plays the official Fireball look (Vfx/Looks/Fireball, any version) through
-- the registry, so the VFX Lab can reproduce, measure and compare it. It draws
-- nothing itself: it replays, on the client, the announcements the server makes
-- for a real cast (server/Skills/ExplosiveProjectile) and hands them to the same
-- SkillEffects handlers the game uses, with the version to show:
--   SkillCast -> (castTime) SkillProjectile -> (flight) SkillImpact -> BossStatus "Burn" on a hit
-- Cast ids are negative (the server's are positive), so lab casts never touch real ones.
-- Gameplay numbers are read from Config/Abilities and never changed here.
--
-- One variant per version module (Fireball/v1, Fireball/v2, ...), labelled
-- [active] / [approved] / [experimental] from Config/VfxLooks. The burn uses the
-- Looks/Burn version with the same name when there is one (Burn/v2 for Fireball/v2),
-- otherwise the Burn version the game shows.
--
-- ctx: parent, origin (caster root), direction (unit), targets ({ BasePart }: the
--      first one is the enemy), anchor (point to hit; lets side-by-side copies keep
--      their offset), model (enemy model that gets the burn), caster (Player whose
--      hand charges; nil = no charge, the sphere starts at its origin), ignore
--      ({ Instance } left out of the surface raycast).
-- Not supported: timeScale (particle physics run at real speed); ctx.only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Abilities = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Abilities"))
local Particles = require(script.Parent.Parent.Particles)
local Scope = require(script.Parent.Parent.Scope)
local SkillEffects = require(script.Parent.Parent.SkillEffects)
local StatusVisual = require(script.Parent.Parent.StatusVisual)
local Looks = require(script.Parent.Parent.Looks:WaitForChild("Fireball"))

local ABILITY = "Fireball"
local DEFAULT_SETTLE = 3.2 -- seconds after the impact when a look declares no `settle`
local DEFAULT_STATUS_SETTLE = 1.2 -- seconds after the burn ends when its look declares no `settle`
local TARGET_MARGIN = 1 -- studs added to the hit radius (as the Energy Blast effect)

local def = Abilities[ABILITY]
local lastCastId = 0

local statusLooks = if def.status then require(script.Parent.Parent.Looks:WaitForChild(def.status.id)) else nil

local function settleOf(look: any, fallback: number): number
	return if look and type(look.settle) == "number" then look.settle else fallback
end

-- The status look version that goes with Fireball `version`: the same name when
-- it exists, else nil (= the version the game shows).
local function statusVersionFor(version: string): string?
	if type(statusLooks) == "table" and statusLooks.isVersionSet and table.find(statusLooks.versions, version) then
		return version
	end
	return nil
end

-- Seconds after which a cast of `version` has removed everything (longest path:
-- full range, then the burn).
local function durationOf(version: string): number
	local look = Looks.get(version)
	local afterImpact = settleOf(look, DEFAULT_SETTLE)
	if def.status and type(statusLooks) == "table" then
		local burnLook = if statusLooks.isVersionSet then statusLooks.get(statusVersionFor(version)) else statusLooks
		afterImpact = math.max(afterImpact, def.status.duration + settleOf(burnLook, DEFAULT_STATUS_SETTLE))
	end
	return def.castTime + def.range / def.speed + afterImpact
end

local variants = {}
for _, version in Looks.versions do
	variants[version] = { label = Looks.label(version), version = version, lookVersion = version }
end
local active, activeVersion = Looks.get()

return {
	id = ABILITY,
	name = "Fireball (skill look)",
	version = activeVersion or "v1",
	ability = ABILITY,
	element = def.element,
	components = { "Charge", "Projectile", "Impact", "Burn" }, -- informational: ctx.only is not supported
	phases = {
		{ name = "Cast", at = 0 },
		{ name = "Travel", at = def.castTime },
		{ name = "Impact (full range)", at = def.castTime + def.range / def.speed },
		{ name = "Dissipate", at = def.castTime + def.range / def.speed + 0.3 },
	},
	duration = if active then durationOf(activeVersion :: string) else nil,
	variants = variants,
	supportsTimeScale = false,
	play = function(ctx)
		local version = ctx.lookVersion or activeVersion
		local look = Looks.get(version)
		local direction: Vector3? = ctx.direction
		if not look or not ctx.origin or not direction then
			return nil, 0
		end
		lastCastId -= 1
		local castId = lastCastId
		local scope = Scope.new()
		local created: { Instance } = {}
		local caster = if typeof(ctx.caster) == "Instance" and ctx.caster:IsA("Player") then ctx.caster else nil
		local statusKey: string? = nil

		-- Every handler runs with its holders in the lab's folder; they are kept to be removed on stop.
		local function announce(handler, ...)
			for _, holder in Particles.within(ctx.parent, handler, ...) do
				table.insert(created, holder)
			end
		end

		local function stopAll()
			scope:destroy()
			SkillEffects.clear(castId)
			for _, holder in created do
				holder:Destroy()
			end
			table.clear(created)
			if statusKey and ctx.model then
				StatusVisual.clear(ctx.model, statusKey)
			end
		end

		local function impact(position: Vector3, normal: Vector3, outcome: string)
			announce(SkillEffects.SkillImpact, castId, ABILITY, position, normal, outcome, version)
			if outcome == "Hit" and def.status and typeof(ctx.model) == "Instance" then
				local statusVersion = statusVersionFor(version)
				statusKey = if statusVersion then `{def.status.id}@{statusVersion}` else def.status.id
				announce(SkillEffects.BossStatus, ctx.model, def.status.id, def.status.duration, statusVersion)
			end
		end

		local function launch()
			local origin = ctx.origin + direction * def.spawnOffset
			announce(SkillEffects.SkillProjectile, castId, ABILITY, origin, direction, version)
			local target: BasePart? = ctx.targets and ctx.targets[1]
			local aimOffset = if target and ctx.anchor then ctx.anchor - target.Position else Vector3.zero
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local ignored = { ctx.parent }
			for _, item in { ctx.model, caster and caster.Character or nil, table.unpack(ctx.ignore or {}) } do
				if typeof(item) == "Instance" then
					table.insert(ignored, item)
				end
			end
			params.FilterDescendantsInstances = ignored
			local travelled = 0
			local connection
			connection = scope:add(RunService.Heartbeat:Connect(function(dt: number)
				local from = origin + direction * travelled
				local step = math.min(def.speed * dt, def.range - travelled)
				travelled += step
				local reached = origin + direction * travelled
				-- Same order as the server: the enemy first, then a solid surface, then the end of the range.
				if target and target.Parent then
					local aim = target.Position + aimOffset
					local along = math.clamp((aim - from):Dot(direction), 0, step)
					local closest = from + direction * along
					if (aim - closest).Magnitude <= def.radius + TARGET_MARGIN then
						connection:Disconnect()
						impact(closest, -direction, "Hit")
						return
					end
				end
				local surface = workspace:Raycast(from, reached - from, params)
				if surface then
					connection:Disconnect()
					impact(surface.Position, surface.Normal, "Surface")
				elseif travelled >= def.range then
					connection:Disconnect()
					impact(reached, -direction, "Expired")
				end
			end))
		end

		if caster then
			announce(SkillEffects.SkillCast, castId, ABILITY, caster, direction, def.castTime, version)
		end
		scope:after(def.castTime, launch)
		local duration = durationOf(version)
		-- Hard guarantee: whatever is still there at the declared end is removed.
		scope:after(duration, function()
			for _, holder in created do
				holder:Destroy()
			end
			table.clear(created)
			scope:destroy()
		end)
		return stopAll, duration
	end,
}
