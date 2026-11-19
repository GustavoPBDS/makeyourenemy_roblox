-- The client -> server boundary: every remote is classified, hostile arguments
-- never raise or change state, and a long random session keeps the arena's
-- invariants. When a remote is added, add it to the lists below AND write its
-- validation tests; the first test fails until that is done.
return function(T)
	local V3 = T.Vector3.new

	local CLIENT_TO_SERVER_EVENTS = { "BasicAttack", "UseAbility", "ArenaAction" }
	local SERVER_TO_CLIENT_EVENTS = { "CombatFx", "Reward", "ArenaEvent", "QuestUpdate", "DailyUpdate", "EconomyEvent" }
	local CLIENT_TO_SERVER_FUNCTIONS = { "GetInventory", "CreateBoss", "EquipSkill", "SetPassive", "Reroll", "GetSkillDetails", "GetMastery", "GetQuests", "QuestAction", "AdminRequest", "GetDaily", "UseConsumable", "ShopAction" }

	local LEGAL_TRANSITIONS = {
		["IDLE>RESERVED"] = true,
		["RESERVED>IDLE"] = true,
		["RESERVED>STARTING"] = true,
		["STARTING>ACTIVE"] = true,
		["STARTING>IDLE"] = true, -- boss failed to spawn
		["ACTIVE>CLEANUP"] = true,
		["CLEANUP>IDLE"] = true,
	}

	local function hostileValues(env, player)
		local cyclicLike = { a = { b = { c = {} } } }
		return {
			false,
			true,
			0,
			-1,
			1e308,
			0 / 0,
			math.huge,
			"",
			"CancelReservation",
			"HumanoidAgile",
			string.rep("A", 100000),
			{},
			{ "EmberCore" },
			{ "EmberCore", "EmberCore", "EmberCore", "EmberCore", "EmberCore" },
			{ [1] = "EmberCore", [3] = "TideOrb" },
			{ damage = 1e9, coins = 1e9 },
			cyclicLike,
			V3(0 / 0, 0, 0),
			V3(1, 0, 0),
			T.CFrame.new(1, 2, 3),
			player,
			env.find("Workspace"),
		}
	end

	T.test("every remote in the project is classified and wired in the right direction", function()
		local env = T.env()
		env.boot({ ai = false })
		local known = {}
		for _, name in CLIENT_TO_SERVER_EVENTS do
			known[name] = true
			T.eq(env.remote(name).ClassName, "RemoteEvent", name)
			T.ok(#env.remote(name).OnServerEvent._handlers >= 1, `{name} has no server handler`)
		end
		for _, name in SERVER_TO_CLIENT_EVENTS do
			known[name] = true
			T.eq(env.remote(name).ClassName, "RemoteEvent", name)
			T.eq(#env.remote(name).OnServerEvent._handlers, 0, `{name} is server -> client only and must not listen to clients`)
		end
		for _, name in CLIENT_TO_SERVER_FUNCTIONS do
			known[name] = true
			T.eq(env.remote(name).ClassName, "RemoteFunction", name)
			T.ok(env.remote(name).OnServerInvoke, `{name} has no OnServerInvoke`)
		end
		for _, remote in env.find("ReplicatedStorage.Remotes"):GetChildren() do
			T.ok(known[remote.Name], `remote {remote.Name} is not classified in tests/specs/Remotes.spec.luau`)
		end
	end)

	T.test("hostile arguments never raise, pay, damage or summon", function()
		local env = T.env()
		env.boot({ ai = false })
		local holder, attacker, bystander = env.addPlayer(1), env.addPlayer(2), env.addPlayer(3)
		local Data = env.server("PlayerDataService")

		local function barrage(player, expectBoss: number)
			local values = hostileValues(env, player)
			table.insert(values, 1, nil)
			for i = 1, #values + 1 do
				for j = 1, #values + 1, 3 do
					local a, b = values[i], values[j]
					env.fire("ArenaAction", player, a, b)
					env.fire("BasicAttack", player, a, b)
					env.fire("UseAbility", player, a, b)
					local equipped = env.invoke("EquipSkill", player, a, b)
					T.ok(type(equipped) == "table" and equipped.ok == false, "EquipSkill must refuse garbage")
					local quest = env.invoke("QuestAction", player, a, b)
					T.ok(type(quest) == "table" and quest.ok == false and type(quest.reason) == "string", "QuestAction must refuse garbage")
					T.eq(type(env.invoke("GetQuests", player, a, b)), "table", "GetQuests ignores its arguments")
					local daily = env.invoke("GetDaily", player, a, b)
					T.ok(type(daily) == "table" and type(daily.ok) == "boolean", "GetDaily ignores its arguments")
					for _, name in { "UseConsumable", "ShopAction" } do
						local answer = env.invoke(name, player, a, b, a)
						T.ok(type(answer) == "table" and answer.ok == false and type(answer.reason) == "string", `{name} must refuse garbage`)
					end
					local admin = env.invoke("AdminRequest", player, a, b, a, true)
					T.eq(admin, { ok = false, reason = "Unauthorized" }, "AdminRequest must refuse everyone but the owner, and say nothing else")
					local result = env.invoke("CreateBoss", player, a, b)
					T.ok(type(result) == "table" and result.ok == false and type(result.reason) == "string", "CreateBoss must answer { ok = false, reason }")
					env.advance(1.1) -- past every rate limit, so validation itself is exercised
					T.eq(#env.takeErrors(), 0, `server error for arguments #{i}, #{j}`)
					T.eq(#env.bossModels(), expectBoss, "boss count changed")
				end
			end
		end

		barrage(bystander, 0) -- arena idle
		env.pressGate(holder)
		barrage(bystander, 0) -- someone else holds the reservation
		barrage(holder, 0) -- the holder sends garbage recipes

		env.advance(env.GameConfig.Arena.ReserveTimeout + 2)
		T.eq(env.summon(holder).ok, true)
		env.pressGate(attacker)
		local humanoid = env.bossModels()[1].Humanoid
		env.place(attacker, env.MAP.center + V3(40, 0, 40)) -- in the arena, away from the boss
		barrage(bystander, 1) -- fight in progress, sender outside
		T.eq(humanoid.Health, humanoid.MaxHealth, "an outsider's garbage damaged the boss")

		T.eq(#env.sent("Reward"), 0, "nobody was paid")
		for _, player in { holder, attacker, bystander } do
			T.eq(Data.getCoins(player), 0)
			T.eq(#env.server("InventoryService").getItemIds(player), #env.GameConfig.StarterItems)
		end
		T.ok(env.arenaBoss(holder), "the fight is still running normally")
	end)

	T.test("GetInventory only reports the caller's own data", function()
		local env = T.env()
		env.boot({ ai = false })
		local a, b = env.addPlayer(1), env.addPlayer(2)
		env.server("PlayerDataService").addCoins(a, 77)
		env.server("InventoryService").addItem(a, "MagmaHeart")
		local mine = env.invoke("GetInventory", b, a, 1, "u_1") -- extra arguments are ignored
		T.eq(mine.coins, 0)
		T.no(table.find(mine.itemIds, "MagmaHeart"))
	end)

	T.test("random session: arena invariants hold and everything is released at the end", function()
		local env = T.env()
		env.boot({ ai = true })
		local rules = env.GameConfig.Arena
		env.advance(2)
		local baseConnections, baseTasks = env.world.connections, env.scheduler:pending()

		local seed = 20261114
		local function random(n: number): number -- 1..n
			seed = (seed * 48271) % 2147483647
			return seed % n + 1
		end

		local players = {}
		for userId = 1, 6 do
			players[userId] = env.addPlayer(userId)
		end
		local items = { "EmberCore", "TideOrb", "GaleFeather", "StoneFist", "GlowShard", "MagmaHeart", "Nope" }

		local function alive(player): boolean
			local humanoid = env.humanoid(player)
			return humanoid ~= nil and humanoid.Health > 0
		end

		local function recipe(): { string }
			local list = {}
			for _ = 1, random(3) do
				table.insert(list, items[random(#items)])
			end
			return list
		end

		-- { weight, action }. Mixes what a real player does with requests no honest client sends.
		local actions = {
			{ 4, function(player)
				env.pressGate(player, random(4) == 1) -- sometimes without walking to the gate
			end },
			{ 4, function(player) -- the honest flow: gate, then confirm a valid boss
				env.pressGate(player)
				env.invoke("CreateBoss", player, "HumanoidAgile", { items[random(5)] })
			end },
			{ 2, function(player)
				env.invoke("CreateBoss", player, "HumanoidAgile", recipe())
			end },
			{ 2, function(player)
				env.fire("ArenaAction", player, "ToggleQueue")
			end },
			{ 1, function(player)
				env.fire("ArenaAction", player, "CancelReservation")
			end },
			{ 2, function(player) -- loadout changes, valid or not, in or out of combat
				env.invoke("EquipSkill", player, random(5), if random(3) == 1 then nil else "EnergyBlast")
			end },
			{ 1, function(player)
				env.fire("ArenaAction", player, "ReturnToHub")
			end },
			{ 6, function(player)
				local boss = env.arenaBoss(player)
				if boss then
					boss:TakeDamage(boss.humanoid.MaxHealth * random(40) / 100, player)
				end
			end },
			{ 2, function(player)
				env.fire("BasicAttack", player)
				env.fire("UseAbility", player, if random(2) == 1 then random(4) else "Dash", V3(random(3) - 2, 0, random(3) - 2.5))
			end },
			{ 1, function(player)
				if alive(player) then
					env.kill(player)
				else
					env.respawn(player)
				end
			end },
			{ 1, function(player)
				local userId = player.UserId
				env.removePlayer(player)
				env.advance(random(5))
				players[userId] = env.addPlayer(userId)
			end },
			{ 4, function()
				env.advance(if random(12) == 1 then rules.ReserveTimeout + 5 else random(60) / 10)
			end },
		}
		local totalWeight = 0
		for _, entry in actions do
			totalWeight += entry[1]
		end
		local function pickAction()
			local roll = random(totalWeight)
			for _, entry in actions do
				roll -= entry[1]
				if roll <= 0 then
					return entry[2]
				end
			end
			return actions[1][2]
		end

		local function check(where: string)
			T.eq(#env.takeErrors(), 0, where .. ": server error")
			T.ok(#env.bossModels() <= 1, where .. ": more than one boss")
			local positions, waiting = {}, 0
			for _, player in players do
				local position = player:GetAttribute("QueuePosition") or 0
				if position > 0 then
					T.no(positions[position], where .. ": two players share a queue position")
					positions[position] = true
					waiting += 1
				end
			end
			for position = 1, waiting do
				T.ok(positions[position], where .. ": gap in the queue positions")
			end
		end

		for step = 1, 4500 do
			local player = players[random(#players)]
			if alive(player) and random(3) == 1 then
				env.sturdy(player) -- keeps some fights going long enough to be won
			end
			pickAction()(player)
			check(`step {step}`)
		end

		-- Only legal state transitions happened.
		for _, line in env.logs("ARENA_STATE") do
			local from, to = string.match(line, "from=(%u+) to=(%u+)")
			T.ok(LEGAL_TRANSITIONS[`{from}>{to}`], `illegal arena transition {from} -> {to}`)
		end
		-- The session really exercised the arena...
		local outcomes = { Victory = 0, Wipe = 0, Cancelled = 0 }
		for _, line in env.logs("ARENA_ENCOUNTER_ENDED") do
			local reason = string.match(line, "reason=(%a+)")
			outcomes[reason] = (outcomes[reason] or 0) + 1
		end
		T.ok(outcomes.Victory >= 10, `too few victories to mean anything: {outcomes.Victory}`)
		T.ok(outcomes.Wipe + outcomes.Cancelled >= 3, "too few failed encounters to mean anything")
		-- ...and nobody was paid more often than bosses were defeated.
		local paid = {}
		for _, call in env.world.sent do
			if call.remote == "Reward" then
				paid[call.player.UserId] = (paid[call.player.UserId] or 0) + 1
			end
		end
		for userId, count in paid do
			T.ok(count <= outcomes.Victory, `user {userId} was paid {count} times for {outcomes.Victory} victories`)
		end

		-- Everyone leaves: the arena must wind down completely...
		for _, player in players do
			env.removePlayer(player)
		end
		env.advance(rules.EmptyTimeout + rules.CleanupDelay + rules.ReserveTimeout + 30)
		check("after everyone left")
		T.eq(#env.bossModels(), 0)
		T.eq(env.world.connections, baseConnections, "signal connections back to the baseline")
		T.eq(env.scheduler:pending(), baseTasks, "scheduled tasks back to the baseline")

		-- ...and still work for whoever comes next.
		local newcomer = env.addPlayer(99)
		env.pressGate(newcomer)
		local events = env.sent("ArenaEvent", newcomer)
		T.eq(events[#events][1], "OpenCreator", "the arena is stuck after the session")
	end)
end
