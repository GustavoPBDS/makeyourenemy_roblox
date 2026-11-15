-- Public arena through the real server (Main + ArenaService + Boss + rewards).
-- BossAI is stubbed out: these tests are about the arena rules, not the fight.
-- Internal state is private, so everything is checked through what players can
-- observe: ArenaEvent messages, player attributes, the boss model and rewards.
return function(T)
	local V3 = T.Vector3.new

	local function boot(playerCount: number, options: any?)
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0 -- exact damage here; criticals are tested in Progression.spec
		local bootOptions = options or {}
		if bootOptions.ai == nil then
			bootOptions.ai = false
		end
		env.boot(bootOptions)
		local players = {}
		for userId = 1, playerCount do
			players[userId] = env.addPlayer(userId)
			env.equip(players[userId], 1, "EnergyBlast") -- test projectile in slot 1 (saved with the profile)
		end
		return env, players, env.GameConfig.Arena
	end

	-- Last ArenaEvent sent to the player, as { kind, code, value }.
	local function lastEvent(env, player)
		local list = env.sent("ArenaEvent", player)
		local last = list[#list]
		return last and { last[1], last[2], last[3] }
	end

	local function rewards(env, player)
		return env.sent("Reward", player)
	end

	local function bossHealthFraction(env)
		local humanoid = env.bossModels()[1].Humanoid
		return humanoid.Health / humanoid.MaxHealth
	end

	-- Removes `fraction` of the boss's current max health in this player's name.
	local function deal(env, player, fraction: number)
		local boss = env.arenaBoss(player)
		assert(boss, "player is not a participant")
		boss:TakeDamage(boss.humanoid.MaxHealth * fraction, player)
	end

	---------------------------------------------------------------- gate, reservation, summon
	T.test("free arena: the gate reserves it and opens the creator", function()
		local env, p = boot(1)
		env.pressGate(p[1])
		T.eq(lastEvent(env, p[1]), { "OpenCreator" })
		T.eq(#env.bossModels(), 0)
		T.no(p[1]:GetAttribute("InArena"), "still in the forest while configuring")
	end)

	T.test("the gate ignores players who are too far, and repeated presses", function()
		local env, p, rules = boot(1)
		env.place(p[1], env.MAP.gate + V3(0, 0, rules.GateRange + 10))
		env.pressGate(p[1], true)
		T.no(lastEvent(env, p[1]), "out of range")

		env.advance(rules.ActionCooldown)
		env.pressGate(p[1])
		env.clearSent()
		env.pressGate(p[1]) -- inside ActionCooldown
		T.no(lastEvent(env, p[1]), "rate limited")
	end)

	T.test("only the reservation holder can summon, and only once", function()
		local env, p = boot(2)
		env.pressGate(p[1])
		T.eq(env.invoke("CreateBoss", p[2], "HumanoidAgile", { "TideOrb" }), { ok = false, reason = "NotReserved" })
		T.eq(#env.bossModels(), 0)

		local result = env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" })
		T.eq(result.ok, true)
		T.eq(#env.bossModels(), 1)
		T.eq(p[1]:GetAttribute("InArena"), true, "summoner was taken to the arena")
		T.ok(env.arenaBoss(p[1]), "summoner is a participant")

		env.advance(env.GameConfig.CreateBossCooldown)
		T.eq(env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" }).reason, "NotReserved")
		T.eq(#env.bossModels(), 1, "never a second boss")
	end)

	T.test("a rejected recipe keeps the reservation; unowned items are refused", function()
		local env, p = boot(1)
		env.pressGate(p[1])
		T.eq(env.invoke("CreateBoss", p[1], "HumanoidAgile", { "MagmaHeart" }).reason, "ItemNotOwned")
		env.advance(env.GameConfig.CreateBossCooldown / 2)
		T.eq(env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" }).reason, "TooFast")
		env.advance(env.GameConfig.CreateBossCooldown)
		T.eq(env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" }).ok, true)
	end)

	T.test("a missing arena is reported instead of reserving", function()
		local env, p = boot(1, { arena = false })
		env.pressGate(p[1])
		T.eq(lastEvent(env, p[1]), { "Notice", "ArenaMissing" })
		T.eq(env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" }).reason, "NotReserved")
	end)

	T.test("a boss that fails to spawn frees the arena and sends the summoner back", function()
		local env, p = boot(2)
		env.world.config.rigFails = true
		env.pressGate(p[1])
		env.pressGate(p[2]) -- waits in line
		local result = env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" })
		T.eq(result, { ok = false, reason = "SpawnFailed" })
		T.eq(#env.bossModels(), 0)
		T.no(p[1]:GetAttribute("InArena"), "summoner is back at the hub")
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" }, "the turn passed on")
	end)

	T.test("summoner leaving while the boss is being created neither breaks nor blocks the arena", function()
		local env, p, rules = boot(2)
		env.world.config.streamDelay = 1 -- the teleport yields
		env.world.config.rigDelay = 2 -- and so does building the rig
		env.pressGate(p[1])
		env.pressGate(p[2])
		local result
		env.scheduler.task.spawn(function()
			result = env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" })
		end)
		env.advance(0.5) -- STARTING
		T.eq(env.invoke("CreateBoss", p[2], "HumanoidAgile", { "TideOrb" }).reason, "NotReserved", "no second summon while one is starting")
		env.removePlayer(p[1])
		env.advance(5)
		T.eq(result.ok, true)
		T.eq(#env.bossModels(), 1, "the encounter started, with nobody in it")
		env.advance(rules.EmptyTimeout + rules.CleanupDelay + 2)
		T.eq(#env.bossModels(), 0, "cancelled by EmptyTimeout")
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" }, "the queue moved on")
	end)

	---------------------------------------------------------------- queue
	T.test("queue is FIFO, one entry per player, and positions are published", function()
		local env, p, rules = boot(4)
		env.pressGate(p[1])
		env.pressGate(p[2])
		env.pressGate(p[3])
		env.pressGate(p[4])
		T.eq(lastEvent(env, p[2]), { "Notice", "Queued" })
		T.eq({ p[1]:GetAttribute("QueuePosition"), p[2]:GetAttribute("QueuePosition"), p[3]:GetAttribute("QueuePosition"), p[4]:GetAttribute("QueuePosition") }, { 0, 1, 2, 3 })

		env.advance(rules.ActionCooldown)
		env.pressGate(p[3])
		T.eq(lastEvent(env, p[3]), { "Notice", "AlreadyQueued" })
		T.eq(p[3]:GetAttribute("QueuePosition"), 2, "asking twice does not move or duplicate")

		env.fire("ArenaAction", p[1], "CancelReservation")
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" })
		T.eq({ p[2]:GetAttribute("QueuePosition"), p[3]:GetAttribute("QueuePosition"), p[4]:GetAttribute("QueuePosition") }, { 0, 1, 2 })
		T.eq(env.invoke("CreateBoss", p[3], "HumanoidAgile", { "TideOrb" }).reason, "NotReserved", "no jumping the line")

		env.fire("ArenaAction", p[2], "CancelReservation")
		T.eq(lastEvent(env, p[3]), { "OpenCreator", "YourTurn" })
		T.eq(p[4]:GetAttribute("QueuePosition"), 1)
	end)

	T.test("an unused reservation expires and passes the turn", function()
		local env, p, rules = boot(2)
		env.pressGate(p[1])
		env.pressGate(p[2])
		env.advance(rules.ReserveTimeout - 1)
		T.eq(lastEvent(env, p[1]), { "OpenCreator" }, "still reserved")
		env.advance(1.1)
		T.eq(lastEvent(env, p[1]), { "ReservationEnded", "Expired" })
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" })
		T.eq(env.invoke("CreateBoss", p[1], "HumanoidAgile", { "TideOrb" }).reason, "NotReserved")
		-- The next holder gets a full window of their own (the old timer must not cut it short).
		env.advance(rules.ReserveTimeout - 1)
		T.eq(env.invoke("CreateBoss", p[2], "HumanoidAgile", { "TideOrb" }).ok, true)
	end)

	T.test("a cancelled reservation's timer never cuts the next holder short", function()
		local env, p, rules = boot(2)
		env.pressGate(p[1])
		env.pressGate(p[2])
		env.advance(rules.ReserveTimeout - 10)
		env.fire("ArenaAction", p[1], "CancelReservation") -- p2's window starts now
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" })
		env.advance(rules.ReserveTimeout - 5) -- p1's old timer fired long ago
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" }, "p2 still holds the reservation")
		T.eq(env.invoke("CreateBoss", p[2], "HumanoidAgile", { "TideOrb" }).ok, true)
	end)

	T.test("leaving the server gives up the reservation or the place in line", function()
		local env, p = boot(4)
		env.pressGate(p[1])
		env.pressGate(p[2])
		env.pressGate(p[3])
		env.pressGate(p[4])
		env.removePlayer(p[3]) -- was second in line
		T.eq(p[4]:GetAttribute("QueuePosition"), 2)
		env.removePlayer(p[1]) -- had the reservation
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" })
		T.eq(p[4]:GetAttribute("QueuePosition"), 1)
	end)

	T.test("HUD queue button: only inside the arena; toggles in and out of line", function()
		local env, p, rules = boot(2)
		env.fire("ArenaAction", p[2], "ToggleQueue")
		T.no(lastEvent(env, p[2]), "ignored outside the arena")

		T.eq(env.summon(p[1]).ok, true)
		env.advance(rules.ActionCooldown)
		env.pressGate(p[2])
		T.eq(lastEvent(env, p[2]), { "Notice", "JoinedBattle" })
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[2], "ToggleQueue")
		T.eq(lastEvent(env, p[2]), { "Notice", "Queued" })
		T.eq(p[2]:GetAttribute("QueuePosition"), 1)
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[2], "ToggleQueue")
		T.eq(lastEvent(env, p[2]), { "Notice", "LeftQueue" })
		T.eq(p[2]:GetAttribute("QueuePosition"), 0)
	end)

	---------------------------------------------------------------- participants and scaling
	T.test("joining through the gate makes a participant and rescales the boss, keeping its health %", function()
		local env, p, rules = boot(3)
		env.summon(p[1])
		local Scaling = env.server("EncounterScaling")
		local boss = env.arenaBoss(p[1])
		local base = boss.config.maxHealth
		T.eq(boss.humanoid.MaxHealth, base, "solo: unscaled")
		deal(env, p[1], 0.4)

		T.no(env.arenaBoss(p[2]), "not a participant before entering")
		env.pressGate(p[2])
		T.ok(env.arenaBoss(p[2]), "participant right after the teleport")
		local healthMult, damageMult = Scaling.compute(2)
		T.eq(boss.humanoid.MaxHealth, math.floor(base * healthMult), "scaled in the same step")
		T.near(bossHealthFraction(env), 0.6, 1e-6, "health % preserved")
		T.near(boss:GetDamage(), boss.config.damage * damageMult, 1e-9)

		-- Leaving does not shrink the boss until LeaveGrace has passed.
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[2], "ReturnToHub")
		T.no(p[2]:GetAttribute("InArena"))
		env.advance(rules.Scaling.LeaveGrace - 2)
		T.eq(boss.humanoid.MaxHealth, math.floor(base * healthMult), "still counted during the grace")
		env.advance(4)
		T.eq(boss.humanoid.MaxHealth, base, "back to solo scale")
		T.near(bossHealthFraction(env), 0.6, 1e-6)
	end)

	T.test("a participant who stops dealing damage counts less after IdleAfter", function()
		local env, p, rules = boot(2)
		env.summon(p[1])
		env.pressGate(p[2])
		local boss = env.arenaBoss(p[1])
		local Scaling = env.server("EncounterScaling")
		local scaling = rules.Scaling
		for _ = 1, scaling.IdleAfter + 5 do
			deal(env, p[1], 0.0001) -- p1 stays active; p2 never attacks
			env.advance(1)
		end
		T.eq(boss.humanoid.MaxHealth, math.floor(boss.config.maxHealth * (Scaling.compute(1 + scaling.IdleWeight))), "idle weight applied")
	end)

	T.test("only living players inside the arena can damage the boss", function()
		local env, p = boot(3)
		env.summon(p[1])
		env.nextToBoss(p[1])
		local humanoid = env.bossModels()[1].Humanoid
		local full = humanoid.Health

		env.fire("BasicAttack", p[2]) -- at the hub
		env.fire("UseAbility", p[2], 1, V3(0, 0, 1))
		env.advance(2)
		T.eq(humanoid.Health, full, "outsiders deal nothing")

		env.fire("BasicAttack", p[1], 99999, "extra", { damage = 1e9 }) -- client-supplied values are ignored
		T.eq(humanoid.Health, full - env.GameConfig.Combat.BasicDamage)

		env.place(p[1], env.MAP.hub + V3(0, 3, 0)) -- walked out; the tick notices within TickInterval
		env.advance(env.GameConfig.Arena.TickInterval + 0.1)
		env.fire("BasicAttack", p[1])
		T.eq(humanoid.Health, full - env.GameConfig.Combat.BasicDamage, "no damage from outside")
	end)

	T.test("ReturnToHub works only from the arena", function()
		local env, p, rules = boot(2)
		env.summon(p[1])
		local before = env.root(p[2]).Position
		env.fire("ArenaAction", p[2], "ReturnToHub")
		T.eq(env.root(p[2]).Position, before, "ignored outside the arena")

		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[1], "ReturnToHub")
		T.no(p[1]:GetAttribute("InArena"))
		T.near((env.root(p[1]).Position - env.MAP.hub).Magnitude, rules.TeleportLift, 2, "at the hub spawn")
	end)

	---------------------------------------------------------------- contribution and rewards
	T.test("victory rewards exactly once everyone with at least 5% of the damage", function()
		local env, p, rules = boot(4)
		env.summon(p[1])
		env.pressGate(p[2])
		env.pressGate(p[3])
		env.advance(1)
		deal(env, p[2], rules.RewardMinShare - 0.01) -- just under the bar
		deal(env, p[3], rules.RewardMinShare) -- exactly on it
		deal(env, p[1], 1) -- the rest (overkill is not counted)
		T.eq(#rewards(env, p[1]), 1)
		T.eq(#rewards(env, p[2]), 0, "below 5%: nothing")
		T.eq(#rewards(env, p[3]), 1, "exactly 5%: rewarded")
		T.eq(#rewards(env, p[4]), 0, "never fought")
		T.ok(rewards(env, p[1])[1][1].coins > 0)

		env.advance(60) -- despawn, cleanup and anything else that could grant again
		T.eq(#rewards(env, p[1]), 1, "still one reward")
		T.eq(#rewards(env, p[3]), 1)
		T.eq(#env.logs("REWARD_DUPLICATE_BLOCKED"), 0, "no second grant was even attempted")
	end)

	T.test("shares survive rescaling, leaving the arena, and add up to the whole boss", function()
		local env, p, rules = boot(3)
		env.summon(p[1])
		deal(env, p[1], 0.5) -- half of the solo boss
		env.pressGate(p[2]) -- boss grows, still at 50%
		env.pressGate(p[3])
		deal(env, p[2], 0.3)
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[2], "ReturnToHub") -- contributor watches from the hub
		env.advance(rules.Scaling.LeaveGrace + 2) -- boss shrinks again
		T.near(bossHealthFraction(env), 0.2, 1e-4, "health % untouched by scaling")

		env.advance(1) -- let the tick publish the shares
		local shares = env.bossModels()[1]:GetAttribute("Shares")
		T.eq(shares, "1:0.5000;2:0.3000", "replicated shares match the damage dealt")

		deal(env, p[3], 1)
		T.eq(#rewards(env, p[1]), 1)
		T.eq(#rewards(env, p[2]), 1, "rewarded at the hub")
		T.eq(#rewards(env, p[3]), 1)
	end)

	T.test("a contributor who left the server is skipped; one who rejoined is paid once", function()
		local env, p = boot(3)
		env.summon(p[1])
		env.pressGate(p[2])
		env.pressGate(p[3])
		deal(env, p[2], 0.3)
		deal(env, p[3], 0.3)
		env.removePlayer(p[2])
		env.removePlayer(p[3])
		local again = env.addPlayer(3) -- same UserId, new Player object
		deal(env, p[1], 1)
		T.eq(#rewards(env, p[1]), 1)
		T.eq(#rewards(env, again), 1, "share is kept per UserId")
		T.eq(#env.sent("Reward"), 2, "nobody else was paid")
	end)

	---------------------------------------------------------------- end of the encounter
	T.test("after a victory the body despawns, the arena frees up and the queue advances", function()
		local env, p, rules = boot(2)
		env.summon(p[1])
		env.pressGate(p[2]) -- joins the fight
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[2], "ToggleQueue") -- and asks for the next turn
		deal(env, p[1], 1)

		env.advance(rules.ActionCooldown)
		env.pressGate(p[1]) -- arena is cleaning up: goes to the line
		T.eq(lastEvent(env, p[1]), { "Notice", "Queued" })
		T.eq(#env.bossModels(), 1, "body still there")
		env.advance(env.GameConfig.Boss.DespawnDelay)
		T.eq(#env.bossModels(), 0)
		T.no(env.arenaBoss(p[2]), "nothing to attack during cleanup")

		env.advance(rules.CleanupDelay)
		T.eq(lastEvent(env, p[2]), { "OpenCreator", "YourTurn" }, "first in line gets the arena")
		T.eq(p[1]:GetAttribute("QueuePosition"), 1)
		T.eq(env.invoke("CreateBoss", p[2], "HumanoidAgile", { "GlowShard" }).ok, true)
		T.eq(#env.bossModels(), 1)
		T.eq(env.bossModels()[1]:GetAttribute("EncounterId"), 2)
	end)

	T.test("an arena left empty cancels the fight without rewards", function()
		local env, p, rules = boot(1)
		env.summon(p[1])
		deal(env, p[1], 0.9)
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[1], "ReturnToHub")
		env.advance(rules.EmptyTimeout - 2)
		T.eq(#env.bossModels(), 1, "still waiting for someone to come back")
		env.advance(4)
		T.eq(#env.bossModels(), 0)
		T.eq(#rewards(env, p[1]), 0)
		env.advance(rules.CleanupDelay)
		env.pressGate(p[1])
		T.eq(lastEvent(env, p[1]), { "OpenCreator" }, "arena is free again")
	end)

	T.test("a boss removed without being defeated ends the encounter with no reward", function()
		local env, p, rules = boot(1)
		env.summon(p[1])
		deal(env, p[1], 0.9)
		env.bossModels()[1]:Destroy() -- e.g. fell into the void
		env.advance(rules.CleanupDelay + 1)
		T.eq(#rewards(env, p[1]), 0)
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[1], "ToggleQueue") -- still standing in the arena: summon again
		T.eq(lastEvent(env, p[1]), { "OpenCreator" })
	end)

	---------------------------------------------------------------- death
	T.test("death in the arena: gate respawn, timed lockout, share kept", function()
		local env, p, rules = boot(2)
		env.summon(p[1])
		env.pressGate(p[2])
		deal(env, p[1], 0.5)
		env.kill(p[1])
		env.advance(1)
		T.ok(env.arenaBoss(p[2]), "the fight goes on for the survivor")

		env.respawn(p[1])
		env.advance(1)
		local expected = env.MAP.gate + rules.GateRespawnOffset
		T.near((env.root(p[1]).Position - expected).Magnitude, rules.TeleportLift, 0.5, "respawned by the forest gate")

		env.pressGate(p[1])
		local event = lastEvent(env, p[1])
		T.eq({ event[1], event[2] }, { "Notice", "ReturnWait" })
		T.ok(event[3] > 0 and event[3] <= rules.DeathReturnCooldown, "remaining seconds are reported")
		T.no(p[1]:GetAttribute("InArena"))

		env.advance(rules.DeathReturnCooldown)
		env.pressGate(p[1])
		T.eq(lastEvent(env, p[1]), { "Notice", "JoinedBattle" })
		deal(env, p[2], 1)
		T.eq(#rewards(env, p[1]), 1, "damage dealt before dying still counts")
	end)

	T.test("the lockout belongs to one fight and does not block the next", function()
		local env, p, rules = boot(2)
		env.summon(p[1])
		env.pressGate(p[2])
		env.kill(p[1])
		deal(env, p[2], 1) -- fight ends while p1 is locked out
		env.respawn(p[1])
		env.advance(rules.CleanupDelay + 1)
		env.pressGate(p[1])
		T.eq(lastEvent(env, p[1]), { "OpenCreator" }, "free to summon the next boss")
	end)

	T.test("a death outside the arena is not the arena's business", function()
		local env, p = boot(2)
		env.summon(p[1])
		env.kill(p[2]) -- at the hub
		env.respawn(p[2])
		env.advance(1)
		T.near((env.root(p[2]).Position - env.MAP.hub).Magnitude, 3, 0.5, "normal respawn")
		env.pressGate(p[2])
		T.eq(lastEvent(env, p[2]), { "Notice", "JoinedBattle" }, "no lockout")
	end)

	T.test("group defeat: nobody left alive ends the fight without rewards", function()
		local env, p, rules = boot(3)
		env.summon(p[1])
		env.pressGate(p[2])
		env.pressGate(p[3]) -- p3 will wait in line from the hub
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[3], "ToggleQueue")
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[3], "ReturnToHub")
		deal(env, p[1], 0.6)
		env.kill(p[1])
		env.advance(rules.WipeCheckDelay + 0.5)
		T.eq(#env.bossModels(), 1, "one survivor: no defeat yet")

		env.kill(p[2])
		env.advance(rules.WipeCheckDelay + 0.5)
		T.eq(#env.bossModels(), 0, "boss removed")
		T.eq(lastEvent(env, p[1]), { "Notice", "GroupDefeated" })
		T.eq(#env.sent("Reward"), 0)
		env.advance(rules.CleanupDelay)
		T.eq(lastEvent(env, p[3]), { "OpenCreator", "YourTurn" }, "the queue moves on after a defeat")
	end)

	---------------------------------------------------------------- authorised participation (MYE-001)
	-- The client controls where its character stands. These tests move characters
	-- straight into the arena, as a teleport exploit would.
	local function sneakIn(env, player)
		env.place(player, env.MAP.center + V3(8, 3, 8))
		env.advance(env.GameConfig.Arena.TickInterval + 0.1)
	end

	local function assertOutsider(env, player, humanoid, label: string)
		local health, maxHealth = humanoid.Health, humanoid.MaxHealth
		T.no(env.arenaBoss(player), label .. ": must not be a participant")
		T.no(player:GetAttribute("InArena"), label .. ": InArena must stay false")
		env.nextToBoss(player)
		env.advance(env.GameConfig.Arena.TickInterval + 0.1)
		env.fire("BasicAttack", player)
		env.fire("UseAbility", player, 1, V3(-1, 0, 0))
		env.advance(2)
		T.eq(humanoid.Health, health, label .. ": must not damage the boss")
		T.eq(humanoid.MaxHealth, maxHealth, label .. ": must not change the scaling")
	end

	T.test("standing in the arena without entering through the gate gives nothing", function()
		local env, p, rules = boot(2)
		env.summon(p[1])
		local humanoid = env.bossModels()[1].Humanoid
		sneakIn(env, p[2])
		assertOutsider(env, p[2], humanoid, "never admitted")
		env.fire("ArenaAction", p[2], "ToggleQueue")
		T.eq(p[2]:GetAttribute("QueuePosition") or 0, 0, "the arena-only queue button is refused")

		deal(env, p[1], 1)
		T.eq(#rewards(env, p[2]), 0, "no reward")
		T.eq(#rewards(env, p[1]), 1)

		-- The gate still admits them normally afterwards.
		env.advance(rules.CleanupDelay + 1)
		env.pressGate(p[2])
		T.eq(lastEvent(env, p[2]), { "OpenCreator" })
	end)

	T.test("the death lockout cannot be skipped by moving back into the arena", function()
		local env, p, rules = boot(2)
		env.summon(p[1])
		env.pressGate(p[2])
		local humanoid = env.bossModels()[1].Humanoid
		env.kill(p[2])
		env.advance(1)
		env.respawn(p[2])
		env.advance(1)
		local scaled = humanoid.MaxHealth
		sneakIn(env, p[2])
		assertOutsider(env, p[2], humanoid, "locked out")

		-- Waiting out the lockout inside the arena does not help either: only the gate admits.
		env.advance(rules.DeathReturnCooldown + rules.Scaling.LeaveGrace + 2)
		assertOutsider(env, p[2], humanoid, "lockout over, still not admitted")
		T.ok(humanoid.MaxHealth < scaled, "the dead player stopped counting for the scale")

		env.pressGate(p[2])
		T.eq(lastEvent(env, p[2]), { "Notice", "JoinedBattle" })
		T.ok(env.arenaBoss(p[2]), "legitimate return through the gate")
	end)

	T.test("reset, rejoining and ReturnToHub all end the admission; the lockout survives a rejoin", function()
		local env, p, rules = boot(3)
		env.summon(p[1])
		env.pressGate(p[2])
		env.pressGate(p[3])
		local humanoid = env.bossModels()[1].Humanoid

		-- p2 leaves the server while admitted and comes back as a new Player object.
		env.removePlayer(p[2])
		local rejoined = env.addPlayer(2)
		sneakIn(env, rejoined)
		assertOutsider(env, rejoined, humanoid, "rejoined")

		-- p3 dies (reset counts as a death), rejoins, and is still locked out at the gate.
		env.kill(p[3])
		env.advance(1)
		env.removePlayer(p[3])
		local dodger = env.addPlayer(3)
		sneakIn(env, dodger)
		assertOutsider(env, dodger, humanoid, "died then rejoined")
		env.pressGate(dodger)
		T.eq(lastEvent(env, dodger)[2], "ReturnWait", "the lockout is kept per UserId")

		-- p1 uses the HUD button and then moves back in by itself.
		env.advance(rules.ActionCooldown)
		env.fire("ArenaAction", p[1], "ReturnToHub")
		sneakIn(env, p[1])
		assertOutsider(env, p[1], humanoid, "left through ReturnToHub")
	end)

	T.test("a new character (reloaded without dying) is not admitted", function()
		local env, p = boot(2)
		env.summon(p[1])
		env.pressGate(p[2])
		local humanoid = env.bossModels()[1].Humanoid
		env.respawn(p[2]) -- character replaced while alive: no death, no lockout
		sneakIn(env, p[2])
		assertOutsider(env, p[2], humanoid, "new character")
		env.pressGate(p[2])
		T.eq(lastEvent(env, p[2]), { "Notice", "JoinedBattle" }, "the gate admits again at once")
	end)

	T.test("a death by someone who was never admitted creates no lockout", function()
		local env, p = boot(2)
		env.summon(p[1])
		sneakIn(env, p[2])
		env.kill(p[2])
		env.advance(1)
		env.respawn(p[2])
		env.advance(1)
		T.near((env.root(p[2]).Position - env.MAP.hub).Magnitude, 3, 0.5, "normal respawn at the hub")
		env.pressGate(p[2])
		T.eq(lastEvent(env, p[2]), { "Notice", "JoinedBattle" })
	end)

	---------------------------------------------------------------- data not loaded yet (MYE-002)
	T.test("a player whose data is still loading cannot reserve, queue or join; then everything works", function()
		local env, p, rules = boot(1)
		env.summon(p[1])
		env.dataStore().latency = 30
		local late = env.addPlayer(2)
		env.pressGate(late)
		T.eq(lastEvent(env, late), { "Notice", "DataLoading" })
		T.no(env.arenaBoss(late), "not taken to the fight")
		T.eq(late:GetAttribute("QueuePosition") or 0, 0)

		deal(env, p[1], 1) -- arena becomes free while the data is still loading
		env.advance(rules.CleanupDelay + 1)
		env.pressGate(late)
		T.eq(lastEvent(env, late), { "Notice", "DataLoading" }, "cannot reserve either")

		env.advance(30)
		env.pressGate(late)
		T.eq(lastEvent(env, late), { "OpenCreator" }, "normal once the profile exists")
		T.eq(env.invoke("CreateBoss", late, "HumanoidAgile", { "TideOrb" }).ok, true)
		deal(env, late, 1)
		T.eq(#rewards(env, late), 1, "and the reward is paid")
	end)

	T.test("a failed load never reaches the arena: removed in public, session-only in Studio", function()
		local env = T.env()
		env.buildWorld()
		env.dataStore().failing = true
		env.startServer()
		local player = env.addPlayer(1)
		env.pressGate(player)
		T.eq(lastEvent(env, player), { "Notice", "DataLoading" }, "still trying to load")
		env.advance(env.GameConfig.Data.LoadTimeout + 5)
		T.ok(env.kickMessage(player), "removed instead of playing without saving")

		local studio = T.env()
		studio.world.config.isStudio = true
		studio.buildWorld()
		studio.dataStore().failing = true
		studio.startServer()
		local developer = studio.addPlayer(1)
		studio.advance(5)
		studio.pressGate(developer)
		T.eq(lastEvent(studio, developer), { "OpenCreator" }, "development session without saving")
	end)

	---------------------------------------------------------------- cleanup
	T.test("an encounter leaves no connection, task or instance behind", function()
		local env, p, rules = boot(2, { ai = true })
		env.sturdy(p[1])
		env.sturdy(p[2])
		env.advance(rules.ReserveTimeout + 5)
		local connections, tasks = env.world.connections, env.scheduler:pending()
		local runtime = env.find("Workspace.Runtime")
		local instances = #runtime:GetDescendants()

		for round = 1, 3 do
			T.eq(env.summon(p[1]).ok, true, `round {round}`)
			env.pressGate(p[2])
			env.advance(8) -- real AI fighting
			env.fire("UseAbility", p[1], 1, V3(0, 0, -1))
			deal(env, p[1], 1)
			env.advance(rules.CleanupDelay + rules.ReserveTimeout + 10)
			for _, player in p do
				env.fire("ArenaAction", player, "ReturnToHub")
			end
			env.advance(rules.ActionCooldown + 1)
		end

		T.eq(#env.bossModels(), 0)
		T.eq(#runtime:GetDescendants(), instances, "Workspace.Runtime back to its baseline")
		T.eq(env.world.connections, connections, "signal connections back to the baseline")
		T.eq(env.scheduler:pending(), tasks, "scheduled tasks back to the baseline")
	end)

	T.test("players leaving mid-fight leave no per-player state or connections", function()
		local env, _, rules = boot(0)
		env.advance(1)
		local connections, tasks = env.world.connections, env.scheduler:pending()
		for round = 1, 3 do
			local a, b = env.addPlayer(10 + round), env.addPlayer(20 + round)
			env.summon(a)
			env.pressGate(b)
			deal(env, b, 0.2)
			env.kill(b)
			env.removePlayer(a)
			env.removePlayer(b)
			env.advance(rules.EmptyTimeout + rules.CleanupDelay + rules.ReserveTimeout + 5)
		end
		T.eq(#env.bossModels(), 0)
		T.eq(env.world.connections, connections)
		T.eq(env.scheduler:pending(), tasks)
	end)
end
