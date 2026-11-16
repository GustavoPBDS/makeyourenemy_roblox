-- Smoke and logic tests of tools/vfxlab/MYEVfxLab.lua on a fake client (headless:
-- no UI). They cannot show the lab looks right in Studio; they prove the stage is
-- isolated, playback and loops work, measurements and warnings come from what
-- happened, and stopLab leaves nothing behind.
return function(T)
	local PATH = "tools/vfxlab/MYEVfxLab.lua"
	T.preload(PATH)
	local V3 = T.Vector3.new

	local function start(options: { studio: boolean?, client: boolean? }?)
		local env = T.env()
		env.world.config.isStudio = if options and options.studio ~= nil then options.studio else true
		env.boot({ ai = false })
		local player = env.makeLocalPlayer(1)
		if options and options.client == false then
			env.world.config.isClient = false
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
		has(text, "ASSET_LOAD_FAILED x1: Leaky could not load rbxassetid://777")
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
end
