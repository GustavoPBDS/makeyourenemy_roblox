-- Boss scaling for shared encounters. The whole formula lives here so it can be
-- tuned without touching the arena. Uses server-side data only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local GameConfig = require(Config.GameConfig)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local StatFormulas = require(script.Parent.Progression.StatFormulas)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local StatFormulas = require(script.Parent.Progression.StatFormulas)

local Rules = GameConfig.Arena.Scaling

local EncounterScaling = {}

-- Effective power of one player; 1 = a player with base stats.
-- Initial estimate, normalised to that base player:
--   offense  = expected damage multiplier ratio
--              (expected multiplier = (1 + Damage) * (1 + CritChance * CritDamage))
--   survival = effective health ratio (MaxHealth / (1 - DamageReduction))
--   power    = offense ^ OffenseWeight * survival ^ SurvivalWeight
-- Level is not part of it. Still missing: the damage per second of the skills
-- the player has equipped (SkillService.getLoadout gives them; no official skill
-- or damage model exists yet, so no formula is invented here), regeneration and
-- speed. SurvivalWeight is 0 until the balance decides how much tankiness counts.
function EncounterScaling.getPlayerPower(player: Player?): number
	local base, stats = PlayerStatsService.get(nil), PlayerStatsService.get(player)
	local offense = StatFormulas.expectedDamageMultiplier(stats) / StatFormulas.expectedDamageMultiplier(base)
	local survival = StatFormulas.effectiveHealth(stats) / StatFormulas.effectiveHealth(base)
	return offense ^ Rules.Power.OffenseWeight * survival ^ Rules.Power.SurvivalWeight
end

-- Returns (healthMult, damageMult) for the summed power of the players fighting.
-- Power is additive, so a strong player joining a weak fight adds a lot and a
-- beginner joining a strong fight adds little.
function EncounterScaling.compute(totalPower: number): (number, number)
	local extra = math.max(0, totalPower - 1)
	local healthMult = math.min(Rules.MaxHealthMult, 1 + Rules.HealthPerPower * extra ^ Rules.HealthExponent)
	local damageMult = math.min(Rules.MaxDamageMult, 1 + Rules.DamagePerPower * extra ^ Rules.DamageExponent)
	return healthMult, damageMult
end

-- Health this boss would have against `player` alone: the same formula as the
-- arena (compute on that player's power), applied to the base health the same
-- way Boss:SetScale does. Normalises contribution facts (Phase 2 contract 4.4):
-- killing a boss alone is worth about 1.0 at any power.
function EncounterScaling.soloHealth(baseHealth: number, player: Player?): number
	local healthMult = EncounterScaling.compute(EncounterScaling.getPlayerPower(player))
	return math.max(1, math.floor(baseHealth * healthMult))
end

return EncounterScaling
