-- Catalog of quests. Quests are the main way of obtaining skills.
--
-- NO OFFICIAL QUEST EXISTS YET. The only entry is test content (`provisional`),
-- present only while GameConfig.DevMode is on.
--
-- The id (the key) is permanent: progress is saved under it. The `id` of every
-- objective is permanent too, and unique inside its quest.
--
-- Fields of a quest:
--   name, description   text shown to the player
--   category            kind of quest, a key of GameConfig.Quests.Categories
--                       (default "Skill": permanent, never expires)
--   steps               { step, ... } in order; a quest with one step is a plain
--                       cumulative quest
--   sequential          true: a step only starts counting when the previous one
--                       is done. false / absent: every step counts at once
--   prerequisites       requirements (see below) before any progress counts
--   secret              true: not shown at all until the player makes progress
--                       in it (or `reveal` is met)
--   reveal              requirements that also reveal a secret quest
--   activation          "Auto" (default): counts as soon as the prerequisites are
--                       met. "Manual": only after the player starts it
--   activationObject    id of a world object: interacting with it starts a
--                       Manual quest (instead of the button in the interface)
--   rewards             { abilities = { skillId, ... }, coins = n, xp = n }
--   claim               "Manual" (default): the player claims it in the interface.
--                       "Auto": granted the moment the quest is completed
--   provisional         true: test content, only while GameConfig.DevMode is on
--
-- A step:      { description = "text", hidden = true?, objectives = { ... } }
--   hidden     its text and objectives are "???" until the step is reached (or,
--              in a quest that is not sequential, until it has progress)
--
-- An objective: { id = "stable", type = "...", description = "text", ... }
--   hidden     its text is "???" until it has progress
--   requires   requirements checked at the moment of the event (not for the
--              "now" types), e.g. interacting with an altar with a skill equipped
--   Counted from events (never retroactive):
--     DefeatBoss         count; filters: element, items = { itemId }, family,
--                        category, minItems; conditions: noDeath, noDamage,
--                        maxTime (seconds). Counts for players rewarded by the
--                        arena (>= 5% of the damage)
--     DealDamage         count = total damage; filters: skills = { skillId },
--                        element (of the skill), basic = true (basic attack only)
--     UseSkill           count; filters: skills = { skillId }, element
--     Interact           targets = { objectId }: each object counts once.
--                        count (optional) = how many of them are enough
--     InteractRepeat     object = objectId, count: the same object several times
--     InteractSequence   sequence = { objectId, ... } in this exact order; a
--                        wrong object of the sequence starts it over
--     Discover           targets = { regionId }: each region counts once;
--                        count (optional)
--   Read from what the player has now (no history needed):
--     ReachLevel         level
--     UnlockSkills       skills = { skillId }: all of them in the collection
--     OwnSkills          count: size of the collection
--   New types go in server/Quests/ObjectiveTypes.
--
-- Requirements (prerequisites, reveal, requires): any of
--   level = n, quests = { questId } (completed), abilities = { skillId } (owned),
--   equipped = { skillId } (in the loadout). New keys: server/Quests/Requirements.
--
-- World objects are not listed here: an instance of the map tagged QuestObject
-- (or QuestRegion) with its id in an attribute. See docs/ARCHITECTURE.md.
return {
	-- Test content: lets the system be seen in Studio. Its reward is the test
	-- skill, which is never collected, so claiming it grants nothing.
	TestTrial = {
		provisional = true,
		name = "Test Trial",
		description = "Test quest used while real quests do not exist.",
		sequential = true,
		steps = {
			{
				description = "Fight",
				objectives = {
					{ id = "damage", type = "DealDamage", count = 100, skills = { "EnergyBlast" }, description = "Deal damage with Energy Blast" },
					{ id = "boss", type = "DefeatBoss", count = 1, description = "Defeat a boss" },
				},
			},
			{
				description = "Find the test beacon",
				hidden = true,
				objectives = {
					{ id = "beacon", type = "Interact", targets = { "TestBeacon" }, description = "Interact with the test beacon" },
				},
			},
		},
		rewards = { abilities = { "EnergyBlast" } },
	},
}
