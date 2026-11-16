-- Fireball V2 (experimental, iteration C2): Looks/Fireball/v2 + Looks/Burn/v2 on a fake
-- client, played through the VFX Lab adapter (Effects/FireballSkill) and the SkillEffects
-- handlers. They prove the contract is wired (stages, cells, timing, placement, options),
-- that nothing is drawn with a stand-in while textures are unpublished, that V1 stays the
-- version of the game, and that everything is cleaned. The ids are fake: nothing here
-- judges the art, and the fake renders nothing.
return function(T)
	local V3 = T.Vector3.new
	local CF = T.CFrame
	local Vector2 = require("@lune/roblox").Vector2
	local Enum = require("@lune/roblox").Enum

	local KEYS = {
		"FireballV2FlightA0", "FireballV2FlightA15", "FireballV2FlightA32", "FireballV2FlightA45", "FireballV2FlightA55",
		"FireballV2FlightA90", "FireballV2FlightA135", "FireballV2FlightA165", "FireballV2FlightA180", "FireballV2FlightAtlas5",
		"FireballV2Hand", "FireballV2ImpactA0", "FireballV2ImpactA45", "FireballV2ImpactA90",
		"FireballV2BurnLoop", "FireballV2BurnLick", "FireballV2Trail", "FireballV2Fragment",
	}

	local function descendants(instance): number
		return #instance:GetDescendants()
	end

	local function findAll(root, className: string, name: string?): { any }
		local list = {}
		for _, item in root:GetDescendants() do
			if item.ClassName == className and (name == nil or item.Name == name) then
				table.insert(list, item)
			end
		end
		return list
	end

	-- A fake client with a boss 20 studs ahead; `published` gives every V2 key a test id.
	local function scene(published: boolean)
		local env = T.env()
		env.boot({ ai = false })
		local textures = env.shared("Config.VfxAssets").Textures
		-- Test ids (or none), whatever the real Config/VfxAssets holds: the published ones must not decide a test.
		local ids = {}
		for index, key in KEYS do
			ids[key] = if published then "rbxassetid://" .. (7000 + index) else ""
			textures[key] = ids[key]
		end
		local player = env.makeLocalPlayer(1)
		local Vfx = env.client("Vfx")
		local parent = env.world.Instance.new("Folder", env.find("Workspace"))
		parent.Name = "LabEffects"
		local model = env.world.makeRig("FakeBoss")
		model.PrimaryPart = model.HumanoidRootPart
		model.HumanoidRootPart.Position = V3(0, 0, 20)
		model.Parent = env.find("Workspace")
		env.find("Workspace").Camera.CFrame = CF.lookAt(V3(0, 2, -6), V3(0, 2, 10)) -- behind the caster
		local base = {
			connections = env.world.connections,
			tasks = env.scheduler:pending(),
			character = descendants(player.Character),
			boss = descendants(model),
			sent = #env.world.sent,
		}
		return env, player, Vfx, parent, model, base, ids
	end

	local function ctxOf(player, parent, model)
		return { parent = parent, origin = V3(0, 0, 0), direction = V3(0, 0, 1), targets = { model.HumanoidRootPart }, anchor = V3(0, 0, 20), model = model, caster = player }
	end

	local function assertClean(env, player, parent, model, base, label)
		T.eq(descendants(parent), 0, label .. ": nothing left in the effects folder")
		T.eq(descendants(player.Character), base.character, label .. ": nothing left in the hand")
		T.eq(descendants(model), base.boss, label .. ": nothing left on the enemy")
		T.eq(env.world.connections, base.connections, label .. ": every connection gone")
		T.eq(env.scheduler:pending(), base.tasks, label .. ": no task left")
		T.eq(#env.world.sent, base.sent, label .. ": no remote fired")
	end

	T.test("V2 is the version of the game, with DevMode off; V1 stays approved for comparisons", function()
		local env, _, Vfx = scene(true)
		env.shared("Config.GameConfig").DevMode = false -- production rules: only approved versions reach the game
		local VfxLooks = env.shared("Config.VfxLooks")
		T.eq(VfxLooks.Fireball, { active = "v2", approved = { "v1", "v2" } })
		T.eq(VfxLooks.Burn, { active = "v2", approved = { "v1", "v2" } })
		T.eq(Vfx.get("Fireball").version, "v2")
		local labels = {}
		for _, entry in Vfx.entries() do
			labels[entry.key] = entry.label
		end
		T.eq(labels["Fireball/v2"], "Fireball (skill look) / v2 [active, approved]")
		T.eq(labels["Fireball/v1"], "Fireball (skill look) / v1 [approved]")
		local SkillEffects = env.client("Vfx.SkillEffects")
		SkillEffects.SkillImpact(3, "Fireball", V3(0, 0, 0), V3(0, 0, -1), "Hit")
		local effects = env.find("Workspace.Runtime.Effects")
		T.ok(effects:FindFirstChild("FireballV2Impact"), "a server announcement draws v2")
		T.no(effects:FindFirstChild("FireballImpact"))
	end)

	T.test("not ready: with unpublished textures V2 draws no stand-in, says so once per stage, and still cleans up", function()
		local env, player, Vfx, parent, model, base = scene(false)
		local def = env.shared("Config.Abilities").Fireball
		local handle = Vfx.play("Fireball/v2", ctxOf(player, parent, model))
		env.tick(def.castTime + (20 - def.spawnOffset) / def.speed + 0.3)
		for _, root in { parent, player.Character, model } do
			T.eq(#findAll(root, "BillboardGui"), 0, "no impostor without its sheets")
			T.eq(#findAll(root, "Trail"), 0, "no plain ribbon in place of the Trail texture")
			T.eq(#findAll(root, "ParticleEmitter"), 0, "no built-in particle in place of fragments or licks")
		end
		local stages = {}
		for _, line in env.logs("VFX_LOOK_NOT_READY") do
			local stage = string.match(line, "stage=(.+)$") -- fields are sorted: stage is the last one
			if stage then
				stages[stage] = (stages[stage] or 0) + 1
			end
		end
		for _, stage in { "charge", "residue", "flight", "trails", "fragments", "impact", "burn", "burn licks" } do
			T.eq(stages[stage], 1, `stage "{stage}" reported once`)
		end
		env.tick(handle.duration)
		env.advance(0.5)
		local again = Vfx.play("Fireball/v2", ctxOf(player, parent, model))
		env.tick(again.duration + 0.5)
		local total = #env.logs("VFX_LOOK_NOT_READY")
		T.eq(total, 8, "not repeated on the next cast")
		assertClean(env, player, parent, model, base, "after two casts")
	end)

	T.test("full cast with published ids: hand, flight, Trails, fragments, impact, burn and its end, in the contract's order", function()
		local env, player, Vfx, parent, model, base, ids = scene(true)
		local def = env.shared("Config.Abilities").Fireball
		local handle = Vfx.play("Fireball/v2", ctxOf(player, parent, model))
		T.eq(handle.failed, false)

		-- charge (SkillCast): the hand sheet on the palm, cell 0, never turned
		local palmImpostor = nil
		for _, gui in findAll(player.Character, "BillboardGui", "Impostor") do
			palmImpostor = gui
		end
		T.ok(palmImpostor, "charge billboard on the palm")
		T.eq(palmImpostor.Cell.Image, ids.FireballV2Hand)
		T.eq(palmImpostor.Cell.ImageRectOffset, Vector2.new(0, 0))
		T.eq(#findAll(player.Character, "PointLight"), 1, "charge light")
		env.tick(def.castTime * 0.9)
		T.eq(palmImpostor.Cell.ImageRectOffset, Vector2.new(768, 256), "charge held on cell 7 at the end of the cast")

		-- release (SkillProjectile): residue at the hand, the flight leaves
		env.tick(def.castTime * 0.1 + 0.02)
		T.no(palmImpostor.Parent, "the charge billboard left with the charge")
		local residue = player.Character:FindFirstChild("FireballV2Residue", true)
		T.ok(residue and residue:FindFirstChild("Impostor"), "residue at the hand")
		T.eq(residue.Impostor.Cell.ImageRectOffset, Vector2.new(0, 512), "residue from cell 8")
		local projectile = parent:FindFirstChild("Projectile")
		T.ok(projectile, "the ball flies")
		local flight = projectile:FindFirstChild("Impostor")
		T.ok(flight, "flight impostor on the projectile")
		T.eq(flight.Cell.Image, ids.FireballV2FlightA0, "seen from behind: the 0 degree sheet (5-row set)")
		T.ok(flight.Cell.ImageRectOffset.X <= 512 and flight.Cell.ImageRectOffset.Y == 0, "launch cells 0-2 first")
		local trails = findAll(projectile, "Trail")
		T.eq(#trails, 2, "two Trails")
		for _, trail in trails do
			T.eq(trail.Texture, ids.FireballV2Trail)
			T.eq(trail.TextureMode, Enum.TextureMode.Stretch)
			T.eq(trail.Enabled, false, "not before flight frame 2")
		end
		local fragments = findAll(projectile, "ParticleEmitter")
		T.eq(#fragments, 1, "fragments")
		T.eq(fragments[1].Texture, ids.FireballV2Fragment)
		T.eq(fragments[1].VelocityInheritance, 0)
		T.eq(fragments[1].Acceleration, V3(0, 1, 0), "the contract's z-up (0, 0, 1) in Roblox axes")
		T.eq(#findAll(projectile, "PointLight"), 1, "ball light")
		env.tick(3 / 24)
		for _, trail in trails do
			T.eq(trail.Enabled, true, "Trails on from flight frame 2")
			local a0, a1 = trail.Attachment0, trail.Attachment1
			local width = (a0.Position - a1.Position).Magnitude
			T.ok(math.abs(width - 1.25) < 1e-3 or math.abs(width - 0.85) < 1e-3, "width = distance between the two attachments")
		end
		T.eq(fragments[1].Enabled, true)
		local before = trails[1].Attachment0.Position
		env.tick(0.05)
		T.ok((trails[1].Attachment0.Position - before).Magnitude > 0.05, "the attachments orbit the flight axis")

		-- impact (SkillImpact Hit) and burn (BossStatus, 3 frames later)
		env.tick((20 - def.spawnOffset) / def.speed)
		local impact = parent:FindFirstChild("FireballV2Impact")
		T.ok(impact and impact:FindFirstChild("Impostor"), "impact impostor")
		T.ok(table.find({ ids.FireballV2ImpactA0, ids.FireballV2ImpactA45, ids.FireballV2ImpactA90 }, impact.Impostor.Cell.Image), "an impact view")
		T.near(impact.CFrame.LookVector.Z, -1, 1e-3, "faces back along the flight (the hit normal)")
		T.ok(residue.Parent, "an 18-stud flight is shorter than the residue: it is still at the hand")
		for _, trail in trails do
			T.eq(trail.Enabled, false, "Trails switched off at the impact, left to fade")
		end
		env.tick(4 / 24)
		local seat = model.HumanoidRootPart:FindFirstChild("FireballV2Burn")
		T.ok(seat and seat:FindFirstChild("Impostor"), "clinging fire on the target")
		T.eq(seat.Impostor.Cell.Image, ids.FireballV2BurnLoop)
		local hitZ = impact.Position.Z + 2.13
		T.near(seat.WorldPosition.Y, -0.6, 1e-3, "0.6 stud below the impact point")
		T.near(seat.WorldPosition.Z, hitZ, 1e-3, "on the impact point")
		local licks = parent:FindFirstChild("FireballV2BurnLicks")
		T.ok(licks, "licks around the clinging fire")
		local lick = licks:FindFirstChildOfClass("ParticleEmitter")
		T.eq(lick.Texture, ids.FireballV2BurnLick)
		T.eq(lick.Enabled, true)
		T.eq(lick.FlipbookMode, Enum.ParticleFlipbookMode.OneShot)
		T.eq(lick.FlipbookStartRandom, false, "a OneShot plays from its first cell")
		local startSize = seat.Impostor.Size.X.Scale
		env.tick(0.3)
		T.no(residue.Parent, "the residue is over (15 frames after the release)")
		env.tick(1.0)
		T.no(parent:FindFirstChild("FireballV2Impact"), "the one shot is over (30 frames)")
		env.tick(1.2)
		T.ok(seat.Impostor.Size.X.Scale < startSize * 0.85, "the clinging fire shrinks towards 0.6")
		-- When the status ends the clinging fire plays its end clip (cells 12-15, row 3 of the sheet), then goes.
		local clipAt, goneAt, waited = nil, nil, 0
		while waited < 2 and not goneAt do
			env.tick(1 / 60)
			waited += 1 / 60
			if not seat.Parent then
				goneAt = waited
			elseif not clipAt and seat.Impostor.Cell.ImageRectOffset.Y == 768 then
				clipAt = waited
			end
		end
		T.ok(clipAt, "the end clip plays after the status")
		T.ok(goneAt and goneAt - clipAt > 0.38 and goneAt - clipAt < 0.5, "end clip of 10 frames (0.42 s), then gone")

		env.tick(handle.duration)
		env.advance(0.5)
		T.eq(handle.isDone(), true)
		assertClean(env, player, parent, model, base, "after the declared duration")
	end)

	T.test("stop() during the charge, the residue, the flight and the burn removes everything at once", function()
		local env, player, Vfx, parent, model, base = scene(true)
		local def = env.shared("Config.Abilities").Fireball
		for _, at in { 0.2, def.castTime + 0.1, def.castTime + 0.3, def.castTime + (20 - def.spawnOffset) / def.speed + 0.5, def.castTime + 2.4 } do
			local handle = Vfx.play("Fireball/v2", ctxOf(player, parent, model))
			env.tick(at)
			handle.stop()
			T.eq(descendants(parent), 0, `folder empty after stop at {at} s`)
			T.eq(descendants(player.Character), base.character, `hand clean after stop at {at} s`)
			T.eq(descendants(model), base.boss, `enemy clean after stop at {at} s`)
		end
		env.advance(6)
		assertClean(env, player, parent, model, base, "after the stops")
	end)

	T.test("a cancelled cast leaves no residue (the residue belongs to the release)", function()
		local env, player, _, _, _, base = scene(true)
		local SkillEffects = env.client("Vfx.SkillEffects")
		SkillEffects.SkillCast(41, "Fireball", player, V3(0, 0, 1), 0.45, "v2")
		env.tick(0.2)
		SkillEffects.SkillCancel(41)
		T.no(player.Character:FindFirstChild("FireballV2Residue", true))
		env.tick(1)
		T.eq(descendants(player.Character), base.character)
	end)

	T.test("impact: rows by the horizontal angle to the surface, mirrored on the other side; Expired draws nothing; a floor shows the front view", function()
		local env, _, _, _, _, _, ids = scene(true)
		local SkillEffects = env.client("Vfx.SkillEffects")
		local camera = env.find("Workspace").Camera
		local effects = function()
			return env.find("Workspace.Runtime.Effects")
		end
		-- wall facing +X, camera in front of it
		camera.CFrame = CF.lookAt(V3(30, 3, 0), V3(0, 3, 0))
		SkillEffects.SkillImpact(51, "Fireball", V3(0, 3, 0), V3(1, 0, 0), "Surface", "v2")
		local front = effects():FindFirstChild("FireballV2Impact")
		T.eq(front.Impostor.Cell.Image, ids.FireballV2ImpactA0, "facing the surface: front view")
		T.eq(front.Position, V3(2.13, 3, 0), "centre of the burst = contact + normal x 2.13")
		T.eq(front.Impostor.Size.X.Scale > 21, true, "21.33 studs per cell")
		front:Destroy()
		camera.CFrame = CF.lookAt(V3(20, 3, 20), V3(0, 3, 0))
		SkillEffects.SkillImpact(52, "Fireball", V3(0, 3, 0), V3(1, 0, 0), "Surface", "v2")
		local side = effects():FindFirstChild("FireballV2Impact")
		T.eq(side.Impostor.Cell.Image, ids.FireballV2ImpactA45)
		local width = side.Impostor.Cell.ImageRectSize.X
		side:Destroy()
		camera.CFrame = CF.lookAt(V3(20, 3, -20), V3(0, 3, 0))
		SkillEffects.SkillImpact(53, "Fireball", V3(0, 3, 0), V3(1, 0, 0), "Surface", "v2")
		local other = effects():FindFirstChild("FireballV2Impact")
		T.eq(other.Impostor.Cell.ImageRectSize.X, -width, "the other side of the normal: mirrored")
		other:Destroy()

		SkillEffects.SkillImpact(54, "Fireball", V3(0, 3, 0), V3(1, 0, 0), "Expired", "v2")
		T.no(effects():FindFirstChild("FireballV2Impact"), "Expired: nothing")

		camera.CFrame = CF.lookAt(V3(10, 12, 10), V3(0, 0, 0))
		SkillEffects.SkillImpact(55, "Fireball", V3(0, 0, 0), V3(0, 1, 0), "Surface", "v2")
		local floor = effects():FindFirstChild("FireballV2Impact")
		T.eq(floor.Impostor.Cell.Image, ids.FireballV2ImpactA0, "floor: the front view, standing up (documented limitation)")
		T.eq(floor.Position, V3(0, 2.13, 0))
		env.tick(30 / 24 + 0.1)
		T.no(floor.Parent, "removed after the one shot")
	end)

	T.test("lab options: 5 or 7 rows, compact atlas (also the Low tier), hysteresis, layers; bad values refused; reset", function()
		local env, player, Vfx, parent, model, _, ids = scene(true)
		local look = env.client("Vfx.Looks.Fireball.v2")
		local burn = env.client("Vfx.Looks.Burn.v2")
		T.eq(look.flightSpec().angles, { 0, 45, 90, 135, 180 }, "default: the 5-row set")
		T.eq(look.flightSpec().hysteresis, 8)
		T.eq(look.setOptions({ rows = "7" }), {})
		T.eq(look.flightSpec().angles, { 0, 15, 32, 55, 90, 135, 165 })
		T.eq(look.flightSpec().sheets[2], "FireballV2FlightA15")
		T.eq(look.flightSpec().hysteresis, 6, "7 rows: the contract's 6 degrees")
		look.setOptions({ hysteresis = 3 })
		T.eq(look.flightSpec().hysteresis, 3)
		look.setOptions({ compact = true })
		local compact = look.flightSpec()
		T.eq(compact.sheets, { "FireballV2FlightAtlas5" })
		T.eq(compact.packing, "Packed")
		T.eq(compact.intro, nil, "no launch cells: the loop from drawing 0")
		T.eq(#look.setOptions({ rows = "6", colour = true, trails = "no" }), 3, "unknown keys and bad values are refused")
		look.setOptions({ lights = false, licks = false, alwaysOnTop = true })
		T.eq(burn.options, { licks = false, lights = false, alwaysOnTop = true }, "burn switches follow")
		look.setOptions(nil)
		T.eq(look.options.rows, "5")
		T.eq(look.options.compact, false)
		T.eq(burn.options, { licks = true, lights = true, alwaysOnTop = false })

		env.client("Vfx.Quality").tier = function()
			return "Low"
		end
		T.eq(look.flightSpec().sheets, { "FireballV2FlightAtlas5" }, "Low quality: the compact atlas")
		local def = env.shared("Config.Abilities").Fireball
		local handle = Vfx.play("Fireball/v2", ctxOf(player, parent, model))
		env.tick(def.castTime + 0.2)
		local projectile = parent:FindFirstChild("Projectile")
		T.eq(projectile.Impostor.Cell.Image, ids.FireballV2FlightAtlas5)
		T.eq(#findAll(projectile, "ParticleEmitter"), 0, "Low quality: no fragments")
		T.eq(#findAll(projectile, "PointLight"), 0, "Low quality: no lights")
		T.eq(#findAll(projectile, "Trail"), 2, "the Trails stay")
		handle.stop()

		look.setOptions({ trails = false, fragments = false })
		env.client("Vfx.Quality").tier = function()
			return "High"
		end
		local plain = Vfx.play("Fireball/v2", ctxOf(player, parent, model))
		env.tick(def.castTime + 0.2)
		local alone = parent:FindFirstChild("Projectile")
		T.eq(#findAll(alone, "Trail"), 0, "trails = false isolates the sprite")
		T.eq(#findAll(alone, "ParticleEmitter"), 0)
		T.ok(alone:FindFirstChild("Impostor"))
		plain.stop()
		look.setOptions(nil)
	end)
end
