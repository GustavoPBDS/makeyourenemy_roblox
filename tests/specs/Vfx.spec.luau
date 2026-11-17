-- Client VFX registry (client/Vfx) and the lifecycle of the shipped effects, run on
-- a fake client: contract validation, play never raising, every instance and
-- connection gone when an effect ends, stop(), time scale and components.
return function(T)
	local V3 = T.Vector3.new
	local FIXTURE = "tests/fixtures/LookVersionProbe.luau"
	T.preload(FIXTURE)
	-- Read at load time: Lune's fs is asynchronous and must not run inside a test coroutine.
	local combatSource = require("@lune/fs").readFile("src/client/Combat.client.luau")

	local function client(withV2: boolean?)
		local env = T.env()
		env.boot({ ai = false })
		-- Mechanism tests run on a known catalog (V1 active); the shipped catalog is checked by
		-- VfxLooks.spec ("catalog") and FireballV2.spec (first test), the only ones an activation changes.
		local catalog = env.shared("Config.VfxLooks")
		catalog.Fireball = { active = "v1", approved = { "v1" } }
		catalog.Burn = { active = "v1", approved = { "v1" } }
		local player = env.makeLocalPlayer(1)
		if withV2 then -- an experimental Fireball version (test fixture, not art)
			local module = env.world.Instance.new("ModuleScript", player.PlayerScripts.Client.Vfx.Looks.Fireball)
			module.Name = "v9"
			module.SourcePath = FIXTURE
		end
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
		T.eq(ids, { "BlueFireStudy", "BossAbility", "BossHit", "BossWindup", "DarknessStudy", "EarthStudy", "Fireball", "IceStudy", "LavaStudy", "LightStudy", "LightningStudy", "PlayerHit", "Projectile", "WaterHeal", "WaterStream", "WindStudy" })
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

	---------------------------------------------------------------- Fireball adapter (Effects/FireballSkill)
	local function descendants(instance): number
		return #instance:GetDescendants()
	end

	local function fireballScene(withV2: boolean?)
		local env, player, Vfx, parent = client(withV2)
		local model = bossModel(env)
		model.HumanoidRootPart.Position = V3(0, 0, 20)
		local base = {
			connections = env.world.connections,
			tasks = env.scheduler:pending(),
			character = descendants(player.Character),
			boss = descendants(model),
			sent = #env.world.sent,
		}
		return env, player, Vfx, parent, model, base
	end

	local function assertClean(env, player, parent, model, base, label)
		T.eq(count(parent), 0, label .. ": nothing left in the effects folder")
		T.eq(descendants(player.Character), base.character, label .. ": nothing left in the hand")
		T.eq(descendants(model), base.boss, label .. ": nothing left on the enemy")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(#env.world.sent, base.sent, label .. ": no remote fired")
	end

	T.test("Fireball adapter: one variant per look version, labelled from Config/VfxLooks; gameplay numbers from Config/Abilities", function()
		local env, _, Vfx = client(true)
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		T.eq(byKey["Fireball/v1"].label, "Fireball (skill look) / v1 [active, approved]")
		T.eq(byKey["Fireball/v1"].version, "v1")
		T.eq(byKey["Fireball/v9"].label, "Fireball (skill look) / v9 [experimental]")
		T.eq(byKey["Fireball/v9"].version, "v9")
		T.eq(byKey["Fireball/v1"].element, "Fire")
		T.eq(byKey["Fireball/v1"].ability, "Fireball")
		local def = env.shared("Config.Abilities").Fireball
		T.eq(Vfx.get("Fireball").version, "v1", "the active version")
		T.near(Vfx.get("Fireball").duration, def.castTime + def.range / def.speed + def.status.duration + 1.1, 0.001, "longest path: full range, then the burn and its fade")
		T.eq(Vfx.get("Fireball").phases[2].at, def.castTime, "travel starts at the cast time")
	end)

	T.test("Fireball adapter: charge, flight, hit and burn in the server's order, then nothing is left", function()
		local env, player, Vfx, parent, model, base = fireballScene()
		local def = env.shared("Config.Abilities").Fireball
		local handle = Vfx.play("Fireball/v1", { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), targets = { model.HumanoidRootPart }, anchor = V3(0, 0, 20), model = model, caster = player })
		T.eq(handle.failed, false)
		T.ok(descendants(player.Character) > base.character, "the charge is in the caster's hand")
		T.ok(parent:FindFirstChild("FireballGather"), "charge holder in the lab folder, not in Runtime.Effects")
		T.no(parent:FindFirstChild("Projectile"), "nothing flies before the cast time")

		env.tick(def.castTime + 0.05)
		T.ok(parent:FindFirstChild("Projectile"), "the sphere leaves the hand at the cast time")
		T.no(parent:FindFirstChild("FireballImpact"))

		env.tick((20 - def.spawnOffset) / def.speed + 0.05) -- reaches the enemy 18 studs away
		T.ok(parent:FindFirstChild("FireballImpact"), "burst on the enemy")
		local burning = 0
		for _, item in model:GetDescendants() do
			if item.ClassName == "ParticleEmitter" then
				burning += 1
			end
		end
		T.ok(burning > 0, "the enemy burns")
		T.eq(handle.isDone(), false)

		env.tick(handle.duration)
		env.advance(0.5)
		T.eq(handle.isDone(), true)
		assertClean(env, player, parent, model, base, "after the declared duration")
		local runtime = env.find("Workspace"):FindFirstChild("Runtime")
		local gameFolder = runtime and runtime:FindFirstChild("Effects")
		T.eq(gameFolder and #gameFolder:GetChildren() or 0, 0, "the game's folder was never used")
	end)

	T.test("Fireball adapter: without a target it burns out at its range (Expired)", function()
		local env, player, Vfx, parent, model, base = fireballScene()
		local def = env.shared("Config.Abilities").Fireball
		local handle = Vfx.play("Fireball/v1", { parent = parent, origin = V3(0, 0, 0), direction = V3(1, 0, 0), targets = {}, caster = player })
		env.tick(def.castTime + def.range / def.speed - 0.1)
		T.no(parent:FindFirstChild("FireballImpact"), "still flying")
		env.tick(0.2)
		T.ok(parent:FindFirstChild("FireballImpact"), "burn-out at the end of the range")
		env.tick(handle.duration)
		assertClean(env, player, parent, model, base, "after burning out")
	end)

	T.test("Fireball adapter: stop() removes everything at once - during the charge, the flight and the burn", function()
		local env, player, Vfx, parent, model, base = fireballScene()
		local def = env.shared("Config.Abilities").Fireball
		local ctx = { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), targets = { model.HumanoidRootPart }, anchor = V3(0, 0, 20), model = model, caster = player }

		local charging = Vfx.play("Fireball/v1", ctx)
		env.tick(0.2)
		charging.stop()
		charging.stop()
		T.eq(count(parent), 0, "charge removed")
		T.eq(descendants(player.Character), base.character, "hand clean")

		local flying = Vfx.play("Fireball/v1", ctx)
		env.tick(def.castTime + 0.1)
		T.ok(parent:FindFirstChild("Projectile"))
		flying.stop()
		T.eq(count(parent), 0, "sphere removed mid-flight")

		local burning = Vfx.play("Fireball/v1", ctx)
		env.tick(def.castTime + 0.5)
		T.ok(descendants(model) > base.boss, "burning")
		burning.stop()
		T.eq(count(parent), 0, "burst removed")
		T.eq(descendants(model), base.boss, "burn removed at once")
		env.advance(6)
		assertClean(env, player, parent, model, base, "after the three stops")
	end)

	T.test("Fireball adapter: A/B - an experimental version plays its own stages, the active one stays v1", function()
		local env, player, Vfx, parent, model, base = fireballScene(true)
		local def = env.shared("Config.Abilities").Fireball
		local b = Vfx.play("Fireball/v9", { parent = parent, origin = V3(0, 0, 0), direction = V3(1, 0, 0), targets = {} })
		local a = Vfx.play("Fireball/v1", { parent = parent, origin = V3(0, 0, 10), direction = V3(1, 0, 0), targets = {} })
		env.tick(def.castTime + def.range / def.speed + 0.1)
		T.ok(parent:FindFirstChild("ProbeV2Impact"), "v9 draws its own impact")
		T.ok(parent:FindFirstChild("FireballImpact"), "v1 draws the official impact")
		T.eq(Vfx.get("Fireball").version, "v1")
		env.tick(math.max(a.duration, b.duration))
		assertClean(env, player, parent, model, base, "after the comparison")
	end)

	T.test("Fireball adapter: a version without its own Burn burns with the Burn the game shows; stop clears it", function()
		local env, player, Vfx, parent, model, base = fireballScene(true)
		local def = env.shared("Config.Abilities").Fireball
		local handle = Vfx.play("Fireball/v9", { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), targets = { model.HumanoidRootPart }, anchor = V3(0, 0, 20), model = model })
		env.tick(def.castTime + (20 - def.spawnOffset) / def.speed + 0.1)
		T.ok(parent:FindFirstChild("ProbeV2Impact"), "v9 impact")
		T.ok(descendants(model) > base.boss, "Burn v1 (active) on the enemy: Looks/Burn has no v9")
		handle.stop()
		T.eq(descendants(model), base.boss, "cleared by stop")
		env.advance(6)
		assertClean(env, player, parent, model, base, "after stop")
	end)

	T.test("Combat.client's bridge keeps the server contract: one Vfx.play per CombatFx kind", function()
		-- The bridge is a LocalScript (not loaded by the harness): check its source instead.
		local source = combatSource
		for _, kind in { "BossHit", "PlayerHit", "BossWindup", "Projectile", "BossAbility" } do
			T.ok(string.find(source, `Vfx.play("{kind}"`, 1, true), `fx.{kind} plays the "{kind}" effect`)
		end
		T.no(string.find(source, "Instance.new(\"Part\")", 1, true), "no effect geometry is built in Combat.client")
	end)

	T.test("Preload: each id asked once, a failure retried a limited number of times, then reported once", function()
		local env = T.env()
		env.boot({ ai = false })
		env.makeLocalPlayer(1)
		local Rules = env.shared("Config.GameConfig").Vfx.Preload
		local textures = env.shared("Config.VfxAssets").Textures
		textures.PreloadProbe = "rbxassetid://9503"
		local Preload = env.client("Vfx.Preload")
		local tasks = env.scheduler:pending()
		env.world.config.failAssets = { ["rbxassetid://9501"] = true, ["rbxassetid://9503"] = true }
		T.eq(Preload.ids({ "rbxassetid://9501", "rbxassetid://9502", "rbxassetid://9502", "", "rbxassetid://9503" }, "probe"), 3, "duplicates and empty ids skipped")
		T.eq(Preload.status("rbxassetid://9502"), "loaded")
		T.eq(Preload.status("rbxassetid://9501"), "pending", "failed once: waiting for the next attempt")
		T.eq(Preload.ids({ "rbxassetid://9502", "rbxassetid://9501" }), 0, "never asked twice in a session")
		env.world.config.failAssets = { ["rbxassetid://9503"] = true } -- 9501 is served now (late upload)
		env.tick(Rules.RetrySeconds + 0.1)
		T.eq(Preload.status("rbxassetid://9501"), "loaded", "the retry fetched it")
		local total = 0
		for attempt = 1, Rules.Attempts do
			total += Rules.RetrySeconds * attempt
		end
		env.tick(total)
		T.eq(Preload.status("rbxassetid://9503"), "failed", "gives up after the last attempt")
		local failed = env.logs("VFX_ASSET_PRELOAD_FAILED")
		T.eq(#failed, 1, "reported once")
		T.ok(string.find(failed[1], "PreloadProbe", 1, true), "with its Config/VfxAssets key: " .. failed[1])
		T.eq(env.scheduler:pending(), tasks, "no retry left behind")
		T.eq(Preload.textures({ "PreloadProbe", "NoSuchKey" }), 0, "keys resolve through Config/VfxAssets; unpublished ones skipped")
	end)

	T.test("Preload at start: the active look's textures (SkillEffects) and, on request, the registry assets", function()
		local env = T.env()
		env.boot({ ai = false })
		local catalog = env.shared("Config.VfxLooks")
		catalog.Fireball = { active = "v2", approved = { "v1", "v2" } }
		env.makeLocalPlayer(1)
		local textures = env.shared("Config.VfxAssets").Textures
		env.client("Vfx.SkillEffects")
		local Preload = env.client("Vfx.Preload")
		T.eq(Preload.status(textures.FireballV2Trail), "loaded", "Fireball v2 (active) fetched before the first cast")
		local Vfx = env.client("Vfx")
		T.ok(Vfx.preload("WaterStream") >= 0)
		for _, id in Vfx.get("WaterStream").assets do
			T.ok(Preload.status(id) ~= nil, "registry asset asked: " .. id)
		end
		T.eq(Vfx.preload("WaterStream"), 0, "the second call asks for nothing")
	end)
end
