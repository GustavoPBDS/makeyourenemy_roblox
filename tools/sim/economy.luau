-- Phase 3 economy report: coins per hour today and under the proposal against
-- the owner's targets, daily rewards, the daily cycle (crystals), reroll spend,
-- consumable prices, advanced players on weak content and automated farm.
-- Runtime modules come from the test harness; fight hypotheses from
-- progression_params.luau; economy hypotheses from economy_params.luau.
-- Prints Markdown. Nothing here changes the game. Run:
--   .tools\lune\lune.exe run tools/sim/economy
local Env = require("../../tests/harness/Env")
local PModel = require("./progression_model")
local Model = require("./economy_model")
local PH = require("./progression_params")
local EH = require("./economy_params")

local env = Env.new()
local rt = {
	LevelMath = env.server("Progression.LevelMath"),
	MasteryMath = env.server("Mastery.MasteryMath"),
	MasterySources = env.server("Mastery.MasterySources"),
	Mastery = env.shared("Config.Mastery"),
	Progression = env.shared("Config.Progression"),
	Reward = env.server("RewardConfig"),
	BossBuilder = env.server("BossBuilder"),
	Items = env.shared("Config.Items"),
	Game = env.shared("Config.GameConfig"),
	Substats = env.shared("Config.Substats"),
	scale = env.server("EncounterScaling").compute,
}

local STAGES = { "Early", "Mid", "End" }
local CATEGORIES = { "Standard", "Enhanced", "Ascended", "Guardian" }
local RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
local profiles = {}
for _, p in PH.Profiles do
	profiles[p.id] = p
end
local efficient = profiles.efficient

local function fmt(value: number, digits: number?): string
	local text = string.format(`%.{digits or 0}f`, value)
	return text
end
local out = {}
local function line(text: string)
	table.insert(out, text)
end
local function coinsPerHour(stage: string, profile: any, proposal: boolean): number
	return Model.stageCoins(rt, PH, EH, PModel, stage, profile, proposal)
end
local function xpPerHour(stage: string, profile: any): number
	return PModel.stageRate(rt, PH, stage, profile, "xpPerHour")
end

line("## 1. Moedas por vitória (fórmula atual × proposta)")
line("")
line("| Estágio (itens do boss) | Atual (qualquer categoria) | Standard | Enhanced | Ascended | Guardian |")
line("|---|---|---|---|---|---|")
for _, stage in STAGES do
	local row = `| {stage} ({table.concat(EH.Composition[stage], ", ")}) | {Model.currentCoins(rt, EH.Composition[stage])} |`
	for _, category in CATEGORIES do
		row ..= ` {Model.coinsPerWin(rt, EH, stage, category, true)} |`
	end
	line(row)
end

line("")
line("## 2. Moedas por hora de combate (mistura de categorias do estágio, A1) × meta")
line("")
line("| Estágio | Perfil | Hoje | Proposta | Meta |")
line("|---|---|---|---|---|")
local income = {} -- proposal, [stage][profile]
for _, stage in STAGES do
	income[stage] = {}
	for _, p in PH.Profiles do
		local today, proposed = coinsPerHour(stage, p, false), coinsPerHour(stage, p, true)
		income[stage][p.id] = proposed
		local target = if stage == "End" and p.id == "optimized" then EH.Targets.EndOptimized else EH.Targets[stage]
		line(`| {stage} | {p.id} | {fmt(today)} | {fmt(proposed)} | {target[1]}–{target[2]} |`)
	end
end
line("")
line(`End otimizado com Wealth Superior + Weekly Blessing Wealth (+{fmt((EH.Potions.Wealth[3] + EH.BlessingWealth) * 100)}%, somados): {fmt(income.End.optimized * (1 + EH.Potions.Wealth[3] + EH.BlessingWealth))} moedas/h; com Wealth Básica permanente: {fmt(income.End.optimized * (1 + EH.Potions.Wealth[1]))}.`)

line("")
line("## 3. Diárias (proposta: minutos de rendimento eficiente do estágio)")
line("")
line(`Cada missão = {EH.Daily.MissionMinutes} min; bônus do dia (dias 1–6) = {EH.Daily.DayBonusMinutes} min; dia 7 = 1 Reforge Crystal.`)
line("")
line("| Estágio | Moedas/missão | XP/missão | Bônus do dia (moedas) | Bônus do dia (XP) | Dia com 3 / com 4 missões (moedas) |")
line("|---|---|---|---|---|---|")
local daily = {}
for _, stage in STAGES do
	local r = Model.dailyRewards(EH, income[stage].efficient, xpPerHour(stage, efficient))
	daily[stage] = r
	line(`| {stage} | {r.missionCoins} | {r.missionXp} | {r.bonusCoins} | {r.bonusXp} | {3 * r.missionCoins + r.bonusCoins} / {4 * r.missionCoins + r.bonusCoins} |`)
end

line("")
line("## 4. Ciclo de 7 dias (regra aprovada; Monte Carlo de dias jogados)")
line("")
line("| Chance de jogar por dia | Ciclos | Reinícios | Cristais / 30 dias | Dias por cristal |")
line("|---|---|---|---|---|")
local cycleOf = {}
for _, chance in { 1, 0.85, 0.7, 0.55, 2 / 7 } do
	local c = Model.cycle(EH, chance, EH.MonteCarloDays, EH.Seed)
	cycleOf[chance] = c
	line(`| {fmt(chance * 100)}% | {c.cycles} | {c.resets} | {fmt(c.per30, 2)} | {if c.cycles > 0 then fmt(c.daysPerCrystal, 1) else "—"} |`)
end

line("")
line("## 5. Cristais e moedas por semana; peso do reroll")
line("")
line("Renda semanal = combate (horas × dias jogados) + diárias (4 missões) + contrato (End). Cristais = ciclo + contrato (End) + drops (hipótese aberta).")
line("")
line("| Estágio | Perfil | Moedas/semana | Cristais/semana | Reroll típico | Custo atual / proposto | % da renda (proposto, todos os cristais) |")
line("|---|---|---|---|---|---|---|")
for _, stage in STAGES do
	for _, p in PH.Profiles do
		local play = EH.Play[p.id]
		local days = 7 * play.dayChance
		local fight = income[stage][p.id] * play.hours * days
		local d = daily[stage]
		local dailyCoins = days * (4 * d.missionCoins) + days * (EH.Daily.CycleLength - 1) / EH.Daily.CycleLength * d.bonusCoins
		local contract = if stage == "End" then play.contract * EH.ContractCoins else 0
		local weekly = fight + dailyCoins + contract
		local crystals = Model.cycle(EH, play.dayChance, EH.MonteCarloDays, EH.Seed).per30 * 7 / 30
		if stage == "End" then
			crystals += play.contract
			for category, share in PH.StageMix.End do
				crystals += share * Model.winsPerHour(rt, PH, PModel, category, p, 1) * play.hours * days * (EH.CrystalDrop[category] or 0)
			end
		end
		local rarities = EH.RerollRarity[stage]
		local now = rt.Substats.Reroll.Coins
		local costNow = (now[rarities[1]] + now[rarities[2]]) / 2
		local costNew = (EH.RerollProposal[rarities[1]] + EH.RerollProposal[rarities[2]]) / 2
		line(`| {stage} | {p.id} | {fmt(weekly)} | {fmt(crystals, 2)} | {rarities[1]}/{rarities[2]} | {fmt(costNow)} / {fmt(costNew)} | {fmt(100 * crystals * costNew / weekly, 1)}% |`)
	end
end

line("")
line("## 6. As doze poções (preços provisórios, sem teto de ganho)")
line("")
line("Valor de uma dose = bônus × 30 min da renda do jogador (Wealth: moedas reais; os outros: tempo de farm poupado, em moedas equivalentes). Líquido = valor − preço. A última coluna é um End eficiente usando a poção (poções inferiores usadas por jogadores avançados).")
line("")
line("| Poção | Categoria (estágio) | Bônus | Preço | Líquido casual | Líquido eficiente | Líquido otimizado | Líquido End eficiente |")
line("|---|---|---|---|---|---|---|---|")
local TIERS = { "Básica", "Avançada", "Superior" }
local half = EH.PotionMinutes / 60
for _, kind in { "Experience", "Fortune", "Wealth", "Mastery" } do
	for tier, bonus in EH.Potions[kind] do
		local stage = EH.TierStage[tier]
		local price = EH.Prices[kind][tier]
		local row = `| {kind} | {TIERS[tier]} ({stage}) | +{fmt(bonus * 100)}% | {price} |`
		for _, id in { "casual", "efficient", "optimized" } do
			row ..= ` {fmt(bonus * half * income[stage][id] - price)} |`
		end
		line(row .. ` {fmt(bonus * half * income.End.efficient - price)} |`)
	end
end

line("")
line("## 7. Uso frequente de poções: balanço diário de moedas por dia jogado")
line("")
line("Política (hipótese): casual mantém Wealth e Experience básicas; eficiente e otimizado mantêm os 4 tipos, compram as 2 avançadas diárias de cada tipo (a partir do Mid) e as superiores do viajante nas janelas que pegam (no End) (casual 0,3, eficiente 1, otimizado 2 por dia; 3 de 4 tipos ofertados). Diárias: 4 missões + bônus médio; poções grátis das diárias (3 básicas por ciclo) descontadas. Reroll: cristais/semana × custo típico ÷ dias jogados.")
line("")
line("| Estágio | Perfil | Combate sem bônus | + Wealth médio | Diárias | Gasto em poções | Gasto em reroll | Líquido | Líquido sem poções |")
line("|---|---|---|---|---|---|---|---|---|")
for _, stage in STAGES do
	for _, p in PH.Profiles do
		local play = EH.Play[p.id]
		local combat = income[stage][p.id] * play.hours
		local day = Model.potionDay(EH, p.id, play.hours, table.find(STAGES, stage) :: number)
		local wealth = combat * (day.bonus.Wealth or 0)
		local d = daily[stage]
		local dailyCoins = 4 * d.missionCoins + (EH.Daily.CycleLength - 1) / EH.Daily.CycleLength * d.bonusCoins
		local free = 3 / EH.Daily.CycleLength * EH.Prices.Wealth[1] -- 3 basics per cycle, valued at basic price
		local spend = math.max(0, day.spend - free)
		local crystals = Model.cycle(EH, play.dayChance, EH.MonteCarloDays, EH.Seed).per30 * 7 / 30
		if stage == "End" then
			crystals += play.contract
		end
		local rarities = EH.RerollRarity[stage]
		local reroll = crystals * (EH.RerollProposal[rarities[1]] + EH.RerollProposal[rarities[2]]) / 2 / (7 * play.dayChance)
		local net = combat + wealth + dailyCoins - spend - reroll
		line(`| {stage} | {p.id} | {fmt(combat)} | {fmt(wealth)} ({fmt((day.bonus.Wealth or 0) * 100, 1)}%) | {fmt(dailyCoins)} | {fmt(spend)} | {fmt(reroll)} | {fmt(net)} | {fmt(combat + dailyCoins - reroll)} |`)
	end
end

line("## 8. Jogador avançado farmando Standard (proposta; perfil eficiente)")
line("")
line(`Referência: End eficiente = {fmt(income.End.efficient)} moedas/h; Early eficiente = {fmt(income.Early.efficient)}.`)
line("")
line("| Poder solo | Força relativa | Vitórias/h | Moedas/h (itens End) | ÷ End eficiente |")
line("|---|---|---|---|---|")
for _, power in EH.Powers do
	local s = PModel.strength(rt, power)
	local wins = Model.winsPerHour(rt, PH, PModel, "Standard", efficient, s)
	local coins = wins * Model.coinsPerWin(rt, EH, "End", "Standard", true)
	line(`| {power} | {fmt(s, 2)} | {fmt(wins, 1)} | {fmt(coins)} | {fmt(coins / income.End.efficient, 2)} |`)
end

line("")
line("## 9. Farm automatizado (medido, nunca alvo de balanceamento)")
line("")
local bot = { id = "bot", p = EH.Bot.pDelta, win = EH.Bot.winTimeMult, fixed = 0.6 }
local botTable = "| Poder do bot | Moedas/h | Moedas/dia (24 h) | Equivale a horas de End eficiente |"
line(botTable)
line("|---|---|---|---|")
for _, power in { 1, 5, 20 } do
	local s = PModel.strength(rt, power)
	local perHour = Model.winsPerHour(rt, PH, PModel, EH.Bot.category, bot, s) * Model.coinsPerWin(rt, EH, "End", EH.Bot.category, true)
	line(`| {power} | {fmt(perHour)} | {fmt(perHour * EH.Bot.hours)} | {fmt(perHour * EH.Bot.hours / income.End.efficient, 1)} |`)
end

print(table.concat(out, "\n"))
