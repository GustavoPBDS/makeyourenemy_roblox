-- Owner administration: the skill collection. Granting goes through the
-- administrative entry of ProgressionService (same guarantees as a normal
-- unlock, without source and requirements, and the same single substat roll);
-- removing through removeAbility, which also drops the bonuses and empties the
-- slot (the roll stays saved). Clearing the Passive Loadout goes through
-- SkillService; clearing a pending reroll through RerollService (the cost is
-- never given back). Quests are never touched here.
-- In DevMode only, one more action gives the test skills of the six rarities
-- (Game Design V2 §20 D5); it does not exist in a public build.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ProgressionService = require(script.Parent.Parent.ProgressionService)
local SkillService = require(script.Parent.Parent.SkillService)
local RerollService = require(script.Parent.Parent.RerollService)

local function count(player: Player): string
	return `{#ProgressionService.getUnlockedAbilities(player)} skills`
end

local function passiveCount(player: Player): string
	local total = 0
	for _ in SkillService.getPassives(player) do
		total += 1
	end
	return `{total} passive skills`
end

local group = {
	category = "Skills",
	actions = {
		{
			name = "GrantSkill",
			label = "Grant skill",
			arg = { kind = "skill" },
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local before = count(context.target)
				local ok, reason = ProgressionService.grantAbilityAsAdmin(context.target, context.value)
				return ok, reason, before, count(context.target)
			end,
		},
		{
			name = "RemoveSkill",
			label = "Remove skill",
			arg = { kind = "skill" },
			destructive = true,
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local before = count(context.target)
				local ok, reason = ProgressionService.removeAbility(context.target, context.value)
				return ok, reason, before, count(context.target)
			end,
		},
		{
			-- Empties the Passive Loadout; every skill stays owned.
			name = "ClearPassives",
			label = "Clear passive skills",
			destructive = true,
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local before = passiveCount(context.target)
				local ok = SkillService.clearPassivesAsAdmin(context.target)
				return ok, if ok then nil else "NotReady", before, passiveCount(context.target)
			end,
		},
		{
			-- Removes the visible pending reroll (usable or not) without refund:
			-- restores test profiles and frees an unusable pending (contract 9.1).
			name = "ClearPendingReroll",
			label = "Clear pending reroll",
			destructive = true,
			persistent = true,
			run = function(context)
				local before = `{#RerollService.describe(context.target)} pending rerolls`
				local ok, result = RerollService.clearPendingAsAdmin(context.target)
				return ok, if ok then nil else result :: string, before, `{#RerollService.describe(context.target)} pending rerolls`
			end,
		},
		{
			-- Official skills only: test content is never collected.
			name = "GrantAllSkills",
			label = "Grant all official skills",
			blockedInCombat = true,
			persistent = true,
			run = function(context)
				local before = count(context.target)
				local ids = {}
				for abilityId, definition in Abilities do
					-- Same list as the panel's options: starter skills are everyone's, test content is never collected.
					if not definition.provisional and not definition.starter then
						table.insert(ids, abilityId)
					end
				end
				table.sort(ids)
				local granted = 0
				for _, abilityId in ids do
					if ProgressionService.grantAbilityAsAdmin(context.target, abilityId) then
						granted += 1
					end
				end
				if granted == 0 then
					return false, if #ids == 0 then "NoOfficialSkills" else "AlreadyUnlocked", before, before
				end
				return true, nil, before, count(context.target)
			end,
		},
	},
}

if GameConfig.DevMode then
	table.insert(group.actions, {
		name = "GrantTestSkills",
		label = "Grant substat test skills (DevMode)",
		blockedInCombat = true,
		persistent = true,
		run = function(context)
			local before = count(context.target)
			local granted, reason = ProgressionService.grantTestSkillsAsAdmin(context.target)
			return granted > 0, reason, before, `{before}, {granted} test skills given`
		end,
	})
end

return group
