-- Ice kit (client/Vfx/Ice) and its lab demonstrator (Effects/IceStudy) on a fake client: registry contract
-- (a Water branch, not a skill), crystals built from triangle plates in flat tones and growing in held steps,
-- cracks before the break, the break reusing the crystal's own plates, detail by tier, strict textures, the
-- shared reserve and driver, and that every instance, connection and task is gone at the end or on stop.
-- The ids are fake: nothing here judges the art (look, orientation and cost are Studio tests).
return function(T)
	local V3 = T.Vector3.new

	local KEYS = { "IceShard", "IceMist", "IceFrost", "IceCrack1", "IceCrack2", "IceGlint", "IceStreak" }
	local FLOOR_Y = -3

	local function findAll(root, className: string, name: string?): { any }
		local list = {}
		for _, item in root:GetDescendants() do
			if item.ClassName == className and (name == nil or item.Name == name) then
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
			textures[key] = if published then "rbxassetid://" .. (9100 + index) else ""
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
		local player = env.makeLocalPlayer(1)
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
		local Ice = env.client("Vfx.Ice")
		T.eq(#parent:GetDescendants(), 0, label .. ": nothing left in the effects folder")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone (the shared driver too)")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(Ice.stats(), { alive = 0, reserved = 0, playing = 0 }, label .. ": no plate alive, reserve drained")
	end

	T.test("registry: IceStudy A/B/C is a Water-branch demonstrator, not a skill; published ids are preloaded", function()
		local env, Vfx = scene(true)
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "IceStudy/A", "IceStudy/B", "IceStudy/C" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Water", "Ice is a visual branch of Water")
		end
		T.eq(env.shared("Config.Abilities").IceStudy, nil, "no skill of that name")
		T.no(Vfx.get("IceStudy").ability, "no ability")
		T.eq(#Vfx.get("IceStudy").assets, #KEYS, "every published Ice texture is declared for the preload")
		T.ok(Vfx.get("IceStudy").duration > 0)
	end)

	T.test("B: a line of spikes, then a fan in flat tones grown in held steps; cracks; its own plates fly; nothing left", function()
		local env, Vfx, parent, model, base = scene(true)
		local Ice = env.client("Vfx.Ice")
		local P = env.client("Vfx.Ice.IcePresets")
		local B = Ice.preset("B")
		local handle = Vfx.play("IceStudy/B", ctx(parent, model))
		T.eq(handle.failed, false)
		env.tick(B.formation + B.run * 0.5)
		local early = #findAll(parent, "WedgePart")
		T.ok(early > 0, "the line has started")
		env.tick(B.run * 0.5 + B.stagger * (B.cluster.count - 1) + B.grow + 0.01)
		local plates = findAll(parent, "WedgePart")
		T.ok(#plates > early, "the fan has risen")
		T.eq(#plates % 10, 0, "each crystal = 5 faces x 2 plates")
		local tones, palette = {}, {}
		for tone, color in P.Common.palette do
			palette[tostring(color)] = tone
		end
		for _, plate in plates do
			T.ok(palette[tostring(plate.Color)], "every face takes one of the flat tones")
			tones[palette[tostring(plate.Color)]] = true
			T.eq(plate.CanCollide, false)
			T.eq(plate.CanQuery, false)
			T.eq(plate.Anchored, true)
		end
		T.ok(tones.light and tones.deep, "light and dark faces on the same crystals")
		T.eq(#findAll(parent, "Decal"), 0, "no crack while it stands")
		local emitters = findAll(parent, "ParticleEmitter")
		T.ok(#emitters >= 3, "mist, shards, frost")
		-- crack, then break
		env.tick(B.hold + 0.02)
		local cracks = findAll(parent, "Decal")
		T.ok(#cracks > 0, "cracks on the faces before the break")
		T.eq(cracks[1].Texture, "rbxassetid://9104", "first crack drawing")
		env.tick(B.crackGap)
		T.eq(findAll(parent, "Decal")[1].Texture, "rbxassetid://9105", "second crack drawing")
		local before = #findAll(parent, "WedgePart")
		env.tick(B.crackGap + B.ripple + 0.1)
		local flying = findAll(parent, "WedgePart")
		T.ok(#flying > 0 and #flying <= before, "the break reuses the crystal's plates (no new instance)")
		T.ok(Ice.stats().alive <= before)
		env.tick(handle.duration)
		assertClean(env, parent, base, "B")
	end)

	T.test("A: the lance forms point first, flies rolling with a streak, sticks, a crown of spikes, then breaks", function()
		local env, Vfx, parent, model, base = scene(true)
		local Ice = env.client("Vfx.Ice")
		local A = Ice.preset("A")
		local handle = Vfx.play("IceStudy/A", ctx(parent, model))
		env.tick(A.formation * 0.3)
		local lance = findAll(parent, "WedgePart")
		T.eq(#lance, 20, "a lance = two points, 10 faces")
		local short = lance[1].Size.Magnitude
		env.tick(A.formation * 0.75)
		T.ok(lance[1].Size.Magnitude > short, "grows in steps")
		local head = parent:FindFirstChild("IceLanceHead")
		T.ok(head, "the head carries the streak")
		local z0 = head.Position.Z
		env.tick(0.08)
		T.ok(head.Position.Z > z0, "flies toward the target")
		T.eq(#findAll(head, "Trail"), 1, "the cold streak")
		env.tick(20 / A.speed + A.crown.stagger * A.crown.count + A.crown.grow)
		T.ok(head.Position.Z <= 20, "stops at the target's surface")
		T.eq(#findAll(parent, "WedgePart"), 20 + 10 * A.crown.count, "lance + crown")
		env.tick(handle.duration)
		assertClean(env, parent, base, "A")
	end)

	T.test("C: frost, rings of spikes (tallest inside), cracked ground, a break running outward; Low draws less", function()
		local env, Vfx, parent, model, base = scene(true)
		local Ice = env.client("Vfx.Ice")
		local C = Ice.preset("C")
		local handle = Vfx.play("IceStudy/C", ctx(parent, model))
		env.tick(C.spread + C.grow + 0.1)
		local total = 0
		for _, ring in C.rings do
			total += ring.count
		end
		T.eq(#findAll(parent, "WedgePart"), total * 10, "every ring stands")
		env.tick(handle.duration)
		assertClean(env, parent, base, "C High")

		local low = Vfx.play("IceStudy/C", ctx(parent, model, { tier = "Low" }))
		env.tick(C.spread + C.grow + C.hold + 0.1)
		local plates = #findAll(parent, "WedgePart")
		T.ok(plates > 0 and plates < total * 10, "Low: fewer crystals")
		env.tick(C.crackGap * 2 + 0.05)
		T.eq(#findAll(parent, "Decal"), 0, "Low: no crack decals")
		env.tick(low.duration)
		assertClean(env, parent, base, "C Low")
	end)

	T.test("stop at any moment, overlapping plays, and unpublished textures: crystals only, no stand-in, clean", function()
		local env, Vfx, parent, model, base = scene(true)
		local Ice = env.client("Vfx.Ice")
		for _, at in { 0.05, 0.6, 1.5, 2.4 } do
			for _, key in { "IceStudy/A", "IceStudy/B", "IceStudy/C" } do
				local handle = Vfx.play(key, ctx(parent, model))
				env.tick(at)
				handle.stop()
				env.tick(0.05)
				assertClean(env, parent, base, key .. " stopped at " .. at)
			end
		end
		-- three at once share one driver and the reserve; all gone at the end
		local a = Vfx.play("IceStudy/A", ctx(parent, model))
		local b = Vfx.play("IceStudy/B", ctx(parent, model, { seed = 8 }))
		local c = Vfx.play("IceStudy/C", ctx(parent, model, { seed = 9 }))
		env.tick(2)
		T.eq(Ice.stats().playing, 3)
		T.eq(env.world.connections, base.connections + 1, "one Heartbeat for every Ice play")
		env.tick(math.max(a.duration, b.duration, c.duration))
		assertClean(env, parent, base, "three overlapping")

		local env2, Vfx2, parent2, model2, base2 = scene(false)
		local handle = Vfx2.play("IceStudy/B", ctx(parent2, model2))
		env2.tick(2)
		T.ok(#findAll(parent2, "WedgePart") > 0, "the crystals need no texture")
		T.eq(#findAll(parent2, "ParticleEmitter"), 0, "no stand-in particle for an unpublished key")
		T.ok(#env2.logs("VFX_ICE_NOT_READY") >= 1, "logged once per key")
		env2.tick(handle.duration)
		assertClean(env2, parent2, base2, "unpublished")
	end)

	T.test("tuning and detail: tune/reset change only numbers; far from the camera or over budget draws as Low", function()
		local env, _, parent = scene(true)
		local Ice = env.client("Vfx.Ice")
		T.eq(Ice.tune("B", { cluster = { count = 3 } }), true)
		T.eq(Ice.preset("B").cluster.count, 3)
		T.eq(Ice.preset("B").cluster.spread, env.client("Vfx.Ice.IcePresets").B.cluster.spread, "the rest kept")
		Ice.reset("B")
		T.eq(Ice.preset("B").cluster.count, 7)
		T.eq(Ice.tune("Z", {}), false)
		T.eq(Ice.forceTier("Ultra"), false)
		local stop, seconds = Ice.play({ parent = parent, preset = "C", origin = V3(0, 0, 0), aim = V3(0, 0, 500), tier = "High", seed = 1 })
		T.ok(seconds > 0)
		env.tick(1.2)
		T.eq(#findAll(parent, "Decal"), 0)
		local total = 0
		for _, ring in Ice.preset("C").rings do
			total += ring.count
		end
		T.ok(#findAll(parent, "WedgePart") < total * 10, "far from the camera: drawn as Low")
		stop()
		T.eq(Ice.stats().alive, 0)
	end)
end
