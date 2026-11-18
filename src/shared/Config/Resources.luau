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
	} :: { [string]: ResourceDef },

	-- Who may grant a resource. More sources (daily missions, weekly contracts,
	-- drops) are added by the phases that build them.
	Sources = { "Admin", "Quest" },
}

return Resources
