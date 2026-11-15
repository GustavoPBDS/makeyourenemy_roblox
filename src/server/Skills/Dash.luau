-- Behaviour "Dash": the owning client moves the character; the server decides the
-- hit along the dash path and applies it when the dash ends, if the player lives.
-- Reads from the definition: damage, distance, duration, radius.
local CombatService = require(script.Parent.Parent.CombatService)

return function(player: Player, boss, def, origin: Vector3, direction: Vector3)
	CombatService.sendFx(player, "Dash", direction, def.distance, def.duration)
	if CombatService.pathHitsBoss(boss, origin, origin + direction * def.distance, def.radius) then
		task.delay(def.duration, function()
			if CombatService.getAliveRoot(player) then
				CombatService.damageBoss(player, boss, def.damage, def)
			end
		end)
	end
end
