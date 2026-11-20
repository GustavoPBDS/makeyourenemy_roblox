-- Player combat through the real remotes: basic attack and abilities, with the
-- server-side validation, cooldowns and hit checks. BossAI is stubbed out.
return function(T)
	local V3 = T.Vector3.new

	-- One participant (p1) fighting a boss, plus an outsider (p2) at the hub.
	local function fight(bossHealth: number?)
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0 -- exact damage here; criticals are tested in Progression.spec
		if bossHealth then
			env.GameConfig.Boss.BaseHealth = bossHealth
		end
		env.boot({ ai = false })
		local p1, p2 = env.addPlayer(1), env.addPlayer(2)
		env.equip(p1, 1, "EnergyBlast") -- the test projectile, in slot 1 (key Z)
		env.equip(p2, 1, "EnergyBlast")
		assert(env.summon(p1).ok)
		local model = env.bossModels()[1]
		return {
			env = env,
			p1 = p1,
			p2 = p2,
			humanoid = model.Humanoid,
			bossPosition = model.PrimaryPart.Position,
			full = model.Humanoid.Health,
			combat = env.GameConfig.Combat,
			abilities = env.shared("Config.Abilities"),
			dash = env.GameConfig.Combat.Dash,
		}
	end

	local function dealt(f): number
		return f.full - f.humanoid.Health
	end

	T.test("basic attack: fixed server damage, in range only", function()
		local f = fight()
		f.env.place(f.p1, f.bossPosition + V3(f.combat.BasicRange + 2, 0, 0))
		f.env.fire("BasicAttack", f.p1)
		T.eq(dealt(f), 0, "out of range")

		f.env.advance(f.combat.BasicCooldown)
		f.env.place(f.p1, f.bossPosition + V3(f.combat.BasicRange - 1, 0, 0))
		f.env.fire("BasicAttack", f.p1)
		T.eq(dealt(f), f.combat.BasicDamage)
		local fx = f.env.sent("CombatFx", f.p1, "BossHit")
		T.eq(#fx, 1, "hit feedback goes to the attacker")
		T.eq(fx[1][3], f.combat.BasicDamage)
	end)

	T.test("basic attack: the cooldown is enforced on the server", function()
		local f = fight(1e9) -- the boss outlives the spam
		f.env.nextToBoss(f.p1)
		for _ = 1, 200 do -- a client ignoring its own cooldown
			f.env.fire("BasicAttack", f.p1)
		end
		T.eq(dealt(f), f.combat.BasicDamage, "one hit per cooldown, however many requests")

		local window = f.combat.BasicCooldown - f.combat.CooldownTolerance
		f.env.advance(window - 0.02)
		f.env.fire("BasicAttack", f.p1)
		T.eq(dealt(f), f.combat.BasicDamage, "still on cooldown")
		f.env.advance(0.04)
		f.env.fire("BasicAttack", f.p1)
		T.eq(dealt(f), f.combat.BasicDamage * 2, "accepted once the tolerated cooldown has passed")

		-- Sustained spam can never beat one hit per cooldown: the tolerance does not accumulate.
		local before, seconds = dealt(f), 30
		for _ = 1, seconds * 60 do
			f.env.advance(1 / 60)
			f.env.fire("BasicAttack", f.p1)
		end
		local maxHits = math.floor((seconds + f.combat.CooldownTolerance) / f.combat.BasicCooldown) + 1
		T.ok(dealt(f) - before <= maxHits * f.combat.BasicDamage, "spam exceeded the server-side rate")
	end)

	T.test("basic attack: dead players and non-participants deal nothing", function()
		local f = fight()
		f.env.nextToBoss(f.p1)
		f.env.kill(f.p1)
		f.env.fire("BasicAttack", f.p1)
		f.env.fire("BasicAttack", f.p2)
		T.eq(dealt(f), 0)
	end)

	T.test("abilities: malformed requests are rejected without side effects", function()
		local f = fight()
		f.env.nextToBoss(f.p1)
		f.abilities.Secret = table.clone(f.abilities.EnergyBlast) -- exists, but nobody has it
		f.env.clearSent()
		local toBoss = V3(-1, 0, 0)
		local bad = {
			{ nil, toBoss },
			{ 42, toBoss },
			{ {}, toBoss },
			{ "NoSuchAbility", toBoss },
			{ "Secret", toBoss },
			{ "EnergyBlast", toBoss }, -- naming a skill is never accepted: only "Dash" or a slot number
			{ 2, toBoss }, -- empty slot
			{ 3, toBoss }, -- slot locked at this level
			{ 0, toBoss },
			{ 1.5, toBoss },
			{ 99, toBoss },
			{ -1, toBoss },
			{ 1, nil },
			{ 1, "north" },
			{ 1, { X = 1, Y = 0, Z = 0 } },
			{ 1, V3(0, 0, 0) },
			{ 1, V3(0, 5, 0) }, -- straight up: no horizontal direction
			{ 1, V3(0 / 0, 0, 0) },
			{ 1, V3(math.huge, 0, 0) },
			{ 1, V3(1e30, 0, 1e30) },
		}
		for _, args in bad do
			f.env.fire("UseAbility", f.p1, args[1], args[2])
		end
		f.env.advance(3)
		T.eq(dealt(f), 0, "no damage from rejected requests")
		T.eq(#f.env.sent("CombatFx"), 0, "no effect was broadcast")

		f.env.fire("UseAbility", f.p1, 1, toBoss) -- rejections did not burn the cooldown
		f.env.advance(1)
		T.eq(dealt(f), f.abilities.EnergyBlast.damage)
	end)

	T.test("projectile: hits once along its path, travels at its speed, misses when aimed away", function()
		local f = fight()
		local def = f.abilities.EnergyBlast
		local distance = 40
		f.env.place(f.p1, f.bossPosition + V3(distance, 0, 0))

		f.env.fire("UseAbility", f.p1, 1, V3(1, 0, 0)) -- away from the boss
		f.env.advance(def.range / def.speed + 0.5)
		T.eq(dealt(f), 0, "aimed away")

		f.env.advance(def.cooldown)
		f.env.fire("UseAbility", f.p1, 1, V3(-25, 3, 0)) -- any length, any height: normalised flat
		local travel = (distance - def.radius) / def.speed
		f.env.advance(travel - 0.1)
		T.eq(dealt(f), 0, "still in flight")
		f.env.advance(0.3)
		T.eq(dealt(f), def.damage, "hit")
		f.env.advance(2)
		T.eq(dealt(f), def.damage, "a projectile hits once")
	end)

	T.test("abilities: cooldown is per ability and enforced on the server", function()
		local f = fight()
		local blast, dash = f.abilities.EnergyBlast, f.dash
		f.env.place(f.p1, f.bossPosition + V3(10, 0, 0))
		local toBoss = V3(-1, 0, 0)
		for _ = 1, 50 do
			f.env.fire("UseAbility", f.p1, 1, toBoss)
		end
		f.env.fire("UseAbility", f.p1, "Dash", toBoss) -- a different ability is not blocked
		f.env.advance(1)
		T.eq(dealt(f), blast.damage + dash.damage)

		f.env.advance(blast.cooldown - f.combat.CooldownTolerance - 1.05)
		f.env.fire("UseAbility", f.p1, 1, toBoss)
		f.env.advance(1)
		T.eq(dealt(f), blast.damage + dash.damage, "Energy Blast still on cooldown")
	end)

	T.test("dash: damage lands after the dash, only if the path crosses the boss and the player lives", function()
		local f = fight()
		local def = f.dash
		f.env.place(f.p1, f.bossPosition + V3(def.distance - 2, 0, 0))

		f.env.fire("UseAbility", f.p1, "Dash", V3(0, 0, 1)) -- sideways
		f.env.advance(def.duration + 0.1)
		T.eq(dealt(f), 0, "path does not cross the boss")
		T.eq(#f.env.sent("CombatFx", f.p1, "Dash"), 1, "the client is still told to move")

		f.env.advance(def.cooldown)
		f.env.fire("UseAbility", f.p1, "Dash", V3(-1, 0, 0))
		T.eq(dealt(f), 0, "not before the dash ends")
		f.env.advance(def.duration + 0.05)
		T.eq(dealt(f), def.damage)

		f.env.advance(def.cooldown)
		f.env.fire("UseAbility", f.p1, "Dash", V3(-1, 0, 0))
		f.env.kill(f.p1) -- died mid-dash
		f.env.advance(def.duration + 0.05)
		T.eq(dealt(f), def.damage, "a dead player's dash deals nothing")
	end)

	T.test("abilities outside the arena are harmless", function()
		local f = fight()
		f.env.fire("UseAbility", f.p2, 1, V3(0, 0, 1))
		f.env.fire("UseAbility", f.p2, "Dash", V3(0, 0, 1))
		f.env.advance(3)
		T.eq(dealt(f), 0)
	end)
end
