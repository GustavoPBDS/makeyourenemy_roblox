-- Server-authoritative combat rules. Damage values never come from the client.
-- All damage goes through damageBoss/damagePlayer, which are also the only two
-- places where player stats change a hit (formulas in Progression/StatFormulas)
-- and which notify the client VFX.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Geometry = require(ReplicatedStorage.Shared.Geometry)
local Log = require(ReplicatedStorage.Shared.Log)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local StatFormulas = require(script.Parent.Progression.StatFormulas)
local CombatFacts = require(script.Parent.Combat.CombatFacts)
local CooldownGate = require(script.Parent.Combat.CooldownGate)

local CombatFx = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFx")

local MODULE = "CombatService"
local Rules = GameConfig.Combat

local CombatService = {}
local basicReadyAt: { [Player]: number } = {} -- next scheduled basic attack (CooldownGate)
local rng = Random.new()

-- Shown numbers are whole; the damage itself keeps its fractions.
local function display(amount: number): number
	return math.floor(amount + 0.5)
end

-- HumanoidRootPart of a living player, or nil.
function CombatService.getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- True if the straight path a -> b passes within `radius` of a living boss
-- (horizontal distance, with the usual height tolerance). Used by skill behaviours.
function CombatService.pathHitsBoss(boss, a: Vector3, b: Vector3, radius: number): boolean
	if not boss or not boss:IsAlive() then
		return false
	end
	local root = boss.model.PrimaryPart
	if not root then
		return false
	end
	return math.abs(root.Position.Y - a.Y) <= Rules.HitHeightTolerance and Geometry.segmentDistanceXZ(root.Position, a, b) <= radius
end

-- True while the boss is alive and this player is alive and still among those
-- fighting it. For hits that land some time after the action that caused them
-- (a projectile in the air, a burn): whoever died or left meanwhile deals nothing.
function CombatService.isFighting(player: Player, boss): boolean
	return boss ~= nil and boss:IsAlive() and table.find(boss:GetTargets(), player) ~= nil and CombatService.getAliveRoot(player) ~= nil
end

-- VFX notifications (visual only; kinds are handled in client/Combat).
function CombatService.sendFx(player: Player, kind: string, ...: any)
	CombatFx:FireClient(player, kind, ...)
end

function CombatService.sendFxAll(kind: string, ...: any)
	CombatFx:FireAllClients(kind, ...)
end

-- `baseDamage` is the attack's own damage; the attacker's Damage, CritChance and
-- CritDamage are applied here, once. `exceptions` is the ability definition (or
-- nil): it may declare ignoreDamageBonus / canCrit = false. `ability` is given
-- only when the rules of the hit are not the skill's own (a status effect): it
-- is the definition of the skill the damage is credited to. `delivery` says how
-- it landed: "Hit" (default), "Area" (one target of an area) or "Status" (a tick
-- of a status, whose id is `exceptions.id`).
-- Every call that removes health is ONE DamageDealt fact (CombatFacts), with the
-- health actually removed (no overkill) and `killing` on the hit that ends the boss.
-- Returns true if damage was applied.
function CombatService.damageBoss(player: Player, boss, baseDamage: number, exceptions: any?, ability: any?, delivery: string?): boolean
	if not boss or not boss:IsAlive() then
		return false
	end
	local modifiers = CombatFacts.modifiersFor(player, boss) -- authored modifiers active on this hit (none yet)
	local damage, critical = StatFormulas.outgoingDamage(baseDamage, PlayerStatsService.get(player), rng:NextNumber(), exceptions)
	local before = boss.humanoid.Health
	boss:TakeDamage(damage, player)
	CombatService.sendFx(player, "BossHit", boss.model, display(damage), critical)
	local removed = before - boss.humanoid.Health -- no overkill
	if removed > 0 then
		local kind = delivery or "Hit"
		CombatFacts.damageDealt(player, boss, ability or exceptions, removed, {
			delivery = kind,
			statusId = if kind == "Status" and exceptions then exceptions.id else nil,
			critical = critical,
			killing = boss.humanoid.Health <= 0,
			modifiers = modifiers,
		})
	end
	return true
end

-- `boss` (optional) is the boss that caused the damage: what each player took
-- from it is kept on the boss (`damageTaken`), for facts such as "won without
-- being hit", and announced as a PlayerDamaged fact with the health actually
-- removed. `bossAbilityId` is the boss ability that hit (nil: basic attack).
function CombatService.damagePlayer(player: Player, amount: number, boss: any?, bossAbilityId: string?): boolean
	local root = CombatService.getAliveRoot(player)
	if not root then
		return false
	end
	local humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid") :: Humanoid
	local damage = StatFormulas.incomingDamage(amount, PlayerStatsService.get(player)) -- DamageReduction
	local before = humanoid.Health
	humanoid:TakeDamage(damage)
	if boss and damage > 0 then
		boss.damageTaken = boss.damageTaken or {}
		boss.damageTaken[player.UserId] = (boss.damageTaken[player.UserId] or 0) + damage
	end
	local removed = before - math.max(humanoid.Health, 0) -- no overkill; nothing through a ForceField
	if boss and removed > 0 then
		local prevented = if type(amount) == "number" and amount == amount then math.max(0, amount - damage) else 0
		CombatFacts.playerDamaged(player, boss, removed, bossAbilityId, prevented, humanoid.MaxHealth)
	end
	CombatService.sendFx(player, "PlayerHit", display(damage))
	return true
end

-- Player's basic attack against their own boss.
-- Returns (damage, nil) on hit or (nil, reasonCode). Rejections are expected and not logged.
function CombatService.basicAttack(player: Player, boss): (number?, string?)
	if not boss or not boss:IsAlive() then
		return nil, "NoTarget"
	end
	local root = CombatService.getAliveRoot(player)
	if not root then
		return nil, "PlayerDead"
	end

	local now = os.clock()
	if not CooldownGate.ready(basicReadyAt, player, now, Rules.CooldownTolerance) then
		return nil, "Cooldown"
	end
	CooldownGate.commit(basicReadyAt, player, now, Rules.BasicCooldown)

	local bossRoot = boss.model.PrimaryPart
	if not bossRoot then
		Log.warn("COMBAT_TARGET_INVALID", MODULE, { operation = "basicAttack", userId = player.UserId, reason = "MissingPrimaryPart" })
		return nil, "NoTarget"
	end
	if (root.Position - bossRoot.Position).Magnitude > Rules.BasicRange then
		return nil, "OutOfRange"
	end

	CombatService.damageBoss(player, boss, Rules.BasicDamage)
	return Rules.BasicDamage, nil
end

Players.PlayerRemoving:Connect(function(player)
	basicReadyAt[player] = nil
end)

return CombatService
