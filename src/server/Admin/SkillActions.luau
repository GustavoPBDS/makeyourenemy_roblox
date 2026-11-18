-- Owner administration: the skill collection. Granting goes through the
-- administrative entry of ProgressionService (same guarantees as a normal
-- unlock, without source and requirements); removing through removeAbility,
-- which also drops the bonus and empties the slot. Quests are never touched here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Abilities = require(ReplicatedStorage.Shared.Config.Abilities)
local ProgressionService = require(script.Parent.Parent.ProgressionService)

local function count(player: Player): string
	return `{#ProgressionService.getUnlockedAbilities(player)} skills`
end

return {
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
