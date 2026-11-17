-- Smoke and logic tests of tools/vfxlab/MYEVfxLab.lua on a fake client (headless:
-- no UI). They cannot show the lab looks right in Studio; they prove the stage is
-- isolated, playback and loops work, measurements and warnings come from what
-- happened, and stopLab leaves nothing behind.
return function(T)
	local PATH = "tools/vfxlab/MYEVfxLab.lua"
	local FIXTURE = "tests/fixtures/LookVersionProbe.luau"
	T.preload(PATH)
	T.preload(FIXTURE)
	local V3 = T.Vector3.new

	local function start(options: { studio: boolean?, client: boolean?, withV2: boolean? }?)
		local env = T.env()
		env.world.config.isStudio = if options and options.studio ~= nil then options.studio else true
		env.boot({ ai = false })
		-- Mechanism tests run on a known catalog (V1 active); the shipped catalog is checked by
		-- VfxLooks.spec ("catalog") and FireballV2.spec (first test), the only ones an activation changes.
		local catalog = env.shared("Config.VfxLooks")
		catalog.Fireball = { active = "v1", approved = { "v1" } }
		catalog.Burn = { active = "v1", approved = { "v1" } }
		local player = env.makeLocalPlayer(1)
		if options and options.client == false then
			env.world.config.isClient = false
		end
		if options and options.withV2 then -- an experimental Fireball version (test fixture, not art)
			local module = env.world.Instance.new("ModuleScript", player.PlayerScripts.Client.Vfx.Looks.Fireball)
			module.Name = "v9"
			module.SourcePath = FIXTURE
		end
		env.globals._G.MYEVfxLab_Options = { headless = true }
		env.advance(1)
		local before = { connections = env.world.connections, tasks = env.scheduler:pending(), workspace = #env.find("Workspace"):GetDescendants() }
		env.runFile(PATH)
		return env, env.globals._G.MYEVfxLab, before, player
	end

	local function effects(env)
		return env.find("Workspace.VfxLab.Effects")
	end

	local function names(folder): { string }
		local list = {}
		for _, child in folder:GetChildren() do
			table.insert(list, child.Name)
		end
		table.sort(list)
		return list
	end

	local function reportText(env, lab): string
		local from = #env.output
		lab.report()
		local lines = {}
		for index = from + 1, #env.output do
			table.insert(lines, env.output[index].text)
		end
		return table.concat(lines, "\n")
	end

	local function has(text: string, piece: string)
		T.ok(string.find(text, piece, 1, true), `expected "{piece}" in:\n{text}`)
	end

	T.test("refuses to run outside Studio or on the server view; creates nothing then", function()
		local env, lab, before = start({ studio = false })
		T.no(lab)
		T.eq(#env.find("Workspace"):GetDescendants(), before.workspace)
		local env2, lab2 = start({ client = false })
		T.no(lab2)
		T.no(env2.find("Workspace"):FindFirstChild("VfxLab"))
	end)

	T.test("builds an isolated stage, moves the character there and lists every effect", function()
		local env, lab, _, player = start()
		T.ok(lab, "lab API published")
		local stage = env.find("Workspace.VfxLab")
		T.eq(names(stage), { "Effects", "Floor", "Target" })
		T.ok(stage.Floor:FindFirstChild("Ground"))
		T.ok(stage.Target:FindFirstChild("ElementGlow"), "the target carries the glow the hit effects use")
		T.near((env.root(player).Position - V3(0, 3.5, -7000)).Magnitude, 0, 0.01, "character on the stage")
		T.eq(env.find("Lighting").ClockTime, 14)
		T.no(env.find("Workspace"):FindFirstChild("Runtime") and env.find("Workspace.Runtime"):FindFirstChild("VfxLab"), "nothing of the lab in the game's Runtime folder")

		local keys = lab.list()
		T.ok(table.find(keys, "Projectile"))
		T.ok(table.find(keys, "BossAbility/FireBurst"))
		T.ok(table.find(keys, "BossHit"))
		T.eq(lab.settings.selected, keys[1])
	end)

	T.test("play: casts into the lab folder, hits the lab target, measures the run and reports no warning", function()
		local env, lab = start()
		lab.set({ selected = "Projectile", distance = 20 })
		T.ok(lab.play())
		T.eq(names(effects(env)), { "Projectile" })
		env.tick(0.35)
		T.eq(#effects(env):GetChildren(), 0, "stopped at the target 20 studs away")
		env.tick(2)
		local text = reportText(env, lab)
		has(text, "effect: Projectile (Energy Blast projectile) version v1")
		has(text, "ability data: damage=25 cooldown=3 range=60 speed=80 radius=3")
		has(text, "#1 Projectile [play] casts 1 | frames")
		has(text, "leftover 0")
		has(text, "peak by class: Part 1")
		has(text, "warnings: none")
		has(text, "not measured here")
	end)

	T.test("unknown effect: nothing is cast and the user is told", function()
		local env, lab = start()
		T.no(lab.play("NoSuchEffect"))
		T.eq(#effects(env):GetChildren(), 0)
		T.ok(string.find(env.output[#env.output].text, "unknown effect", 1, true))
	end)

	T.test("count presets cast N effects spread apart; the cap holds; stop removes them", function()
		local env, lab = start()
		lab.set({ selected = "Projectile", spread = 4 })
		lab.preset(5)
		lab.play()
		local balls = effects(env):GetChildren()
		T.eq(#balls, 5)
		local positions = {}
		for _, ball in balls do
			positions[tostring(ball.Position)] = true
		end
		local distinct = 0
		for _ in positions do
			distinct += 1
		end
		T.eq(distinct, 5, "each cast at its own position")
		lab.stop()
		T.eq(#effects(env):GetChildren(), 0)

		lab.set({ count = 999 })
		T.eq(lab.settings.count, 200, "hard cap")
		lab.set({ count = 1 })
	end)

	T.test("load failures: one line per asset with its Config/VfxAssets key, per run, also from the engine's own Output line", function()
		local env, lab = start()
		local textures = env.shared("Config.VfxAssets").Textures
		textures.LabProbeA = "rbxassetid://9101"
		textures.LabProbeB = "rbxassetid://9102"
		env.world.config.failAssets = { ["rbxassetid://9101"] = true, ["rbxassetid://9102"] = true }
		local Vfx = env.client("Vfx")
		Vfx.register({
			id = "TwoAssets",
			name = "two failing assets",
			duration = 0.3,
			assets = { "rbxassetid://9101", "rbxassetid://9102", "rbxassetid://9101" },
			play = function(ctx)
				for _ = 1, 3 do -- the same texture on three emitters is still one asset
					local emitter = env.world.Instance.new("ParticleEmitter", ctx.parent)
					emitter.Texture = "rbxassetid://9101"
				end
				return nil, 0.3
			end,
		})
		lab.play("TwoAssets")
		env.tick(0.1)
		env.find("LogService").MessageOut:Fire("ContentId: rbxassetid://9103 failed due to: No asset content representation found while do_not_fallback_to_baseline is set to true.", env.globals.Enum.MessageType.MessageError)
		env.tick(2.5)
		lab.play("TwoAssets")
		env.tick(2.5)
		local text = reportText(env, lab)
		has(text, "ASSET_LOAD_FAILED x5, 3 distinct:")
		has(text, "LabProbeA rbxassetid://9101 did not load (PreloadAsync Failure, TwoAssets) | x2 | effects: TwoAssets")
		has(text, "LabProbeB rbxassetid://9102 did not load (PreloadAsync Failure, TwoAssets) | x2")
		has(text, "rbxassetid://9103 did not load (engine: No asset content representation found")
		has(text, "load failed (this run): LabProbeA rbxassetid://9101 x1, LabProbeB rbxassetid://9102 x1, rbxassetid://9103 x1")
		T.eq(lab._state.history[2].loadFailed["rbxassetid://9103"], nil, "the engine line belongs to the run it happened in")
	end)

	T.test("loop casts every interval until stop; the run closes after the loop ends", function()
		local env, lab = start()
		lab.set({ selected = "BossHit", interval = 0.5 })
		lab.loop()
		env.tick(1.6)
		T.ok(lab._state.run.casts >= 3, "casts so far: " .. tostring(lab._state.run.casts))
		lab.stop()
		local casts = lab._state.run and lab._state.run.casts
		env.tick(3)
		T.no(lab._state.loopThread)
		T.eq(#lab._state.history, 1, "the open run finished once the loop stopped")
		T.eq(lab._state.history[1].casts, casts)
		T.eq(lab._state.history[1].kind, "loop")
	end)

	T.test("warnings come from what the effect did: leftovers, default particles, missing mesh, failed asset, not finished", function()
		local env, lab = start()
		env.world.config.failAssets = { ["rbxassetid://777"] = true }
		local Vfx = env.client("Vfx")
		Vfx.register({
			id = "Leaky",
			name = "Leaky test effect",
			duration = 0.5,
			assets = { "rbxassetid://777" },
			play = function(ctx)
				local holder = env.world.Instance.new("Part", ctx.parent)
				holder.Name = "Leak"
				env.world.Instance.new("ParticleEmitter", holder) -- default sparkles texture
				local mesh = env.world.Instance.new("MeshPart", ctx.parent) -- MeshId ""
				mesh.Name = "LeakMesh"
				local beam = env.world.Instance.new("Beam", holder)
				beam.Texture = "rbxassetid://12345"
				return nil, 0.5 -- never removes anything
			end,
		})
		lab.set({ selected = "Leaky" })
		lab.play()
		env.tick(2.5)
		local text = reportText(env, lab)
		has(text, "EFFECT_LEFTOVER x1: Leaky: 4 instance(s) still in the effects folder")
		has(text, "DEFAULT_PARTICLE_TEXTURE x1")
		has(text, "ASSET_MISSING x1: Leaky -> LeakMesh (MeshPart).MeshId is empty")
		has(text, "ASSET_LOAD_FAILED x1, 1 distinct:")
		has(text, "rbxassetid://777 did not load (PreloadAsync Failure, Leaky) | x1 | effects: Leaky")
		has(text, "peak instances 4 (emitters 1, beams 1, trails 0, meshes 1)")
		has(text, "cleanup never empty")
		T.eq(lab._state.warnings.EFFECT_NOT_FINISHED, nil, "a handle with a duration counts as done")

		lab.clear()
		T.eq(#effects(env):GetChildren(), 0, "clear removes the leftovers")
	end)

	T.test("degradation is flagged only from measured frame times across runs", function()
		local env, lab = start()
		lab.set({ selected = "BossHit" })
		for run = 1, 3 do
			lab.play()
			env.tick(2, if run == 3 then 1 / 10 else 1 / 60) -- the third run renders at 10 fps
		end
		T.eq(#lab._state.history, 3)
		T.ok(lab._state.warnings.PERF_DEGRADATION, "p95 grew from 16.7 ms to 100 ms")
		has(reportText(env, lab), "growth across 3 runs (measured)")
	end)

	T.test("stage settings rebuild the stage: closed room, night, no target, cameras", function()
		local env, lab = start()
		lab.set({ scenario = "Closed", lighting = "Night", targetMode = "None", camera = "Front" })
		local stage = env.find("Workspace.VfxLab")
		T.eq(names(stage), { "Effects", "Floor", "Room" })
		T.eq(env.find("Lighting").ClockTime, 0)
		T.eq(env.find("Lighting").FogEnd, 100000, "no fog wall inside the room")
		local camera = env.find("Workspace").CurrentCamera
		T.eq(camera.CameraType, env.globals.Enum.CameraType.Scriptable)
		lab.set({ camera = "Free", scenario = "Open", background = "Dark" })
		T.eq(camera.CameraType, env.globals.Enum.CameraType.Custom)
		T.eq(env.find("Lighting").FogEnd, 300, "fog paints the open background")
		T.eq(env.find("Lighting").FogColor, env.globals.Color3.fromRGB(22, 22, 26))
		lab.set({ scenario = "Nope", distance = "abc" })
		T.eq(lab.settings.scenario, "Open", "invalid values are ignored")
		T.eq(lab.settings.distance, 20)

		lab.set({ targetMode = "Moving", targetSpeed = 8 })
		local root = stage.Target.PrimaryPart
		local before = root.Position
		env.tick(0.5)
		T.ok((root.Position - before).Magnitude > 0.5, "the moving target moves")
	end)

	T.test("components: ctx.only reaches the effect", function()
		local env, lab = start()
		lab.set({ selected = "BossHit", only = { Flash = true } })
		lab.play()
		T.eq(#effects(env):GetChildren(), 0, "popup switched off")
		lab.set({ only = false }) -- false = every component (nil would be "no change")
		lab.play()
		T.eq(names(effects(env)), { "Popup" })
	end)

	T.test("capture: countdown, phases, then a report; compare plays both effects at once", function()
		local env, lab = start()
		lab.capture("Projectile")
		env.tick(2.9)
		T.eq(#effects(env):GetChildren(), 0, "still counting down")
		env.tick(0.3)
		T.eq(names(effects(env)), { "Projectile" }, "cast after the countdown")
		local from = #env.output
		env.tick(4)
		local printed = false
		for index = from + 1, #env.output do
			printed = printed or string.find(env.output[index].text, "[VFXLAB-REPORT]   #1 Projectile [capture]", 1, true) ~= nil
		end
		T.ok(printed, "the capture ends with a report")

		lab.compare("Projectile", "BossAbility/FireBurst", "simultaneous")
		env.tick(3.2)
		T.eq(names(effects(env)), { "Area", "Popup", "Projectile" })
		env.tick(4)
		T.eq(#effects(env):GetChildren(), 0)
	end)

	-- The lab with its interface (the fake accepts any Gui class; buttons and keys fire as signals).
	local function startWithUi()
		local env = T.env()
		env.world.config.isStudio = true
		env.boot({ ai = false })
		-- Mechanism tests run on a known catalog (V1 active); the shipped catalog is checked by
		-- VfxLooks.spec ("catalog") and FireballV2.spec (first test), the only ones an activation changes.
		local catalog = env.shared("Config.VfxLooks")
		catalog.Fireball = { active = "v1", approved = { "v1" } }
		catalog.Burn = { active = "v1", approved = { "v1" } }
		local player = env.makeLocalPlayer(1)
		local hud = env.world.Instance.new("ScreenGui", player.PlayerGui) -- the game's own interface
		hud.Name = "Interface"
		env.globals._G.MYEVfxLab_Options = nil
		env.advance(1)
		local before = { connections = env.world.connections, tasks = env.scheduler:pending() }
		env.runFile(PATH)
		local lab = env.globals._G.MYEVfxLab
		local guis = {
			lab = player.PlayerGui:FindFirstChild("MYEVfxLab"),
			overlay = player.PlayerGui:FindFirstChild("MYEVfxLabOverlay"),
			show = player.PlayerGui:FindFirstChild("MYEVfxLabShow"),
			hud = hud,
		}
		local function press(keyName: string, processed: boolean?)
			env.find("UserInputService").InputBegan:Fire({ KeyCode = env.globals.Enum.KeyCode[keyName], UserInputType = env.globals.Enum.UserInputType.Keyboard }, processed == true)
			env.advance(0.05)
		end
		return env, lab, before, guis, press
	end

	T.test("regression: F7 hides and shows the interface again, even with a text box focused; the game HUD follows", function()
		local env, lab, _, guis, press = startWithUi()
		T.ok(guis.lab and guis.overlay and guis.show, "lab guis created")
		T.eq(guis.lab.Enabled, true)
		T.eq(guis.show.Enabled, false, "no 'show' button while the UI is visible")
		lab.set({ selected = "BossHit", distance = 33 })

		press("F7")
		T.eq(guis.lab.Enabled, false, "hidden")
		T.eq(guis.hud.Enabled, false, "the game's interface is hidden for recordings")
		T.eq(guis.show.Enabled, true, "a small 'Show UI' button remains")

		press("F7", true) -- processed = true: a focused text box, as happens after copying the report
		T.eq(guis.lab.Enabled, true, "shown again")
		T.eq(guis.hud.Enabled, true, "the game's interface is back")
		T.eq(guis.show.Enabled, false)
		T.eq(lab.settings.selected, "BossHit", "state kept")
		T.eq(lab.settings.distance, 33)

		-- the button works as a mouse fallback, and ui(false) / ui(true) match the key
		lab.ui(false)
		T.eq(guis.lab.Enabled, false)
		guis.show:FindFirstChildWhichIsA("TextButton").MouseButton1Click:Fire()
		env.advance(0.05)
		T.eq(guis.lab.Enabled, true, "the 'Show UI' button shows the interface")
		T.eq(lab.ui(false), false)
		T.eq(lab.ui(true), true)
	end)

	T.test("regression: a capture keeps the screen clean (no lab gui, no 'show' button) and restores the interface after", function()
		local env, lab, _, guis, press = startWithUi()
		lab.set({ selected = "Projectile" })
		press("F6")
		env.tick(1)
		T.eq(guis.lab.Enabled, false, "UI hidden during the capture")
		T.eq(guis.show.Enabled, false, "no 'show' button during the capture")
		T.eq(guis.hud.Enabled, false)
		T.eq(guis.overlay.Enabled, true, "only the countdown overlay")
		env.tick(6)
		T.eq(guis.lab.Enabled, true, "interface back after the capture")
		T.eq(guis.hud.Enabled, true)
		T.eq(guis.overlay.Enabled, false)

		press("F7") -- hidden by hand, then a capture: it stays hidden afterwards, as it was
		press("F6")
		env.tick(7)
		T.eq(guis.lab.Enabled, false)
		T.eq(guis.show.Enabled, true)
	end)

	T.test("regression: stopLab with the interface restores the game HUD and leaves no input listener", function()
		local env, lab, before, guis, press = startWithUi()
		press("F7")
		T.eq(guis.hud.Enabled, false)
		lab.stopLab()
		env.advance(5)
		T.eq(guis.hud.Enabled, true, "game HUD restored")
		T.no(guis.hud.Parent == nil, "game HUD untouched")
		T.no(env.find("Players").LocalPlayer.PlayerGui:FindFirstChild("MYEVfxLab"))
		T.no(env.find("Players").LocalPlayer.PlayerGui:FindFirstChild("MYEVfxLabShow"))
		T.eq(env.world.connections, before.connections, "input, button and heartbeat listeners removed")
		T.eq(env.scheduler:pending(), before.tasks, "status loop ended")
		press("F7") -- nothing listens any more
		T.no(env.globals._G.MYEVfxLab)
	end)

	T.test("stopLab removes the stage, restores lighting, camera and character, and every listener", function()
		local env, lab, before, player = start()
		lab.set({ selected = "Projectile", lighting = "Night", camera = "Top" })
		lab.loop()
		env.tick(1)
		lab.stopLab()
		env.advance(5)
		T.no(env.find("Workspace"):FindFirstChild("VfxLab"))
		T.eq(env.find("Lighting").ClockTime, 14)
		T.eq(env.find("Workspace").CurrentCamera.CameraType, env.globals.Enum.CameraType.Custom)
		T.eq(env.world.connections, before.connections, "listeners removed")
		T.eq(env.scheduler:pending(), before.tasks, "loop and status tasks ended")
		T.no(env.globals._G.MYEVfxLab)
		T.near((env.root(player).Position - V3(0, 3, -300)).Magnitude, 0, 0.01, "character back where it was (hub spawn of the test map)")
	end)
	---------------------------------------------------------------- skill looks and versions
	local function emitterCount(root): number
		local total = 0
		for _, item in root:GetDescendants() do
			if item.ClassName == "ParticleEmitter" then
				total += 1
			end
		end
		return total
	end

	T.test("Fireball look: listed per version, played from the game's look into the lab stage, measured on the folder AND on the character / target", function()
		local env, lab, _, player = start()
		local keys = lab.list()
		T.ok(table.find(keys, "Fireball/v1"), "one entry per look version")
		lab.set({ selected = "Fireball/v1", distance = 20 })
		local characterBefore = #player.Character:GetDescendants()
		T.ok(lab.play())
		T.ok(#player.Character:GetDescendants() > characterBefore, "the charge is in the character's hand")
		env.tick(0.5)
		T.ok(effects(env):FindFirstChild("Projectile"), "the sphere flies in the lab folder")
		env.tick(0.4)
		T.ok(emitterCount(env.find("Workspace.VfxLab.Target")) > 0, "the lab target burns")
		env.tick(8)
		local text = reportText(env, lab)
		has(text, "effect: Fireball/v1 (Fireball (skill look) / v1 [active, approved]) version v1")
		has(text, "look versions (Config/VfxLooks): v1 [active, approved]")
		has(text, "textures of this version: 7 key(s), 0 published")
		has(text, "ASSET_KEY_EMPTY x1: Fireball/v1 uses 7 unpublished Config/VfxAssets.Textures key(s): FlameSheet, Ember, Smoke, Glow, ShockRing, FlameTrail, FireBurst")
		has(text, "leftover 0")
		has(text, "left 0 |")
		T.no(lab._state.warnings.EFFECT_LEFTOVER)
		T.no(lab._state.warnings.EFFECT_LEFTOVER_ATTACHED)
		T.no(lab._state.warnings.EFFECT_FAILED)
		T.ok(lab._state.history[1].attachedPeak > 0, "charge and burn counted outside the folder")
		T.eq(#player.Character:GetDescendants(), characterBefore)
		local runtime = env.find("Workspace"):FindFirstChild("Runtime")
		T.eq(runtime and runtime:FindFirstChild("Effects") and #runtime.Effects:GetChildren() or 0, 0, "nothing in the game's effects folder")
	end)

	T.test("Fireball look: stop during the burn removes it from the target at once", function()
		local env, lab = start()
		lab.set({ selected = "Fireball/v1", distance = 20 })
		local target = env.find("Workspace.VfxLab.Target")
		local before = #target:GetDescendants()
		lab.play()
		env.tick(0.9)
		T.ok(#target:GetDescendants() > before, "burning")
		lab.stop()
		T.eq(#target:GetDescendants(), before, "burn gone")
		T.eq(#effects(env):GetChildren(), 0, "burst gone")
		env.tick(8)
		T.no(lab._state.warnings.EFFECT_LEFTOVER_ATTACHED)
	end)

	T.test("A/B: an experimental version is listed as such and compares with the active one", function()
		local env, lab = start({ withV2 = true })
		local keys = lab.list()
		T.ok(table.find(keys, "Fireball/v9"))
		lab.compare("Fireball/v1", "Fireball/v9", "sequential")
		env.tick(3 + 7 + 1 + 7 + 3)
		local text = table.concat((function()
			local lines = {}
			for _, entry in env.output do
				table.insert(lines, entry.text)
			end
			return lines
		end)(), "\n")
		has(text, "#1 Fireball/v1 [compare-sequential]")
		has(text, "#2 Fireball/v9 [compare-sequential]")
		has(text, "v9 [experimental]")
		T.no(lab._state.warnings.EFFECT_LEFTOVER)
		T.no(lab._state.warnings.EFFECT_LEFTOVER_ATTACHED)
		T.eq(#effects(env):GetChildren(), 0)

		lab.compare("Fireball/v1", "Fireball/v9", "simultaneous")
		env.tick(3 + 7 + 3)
		T.no(lab._state.warnings.EFFECT_LEFTOVER)
		T.eq(#effects(env):GetChildren(), 0)
	end)

	T.test("Fireball V2: NOT READY while its textures are unpublished (required vs optional in the report)", function()
		local env, lab = start()
		-- Empty the keys here: the real Config/VfxAssets now holds the published ids.
		local textures = env.shared("Config.VfxAssets").Textures
		for key in textures do
			if string.sub(key, 1, 10) == "FireballV2" then
				textures[key] = ""
			end
		end
		lab.set({ selected = "Fireball/v2", distance = 20 })
		lab.play()
		env.tick(8)
		T.ok(lab._state.warnings.LOOK_NOT_READY, "LOOK_NOT_READY raised")
		T.ok(string.find(lab._state.warnings.LOOK_NOT_READY.detail, "FireballV2BurnLoop", 1, true), "the burn of the same version counts as required")
		local text = reportText(env, lab)
		has(text, "textures of this version: 13 key(s), 0 published")
		has(text, "optional textures (alternative settings only): 5 key(s), 0 published")
		has(text, "readiness: NOT READY for an art review")
		has(text, "look options (lookOptions): alwaysOnTop=false compact=false fragments=true hysteresis=false licks=true lights=true rows=5 trails=true")
		T.eq(#effects(env):GetChildren(), 0)
		T.no(lab._state.warnings.EFFECT_LEFTOVER)
		T.no(lab._state.warnings.EFFECT_LEFTOVER_ATTACHED)
	end)

	T.test("Fireball V2: lookOptions (rows, compact, hysteresis, layers), pitch down onto the floor, reset by stopLab", function()
		local env, lab, _, player = start()
		local textures = env.shared("Config.VfxAssets").Textures
		for key in textures do
			if string.sub(key, 1, 10) == "FireballV2" then
				textures[key] = "rbxassetid://" .. (8000 + #key)
			end
		end
		local look = env.require(player.PlayerScripts.Client.Vfx.Looks.Fireball.v2)
		T.no(lab.lookOptions("Fireball/v1", { rows = "7" }), "v1 offers no options")
		local options, problems = lab.lookOptions("Fireball/v2", { rows = "7", hysteresis = 4, colour = 1 })
		T.eq(options.rows, "7")
		T.eq(look.flightSpec().hysteresis, 4)
		T.eq(problems, { "colour = 1" })
		lab.lookOptions("Fireball/v2", { compact = true })
		T.eq(look.flightSpec().sheets, { "FireballV2FlightAtlas5" })

		-- pitch: the cast points down and bursts on the floor (normal up)
		local ground = env.find("Workspace.VfxLab.Floor.Ground")
		local floorY = ground.Position.Y + ground.Size.Y / 2
		env.world.config.raycast = function(origin, direction)
			local to = origin + direction
			if origin.Y > floorY and to.Y <= floorY then
				local t = (origin.Y - floorY) / (origin.Y - to.Y)
				return { Position = origin + direction * t, Normal = V3(0, 1, 0), Instance = ground, Distance = direction.Magnitude * t }
			end
			return nil
		end
		lab.set({ selected = "Fireball/v2", targetMode = "None", pitch = 20 })
		lab.play()
		local impact = nil
		for _ = 1, 120 do
			env.tick(1 / 60)
			impact = impact or effects(env):FindFirstChild("FireballV2Impact")
		end
		T.ok(impact, "burst on the floor")
		T.near(impact.CFrame.LookVector.Y, 1, 1e-3, "the floor's normal")
		T.near(impact.Position.Y, floorY + 2.13, 1e-3)
		has(reportText(env, lab), "pitch 20 deg")
		lab.clear()

		lab.stopLab()
		T.eq(look.options.rows, "5", "lab settings never outlive the lab")
		T.eq(look.options.compact, false)
	end)

	T.test("report: impostor peak per run, the sheets really drawn and the quality tier (Fireball V2, High then Low)", function()
		local env, lab = start()
		local textures = env.shared("Config.VfxAssets").Textures
		for key in textures do
			if string.sub(key, 1, 10) == "FireballV2" then
				textures[key] = "rbxassetid://" .. (8000 + #key)
			end
		end
		local function runLines(text: string, prefix: string): { string }
			local found = {}
			for line in string.gmatch(text, "[^\n]+") do
				if string.find(line, prefix, 1, true) then
					table.insert(found, line)
				end
			end
			return found
		end
		local function peaks(text: string): { number }
			local list = {}
			for _, line in runLines(text, "impostor (measured):") do
				table.insert(list, tonumber(string.match(line, "peak (%d+) %(this run%)")))
			end
			return list
		end

		lab.set({ selected = "Fireball/v2", distance = 20, count = 3 })
		lab.play()
		env.tick(8)
		lab.set({ count = 1 })
		lab.play()
		env.tick(8)
		local text = reportText(env, lab)
		local p = peaks(text)
		T.eq(#p, 2, "one impostor line per run")
		T.ok(p[1] >= 4, "3 copies at once: at least 3 flights and the residue")
		T.ok(p[2] < p[1], "the second run reports its own peak, not the session's")
		has(text, "quality (measured): tier High, graphics level 0 (automatic)")
		local sheets = runLines(text, "impostor sheets drawn (measured, drawings per sheet):")
		T.eq(#sheets, 2)
		T.ok(string.find(sheets[2], "FireballV2FlightA%d+ %d+ %(PerAngle 4x4 @256 px%)"), "default settings: a 256 px flight sheet of one angle")
		T.ok(string.find(sheets[2], "FireballV2Hand ", 1, true), "the hand sheet")
		T.no(string.find(sheets[2], "FireballV2FlightAtlas5", 1, true), "the compact atlas is not used at High")

		-- The real Low tier: the compact atlas, and the report says so.
		local Quality = env.client("Vfx.Quality")
		Quality.tier = function()
			return "Low"
		end
		Quality.level = function()
			return 2
		end
		lab.play()
		env.tick(8)
		text = reportText(env, lab)
		has(text, "quality (measured): tier Low, graphics level 2 (manual)")
		sheets = runLines(text, "impostor sheets drawn (measured, drawings per sheet):")
		T.ok(string.find(sheets[3], "FireballV2FlightAtlas5 ", 1, true) and string.find(sheets[3], "(Packed 8x8 @128 px)", 1, true), "Low draws the compact atlas")
		T.no(string.find(sheets[3], "FireballV2FlightA%d"), "and not the 256 px flight sheets")

		-- A tier that changes during a run is reported as such.
		Quality.tier = function()
			return "High"
		end
		Quality.level = function()
			return 0
		end
		lab.play()
		env.tick(1)
		Quality.tier = function()
			return "Low"
		end
		Quality.level = function()
			return 2
		end
		env.tick(8)
		has(reportText(env, lab), "quality (measured): tier High, graphics level 0 (automatic) at the start -> tier Low, graphics level 2 (manual) at the end (changed during the run)")
		T.eq(#effects(env):GetChildren(), 0)
	end)

	T.test("impostor probe: provisional, validated, flies the Fireball path, measured and cleaned; never outlives the lab", function()
		local env, lab = start()
		local Vfx = env.client("Vfx")
		T.no(lab.impostorProbe("5", {}), "a spec without sheets is refused")
		T.eq(lab.impostorProbe("5", { "rbxassetid://9001" }), "LabImpostorProbe")
		T.eq(lab.settings.selected, "LabImpostorProbe")
		lab.play()
		env.tick(0.2)
		local holder = effects(env):FindFirstChild("Projectile")
		T.ok(holder and holder:FindFirstChild("Impostor"), "a billboard rides the flight")
		env.tick(3)
		local text = reportText(env, lab)
		has(text, "Impostor probe 5 angles [PROVISIONAL TEST ASSET - not art]")
		has(text, "impostor (measured): created 1, destroyed 1, still active 0, peak 1 (this run), not drawn (missing sheet) 0")
		has(text, "billboards peak 1")
		has(text, "leftover 0")

		local sheets = {}
		for index = 1, 7 do
			sheets[index] = if index == 3 then "FlameSheet" else "rbxassetid://" .. (9100 + index)
		end
		T.eq(lab.impostorProbe("7", sheets), "LabImpostorProbe", "re-registering replaces the probe")
		lab.play()
		env.tick(3)
		T.ok(lab._state.warnings.IMPOSTOR_TEXTURE_MISSING, "an unpublished sheet is reported")
		T.eq(#effects(env):GetChildren(), 0)

		lab.stopLab()
		T.no(Vfx.get("LabImpostorProbe"), "the probe is unregistered with the lab")
		T.ok(Vfx.get("Fireball"), "shipped effects stay")
	end)
end
