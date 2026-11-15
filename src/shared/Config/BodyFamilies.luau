--!strict
-- Body families. The rig of each family is the Model at ServerStorage.Rigs.<familyId>
-- (created in Studio, not managed by Rojo); without it a default R15 placeholder is used.
-- accessoryScale: size/offset multiplier for item accessories (Config/Accessories).
-- animations: used only when the rig has no "Animate" object with its own animations.

-- Roblox's default R15 animations (work on any standard R15 rig).
local R15_DEFAULT_ANIMATIONS = {
	idle = "rbxassetid://507766388",
	walk = "rbxassetid://507777826",
}

return {
	-- order: position in the creation UI. unlocked = false hides the body from use
	-- (the server rejects it); both are free during development.
	HumanoidAgile = { name = "Humanoid Agile", order = 1, unlocked = true, healthMult = 1, damageMult = 1, speedMult = 1.15, accessoryScale = 1, animations = R15_DEFAULT_ANIMATIONS },
	-- Provisional: same multipliers as Agile so the Titan model does not change the
	-- current balance (planned identity: more health/damage, slower).
	HumanoidTitan = { name = "Humanoid Titan", order = 2, unlocked = true, healthMult = 1, damageMult = 1, speedMult = 1.15, accessoryScale = 1.6, animations = R15_DEFAULT_ANIMATIONS },
}
