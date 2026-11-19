-- Timed effects a hit leaves on a boss, run by the server. One kind exists so
-- far: damage over time (the Burn of the Fireball). The description is data, the
-- `status` field of the ability that applies it (Config/Abilities):
--   { id, duration, interval, damage, canCrit }
--
-- Rules:
--   * One effect per boss, per player, per id. Applying it again restarts its
--     time; it never stacks. Each player's effect is their own damage, so it
--     counts for their contribution like any other hit.
--   * Every tick goes through CombatService.damageBoss (stats, contribution,
--     quests) and only while the player is still fighting that boss: dying,
--     leaving or the end of the encounter ends the effect.
--   * Every application (first or restart) is one StatusApplied fact, and every
--     tick one DamageDealt fact with delivery "Status" (server/Combat/CombatFacts).
--   * Clients only draw it ("BossStatus": client/Vfx).
local CombatService = require(script.Parent.CombatService)
local CombatFacts = require(script.Parent.Combat.CombatFacts)

local StatusEffects = {}
-- active[boss][key] = { spec, ticksLeft }. Weak keys: a boss that is gone takes its effects along.
local active: { [any]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any

local function ticksOf(spec): number
	return math.max(1, math.floor(spec.duration / spec.interval + 0.5))
end

-- Puts the effect on the boss in the name of `player`. `ability` is the
-- definition of the skill that caused it (the damage is credited to it).
-- Returns false, changing nothing, if the player is not fighting that boss.
function StatusEffects.apply(boss, player: Player, spec, ability: any): boolean
	if not CombatService.isFighting(player, boss) then
		return false
	end
	local effects = active[boss]
	if not effects then
		effects = {}
		active[boss] = effects
	end
	CombatService.sendFxAll("BossStatus", boss.model, spec.id, spec.duration)
	CombatFacts.statusApplied(player, boss, ability, spec)

	local key = `{player.UserId}:{spec.id}`
	local entry = effects[key]
	if entry then
		entry.spec, entry.ticksLeft = spec, ticksOf(spec)
		return true
	end
	entry = { spec = spec, ticksLeft = ticksOf(spec) }
	effects[key] = entry
	task.spawn(function()
		while entry.ticksLeft > 0 do
			task.wait(entry.spec.interval)
			if not CombatService.isFighting(player, boss) then
				break
			end
			entry.ticksLeft -= 1
			CombatService.damageBoss(player, boss, entry.spec.damage, entry.spec, ability, "Status")
		end
		effects[key] = nil
	end)
	return true
end

-- True while the boss carries that effect from that player.
function StatusEffects.has(boss, player: Player, statusId: string): boolean
	local effects = active[boss]
	return effects ~= nil and effects[`{player.UserId}:{statusId}`] ~= nil
end

return StatusEffects
