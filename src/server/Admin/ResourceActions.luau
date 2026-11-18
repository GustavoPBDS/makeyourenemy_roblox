-- Owner administration: stackable resources (Reforge Crystal...). One "Give" and
-- one "Take" per resource of Config/Resources, through ResourceService only, so
-- an amount can never be negative or not a whole number. Phase 1 source of the
-- Reforge Crystal for tests (Game Design V2, D10).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Resources = require(ReplicatedStorage.Shared.Config.Resources)
local ResourceService = require(script.Parent.Parent.ResourceService)
local AdminConfig = require(script.Parent.AdminConfig)

local ids = {}
for resourceId in Resources.Definitions do
	table.insert(ids, resourceId)
end
table.sort(ids)

local actions = {}
for _, resourceId in ids do
	local name = Resources.Definitions[resourceId].name
	table.insert(actions, {
		name = "Give" .. resourceId,
		label = "Give " .. name,
		arg = { kind = "number", min = 1, max = AdminConfig.MaxAmount },
		persistent = true,
		run = function(context)
			local before = ResourceService.get(context.target, resourceId)
			local ok, reason = ResourceService.grant(context.target, resourceId, context.value, "Admin")
			return ok, reason, before, ResourceService.get(context.target, resourceId)
		end,
	})
	table.insert(actions, {
		name = "Take" .. resourceId,
		label = "Take " .. name,
		arg = { kind = "number", min = 1, max = AdminConfig.MaxAmount },
		destructive = true,
		persistent = true,
		run = function(context)
			local before = ResourceService.get(context.target, resourceId)
			local ok, reason = ResourceService.spend(context.target, resourceId, context.value)
			return ok, reason, before, ResourceService.get(context.target, resourceId)
		end,
	})
end

return {
	category = "Resources",
	actions = actions,
}
