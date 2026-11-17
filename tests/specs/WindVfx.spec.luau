-- Wind kit (client/Vfx/Wind) and its lab demonstrator (Effects/WindStudy) on a fake client: registry contract
-- (Wind, not a skill), tapered camera-facing ribbons, pressure that opens and goes, detail by tier, strict
-- textures (no stand-in), the shared reserve and driver, and that every instance, connection and task is gone
-- at the end or on stop. The ids are fake: nothing here judges the art (look and cost are Studio tests).
return function(T)
	local V3 = T.Vector3.new

	local KEYS = { "WindStrands", "WindBand" }
	local FLOOR_Y = -3

	local function findAll(root, className: string): { any }
		local list = {}
		for _, item in root:GetDescendants() do
			if item.ClassName == className then
				table.insert(list, item)
			end
		end
		return list
	end

	local function scene(published: boolean)
		local env = T.env()
		env.boot({ ai = false })
		local textures = env.shared("Config.VfxAssets").Textures
		for index, key in KEYS do
			textures[key] = if published then "rbxassetid://" .. (9300 + index) else ""
		end
		env.world.config.raycast = function(origin, direction)
			if direction.Y == 0 then
				return nil
			end
			local t = (FLOOR_Y - origin.Y) / direction.Y
			if t < 0 or t > 1 then
				return nil
			end
			return { Position = origin + direction * t, Normal = V3(0, 1, 0), Distance = direction.Magnitude * t }
		end
		env.makeLocalPlayer(1)
		local Vfx = env.client("Vfx")
		local parent = env.world.Instance.new("Folder", env.find("Workspace"))
		parent.Name = "LabEffects"
		local model = env.world.makeRig("FakeTarget")
		model.PrimaryPart = model.HumanoidRootPart
		model.HumanoidRootPart.Position = V3(0, 0, 20)
		model.Parent = env.find("Workspace")
		local base = { connections = env.world.connections, tasks = env.scheduler:pending() }
		return env, Vfx, parent, model, base
	end

	local function ctx(parent, model, extra: { [string]: any }?)
		local out = { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), targets = { model.HumanoidRootPart }, anchor = V3(0, 0, 20), model = model, seed = 7, tier = "High" }
		for key, value in extra or {} do
			out[key] = value
		end
		return out
	end

	local function assertClean(env, parent, base, label)
		local Wind = env.client("Vfx.Wind")
		T.eq(#parent:GetDescendants(), 0, label .. ": nothing left in the effects folder")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone (the shared driver too)")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(Wind.stats(), { alive = 0, reserved = 0, playing = 0, jobs = 0 }, label .. ": no Beam alive, reserve drained")
	end

	T.test("registry: WindStudy A/B/C is a Wind demonstrator, not a skill; own and reused published ids are preloaded", function()
		local env, Vfx = scene(true)
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "WindStudy/A", "WindStudy/B", "WindStudy/C" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Wind")
		end
		T.eq(env.shared("Config.Abilities").WindStudy, nil, "no skill of that name")
		T.no(Vfx.get("WindStudy").ability, "no ability")
		T.eq(#Vfx.get("WindStudy").assets, 5, "2 Wind strips + spark, dust and chips reused")
		T.ok(Vfx.get("WindStudy").duration > 0)
	end)

	T.test("A, B and C draw tapered ribbons, open the pressure at the contact, and leave nothing", function()
		local env, Vfx, parent, model, base = scene(true)
		local Wind = env.client("Vfx.Wind")

		local A = Wind.preset("A")
		local blade = Vfx.play("WindStudy/A", ctx(parent, model))
		T.eq(blade.failed, false)
		env.tick(0.05)
		local beams = findAll(parent, "Beam")
		T.ok(#beams >= A.segments * 2, "edge + body (+ echoes) drawn as polylines")
		local tips = 0
		for _, beam in beams do
			if beam.Width0 == 0 or beam.Width1 == 0 then
				tips += 1
			end
		end
		T.ok(tips >= 2, "the crescent ends in sharp tips (zero width)")
		T.ok(#findAll(parent, "Trail") >= 2, "tip streaks")
		local flight = (20 - 1) / A.speed -- target at 20, stops 1 before (the origin is a bit ahead: earlier)
		env.tick(flight + A.pressure.open * 0.5)
		T.ok(Wind.stats().alive > 0, "pressure arcs open at the contact")
		env.tick(blade.duration)
		assertClean(env, parent, base, "A")

		local current = Vfx.play("WindStudy/B", ctx(parent, model))
		env.tick(0.2)
		T.ok(#findAll(parent, "Trail") >= 4, "band + 3 strands")
		T.ok(#findAll(parent, "ParticleEmitter") >= 2, "dragged streaks and specks")
		env.tick(current.duration)
		assertClean(env, parent, base, "B")

		local C = Wind.preset("C")
		local vortex = Vfx.play("WindStudy/C", ctx(parent, model))
		env.tick(C.formation + 0.1)
		local high = Wind.stats().alive
		T.eq(high, #C.ribbons * C.segments, "every ribbon of C drawn at High")
		env.tick(vortex.duration)
		assertClean(env, parent, base, "C")

		local low = Vfx.play("WindStudy/C", ctx(parent, model, { tier = "Low" }))
		env.tick(C.formation + 0.1)
		T.ok(Wind.stats().alive < high, "Low draws fewer ribbons and segments")
		env.tick(low.duration)
		assertClean(env, parent, base, "C Low")
	end)

	T.test("stop at any moment, overlapping plays, and unpublished strips: no ribbon, no stand-in, clean", function()
		local env, Vfx, parent, model, base = scene(true)
		local Wind = env.client("Vfx.Wind")
		for _, at in { 0.02, 0.3, 1.2 } do
			for _, key in { "WindStudy/A", "WindStudy/B", "WindStudy/C" } do
				local handle = Vfx.play(key, ctx(parent, model))
				env.tick(at)
				handle.stop()
				env.tick(0.05)
				assertClean(env, parent, base, key .. " stopped at " .. at)
			end
		end
		local a = Vfx.play("WindStudy/A", ctx(parent, model))
		local b = Vfx.play("WindStudy/B", ctx(parent, model, { seed = 8 }))
		local c = Vfx.play("WindStudy/C", ctx(parent, model, { seed = 9 }))
		env.tick(0.3)
		T.eq(Wind.stats().playing, 3)
		T.eq(env.world.connections, base.connections + 1, "one Heartbeat for every Wind play")
		env.tick(math.max(a.duration, b.duration, c.duration))
		assertClean(env, parent, base, "three overlapping")

		local env2, Vfx2, parent2, model2, base2 = scene(false)
		local handle = Vfx2.play("WindStudy/C", ctx(parent2, model2))
		env2.tick(1)
		T.eq(#findAll(parent2, "Beam"), 0, "no stand-in ribbon for an unpublished strip")
		T.ok(#env2.logs("VFX_WIND_NOT_READY") >= 1, "said once per key")
		env2.tick(handle.duration)
		assertClean(env2, parent2, base2, "unpublished")
	end)

	T.test("tuning and detail: tune/reset change only numbers; far from the camera draws as Low", function()
		local env, _, parent = scene(true)
		local Wind = env.client("Vfx.Wind")
		T.eq(Wind.tune("A", { echoes = { count = 1 } }), true)
		T.eq(Wind.preset("A").echoes.count, 1)
		T.eq(Wind.preset("A").echoes.scale, env.client("Vfx.Wind.WindPresets").A.echoes.scale, "the rest kept")
		Wind.reset("A")
		T.eq(Wind.preset("A").echoes.count, 2)
		T.eq(Wind.tune("Z", {}), false)
		T.eq(Wind.forceTier("Ultra"), false)
		local C = Wind.preset("C")
		local stop, seconds = Wind.play({ parent = parent, preset = "C", origin = V3(0, 0, 500), aim = V3(0, 0, 500), tier = "High", seed = 1 })
		T.ok(seconds > 0)
		env.tick(C.formation + 0.1)
		T.ok(Wind.stats().alive < #C.ribbons * C.segments, "far from the camera: drawn as Low")
		stop()
		T.eq(Wind.stats().alive, 0)
	end)
end
