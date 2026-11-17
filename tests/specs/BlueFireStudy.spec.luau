-- Blue Fire kit (client/Vfx/BlueFire) and its lab demonstrator (Effects/BlueFireStudy) on a fake client: registry
-- contract (a Fire variation, not a skill, not a new element), the impostor body, helix trails, the light within
-- budget and none on Low, strict images (no stand-in), and that every instance, connection, task and light is
-- gone at the end or on stop. The ids are fake: nothing here judges the art (look and cost are Studio tests).
return function(T)
	local V3 = T.Vector3.new

	local KEYS = { "BlueFireFlight", "BlueFireTongue", "BlueFireBurst", "BlueFireTrail" }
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
			textures[key] = if published then "rbxassetid://" .. (9500 + index) else ""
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
		local BlueFire = env.client("Vfx.BlueFire")
		T.eq(#parent:GetDescendants(), 0, label .. ": nothing left in the effects folder")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone (driver and impostor loop too)")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(BlueFire.stats(), { playing = 0, jobs = 0, lights = 0 }, label .. ": no play, job or light alive")
	end

	T.test("registry: BlueFireStudy A/B/C is a Fire variation demonstrator, not a skill; own and reused ids are preloaded", function()
		local env, Vfx = scene(true)
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "BlueFireStudy/A", "BlueFireStudy/B", "BlueFireStudy/C" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Fire", "a variation of Fire, not a new element")
		end
		T.eq(env.shared("Config.Abilities").BlueFireStudy, nil, "no skill of that name")
		T.no(Vfx.get("BlueFireStudy").ability, "no ability")
		T.eq(#Vfx.get("BlueFireStudy").assets, 6, "4 Blue Fire images + EarthChips and EarthDust reused")
		T.ok(Vfx.get("BlueFireStudy").duration > 0)
	end)

	T.test("A, B and C draw the body, trails, tongues and one light at High, none on Low, and leave nothing", function()
		local env, Vfx, parent, model, base = scene(true)
		local BlueFire = env.client("Vfx.BlueFire")

		local A = BlueFire.preset("A")
		local shot = Vfx.play("BlueFireStudy/A", ctx(parent, model))
		T.eq(shot.failed, false)
		env.tick(A.charge.seconds * 0.5)
		T.eq(#findAll(parent, "BillboardGui"), 1, "the squeezed mass is the impostor body")
		env.tick(A.charge.seconds * 0.5 + 0.05)
		T.eq(#findAll(parent, "Trail"), 2, "two helix trails at High")
		env.tick((20 - 1 - 1.4) / A.speed)
		T.eq(#findAll(parent, "BillboardGui"), 0, "the body goes at the impact")
		T.eq(#findAll(parent, "PointLight"), 1, "one light at the impact")
		env.tick(shot.duration)
		assertClean(env, parent, base, "A")

		local B = BlueFire.preset("B")
		local stream = Vfx.play("BlueFireStudy/B", ctx(parent, model))
		env.tick(B.open + 0.3)
		local rate = 0
		for _, emitter in findAll(parent, "ParticleEmitter") do
			rate += emitter.Rate
		end
		T.ok(rate > 0, "the stream emits")
		T.eq(BlueFire.stats().lights, 1)
		env.tick(stream.duration)
		assertClean(env, parent, base, "B")

		local C = BlueFire.preset("C")
		local eruption = Vfx.play("BlueFireStudy/C", ctx(parent, model))
		env.tick(C.gather.seconds * 0.5)
		T.eq(#findAll(parent, "BillboardGui"), 1, "the mass gathers before it erupts")
		env.tick(C.gather.seconds * 0.5 + 0.2)
		T.eq(#findAll(parent, "BillboardGui"), 0)
		T.eq(BlueFire.stats().lights, 1)
		env.tick(eruption.duration)
		assertClean(env, parent, base, "C")

		local low = Vfx.play("BlueFireStudy/A", ctx(parent, model, { tier = "Low" }))
		env.tick(A.charge.seconds + 0.05)
		T.eq(#findAll(parent, "Trail"), 1, "Low keeps one trail")
		env.tick((20 - 1 - 1.4) / A.speed)
		T.eq(BlueFire.stats().lights, 0, "no PointLight on Low")
		env.tick(low.duration)
		assertClean(env, parent, base, "A Low")
	end)

	T.test("stop at any moment, overlapping plays within the light budget, and unpublished images: nothing drawn, clean", function()
		local env, Vfx, parent, model, base = scene(true)
		local BlueFire = env.client("Vfx.BlueFire")
		for _, at in { 0.02, 0.4, 1.2 } do
			for _, key in { "BlueFireStudy/A", "BlueFireStudy/B", "BlueFireStudy/C" } do
				local handle = Vfx.play(key, ctx(parent, model))
				env.tick(at)
				handle.stop()
				env.tick(0.05)
				assertClean(env, parent, base, key .. " stopped at " .. at)
			end
		end
		local handles = {}
		for index = 1, 6 do
			handles[index] = Vfx.play("BlueFireStudy/C", ctx(parent, model, { seed = index }))
		end
		env.tick(BlueFire.preset("C").gather.seconds * 0.5)
		T.eq(env.world.connections, base.connections + 2 + 6, "one Heartbeat for every play, one loop for every impostor, a holder watch per impostor")
		env.tick(BlueFire.preset("C").gather.seconds * 0.5 + 0.2)
		T.ok(BlueFire.stats().lights <= BlueFire.preset("C").light.maxAlive, "never more lights than the shared budget")
		env.tick(handles[1].duration)
		assertClean(env, parent, base, "six overlapping")

		local env2, Vfx2, parent2, model2, base2 = scene(false)
		local handle = Vfx2.play("BlueFireStudy/A", ctx(parent2, model2))
		env2.tick(0.6)
		T.eq(#findAll(parent2, "BillboardGui") + #findAll(parent2, "Trail"), 0, "no stand-in for an unpublished image")
		T.ok(#env2.logs("VFX_BLUEFIRE_NOT_READY") >= 1, "said once per key")
		env2.tick(handle.duration)
		assertClean(env2, parent2, base2, "unpublished")
	end)

	T.test("tuning: tune/reset change only numbers", function()
		local env = scene(true)
		local BlueFire = env.client("Vfx.BlueFire")
		T.eq(BlueFire.tune("B", { outer = { rate = 20 } }), true)
		T.eq(BlueFire.preset("B").outer.rate, 20)
		T.eq(BlueFire.preset("B").outer.drag, env.client("Vfx.BlueFire.BlueFirePresets").B.outer.drag, "the rest kept")
		BlueFire.reset("B")
		T.eq(BlueFire.preset("B").outer.rate, 34)
		T.eq(BlueFire.tune("Z", {}), false)
		T.eq(BlueFire.forceTier("Ultra"), false)
	end)
end
