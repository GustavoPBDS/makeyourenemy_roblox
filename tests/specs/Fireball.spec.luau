-- Fireball, the first official skill: owned by every player without anything
-- saved, and the "ExplosiveProjectile" behaviour with its burn, through the real
-- remotes. Everything here is the server's side; what clients draw is not tested.
return function(T)
	local V3 = T.Vector3.new
	local TO_BOSS = V3(-1, 0, 0)

	-- p1 and p2 fight the boss, `distance` studs from it on +X, Fireball on Z.
	-- p3 stays at the hub. Criticals are off unless a test forces them.
	local function fight(distance: number?)
		local env = T.env()
		env.random.force = 0.99
		env.boot({ ai = false })
		local players = { env.addPlayer(1), env.addPlayer(2), env.addPlayer(3) }
		for _, player in players do
			env.equip(player, 1, "Fireball")
		end
		assert(env.summon(players[1]).ok)
		env.pressGate(players[2])
		local model = env.bossModels()[1]
		local f = {
			env = env,
			p = players,
			model = model,
			humanoid = model.Humanoid,
			bossPosition = model.PrimaryPart.Position,
			def = env.shared("Config.Abilities").Fireball,
			Status = env.server("StatusEffects"),
			Progression = env.server("ProgressionService"),
		}
		env.arenaBoss(players[1]).config.maxHealth = 1e5 -- outlives every test (applied by the next scaling pass)
		-- Damage is counted from the official announcement, not from the health bar:
		-- the arena rescales the boss's life whenever the participants change.
		f.dealt = 0
		env.server("GameEvents").on("DamageDealt", function(_, hit)
			f.dealt += hit.amount
		end)
		for index = 1, 2 do
			env.sturdy(players[index])
			env.place(players[index], f.bossPosition + V3(distance or 30, 0, 0))
		end
		env.advance(1.1) -- an arena tick: both are participants
		env.clearSent()
		return f
	end

	local function dealt(f): number
		return f.dealt
	end

	local function cast(f, player, direction: any?)
		f.env.fire("UseAbility", player, 1, direction or TO_BOSS)
	end

	-- Seconds from the key press until the sphere, thrown `distance` studs away, reaches the boss.
	local function flight(f, distance: number): number
		return f.def.castTime + (distance - f.def.spawnOffset - f.def.radius) / f.def.speed
	end

	local function sent(f, kind: string, player: any?)
		return f.env.sent("CombatFx", player or f.p[1], kind)
	end

	local function burnTotal(f): number
		return f.def.status.damage * (f.def.status.duration / f.def.status.interval)
	end

	---------------------------------------------------------------- ownership
	T.test("starter skill: every profile has Fireball, nothing is saved, no bonus, no grant", function()
		local env = T.env()
		env.GameConfig.DevMode = false -- a public server
		local store = env.dataStore()
		local old = env.server("Data.ProfileSchema").newDocument(0) -- a profile from before the skill existed
		old.currencies.coins = 70
		old.abilities = { unlocked = {}, loadout = { s1 = "Fireball" } }
		store.data.u_2 = old
		env.boot({ ai = false })
		local Progression, Stats, Skills = env.server("ProgressionService"), env.server("PlayerStatsService"), env.server("SkillService")
		local base = table.clone(env.shared("Config.PlayerStats").Base)

		for userId = 1, 2 do
			local player = env.addPlayer(userId)
			T.ok(Progression.hasAbility(player, "Fireball"), `player {userId} has it`)
			T.eq(player:GetAttribute("Skills"), "Fireball")
			T.eq(Progression.getUnlockedAbilities(player), {}, "not part of the saved collection")
			for stat, value in base do
				T.near(Stats.get(player)[stat], value, 1e-9, `no bonus on {stat}`)
			end
			for _, source in { "SkillQuest", "BossDrop", "Event" } do
				T.eq({ Progression.unlockAbility(player, "Fireball", source) }, { false, "AlreadyUnlocked" })
			end
			T.eq({ Progression.grantAbilityAsAdmin(player, "Fireball") }, { false, "AlreadyUnlocked" })
			T.eq({ Progression.removeAbility(player, "Fireball") }, { false, "NotOwned" }, "it cannot be taken away either")
			T.ok(Progression.hasAbility(player, "Fireball"))
		end

		local veteran = env.find("Players"):GetPlayerByUserId(2)
		T.eq(Skills.getLoadout(veteran), { "Fireball" }, "a saved slot works as soon as the profile loads")
		T.eq(env.server("PlayerDataService").getCoins(veteran), 70, "the old profile is untouched")
		local new = env.find("Players"):GetPlayerByUserId(1)
		env.equip(new, 2, "Fireball")
		T.eq(new:GetAttribute("Loadout"), ";Fireball;;")
		env.removePlayer(new)
		T.no(next(store.data.u_1.abilities.unlocked or {}), "owning it writes nothing")
		T.eq(store.data.u_1.abilities.loadout, { s2 = "Fireball" })
		T.eq(env.addPlayer(1):GetAttribute("Loadout"), ";Fireball;;", "the loadout survives a rejoin")
		T.eq(#env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- cast and hit
	T.test("cast, flight and burst: one sphere, one hit, at the time and place the server decides", function()
		local f = fight(30)
		cast(f, f.p[1])
		T.eq(#sent(f, "SkillCast"), 1)
		local announced = sent(f, "SkillCast")[1]
		T.eq({ announced[3], announced[4], announced[6] }, { "Fireball", f.p[1], f.def.castTime }, "skill, caster and cast time")
		T.eq(#sent(f, "SkillCast", f.p[3]), 1, "everyone on the server is told, to draw it")

		f.env.advance(f.def.castTime - 0.05)
		T.eq(#sent(f, "SkillProjectile"), 0, "still casting")
		f.env.advance(0.1)
		local thrown = sent(f, "SkillProjectile")
		T.eq(#thrown, 1)
		T.eq(thrown[1][2], announced[2], "same cast id")
		T.near((thrown[1][4] - (f.env.root(f.p[1]).Position + TO_BOSS * f.def.spawnOffset)).Magnitude, 0, 1e-6, "leaves from in front of the caster")

		f.env.advance(flight(f, 30) - f.def.castTime - 0.15)
		T.eq(dealt(f), 0, "in the air")
		f.env.advance(0.3)
		T.eq(dealt(f), f.def.damage, "the burst")
		local impact = sent(f, "SkillImpact")
		T.eq({ #impact, impact[1][2], impact[1][6] }, { 1, announced[2], "Hit" })
		T.ok((impact[1][4] - f.bossPosition).Magnitude <= f.def.radius + 1e-6, "bursts at the boss")

		f.env.advance(f.def.status.duration + 1)
		T.eq(dealt(f), f.def.damage + burnTotal(f), "impact plus the whole burn, nothing else")
		T.eq(#sent(f, "SkillImpact"), 1, "a sphere bursts once")
		T.eq(#f.env.takeErrors(), 0)
	end)

	T.test("spam and garbage: one cast per cooldown, whatever the client sends", function()
		local f = fight(20)
		for _ = 1, 30 do
			cast(f, f.p[1])
			f.env.fire("UseAbility", f.p[1], 1, V3(0 / 0, 0, 0))
			f.env.fire("UseAbility", f.p[1], "Fireball", TO_BOSS)
			f.env.advance(0.05)
		end
		f.env.advance(f.def.cooldown - 30 * 0.05 - 0.2)
		T.eq(#sent(f, "SkillCast"), 1)
		T.eq(dealt(f), f.def.damage + burnTotal(f))

		f.env.advance(0.3) -- the cooldown is over
		cast(f, f.p[1])
		f.env.advance(flight(f, 20) + 0.1)
		T.eq(#sent(f, "SkillCast"), 2)
		T.eq(dealt(f), 2 * f.def.damage + burnTotal(f) + 0, "second sphere hit; its burn has not ticked yet")
		T.eq(#f.env.takeErrors(), 0)
	end)

	T.test("aimed away it burns out at its range without bursting; outsiders hit nothing", function()
		local f = fight(30)
		cast(f, f.p[1], V3(1, 0, 0))
		f.env.advance(f.def.castTime + f.def.range / f.def.speed + 0.2)
		local impact = sent(f, "SkillImpact")
		T.eq({ #impact, impact[1][6] }, { 1, "Expired" })
		T.near((impact[1][4] - sent(f, "SkillProjectile")[1][4]).Magnitude, f.def.range, 1e-3, "exactly its range")
		T.eq(dealt(f), 0)

		-- p3 is at the hub: the cast plays, the sphere flies, nothing is hit.
		f.env.place(f.p[3], f.bossPosition + V3(15, 0, 0)) -- standing in the arena is not taking part in the fight
		cast(f, f.p[3])
		f.env.advance(flight(f, 15) + f.def.status.duration + 1)
		T.eq(#sent(f, "SkillCast", f.p[3]), 2)
		T.eq(dealt(f), 0)
		T.eq(#sent(f, "BossStatus"), 0)
	end)

	---------------------------------------------------------------- surfaces
	T.test("a solid surface stops the sphere: the burst there hits only what is within the blast radius", function()
		local f = fight(30)
		local wallX: number
		f.env.world.config.raycast = function(origin, direction)
			if origin.X > wallX and origin.X + direction.X <= wallX then
				local t = (origin.X - wallX) / -direction.X
				return { Position = origin + direction * t, Normal = V3(1, 0, 0) }
			end
			return nil
		end

		-- A wall half way: the boss behind it is safe.
		wallX = f.bossPosition.X + 15
		cast(f, f.p[1])
		f.env.advance(flight(f, 30) + 1)
		local impact = sent(f, "SkillImpact")[1]
		T.eq(impact[6], "Surface")
		T.near(impact[4].X, wallX, 1e-6)
		T.eq(impact[5], V3(1, 0, 0), "the surface normal goes to the clients")
		T.eq(dealt(f), 0)

		-- A wall right beside the boss, the sphere passing 5 studs to its side:
		-- too far for a direct hit, close enough for the explosion.
		f.env.advance(f.def.cooldown)
		f.env.clearSent()
		local side = (f.def.radius + f.def.blastRadius) / 2
		wallX = f.bossPosition.X
		f.env.place(f.p[1], f.bossPosition + V3(30, 0, side))
		cast(f, f.p[1])
		f.env.advance(flight(f, 30) + 0.3)
		T.eq(sent(f, "SkillImpact")[1][6], "Surface")
		T.eq(dealt(f), f.def.damage, "caught by the explosion")
		T.eq(#sent(f, "BossStatus"), 1, "and set on fire")

		-- Same throw without the wall: it flies past.
		f.env.advance(f.def.cooldown)
		local before = dealt(f)
		f.env.world.config.raycast = nil
		f.env.clearSent()
		cast(f, f.p[1])
		f.env.advance(f.def.castTime + f.def.range / f.def.speed + 0.2)
		T.eq({ sent(f, "SkillImpact")[1][6], dealt(f) - before }, { "Expired", 0 })

		-- Thrown with the hand against a wall: it bursts there, never beyond it.
		f.env.advance(f.def.cooldown)
		f.env.clearSent()
		wallX = f.env.root(f.p[1]).Position.X - 1
		f.env.world.config.raycast = function(origin, direction)
			if origin.X > wallX and origin.X + direction.X <= wallX then
				return { Position = V3(wallX, origin.Y, origin.Z), Normal = V3(1, 0, 0) }
			end
			return nil
		end
		cast(f, f.p[1])
		f.env.advance(f.def.castTime + 0.1)
		T.eq({ sent(f, "SkillImpact")[1][6], sent(f, "SkillImpact")[1][4].X }, { "Surface", wallX })
		T.eq(#f.env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- burn
	T.test("burn: fixed ticks through the official damage path, credited to the skill, never critical", function()
		local f = fight(20)
		local events = {}
		f.env.server("GameEvents").on("DamageDealt", function(player, hit)
			table.insert(events, { player, hit.amount, hit.ability })
		end)
		f.env.server("PlayerStatsService").setSource(f.p[1], "Test", { { stat = "Damage", kind = "flat", value = 0.5 } }) -- +50% damage
		f.env.random.force = 0 -- every roll is a critical

		cast(f, f.p[1])
		f.env.advance(flight(f, 20) + 0.1)
		local stats = f.env.server("PlayerStatsService").get(f.p[1])
		local impact = f.def.damage * 1.5 * (1 + stats.CritDamage)
		T.near(dealt(f), impact, 1e-6, "the burst uses Damage and criticals")
		T.eq({ sent(f, "BossStatus")[1][2], sent(f, "BossStatus")[1][3], sent(f, "BossStatus")[1][4] }, { f.model, "Burn", f.def.status.duration })
		T.ok(f.Status.has(f.model and f.env.arenaBoss(f.p[1]), f.p[1], "Burn"))

		local tick = f.def.status.damage * 1.5 -- Damage applies, criticals do not
		for count = 1, f.def.status.duration / f.def.status.interval do
			f.env.advance(f.def.status.interval)
			T.near(dealt(f), impact + count * tick, 1e-6, `tick {count}`)
		end
		f.env.advance(5)
		T.near(dealt(f), impact + burnTotal(f) * 1.5, 1e-6, "ends by itself")
		T.no(f.Status.has(f.env.arenaBoss(f.p[1]), f.p[1], "Burn"))

		T.eq(#events, 1 + f.def.status.duration / f.def.status.interval)
		for index, event in events do
			T.ok(event[1] == f.p[1] and event[3] == f.def, `damage event {index} is Fireball damage (quests)`)
		end
	end)

	T.test("burn: restarts instead of stacking, and each player's burn is their own", function()
		local f = fight(20)
		local boss = f.env.arenaBoss(f.p[1])
		local status = f.def.status
		cast(f, f.p[1])
		f.env.advance(flight(f, 20) + 0.1)
		f.env.advance(status.interval * 2) -- 2 ticks done
		T.eq(dealt(f), f.def.damage + 2 * status.damage)
		T.ok(f.Status.apply(boss, f.p[1], status, f.def), "hit again while burning")
		f.env.advance(status.duration + 1)
		T.eq(dealt(f), f.def.damage + 2 * status.damage + burnTotal(f), "the time restarts; there is still one burn")

		local before = dealt(f)
		f.env.advance(f.def.cooldown)
		cast(f, f.p[1])
		cast(f, f.p[2])
		f.env.advance(flight(f, 20) + status.duration + 1)
		T.eq(dealt(f) - before, 2 * (f.def.damage + burnTotal(f)), "two players, two bursts, two burns")
		local ids = {}
		for _, call in sent(f, "SkillCast") do
			ids[call[2]] = true
		end
		local count = 0
		for _ in ids do
			count += 1
		end
		T.eq(count, #sent(f, "SkillCast"), "every cast has its own id")
		local shares = f.model:GetAttribute("Shares")
		T.ok(string.find(shares, "1:", 1, true) and string.find(shares, "2:", 1, true), "both are credited: " .. tostring(shares))
	end)

	---------------------------------------------------------------- interruption
	T.test("death cancels the cast; whoever stops fighting deals nothing more", function()
		local f = fight(30)
		-- Dies while casting: nothing is thrown, the cooldown is spent.
		cast(f, f.p[1])
		f.env.advance(f.def.castTime / 2)
		f.env.kill(f.p[1])
		f.env.advance(flight(f, 30) + 1)
		T.eq({ #sent(f, "SkillCancel"), #sent(f, "SkillProjectile"), dealt(f) }, { 1, 0, 0 })
		T.eq(sent(f, "SkillCancel")[1][2], sent(f, "SkillCast")[1][2], "the cancelled cast is named")

		-- Dies with the sphere in the air: it bursts for show, without damage.
		cast(f, f.p[2])
		f.env.advance(f.def.castTime + 0.1)
		f.env.kill(f.p[2])
		f.env.advance(flight(f, 30) + 1)
		T.eq(#sent(f, "SkillImpact", f.p[3]), 1)
		T.eq(dealt(f), 0)
		T.eq(#sent(f, "BossStatus"), 0)
		T.eq(#f.env.takeErrors(), 0)
	end)

	T.test("burn ends when its owner dies and with the encounter; nothing is left running", function()
		local f = fight(20)
		local tasks = f.env.scheduler:pending()
		local status = f.def.status
		cast(f, f.p[1])
		f.env.advance(flight(f, 20) + 0.1 + status.interval)
		T.eq(dealt(f), f.def.damage + status.damage)
		f.env.kill(f.p[1])
		f.env.advance(status.duration + 1)
		T.eq(dealt(f), f.def.damage + status.damage, "no tick after death")

		-- The boss dies while burning: the burn ends with it.
		local boss = f.env.arenaBoss(f.p[2])
		cast(f, f.p[2])
		f.env.advance(flight(f, 20) + 0.1)
		T.ok(f.Status.has(boss, f.p[2], "Burn"))
		boss:TakeDamage(f.humanoid.Health, f.p[2])
		f.env.advance(status.duration + f.env.GameConfig.Arena.CleanupDelay + f.env.GameConfig.Boss.DespawnDelay + 2)
		T.no(f.Status.has(boss, f.p[2], "Burn"))
		T.eq(#f.env.bossModels(), 0)

		-- Thrown after the fight: harmless.
		f.env.advance(f.def.cooldown)
		cast(f, f.p[2])
		f.env.advance(f.def.castTime + f.def.range / f.def.speed + 1)
		T.ok(f.env.scheduler:pending() <= tasks, "no task left from casts, spheres or burns")
		T.eq(#f.env.takeErrors(), 0)
	end)
end
