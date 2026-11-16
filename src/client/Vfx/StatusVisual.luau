-- Draws an effect that stays on a model for some time (a burn on a boss). One
-- visual per model and status: applying it again only extends the time, so
-- instances never pile up however many players apply it.
--
--   StatusVisual.apply(model, statusId, duration, build)
--   build(model, scope) -> update?      creates the effect; `update(remaining, duration)`
--                                       (optional) is called a few times per second, e.g. to
--                                       let the effect weaken as its time runs out
-- It ends when the time is over, when the model is destroyed, or when its
-- Humanoid dies, and always fades out instead of vanishing.
--
--   StatusVisual.clear(model, statusId?)   removes it at once, no fade (VFX Lab stop);
--                                          nil = every status visual on the model
local Scope = require(script.Parent.Scope)

local UPDATE_INTERVAL = 0.1

local StatusVisual = {}
local active: { [Model]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any

function StatusVisual.apply(model: Model, statusId: string, duration: number, build: (Model, any) -> ((number, number) -> ())?)
	local statuses = active[model]
	if not statuses then
		statuses = {}
		active[model] = statuses
	end
	local entry = statuses[statusId]
	if entry then
		entry.endsAt = math.max(entry.endsAt, os.clock() + duration)
		entry.duration = duration
		return
	end

	local scope = Scope.new()
	entry = { endsAt = os.clock() + duration, duration = duration, scope = scope }
	statuses[statusId] = entry
	local function finish()
		if statuses[statusId] == entry then
			statuses[statusId] = nil
		end
		scope:fade()
	end
	local update = build(model, scope)
	scope:add(model.Destroying:Connect(finish))
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		scope:add(humanoid.Died:Connect(finish))
	end
	scope:add(task.spawn(function()
		while true do
			local remaining = entry.endsAt - os.clock()
			if remaining <= 0 or not model.Parent then
				break
			end
			if update then
				update(remaining, entry.duration)
			end
			task.wait(UPDATE_INTERVAL)
		end
		finish()
	end))
end

function StatusVisual.clear(model: Model, statusId: string?)
	local statuses = active[model]
	if not statuses then
		return
	end
	for id, entry in table.clone(statuses) do
		if statusId == nil or id == statusId then
			statuses[id] = nil
			entry.scope:destroy()
		end
	end
end

return StatusVisual
