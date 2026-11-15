--!strict
-- Catalog of player skills: what can be in a player's collection and be equipped
-- in the Z / X / C / V slots. Boss items (Config/Items) are a separate thing.
-- The fixed Dash on Q is not a skill: it lives in GameConfig.Combat.Dash.
--
-- NO OFFICIAL SKILL EXISTS YET. Rarities, damage, cooldowns, bonuses and drop
-- rules have not been decided. The only entry is test content (`provisional`).
--
-- The id (the key) is permanent: it is saved in player data once unlocked.
-- Fields of an entry:
--   name, description   text shown to the player
--   element             one of Config/Elements            (required for official skills)
--   rarity              one of Config/Rarities            (required for official skills)
--   icon                image asset id, e.g. "rbxassetid://..." (optional)
--   buttonTitle         short text for the touch button and the slot bar
--   kind                combat behaviour: a module in server/Skills (Projectile, ...)
--   cooldown, damage    seconds; base damage before the player's stats
--   ...                 whatever else that behaviour reads (range, speed, radius...)
--   bonuses             { { stat, kind, value }, ... } permanent stat bonus for owning
--                       the skill, equipped or not. Rules in Config/PlayerStats, e.g.
--                         { stat = "MaxHealth", kind = "percent", value = 0.02 }   +2% Max HP
--                         { stat = "CritChance", kind = "flat", value = 0.01 }     +1 percentage point
--   obtain              { sourceId, ... } how it can be obtained, for the interface
--                       (ids in GameConfig.Skills.Sources). Information only.
--   requirements        { level = n } needed before it can be unlocked (optional)
--   ignoreDamageBonus   true: the Damage stat does not apply
--   canCrit             false: never a critical hit
--   provisional         true: test content. Owned by everyone while GameConfig.DevMode
--                       is on, never saved in a collection, gone when DevMode is off.
-- Reserved for later systems (nothing reads them yet): relic upgrades and
-- awakening will be described as modifiers on top of an entry (`upgrades`,
-- `awakening`), never as a second copy of the skill.
return {
	EnergyBlast = {
		provisional = true,
		name = "Energy Blast",
		description = "Test projectile used while real skills do not exist.",
		buttonTitle = "Blast",
		kind = "Projectile",
		cooldown = 3,
		damage = 25,
		range = 60, -- studs
		speed = 80, -- studs per second
		radius = 3, -- hit radius
	},
}
