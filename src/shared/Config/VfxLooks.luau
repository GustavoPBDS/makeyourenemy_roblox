--!strict
-- Which version of each look the game shows. THE ONLY PLACE to switch or roll back
-- a look: edit `active` and sync. No file is deleted to roll back.
--
--   [id] = { active = "v<n>", approved = { "v<n>", ... } }
--   id        an ability id (Config/Abilities) or a status id (Config/Abilities[*].status.id);
--             the look lives in src/client/Vfx/Looks/<id>/v<n>.luau
--   approved  versions the owner approved. Any other version is EXPERIMENTAL: the
--             VFX Lab can always play it; the game shows it only while
--             GameConfig.DevMode is on. With DevMode off, an `active` that is not
--             approved falls back to the newest approved version (log VFX_LOOK_UNAPPROVED).
-- An id missing here = v1, active and approved.
--
-- Approving a version (ArtPipeline `record`): add it to `approved`, then set `active`.
-- Rules and A/B comparison: docs/VFX_LAB_INTEGRATION.md section 11.
return {
	-- Fireball V2 active (owner's art approval and Studio validation: docs/art-production/fireball/V2_STUDIO_RECORD.md).
	-- V1 kept approved for comparisons and rollback: set both back to active = "v1".
	Fireball = { active = "v2", approved = { "v1", "v2" } },
	Burn = { active = "v2", approved = { "v1", "v2" } },
}
