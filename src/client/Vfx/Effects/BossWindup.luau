-- Telegraph of the boss's basic attack: a "!" and a red glow until the hit lands.
-- ctx: model (boss Model), windup (seconds)
local Helpers = require(script.Parent.Parent.Helpers)

local WARNING_COLOR = Color3.fromRGB(255, 60, 60)

return {
	id = "BossWindup",
	name = "Boss attack telegraph",
	version = "v1",
	components = { "Popup", "Glow" },
	phases = { { name = "Windup", at = 0 } },
	duration = 0.4,
	supportsTimeScale = true,
	play = function(ctx)
		local model = ctx.model
		local root = model and model.PrimaryPart
		if not model or not root then
			return nil, 0
		end
		local windup = (ctx.windup or 0.4) / ctx.timeScale
		local created = {}
		if Helpers.wants(ctx, "Popup") then
			table.insert(created, Helpers.popup(ctx, root, "!", WARNING_COLOR))
		end
		local glow = if Helpers.wants(ctx, "Glow") then Helpers.getGlow(model) else nil
		local restColor = glow and glow.OutlineColor -- outline keeps the element color
		local restored = false
		local function restore()
			if glow and not restored and glow.Parent then
				restored = true
				glow.FillColor = restColor
			end
		end
		if glow then
			glow.FillColor = WARNING_COLOR
			task.delay(windup, restore)
		end
		local stopCreated = Helpers.stopper(created)
		return function()
			restore()
			stopCreated()
		end, math.max(windup, Helpers.POPUP_TIME / ctx.timeScale)
	end,
}
