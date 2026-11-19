-- Phase 2 progression report: player XP per hour and Mastery XP per hour by
-- category, hours to the XP anchors per player profile, Mastery hours against
-- the §22 goals, and the weak-enemy check (decision A4). Runtime modules come
-- from the test harness; hypotheses from progression_params.luau; formulas from
-- progression_model.luau. Prints Markdown. Run:
--   .tools\lune\lune.exe run tools/sim/progression
local Env = require("../../tests/harness/Env")
local Model = require("./progression_model")
local H = require("./progression_params")

local env = Env.new()
local rt = {
	LevelMath = env.server("Progression.LevelMath"),
	MasteryMath = env.server("Mastery.MasteryMath"),
	MasterySources = env.server("Mastery.MasterySources"),
	Mastery = env.shared("Config.Mastery"),
	Progression = env.shared("Config.Progression"),
	Reward = env.server("RewardConfig"),
	scale = env.server("EncounterScaling").compute,
}

local ELEMENT = "Fire"
local CATEGORIES = { "Standard", "Enhanced", "Ascended", "Guardian" }
local XP_GOALS = { [10] = 1, [20] = 3, [30] = 6, [40] = 21, [50] = 46, [60] = 86, [70] = 111, [80] = 146, [90] = 196, [100] = 266 }
local MASTERY_GOALS = { [5] = 0.5, [10] = 2, [20] = 5, [30] = 12, [40] = 25, [50] = 45, [60] = 75, [70] = 110, [80] = 160, [90] = 230, [100] = 320 }
local XP_LEVELS = { 10, 20, 30, 40, 50, 60, 70, 80, 90, 100 }
local MASTERY_LEVELS = { 5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100 }

local function fmt(value: number, digits: number?): string
	return string.format(`%.{digits or 0}f`, value)
end
local out = {}
local function line(text: string)
	table.insert(out, text)
end

line("## 1. Categoria × perfil (força relativa 1)")
line("")
line("| Perfil | Categoria | Vitória | s/tentativa | XP/h | MXP/h (Fire) | MXP/h ÷ RefRate |")
line("|---|---|---|---|---|---|---|")
for _, profile in H.Profiles do
	for _, category in CATEGORIES do
		local r = Model.rates(rt, H, category, profile, 1, ELEMENT)
		line(`| {profile.id} | {category} | {fmt(r.p * 100)}% | {fmt(r.attempt)} | {fmt(r.xpPerHour)} | {fmt(r.mxpPerHour)} | {fmt(r.mxpPerHour / rt.Mastery.Curve.RefRate, 2)} |`)
	end
end

line("")
line("## 2. Horas até cada âncora de XP (conteúdo planejado, A1) × meta")
line("")
local header, sep = "| Perfil |", "|---|"
for _, level in XP_LEVELS do
	header ..= ` {level} |`
	sep ..= "---|"
end
line(header)
line(sep)
local goal = "| meta §22 |"
for _, level in XP_LEVELS do
	goal ..= ` {XP_GOALS[level]} |`
end
line(goal)
for _, profile in H.Profiles do
	local rates = {}
	for stage in H.StageMix do
		rates[stage] = Model.stageRate(rt, H, stage, profile, "xpPerHour")
	end
	local row = `| {profile.id} |`
	for _, level in XP_LEVELS do
		row ..= ` {fmt(Model.hoursToLevel(rt, level, function(stage)
			return rates[stage]
		end), 1)} |`
	end
	line(row)
end
local standardOnly = Model.rates(rt, H, "Standard", H.Profiles[2], 1).xpPerHour
local row = "| efficient, só Standard (hoje) |"
for _, level in XP_LEVELS do
	row ..= ` {fmt(Model.hoursToLevel(rt, level, function()
		return standardOnly
	end), 1)} |`
end
line(row)

line("")
line("## 3. Horas de uso frequente até cada nível de Mastery × meta")
line("")
header, sep = "| Cenário | MXP/h |", "|---|---|"
for _, level in MASTERY_LEVELS do
	header ..= ` {level} |`
	sep ..= "---|"
end
line(header)
line(sep)
goal = "| meta §22 | 1000 |"
for _, level in MASTERY_LEVELS do
	goal ..= ` {MASTERY_GOALS[level]} |`
end
line(goal)
for _, profile in H.Profiles do
	for _, stage in { "Early", "Mid", "End" } do
		local rate = Model.stageRate(rt, H, stage, profile, "mxpPerHour", ELEMENT)
		row = `| {profile.id}, mistura {stage} | {fmt(rate)} |`
		for _, level in MASTERY_LEVELS do
			row ..= ` {fmt(Model.masteryHours(rt, level, rate), 1)} |`
		end
		line(row)
	end
end

line("")
line("## 4. Inimigos fracos: jogador forte contra Standard (perfil efficient)")
line("")
local enhanced = Model.rates(rt, H, "Enhanced", H.Profiles[2], 1, ELEMENT)
line(`Referência: Enhanced com força 1 = {fmt(enhanced.xpPerHour)} XP/h e {fmt(enhanced.mxpPerHour)} MXP/h.`)
line("")
line("| Poder solo | Mult. de vida do boss | Força relativa | Vitória | s/tentativa | XP/h | MXP/h | MXP/h ÷ Enhanced |")
line("|---|---|---|---|---|---|---|---|")
for _, power in H.Powers do
	local s = Model.strength(rt, power)
	local r = Model.rates(rt, H, "Standard", H.Profiles[2], s, ELEMENT)
	line(`| {power} | {fmt(rt.scale(power), 2)} | {fmt(s, 2)} | {fmt(r.p * 100)}% | {fmt(r.attempt)} | {fmt(r.xpPerHour)} | {fmt(r.mxpPerHour)} | {fmt(r.mxpPerHour / enhanced.mxpPerHour, 2)} |`)
end

print(table.concat(out, "\n"))
