-- Player XP curve: before / after the 50-70 smoothing (owner decision 2026-11-19).
-- "Before" = the same anchors without `slope` (flat segments); "after" = the
-- runtime curve. Hours use the stage rates of progression_model (hypotheses in
-- progression_params). Changes no game value. Prints Markdown. Run:
--   .tools\lune\lune.exe run tools/sim/curve_compare
local Env = require("../../tests/harness/Env")
local Model = require("./progression_model")
local H = require("./progression_params")

local env = Env.new()
local StepCurve = env.server("Progression.StepCurve")
local LevelMath = env.server("Progression.LevelMath")
local anchors = env.shared("Config.Progression").Xp.Anchors
local rt = {
	LevelMath = LevelMath,
	MasteryMath = env.server("Mastery.MasteryMath"),
	MasterySources = env.server("Mastery.MasterySources"),
	Mastery = env.shared("Config.Mastery"),
	Progression = env.shared("Config.Progression"),
	Reward = env.server("RewardConfig"),
	scale = env.server("EncounterScaling").compute,
}

local flatAnchors = {}
for index, anchor in anchors do
	flatAnchors[index] = { level = anchor.level, total = anchor.total }
end
local before, after = StepCurve.build(flatAnchors), StepCurve.build(anchors)

local function fmt(value: number, digits: number?): string
	return string.format(`%.{digits or 0}f`, value)
end
local out = {}
local function line(text: string)
	table.insert(out, text)
end

line("## XP por nível, 45 a 75")
line("")
line("| Nível | Antes | Depois | Δ | Δ vs nível anterior (depois) |")
line("|---|---|---|---|---|")
for level = 45, 75 do
	local b, a = StepCurve.need(before, level), StepCurve.need(after, level)
	local prev = StepCurve.need(after, level - 1)
	line(`| {level} | {b} | {a} | {a - b} | {fmt((a / prev - 1) * 100, 1)}% |`)
end

line("")
line("## XP acumulada")
line("")
line("| Nível | Antes | Depois |")
line("|---|---|---|")
for _, level in { 50, 55, 60, 65, 70 } do
	line(`| {level} | {StepCurve.cum(before, level)} | {StepCurve.cum(after, level)} |`)
end

local function hours(curve, from: number, to: number, profile: any): number
	local total = 0
	for level = from, to - 1 do
		total += StepCurve.need(curve, level) / Model.stageRate(rt, H, LevelMath.stageOf(level).id, profile, "xpPerHour")
	end
	return total
end

line("")
line("## Horas por trecho (antes → depois)")
line("")
line("| Perfil | 45–50 | 50–55 | 55–60 | 60–65 | 65–70 | 70–75 | 1–50 | 1–60 | 1–70 | 1–100 |")
line("|---|---|---|---|---|---|---|---|---|---|---|")
for _, profile in H.Profiles do
	local row = `| {profile.id} |`
	for _, span in { { 45, 50 }, { 50, 55 }, { 55, 60 }, { 60, 65 }, { 65, 70 }, { 70, 75 }, { 1, 50 }, { 1, 60 }, { 1, 70 }, { 1, 100 } } do
		row ..= ` {fmt(hours(before, span[1], span[2], profile), 1)} → {fmt(hours(after, span[1], span[2], profile), 1)} |`
	end
	line(row)
end

print(table.concat(out, "\n"))
