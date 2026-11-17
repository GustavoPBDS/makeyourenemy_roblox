-- Darkness kit (client/Vfx/Darkness) and its lab demonstrator (Effects/DarknessStudy) on a fake client: registry
-- contract (Darkness, not a skill), masses composited in three layers (rim / band / core cells) on camera-facing
-- and ground canvases, tendrils as ribbons, detail by tier, strict textures (no stand-in), the shared reserves and
-- driver, and that every instance, connection and task is gone at the end or on stop. The ids are fake: nothing
-- here judges the art (look, angles and cost are Studio tests).
return function(T)
	local V3 = T.Vector3.new

	local KEYS = { "DarknessMass", "DarknessTendril", "DarknessFleck" }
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

	local function shown(root, z: number?): number
		local n = 0
		for _, item in findAll(root, "ImageLabel") do
			if item.Visible and (z == nil or item.ZIndex == z) then
				n += 1
			end
		end
		return n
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
		local Darkness = env.client("Vfx.Darkness")
		T.eq(#parent:GetDescendants(), 0, label .. ": nothing left in the effects folder")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone (the shared driver too)")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(Darkness.stats(), { labels = 0, canvases = 0, beams = 0, ribbons = 0, playing = 0, jobs = 0 }, label .. ": nothing alive, reserves drained")
	end

	T.test("registry: DarknessStudy A/B/C is a Darkness demonstrator, not a skill; own and reused published ids are preloaded", function()
		local env, Vfx = scene(true)
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "DarknessStudy/A", "DarknessStudy/B", "DarknessStudy/C" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Darkness")
		end
		T.eq(env.shared("Config.Abilities").DarknessStudy, nil, "no skill of that name")
		T.no(Vfx.get("DarknessStudy").ability, "no ability")
		T.eq(#Vfx.get("DarknessStudy").assets, 4, "3 Darkness textures + the Lightning spark reused")
		T.ok(Vfx.get("DarknessStudy").duration > 0)
	end)

	T.test("A, B and C: masses in three layers on their canvases, tendrils, stains; nothing left", function()
		local env, Vfx, parent, model, base = scene(true)
		local Darkness = env.client("Vfx.Darkness")

		local A = Darkness.preset("A")
		local bolt = Vfx.play("DarknessStudy/A", ctx(parent, model))
		T.eq(bolt.failed, false)
		env.tick(A.charge.time * 0.5)
		T.eq(#findAll(parent, "BillboardGui"), 1, "the mass gathers at the hand on one camera-facing canvas")
		local rim, band, core = shown(parent, 1), shown(parent, 2), shown(parent, 3)
		T.ok(rim > 0 and rim == band and band == core, "every lobe drawn three times: rim under band under core")
		for _, item in findAll(parent, "ImageLabel") do
			if item.Visible and item.ZIndex == 3 then
				T.ok(item.ImageRectOffset.Y >= 512, "the core layer uses the eroded cells")
			end
		end
		env.tick(A.charge.time * 0.5 + A.pause + 0.2)
		T.ok(Darkness.stats().beams > 0, "tendrils swim behind it in flight")
		env.tick(19 / A.speed)
		T.eq(#findAll(parent, "SurfaceGui"), 1, "a stain on the surface it hit")
		env.tick(bolt.duration)
		assertClean(env, parent, base, "A")

		local B = Darkness.preset("B")
		local current = Vfx.play("DarknessStudy/B", ctx(parent, model))
		env.tick(B.emerge + 0.4)
		T.eq(#findAll(parent, "SurfaceGui"), 2, "a stain at the caster and one under the target")
		T.ok(Darkness.stats().beams > 0, "the currents creep out")
		local low = math.huge
		for _, point in findAll(parent, "Attachment") do
			low = math.min(low, point.WorldPosition.Y)
		end
		T.ok(low < FLOOR_Y + 1, "they run over the floor")
		env.tick(current.duration)
		assertClean(env, parent, base, "B")

		local C = Darkness.preset("C")
		local vortex = Vfx.play("DarknessStudy/C", ctx(parent, model))
		env.tick(C.open + C.gather * 0.5)
		T.eq(#findAll(parent, "BillboardGui"), 1 + 4, "the core and the satellites drifting in")
		T.ok(Darkness.stats().beams > 0, "streams spiral in")
		local high = Darkness.stats().labels
		env.tick(vortex.duration)
		assertClean(env, parent, base, "C")

		local lowPlay = Vfx.play("DarknessStudy/C", ctx(parent, model, { tier = "Low" }))
		env.tick(C.open + C.gather * 0.5)
		T.ok(Darkness.stats().labels < high, "Low draws fewer lobes and satellites")
		env.tick(lowPlay.duration)
		assertClean(env, parent, base, "C Low")
	end)

	T.test("stop at any moment, overlapping plays, and unpublished textures: no stand-in, clean", function()
		local env, Vfx, parent, model, base = scene(true)
		local Darkness = env.client("Vfx.Darkness")
		for _, at in { 0.05, 0.7, 1.4, 2.3 } do
			for _, key in { "DarknessStudy/A", "DarknessStudy/B", "DarknessStudy/C" } do
				local handle = Vfx.play(key, ctx(parent, model))
				env.tick(at)
				handle.stop()
				env.tick(0.05)
				assertClean(env, parent, base, key .. " stopped at " .. at)
			end
		end
		local a = Vfx.play("DarknessStudy/A", ctx(parent, model))
		local b = Vfx.play("DarknessStudy/B", ctx(parent, model, { seed = 8 }))
		local c = Vfx.play("DarknessStudy/C", ctx(parent, model, { seed = 9 }))
		env.tick(1)
		T.eq(Darkness.stats().playing, 3)
		T.eq(env.world.connections, base.connections + 1, "one Heartbeat for every Darkness play")
		env.tick(math.max(a.duration, b.duration, c.duration))
		assertClean(env, parent, base, "three overlapping")

		local env2, Vfx2, parent2, model2, base2 = scene(false)
		local handle = Vfx2.play("DarknessStudy/C", ctx(parent2, model2))
		env2.tick(1.2)
		T.eq(#findAll(parent2, "ImageLabel"), 0, "no stand-in mass")
		T.eq(#findAll(parent2, "Beam"), 0, "no stand-in tendril")
		T.ok(#env2.logs("VFX_DARKNESS_NOT_READY") >= 1, "said once per key")
		env2.tick(handle.duration)
		assertClean(env2, parent2, base2, "unpublished")
	end)

	T.test("tuning and detail: tune/reset change only numbers; far from the camera draws as Low", function()
		local env, _, parent = scene(true)
		local Darkness = env.client("Vfx.Darkness")
		T.eq(Darkness.tune("C", { core = { radius = 2 } }), true)
		T.eq(Darkness.preset("C").core.radius, 2)
		T.eq(Darkness.preset("C").core.span, env.client("Vfx.Darkness.DarknessPresets").C.core.span, "the rest kept")
		Darkness.reset("C")
		T.eq(Darkness.preset("C").core.radius, 1.25)
		T.eq(Darkness.tune("Z", {}), false)
		T.eq(Darkness.forceTier("Ultra"), false)
		local C = Darkness.preset("C")
		local stop, seconds = Darkness.play({ parent = parent, preset = "C", origin = V3(0, 0, 500), aim = V3(0, 0, 500), tier = "High", seed = 1 })
		T.ok(seconds > 0)
		env.tick(C.open + C.gather * 0.5)
		T.eq(#findAll(parent, "BillboardGui"), 1 + C.quality.Low.satellites, "far from the camera: drawn as Low")
		stop()
		T.eq(Darkness.stats().labels, 0)
	end)
end
