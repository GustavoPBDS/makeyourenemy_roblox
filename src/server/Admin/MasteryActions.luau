-- Owner administration: Elemental Mastery of the running track (with DevMode the
-- test track, mastery.test; without it the official one, only when enabled).
-- The rules stay in MasteryService: MXP respects the reserve cap and the gate,
-- and only an open, available proof whose requirements are met can be completed.
-- One action per element, so the panel needs no new kind of value.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mastery = require(ReplicatedStorage.Shared.Config.Mastery)
local MasteryService = require(script.Parent.Parent.MasteryService)

local MAX_GRANT = Mastery.Curve.Anchors[#Mastery.Curve.Anchors].total

local function summaryAll(player: Player): string
	local parts = {}
	for _, element in Mastery.Elements do
		table.insert(parts, `{element} {MasteryService.getLevel(player, element)}`)
	end
	return table.concat(parts, ", ")
end

local actions = {}
for _, element in Mastery.Elements do
	table.insert(actions, {
		name = `AddMasteryXp{element}`,
		label = `Add {element} Mastery XP`,
		arg = { kind = "number", min = 1, max = MAX_GRANT },
		persistent = true,
		run = function(context)
			local before = MasteryService.adminSummary(context.target, element)
			local ok, reason = MasteryService.adminGrant(context.target, element, context.value)
			return ok, reason, before, MasteryService.adminSummary(context.target, element)
		end,
	})
	table.insert(actions, {
		name = `CompleteMasteryProof{element}`,
		label = `Complete open {element} proof`,
		persistent = true,
		run = function(context)
			local before = MasteryService.adminSummary(context.target, element)
			local ok, reason = MasteryService.adminCompleteProof(context.target, element)
			return ok, reason, before, MasteryService.adminSummary(context.target, element)
		end,
	})
end
table.insert(actions, {
	name = "ResetMastery",
	label = "Reset Mastery (running track)",
	destructive = true,
	persistent = true,
	run = function(context)
		local before = summaryAll(context.target)
		local ok, reason = MasteryService.adminReset(context.target)
		return ok, reason, before, summaryAll(context.target)
	end,
})

return {
	category = "Mastery",
	actions = actions,
}
