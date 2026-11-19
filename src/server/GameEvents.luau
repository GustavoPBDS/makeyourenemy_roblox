--!strict
-- Facts about what a player did, announced by the system that owns each fact
-- and heard by whoever needs them (quests today). It has no dependencies, so
-- any server module may require it without creating a cycle.
--
-- Only the server fires these, from the point where the fact is already
-- validated. Nothing a client sends is an event.
--
--   BossDefeated     RewardService, once per rewarded player (>= 5% share):
--                    { familyId, itemIds, element, elements = { [element] = true },
--                      category, duration, died, damageTaken }
--   DamageDealt      CombatService.damageBoss, one per effect (a hit, each target of
--                    an area, each DoT tick): { amount, ability } (health actually
--                    removed, no overkill; `ability` is the skill definition, nil for
--                    the basic attack) + combat context + { delivery = "Hit"|"Area"|
--                    "Status", statusId, critical, killing (the final hit, same fact),
--                    normalized = amount / soloHealth, attributed = { { userId, kind =
--                    "buff"|"debuff", amount, normalized } } (empty while no buff exists) }
--   PlayerDamaged    CombatService.damagePlayer (player = who took it): context +
--                    { amount (health removed, after DamageReduction), bossAbilityId
--                    (nil for the basic attack), prevented (informative), normalized }
--   StatusApplied    StatusEffects.apply, on a living boss: context + { statusId,
--                    kind = "DoT", duration }
--   Dodged           BossAbilityService, once per cast and player: context +
--                    { bossAbilityId, windup, viaAbilityId ("Dash" or the movement
--                    skill), element/derived of that skill (nil for the Dash) }
--   EncounterEnded   ArenaService, once per participant: context + { result =
--                    "Victory"|"Wipe"|"Ended", duration, summary (EncounterLedger entry) }
--   SkillUsed        AbilityService: { abilityId, ability }  ("Dash" for the fixed dash)
--   LevelChanged     ProgressionService: { level }
--   SkillUnlocked    ProgressionService: { abilityId, source }
--   SkillRemoved     ProgressionService (administration only): { abilityId }
--   WorldInteraction WorldInteractionService: { objectId, instance }
--   RegionEntered    WorldInteractionService: { regionId, instance }
--
-- Combat facts (DamageDealt onward) are built by server/Combat/CombatFacts, which
-- adds the common context (factId, encounterKey, category, kind, abilityId,
-- element, derived, target, soloHealth, at: Phase 2 contract 3.2) and records
-- each fact once in server/Combat/EncounterLedger. HealDone, DamageAbsorbed,
-- Interrupted, BuffApplied and DebuffApplied exist only in the contract: they
-- are added here together with the mechanic that produces them.
--
-- A new system that feeds quests adds its event name here and fires it.
local GameEvents = {}

GameEvents.Names = {
	BossDefeated = true,
	DamageDealt = true,
	PlayerDamaged = true,
	StatusApplied = true,
	Dodged = true,
	EncounterEnded = true,
	SkillUsed = true,
	LevelChanged = true,
	SkillUnlocked = true,
	SkillRemoved = true,
	WorldInteraction = true,
	RegionEntered = true,
}

local listeners: { [string]: { (player: Player, payload: any) -> () } } = {}

-- callback(player, payload). Listeners must not yield before they are done with
-- the payload: events are delivered in the order they were fired.
function GameEvents.on(name: string, callback: (player: Player, payload: any) -> ())
	assert(GameEvents.Names[name], `unknown game event: {name}`)
	listeners[name] = listeners[name] or {}
	table.insert(listeners[name], callback)
end

-- A failing listener never breaks the system that fired the event.
function GameEvents.fire(name: string, player: Player, payload: any)
	assert(GameEvents.Names[name], `unknown game event: {name}`)
	for _, callback in listeners[name] or {} do
		task.spawn(callback, player, payload)
	end
end

return GameEvents
