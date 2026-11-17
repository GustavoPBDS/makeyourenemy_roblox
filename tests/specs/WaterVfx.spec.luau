-- Water kit (client/Vfx/Water) and its two lab demonstrators (Effects/WaterStream, Effects/WaterHeal) on a
-- fake client: registry contract, the stages drawn in order (formation, current, impact on a wall, runs,
-- floor splash; healing currents, puddle, beads, glint), presets and quality changing only numbers, live
-- tuning, the night rule, strict textures (nothing drawn while a key is empty) and, above all, that every
-- instance, connection and task is gone at the end or on stop in any phase. The ids are fake: nothing here
-- judges the art, and the fake renders nothing (look and orientation are Studio tests, docs/VFX_LAB.md).
return function(T)
	local V3 = T.Vector3.new

	local KEYS = {
		"WaterFlow1", "WaterFlow2", "WaterFlow3", "WaterFlow4", "WaterFilm", "WaterCurl", "WaterCrest",
		"WaterSheet1", "WaterSheet2", "WaterSheet3", "WaterJets", "WaterPuddle", "WaterDropMoving",
		"WaterDropRound", "WaterPiece", "WaterFoam", "HealFlow1", "HealFlow2", "HealFlow3", "HealFlow4",
		"HealPuddle", "HealGlint",
	}
	local FLOOR_Y = -3 -- a root stands 3 studs above the floor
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

	-- A fake client: caster at the origin, a target rig 20 studs ahead, a floor, and (wall = true) a wall
	-- between them. `published` gives every Water key a test id.
	local function scene(published: boolean, wall: boolean?)
		local env = T.env()
		env.boot({ ai = false })
		local textures = env.shared("Config.VfxAssets").Textures
		local ids = {}
		for index, key in KEYS do
			ids[key] = if published then "rbxassetid://" .. (8000 + index) else ""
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
			if wall and direction.Z ~= 0 and origin.Z <= WALL_Z then
				consider((WALL_Z - origin.Z) / direction.Z, V3(0, 0, -1))
			end
			return best
		end
		local player = env.makeLocalPlayer(1)
		local Vfx = env.client("Vfx")
		local parent = env.world.Instance.new("Folder", env.find("Workspace"))
		parent.Name = "LabEffects"
		local model = env.world.makeRig("FakeTarget")
		model.PrimaryPart = model.HumanoidRootPart
		model.HumanoidRootPart.Position = V3(0, 0, 20)
		model.Parent = env.find("Workspace")
		local base = {
			connections = env.world.connections,
			tasks = env.scheduler:pending(),
			character = #player.Character:GetDescendants(),
			target = #model:GetDescendants(),
			sent = #env.world.sent,
		}
		return env, player, Vfx, parent, model, base, ids
	end

	local function streamCtx(parent, model, extra: { [string]: any }?)
		local ctx = { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), targets = { model.HumanoidRootPart }, anchor = V3(0, 0, 20), model = model, seed = 4, tier = "High" }
		for key, value in extra or {} do
			ctx[key] = value
		end
		return ctx
	end

	local function healCtx(parent, player, extra: { [string]: any }?)
		local ctx = { parent = parent, root = player.Character.HumanoidRootPart, origin = V3(0, 0, 0), caster = player, ignore = { player.Character }, seed = 4, tier = "High" }
		for key, value in extra or {} do
			ctx[key] = value
		end
		return ctx
	end

	local function assertClean(env, player, parent, model, base, label)
		T.eq(#parent:GetDescendants(), 0, label .. ": nothing left in the effects folder")
		T.eq(#player.Character:GetDescendants(), base.character, label .. ": nothing left on the character")
		T.eq(#model:GetDescendants(), base.target, label .. ": nothing left on the target")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(#env.world.sent, base.sent, label .. ": no remote fired")
	end

	T.test("registry: WaterStream A/B/C and WaterHeal H1/H2 are Water demonstrators, not skills", function()
		local env, _, Vfx = scene(false)
		T.eq(Vfx.problems(), {})
		local byKey = {}
		for _, entry in Vfx.entries() do
			byKey[entry.key] = entry
		end
		for _, key in { "WaterStream/A", "WaterStream/B", "WaterStream/C", "WaterHeal/H1", "WaterHeal/H2" } do
			T.ok(byKey[key], key .. " is listed")
			T.eq(byKey[key].element, "Water")
		end
		T.eq(env.shared("Config.Abilities").WaterStream, nil, "no skill of that name")
		T.no(Vfx.get("WaterStream").ability, "no ability")
		T.no(Vfx.get("WaterHeal").ability, "no ability")
		T.ok(Vfx.get("WaterStream").duration > 0 and Vfx.get("WaterHeal").duration > 0, "durations declared")
		T.eq(byKey["WaterStream/B"].label, "Water current (experimental kit) / B - voluminous (main offensive configuration)")
	end)

	T.test("current B against a wall: formation, one swapped body Trail, a half-arc lip, sheets, runs, floor splash; then nothing left", function()
		local env, player, Vfx, parent, model, base, ids = scene(true, true)
		local Presets = env.client("Vfx.Water.WaterPresets")
		local B = Presets.B
		local handle = Vfx.play("WaterStream/B", streamCtx(parent, model))
		T.eq(handle.failed, false)
		env.tick(0.1)
		T.ok(parent:FindFirstChild("WaterFormation"), "the water winds up in the hand first")
		T.ok(#findAll(parent, "Beam", "Beam") >= 1)

		env.tick(B.formation - 0.1 + 0.05)
		T.no(parent:FindFirstChild("WaterFormation"), "the formation is gone once the water leaves")
		local head = parent:FindFirstChild("WaterHead")
		T.ok(head, "the head flies")
		local trails = findAll(head, "Trail")
		T.eq(#trails, 2, "body + film (High)")
		local body = trails[1]
		T.eq(body.Lifetime, B.lag, "body length = speed x lag")
		local seen = {}
		for _ = 1, 15 do -- before the wall (about 0.35 s of flight)
			seen[body.Texture] = true
			env.tick(1 / 60)
		end
		local swapped = 0
		for k = 1, 4 do
			if seen[ids["WaterFlow" .. k]] then
				swapped += 1
			end
		end
		T.ok(swapped >= 3, "WaterFlow1..4 swapped at 12/s")
		local lip = nil
		for _, beam in findAll(head, "Beam") do
			if beam.Texture == ids.WaterCurl and beam.Name ~= "WaterNose" then
				lip = beam
			end
		end
		T.ok(lip, "a lip on the head")
		T.ok(lip.CurveSize0 > 0 and lip.CurveSize1 < 0, "it curves forward and up from both sides")
		T.ok((lip.Attachment0.Position - lip.Attachment1.Position).Magnitude > B.width * 0.5, "its ends stay apart: half an arc, never a closed ring")

		local waited = 0
		while not parent:FindFirstChild("WaterSplash") and waited < 2 do
			env.tick(1 / 60)
			waited += 1 / 60
		end
		env.tick(0.05)
		local splash = parent:FindFirstChild("WaterSplash")
		T.ok(splash, "the impact on the wall")
		local sheets = findAll(splash, "Beam")
		T.eq(#sheets, B.impact.sheets, "every sheet at High quality")
		for _, sheet in sheets do
			T.ok(math.abs(sheet.Attachment0.WorldPosition.Z - WALL_Z) < 0.5, "sheets lie along the wall")
		end
		T.eq(#findAll(parent, "Part", "WaterRun"), B.impact.runs, "water runs down the wall")
		T.ok(emitted(splash) > 0, "jets and drops thrown out of the contact")

		env.tick(1.2)
		local puddle = false
		for _, emitter in findAll(splash, "ParticleEmitter") do
			if emitter.Texture == ids.WaterPuddle then
				puddle = true
				local at = emitter.Parent.WorldPosition
				T.ok(math.abs(at.Y - FLOOR_Y) < 0.2, "the puddle lies on the floor")
			end
		end
		T.ok(puddle, "the runs land in a puddle")

		env.tick(handle.duration)
		env.advance(0.5)
		T.eq(handle.isDone(), true)
		assertClean(env, player, parent, model, base, "after the declared duration")
	end)

	T.test("current: stop in every phase removes everything at once", function()
		local env, player, Vfx, parent, model, base = scene(true, true)
		local B = env.client("Vfx.Water.WaterPresets").B
		for _, at in { 0.1, B.formation + 0.1, B.formation + WALL_Z / B.speed + 0.15, B.formation + WALL_Z / B.speed + 1.0 } do
			local handle = Vfx.play("WaterStream/B", streamCtx(parent, model))
			env.tick(at)
			T.ok(#parent:GetDescendants() > 0, `something drawn at {at}s`)
			handle.stop()
			T.eq(#parent:GetDescendants(), 0, `stop at {at}s: nothing left`)
		end
		env.advance(10)
		assertClean(env, player, parent, model, base, "after four stops")
	end)

	T.test("current: hits the target with no wall in between, or simply runs out with nothing to hit", function()
		local env, player, Vfx, parent, model, base = scene(true, false)
		local B = env.client("Vfx.Water.WaterPresets").B
		local handle = Vfx.play("WaterStream/B", streamCtx(parent, model))
		env.tick(B.formation + 20 / B.speed + 0.3)
		local splash = parent:FindFirstChild("WaterSplash")
		T.ok(splash, "a splash on the target")
		T.ok(math.abs(splash.Position.Z - 20) < 2.5, `at the target ({splash.Position})`)
		env.tick(handle.duration)
		env.advance(0.5)
		assertClean(env, player, parent, model, base, "after the hit")

		local ahead = Vfx.play("WaterStream/A", { parent = parent, origin = V3(0, 40, 0), direction = V3(0, 0, 1), seed = 2 })
		env.tick(ahead.duration * 0.9)
		T.no(parent:FindFirstChild("WaterSplash"), "high above the floor with no target: no splash")
		env.tick(ahead.duration)
		env.advance(0.5)
		assertClean(env, player, parent, model, base, "after running out")
	end)

	T.test("presets and quality change numbers only: widths, C's crest, Low draws less", function()
		local env, player, Vfx, parent, model, base = scene(true, true)
		local Presets = env.client("Vfx.Water.WaterPresets")
		local widths = {}
		for _, name in { "A", "B", "C" } do
			local handle = Vfx.play("WaterStream/" .. name, streamCtx(parent, model))
			env.tick(Presets[name].formation + 0.1)
			local head = parent:FindFirstChild("WaterHead")
			local body = findAll(head, "Trail")[1]
			widths[name] = (body.Attachment0.Position - body.Attachment1.Position).Magnitude / Presets[name].width
			local crest = 0
			for _, beam in findAll(head, "Beam") do
				if beam.FaceCamera == false then
					crest += 1
				end
			end
			T.eq(crest, if name == "C" then 1 else 0, name .. ": crest only on C")
			handle.stop()
		end
		for _, name in { "A", "B", "C" } do
			T.ok(widths[name] > 0.8 and widths[name] < 1.2, name .. ": body width follows the preset")
		end

		local low = Vfx.play("WaterStream/B", streamCtx(parent, model, { tier = "Low" }))
		env.tick(Presets.B.formation + 0.1)
		local head = parent:FindFirstChild("WaterHead")
		T.eq(#findAll(head, "Trail"), 1, "Low: no film")
		for _, emitter in findAll(head, "ParticleEmitter") do
			T.ok(emitter.Texture ~= "" and emitter.Texture ~= nil)
		end
		env.tick(WALL_Z / Presets.B.speed + 0.15)
		T.eq(#findAll(parent:FindFirstChild("WaterSplash"), "Beam"), 3, "Low: half the sheets")
		T.eq(#findAll(parent, "Part", "WaterRun"), 1, "Low: one run")
		low.stop()
		env.advance(10)
		assertClean(env, player, parent, model, base, "after the presets")
	end)

	T.test("not ready: with unpublished textures nothing is drawn, each stage says so once, everything is cleaned", function()
		local env, player, Vfx, parent, model, base = scene(false, true)
		local seen = 0
		local handle = Vfx.play("WaterStream/B", streamCtx(parent, model))
		local heal = Vfx.play("WaterHeal/H2", healCtx(parent, player))
		local Presets = env.client("Vfx.Water.WaterPresets")
		local steps = math.ceil(math.max(handle.duration, heal.duration) * 60) + 30
		for _ = 1, steps do
			env.tick(1 / 60)
			for _, className in { "Trail", "Beam", "ParticleEmitter" } do
				seen += #findAll(parent, className)
			end
		end
		T.eq(seen, 0, "no plain ribbon, beam or built-in particle in place of a texture")
		local stages = {}
		for _, line in env.logs("VFX_WATER_NOT_READY") do
			local stage = string.match(line, "stage=(%S+)")
			if stage then
				stages[stage] = (stages[stage] or 0) + 1
			end
		end
		for _, stage in { "curl", "flow", "film", "foam", "drops", "sheets", "jets", "runs", "puddle", "healFlow", "healPuddle", "glint" } do
			T.eq(stages[stage], 1, `stage "{stage}" reported once`)
		end
		local total = #env.logs("VFX_WATER_NOT_READY")
		local again = Vfx.play("WaterStream/B", streamCtx(parent, model))
		env.tick(again.duration + 0.5)
		T.eq(#env.logs("VFX_WATER_NOT_READY"), total, "not repeated on the next play")
		T.ok(Presets.B, "presets load without textures")
		env.advance(1)
		assertClean(env, player, parent, model, base, "after the plays")
	end)

	T.test("healing H2: three currents and a low wave around the body (never inside it), puddle, beads, the closing glint; then nothing left", function()
		local env, player, Vfx, parent, model, base, ids = scene(true)
		local H2 = env.client("Vfx.Water.WaterPresets").H2
		local root = player.Character.HumanoidRootPart
		local handle = Vfx.play("WaterHeal/H2", healCtx(parent, player))
		T.eq(handle.failed, false)
		T.eq(#findAll(parent, "Part", "WaterHealRibbon"), H2.ribbons + 1, "ribbons + low wave")
		local closest = math.huge
		local glintSeen, lightPeak = false, 0
		local textures = {}
		local steps = math.floor(H2.duration * 60)
		for _ = 1, steps do
			env.tick(1 / 60)
			for _, part in findAll(parent, "Part", "WaterHealRibbon") do
				local trail = findAll(part, "Trail")[1]
				if trail.Enabled then
					local offset = part.Position - root.Position
					closest = math.min(closest, V3(offset.X, 0, offset.Z).Magnitude)
					textures[trail.Texture] = true
				end
			end
			local glint = parent:FindFirstChild("WaterHealGlint")
			if glint then
				local trail = findAll(glint, "Trail")[1]
				glintSeen = glintSeen or (trail.Enabled and trail.Texture == ids.HealGlint)
				local light = findAll(glint, "PointLight")[1]
				lightPeak = math.max(lightPeak, light and light.Brightness or 0)
			end
		end
		T.ok(closest >= H2.minRadius * 0.5 - 1e-6, `the currents stay outside the body (closest {closest})`)
		T.ok(textures[ids.HealFlow1] and textures[ids.HealFlow3], "HealFlow drawings swapped")
		T.ok(glintSeen, "the glint runs near the end")
		T.ok(lightPeak > 0 and lightPeak <= H2.glintLight.brightness + 1e-6, "a soft light at High quality")
		local feet = parent:FindFirstChild("WaterHealFeet")
		T.ok(emitted(feet) >= 1 + H2.drops * 0.5, "puddle and rising beads")
		env.tick(handle.duration)
		env.advance(0.5)
		assertClean(env, player, parent, model, base, "after the healing")
	end)

	T.test("healing H1 is the discreet one; Low has no light; stop in the middle removes everything", function()
		local env, player, Vfx, parent, model, base = scene(true)
		local Presets = env.client("Vfx.Water.WaterPresets")
		local h1 = Vfx.play("WaterHeal/H1", healCtx(parent, player))
		T.eq(#findAll(parent, "Part", "WaterHealRibbon"), Presets.H1.ribbons, "no low wave")
		T.no(parent:FindFirstChild("WaterHealGlint"), "no glint")
		T.ok(Presets.H1.transparency > Presets.H2.transparency and Presets.H1.width < Presets.H2.width, "lighter and narrower")
		env.tick(1)
		h1.stop()
		T.eq(#parent:GetDescendants(), 0, "stop: nothing left")

		local low = Vfx.play("WaterHeal/H2", healCtx(parent, player, { tier = "Low" }))
		env.tick(Presets.H2.glintAt + 0.2)
		T.eq(#findAll(parent, "PointLight"), 0, "Low: no light")
		low.stop()
		env.advance(10)
		assertClean(env, player, parent, model, base, "after the stops")
	end)

	T.test("live tuning: Water.tune changes the next play on this client only, ctx.water overrides one play, reset restores", function()
		local env, player, Vfx, parent, model, base = scene(true, true)
		local Water = env.client("Vfx.Water")
		local Presets = env.client("Vfx.Water.WaterPresets")
		T.eq(Water.tune("B", { width = 4, impact = { sheets = 2 } }), true)
		T.eq(Water.preset("B").width, 4)
		T.eq(Water.preset("B").impact.sheets, 2)
		T.eq(Water.preset("B").impact.runs, Presets.B.impact.runs, "nested tables merged key by key")
		T.eq(Presets.B.width, 2.3, "the defaults never change")
		local handle = Vfx.play("WaterStream/B", streamCtx(parent, model))
		env.tick(Presets.B.formation + WALL_Z / 34 + 0.25)
		T.eq(#findAll(parent:FindFirstChild("WaterSplash"), "Beam"), 2, "the tuned number is used")
		handle.stop()
		T.eq(Water.preset("B", { width = 1 }).width, 1, "a per-play override wins")
		T.eq(Water.tune("Nope", {}), false, "unknown preset refused")
		T.eq(Water.tune("Common", {}), false, "only presets are tunable")
		Water.reset("B")
		T.eq(Water.preset("B").width, 2.3)
		T.eq(Water.preset("H2").kind, "Heal")
		T.eq(#Water.missing("Stream"), 0, "every key published in this scene")
		T.eq(#Water.published("Stream"), 16, "the published ids the lab preloads (Stream draws 16 keys)")
		T.eq(#Water.published("Heal"), 7, "Heal draws 7 keys (its 6 plus the shared round drop)")
		T.eq(#Vfx.get("WaterStream").assets, 16, "declared at load time")
		T.eq(Water.forceTier("Ultra"), false, "unknown tier refused")
		T.eq(Water.forceTier("Low"), true)
		local forced = Vfx.play("WaterStream/B", { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), anchor = V3(0, 0, 20), seed = 4 })
		env.tick(Presets.B.formation + 0.1)
		T.eq(#findAll(parent:FindFirstChild("WaterHead"), "Trail"), 1, "forced Low: no film")
		forced.stop()
		Water.forceTier(nil)
		env.advance(10)
		assertClean(env, player, parent, model, base, "after tuning")
	end)

	T.test("front of the mass: off / reduced (nose ribbons) / intermediate (+2 small drops), per preset, every tier", function()
		local env, player, Vfx, parent, model, base, ids = scene(true)
		local Presets = env.client("Vfx.Water.WaterPresets")
		local Water = env.client("Vfx.Water")
		local function front(key: string, tier: string?)
			local handle = Vfx.play(key, streamCtx(parent, model, { tier = tier or "High" }))
			env.tick(Presets.B.formation + 0.15)
			local head = parent:FindFirstChild("WaterHead")
			return handle, head, findAll(head, "Beam", "WaterNose"), findAll(head, "ParticleEmitter", "WaterFront")
		end
		local function finish(handle)
			handle.stop()
			env.advance(5)
		end

		-- off: the first version (lip and foam only)
		local handle, _, noses, drops = front("WaterStream/B-head-off")
		T.eq(#noses, 0, "off: no nose")
		T.eq(#drops, 0, "off: no drop")
		finish(handle)

		-- reduced: nose ribbons only, no camera-facing ball
		handle, _, noses, drops = front("WaterStream/B-head-reduced")
		T.eq(#noses, Presets.B.head.nose.ribbons, "reduced: nose ribbons")
		T.eq(#drops, 0, "reduced: no drop at all")
		finish(handle)
		-- intermediate is the default of A, B and C (approved in the Studio)
		for _, name in { "A", "B", "C" } do
			T.eq(Presets[name].head.mode, "intermediate", name .. ": intermediate by default")
		end
		handle, _, noses, drops = front("WaterStream/B", "Low")
		T.eq(#noses, Presets.B.head.nose.ribbons, "Low too: the nose is the body itself")
		T.eq(#drops, 2, "the plain preset draws the intermediate front")
		finish(handle)

		-- the ribbons run from a tip ahead of the head to a ring inside the body, never a closed ball
		handle, _, noses = front("WaterStream/B")
		local nose = Presets.B.head.nose
		local tip = noses[1].Attachment0
		T.eq(noses[1].Texture, ids.WaterCurl, "reuses the published WaterCurl (no new texture)")
		T.eq(noses[1].FaceCamera, true, "facing the camera: seen from the front they close the head")
		T.ok(tip.Position.Z < 0, "the tip is just ahead of the head")
		local angles = {}
		for _, beam in noses do
			T.eq(beam.Attachment0, tip, "all ribbons share the tip")
			local rim = beam.Attachment1.Position
			T.ok(rim.Z > 0, "they join the body behind the head")
			T.ok(beam.Width1 > beam.Width0, "narrow at the tip, wide where they join the body")
			table.insert(angles, math.atan2(rim.Y, rim.X))
		end
		T.ok(math.abs(angles[1] - angles[2]) > 1, "spread around the body")
		local before = noses[1].Attachment1.Position
		env.tick(0.1)
		T.ok((noses[1].Attachment1.Position - before).Magnitude > 0.01, "the ring turns with the flow")
		finish(handle)

		-- intermediate: ribbons + 2 small, off-centre drops (old single drop was 0.95 of the width)
		handle, _, noses, drops = front("WaterStream/B-head-mid")
		T.eq(#noses, nose.ribbons)
		T.eq(#drops, 2, "two drops, not one ball")
		T.ok(Presets.B.head.cluster.sizes[1] <= 0.95 * 0.5, "at least 50% smaller than the first front")
		T.ok((drops[1].Parent.Position - drops[2].Parent.Position).Magnitude > 0.1, "off-centre from each other")
		for _, drop in drops do
			T.eq(drop.Texture, ids.WaterDropRound)
			T.eq(drop.LockedToPart, true)
			T.eq(drop.Rate, Presets.B.head.cluster.rate)
		end
		finish(handle)

		-- A / B / C noses differ in shape and motion, not only in size
		local A, B, C = Presets.A.head.nose, Presets.B.head.nose, Presets.C.head.nose
		T.ok(A.length > B.length and B.length > C.length, "A long and pointed, C blunt")
		T.ok(A.spin > B.spin and B.spin > C.spin, "A spins fast, C slow")
		T.ok(C.flat < 1 and C.ribbons > B.ribbons, "C: a flatter, wider front")
		T.ok(Presets.A.sway < Presets.B.sway and Presets.A.breatheRate > Presets.B.breatheRate, "A taut and quick")
		T.ok(Presets.C.heave > Presets.B.heave and Presets.C.breatheRate < Presets.B.breatheRate, "C heaves slowly like a wave")

		-- the mode can be tuned live, and the nose leaves with the current
		T.eq(Water.tune("C", { head = { mode = "reduced" } }), true)
		local wide = Vfx.play("WaterStream/C", streamCtx(parent, model))
		env.tick(Presets.C.formation + 0.15)
		T.eq(#findAll(parent:FindFirstChild("WaterHead"), "ParticleEmitter", "WaterFront"), 0, "tuned C: reduced")
		T.eq(#findAll(parent:FindFirstChild("WaterHead"), "Beam", "WaterNose"), C.ribbons)
		env.tick(5)
		T.no(parent:FindFirstChild("WaterHead"), "gone with the current")
		wide.stop()
		Water.reset("C")
		env.advance(10)
		assertClean(env, player, parent, model, base, "after the front checks")
	end)

	T.test("night rule: unlit strips get a little more brightness at night, never emission", function()
		local env, player, Vfx, parent, model = scene(true, true)
		local Presets = env.client("Vfx.Water.WaterPresets")
		local lighting = env.find("Lighting")
		lighting.ClockTime = 22
		local night = Vfx.play("WaterStream/B", streamCtx(parent, model))
		env.tick(Presets.B.formation + 0.1)
		local body = findAll(parent:FindFirstChild("WaterHead"), "Trail")[1]
		T.eq(body.Brightness, Presets.Common.night.brightness)
		T.eq(body.LightInfluence, 0, "unlit")
		T.ok(body.LightEmission == nil or body.LightEmission == 0, "no additive glow (it would read as neon)")
		night.stop()
		lighting.ClockTime = 14
		local day = Vfx.play("WaterStream/B", streamCtx(parent, model))
		env.tick(Presets.B.formation + 0.1)
		T.eq(findAll(parent:FindFirstChild("WaterHead"), "Trail")[1].Brightness, 1)
		day.stop()
		T.ok(player)
	end)
end
