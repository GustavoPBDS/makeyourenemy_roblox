-- Damage number over the local player when hit.
-- ctx: root (the player's HumanoidRootPart), damage (number)
local Helpers = require(script.Parent.Parent.Helpers)

local DAMAGE_TAKEN_COLOR = Color3.fromRGB(255, 70, 70)

return {
	id = "PlayerHit",
	name = "Player hit feedback",
	version = "v1",
	components = { "Popup" },
	duration = Helpers.POPUP_TIME,
	supportsTimeScale = true,
	play = function(ctx)
		if not ctx.root then
			return nil, 0
		end
		local created = {}
		if Helpers.wants(ctx, "Popup") then
			table.insert(created, Helpers.popup(ctx, ctx.root, `-{ctx.damage or 0}`, DAMAGE_TAKEN_COLOR))
		end
		return Helpers.stopper(created), Helpers.POPUP_TIME / ctx.timeScale
	end,
}
