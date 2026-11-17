-- The integrated VFX Lab (Fireball, Lightning study, Water kit together) and the timed suite that drives it
-- (tools/vfxlab/MYEVfxSuite.lua), on a fake client, headless. They prove every experimental key is reachable
-- and plays and cleans through the lab, that the Command Bar controls (Water.tune / forceTier,
-- LightningStudy.configure) reach the plays, and that the suite runs its steps unattended, reports one row per
-- step and restores what it changed. Look, real cost and Studio behaviour are manual (docs/VFX_LAB.md 13).
return function(T)
	local LAB = "tools/vfxlab/MYEVfxLab.lua"
	local SUITE = "tools/vfxlab/MYEVfxSuite.lua"
	T.preload(LAB)
	T.preload(SUITE)

	local KEYS = {
		"Fireball/v1", "Fireball/v2",
		"LightningStudy/A", "LightningStudy/B", "LightningStudy/C",
		"LightningStudy/B-on1", "LightningStudy/B-on3", "LightningStudy/C-amber", "LightningStudy/C-violet",
		"LightningStudy/B-low", "LightningStudy/C-low",
		"WaterStream/A", "WaterStream/B", "WaterStream/C",
		"WaterStream/A-head-off", "WaterStream/A-head-reduced", "WaterStream/A-head-mid",
		"WaterStream/B-head-off", "WaterStream/B-head-reduced", "WaterStream/B-head-mid",
		"WaterStream/C-head-off", "WaterStream/C-head-reduced", "WaterStream/C-head-mid",
		"WaterHeal/H1", "WaterHeal/H2",
	}

	local function start()
		local env = T.env()
		env.world.config.isStudio = true
		env.boot({ ai = false })
		env.makeLocalPlayer(1)
		env.globals._G.MYEVfxLab_Options = { headless = true }
		env.globals._G.MYEVfxLab_SuiteOptions = { timeScale = 0.05 }
		env.advance(1)
		env.runFile(LAB)
		return env, env.globals._G.MYEVfxLab
	end

	local function lines(env, from: number): string
		local out = {}
		for index = from + 1, #env.output do
			table.insert(out, env.output[index].text)
		end
		return table.concat(out, "\n")
	end

	local function beams(folder): number
		local total = 0
		for _, item in folder:GetDescendants() do
			if item.ClassName == "Beam" and item.Enabled ~= false then
				total += 1
			end
		end
		return total
	end

	T.test("the integrated lab lists, plays and cleans every Fireball, Lightning and Water key", function()
		local env, lab = start()
		local keys = lab.list()
		for _, key in KEYS do
			T.ok(table.find(keys, key), key .. " is listed")
		end
		local folder = env.find("Workspace.VfxLab.Effects")
		for _, key in KEYS do
			T.ok(lab.play(key), key .. " plays")
			env.tick(4, 1 / 30)
			env.tick(3, 1 / 30)
			T.eq(#folder:GetDescendants(), 0, key .. ": nothing left after it settles")
		end
		local warnings = env.globals._G.MYEVfxLab._state.warnings
		T.no(warnings.EFFECT_FAILED, "no play failed")
		T.no(warnings.EFFECT_LEFTOVER, "nothing left over")
		T.no(warnings.EFFECT_NOT_FINISHED)
	end)

	T.test("Command Bar controls reach the lab's plays: LightningStudy.configure, Water.tune and forceTier", function()
		local env, lab = start()
		local Lightning = env.client("Vfx.Effects.LightningStudy")
		local Water = env.client("Vfx.Water")
		local folder = env.find("Workspace.VfxLab.Effects")
		local function peak(key): number
			local most = 0
			lab.play(key)
			for _ = 1, 40 do
				env.tick(1 / 30, 1 / 30)
				most = math.max(most, beams(folder))
			end
			env.tick(4, 1 / 30)
			return most
		end
		T.eq((Lightning.configure({ quality = "High", seed = 5 })), true)
		local high = peak("LightningStudy/C")
		T.eq((Lightning.configure({ quality = "Low" })), true)
		local low = peak("LightningStudy/C")
		T.ok(high > low and low > 0, `configure reaches the lab: High {high} beams > Low {low}`)
		T.eq((Lightning.configure({ quality = "Bogus" })), false, "unknown value refused")
		Lightning.configure({ quality = "Auto", seed = 0 })
		T.eq(Water.tune("B", { width = 3 }), true)
		T.eq(Water.preset("B").width, 3)
		Water.reset()
		T.eq(Water.forceTier("Low"), true)
		T.eq(Water.forceTier(nil), true)
	end)

	T.test("suite: refuses without the lab, then runs the cleanup suite unattended, one row per step, and restores the settings", function()
		local bare = T.env()
		bare.world.config.isStudio = true
		bare.boot({ ai = false })
		bare.makeLocalPlayer(1)
		bare.runFile(SUITE)
		T.no(bare.globals._G.MYEVfxSuite, "nothing published without the lab")

		local env, lab = start()
		-- every experimental key gets a test id; WaterFoam's fails to load (Studio 2026-11-17)
		local textures = env.shared("Config.VfxAssets").Textures
		local index = 0
		for key in textures do
			if string.match(key, "^LightningStudy") or string.match(key, "^Water") or string.match(key, "^Heal") then
				index += 1
				textures[key] = "rbxassetid://" .. (9300 + index)
			end
		end
		env.world.config.failAssets = { [textures.WaterFoam] = true }
		lab.set({ distance = 33, count = 2 })
		env.runFile(SUITE)
		local suite = env.globals._G.MYEVfxSuite
		T.ok(suite, "suite API published")
		T.eq(suite.run("nope"), false)
		local from = #env.output
		T.eq(suite.run("cleanup"), true)
		T.eq(suite.run("cleanup"), false, "one suite at a time")
		local steps = #suite.suites.cleanup
		local waited = 0
		while #suite.last < steps and waited < 200 do
			env.tick(1, 1 / 20)
			waited += 1
		end
		env.tick(3, 1 / 20)
		T.eq(#suite.last, steps, "one row per step")
		for _, row in suite.last do
			T.ok(string.find(row, "leftover 0", 1, true), "nothing left: " .. row)
			T.no(string.find(row, "NEVER EMPTY", 1, true), row)
			T.no(string.find(row, "DID NOT SETTLE", 1, true), row)
			T.no(string.find(row, "no run recorded", 1, true), row)
		end
		local text = lines(env, from)
		T.ok(string.find(text, "WaterStream: 1 texture(s) FAILED to load now: WaterFoam " .. textures.WaterFoam, 1, true), "readiness names the asset that fails to load")
		T.ok(string.find(text, "WaterHeal: every texture has an id and loaded (7)", 1, true))
		T.ok(string.find(text, "LightningStudy: every texture has an id and loaded (8)", 1, true))
		local failedRows = 0
		for _, row in suite.last do
			if string.find(row, "LOAD FAILED WaterFoam", 1, true) then
				failedRows += 1
				T.ok(string.find(row, "Water B", 1, true) or string.find(row, "Mixed", 1, true), "only steps that draw the foam: " .. row)
			end
		end
		T.ok(failedRows > 0, "each row names the asset that failed in that step")
		T.ok(string.find(text, "LOAD FAILED WaterFoam", 1, true))
		T.ok(string.find(text, "VFXLAB", 1, true), "the lab report is printed at the end")
		T.eq(lab.settings.distance, 33, "stage settings restored")
		T.eq(lab.settings.count, 2, "count restored")
		local _, current = env.client("Vfx.Effects.LightningStudy").configure({})
		T.no(current.quality, "Lightning back to the device's quality")
		T.eq(#env.find("Workspace.VfxLab.Effects"):GetDescendants(), 0)
	end)

	T.test("Lightning performance options through the integrated lab: lod, sharedReserve and reset", function()
		local env, lab = start()
		local LS = env.client("Vfx.Effects.LightningStudy")
		local Pool = env.client("Vfx.Effects.LightningStudy.Pool")
		local function batch(): any
			lab.set({ count = 6 })
			lab.play("LightningStudy/C")
			env.tick(4, 1 / 30)
			return LS.lastReport
		end
		T.eq((LS.configure({ quality = "High", lod = false })), true)
		local noLod = batch()
		T.ok(noLod and string.find(noLod.detail, "2:0 1:0 0:0", 1, true), "lod = false: every drawing at detail 3: " .. tostring(noLod and noLod.detail))
		T.eq((LS.configure({ sharedReserve = false })), true)
		T.eq(Pool.shared.enabled, false)
		T.eq(batch().beamsReused, 0, "no shared reserve: nothing passed between discharges")
		T.eq((LS.configure({ lod = "no" })), false, "lod must be a boolean")
		LS.reset()
		local _, current = LS.configure({})
		T.eq(current.lod, nil, "reset: LOD back on")
		T.eq(current.quality, nil, "reset: device quality")
		T.eq(Pool.shared.enabled, true, "reset: shared reserve back on")
		T.eq(#env.find("Workspace.VfxLab.Effects"):GetDescendants(), 0)
	end)

	T.test("suite lightning: C x20 with / without LOD / without reserve and C x50, with the study's cost apart from the frame", function()
		local env, lab = start()
		env.runFile(SUITE)
		local suite = env.globals._G.MYEVfxSuite
		local steps = suite.suites.lightning
		T.eq(#steps, 4)
		local from = #env.output
		T.eq(suite.run("lightning"), true)
		local waited = 0
		while #suite.last < #steps and waited < 300 do
			env.tick(1, 1 / 20)
			waited += 1
		end
		env.tick(3, 1 / 20)
		T.eq(#suite.last, #steps, "one row per step")
		for _, row in suite.last do
			T.ok(string.find(row, "LIGHTNING_STUDY_COST", 1, true), "cost of the step: " .. row)
			T.ok(string.find(row, "Lua (study driver, measured) p95", 1, true), row)
			T.ok(string.find(row, "frame (lab, measured) p95", 1, true), row)
			T.ok(string.find(row, "NOT measured, not a GPU time", 1, true), "the remainder is not presented as GPU time")
			T.ok(string.find(row, "leftover 0", 1, true), row)
			T.ok(string.find(row, "quality Water/Lightning High", 1, true), row)
		end
		T.ok(string.find(suite.last[1], "C x20 High, all optimizations", 1, true))
		T.no(string.find(suite.last[1], "detail 3:%d+ 2:0 1:0 0:0"), "LOD on: a crowd of 20 draws some below detail 3: " .. suite.last[1])
		T.ok(string.find(suite.last[2], "Lightning lod=false", 1, true))
		T.ok(string.find(suite.last[2], "detail 3:%d+ 2:0 1:0 0:0"), "no LOD: everything at detail 3")
		T.ok(string.find(suite.last[3], "Lightning lod=false, sharedReserve=false", 1, true))
		T.ok(string.find(suite.last[3], "reused 0 + ", 1, true), "no shared reserve: nothing reused between discharges")
		T.ok(string.find(suite.last[4], "C x50 High, optimized", 1, true))
		T.ok(string.find(suite.last[4], "discharge(s)", 1, true))
		local LS = env.client("Vfx.Effects.LightningStudy")
		local _, current = LS.configure({})
		T.eq(current.lod, nil, "LOD back on after the suite")
		T.eq(env.client("Vfx.Effects.LightningStudy.Pool").shared.enabled, true, "shared reserve back on")
		T.ok(#env.output > from)
		T.ok(lab)
	end)

	T.test("suite: a tour plays a group's variants one after the other; stop() ends it", function()
		local env, lab = start()
		env.runFile(SUITE)
		local suite = env.globals._G.MYEVfxSuite
		T.eq(suite.tour("Nope"), false)
		local from = #env.output
		T.eq(suite.tour("Water", 0.5), true)
		env.tick(25, 1 / 20)
		local text = lines(env, from)
		for _, key in { "WaterStream/A", "WaterStream/B", "WaterStream/C" } do
			T.ok(string.find(text, "now: " .. key, 1, true), key .. " toured")
		end
		T.ok(string.find(text, "tour done: 3", 1, true))
		T.no(string.find(text, "now: WaterStream/B-head", 1, true), "the Water tour plays the three presets only")
		local fromHeads = #env.output
		T.eq(suite.tour("WaterHeads", 0.5), true)
		env.tick(60, 1 / 20)
		local heads = lines(env, fromHeads)
		for _, key in { "WaterStream/B-head-off", "WaterStream/B-head-reduced", "WaterStream/B-head-mid" } do
			T.ok(string.find(heads, "now: " .. key, 1, true), key .. " toured")
		end
		T.ok(string.find(heads, "tour done: 9", 1, true), "A, B and C with the three fronts")
		T.eq(suite.tour("Lightning", 0.5), true)
		env.tick(0.3, 1 / 20)
		suite.stop()
		env.tick(5, 1 / 20)
		T.eq(#env.find("Workspace.VfxLab.Effects"):GetDescendants(), 0, "stop leaves nothing")
		T.ok(lab)
	end)
end
