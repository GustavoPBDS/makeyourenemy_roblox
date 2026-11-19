--!strict
-- Consumables (potions): effect and dose of the twelve stackable resources of
-- Config/Resources (Game Design V2 §24 B4; contract docs/design-v2/PHASE3_CONTRACT.md
-- section 5). Rules live in server/Economy/BoostService; bonuses enter the game
-- only through server/Economy/GainModifiers (never combat attributes).
--
-- REGRA: dose of 30 min, at most 120 min per type, no cap on the gain.
-- PROVISÓRIO: the bonus values (contract 5.1).
local Consumables = {}

Consumables.DoseSeconds = 1800 -- one dose, counted only while online
Consumables.MaxSeconds = 7200 -- per type; a dose that would pass it is refused (DurationCap)
Consumables.SourceId = "Potion" -- GainModifiers source of every potion
Consumables.TickSeconds = 1 -- how often online time is taken off the saved remaining time

-- Potion type -> GainModifiers kind. Different types run at the same time.
Consumables.Types = {
	Experience = { kind = "Xp", name = "Experiência" },
	Wealth = { kind = "Coins", name = "Riqueza" },
	Fortune = { kind = "DropChance", name = "Fortuna" },
	Mastery = { kind = "Mastery", name = "Maestria" },
}
Consumables.TypeOrder = { "Experience", "Wealth", "Fortune", "Mastery" }

-- Tier 1 < 2 < 3: a higher tier replaces a lower one (conversion by value).
Consumables.Tiers = { "Basic", "Advanced", "Superior" }
Consumables.TierNames = { "Básica", "Avançada", "Superior" }

-- Bonus by type and tier (0.25 = +25%). Fortune is relative to the base chance.
Consumables.Bonus = {
	Experience = { 0.10, 0.25, 0.50 },
	Wealth = { 0.10, 0.25, 0.50 },
	Fortune = { 0.05, 0.15, 0.25 },
	Mastery = { 0.10, 0.20, 0.35 },
}

-- resourceId -> { type, tier, bonus }, built from the tables above: the ids are
-- <Type><Tier> (Config/Resources).
Consumables.Potions = {} :: { [string]: { type: string, tier: number, bonus: number } }
for typeName, bonuses in Consumables.Bonus do
	for tier, tierName in Consumables.Tiers do
		Consumables.Potions[typeName .. tierName] = { type = typeName, tier = tier, bonus = bonuses[tier] }
	end
end

return Consumables
