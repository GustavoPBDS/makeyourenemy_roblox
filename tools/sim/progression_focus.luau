-- Phase 2 focused report (F2 and F3 of docs/design-v2/SIMULATION_PROGRESSION_2026-11-19.md).
-- Changes NO game value: alternative Mastery category multipliers (F2) and the
-- candidate relative-difficulty factors (F3) are applied to the harness copy of
-- the runtime only. Hypotheses from progression_params.luau, formulas from
-- progression_model.luau. Prints Markdown. Run:
--   .tools\lune\lune.exe run tools/sim/progression_focus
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
local Rules = env.shared("Config.GameConfig").Arena.Scaling

local ELEMENT = "Fire"
local CATEGORIES = { "Standard", "Enhanced", "Ascended", "Guardian" }
local SETS = {
	{ id = "Atual", mult = { Standard = 1, Enhanced = 1.5, Ascended = 2.5, Guardian = 3 } },
	{ id = "Proposta A", mult = { Standard = 1, Enhanced = 2, Ascended = 3.5, Guardian = 5 } },
	{ id = "Proposta B", mult = { Standard = 1, Enhanced = 2.5, Ascended = 4, Guardian = 6 } },
}
local original = table.clone(rt.Mastery.CategoryMult)

local function fmt(value: number, digits: number?): string
	return string.format(`%.{digits or 0}f`, value)
end
local out = {}
local function line(text: string)
	table.insert(out, text)
end
local function useSet(set)
	for category, value in set.mult do
		rt.Mastery.CategoryMult[category] = value
	end
end

---------------------------------------------------------------- F2
line("## F2.1 MXP/h por categoria (força relativa 1) e razão sobre Standard")
line("")
line("| Conjunto | Perfil | Standard | Enhanced | Ascended | Guardian | Enh÷Std | Asc÷Std | Gua÷Std |")
line("|---|---|---|---|---|---|---|---|---|")
for _, set in SETS do
	useSet(set)
	for _, profile in H.Profiles do
		local r = {}
		for _, category in CATEGORIES do
			r[category] = Model.rates(rt, H, category, profile, 1, ELEMENT).mxpPerHour
		end
		line(`| {set.id} | {profile.id} | {fmt(r.Standard)} | {fmt(r.Enhanced)} | {fmt(r.Ascended)} | {fmt(r.Guardian)} | {fmt(r.Enhanced / r.Standard, 2)} | {fmt(r.Ascended / r.Standard, 2)} | {fmt(r.Guardian / r.Standard, 2)} |`)
	end
end

line("")
line("## F2.2 Horas de uso frequente até Mastery 50 / 100 por mistura de estágio (perfil efficient) × meta 45 / 320")
line("")
line("| Conjunto | Early (MXP/h, h50, h100) | Mid | End |")
line("|---|---|---|---|")
for _, set in SETS do
	useSet(set)
	local row = `| {set.id} |`
	for _, stage in { "Early", "Mid", "End" } do
		local rate = Model.stageRate(rt, H, stage, H.Profiles[2], "mxpPerHour", ELEMENT)
		row ..= ` {fmt(rate)}, {fmt(Model.masteryHours(rt, 50, rate), 1)} h, {fmt(Model.masteryHours(rt, 100, rate), 1)} h |`
	end
	line(row)
end

line("")
line("## F2.3 Farm de Standard muito acima do teto × Enhanced com força 1 (perfil efficient)")
line("")
line("| Conjunto | Enhanced s=1 MXP/h | Standard poder 20 | ÷ | Standard poder 50 | ÷ |")
line("|---|---|---|---|---|---|")
for _, set in SETS do
	useSet(set)
	local enhanced = Model.rates(rt, H, "Enhanced", H.Profiles[2], 1, ELEMENT).mxpPerHour
	local s20 = Model.rates(rt, H, "Standard", H.Profiles[2], Model.strength(rt, 20), ELEMENT).mxpPerHour
	local s50 = Model.rates(rt, H, "Standard", H.Profiles[2], Model.strength(rt, 50), ELEMENT).mxpPerHour
	line(`| {set.id} | {fmt(enhanced)} | {fmt(s20)} | {fmt(s20 / enhanced, 2)} | {fmt(s50)} | {fmt(s50 / enhanced, 2)} |`)
end
useSet({ mult = original })

---------------------------------------------------------------- F3
-- F3-a: normalise by the boss health WITHOUT the cap (only above the cap it
-- differs): factor = capped health mult / uncapped health mult (own power).
local function uncapped(power: number): number
	return 1 + Rules.HealthPerPower * math.max(0, power - 1) ^ Rules.HealthExponent
end
local function factorA(power: number): number
	return rt.scale(power) / uncapped(power)
end
-- F3-b: observed speed. s_obs = reference win time of the category / real win
-- time (= s / profile.win); factor = min(1, LIMIT / s_obs).
local LIMIT = 2
local function factorB(s: number, profile: any): number
	return math.min(1, LIMIT / (s / profile.win))
end

line("")
line(`## F3.1 Farm de Standard por poder solo: XP/h e MXP/h sem fator, com F3-a (vida sem teto) e F3-b (velocidade observada, limite {LIMIT})`)
line("")
line("| Perfil | Poder | Força rel. | Fator a | Fator b | XP/h | XP/h a | XP/h b | MXP/h | MXP/h a | MXP/h b | MXP/h ÷ Enh (sem / a / b) |")
line("|---|---|---|---|---|---|---|---|---|---|---|---|")
for _, profile in H.Profiles do
	local enhanced = Model.rates(rt, H, "Enhanced", profile, 1, ELEMENT)
	for _, power in H.Powers do
		local s = Model.strength(rt, power)
		local r = Model.rates(rt, H, "Standard", profile, s, ELEMENT)
		local a, b = factorA(power), factorB(s, profile)
		line(`| {profile.id} | {power} | {fmt(s, 2)} | {fmt(a, 2)} | {fmt(b, 2)} | {fmt(r.xpPerHour)} | {fmt(r.xpPerHour * a)} | {fmt(r.xpPerHour * b)} | {fmt(r.mxpPerHour)} | {fmt(r.mxpPerHour * a)} | {fmt(r.mxpPerHour * b)} | {fmt(r.mxpPerHour / enhanced.mxpPerHour, 2)} / {fmt(r.mxpPerHour * a / enhanced.mxpPerHour, 2)} / {fmt(r.mxpPerHour * b / enhanced.mxpPerHour, 2)} |`)
	end
end

line("")
line("## F3.2 Iniciante em conteúdo avançado (força relativa < 1): fatores")
line("")
line("| Perfil | Categoria | Força rel. | Fator a | Fator b | MXP/h |")
line("|---|---|---|---|---|---|")
for _, profile in H.Profiles do
	for _, s in { 0.5, 0.75 } do
		local r = Model.rates(rt, H, "Enhanced", profile, s, ELEMENT)
		line(`| {profile.id} | Enhanced | {s} | {fmt(factorA(1), 2)} | {fmt(factorB(s, profile), 2)} | {fmt(r.mxpPerHour)} |`)
	end
end

print(table.concat(out, "\n"))
