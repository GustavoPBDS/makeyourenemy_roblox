-- Server-only reward tuning (never replicated to clients).
return {
	Coins = {
		Base = 10,
		PerHealth = 0.05, -- coins per point of boss max health (difficulty)
		PerItemRarity = { Common = 3, Uncommon = 6, Rare = 10, Epic = 16, Legendary = 25, Mythic = 40 },
		-- Phase 3 (Game Design V2 §25 B1, PROVISIONAL): coins of a win =
		-- floor((Base + health * PerHealth + rarities) * Scale * CategoryMult[category] * Wealth).
		-- Guardian = the advanced Guardian; Early/Mid Guardians will use the multiplier
		-- of their difficulty when they exist (§23). Wealth: Economy/GainModifiers.
		Scale = 0.5,
		CategoryMult = { Standard = 1, Enhanced = 10, Ascended = 30, Guardian = 45 },
	},

	-- XP per boss defeat (PROVISIONAL): floor(Base * CategoryMult[category] * boss xpMultiplier).
	-- Multipliers of Game Design V2 §22 (player XP; Mastery XP has its own in
	-- Config/Mastery). Only Standard bosses exist yet; the other categories take
	-- effect when they do. Daily quests and weekly contracts have their own rewards.
	Xp = {
		Base = 50,
		CategoryMult = { Standard = 1, Enhanced = 3, Ascended = 7, Guardian = 10 },
	},

	-- Chance per eligible boss defeat, by the rarity of the dropping item.
	DropChance = { Common = 0.6, Uncommon = 0.5, Rare = 0.25, Epic = 0.1, Legendary = 0.04, Mythic = 0.01 },
	-- Guaranteed drop on this many eligible defeats without the item (limits bad luck).
	Pity = { Common = 2, Uncommon = 3, Rare = 6, Epic = 10, Legendary = 20, Mythic = 40 },

	-- Which boss compositions can drop each item:
	-- the boss needs at least `minItems` items and one item of any listed element.
	Drops = {
		ShadowFang = { elements = { "Light", "Earth" }, minItems = 1 },
		MagmaHeart = { elements = { "Fire" }, minItems = 2 },
		StormCrown = { elements = { "Wind", "Darkness" }, minItems = 3 },
	},
}
