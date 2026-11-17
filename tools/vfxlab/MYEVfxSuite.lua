-- MYE VFX Suite: timed, unattended runs of the EXISTING VFX Lab (tools/vfxlab/MYEVfxLab.lua). It is not a
-- second lab: it only calls the lab's public API (set, play, stop, report) on a timer, waits for each run to
-- settle, and prints one line per step plus the lab's full report. Nothing here changes an effect, its art
-- or the game. Procedure: docs/VFX_LAB.md section 13.
--
-- Use (Studio, Play, Command Bar in the CLIENT view, AFTER pasting MYEVfxLab.lua):
--   paste this file, then
--   _G.MYEVfxSuite.list()                       suites and their steps
--   _G.MYEVfxSuite.readiness()                  which textures are still empty, and which ids fail to load now
--   _G.MYEVfxSuite.tour("Lightning")            plays every variant once, one after the other ("Lightning" |
--                                               "Water" | "WaterHeads" | "Heal" | "Fireball" | "All"; optional gap)
--   _G.MYEVfxSuite.run("stress")                one suite: "stress" | "mixed" | "lightning" | "heavy" | "cleanup" | "all"
--                                               ("lightning": C x20 High with / without LOD / without the shared
--                                               reserve, and C x50 High optimized)
--   _G.MYEVfxSuite.stop()                       ends the current suite or tour (lab stop, quality restored)
--   _G.MYEVfxSuite.last                         rows of the last suite (for copying)
--
-- Quality per step: Water through Vfx.Water.forceTier, Lightning through LightningStudy.configure({ quality }).
-- Fireball always draws at the device's level (Esc > Settings > Graphics): the line says so.
-- Lightning options per step (step.lightning: lod, sharedReserve) go through LightningStudy.configure; every step
-- starts from both on (the optimized default) and the suite puts them back on at the end.
-- Rows with Lightning add the LIGHTNING_STUDY_COST numbers of that step's batches, kept apart from the frame:
--   Lua     measured by the study: time of its own Heartbeat driver (other scripts not included);
--   frame   measured by the lab: the whole Heartbeat-to-Heartbeat time;
--   rest    frame p95 - Lua p95: everything not measured from Lua (render, physics, other scripts, engine).
--           An indication only, NOT a GPU or render measurement (two different percentiles).
local TAG = "[VFXSUITE]"

local lab = _G.MYEVfxLab
if not lab or not lab._state then
	warn(TAG .. " paste tools/vfxlab/MYEVfxLab.lua first (Play, Command Bar in the Client view)")
	return
end
if _G.MYEVfxSuite and _G.MYEVfxSuite.stop then
	_G.MYEVfxSuite.stop()
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local L = lab._state
local S = lab.settings
local options = _G.MYEVfxLab_SuiteOptions or {}
local TIME = if type(options.timeScale) == "number" then options.timeScale else 1 -- tests shorten the suites
local vfxFolder = Players.LocalPlayer.PlayerScripts.Client.Vfx

local function optional(parent, name)
	local child = parent:FindFirstChild(name)
	if not child then
		return nil
	end
	local ok, value = pcall(require, child)
	return if ok then value else nil
end
local Water = optional(vfxFolder, "Water")
local Lightning = vfxFolder:FindFirstChild("Effects") and optional(vfxFolder.Effects, "LightningStudy")
local ContentProvider = game:GetService("ContentProvider")
local VfxAssets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("VfxAssets"))

local function say(text)
	print(TAG .. " " .. text)
end

local FIREBALL = "Fireball/v2"
local LIGHTNING_C = "LightningStudy/C"
local WATER_B = "WaterStream/B"
local HEAL_H2 = "WaterHeal/H2"
local MIXED = { FIREBALL, LIGHTNING_C, WATER_B, HEAL_H2 }

-- Every step: label, keys (all played together each `interval`), count (copies per key), seconds, quality,
-- interrupt (seconds after the start when lab.stop() cuts everything; no repeat).
local SUITES = {
	stress = {
		{ label = "Fireball v2 x10 (reference)", keys = { FIREBALL }, count = 10, seconds = 8, interval = 1.5 },
		{ label = "Lightning C x5 High", keys = { LIGHTNING_C }, count = 5, seconds = 8, interval = 1, quality = "High" },
		{ label = "Lightning C x20 High (about 2640 Beams)", keys = { LIGHTNING_C }, count = 20, seconds = 8, interval = 1, quality = "High" },
		{ label = "Lightning C x20 Low", keys = { LIGHTNING_C }, count = 20, seconds = 8, interval = 1, quality = "Low" },
		{ label = "Water B x10 High", keys = { WATER_B }, count = 10, seconds = 8, interval = 1.5, quality = "High" },
		{ label = "Water B x20 High", keys = { WATER_B }, count = 20, seconds = 8, interval = 1.5, quality = "High" },
		{ label = "Water C x10 High", keys = { "WaterStream/C" }, count = 10, seconds = 8, interval = 1.5, quality = "High" },
		{ label = "Heal H2 x10 High", keys = { HEAL_H2 }, count = 10, seconds = 8, interval = 2, quality = "High" },
		{ label = "Heal H2 x20 High", keys = { HEAL_H2 }, count = 20, seconds = 8, interval = 2, quality = "High" },
		{ label = "Water B x20 Low", keys = { WATER_B }, count = 20, seconds = 8, interval = 1.5, quality = "Low" },
	},
	mixed = {
		{ label = "Mixed x3 each (Fireball v2 + Lightning C + Water B + Heal H2) High", keys = MIXED, count = 3, seconds = 10, interval = 1.5, quality = "High" },
		{ label = "Mixed x8 each High", keys = MIXED, count = 8, seconds = 10, interval = 1.5, quality = "High" },
		{ label = "Mixed x8 each Medium", keys = MIXED, count = 8, seconds = 10, interval = 1.5, quality = "Medium" },
		{ label = "Mixed x8 each Low", keys = MIXED, count = 8, seconds = 10, interval = 1.5, quality = "Low" },
	},
	heavy = {
		{ label = "Lightning C x50 High (about 6600 Beams; stress, not expected use)", keys = { LIGHTNING_C }, count = 50, seconds = 6, interval = 1, quality = "High" },
		{ label = "Water B x50 High", keys = { WATER_B }, count = 50, seconds = 6, interval = 1.5, quality = "High" },
		{ label = "Mixed x15 each High", keys = MIXED, count = 15, seconds = 8, interval = 1.5, quality = "High" },
	},
	-- Lightning performance pass (gameplay 5df2bad): same load as stress "C x20 High", options switched off one by one.
	lightning = {
		{ label = "Lightning C x20 High, all optimizations", keys = { LIGHTNING_C }, count = 20, seconds = 8, interval = 1, quality = "High" },
		{ label = "Lightning C x20 High, no LOD", keys = { LIGHTNING_C }, count = 20, seconds = 8, interval = 1, quality = "High", lightning = { lod = false } },
		{ label = "Lightning C x20 High, no LOD, no shared reserve", keys = { LIGHTNING_C }, count = 20, seconds = 8, interval = 1, quality = "High", lightning = { lod = false, sharedReserve = false } },
		{ label = "Lightning C x50 High, optimized", keys = { LIGHTNING_C }, count = 50, seconds = 6, interval = 1, quality = "High" },
	},
	cleanup = {
		{ label = "Fireball v2 x10, stop in flight", keys = { FIREBALL }, count = 10, interrupt = 0.5 },
		{ label = "Fireball v2 x10, stop while burning", keys = { FIREBALL }, count = 10, interrupt = 2.5 },
		{ label = "Lightning C x10, stop in the charge", keys = { LIGHTNING_C }, count = 10, interrupt = 0.2, quality = "High" },
		{ label = "Lightning C x10, stop between pulses", keys = { LIGHTNING_C }, count = 10, interrupt = 0.7, quality = "High" },
		{ label = "Water B x10, stop in the formation", keys = { WATER_B }, count = 10, interrupt = 0.25, quality = "High" },
		{ label = "Water B x10, stop in flight", keys = { WATER_B }, count = 10, interrupt = 0.7, quality = "High" },
		{ label = "Water B x10, stop on the impact and puddle", keys = { WATER_B }, count = 10, interrupt = 1.6, quality = "High" },
		{ label = "Heal H2 x10, stop mid-wrap", keys = { HEAL_H2 }, count = 10, interrupt = 1.0, quality = "High" },
		{ label = "Heal H2 x10, stop during the glint", keys = { HEAL_H2 }, count = 10, interrupt = 2.2, quality = "High" },
		{ label = "Mixed x5 each, stop all at once", keys = MIXED, count = 5, interrupt = 0.9, quality = "High" },
	},
}
local ORDER = { "stress", "mixed", "lightning", "heavy", "cleanup" }
local LIGHTNING_DEFAULTS = { lod = true, sharedReserve = true } -- the optimized study (LightningStudy.reset)
local STAGE = { targetMode = "Static", scenario = "Open", camera = "Gameplay", distance = 20, angle = 0, pitch = 0, timeScale = 1, only = false }
local SETTLE_TIMEOUT = 30 -- seconds a run may take to settle before the step is reported as stuck
local PAUSE = 2 -- seconds between steps (the frame samples of one run never include the next)

local M = { last = {} }
local thread = nil
local saved = nil
local costWatch = nil -- Heartbeat connection collecting LightningStudy.lastReport during a step

local function setQuality(tier, lightning)
	if Water and Water.forceTier then
		Water.forceTier(tier)
	end
	if Lightning and Lightning.configure then
		Lightning.configure({ quality = tier or "Auto" })
		local options = table.clone(LIGHTNING_DEFAULTS)
		for name, value in lightning or {} do
			options[name] = value
		end
		local ok, problem = Lightning.configure(options)
		if not ok then
			say("LightningStudy.configure refused " .. tostring(problem) .. " (older study: LOD / shared reserve options unavailable)")
		end
	end
end

local function stopCostWatch()
	if costWatch then
		costWatch:Disconnect()
		costWatch = nil
	end
end

-- Every LIGHTNING_STUDY_COST batch that ends while the step runs (the study replaces lastReport per batch).
local function watchCost()
	stopCostWatch()
	local reports = {}
	if not (Lightning and Lightning.configure) then
		return reports
	end
	local seen = Lightning.lastReport
	costWatch = RunService.Heartbeat:Connect(function()
		local current = Lightning.lastReport
		if current ~= nil and current ~= seen then
			seen = current
			table.insert(reports, current)
		end
	end)
	return reports
end

-- One summary of a step's batches: peaks and worst Lua as the maximum, counts as sums.
local function costOf(reports)
	if #reports == 0 then
		return nil
	end
	local sum = { plays = 0, created = 0, createdAtt = 0, reused = 0, reusedAtt = 0, deferred = 0, drawings = 0, drawSeconds = 0, writes = 0, detail = { 0, 0, 0, 0 } }
	local max = { peakActive = 0, beamsAllocated = 0, beamsEnabled = 0, attachments = 0, instances = 0, oneAllocated = 0, oneEnabled = 0, reserve = 0, drawMax = 0, luaP95 = 0, luaMax = 0 }
	for _, r in reports do
		sum.plays += r.plays or 0
		sum.created += r.beamsCreated or 0
		sum.createdAtt += r.attachmentsCreated or 0
		sum.reused += r.beamsReused or 0
		sum.reusedAtt += r.attachmentsReused or 0
		sum.deferred += r.deferred or 0
		sum.drawings += r.drawings or 0
		sum.drawSeconds += (r.drawMsAvg or 0) * (r.drawings or 0)
		sum.writes += (r.writesPerDrawing or 0) * (r.drawings or 0)
		local index = 0
		for count in string.gmatch(r.detail or "", ":(%d+)") do
			index += 1
			if sum.detail[index] then
				sum.detail[index] += tonumber(count)
			end
		end
		max.peakActive = math.max(max.peakActive, r.peakActive or 0)
		max.beamsAllocated = math.max(max.beamsAllocated, r.beamsAllocatedPeak or 0)
		max.beamsEnabled = math.max(max.beamsEnabled, r.beamsEnabledPeak or 0)
		max.attachments = math.max(max.attachments, r.attachmentsPeak or 0)
		max.instances = math.max(max.instances, r.instancesPeak or 0)
		max.oneAllocated = math.max(max.oneAllocated, r.beamsAllocatedPerDischargeMax or 0)
		max.oneEnabled = math.max(max.oneEnabled, r.beamsEnabledPerDischargeMax or 0)
		max.reserve = math.max(max.reserve, r.reservePeak or 0)
		max.drawMax = math.max(max.drawMax, r.drawMsMax or 0)
		max.luaP95 = math.max(max.luaP95, r.luaMsP95 or 0)
		max.luaMax = math.max(max.luaMax, r.luaMsMax or 0)
	end
	return { batches = #reports, sum = sum, max = max }
end

local function remember()
	saved = {}
	for name in STAGE do
		saved[name] = S[name]
	end
	saved.count, saved.interval = S.count, S.interval
end

local function restore()
	stopCostWatch()
	setQuality(nil)
	if saved then
		local back = table.clone(saved)
		back.only = saved.only or false
		lab.set(back)
		saved = nil
	end
end

local function settle(timeout)
	local started = os.clock()
	while L.run and os.clock() - started < timeout do
		task.wait(0.1)
	end
	return L.run == nil
end

local function warningCounts()
	local counts = {}
	for code, entry in L.warnings do
		counts[code] = entry.count
	end
	return counts
end

-- Per asset: how many failed loads the lab has recorded so far (ASSET_LOAD_FAILED subjects).
local function loadFailures()
	local counts = {}
	local entry = L.warnings.ASSET_LOAD_FAILED
	for contentId, item in (entry and entry.subjects) or {} do
		counts[contentId] = item.count
	end
	return counts
end

local function keyOf(contentId)
	for key, id in VfxAssets.Textures or {} do
		if id == contentId then
			return key
		end
	end
	return contentId
end

local function fmt(value, digits)
	return if type(value) == "number" then string.format("%." .. (digits or 1) .. "f", value) else "n/a"
end

local function costText(cost, run)
	if not cost then
		return ""
	end
	local s, m = cost.sum, cost.max
	local frameP95 = run and run.frame and run.frame.p95Ms
	local rest = if type(frameP95) == "number" then string.format("%.1f ms", math.max(frameP95 - m.luaP95, 0)) else "n/a"
	return string.format(" || LIGHTNING_STUDY_COST %d batch(es), %d discharge(s): Lua (study driver, measured) p95 %.2f / max %.2f ms per heartbeat, draw %.3f avg / %.3f max ms, writes %.1f/drawing"
		.. " | frame (lab, measured) p95 %s ms | rest = frame p95 - Lua p95 = %s (render, physics, other scripts, engine: NOT measured, not a GPU time)"
		.. " | beams allocated peak %d, enabled peak %d, per discharge max %d / %d, attachments peak %d, instances peak %d, simultaneous %d"
		.. " | created %d beams + %d att, reused %d + %d (reserve peak %d) | deferred %d | detail 3:%d 2:%d 1:%d 0:%d",
		cost.batches, s.plays, m.luaP95, m.luaMax, if s.drawings > 0 then s.drawSeconds / s.drawings else 0, m.drawMax, if s.drawings > 0 then s.writes / s.drawings else 0,
		fmt(frameP95), rest,
		m.beamsAllocated, m.beamsEnabled, m.oneAllocated, m.oneEnabled, m.attachments, m.instances, m.peakActive,
		s.created, s.createdAtt, s.reused, s.reusedAtt, m.reserve, s.deferred, s.detail[1], s.detail[2], s.detail[3], s.detail[4])
end

local function rowOf(step, run, newWarnings, settled)
	if not run then
		return string.format("%-58s  no run recorded (unknown key or nothing played)", step.label)
	end
	local f = run.frame or {}
	return string.format("%-58s  casts %3d | avg %s ms p95 %s p99 %s max %s | min %s fps | peak %d inst (beams %d, trails %d, emitters %d) | leftover %d | attached left %d | cleanup %s | mem %s MB%s%s",
		step.label, run.casts, fmt(f.avgMs), fmt(f.p95Ms), fmt(f.p99Ms), fmt(f.maxMs), fmt(f.minFps, 0),
		run.peak.total or 0, run.peak.beams or 0, run.peak.trails or 0, run.peak.emitters or 0,
		run.leftover and run.leftover.total or 0, run.attachedLeft or 0,
		if run.cleanupSeconds then fmt(run.cleanupSeconds * 1000, 0) .. " ms" else "NEVER EMPTY",
		if run.memoryBefore and run.memoryAfter then string.format("%+.1f", run.memoryAfter - run.memoryBefore) else "n/a",
		if #newWarnings > 0 then " | WARNINGS " .. table.concat(newWarnings, ", ") else "",
		if settled then "" else " | DID NOT SETTLE")
end

local function runStep(step)
	settle(SETTLE_TIMEOUT)
	setQuality(step.quality, step.lightning)
	lab.set({ count = step.count or 1, interval = step.interval or 1.5 })
	local reports = watchCost()
	local before = warningCounts()
	local failedBefore = loadFailures()
	local historyBefore = #L.history
	local started = os.clock()
	if step.interrupt then
		for _, key in step.keys do
			lab.play(key)
		end
		task.wait(step.interrupt) -- effect time: never scaled
		lab.stop()
	else
		local seconds = step.seconds * TIME
		while os.clock() - started < seconds do
			for _, key in step.keys do
				lab.play(key)
			end
			task.wait(step.interval)
		end
	end
	local settled = settle(SETTLE_TIMEOUT)
	task.wait(0.1) -- the batch line is written when the last discharge ends; a few more heartbeats to collect it
	stopCostWatch()
	local newWarnings = {}
	for code, count in warningCounts() do
		if count > (before[code] or 0) then
			table.insert(newWarnings, code .. " x" .. (count - (before[code] or 0)))
		end
	end
	table.sort(newWarnings)
	local failed = {}
	for contentId, count in loadFailures() do
		if count > (failedBefore[contentId] or 0) then
			table.insert(failed, keyOf(contentId))
		end
	end
	table.sort(failed)
	local run = if #L.history > historyBefore then L.history[#L.history] else nil
	local tiers = if step.quality then "Water/Lightning " .. step.quality .. ", Fireball device" else "device"
	local options = ""
	if step.lightning then
		local parts = {}
		for name, value in step.lightning do
			table.insert(parts, name .. "=" .. tostring(value))
		end
		table.sort(parts)
		options = " | Lightning " .. table.concat(parts, ", ")
	end
	local row = rowOf(step, run, newWarnings, settled) .. (if #failed > 0 then " | LOAD FAILED " .. table.concat(failed, ", ") else "") .. " | quality " .. tiers .. options .. costText(costOf(reports), run)
	table.insert(M.last, row)
	say(row)
	task.wait(PAUSE * TIME)
end

function M.readiness()
	local groups = {}
	if Lightning and Lightning.schedule then
		local settings = optional(vfxFolder.Effects.LightningStudy, "Settings")
		local empty, ids = {}, {}
		for _, key in (settings and settings.TEXTURES) or {} do
			local id = VfxAssets.Textures[key] or ""
			table.insert(if id == "" then empty else ids, if id == "" then key else id)
		end
		table.insert(groups, { "LightningStudy", empty, "Beams drawn as flat silhouettes; charge, impact, glow and sparks skipped (VFX_LOOK_NOT_READY)", ids })
	end
	if Water then
		table.insert(groups, { "WaterStream", Water.missing("Stream"), "the layers without an id are not drawn (VFX_WATER_NOT_READY per stage)", Water.published("Stream") })
		table.insert(groups, { "WaterHeal", Water.missing("Heal"), "the layers without an id are not drawn (VFX_WATER_NOT_READY per stage)", Water.published("Heal") })
	end
	local ready = true
	for _, group in groups do
		-- Does each published id really load here and now? (an id can be right and still fail for a while
		-- after the upload: Studio 2026-11-17, "No asset content representation found")
		local failed = {}
		if #group[4] > 0 then
			pcall(function()
				ContentProvider:PreloadAsync(group[4], function(contentId, status)
					if status == Enum.AssetFetchStatus.Failure then
						table.insert(failed, keyOf(contentId) .. " " .. tostring(contentId))
					end
				end)
			end)
		end
		table.sort(failed)
		if #failed > 0 then
			ready = false
			say(string.format("%s: %d texture(s) FAILED to load now: %s. Repeat Su.readiness() in a few minutes; if it persists, run tools/vfx/ReportVfxAssets.lua", group[1], #failed, table.concat(failed, ", ")))
		end
		if #group[2] == 0 then
			if #failed == 0 then
				say(group[1] .. ": every texture has an id and loaded (" .. #group[4] .. ")")
			end
		else
			ready = false
			say(string.format("%s: NOT READY for an art review - %d empty: %s. Meanwhile: %s", group[1], #group[2], table.concat(group[2], ", "), group[3]))
		end
	end
	say("Fireball/v2: the lab report states its readiness (versioned look)")
	return ready
end

function M.list()
	for _, name in ORDER do
		say(name .. ":")
		for index, step in SUITES[name] do
			say(string.format("  %d. %s", index, step.label))
		end
	end
	say("tour groups: Lightning, Water, WaterHeads, Heal, Fireball, All")
end

local function begin(work)
	if thread then
		say("a suite or tour is already running: _G.MYEVfxSuite.stop() first")
		return false
	end
	remember()
	lab.stop()
	lab.set(STAGE)
	thread = task.spawn(function()
		work()
		restore()
		thread = nil
	end)
	return true
end

function M.run(name)
	local names = if name == "all" then ORDER elseif SUITES[name] then { name } else nil
	if not names then
		say("unknown suite '" .. tostring(name) .. "': stress, mixed, lightning, heavy, cleanup or all")
		return false
	end
	return begin(function()
		M.last = {}
		M.readiness()
		local steps = 0
		for _, suite in names do
			steps += #SUITES[suite]
		end
		say(string.format("running %s: %d step(s); do not move the camera if you compare runs", table.concat(names, " + "), steps))
		for _, suite in names do
			say("== " .. suite)
			for _, step in SUITES[suite] do
				if not L.running then
					return
				end
				runStep(step)
			end
		end
		say("summary (" .. #M.last .. " step(s)):")
		for _, row in M.last do
			print("  " .. row)
		end
		lab.report()
		say("done. Rows also in _G.MYEVfxSuite.last; the full lab report is above ([VFXLAB-REPORT]).")
	end)
end

local TOURS = {
	Lightning = "^LightningStudy",
	Water = "^WaterStream/[ABC]$",
	WaterHeads = "^WaterStream/[ABC]%-head%-", -- the three fronts (off, reduced, mid) of A, B and C
	Heal = "^WaterHeal/",
	Fireball = "^Fireball/",
}

function M.tour(group, gap)
	local patterns = if group == "All" then { TOURS.Fireball, TOURS.Lightning, TOURS.Water, TOURS.Heal } elseif TOURS[group] then { TOURS[group] } else nil
	if not patterns then
		say("unknown tour '" .. tostring(group) .. "': Lightning, Water, WaterHeads, Heal, Fireball or All")
		return false
	end
	local keys = {}
	for _, pattern in patterns do
		for _, entry in require(vfxFolder).entries() do
			if string.match(entry.key, pattern) then
				table.insert(keys, entry.key)
			end
		end
	end
	return begin(function()
		lab.set({ count = 1 })
		for _, key in keys do
			if not L.running then
				return
			end
			settle(SETTLE_TIMEOUT)
			say("now: " .. key)
			lab.play(key)
			task.wait(gap or 3)
		end
		settle(SETTLE_TIMEOUT)
		say("tour done: " .. #keys .. " variant(s)")
	end)
end

function M.stop()
	if thread then
		task.cancel(thread)
		thread = nil
	end
	lab.stop()
	restore()
	say("stopped")
end

M.suites = SUITES
_G.MYEVfxSuite = M
say("ready: list(), readiness(), tour(group), run(\"stress\" | \"mixed\" | \"lightning\" | \"heavy\" | \"cleanup\" | \"all\"), stop()")
