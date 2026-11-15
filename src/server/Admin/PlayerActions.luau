-- Owner administration: the character of the selected player, and saving.
-- Teleports go through ArenaService.moveOut, which never grants arena access
-- (and removes it): the Boss Gate stays the only way into a fight.
local ArenaService = require(script.Parent.Parent.ArenaService)
local CombatService = require(script.Parent.Parent.CombatService)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local AdminConfig = require(script.Parent.AdminConfig)

local ARRIVAL_OFFSET = Vector3.new(4, 0, 0) -- beside the player, not inside

local function moved(ok: boolean): (boolean, string?)
	return ok, if ok then nil else "NoCharacter"
end

return {
	category = "Player",
	actions = {
		{
			name = "Heal",
			label = "Heal",
			run = function(context)
				local root = CombatService.getAliveRoot(context.target)
				local humanoid = root and (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
				if not humanoid then
					return false, "NoCharacter"
				end
				local before = humanoid.Health
				humanoid.Health = humanoid.MaxHealth
				return true, nil, math.floor(before), math.floor(humanoid.Health)
			end,
		},
		{
			name = "TeleportToHub",
			label = "Teleport to HUB",
			run = function(context)
				return moved(ArenaService.moveOut(context.target, "Hub"))
			end,
		},
		{
			name = "TeleportToGate",
			label = "Teleport near the Boss Gate",
			run = function(context)
				return moved(ArenaService.moveOut(context.target, "Gate"))
			end,
		},
		{
			-- Moves the OWNER. Standing in the arena this way is not taking part in the fight.
			name = "GoToPlayer",
			label = "Go to this player",
			run = function(context)
				local root = CombatService.getAliveRoot(context.target)
				if not root or context.target == context.admin then
					return false, if root then "InvalidTarget" else "NoCharacter"
				end
				return moved(ArenaService.moveOut(context.admin, root.Position + ARRIVAL_OFFSET))
			end,
		},
		{
			-- Changes above are applied in memory at once and saved shortly after.
			-- This waits until the DataStore confirms everything changed so far.
			name = "SaveNow",
			label = "Save now (wait for confirmation)",
			run = function(context)
				if not PlayerDataService.isPersistent(context.target) then
					return false, "SessionNotSaved"
				end
				local confirmed = PlayerDataService.flush(context.target, AdminConfig.SaveTimeout) -- yields
				return confirmed, if confirmed then nil else "SaveNotConfirmed", nil, if confirmed then "confirmed" else nil
			end,
		},
	},
}
