--!strict
-- Catalog of player skills: what can be in a player's collection and be equipped
-- in the Z / X / C / V slots. Boss items (Config/Items) are a separate thing.
-- The fixed Dash on Q is not a skill: it lives in GameConfig.Combat.Dash.
--
-- Official skills: Fireball (the first one, and the quality reference for the
-- rest: docs/ART_PIPELINE.md). Energy Blast and the six Test<Rarity> skills
-- (substats, Game Design V2 §20 D5) are test content (`provisional`).
-- Planned, NOT to be added until each one is fully produced: the other five
-- starter skills (docs/GAME_DESIGN.md).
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
--   obtain              { sourceId, ... } how it can be obtained, for the interface
--                       (ids in GameConfig.Skills.Sources). Information only.
--   requirements        { level = n } needed before it can be unlocked (optional)
--   ignoreDamageBonus   true: the Damage stat does not apply
--   canCrit             false: never a critical hit
--   provisional         true: test content. Owned by everyone while GameConfig.DevMode
--                       is on, never saved in a collection, gone when DevMode is off.
--                       No substats and no collection milestone (Energy Blast).
--   substatTest         true (with provisional and rarity): a DevMode skill for testing
--                       substats of one rarity (Game Design V2 §20 D5). Owned only after
--                       the owner panel grants it; its roll is kept apart (testRolls) and
--                       nothing of it counts or gives anything with DevMode off.
--   starter             true: every player has it from the start, new or old profile.
--                       Never saved in a collection (nothing to grant, nothing to
--                       migrate) and has no substats; it counts for collection
--                       milestones by its rarity. Needs no `obtain`.
-- Substats are not part of an entry: each player rolls their own when obtaining
-- the skill (Config/Substats, server/ProgressionService).
--   status              effect left on a target that was hit (server/StatusEffects):
--                       { id, duration, interval, damage, canCrit } = `damage` every
--                       `interval` seconds for `duration` seconds. `id` names the
--                       visual (client/Vfx/Looks). Hitting again restarts the time.
-- Reserved for later systems (nothing reads them yet): relic upgrades and
-- awakening will be described as modifiers on top of an entry (`upgrades`,
-- `awakening`), never as a second copy of the skill.
return {
	-- Fire: the highest damage of the starter skills. PROVISIONAL balance.
	-- Per use: 40 on impact + 6 burn ticks of 4 = 64 (10.7 per second of cooldown),
	-- against 20 for the Dash (4 per second) and 10 per basic attack.
	Fireball = {
		starter = true,
		name = "Fireball",
		description = "Gathers fire in one hand and throws a blazing sphere. It bursts on the first enemy or surface it meets and sets enemies on fire.",
		buttonTitle = "Fireball",
		element = "Fire",
		rarity = "Common",
		kind = "ExplosiveProjectile",
		cooldown = 6,
		damage = 40, -- the explosion; the burn is extra
		castTime = 0.45, -- seconds from the key press to the throw: the "Release" marker of the FireballCast animation
		spawnOffset = 2, -- studs in front of the caster where the sphere leaves the hand
		range = 70, -- studs; past it the sphere burns out without exploding
		speed = 70, -- studs per second (at most 1 s in the air)
		radius = 3, -- direct hit: distance from the path to the enemy
		blastRadius = 6, -- explosion on a surface: enemies this close are hit too
		status = { id = "Burn", duration = 3, interval = 0.5, damage = 4, canCrit = false },
	},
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
	TestCommon = {
		provisional = true,
		substatTest = true,
		rarity = "Common",
		name = "Test Common",
		description = "DevMode test skill for Common substats. Same behaviour as Energy Blast.",
		buttonTitle = "T-Com",
		kind = "Projectile",
		cooldown = 3,
		damage = 25,
		range = 60,
		speed = 80,
		radius = 3,
	},
	TestUncommon = {
		provisional = true,
		substatTest = true,
		rarity = "Uncommon",
		name = "Test Uncommon",
		description = "DevMode test skill for Uncommon substats. Same behaviour as Energy Blast.",
		buttonTitle = "T-Unc",
		kind = "Projectile",
		cooldown = 3,
		damage = 25,
		range = 60,
		speed = 80,
		radius = 3,
	},
	TestRare = {
		provisional = true,
		substatTest = true,
		rarity = "Rare",
		name = "Test Rare",
		description = "DevMode test skill for Rare substats. Same behaviour as Energy Blast.",
		buttonTitle = "T-Rar",
		kind = "Projectile",
		cooldown = 3,
		damage = 25,
		range = 60,
		speed = 80,
		radius = 3,
	},
	TestEpic = {
		provisional = true,
		substatTest = true,
		rarity = "Epic",
		name = "Test Epic",
		description = "DevMode test skill for Epic substats. Same behaviour as Energy Blast.",
		buttonTitle = "T-Epi",
		kind = "Projectile",
		cooldown = 3,
		damage = 25,
		range = 60,
		speed = 80,
		radius = 3,
	},
	TestLegendary = {
		provisional = true,
		substatTest = true,
		rarity = "Legendary",
		name = "Test Legendary",
		description = "DevMode test skill for Legendary substats. Same behaviour as Energy Blast.",
		buttonTitle = "T-Leg",
		kind = "Projectile",
		cooldown = 3,
		damage = 25,
		range = 60,
		speed = 80,
		radius = 3,
	},
	TestMythic = {
		provisional = true,
		substatTest = true,
		rarity = "Mythic",
		name = "Test Mythic",
		description = "DevMode test skill for Mythic substats. Same behaviour as Energy Blast.",
		buttonTitle = "T-Myt",
		kind = "Projectile",
		cooldown = 3,
		damage = 25,
		range = 60,
		speed = 80,
		radius = 3,
	},
}
