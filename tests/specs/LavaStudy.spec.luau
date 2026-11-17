-- Lava kit (client/Vfx/Lava, on the Earth kit) and its lab demonstrator (Effects/LavaStudy) on a fake client:
-- registry contract (a study of Earth, not a skill), each preset drawing its layers and leaving nothing
-- behind, the not-ready path, A sticking to a wall, stop() at any moment, the rock pool shared with Earth
-- WITHOUT changing Earth's rocks, heat cooling the rocks, lights only within their budget, and tuning.
-- Ids and meshes are fake: nothing here judges the art or the cost (Studio).
return function(T)
	local V3 = T.Vector3.new
	local Enum = T.Enum

	local KEYS = { "LavaRock", "LavaPool", "LavaSplash", "LavaCrack", "EarthRock", "EarthDust", "EarthChips", "EarthCrack" }
	local MESHES = { "RockChunk1", "RockChunk2", "RockChunk3", "RockSpike1", "RockSpike2", "RockPillar", "RockSlab" }
	local FLOOR_Y = -3
	local WALL_Z = 12

	local function findAll(root, className: string): { any }
		local list = {}
		for _, item in root:GetDescendants() do
			if item.ClassName == className then
				table.insert(list, item)
			end
		end
		return list
	end

	local function rocks(root): { any }
		local list = {}
		for _, item in root:GetDescendants() do
			if table.find(MESHES, item.Name) then
				table.insert(list, item)
			end
		end
		return list
	end

	local function scene(opts: { [string]: any }?)
		opts = opts or {}
		local env = T.env()
		env.boot({ ai = false })
		local textures = env.shared("Config.VfxAssets").Textures
		local ids = {}
		for index, key in KEYS do
			ids[key] = if opts.published then "rbxassetid://" .. (9200 + index) else ""
			textures[key] = ids[key]
		end
		env.world.config.raycast = function(origin, direction)
			local best = nil
			local function consider(t: number, normal)
				if t >= 0 and t <= 1 and (best == nil or t < best.t) then
					best = { t = t, Position = origin + direction * t, Normal = normal, Distance = direction.Magnitude * t }
				end
			end
			if direction.Y ~= 0 then
				consider((FLOOR_Y - origin.Y) / direction.Y, V3(0, 1, 0))
			end
			if opts.wall and direction.Z ~= 0 and origin.Z <= WALL_Z then
				consider((WALL_Z - origin.Z) / direction.Z, V3(0, 0, -1))
			end
			return best
		end
		if opts.meshes then
			local storage = env.find("ReplicatedStorage")
			local assets = storage:FindFirstChild("Assets") or env.world.Instance.new("Folder", storage)
			assets.Name = "Assets"
			local vfx = assets:FindFirstChild("Vfx") or env.world.Instance.new("Folder", assets)
			vfx.Name = "Vfx"
			local earth = env.world.Instance.new("Folder", vfx)
			earth.Name = "Earth"
			for _, name in MESHES do
				local mesh = env.world.Instance.new("MeshPart", earth)
				mesh.Name = name
				mesh.Size = V3(1, 0.7, 0.6)
				mesh.Material = Enum.Material.Plastic
			end
		end
		env.makeLocalPlayer(1)
		local Vfx = env.client("Vfx")
		local parent = env.world.Instance.new("Folder", env.find("Workspace"))
		parent.Name = "LabEffects"
		local model = env.world.makeRig("FakeTarget")
		model.PrimaryPart = model.HumanoidRootPart
		model.HumanoidRootPart.Position = V3(0, 0, 20)
		model.Parent = env.find("Workspace")
		env.find("Workspace").CurrentCamera.CFrame = T.CFrame.lookAt(V3(0, 8, -12), V3(0, 0, 14))
		local base = { connections = env.world.connections, tasks = env.scheduler:pending(), target = #model:GetDescendants(), sent = #env.world.sent }
		return env, Vfx, parent, model, base, ids
	end

	local function ctxFor(parent, model, extra: { [string]: any }?)
		local ctx = { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), targets = { model.HumanoidRootPart }, anchor = V3(0, 0, 20), model = model, seed = 4, tier = "High" }
		for key, value in extra or {} do
			ctx[key] = value
		end
		return ctx
	end

	local function assertClean(env, parent, model, base, label: string)
		T.eq(#parent:GetDescendants(), 0, label .. ": nothing left in the effects folder")
		T.eq(#model:GetDescendants(), base.target, label .. ": nothing left on the target")
		T.eq(env.world.connections, base.connections, label .. ": the driver disconnected")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(#env.world.sent, base.sent, label .. ": no remote fired")
		T.eq(env.client("Vfx.Earth.EarthRocks").stats.reserve, 0, label .. ": the pooled reserve was emptied")
	end

	local function emittersOf(root, id: string): { any }
		local list = {}
		for _, emitter in findAll(root, "ParticleEmitter") do
			if emitter.Texture == id then
				table.insert(list, emitter)
			end
		end
		return list
	end

	T.test("registry: LavaStudy A/B/C are Earth demonstrators (Lava is a branch of Earth), not skills", function()
		local env, Vfx = scene()
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "LavaStudy/A", "LavaStudy/B", "LavaStudy/C" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Earth")
		end
		T.no(Vfx.get("LavaStudy").ability, "no ability")
		T.eq(env.shared("Config.Abilities").LavaStudy, nil, "no skill of that name")
		local Lava = env.client("Vfx.Lava")
		for _, name in { "A", "B", "C" } do
			T.ok(Lava.duration(name) > 1 and Vfx.get("LavaStudy").duration >= Lava.duration(name), name .. ": duration declared")
		end
	end)

	for _, name in { "A", "B", "C" } do
		T.test(`preset {name}: rocks in the LavaRock atlas, pools, splashes, ash, embers, at most 2 lights; then nothing left`, function()
			local env, Vfx, parent, model, base, ids = scene({ published = true, meshes = true })
			local handle = Vfx.play("LavaStudy/" .. name, ctxFor(parent, model))
			T.no(handle.failed)
			T.ok(handle.duration and handle.duration > 2, "a duration")
			local peak, lights, textured, smooth = 0, 0, true, true
			local seen = {}
			local elapsed = 0
			while elapsed < handle.duration + 0.5 do
				env.tick(1 / 30)
				elapsed += 1 / 30
				local list = rocks(parent)
				peak = math.max(peak, #list)
				for _, part in list do
					textured = textured and part.TextureID == ids.LavaRock
					smooth = smooth and part.Material == Enum.Material.SmoothPlastic
				end
				lights = math.max(lights, #findAll(parent, "PointLight"))
				for _, key in { "LavaPool", "LavaSplash", "LavaCrack", "EarthDust", "EarthChips" } do
					for _, emitter in emittersOf(parent, ids[key]) do
						if (emitter.Emitted or 0) > 0 then
							seen[key] = true
						end
					end
				end
				if elapsed > 0.5 and #parent:GetDescendants() == 0 then
					break
				end
			end
			T.ok(peak >= 2, `{name}: rocks drawn ({peak})`)
			T.ok(textured, `{name}: every rock wears LavaRock`)
			T.ok(smooth, `{name}: the rock material is the Lava one`)
			for _, key in { "LavaPool", "LavaSplash", "LavaCrack", "EarthDust", "EarthChips" } do
				T.ok(seen[key], `{name}: {key} drawn`)
			end
			T.ok(lights >= 1 and lights <= 2, `{name}: lights within the budget ({lights})`)
			T.eq(#env.logs("VFX_LAVA_NOT_READY"), 0, "everything ready: no warning")
			env.tick(0.3)
			assertClean(env, parent, model, base, name)
		end)
	end

	T.test("not ready: plain silhouettes, no particle layer, said once; still clean", function()
		local env, Vfx, parent, model, base = scene()
		Vfx.play("LavaStudy/B", ctxFor(parent, model))
		Vfx.play("LavaStudy/C", ctxFor(parent, model))
		local parts = 0
		for _ = 1, 60 do
			env.tick(1 / 30)
			parts = math.max(parts, #rocks(parent))
			T.eq(#findAll(parent, "ParticleEmitter"), 0, "no stand-in textures")
			T.eq(#findAll(parent, "MeshPart"), 0)
		end
		T.ok(parts > 0, "silhouettes drawn")
		T.eq(#env.logs("VFX_LAVA_NOT_READY"), 1, "said once")
		env.tick(10)
		assertClean(env, parent, model, base, "not ready")
	end)

	T.test("A sticks to a wall in the way: a pool flat on the wall, a drip pool on the floor, nothing through", function()
		local env, Vfx, parent, model, base, ids = scene({ published = true, meshes = true, wall = true })
		Vfx.play("LavaStudy/A", ctxFor(parent, model))
		local farthest, onWall, onFloor = 0, false, false
		for _ = 1, 120 do
			env.tick(1 / 60)
			for _, part in rocks(parent) do
				farthest = math.max(farthest, part.CFrame.Position.Z)
			end
			for _, emitter in emittersOf(parent, ids.LavaPool) do
				local attachment = emitter.Parent
				local world = attachment.Parent.CFrame * attachment.CFrame
				if math.abs(world.Position.Z - WALL_Z) < 0.2 and world.UpVector.Z < -0.95 then
					onWall = true
				elseif math.abs(world.Position.Y - FLOOR_Y) < 0.2 and world.UpVector.Y > 0.95 then
					onFloor = true
				end
			end
		end
		T.ok(farthest <= WALL_Z + 2, `nothing beyond the wall ({farthest})`)
		T.ok(onWall, "a pool flat on the wall")
		T.ok(onFloor, "a drip pool on the floor")
		env.tick(8)
		assertClean(env, parent, model, base, "wall")
	end)

	T.test("stop() during the throw, the flow or the eruption removes everything now", function()
		for _, case in { { "A", 0.2 }, { "A", 0.9 }, { "B", 1 }, { "C", 0.4 }, { "C", 1.5 } } do
			local env, Vfx, parent, model, base = scene({ published = true, meshes = true })
			local handle = Vfx.play("LavaStudy/" .. case[1], ctxFor(parent, model))
			env.tick(case[2])
			T.ok(#parent:GetDescendants() > 0, `{case[1]} @{case[2]}: something drawn`)
			handle.stop()
			handle.stop()
			assertClean(env, parent, model, base, `{case[1]} stopped at {case[2]}`)
		end
	end)

	T.test("the rock pool is shared with Earth, and an Earth rock taken after Lava is Earth again", function()
		local env, Vfx, parent, model, base, ids = scene({ published = true, meshes = true })
		Vfx.play("LavaStudy/C", ctxFor(parent, model))
		env.tick(4.6) -- the vent rocks have sunk back into the reserve
		Vfx.play("EarthStudy/B", ctxFor(parent, model, { anchor = V3(6, 0, 20) }))
		local earthOk, checked = true, 0
		for _ = 1, 30 do
			env.tick(1 / 30)
			for _, part in rocks(parent) do
				if part.Parent and part.Parent.Name == "EarthStudy" then
					checked += 1
					earthOk = earthOk and part.TextureID == ids.EarthRock and part.Material == Enum.Material.Plastic
				end
			end
		end
		T.ok(checked > 0, "Earth rocks drawn")
		T.ok(earthOk, "Earth rocks keep the EarthRock atlas and their own material")
		env.tick(8)
		T.ok(env.client("Vfx.Earth").lastReport.reused > 0, "rocks went from one kit to the other")
		assertClean(env, parent, model, base, "shared pool")
	end)

	T.test("heat: thrown pieces start hot and end cold, in steps", function()
		local env, Vfx, parent, model = scene({ published = true, meshes = true })
		local heat = env.client("Vfx.Lava.LavaPresets").Common.heat
		Vfx.play("LavaStudy/C", ctxFor(parent, model))
		local hot, cold = false, false
		for _ = 1, 150 do
			env.tick(1 / 30)
			for _, part in rocks(parent) do
				hot = hot or part.Color == heat.hot
				cold = cold or part.Color == heat.cold
			end
		end
		T.ok(hot, "a piece came out hot")
		T.ok(cold, "a piece cooled to the crust colour")
	end)

	T.test("device tier Low: no light (lights start at detail 2)", function()
		local function run(tier: string): number
			local env, Vfx, parent, model = scene({ published = true, meshes = true })
			Vfx.play("LavaStudy/C", ctxFor(parent, model, { tier = tier }))
			local lights = 0
			for _ = 1, 60 do
				env.tick(1 / 20)
				lights = math.max(lights, #findAll(parent, "PointLight"))
			end
			return lights
		end
		local highLights = run("High")
		local lowLights = run("Low")
		T.ok(highLights >= 1, "High lights the vent")
		T.eq(lowLights, 0, "Low never lights")
	end)

	T.test("tune changes a preset for the next plays only; reset restores it", function()
		local env = scene()
		local Lava = env.client("Vfx.Lava")
		local before = Lava.preset("A").size
		T.ok(Lava.tune("A", { size = before * 2, impact = { cone = 10 } }))
		T.eq(Lava.preset("A").size, before * 2)
		T.eq(Lava.preset("A").impact.cone, 10)
		T.eq(Lava.preset("A").impact.fragments, env.client("Vfx.Lava.LavaPresets").A.impact.fragments, "other fields kept")
		T.no(Lava.tune("Nope", {}))
		Lava.reset("A")
		T.eq(Lava.preset("A").size, before)
	end)
end
