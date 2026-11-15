--!strict
-- Boss abilities, keyed by the `abilityId` of power items (Config/Items).
-- Items whose abilityId is not listed here simply grant no boss ability yet.
--
-- kind = "Circle": area of `radius`, centered on the player (anchor "Target")
--                  or on the boss (anchor "Self") at cast time.
-- kind = "Line":   strip of `length` x `width` from the boss toward the player.
-- kind = "Barrage": `count` circles of `radius`, one every `interval` seconds.
--                  The first lands on the player, the rest up to `spread` studs
--                  around them. Each has its own `windup` and can hit separately.
-- burstHeight (optional, visual): the area erupts into a pillar on impact.
-- The area is locked when the windup starts, so the player can walk out of it.
-- minRange/maxRange: boss-to-player distance at which the AI may choose it.
-- damageMult multiplies the boss ATK.
export type BossAbility = {
	name: string,
	element: string,
	kind: string,
	anchor: string?,
	radius: number?,
	length: number?,
	width: number?,
	count: number?,
	interval: number?,
	spread: number?,
	burstHeight: number?,
	minRange: number,
	maxRange: number,
	cooldown: number,
	windup: number,
	damageMult: number,
}

local BossAbilities: { [string]: BossAbility } = {
	FireBurst = { name = "Fire Burst", element = "Fire", kind = "Circle", anchor = "Target", radius = 7, minRange = 8, maxRange = 45, cooldown = 6, windup = 0.9, damageMult = 1.2 },
	WaterWave = { name = "Water Wave", element = "Water", kind = "Line", length = 30, width = 9, minRange = 0, maxRange = 26, cooldown = 7, windup = 0.8, damageMult = 1 },
	WindSlash = { name = "Wind Slash", element = "Wind", kind = "Line", length = 22, width = 5, minRange = 0, maxRange = 18, cooldown = 4, windup = 0.5, damageMult = 0.7 },
	EarthSlam = { name = "Earth Slam", element = "Earth", kind = "Circle", anchor = "Self", radius = 12, minRange = 0, maxRange = 10, cooldown = 8, windup = 1.1, damageMult = 1.5 },
	LightBeam = { name = "Light Beam", element = "Light", kind = "Line", length = 55, width = 3, minRange = 10, maxRange = 50, cooldown = 7, windup = 1, damageMult = 1.3 },
	MagmaEruption = { name = "Magma Eruption", element = "Fire", kind = "Circle", anchor = "Target", radius = 10, minRange = 0, maxRange = 40, cooldown = 10, windup = 1.3, damageMult = 1.8, burstHeight = 18 },
	StormCall = { name = "Storm Call", element = "Wind", kind = "Barrage", radius = 4, count = 5, interval = 0.4, spread = 11, minRange = 0, maxRange = 45, cooldown = 11, windup = 0.9, damageMult = 0.7, burstHeight = 30 },
	ShadowBite = { name = "Shadow Bite", element = "Darkness", kind = "Circle", anchor = "Target", radius = 5, minRange = 0, maxRange = 30, cooldown = 5, windup = 0.6, damageMult = 1 },
}

return BossAbilities
