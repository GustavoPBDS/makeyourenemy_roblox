-- Multi-angle impostor (client/Vfx/Impostor) on a fake client: spec validation,
-- atlas layouts (one sheet per angle, packed atlas), row choice with hysteresis,
-- view angle and screen turn, anchor placement, animated drawings with holds,
-- missing sheets, and the runtime (row switches only on a drawing change, cleanup).
-- The layouts are those of Fireball iteration C (docs/art-production/methods/IMPOSTOR.md);
-- the ids are fake: nothing here judges art, and the fake renders nothing.
return function(T)
	local V3 = T.Vector3.new
	local CF = T.CFrame
	local Vector2 = require("@lune/roblox").Vector2

	local function seven()
		local sheets = {}
		for index = 1, 7 do
			sheets[index] = "rbxassetid://" .. (100 + index)
		end
		return {
			angles = { 0, 15, 32, 55, 90, 135, 165 },
			sheets = sheets,
			grid = { columns = 4, rows = 4 },
			cellPixels = 256,
			intro = { from = 0, count = 3 },
			loop = { from = 3, count = 12 },
			fps = 12,
			size = 6.6,
			anchor = Vector2.new(0.5, 171 / 256),
			hysteresis = 6,
		}
	end

	local function five()
		return {
			angles = { 0, 45, 90, 135, 180 },
			sheets = { "rbxassetid://200" },
			packing = "Packed",
			grid = { columns = 8, rows = 8 },
			cellPixels = 128,
			cellsPerAngle = 12,
			loop = { from = 0, count = 12 },
			fps = 12,
			size = 6.6,
			anchor = Vector2.new(0.5, 171 / 256),
			hysteresis = 8,
		}
	end

	local function kit()
		local env = T.env()
		env.boot({ ai = false })
		local player = env.makeLocalPlayer(1)
		local Impostor = env.client("Vfx.Impostor")
		local Scope = env.client("Vfx.Scope")
		local holder = env.world.Instance.new("Part", env.find("Workspace"))
		holder.Name = "Holder"
		holder.CFrame = CF.lookAt(V3(0, 0, 0), V3(0, 0, 1)) -- flying towards +Z
		return env, Impostor, Scope, holder, player
	end

	-- Camera on a circle around the origin at `angle` degrees of view (0 = behind a +Z flight).
	local function cameraAt(env, angle: number)
		local position = V3(math.sin(math.rad(angle)) * 15, 0.01, -math.cos(math.rad(angle)) * 15)
		env.find("Workspace").Camera.CFrame = CF.lookAt(position, V3(0, 0, 0))
	end

	T.test("check: accepts the two iteration C layouts and refuses broken specs", function()
		local _, Impostor = kit()
		T.no(Impostor.check(seven()), "7 rows, one 4x4 sheet of 256 px per angle, launch + loop")
		T.no(Impostor.check(five()), "5 rows packed in one 8x8 atlas of 128 px")
		local function bad(change, piece)
			local spec = seven()
			change(spec)
			local reason = Impostor.check(spec)
			T.ok(reason and string.find(reason, piece, 1, true), `expected "{piece}", got {tostring(reason)}`)
		end
		bad(function(spec)
			spec.angles = { 0, 90, 45, 135, 165, 170, 175 }
		end, "ascend")
		bad(function(spec)
			spec.packing = "PerAngle"
			table.remove(spec.sheets)
		end, "PerAngle needs one sheet per angle")
		bad(function(spec)
			spec.loop = { from = 3, count = 14 }
		end, "inside one row")
		bad(function(spec)
			spec.loop.holds = { 1, 2 }
		end, "one entry per drawing")
		bad(function(spec)
			spec.size = 0
		end, "size")
		bad(function(spec)
			spec.low = { angles = { 0 } }
		end, "low:")
		local packed = five()
		packed.angles = { 0, 15, 32, 55, 90, 135, 165 }
		packed.cellsPerAngle = 15
		T.ok(string.find(Impostor.check(packed) or "", "do not fit", 1, true), "7 rows x 15 cells do not fit one 8x8 atlas")
		packed.sheets = { "rbxassetid://1", "rbxassetid://2" }
		T.no(Impostor.check(packed), "they fit in two")
	end)

	T.test("cell: sheet and pixel offset for one sheet per angle and for packed atlases", function()
		local _, Impostor = kit()
		T.eq({ Impostor.cell(seven(), 3, 5) }, { 3, Vector2.new(256, 256) })
		T.eq({ Impostor.cell(seven(), 7, 14) }, { 7, Vector2.new(512, 768) })
		T.eq({ Impostor.cell(five(), 2, 0) }, { 1, Vector2.new(512, 128) }, "row 2 starts at cell 12")
		T.eq({ Impostor.cell(five(), 5, 11) }, { 1, Vector2.new(384, 896) }, "last cell used: 59")
		local twoSheets = five()
		twoSheets.angles = { 0, 15, 32, 55, 90, 135, 165 }
		twoSheets.sheets = { "rbxassetid://1", "rbxassetid://2" }
		T.eq({ Impostor.cell(twoSheets, 6, 4) }, { 2, Vector2.new(0, 0) }, "cell 64 opens the second sheet")
	end)

	T.test("pickRow: nearest row, then hysteresis past the midpoint", function()
		local _, Impostor = kit()
		local angles = five().angles
		T.eq(Impostor.pickRow(angles, nil, 30, 8), 2)
		T.eq(Impostor.pickRow(angles, nil, 170, 8), 5)
		T.eq(Impostor.pickRow(angles, 1, 28, 6), 1, "22.5 + 6 not passed")
		T.eq(Impostor.pickRow(angles, 1, 29, 6), 2)
		T.eq(Impostor.pickRow(angles, 2, 17, 6), 2, "22.5 - 6 not passed on the way back")
		T.eq(Impostor.pickRow(angles, 2, 16, 6), 1)
		T.eq(Impostor.pickRow(angles, 1, 175, 6), 5, "a large jump crosses several rows")
		-- IMPOSTOR.md section 3: a camera oscillating +-5 degrees on a boundary at 1.5 Hz, rows picked 12 times a second.
		local function switches(margin: number): number
			local row, count = nil, 0
			for frame = 0, 71 do
				local angle = 22.5 + 5 * math.sin(2 * math.pi * 1.5 * frame / 12)
				local picked = Impostor.pickRow(angles, row, angle, margin)
				if row and picked ~= row then
					count += 1
				end
				row = picked
			end
			return count
		end
		T.ok(switches(0) >= 10, "without hysteresis it flickers")
		T.eq(switches(8), 0, "with 8 degrees it holds")
	end)

	T.test("viewAngle and screenRotation follow the conventions (0 = behind, cell up = projected trail)", function()
		local _, Impostor = kit()
		local forward = V3(0, 0, 1)
		T.near(Impostor.viewAngle(V3(0, 0, -10), V3(0, 0, 0), forward), 0, 1e-6, "camera behind")
		T.near(Impostor.viewAngle(V3(10, 0, 0), V3(0, 0, 0), forward), 90, 1e-6, "side")
		T.near(Impostor.viewAngle(V3(0, 0, 10), V3(0, 0, 0), forward), 180, 1e-6, "front")

		local camera = CF.lookAt(V3(0, 0, 10), V3(0, 0, 0)) -- looking at -Z, +X to the right
		T.near(Impostor.screenRotation(camera, V3(0, 0, 0), V3(1, 0, 0), 0, 0.1), -90, 1e-4, "flying right: trail on the left")
		T.near(math.abs(Impostor.screenRotation(camera, V3(0, 0, 0), V3(0, 1, 0), 0, 0.1)), 180, 1e-4, "flying up: trail below")
		T.near(Impostor.screenRotation(camera, V3(0, 0, 0), V3(0, -1, 0), 0, 0.1), 0, 1e-4, "falling: trail above")
		T.eq(Impostor.screenRotation(camera, V3(0, 0, 0), V3(0, 0, 1), 33, 0.1), 33, "flying at the camera: keeps the last turn")
		T.eq(Impostor.screenRotation(camera, V3(0, 0, 20), V3(1, 0, 0), 12, 0.1), 12, "behind the camera: keeps the last turn")
	end)

	T.test("placement: the anchor stays at the billboard centre whatever the turn, and the cell never leaves it", function()
		local _, Impostor = kit()
		local anchor = Vector2.new(0.5, 171 / 256)
		local box, share, centre = Impostor.placement(anchor, 6.6, 0)
		T.near(box, 2 * math.sqrt(0.25 + (171 / 256) ^ 2) * 6.6, 1e-6)
		T.near(share, 6.6 / box, 1e-9)
		T.near(centre.X, 0.5, 1e-6)
		T.ok(centre.Y < 0.5, "the cell centre is above its anchor (head low in the cell)")
		local _, _, turned = Impostor.placement(anchor, 6.6, 180)
		T.near(turned.Y - 0.5, 0.5 - centre.Y, 1e-6, "half a turn mirrors it")
		for _, rotation in { 0, 37, 90, 151, 180, -120 } do
			local _, cellShare, at = Impostor.placement(anchor, 6.6, rotation)
			-- the anchor, seen from the cell centre, sits at the box centre: |centre - 0.5| = distance anchor -> centre
			local distance = math.sqrt((at.X - 0.5) ^ 2 + (at.Y - 0.5) ^ 2)
			T.near(distance, math.sqrt(0 + (0.5 - 171 / 256) ^ 2) * cellShare, 1e-6) -- Vector2 is float32
			local radians = math.rad(rotation)
			for _, corner in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
				local dx, dy = (corner[1] - anchor.X) * cellShare, (corner[2] - anchor.Y) * cellShare
				local x = 0.5 + dx * math.cos(radians) - dy * math.sin(radians)
				local y = 0.5 + dx * math.sin(radians) + dy * math.cos(radians)
				T.ok(x >= -1e-6 and x <= 1 + 1e-6 and y >= -1e-6 and y <= 1 + 1e-6, "the turned cell stays inside the billboard (no clipped corners)")
			end
		end
		local _, _, centred = Impostor.placement(Vector2.new(0.5, 0.5), 4, 73)
		T.eq(centred, Vector2.new(0.5, 0.5))
	end)

	T.test("drawingAt: launch once, then the loop; holds; once", function()
		local _, Impostor = kit()
		local spec = seven()
		T.eq({ Impostor.drawingAt(spec, 0) }, { 1, 0 })
		T.eq({ Impostor.drawingAt(spec, 0.2) }, { 3, 2 }, "third launch drawing")
		T.eq({ Impostor.drawingAt(spec, 0.26) }, { 4, 3 }, "the loop starts at cell 3")
		T.eq({ Impostor.drawingAt(spec, 0.26 + 1 / 12) }, { 5, 4 })
		T.eq({ Impostor.drawingAt(spec, 0.26 + 1) }, { 16, 3 }, "a new round has a new key on the same cell")
		local charge = { angles = { 90 }, sheets = { "rbxassetid://1" }, grid = { columns = 4, rows = 4 }, cellPixels = 256, size = 2, fps = 24, once = true, loop = { from = 0, count = 8, holds = { 2, 2, 2, 1, 1, 1, 1, 1 } } }
		T.no(Impostor.check(charge))
		T.eq({ Impostor.drawingAt(charge, 0.1) }, { 2, 1 }, "drawings held for 2 frames at 24 fps")
		T.eq({ Impostor.drawingAt(charge, 0.3) }, { 5, 4 })
		T.eq({ Impostor.drawingAt(charge, 2) }, { 8, 7 }, "once: holds the last drawing")
	end)

	T.test("attach: an unpublished sheet draws nothing and names the key", function()
		local env, Impostor, Scope, holder = kit()
		local spec = seven()
		spec.sheets[4] = "FlameSheet" -- a Config/VfxAssets key, still ""
		local controller, missing = Impostor.attach(holder, spec, Scope.new())
		T.no(controller)
		T.eq(missing, { "FlameSheet" })
		T.eq(Impostor.missing(spec), { "FlameSheet" })
		T.no(holder:FindFirstChild("Impostor"), "no billboard")
		T.eq(Impostor.stats().missing, 1)
		T.eq(#env.logs("VFX_IMPOSTOR_MISSING"), 1)
		T.no(Impostor.attach(holder, { angles = {} }), "an invalid spec draws nothing")
		T.eq(#env.logs("VFX_IMPOSTOR_INVALID"), 1)
	end)

	T.test("runtime: first drawing at once, rows switch only with the drawing, the sprite turns, everything is removed", function()
		local env, Impostor, Scope, holder = kit()
		cameraAt(env, 0)
		local base = { connections = env.world.connections, tasks = env.scheduler:pending() }
		local scope = Scope.new()
		local controller = Impostor.attach(holder, seven(), scope)
		T.ok(controller)
		local gui = holder:FindFirstChild("Impostor")
		T.ok(gui, "a BillboardGui on the holder")
		T.eq(gui.Adornee, holder)
		T.eq(gui.AlwaysOnTop, false, "walls and the boss hide it")
		T.eq(gui.LightInfluence, 0)
		local cell = gui:FindFirstChild("Cell")
		T.eq(cell.Image, "rbxassetid://101", "row 1 (seen from behind) right away: no blank frame")
		T.eq(cell.ImageRectOffset, Vector2.new(0, 0))
		T.eq(cell.ImageRectSize, Vector2.new(256, 256))

		cameraAt(env, 90)
		env.tick(1 / 60)
		T.eq(cell.Image, "rbxassetid://101", "the camera moved mid-drawing: the row waits")
		env.tick(5 / 60) -- past 1/12 s: next drawing
		T.eq(cell.Image, "rbxassetid://105", "the 90 degree row with the new drawing")
		T.eq(cell.ImageRectOffset, Vector2.new(256, 0), "launch drawing 2 (cell 1)")
		T.eq(controller.switches, 1)
		T.near(math.abs(cell.Rotation), 90, 1, "seen from the side, the trail lies across the screen")

		env.tick(1)
		T.ok(Impostor.stats().drawings >= 12, "one update per drawing")
		T.ok(Impostor.stats().frames > 0)
		scope:destroy()
		T.no(holder:FindFirstChild("Impostor"), "removed with the scope")
		T.eq(env.world.connections, base.connections, "render loop and watcher disconnected")
		T.eq(Impostor.stats().active, 0)

		local second = Impostor.attach(holder, five())
		T.ok(second)
		holder:Destroy()
		T.eq(env.world.connections, base.connections, "the holder going away ends it too")
		T.eq(Impostor.stats().destroyed, 2)
		env.advance(1)
		T.eq(env.scheduler:pending(), base.tasks)
	end)

	T.test("lab counters: drawings per sheet key with how it was read; peak per run (resetPeak); resetStats clears", function()
		local env, Impostor, Scope, holder = kit()
		cameraAt(env, 0)
		Impostor.resetStats()
		local scope = Scope.new()
		T.ok(Impostor.attach(holder, seven(), scope))
		T.ok(Impostor.attach(holder, five(), scope))
		env.tick(1 / 60)
		local stats = Impostor.stats()
		T.eq(stats.peak, 2)
		T.ok((stats.sheets["rbxassetid://101"] or 0) >= 1, "row 1 of the 7-row set: its own sheet")
		T.ok((stats.sheets["rbxassetid://200"] or 0) >= 1, "the packed atlas")
		T.eq(stats.formats["rbxassetid://101"], "PerAngle 4x4 @256 px")
		T.eq(stats.formats["rbxassetid://200"], "Packed 8x8 @128 px")
		T.no(stats.sheets["rbxassetid://105"], "a row never shown is not counted")
		local drawn = 0
		for _, amount in stats.sheets do
			drawn += amount
		end
		T.eq(drawn, stats.drawings, "every drawing is counted on exactly one sheet")
		stats.sheets["rbxassetid://101"] = 999
		T.ok(Impostor.stats().sheets["rbxassetid://101"] ~= 999, "stats() hands out a copy")

		scope:destroy()
		T.eq(Impostor.stats().peak, 2, "the peak stays until it is reset")
		Impostor.resetPeak()
		T.eq(Impostor.stats().peak, 0, "resetPeak: restarts from what is active now")
		T.ok(Impostor.attach(holder, five()))
		T.eq(Impostor.stats().peak, 1, "the next run's own peak")
		Impostor.resetStats()
		T.eq(next(Impostor.stats().sheets), nil, "resetStats clears the drawings per sheet")
		T.eq(Impostor.stats().peak, 1, "resetStats keeps what is still active as the peak")
		holder:Destroy()
	end)

	T.test("runtime: hysteresis keeps a wavering camera on one row; without it the row flickers", function()
		local function run(margin: number): number
			local env, Impostor, _, holder = kit()
			local spec = five()
			spec.hysteresis = margin
			cameraAt(env, 22.5)
			local controller = Impostor.attach(holder, spec)
			for frame = 1, 120 do -- 2 s at 60 fps, +-5 degrees at 1.5 Hz over the 0 / 45 boundary
				cameraAt(env, 22.5 + 5 * math.sin(2 * math.pi * 1.5 * frame / 60))
				env.tick(1 / 60)
			end
			local switches = controller.switches
			controller:destroy()
			return switches
		end
		T.ok(run(0) >= 4, "no margin: flickers")
		T.eq(run(8), 0, "8 degrees: holds")
	end)
	---------------------------------------------------------------- Fireball V2 manifest (iteration C2) needs
	T.test("C2 flight timing: launch on 1s at 24 fps, then the loop entered at drawing 4, each drawing held 2 frames", function()
		local _, Impostor = kit()
		local holds = {}
		for index = 1, 12 do
			holds[index] = 2
		end
		local spec = seven()
		spec.fps = 24
		spec.loop = { from = 3, count = 12, holds = holds, startAt = 4 }
		T.no(Impostor.check(spec))
		T.eq({ Impostor.drawingAt(spec, 0) }, { 1, 0 })
		T.eq({ Impostor.drawingAt(spec, 2.5 / 24) }, { 3, 2 }, "third launch drawing")
		T.eq({ Impostor.drawingAt(spec, 3.2 / 24) }, { 8, 7 }, "the loop starts at cell 7 (drawing 4)")
		T.eq({ Impostor.drawingAt(spec, 5.2 / 24) }, { 9, 8 }, "two frames later, the next drawing")
		T.eq({ Impostor.drawingAt(spec, (3 + 14) / 24 + 0.01) }, { 15, 14 }, "last loop cell (8 drawings x 2 frames after cell 7)")
		T.eq({ Impostor.drawingAt(spec, (3 + 16) / 24 + 0.01) }, { 16, 3 }, "wraps to cell 3 with a new key")
		spec.loop.startAt = 12
		T.ok(Impostor.check(spec), "startAt outside the loop is refused")
	end)

	T.test("outro: finish() plays the end clip, then the impostor removes itself (burn end, hand residue)", function()
		local env, Impostor, _, holder = kit()
		cameraAt(env, 0)
		local base = env.world.connections
		local burn = { angles = { 0 }, sheets = { "rbxassetid://300" }, grid = { columns = 4, rows = 4 }, cellPixels = 256, size = 6.6, fps = 24, rotate = false,
			anchor = Vector2.new(0.5, 0.8), loop = { from = 0, count = 12 }, outro = { from = 12, count = 4, holds = { 2, 2, 3, 3 } } }
		T.no(Impostor.check(burn))
		local controller = Impostor.attach(holder, burn)
		local cell = holder.Impostor.Cell
		env.tick(0.5)
		T.ok(cell.ImageRectOffset.Y < 768, "looping in rows 0-2 of the sheet")
		controller:finish()
		T.eq(cell.ImageRectOffset, Vector2.new(0, 768), "the end clip starts at cell 12 at once")
		env.tick(5 / 24)
		T.eq(cell.ImageRectOffset, Vector2.new(512, 768), "cell 14 after 2 + 2 frames")
		env.tick(6 / 24)
		T.no(holder:FindFirstChild("Impostor"), "gone after the end clip (10 frames)")
		T.eq(env.world.connections, base)
		local plain = Impostor.attach(holder, five())
		plain:finish()
		T.no(holder:FindFirstChild("Impostor"), "without an outro, finish removes it at once")
	end)

	T.test("rotate = false keeps the cell upright; setScale resizes the billboard", function()
		local env, Impostor, _, holder = kit()
		cameraAt(env, 90)
		local spec = seven()
		spec.rotate = false
		local controller = Impostor.attach(holder, spec)
		env.tick(0.3)
		T.eq(holder.Impostor.Cell.Rotation, 0)
		local box = Impostor.placement(spec.anchor, spec.size, 0)
		T.eq(holder.Impostor.Size, T.env().globals.UDim2.new(box, 0, box, 0))
		controller:setScale(0.6)
		T.eq(holder.Impostor.Size, T.env().globals.UDim2.new(box * 0.6, 0, box * 0.6, 0), "a burn shrinking to 0.6")
		controller:destroy()
	end)

	T.test("surface mode (impact): rows by the horizontal angle to the normal, capped, mirrored on the other side", function()
		local env, Impostor, _, holder = kit()
		T.eq({ Impostor.surfaceAngle(V3(0, 5, 10), V3(0, 0, 0), V3(0, 0, 1), 90) }, { 0, false }, "in front of the wall")
		local angle, mirrored = Impostor.surfaceAngle(V3(10, 0, 10), V3(0, 0, 0), V3(0, 0, 1), 90)
		local angle2, mirrored2 = Impostor.surfaceAngle(V3(-10, 0, 10), V3(0, 0, 0), V3(0, 0, 1), 90)
		T.near(angle, 45, 1e-4)
		T.near(angle2, 45, 1e-4)
		T.ok(mirrored ~= mirrored2, "the two sides of the normal mirror each other")
		T.eq(Impostor.surfaceAngle(V3(10, 0, -10), V3(0, 0, 0), V3(0, 0, 1), 90), 90, "behind the wall plane: capped at 90")

		local impact = { angles = { 0, 45, 90 }, sheets = { "rbxassetid://401", "rbxassetid://402", "rbxassetid://403" }, grid = { columns = 4, rows = 4 }, cellPixels = 256,
			size = 21.33, anchor = Vector2.new(0.5, 0.6875), fps = 24, rotate = false, once = true, angleMode = "surface", hysteresis = 0,
			loop = { from = 0, count = 12, holds = { 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3 } } }
		T.no(Impostor.check(impact))
		holder.CFrame = CF.lookAt(V3(0, 0, 0), V3(0, 0, 1)) -- normal +Z
		env.find("Workspace").Camera.CFrame = CF.lookAt(V3(14, 2, 14), V3(0, 0, 0))
		Impostor.attach(holder, impact)
		local cell = holder.Impostor.Cell
		T.eq(cell.Image, "rbxassetid://402", "45 degree view")
		local firstSide = cell.ImageRectSize.X
		holder.Impostor:Destroy()
		env.find("Workspace").Camera.CFrame = CF.lookAt(V3(-14, 2, 14), V3(0, 0, 0))
		local other = Impostor.attach(holder, impact)
		T.eq(holder.Impostor.Cell.ImageRectSize.X, -firstSide, "the other side draws the cell mirrored")
		T.eq(math.abs(firstSide), 256)
		if holder.Impostor.Cell.ImageRectSize.X < 0 then
			T.eq(holder.Impostor.Cell.ImageRectOffset, Vector2.new(256, 0), "mirrored: the rect starts at the cell's right edge")
		end
		other:destroy()
		local noMirror = table.clone(impact)
		noMirror.mirror = false
		local plain = Impostor.attach(holder, noMirror)
		T.eq(holder.Impostor.Cell.ImageRectSize.X, 256, "mirror = false never flips")
		plain:destroy()
	end)

	T.test("an Attachment can carry the impostor (the hand)", function()
		local env, Impostor, _, holder = kit()
		cameraAt(env, 90)
		local palm = env.world.Instance.new("Attachment", holder)
		local hand = { angles = { 90 }, sheets = { "rbxassetid://500" }, grid = { columns = 4, rows = 4 }, cellPixels = 256, size = 6.6, fps = 24, rotate = false, once = true,
			anchor = Vector2.new(0.5, 2 / 3), loop = { from = 0, count = 8, holds = { 2, 2, 2, 1, 1, 1, 1, 1 } }, outro = { from = 8, count = 6, holds = { 2, 2, 2, 3, 3, 3 } } }
		local controller = Impostor.attach(palm, hand)
		T.ok(controller and palm:FindFirstChild("Impostor"), "billboard on the attachment")
		T.eq(palm.Impostor.Adornee, palm)
		env.tick(0.45)
		T.eq(palm.Impostor.Cell.ImageRectOffset, Vector2.new(768, 256), "charge held on its last drawing (cell 7) until the release")
		controller:finish()
		T.eq(palm.Impostor.Cell.ImageRectOffset, Vector2.new(0, 512), "residue from cell 8")
		env.tick(1)
		T.no(palm:FindFirstChild("Impostor"))
	end)
end
