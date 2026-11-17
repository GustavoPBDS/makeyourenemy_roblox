-- Light kit (client/Vfx/Light) and its lab demonstrator (Effects/LightStudy) on a fake client: registry
-- contract (Light, not a skill), tapered rays on the shared ribbon pool, the residual light within budget and
-- none on Low, strict textures (no stand-in), and that every instance, connection, task and light is gone at
-- the end or on stop. The ids are fake: nothing here judges the art (look and cost are Studio tests).
return function(T)
	local V3 = T.Vector3.new

	local KEYS = { "LightStar", "LightRay", "LightBeam", "LightRing" }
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
			textures[key] = if published then "rbxassetid://" .. (9400 + index) else ""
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
		local Light = env.client("Vfx.Light")
		T.eq(#parent:GetDescendants(), 0, label .. ": nothing left in the effects folder")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone (the shared driver too)")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(Light.stats(), { alive = 0, reserved = 0, playing = 0, jobs = 0, lights = 0 }, label .. ": no Beam or light alive, reserve drained")
	end

	T.test("registry: LightStudy A/B/C is a Light demonstrator, not a skill; own and reused published ids are preloaded", function()
		local env, Vfx = scene(true)
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "LightStudy/A", "LightStudy/B", "LightStudy/C" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Light")
		end
		T.eq(env.shared("Config.Abilities").LightStudy, nil, "no skill of that name")
		T.no(Vfx.get("LightStudy").ability, "no ability")
		T.eq(#Vfx.get("LightStudy").assets, 5, "4 Light images + IceGlint reused")
		T.ok(Vfx.get("LightStudy").duration > 0)
	end)

	T.test("A, B and C draw sharp rays and one light at High, none on Low, and leave nothing", function()
		local env, Vfx, parent, model, base = scene(true)
		local Light = env.client("Vfx.Light")

		local A = Light.preset("A")
		local shot = Vfx.play("LightStudy/A", ctx(parent, model))
		T.eq(shot.failed, false)
		env.tick(A.charge.seconds * 0.5)
		local tips = 0
		for _, beam in findAll(parent, "Beam") do
			if beam.Width0 == 0 or beam.Width1 == 0 then
				tips += 1
			end
		end
		T.ok(tips >= 2, "converging rays end in sharp tips (zero width)")
		env.tick(A.charge.seconds * 0.5 + (20 - 1 - 1.4) / A.speed + 0.05)
		T.eq(#findAll(parent, "PointLight"), 1, "one residual light at the impact")
		T.ok(#findAll(parent, "ParticleEmitter") >= 3, "star, ring and sparkles")
		env.tick(shot.duration)
		assertClean(env, parent, base, "A")

		local B = Light.preset("B")
		local beam = Vfx.play("LightStudy/B", ctx(parent, model))
		env.tick(B.prepare.seconds + B.beam.open + 0.3)
		local textures = {}
		for _, item in findAll(parent, "Beam") do
			textures[item.Texture] = true
		end
		T.ok(textures["rbxassetid://9403"] and textures["rbxassetid://9402"], "the structured beam body and the thin arcs / rays")
		T.eq(Light.stats().lights, 1, "the beam keeps one light where it hits")
		env.tick(beam.duration)
		assertClean(env, parent, base, "B")

		local C = Light.preset("C")
		local burst = Vfx.play("LightStudy/C", ctx(parent, model))
		env.tick(C.gather.seconds + C.rays.open + 0.02)
		local high = Light.stats().alive
		T.ok(high > 0, "divergent rays drawn")
		T.eq(Light.stats().lights, 1)
		env.tick(burst.duration)
		assertClean(env, parent, base, "C")

		local low = Vfx.play("LightStudy/C", ctx(parent, model, { tier = "Low" }))
		env.tick(C.gather.seconds + C.rays.open + 0.02)
		T.ok(Light.stats().alive < high, "Low draws fewer rays and segments")
		T.eq(Light.stats().lights, 0, "no PointLight on Low")
		env.tick(low.duration)
		assertClean(env, parent, base, "C Low")
	end)

	T.test("stop at any moment, overlapping plays within the light budget, and unpublished images: nothing drawn, clean", function()
		local env, Vfx, parent, model, base = scene(true)
		local Light = env.client("Vfx.Light")
		for _, at in { 0.02, 0.5, 1.2 } do
			for _, key in { "LightStudy/A", "LightStudy/B", "LightStudy/C" } do
				local handle = Vfx.play(key, ctx(parent, model))
				env.tick(at)
				handle.stop()
				env.tick(0.05)
				assertClean(env, parent, base, key .. " stopped at " .. at)
			end
		end
		local handles = {}
		for index = 1, 6 do
			handles[index] = Vfx.play("LightStudy/C", ctx(parent, model, { seed = index }))
		end
		env.tick(Light.preset("C").gather.seconds + 0.1)
		T.eq(Light.stats().lights, Light.preset("C").light.maxAlive, "never more lights than the shared budget")
		T.eq(env.world.connections, base.connections + 1, "one Heartbeat for every Light play")
		env.tick(handles[1].duration)
		assertClean(env, parent, base, "six overlapping")

		local env2, Vfx2, parent2, model2, base2 = scene(false)
		local handle = Vfx2.play("LightStudy/B", ctx(parent2, model2))
		env2.tick(1)
		T.eq(#findAll(parent2, "Beam"), 0, "no stand-in for an unpublished strip")
		T.ok(#env2.logs("VFX_LIGHT_NOT_READY") >= 1, "said once per key")
		env2.tick(handle.duration)
		assertClean(env2, parent2, base2, "unpublished")
	end)

	T.test("tuning: tune/reset change only numbers", function()
		local env = scene(true)
		local Light = env.client("Vfx.Light")
		T.eq(Light.tune("A", { trail = { echoes = 1 } }), true)
		T.eq(Light.preset("A").trail.echoes, 1)
		T.eq(Light.preset("A").trail.width, env.client("Vfx.Light.LightPresets").A.trail.width, "the rest kept")
		Light.reset("A")
		T.eq(Light.preset("A").trail.echoes, 2)
		T.eq(Light.tune("Z", {}), false)
		T.eq(Light.forceTier("Ultra"), false)
	end)
end
