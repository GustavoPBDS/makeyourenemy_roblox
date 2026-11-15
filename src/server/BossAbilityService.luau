-- Executes boss abilities (Config/BossAbilities): telegraph, windup, then a
-- server-side area check against the owner. BossAI decides when to cast.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local BossAbilities = require(Config.BossAbilities)
local Geometry = require(ReplicatedStorage.Shared.Geometry)
local CombatService = require(script.Parent.CombatService)

local FALLBACK_DIRECTION = Vector3.new(0, 0, -1)
local rng = Random.new()

local BossAbilityService = {}

-- Ability ids granted by the boss items that are implemented, without repeats.
function BossAbilityService.getAbilityIds(bossConfig): { string }
	local ids = {}
	for _, abilityId in bossConfig.abilityIds do
		if BossAbilities[abilityId] and not table.find(ids, abilityId) then
			table.insert(ids, abilityId)
		end
	end
	return ids
end

-- Damages every target inside the area (segment anchor-areaEnd, hitRadius).
-- `isActive` is checked first, so a boss that died or was removed deals nothing.
local function resolveHit(boss, def, anchor: Vector3, areaEnd: Vector3, hitRadius: number, isActive: () -> boolean)
	if not isActive() then
		return
	end
	local damage = math.floor(boss:GetDamage() * def.damageMult)
	for _, player in boss:GetTargets() do
		local playerRoot = CombatService.getAliveRoot(player)
		local position = playerRoot and playerRoot.Position
		if position
			and math.abs(position.Y - anchor.Y) <= GameConfig.Combat.HitHeightTolerance
			and Geometry.segmentDistanceXZ(position, anchor, areaEnd) <= hitRadius
		then
			CombatService.damagePlayer(player, damage, boss)
		end
	end
end

-- Root of a random living target, or nil.
local function pickTargetRoot(boss): BasePart?
	local roots = {}
	for _, player in boss:GetTargets() do
		local root = CombatService.getAliveRoot(player)
		if root then
			table.insert(roots, root)
		end
	end
	return if #roots > 0 then roots[rng:NextInteger(1, #roots)] else nil
end

-- Several circles around the player, one per interval; each resolves after its own windup.
local function castBarrage(boss, abilityId: string, def, direction: Vector3, isActive: () -> boolean)
	for index = 1, def.count do
		local playerRoot = pickTargetRoot(boss)
		if not isActive() or not playerRoot then
			return
		end
		local anchor = playerRoot.Position
		if index > 1 then
			local angle = rng:NextNumber(0, math.pi * 2)
			local distance = rng:NextNumber(def.radius * 0.5, def.spread)
			anchor += Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		end
		-- Last argument: only the first strike shows the ability name.
		boss:SendFx("BossAbility", abilityId, boss.model, anchor, direction, index > 1)
		task.delay(def.windup, resolveHit, boss, def, anchor, anchor, def.radius, isActive)
		task.wait(def.interval)
	end
	task.wait(def.windup) -- let the last strikes land before the boss acts again
end

-- Yields until the ability has finished.
function BossAbilityService.cast(boss, abilityId: string, bossRoot: BasePart, targetRoot: BasePart, isActive: () -> boolean)
	local def = BossAbilities[abilityId]
	local origin = bossRoot.Position
	local toTarget = Vector3.new(targetRoot.Position.X - origin.X, 0, targetRoot.Position.Z - origin.Z)
	local direction = if toTarget.Magnitude > 0.05 then toTarget.Unit else FALLBACK_DIRECTION

	boss.humanoid:MoveTo(origin)
	bossRoot.CFrame = CFrame.lookAt(origin, origin + direction)

	if def.kind == "Barrage" then
		castBarrage(boss, abilityId, def, direction, isActive)
		return
	end

	-- Area is locked now; the player has the windup time to leave it.
	local anchor = if def.kind == "Circle" and def.anchor == "Target" then targetRoot.Position else origin
	local areaEnd = if def.kind == "Line" then anchor + direction * def.length else anchor
	local hitRadius = if def.kind == "Line" then def.width / 2 else def.radius

	boss:SendFx("BossAbility", abilityId, boss.model, anchor, direction)
	task.wait(def.windup)
	resolveHit(boss, def, anchor, areaEnd, hitRadius, isActive)
end

return BossAbilityService
