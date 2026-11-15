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
--   DamageDealt      CombatService.damageBoss: { amount, ability }  (health actually
--                    removed; `ability` is the skill definition, nil for the basic attack)
--   SkillUsed        AbilityService: { abilityId, ability }  ("Dash" for the fixed dash)
--   LevelChanged     ProgressionService: { level }
--   SkillUnlocked    ProgressionService: { abilityId, source }
--   SkillRemoved     ProgressionService (administration only): { abilityId }
--   WorldInteraction WorldInteractionService: { objectId, instance }
--   RegionEntered    WorldInteractionService: { regionId, instance }
--
-- A new system that feeds quests adds its event name here and fires it.
local GameEvents = {}

GameEvents.Names = {
	BossDefeated = true,
	DamageDealt = true,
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
