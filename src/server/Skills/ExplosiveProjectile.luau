-- Behaviour "ExplosiveProjectile": a short cast, then a sphere that flies in a
-- straight line and bursts on the first enemy or solid surface it meets. The
-- burst hits the boss once if it is within the blast radius, and leaves the
-- `status` of the definition on it (server/StatusEffects).
-- Reads from the definition: castTime, spawnOffset, speed, range, radius,
-- blastRadius, damage, status (optional).
--
-- The server decides everything: when the sphere leaves the hand, its path,
-- where it bursts and who is hit. Clients only draw, from four notifications
-- tied together by a cast id (client/Vfx/SkillEffects):
--   SkillCast(castId, abilityId, caster, direction, castTime)
--   SkillCancel(castId)                              caster died before the throw
--   SkillProjectile(castId, abilityId, origin, direction)
--   SkillImpact(castId, abilityId, position, normal, outcome)
-- outcome: "Hit" (an enemy), "Surface", or "Expired" (out of range: no burst, no damage).
--
-- One use is one sphere and one burst: there is no path by which it hits twice.
-- Whoever dies during the cast throws nothing; whoever stops fighting the boss
-- while the sphere is in the air deals nothing (CombatService.isFighting).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CombatService = require(script.Parent.Parent.CombatService)
local StatusEffects = require(script.Parent.Parent.StatusEffects)

local lastCastId = 0

-- Solid world geometry only: characters and everything created at run time
-- (bosses, effects) are left out. The boss is found by distance, as in every skill.
local function surfaceParams(): RaycastParams
	local ignored: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local runtime = workspace:FindFirstChild(GameConfig.World.RuntimeFolder)
	if runtime then
		table.insert(ignored, runtime)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

local function burst(player: Player, boss, def, abilityId: string, castId: number, position: Vector3, normal: Vector3, outcome: string)
	CombatService.sendFxAll("SkillImpact", castId, abilityId, position, normal, outcome)
	if outcome == "Expired" or not CombatService.isFighting(player, boss) then
		return
	end
	if CombatService.pathHitsBoss(boss, position, position, def.blastRadius) and CombatService.damageBoss(player, boss, def.damage, def, nil, "Area") and def.status then
		StatusEffects.apply(boss, player, def.status, def)
	end
end

return function(player: Player, boss, def, _origin: Vector3, direction: Vector3, abilityId: string)
	lastCastId += 1
	local castId = lastCastId
	CombatService.sendFxAll("SkillCast", castId, abilityId, player, direction, def.castTime)

	task.delay(def.castTime, function()
		local root = CombatService.getAliveRoot(player)
		if not root then
			CombatService.sendFxAll("SkillCancel", castId)
			return
		end
		local params = surfaceParams()
		local position = root.Position + direction * def.spawnOffset
		CombatService.sendFxAll("SkillProjectile", castId, abilityId, position, direction)

		-- Thrown with the hand against a wall: it bursts there instead of starting behind it.
		local blocked = workspace:Raycast(root.Position, position - root.Position, params)
		if blocked then
			burst(player, boss, def, abilityId, castId, blocked.Position, blocked.Normal, "Surface")
			return
		end

		local travelled = 0
		while travelled < def.range do
			local step = math.min(def.speed * task.wait(), def.range - travelled)
			local target = position + direction * step
			local surface = workspace:Raycast(position, target - position, params)
			local reached = if surface then surface.Position else target
			if CombatService.pathHitsBoss(boss, position, reached, def.radius) then
				local toBoss = boss.model.PrimaryPart.Position - position
				local along = math.clamp(toBoss:Dot(direction), 0, (reached - position).Magnitude)
				burst(player, boss, def, abilityId, castId, position + direction * along, -direction, "Hit")
				return
			elseif surface then
				burst(player, boss, def, abilityId, castId, surface.Position, surface.Normal, "Surface")
				return
			end
			position = target
			travelled += step
		end
		burst(player, boss, def, abilityId, castId, position, -direction, "Expired")
	end)
end
