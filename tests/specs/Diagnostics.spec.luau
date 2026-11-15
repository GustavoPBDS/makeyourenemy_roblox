-- Smoke test of tools/diagnostics/MYEDiagnostics.lua against the fake game.
-- It cannot prove the script works in Studio; it proves the logic runs, counts
-- what it should, flags what it should, and changes nothing in the game.
return function(T)
	local PATH = "tools/diagnostics/MYEDiagnostics.lua"
	T.preload(PATH)

	local function start(isStudio: boolean?)
		local env = T.env()
		env.world.config.isStudio = isStudio ~= false
		env.boot({ ai = false })
		env.advance(1)
		local before = { connections = env.world.connections, tasks = env.scheduler:pending(), instances = #env.find("Workspace"):GetDescendants() }
		env.runFile(PATH)
		return env, env.globals._G.MYEDiag, before
	end

	local function reportText(env, diag): string
		local from = #env.output
		diag.report()
		local lines = {}
		for index = from + 1, #env.output do
			table.insert(lines, env.output[index].text)
		end
		return table.concat(lines, "\n")
	end

	local function has(text: string, piece: string)
		T.ok(string.find(text, piece, 1, true), `report should contain "{piece}"\n{text}`)
	end

	T.test("does nothing outside Studio", function()
		local env, diag, before = start(false)
		T.no(diag)
		T.eq(env.world.connections, before.connections)
	end)

	T.test("observes a fight: encounters, remote traffic, logs; reports no anomaly", function()
		local env, diag, before = start()
		local p1, p2 = env.addPlayer(1), env.addPlayer(2)
		T.eq(env.summon(p1).ok, true)
		env.nextToBoss(p1)
		for _ = 1, 10 do
			env.fire("BasicAttack", p1)
			env.fire("BasicAttack", p1) -- second one is rejected by the server, still traffic
			env.advance(0.5)
		end
		env.fire("ArenaAction", p2, "ToggleQueue")
		local boss = env.arenaBoss(p1)
		boss:TakeDamage(1e9, p1)
		env.advance(env.GameConfig.Arena.CleanupDelay + 2)

		local text = reportText(env, diag)
		has(text, "server report")
		has(text, "encounters started 1, ended 1 (Victory 1)")
		has(text, "last logged state IDLE")
		has(text, "anomalies: none")
		has(text, "BasicAttack      20 total")
		has(text, "peak 4/s by user 1")
		has(text, "INFO ARENA_ENCOUNTER_STARTED 1")
		local characters = #p1.Character:GetDescendants() + #p2.Character:GetDescendants() + 2
		T.eq(#env.find("Workspace"):GetDescendants(), before.instances + characters, "only the two characters were added: the tool creates nothing")
	end)

	T.test("flags a second boss, a stuck corpse, leftovers and a broken queue", function()
		local env, diag = start()
		local p1, p2 = env.addPlayer(1), env.addPlayer(2)
		env.advance(2)
		local bosses = env.server("Boss").getFolder()
		for index = 1, 2 do -- things that must never happen, planted by hand
			local model = env.world.makeRig("Stray" .. index)
			model.Humanoid.Health = 0
			model.Parent = bosses
		end
		p1:SetAttribute("QueuePosition", 2)
		p2:SetAttribute("QueuePosition", 2)
		env.advance(15)
		for _, model in bosses:GetChildren() do
			model:Destroy()
		end
		env.world.Instance.new("Part", bosses.Parent).Name = "ForgottenEffect"
		env.advance(15)

		local found = {}
		for code in diag.data.anomalies do
			table.insert(found, code)
		end
		table.sort(found)
		T.eq(found, { "BOSS_CORPSE_STUCK", "MULTIPLE_BOSSES", "QUEUE_POSITIONS", "RUNTIME_LEFTOVER" })
		has(reportText(env, diag), "RUNTIME_LEFTOVER")
	end)

	T.test("mark / diff report instance growth, and stop removes every listener", function()
		local env, diag, before = start()
		diag.mark("before")
		for index = 1, 7 do
			env.world.Instance.new("Part", env.find("Workspace")).Name = "Leak" .. index
		end
		local from = #env.output
		diag.diff()
		T.ok(string.find(env.output[from + 1].text, "Part 7", 1, true), env.output[from + 1].text)

		diag.stop()
		env.advance(5)
		T.eq(env.world.connections, before.connections, "listeners removed")
		T.eq(env.scheduler:pending(), before.tasks, "sampling loop ended")
	end)
end
