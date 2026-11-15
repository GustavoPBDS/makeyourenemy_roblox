--!strict
-- Power item definitions. Bonuses are added to the boss base stats.
export type ItemDef = {
	name: string,
	element: string,
	rarity: string,
	order: number,
	health: number,
	damage: number,
	speed: number,
	abilityId: string, -- reference only; abilities not implemented yet
}

local Items: { [string]: ItemDef } = {
	EmberCore = { name = "Ember Core", element = "Fire", rarity = "Common", order = 1, health = 20, damage = 6, speed = 0, abilityId = "FireBurst" },
	TideOrb = { name = "Tide Orb", element = "Water", rarity = "Common", order = 2, health = 60, damage = 2, speed = 0, abilityId = "WaterWave" },
	GaleFeather = { name = "Gale Feather", element = "Wind", rarity = "Common", order = 3, health = 10, damage = 3, speed = 4, abilityId = "WindSlash" },
	StoneFist = { name = "Stone Fist", element = "Earth", rarity = "Common", order = 4, health = 90, damage = 4, speed = -2, abilityId = "EarthSlam" },
	GlowShard = { name = "Glow Shard", element = "Light", rarity = "Common", order = 5, health = 30, damage = 4, speed = 1, abilityId = "LightBeam" },
	-- Unlockable (drop rules live on the server: server/RewardConfig)
	ShadowFang = { name = "Shadow Fang", element = "Darkness", rarity = "Uncommon", order = 6, health = 40, damage = 8, speed = 2, abilityId = "ShadowBite" },
	MagmaHeart = { name = "Magma Heart", element = "Fire", rarity = "Rare", order = 7, health = 120, damage = 10, speed = 0, abilityId = "MagmaEruption" },
	StormCrown = { name = "Storm Crown", element = "Wind", rarity = "Epic", order = 8, health = 80, damage = 12, speed = 5, abilityId = "StormCall" },
}

return Items
