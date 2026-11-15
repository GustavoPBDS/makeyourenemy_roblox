-- Behaviour "Projectile": a shot that flies in a straight line and hits the boss
-- once if its path crosses it. The server simulates the path; clients only draw it.
-- Reads from the definition: damage, range, speed, radius.
local CombatService = require(script.Parent.Parent.CombatService)

return function(player: Player, boss, def, origin: Vector3, direction: Vector3)
	CombatService.sendFxAll("Projectile", origin, direction, def.speed, def.range, def.radius)
	task.spawn(function()
		local position, travelled = origin, 0
		while travelled < def.range do
			local step = math.min(def.speed * task.wait(), def.range - travelled)
			local nextPosition = position + direction * step
			if CombatService.pathHitsBoss(boss, position, nextPosition, def.radius) then
				CombatService.damageBoss(player, boss, def.damage, def)
				return
			end
			position = nextPosition
			travelled += step
		end
	end)
end
