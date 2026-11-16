-- Feedback when the boss takes a hit: glow flash and a damage number.
-- ctx: model (boss Model with PrimaryPart and the ElementGlow Highlight), damage (number), critical (boolean?)
local TweenService = game:GetService("TweenService")

local Helpers = require(script.Parent.Parent.Helpers)

local FLASH_TIME = 0.25
local GLOW_REST_TRANSPARENCY = 0.6 -- matches the server-side ElementGlow
local DAMAGE_DEALT_COLOR = Color3.fromRGB(255, 240, 120)

return {
	id = "BossHit",
	name = "Boss hit feedback",
	version = "v1",
	components = { "Flash", "Popup" },
	phases = { { name = "Impact", at = 0 }, { name = "Dissipate", at = FLASH_TIME } },
	duration = Helpers.POPUP_TIME,
	supportsTimeScale = true,
	play = function(ctx)
		local model = ctx.model
		local root = model and model.PrimaryPart
		if not model or not root then
			return nil, 0
		end
		local created = {}
		if Helpers.wants(ctx, "Flash") then
			local glow = Helpers.getGlow(model)
			if glow then
				glow.FillTransparency = 0
				TweenService:Create(glow, TweenInfo.new(FLASH_TIME / ctx.timeScale), { FillTransparency = GLOW_REST_TRANSPARENCY }):Play()
			end
		end
		if Helpers.wants(ctx, "Popup") then
			table.insert(created, Helpers.popup(ctx, root, `-{ctx.damage or 0}`, DAMAGE_DEALT_COLOR))
		end
		return Helpers.stopper(created), Helpers.POPUP_TIME / ctx.timeScale
	end,
}
