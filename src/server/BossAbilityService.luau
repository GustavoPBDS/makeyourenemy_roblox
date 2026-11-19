-- Executes boss abilities (Config/BossAbilities): telegraph, windup, then a
-- server-side area check against the owner. BossAI decides when to cast.
--
-- Dodges (Phase 2 contract 3.3), all decided here from server data: a player
-- who was inside the area when it was telegraphed, used the Dash or a movement
-- skill (registered by AbilityService) during the windup, and was not hit when
-- the area resolved, dodged it: one Dodged fact, at most once per cast (a whole
-- Barrage is one cast). No real boss attack, no dodge.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local BossAbilities = require(Config.BossAbilities)
local Geometry = require(ReplicatedStorage.Shared.Geometry)
local CombatService = require(script.Parent.CombatService)
local CombatFacts = require(script.Parent.Combat.CombatFacts)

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

-- Living targets inside the area (segment anchor-areaEnd, hitRadius), as a set.
local function playersInArea(boss, anchor: Vector3, areaEnd: Vector3, hitRadius: number): { [Player]: boolean }
	local inside = {}
	for _, player in boss:GetTargets() do
		local playerRoot = CombatService.getAliveRoot(player)
		local position = playerRoot and playerRoot.Position
		if position
			and math.abs(position.Y - anchor.Y) <= GameConfig.Combat.HitHeightTolerance
			and Geometry.segmentDistanceXZ(position, anchor, areaEnd) <= hitRadius
		then
			inside[player] = true
		end
	end
	return inside
end

-- One cast of an ability, for dodges: `dodged` is shared by every strike of it.
local function newCast(abilityId: string, def)
	return { abilityId = abilityId, windup = def.windup, dodged = {} }
end

-- Telegraph of one area: who is inside now and when it started.
local function threaten(boss, cast, anchor: Vector3, areaEnd: Vector3, hitRadius: number)
	return { cast = cast, startedAt = os.clock(), inside = playersInArea(boss, anchor, areaEnd, hitRadius) }
end

-- Damages every target inside the area, then credits the dodges of that threat.
-- `isActive` is checked first, so a boss that died or was removed deals nothing
-- (and nobody dodges an attack that never happened).
local function resolveHit(boss, def, anchor: Vector3, areaEnd: Vector3, hitRadius: number, isActive: () -> boolean, threat)
	if not isActive() then
		return
	end
	local damage = math.floor(boss:GetDamage() * def.damageMult)
	local hit = playersInArea(boss, anchor, areaEnd, hitRadius)
	local targets = table.clone(boss:GetTargets()) -- fixed order; damage may change the list
	for _, player in targets do
		if hit[player] then
			CombatService.damagePlayer(player, damage, boss, threat.cast.abilityId)
		end
	end
	local cast = threat.cast
	for _, player in targets do
		if threat.inside[player] and not hit[player] and not cast.dodged[player] and CombatService.isFighting(player, boss) then
			local movement = CombatFacts.movementSince(player, threat.startedAt)
			if movement then
				cast.dodged[player] = true
				CombatFacts.dodged(player, boss, cast.abilityId, cast.windup, movement)
			end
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
	local cast = newCast(abilityId, def)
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
		local threat = threaten(boss, cast, anchor, anchor, def.radius)
		task.delay(def.windup, resolveHit, boss, def, anchor, anchor, def.radius, isActive, threat)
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
	local threat = threaten(boss, newCast(abilityId, def), anchor, areaEnd, hitRadius)
	task.wait(def.windup)
	resolveHit(boss, def, anchor, areaEnd, hitRadius, isActive, threat)
end

return BossAbilityService
