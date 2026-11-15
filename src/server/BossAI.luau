-- Basic boss brain: chase the nearest valid target (Boss:GetTargets), then use item abilities or the basic attack.
-- Straight-line MoveTo only (no pathfinding). Owned and destroyed by Boss.
-- Everything runs in one thread, so the boss performs one attack at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local BossAbilities = require(Config.BossAbilities)
local BossAbilityService = require(script.Parent.BossAbilityService)
local CombatService = require(script.Parent.CombatService)

local Rules = GameConfig.BossAI

local BossAI = {}
BossAI.__index = BossAI

function BossAI.new(boss)
	local now = os.clock()
	local abilities = {}
	for index, abilityId in BossAbilityService.getAbilityIds(boss.config) do
		-- Staggered start so a fresh boss does not open with every ability in a row.
		table.insert(abilities, {
			id = abilityId,
			readyAt = now + Rules.AbilityStartDelay + (index - 1) * Rules.AbilityStagger,
			lastUsed = 0,
		})
	end

	local self = setmetatable({
		boss = boss,
		_abilities = abilities,
		_running = true,
		_lastAttack = 0,
		_nextActionAt = 0, -- shared pause between any two attacks
		_thread = nil,
	}, BossAI)
	self._thread = task.spawn(function()
		self:_run()
	end)
	return self
end

function BossAI:_isActive(): boolean
	return self._running and self.boss:IsAlive()
end

-- Ready ability that fits the current distance; the least recently used wins,
-- so a boss with several items rotates through them.
function BossAI:_pickAbility(distance: number, now: number)
	local best = nil
	for _, ability in self._abilities do
		local def = BossAbilities[ability.id]
		if now >= ability.readyAt and distance >= def.minRange and distance <= def.maxRange then
			if not best or ability.lastUsed < best.lastUsed then
				best = ability
			end
		end
	end
	return best
end

-- Nearest living target and its distance, or nil.
function BossAI:_findTarget(bossRoot: BasePart): (BasePart?, number)
	local best, bestDistance = nil, math.huge
	for _, player in self.boss:GetTargets() do
		local root = CombatService.getAliveRoot(player)
		if root then
			local distance = (root.Position - bossRoot.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = root, distance
			end
		end
	end
	return best, bestDistance
end

-- Yields for the windup; the hit lands on every target still alive and in range.
function BossAI:_attack(bossRoot: BasePart)
	local boss = self.boss
	self._lastAttack = os.clock()
	boss.humanoid:MoveTo(bossRoot.Position)
	boss:SendFx("BossWindup", boss.model, Rules.AttackWindup)
	task.wait(Rules.AttackWindup)

	if not self:_isActive() then
		return
	end
	local damage = math.floor(boss:GetDamage())
	for _, player in boss:GetTargets() do
		local targetRoot = CombatService.getAliveRoot(player)
		if targetRoot and (targetRoot.Position - bossRoot.Position).Magnitude <= Rules.AttackRange then
			CombatService.damagePlayer(player, damage, boss)
		end
	end
end

-- Chooses and performs at most one attack. Returns true if one was performed.
function BossAI:_act(bossRoot: BasePart, targetRoot: BasePart, distance: number): boolean
	local now = os.clock()
	local ability = self:_pickAbility(distance, now)
	if ability then
		ability.lastUsed = now
		ability.readyAt = now + BossAbilities[ability.id].cooldown
		BossAbilityService.cast(self.boss, ability.id, bossRoot, targetRoot, function()
			return self:_isActive()
		end)
		return true
	end
	if distance <= Rules.AttackRange and now - self._lastAttack >= Rules.AttackCooldown then
		self:_attack(bossRoot)
		return true
	end
	return false
end

function BossAI:_run()
	local boss = self.boss
	local humanoid = boss.humanoid
	if boss.startDelay > 0 then
		task.wait(boss.startDelay) -- lets players arrive before the first move
	end
	while self:_isActive() do
		local bossRoot = boss.model.PrimaryPart
		if not bossRoot then
			break
		end
		local targetRoot, distance = self:_findTarget(bossRoot)
		if targetRoot then
			humanoid:MoveTo(if distance > Rules.StopDistance then targetRoot.Position else bossRoot.Position)
			if os.clock() >= self._nextActionAt and self:_act(bossRoot, targetRoot, distance) then
				self._nextActionAt = os.clock() + Rules.GlobalCooldown
			end
		else
			humanoid:MoveTo(bossRoot.Position) -- nobody to fight right now: wait
		end
		task.wait(Rules.ThinkInterval)
	end
end

function BossAI:Destroy()
	self._running = false
	local thread = self._thread
	self._thread = nil
	if thread and thread ~= coroutine.running() and coroutine.status(thread) ~= "dead" then
		task.cancel(thread)
	end
end

return BossAI
