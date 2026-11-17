-- Earth kit (client/Vfx/Earth) and its lab demonstrator (Effects/EarthStudy) on a fake client: registry
-- contract (a study, not a skill), each preset drawing its layers and leaving nothing behind (instances,
-- connections, the pooled reserve), the not-ready path (plain silhouettes, no stand-in textures), A breaking
-- on a wall, stop() at any moment, rocks reused between overlapping plays, detail by size on screen and by
-- device tier, and live tuning. Ids and meshes are fake: nothing here judges the art or the cost (Studio).
return function(T)
	local V3 = T.Vector3.new

	local KEYS = { "EarthRock", "EarthDust", "EarthChips", "EarthCrack" }
	local MESHES = { "RockChunk1", "RockChunk2", "RockChunk3", "RockSpike1", "RockSpike2", "RockPillar", "RockSlab" }
	local FLOOR_Y = -3
	local WALL_Z = 12

	local function findAll(root, className: string, name: string?): { any }
		local list = {}
		for _, item in root:GetDescendants() do
			if item.ClassName == className and (name == nil or item.Name == name) then
				table.insert(list, item)
			end
		end
		return list
	end

	local function emitted(root): number
		local total = 0
		for _, emitter in findAll(root, "ParticleEmitter") do
			total += emitter.Emitted or 0
		end
		return total
	end

	local function rocks(root): number
		local total = 0
		for _, item in root:GetDescendants() do
			if table.find(MESHES, item.Name) then
				total += 1
			end
		end
		return total
	end

	-- opts: published (texture ids), meshes (imported MeshParts), wall (between the caster and the target)
	local function scene(opts: { [string]: any }?)
		opts = opts or {}
		local env = T.env()
		env.boot({ ai = false })
		local textures = env.shared("Config.VfxAssets").Textures
		local ids = {}
		for index, key in KEYS do
			ids[key] = if opts.published then "rbxassetid://" .. (9100 + index) else ""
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
			end
		end
		local player = env.makeLocalPlayer(1)
		local Vfx = env.client("Vfx")
		local parent = env.world.Instance.new("Folder", env.find("Workspace"))
		parent.Name = "LabEffects"
		local model = env.world.makeRig("FakeTarget")
		model.PrimaryPart = model.HumanoidRootPart
		model.HumanoidRootPart.Position = V3(0, 0, 20)
		model.Parent = env.find("Workspace")
		env.find("Workspace").CurrentCamera.CFrame = T.CFrame.lookAt(V3(0, 8, -12), V3(0, 0, 14))
		local base = {
			connections = env.world.connections,
			tasks = env.scheduler:pending(),
			target = #model:GetDescendants(),
			sent = #env.world.sent,
		}
		return env, player, Vfx, parent, model, base, ids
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
		local Rocks = env.client("Vfx.Earth.EarthRocks")
		T.eq(Rocks.stats.reserve, 0, label .. ": the pooled reserve was emptied")
	end

	T.test("registry: EarthStudy A/B/C are Earth demonstrators, not skills", function()
		local env, _, Vfx = scene()
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "EarthStudy/A", "EarthStudy/B", "EarthStudy/C" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Earth")
		end
		T.no(Vfx.get("EarthStudy").ability, "no ability")
		T.eq(env.shared("Config.Abilities").EarthStudy, nil, "no skill of that name")
		local Earth = env.client("Vfx.Earth")
		for _, name in { "A", "B", "C" } do
			T.ok(Earth.duration(name) > 1 and Vfx.get("EarthStudy").duration >= Earth.duration(name), name .. ": duration declared")
		end
	end)

	for _, name in { "A", "B", "C" } do
		T.test(`preset {name}: meshes with the EarthRock atlas, a crack, dust and chips; then nothing left`, function()
			local env, _, Vfx, parent, model, base, ids = scene({ published = true, meshes = true })
			local handle = Vfx.play("EarthStudy/" .. name, ctxFor(parent, model))
			T.no(handle.failed)
			T.ok(handle.duration and handle.duration > 1, "a duration")
			local peak, decals, textured = 0, 0, true
			local elapsed = 0
			while elapsed < handle.duration + 0.2 do
				env.tick(1 / 30)
				elapsed += 1 / 30
				peak = math.max(peak, rocks(parent))
				decals = math.max(decals, #findAll(parent, "Decal"))
				for _, part in findAll(parent, "MeshPart") do
					textured = textured and part.TextureID == ids.EarthRock
				end
				if elapsed > 0.5 and #parent:GetDescendants() == 0 then
					break
				end
			end
			T.ok(peak >= 2, `{name}: rocks drawn ({peak})`)
			T.ok(decals >= 1, `{name}: a crack`)
			T.ok(textured, `{name}: every rock wears the atlas`)
			T.ok(env.client("Vfx.Earth").lastReport ~= nil, `{name}: cost line`)
			T.eq(#env.logs("VFX_EARTH_NOT_READY"), 0, "everything ready: no warning")
			env.tick(0.2)
			assertClean(env, parent, model, base, name)
		end)
	end

	T.test("not ready: plain silhouettes, no textured layer, said once; still clean", function()
		local env, _, Vfx, parent, model, base = scene()
		Vfx.play("EarthStudy/B", ctxFor(parent, model))
		Vfx.play("EarthStudy/C", ctxFor(parent, model))
		local parts, meshes = 0, 0
		for _ = 1, 60 do
			env.tick(1 / 30)
			parts = math.max(parts, #findAll(parent, "Part", "RockChunk1") + #findAll(parent, "Part", "RockSpike1"))
			meshes += #findAll(parent, "MeshPart")
			T.eq(#findAll(parent, "Decal"), 0, "no crack without its texture")
			T.eq(#findAll(parent, "ParticleEmitter"), 0, "no dust or chips without their textures")
		end
		T.ok(parts > 0, "silhouettes drawn")
		T.eq(meshes, 0)
		T.eq(#env.logs("VFX_EARTH_NOT_READY"), 1, "said once")
		env.tick(6)
		assertClean(env, parent, model, base, "not ready")
	end)

	T.test("A breaks on a wall in the way: fragments and crack at the wall, nothing goes through", function()
		local env, _, Vfx, parent, model, base = scene({ published = true, meshes = true, wall = true })
		local Presets = env.client("Vfx.Earth.EarthPresets")
		Vfx.play("EarthStudy/A", ctxFor(parent, model))
		local farthest, crackAtWall = 0, false
		for _ = 1, 90 do
			env.tick(1 / 60)
			for _, part in parent:GetDescendants() do
				if table.find(MESHES, part.Name) then
					farthest = math.max(farthest, part.CFrame.Position.Z)
				elseif part.Name == "Crack" and math.abs(part.CFrame.Position.Z - WALL_Z) < 0.2 then
					crackAtWall = true
					T.ok(math.abs(part.CFrame.UpVector.Z + 1) < 0.05, "the crack faces back, out of the wall")
				end
			end
		end
		T.ok(farthest <= WALL_Z + Presets.A.size, `nothing beyond the wall ({farthest})`)
		T.ok(crackAtWall, "a crack on the wall")
		env.tick(4)
		assertClean(env, parent, model, base, "wall")
	end)

	T.test("stop() during the rise, the throw or the eruption removes everything now", function()
		for _, case in { { "A", 0.15 }, { "A", 0.4 }, { "B", 0.5 }, { "C", 0.3 }, { "C", 1.2 } } do
			local env, _, Vfx, parent, model, base = scene({ published = true, meshes = true })
			local handle = Vfx.play("EarthStudy/" .. case[1], ctxFor(parent, model))
			env.tick(case[2])
			T.ok(#parent:GetDescendants() > 0, `{case[1]} @{case[2]}: something drawn`)
			handle.stop()
			handle.stop() -- twice is fine
			assertClean(env, parent, model, base, `{case[1]} stopped at {case[2]}`)
		end
	end)

	T.test("overlapping plays reuse each other's rocks; the reserve is emptied when the last ends", function()
		local env, _, Vfx, parent, model, base = scene({ published = true, meshes = true })
		Vfx.play("EarthStudy/B", ctxFor(parent, model))
		env.tick(1.6) -- the first one's small rocks broke and went back to the reserve
		Vfx.play("EarthStudy/B", ctxFor(parent, model, { anchor = V3(6, 0, 20) }))
		env.tick(5)
		local report = env.client("Vfx.Earth").lastReport
		T.eq(report.peakActive, 2)
		T.ok(report.reused > 0, `the second took rocks from the reserve ({report.reused})`)
		assertClean(env, parent, model, base, "overlap")
	end)

	T.test("near and alone keeps detail 3; far away draws less; lod = false keeps everything", function()
		local function run(cameraZ: number, extra: { [string]: any }?): any
			local env, _, Vfx, parent, model = scene({ published = true, meshes = true })
			env.find("Workspace").CurrentCamera.CFrame = T.CFrame.lookAt(V3(0, 8, cameraZ), V3(0, 0, 20))
			Vfx.play("EarthStudy/C", ctxFor(parent, model, extra))
			env.tick(5)
			return env.client("Vfx.Earth").lastReport
		end
		local near, far, farNoLod = run(-12), run(-900), run(-900, { lod = false })
		T.eq(near.detail, "3:1 2:0 1:0 0:0")
		T.ok(far.partsPeak < near.partsPeak, `far {far.partsPeak} < near {near.partsPeak}`)
		T.eq(farNoLod.detail, "3:1 2:0 1:0 0:0")
		T.eq(farNoLod.partsPeak, near.partsPeak, "without LOD a far play draws what a near one does")
		T.eq(near.outlinesPeak, 1, "the near play is outlined")
	end)

	T.test("device tier: Low draws less than High and never outlines", function()
		local function run(tier: string): any
			local env, _, Vfx, parent, model = scene({ published = true, meshes = true })
			Vfx.play("EarthStudy/B", ctxFor(parent, model, { tier = tier }))
			env.tick(5)
			return env.client("Vfx.Earth").lastReport
		end
		local high, low = run("High"), run("Low")
		T.ok(low.partsPeak < high.partsPeak, `Low {low.partsPeak} < High {high.partsPeak}`)
		T.eq(low.outlinesPeak, 0)
	end)

	T.test("tune changes a preset for the next plays only on this client; reset restores it", function()
		local env = scene()
		local Earth = env.client("Vfx.Earth")
		local before = Earth.preset("A").size
		T.ok(Earth.tune("A", { size = before * 2, impact = { cone = 10 } }))
		T.eq(Earth.preset("A").size, before * 2)
		T.eq(Earth.preset("A").impact.cone, 10)
		T.eq(Earth.preset("A").impact.fragments, env.client("Vfx.Earth.EarthPresets").A.impact.fragments, "other fields kept")
		T.no(Earth.tune("Nope", {}))
		Earth.reset("A")
		T.eq(Earth.preset("A").size, before)
	end)
end
