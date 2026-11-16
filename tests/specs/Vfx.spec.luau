-- Client VFX registry (client/Vfx) and the lifecycle of the shipped effects, run on
-- a fake client: contract validation, play never raising, every instance and
-- connection gone when an effect ends, stop(), time scale and components.
return function(T)
	local V3 = T.Vector3.new
	-- Read at load time: Lune's fs is asynchronous and must not run inside a test coroutine.
	local combatSource = require("@lune/fs").readFile("src/client/Combat.client.luau")

	local function client()
		local env = T.env()
		env.boot({ ai = false })
		local player = env.makeLocalPlayer(1)
		local Vfx = env.client("Vfx")
		local parent = env.world.Instance.new("Folder", env.find("Workspace"))
		parent.Name = "LabEffects"
		return env, player, Vfx, parent
	end

	-- A boss-like model with the ElementGlow highlight the hit effects look for.
	local function bossModel(env)
		local model = env.world.makeRig("FakeBoss")
		model.PrimaryPart = model.HumanoidRootPart
		local glow = env.world.Instance.new("Highlight", model)
		glow.Name = "ElementGlow"
		glow.FillTransparency = 0.6
		glow.FillColor = "element"
		glow.OutlineColor = "element"
		model.Parent = env.find("Workspace")
		return model
	end

	local function count(parent): number
		return #parent:GetDescendants()
	end

	local function roblox_enum(env, enumName: string, item: string)
		return env.globals.Enum[enumName][item]
	end

	T.test("every shipped effect registers and passes the contract", function()
		local _, _, Vfx = client()
		T.eq(Vfx.problems(), {}, "no definition was refused")
		local ids = {}
		for _, def in Vfx.list() do
			table.insert(ids, def.id)
			T.eq(def.version, "v1")
		end
		T.eq(ids, { "BossAbility", "BossHit", "BossWindup", "PlayerHit", "Projectile" })
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		T.eq(byKey["BossAbility/FireBurst"].element, "Fire", "variants carry their element")
		T.eq(byKey["BossAbility/FireBurst"].label, "Boss ability telegraph / Fire Burst")
		T.eq(byKey["Projectile"].ability, "EnergyBlast")
		T.no(byKey["BossAbility"], "a definition with variants is listed only through them")
	end)

	T.test("check refuses bad definitions; register refuses duplicates and reports them", function()
		local env, _, Vfx = client()
		local function bad(def, piece)
			local reason = Vfx.check(def)
			T.ok(reason and string.find(reason, piece, 1, true), `expected "{piece}", got {tostring(reason)}`)
		end
		local play = function() end
		bad(nil, "not a table")
		bad({ name = "x", play = play }, "id")
		bad({ id = "a/b", name = "x", play = play }, "id")
		bad({ id = "a", play = play }, "name")
		bad({ id = "a", name = "x" }, "play")
		bad({ id = "a", name = "x", play = play, element = "Plasma" }, "unknown element")
		bad({ id = "a", name = "x", play = play, duration = 0 }, "duration")
		bad({ id = "a", name = "x", play = play, phases = { { name = "b", at = 1 }, { name = "a", at = 0 } } }, "ascending")
		bad({ id = "a", name = "x", play = play, components = { 1 } }, "components")
		bad({ id = "a", name = "x", play = play, variants = { ok = { element = "Nope" } } }, "variant ok")
		T.no(Vfx.check({ id = "a", name = "x", play = play, phases = {}, components = {}, assets = {}, variants = { v = {} } }))

		T.eq({ Vfx.register({ id = "Projectile", name = "again", play = play }) }, { false, "duplicate id Projectile" })
		T.eq(#env.logs("VFX_REGISTER_REJECTED"), 1)
		T.eq(#Vfx.problems(), 1, "refused definitions are listed for tools")
		T.eq(Vfx.get("Projectile").name, "Energy Blast projectile", "the original stays")
	end)

	T.test("play never raises: unknown effect, unknown variant and a failing effect return finished handles", function()
		local env, _, Vfx, parent = client()
		local handle = Vfx.play("NoSuchEffect", { parent = parent })
		T.eq(handle.failed, true)
		T.eq(handle.isDone(), true)
		handle.stop()
		T.eq(#env.logs("VFX_UNKNOWN"), 1)

		T.eq(Vfx.play("BossAbility/NoSuchAbility", { parent = parent }).failed, true)
		T.eq(#env.logs("VFX_UNKNOWN"), 2)

		Vfx.register({ id = "Broken", name = "Broken", play = function()
			error("boom")
		end })
		local broken = Vfx.play("Broken", { parent = parent })
		T.eq(broken.failed, true)
		T.eq(#env.logs("VFX_PLAY_FAILED"), 1)
		T.eq(count(parent), 0)
	end)

	T.test("projectile: flies at its speed, stops at the first target and leaves nothing behind", function()
		local env, _, Vfx, parent = client()
		local target = env.world.Instance.new("Part", env.find("Workspace"))
		target.Position = V3(0, 0, 20)
		local connections, tasks = env.world.connections, env.scheduler:pending()

		local handle = Vfx.play("Projectile", { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), speed = 80, range = 60, radius = 3, targets = { target } })
		T.eq(handle.duration, 60 / 80)
		env.tick(0.1)
		local ball = parent:FindFirstChild("Projectile")
		T.ok(ball, "the ball exists while flying")
		T.near(ball.Position.Z, 8, 1.5, "80 studs/s")
		T.eq(handle.isDone(), false)

		env.tick(0.2) -- reaches the target 20 studs away (radius 3 + 1)
		T.no(parent:FindFirstChild("Projectile"), "removed on hit")
		T.eq(env.world.connections, connections, "Heartbeat listener disconnected")
		env.advance(2)
		T.eq(env.scheduler:pending(), tasks, "no task left")
		T.eq(count(parent), 0)
	end)

	T.test("projectile without a target ends at its range; timeScale halves the flight", function()
		local env, _, Vfx, parent = client()
		Vfx.play("Projectile", { parent = parent, origin = V3(0, 0, 0), direction = V3(1, 0, 0), speed = 80, range = 60, radius = 3, targets = {} })
		env.tick(0.7)
		T.ok(parent:FindFirstChild("Projectile"), "still flying at 0.7 s")
		env.tick(0.1)
		T.no(parent:FindFirstChild("Projectile"), "gone after range / speed")

		local fast = Vfx.play("Projectile", { parent = parent, origin = V3(0, 0, 0), direction = V3(1, 0, 0), speed = 80, range = 60, radius = 3, targets = {}, timeScale = 2 })
		T.near(fast.duration, 0.375, 0.001)
		env.tick(0.4)
		T.no(parent:FindFirstChild("Projectile"), "twice as fast")
		T.eq(fast.isDone(), true)
	end)

	T.test("boss ability area: appears on the ground, flashes at impact, is removed after windup + flash", function()
		local env, _, Vfx, parent = client()
		local model = bossModel(env)
		local connections, tasks = env.world.connections, env.scheduler:pending()
		local windup = env.shared("Config.BossAbilities").FireBurst.windup

		local handle = Vfx.play("BossAbility/FireBurst", { parent = parent, model = model, anchor = V3(10, 3, 0), direction = V3(1, 0, 0) })
		local area = parent:FindFirstChild("Area")
		T.ok(area, "danger area created")
		T.eq(area.Shape, roblox_enum(env, "PartType", "Cylinder"))
		T.near(area.Position.Y, 0, 0.01, "on the ground (fallback offset when no raycast hit)")
		T.ok(parent:FindFirstChild("Popup"), "name popup")
		T.eq(area.Transparency, 0.85)

		env.advance(windup + 0.01)
		T.eq(area.Transparency, 0, "flash at impact")
		env.advance(0.25 + 0.2)
		T.eq(count(parent), 0, "everything removed")
		T.eq(handle.isDone(), true)
		T.eq(env.world.connections, connections, "death / destroy listeners disconnected")
		T.eq(env.scheduler:pending(), tasks)
	end)

	T.test("boss ability: the warning is cancelled when the boss dies mid-windup", function()
		local env, _, Vfx, parent = client()
		local model = bossModel(env)
		Vfx.play("BossAbility/EarthSlam", { parent = parent, model = model, anchor = V3(0, 3, 0), direction = V3(1, 0, 0), quiet = true })
		T.ok(parent:FindFirstChild("Area"))
		model.Humanoid.Health = 0
		env.advance(0.05)
		T.eq(count(parent), 0, "cancelled at once")
		env.advance(3)
		T.eq(count(parent), 0)
	end)

	T.test("stop() removes an effect at once and is idempotent; hits and windup clean up on their own", function()
		local env, player, Vfx, parent = client()
		local model = bossModel(env)
		local hit = Vfx.play("BossHit", { parent = parent, model = model, damage = 12 })
		T.eq(model.ElementGlow.FillTransparency, 0, "flash")
		T.ok(parent:FindFirstChild("Popup"))
		hit.stop()
		hit.stop()
		T.eq(count(parent), 0)

		Vfx.play("BossHit", { parent = parent, model = model, damage = 12 })
		Vfx.play("PlayerHit", { parent = parent, root = env.root(player), damage = 5 })
		local windup = Vfx.play("BossWindup", { parent = parent, model = model, windup = 0.4 })
		T.eq(model.ElementGlow.FillColor, env.globals.Color3.fromRGB(255, 60, 60))
		T.eq(count(parent), 6, "three popups (gui + label each)")
		env.advance(0.41)
		T.eq(model.ElementGlow.FillColor, "element", "glow colour restored after the windup")
		env.advance(0.3)
		T.eq(count(parent), 0, "popups removed by themselves")
		T.eq(windup.isDone(), true)
	end)

	T.test("components: ctx.only switches parts of an effect off", function()
		local env, _, Vfx, parent = client()
		local model = bossModel(env)
		model.ElementGlow.FillTransparency = 0.6
		Vfx.play("BossHit", { parent = parent, model = model, damage = 1, only = { Flash = true } })
		T.eq(model.ElementGlow.FillTransparency, 0, "flash kept")
		T.eq(count(parent), 0, "no popup")

		Vfx.play("BossAbility/WaterWave", { parent = parent, model = model, anchor = V3(0, 3, 0), direction = V3(0, 0, 1), only = { Popup = true } })
		T.no(parent:FindFirstChild("Area"), "no area")
		T.ok(parent:FindFirstChild("Popup"), "popup kept")
	end)

	T.test("Combat.client's bridge keeps the server contract: one Vfx.play per CombatFx kind", function()
		-- The bridge is a LocalScript (not loaded by the harness): check its source instead.
		local source = combatSource
		for _, kind in { "BossHit", "PlayerHit", "BossWindup", "Projectile", "BossAbility" } do
			T.ok(string.find(source, `Vfx.play("{kind}"`, 1, true), `fx.{kind} plays the "{kind}" effect`)
		end
		T.no(string.find(source, "Instance.new(\"Part\")", 1, true), "no effect geometry is built in Combat.client")
	end)
end
