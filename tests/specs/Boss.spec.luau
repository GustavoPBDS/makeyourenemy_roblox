-- Boss object (stats, damage, scaling, cleanup) and BossAI / BossAbilityService.
return function(T)
	local V3, CF = T.Vector3.new, T.CFrame.new
	local ORIGIN = V3(0, 0, 500)

	-- Spawns a real Boss (outside the arena) whose targets are `setup.targets`.
	local function spawn(options: { items: { string }?, startDelay: number?, noAbilities: boolean? }?)
		local env = T.env()
		env.buildWorld()
		local owner = env.addPlayer(1)
		env.sturdy(owner)
		if options and options.noAbilities then
			table.clear(env.shared("Config.BossAbilities"))
		end
		local setup = { env = env, owner = owner, targets = { owner }, baseConnections = 0, baseTasks = 0 }
		local Boss = env.server("Boss") -- requires the combat modules (their own connections)
		setup.baseConnections = env.world.connections
		setup.baseTasks = env.scheduler:pending()
		local config = env.server("BossBuilder").buildConfig("HumanoidAgile", (options and options.items) or { "TideOrb" })
		setup.config = config
		setup.boss = Boss.new(owner, config, CF(ORIGIN), {
			startDelay = options and options.startDelay,
			getTargets = function()
				return setup.targets
			end,
		})
		return setup
	end

	local function hits(setup, player)
		return setup.env.sent("CombatFx", player, "PlayerHit")
	end

	T.test("spawns with the configured stats inside Workspace.Runtime.Bosses", function()
		local s = spawn()
		local boss, config = s.boss, s.config
		T.ok(boss, "boss created")
		T.eq(boss.humanoid.MaxHealth, config.maxHealth)
		T.eq(boss.humanoid.Health, config.maxHealth)
		T.eq(boss.humanoid.WalkSpeed, config.speed)
		T.eq(boss.model:GetAttribute("Element"), config.element)
		T.eq(boss.model.PrimaryPart, boss.model.HumanoidRootPart)
		T.eq(#s.env.bossModels(), 1)
		T.eq(s.env.bossModels()[1], boss.model)
		T.near(boss:GetDamage(), config.damage, 1e-9)
	end)

	T.test("uses the rig from ServerStorage.Rigs and unanchors it; an invalid rig falls back", function()
		local env = T.env()
		env.buildWorld()
		local owner = env.addPlayer(1)
		local rigs = env.world.Instance.new("Folder", env.find("ServerStorage"))
		rigs.Name = "Rigs"
		local good = env.world.makeRig("HumanoidAgile")
		good:SetAttribute("Marker", "custom")
		good.HumanoidRootPart.Anchored = true
		good.Parent = rigs
		local broken = env.world.makeRig("HumanoidTitan")
		broken.Humanoid:Destroy()
		broken.Parent = rigs

		local Boss, Builder = env.server("Boss"), env.server("BossBuilder")
		local boss = Boss.new(owner, Builder.buildConfig("HumanoidAgile", { "TideOrb" }), CF(ORIGIN))
		T.eq(boss.model:GetAttribute("Marker"), "custom", "cloned from the rig")
		T.eq(boss.model.HumanoidRootPart.Anchored, false)
		T.eq(good.Parent, rigs, "template untouched")
		boss:Destroy()

		local fallback = Boss.new(owner, Builder.buildConfig("HumanoidTitan", { "TideOrb" }), CF(ORIGIN))
		T.ok(fallback, "falls back to the placeholder rig")
		T.eq(#env.logs("BOSS_RIG_INVALID"), 1)
	end)

	T.test("a failed spawn returns a reason and leaves no model behind", function()
		local env = T.env()
		env.buildWorld()
		local owner = env.addPlayer(1)
		env.world.config.rigFails = true
		local boss, reason = env.server("Boss").new(owner, env.server("BossBuilder").buildConfig("HumanoidAgile", { "TideOrb" }), CF(ORIGIN))
		T.no(boss)
		T.eq(reason, "SpawnFailed")
		T.eq(#env.bossModels(), 0)
	end)

	T.test("TakeDamage reports health actually removed and defeats exactly once", function()
		local s = spawn()
		local boss, max = s.boss, s.config.maxHealth
		local applied, defeats, destroyed = {}, 0, 0
		boss.onDamaged = function(_, amount)
			table.insert(applied, amount)
		end
		boss.onDefeated = function()
			defeats += 1
		end
		boss.onDestroyed = function()
			destroyed += 1
		end

		boss:TakeDamage(max - 10, s.owner)
		boss:TakeDamage(500, s.owner) -- overkill: only 10 were left
		boss:TakeDamage(500, s.owner) -- already dead: ignored
		T.eq(applied, { max - 10, 10 }, "applied damage (no overkill, nothing after death)")
		T.eq(defeats, 1)
		T.eq(boss:IsAlive(), false)

		T.eq(destroyed, 0, "body stays for DespawnDelay")
		s.env.advance(s.env.GameConfig.Boss.DespawnDelay + 0.1)
		T.eq(destroyed, 1)
		T.eq(#s.env.bossModels(), 0)
	end)

	T.test("SetScale keeps the health percentage and scales damage", function()
		local s = spawn()
		local boss, max = s.boss, s.config.maxHealth
		boss:TakeDamage(max / 4, s.owner)
		boss:SetScale(2.5, 1.5)
		T.eq(boss.humanoid.MaxHealth, math.floor(max * 2.5))
		T.near(boss.humanoid.Health / boss.humanoid.MaxHealth, 0.75, 1e-6, "percentage after scaling up")
		T.near(boss:GetDamage(), s.config.damage * 1.5, 1e-9)
		boss:SetScale(1, 1)
		T.eq(boss.humanoid.MaxHealth, max)
		T.near(boss.humanoid.Health / max, 0.75, 1e-6, "percentage after scaling down")

		boss:TakeDamage(boss.humanoid.Health - 0.001, s.owner)
		boss:SetScale(6, 1)
		T.ok(boss.humanoid.Health >= 1, "scaling never kills or nearly kills")
		boss:TakeDamage(1e9, s.owner)
		boss:SetScale(1, 1) -- dead: must be ignored without errors
		T.eq(boss.humanoid.Health, 0)
	end)

	T.test("Destroy releases every connection and task, once", function()
		local s = spawn({ startDelay = 0 })
		local destroyed = 0
		s.boss.onDestroyed = function()
			destroyed += 1
		end
		s.env.advance(5) -- AI running, attacks in flight
		s.boss:Destroy()
		s.boss:Destroy()
		s.env.advance(30)
		T.eq(destroyed, 1)
		T.eq(#s.env.bossModels(), 0)
		T.eq(s.env.world.connections, s.baseConnections, "connections back to the baseline")
		T.eq(s.env.scheduler:pending(), s.baseTasks, "no task left scheduled")
	end)

	T.test("a model removed from outside destroys the boss", function()
		local s = spawn()
		local destroyed = 0
		s.boss.onDestroyed = function()
			destroyed += 1
		end
		s.boss.model:Destroy()
		T.eq(destroyed, 1)
		T.eq(s.boss:IsAlive(), false)
		s.env.advance(10)
		T.eq(s.env.scheduler:pending(), s.baseTasks)
	end)

	T.test("AI waits startDelay, then lands basic attacks no faster than its cooldown", function()
		local s = spawn({ startDelay = 3, noAbilities = true })
		local rules = s.env.GameConfig.BossAI
		s.env.place(s.owner, ORIGIN + V3(3, 3, 0))
		s.env.advance(2.9)
		T.eq(#hits(s, s.owner), 0, "nothing before startDelay")
		s.env.advance(20)
		local list = hits(s, s.owner)
		T.ok(#list >= 8, `expected sustained attacks, got {#list}`)
		for index, call in list do
			T.eq(call[2], math.floor(s.config.damage), "damage comes from the boss config")
			if index > 1 then
				T.ok(call.at - list[index - 1].at >= rules.AttackCooldown - 1e-6, "attacks closer than AttackCooldown")
			end
		end
		T.eq(s.env.humanoid(s.owner).Health, 1e6 - #list * math.floor(s.config.damage), "health matches the hits")
	end)

	T.test("AI chases a far target without hitting, and idles with nobody to fight", function()
		local s = spawn({ noAbilities = true })
		local far = ORIGIN + V3(60, 3, 0)
		s.env.place(s.owner, far)
		s.env.advance(5)
		T.eq(#hits(s, s.owner), 0)
		T.eq(s.boss.humanoid.LastMoveTo, far, "walking to the target")
		table.clear(s.targets)
		s.env.advance(5)
		T.eq(s.boss.humanoid.LastMoveTo, s.boss.model.PrimaryPart.Position, "standing still")
	end)

	T.test("damage follows the encounter scale and stops when the boss dies mid-windup", function()
		local s = spawn({ noAbilities = true })
		s.boss:SetScale(1, 2)
		s.env.place(s.owner, ORIGIN + V3(3, 3, 0))
		local function windups()
			return #s.env.sent("CombatFx", s.owner, "BossWindup")
		end
		s.env.advance(1) -- first attack landed
		local list = hits(s, s.owner)
		T.eq(#list, 1)
		T.eq(list[1][2], math.floor(s.config.damage * 2))

		for _ = 1, 100 do -- until the second attack starts its windup
			if windups() == 2 then
				break
			end
			s.env.advance(0.05)
		end
		local before = #hits(s, s.owner)
		T.eq(windups(), before + 1, "a windup is in progress")
		s.boss:TakeDamage(1e9, s.owner)
		s.env.advance(10)
		T.eq(#hits(s, s.owner), before, "a dead boss deals nothing")
	end)

	T.test("Circle ability hits who is inside the area when the windup ends", function()
		local s = spawn({ items = { "EmberCore" } }) -- Fire Burst: circle on the target
		local def = s.env.shared("Config.BossAbilities").FireBurst
		local env = s.env
		local inside, outside, runner = env.addPlayer(2), env.addPlayer(3), env.addPlayer(4)
		for _, player in { inside, outside, runner } do
			env.sturdy(player)
			table.insert(s.targets, player)
		end
		local spot = ORIGIN + V3(20, 3, 0)
		env.place(s.owner, spot)
		env.place(inside, spot + V3(def.radius - 2, 0, 0))
		env.place(outside, spot + V3(def.radius + 6, 0, 0))
		env.place(runner, spot + V3(0, 0, 2))

		local rules = env.GameConfig.BossAI
		env.advance(rules.AbilityStartDelay + rules.ThinkInterval) -- cast: telegraph sent
		T.eq(#env.sent("CombatFx", s.owner, "BossAbility"), 1, "telegraph sent")
		T.eq(#hits(s, s.owner), 0, "no damage during the windup")
		env.place(runner, spot + V3(0, 0, 40)) -- walks out in time
		env.advance(def.windup + 0.05)

		local expected = math.floor(s.config.damage * def.damageMult)
		T.eq(hits(s, s.owner)[1][2], expected)
		T.eq(#hits(s, inside), 1, "second player inside the circle")
		T.eq(#hits(s, outside), 0, "player outside the circle")
		T.eq(#hits(s, runner), 0, "player who left during the windup")
	end)

	T.test("Line ability respects width and height", function()
		local s = spawn({ items = { "TideOrb" } }) -- Water Wave: line toward the target
		local def = s.env.shared("Config.BossAbilities").WaterWave
		local env = s.env
		local beside, above = env.addPlayer(2), env.addPlayer(3)
		for _, player in { beside, above } do
			env.sturdy(player)
			table.insert(s.targets, player)
		end
		env.place(s.owner, ORIGIN + V3(10, 3, 0))
		env.place(beside, ORIGIN + V3(12, 3, def.width / 2 + 3))
		env.place(above, ORIGIN + V3(14, 3 + env.GameConfig.Combat.HitHeightTolerance + 5, 0))
		local rules = env.GameConfig.BossAI
		env.advance(rules.AbilityStartDelay + rules.ThinkInterval + def.windup + 0.05)
		T.eq(#hits(s, s.owner), 1, "target on the line")
		T.eq(#hits(s, beside), 0, "beside the strip")
		T.eq(#hits(s, above), 0, "too far above")
	end)

	T.test("Barrage telegraphs every strike and never outlives the boss", function()
		local s = spawn({ items = { "StormCrown" } })
		local def = s.env.shared("Config.BossAbilities").StormCall
		local env = s.env
		env.place(s.owner, ORIGIN + V3(10, 3, 0))
		local rules = env.GameConfig.BossAI
		env.advance(rules.AbilityStartDelay + rules.ThinkInterval + def.interval * def.count + def.windup + 0.1)
		T.eq(#env.sent("CombatFx", s.owner, "BossAbility"), def.count, "one telegraph per strike")
		T.ok(#hits(s, s.owner) >= 1, "the first strike lands on a still target")

		env.advance(def.cooldown) -- second cast under way
		local before = #hits(s, s.owner)
		s.boss:Destroy()
		env.advance(10)
		T.eq(#hits(s, s.owner), before, "pending strikes are dropped with the boss")
		T.eq(env.scheduler:pending(), s.baseTasks)
	end)
end
