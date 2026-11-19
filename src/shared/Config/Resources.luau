--!strict
-- Stackable resources (Game Design V2 §5 and §15): kept as amounts in the
-- player's profile, separate from the unique, permanent power items of
-- Config/Items. The id is stable and saved; the name is only what the player
-- reads and can change freely. Rules: server/ResourceService.
-- Contract: docs/design-v2/PHASE1_CONTRACT.md section 3.
export type ResourceDef = {
	name: string,
	description: string,
}

local Resources = {
	Definitions = {
		-- Rerolls the substats of one owned skill (V2 §5). Sources in Phase 1: the
		-- owner's panel and quest rewards only (D10).
		ReforgeCrystal = {
			name = "Reforge Crystal",
			description = "Rerolls the substats of one of your skills.",
		},
		-- Consumables (Phase 3, §24/§25): effect and dose in Config/Consumables; used
		-- through UseConsumable (Economy/BoostService). They never give combat attributes.
		ExperienceBasic = { name = "Basic Experience Potion", description = "Raises combat XP for 30 minutes of play." },
		ExperienceAdvanced = { name = "Advanced Experience Potion", description = "Raises combat XP for 30 minutes of play." },
		ExperienceSuperior = { name = "Superior Experience Potion", description = "Raises combat XP for 30 minutes of play." },
		FortuneBasic = { name = "Basic Fortune Potion", description = "Raises relative chance of eligible random drops for 30 minutes of play." },
		FortuneAdvanced = { name = "Advanced Fortune Potion", description = "Raises relative chance of eligible random drops for 30 minutes of play." },
		FortuneSuperior = { name = "Superior Fortune Potion", description = "Raises relative chance of eligible random drops for 30 minutes of play." },
		WealthBasic = { name = "Basic Wealth Potion", description = "Raises combat coins for 30 minutes of play." },
		WealthAdvanced = { name = "Advanced Wealth Potion", description = "Raises combat coins for 30 minutes of play." },
		WealthSuperior = { name = "Superior Wealth Potion", description = "Raises combat coins for 30 minutes of play." },
		MasteryBasic = { name = "Basic Mastery Potion", description = "Raises natural Mastery XP for 30 minutes of play." },
		MasteryAdvanced = { name = "Advanced Mastery Potion", description = "Raises natural Mastery XP for 30 minutes of play." },
		MasterySuperior = { name = "Superior Mastery Potion", description = "Raises natural Mastery XP for 30 minutes of play." },
	} :: { [string]: ResourceDef },

	-- Who may grant a resource. More sources (daily missions, weekly contracts,
	-- drops) are added by the phases that build them.
	Sources = { "Admin", "Quest", "Shop", "Daily" },
}

return Resources
