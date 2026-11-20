-- Phase 4 planning report: four-component power, 60 s rotation, scaling
-- candidates against the owner's duration targets, multiplayer weights,
-- contribution score and eligibility, F3-a, modifier economy and extreme
-- scenarios. Runtime modules come from the test harness; hypotheses from
-- phase4_params.luau and progression_params.luau (Phase 2 fight model).
-- Prints Markdown. Nothing here changes the game. Run:
--   .tools\lune\lune.exe run tools/sim/phase4
local Env = require("../../tests/harness/Env")
local M = require("./phase4_model")
local H = require("./phase4_params")
local PH = require("./progression_params")

local env = Env.new()
local Game = env.shared("Config.GameConfig")
local rt = {
	Formulas = env.server("Progression.StatFormulas"),
	Base = env.shared("Config.PlayerStats").Base,
	Abilities = env.shared("Config.Abilities"),
	Combat = Game.Combat,
	Game = Game,
	scale = env.server("EncounterScaling").compute,
	BossBuilder = env.server("BossBuilder"),
	Reward = env.server("RewardConfig"),
	Mastery = env.shared("Config.Mastery"),
	Items = env.shared("Config.Items"),
}

local out = {}
local function line(text: string?)
	table.insert(out, text or "")
end
local function f(x: number, d: number?): string
	return string.format(`%.{d or 2}f`, x)
end
local function pct(x: number, d: number?): string
	return string.format(`%.{d or 0}f%%`, x * 100)
end
local function row(cells: { any })
	local parts = {}
	for _, c in cells do
		table.insert(parts, tostring(c))
	end
	line("| " .. table.concat(parts, " | ") .. " |")
end
local function header(cells: { string })
	row(cells)
	local sep = {}
	for _ = 1, #cells do
		table.insert(sep, "---")
	end
	row(sep)
end

local profiles = {}
for _, p in PH.Profiles do
	profiles[p.id] = p
end
local SLOPE = PH.SlopeP

---------------------------------------------------------------- builds and rotations
local buildById, statsOf = {}, {}
for _, b in H.Builds do
	buildById[b.id] = b
	statsOf[b.id] = if b.stats == "Base" then rt.Base else H.Stats[b.stats]
end
local function opts(lock: string, tolerance: number?, window: number?): any
	return { window = window or H.Window, step = H.Step, lock = lock, tolerance = tolerance or 0, travelStuds = H.TravelStuds }
end
local E0, E0x, E1 = opts("none"), opts("none", rt.Combat.CooldownTolerance), opts("cast")
local rot = {} -- [model][buildId]
for name, o in { E0 = E0, E0x = E0x, E1 = E1, S0 = opts("none", 0, H.SteadyWindow), S1 = opts("cast", 0, H.SteadyWindow) } do
	rot[name] = {}
	for _, b in H.Builds do
		rot[name][b.id] = M.rotation(M.actions(rt, H, b), statsOf[b.id], o)
	end
end
local power = {}
for _, b in H.Builds do
	power[b.id] = M.power(H, statsOf[b.id], rot.E1[b.id], rt.Base, rot.E1.REF, H.Window)
end
local REF_DPS = rot.E1.REF.dps

---------------------------------------------------------------- categories
local catById, cal = {}, {}
local function itemsHealth(stage: string): number
	return assert(rt.BossBuilder.buildConfig(rt.Game.DefaultFamily, H.Composition[stage])).maxHealth
end
local function itemsDamage(stage: string): number
	return assert(rt.BossBuilder.buildConfig(rt.Game.DefaultFamily, H.Composition[stage])).damage
end
local function calibrate(alpha: number): { [string]: any }
	local result = {}
	for _, c in H.Categories do
		result[c.id] = M.calibrate(c, power[c.ref].offense, REF_DPS, itemsHealth(c.items), alpha)
	end
	return result
end
for _, c in H.Categories do
	catById[c.id] = c
end
cal = calibrate(H.Alpha)

local function coinsPerWin(cat: any): number
	local rules = rt.Reward.Coins
	local config = assert(rt.BossBuilder.buildConfig(rt.Game.DefaultFamily, H.Composition[cat.items]))
	local coins = rules.Base + config.maxHealth * rules.PerHealth
	for _, id in H.Composition[cat.items] do
		coins += rules.PerItemRarity[rt.Items[id].rarity] or 0
	end
	return math.floor(coins * rules.Scale * (rules.CategoryMult[cat.reward] or 1))
end
local function xpPerWin(cat: any): number
	return math.floor(rt.Reward.Xp.Base * (rt.Reward.Xp.CategoryMult[cat.reward] or 1))
end
local DAMAGE_RULE_XP = 0
for _, rule in rt.Mastery.Sources.Damage do
	if rule.id == "Damage" then
		DAMAGE_RULE_XP = rule.xp
	end
end
local function mxpPerFight(cat: any, won: boolean, factor: number): number
	local mult = rt.Mastery.CategoryMult[cat.reward] or 1
	local share = PH.ElementShare * (if won then 1 else PH.LossDamage)
	local mxp = DAMAGE_RULE_XP * share * mult * factor
	if won then
		mxp += (rt.Mastery.Sources.FinalBlow.Fire or 0) * PH.FinalBlowShare
	end
	return mxp
end

line("# Fase 4: simulação de poder, escala, contribuição, F3-a e modificadores")
line()
line(`Gerado por \`tools/sim/phase4.luau\` (semente {H.Seed}). **Nenhum valor do jogo foi alterado.**`)
line()
line("**Runtime** (módulos reais pelo harness): Fireball e Energy Blast (`Config/Abilities`), M1 e Dash (`GameConfig.Combat`), atributos base e fórmulas (`PlayerStats`, `StatFormulas`), escala atual (`EncounterScaling.compute`), vida/dano dos itens (`BossBuilder`, `Config/Items`), moedas/XP (`RewardConfig`), Mastery (`Config/Mastery`).")
line("**Hipótese/sintético**: skills `SYN_*` e builds (não são skills oficiais), perfis de atributos Early/Mid, uptime, pressão do boss, modelo de luta da Fase 2, todos os valores marcados PROPOSTA.")
line()

---------------------------------------------------------------- 1. rotation
line("## 1. Rotação ofensiva de 60 s")
line()
line("E0 = servidor atual (nada trava: M1 continua durante a conjuração). E0x = E0 com cliente modificado usando a tolerância de cooldown do servidor (−0,1 s em todo cooldown). E1 = trava de conjuração (PROPOSTA). DPS esperado (crítico pela expectativa).")
line()
header({ "Build", "DPS E0", "DPS E0x", "DPS E1", "E1 600 s", "M1 em E1", "DoT em E1", "Ocupado E1" })
for _, b in H.Builds do
	local r1 = rot.E1[b.id]
	local dot = 0
	for _, a in M.actions(rt, H, b) do
		if a.status then
			-- DoT part: total of the skill minus its direct hits
			local direct = 0
			local casts = 0
			for i, act in M.actions(rt, H, b) do
				if act.id == a.id then
					casts = r1.casts[i]
				end
			end
			local s = statsOf[b.id]
			direct = casts * a.damage * (1 + s.Damage) * (1 + s.CritChance * s.CritDamage)
			dot += math.max(0, (r1.bySource[a.id] or 0) - direct)
		end
	end
	row({ b.id, f(rot.E0[b.id].dps, 1), f(rot.E0x[b.id].dps, 1), f(r1.dps, 1), f(rot.S1[b.id].dps, 1),
		pct((r1.bySource.M1 or 0) / r1.damage), pct(dot / r1.damage), pct(r1.busy / H.Window) })
end
line()
line("Fontes de dano da referência (E1, 60 s):")
line()
header({ "Fonte", "Usos", "Dano", "Parte" })
do
	local actions = M.actions(rt, H, buildById.REF)
	for i, a in actions do
		local dmg = rot.E1.REF.bySource[a.id] or 0
		row({ a.id, rot.E1.REF.casts[i], f(dmg, 0), pct(dmg / rot.E1.REF.damage) })
	end
end
line()

---------------------------------------------------------------- 2. power
line("## 2. Poder em quatro componentes (E1, normalizado pela referência = 1)")
line()
line("Ofensivo = DPS de 60 s ÷ referência. Defensivo = EHP da janela (vida + autossustento e autoescudo até 1× a vida, ÷ (1−DR)) ÷ referência. Mobilidade = média de Speed e deslocamento de explosão por minuto. Suporte: ampliação média dada aos outros (ln), cura e escudo em aliados por segundo. \"Hoje\" = poder do `EncounterScaling` atual (só atributos ofensivos).")
line()
header({ "Build", "Ofensivo", "Defensivo", "Mobilidade", "Ampliação (ln/s)", "Cura aliados HP/s", "Escudo aliados/s", "Hoje" })
for _, b in H.Builds do
	local p = power[b.id]
	row({ b.id, f(p.offense), f(p.defense), f(p.mobility), f(p.amp, 3), f(p.healAlly, 1), f(p.shieldAlly, 1), f(M.statPower(rt, statsOf[b.id])) })
end
line()

---------------------------------------------------------------- 3. today
line("## 3. Hoje: duração de um Standard solo com o código atual")
line()
line("Vida = itens × `EncounterScaling.compute(poder de atributos)`, sem fator de categoria; DPS em E0 (servidor atual) × uptime Standard (hipótese 0,7).")
line()
header({ "Build", "Itens Early (s)", "Itens End (s)", "Meta Standard" })
for _, b in H.Builds do
	local sp = M.statPower(rt, statsOf[b.id])
	local dps = rot.E0[b.id].dps
	row({ b.id, f(M.fightTimeToday(rt, itemsHealth("Early"), sp, dps, 0.7), 1), f(M.fightTimeToday(rt, itemsHealth("End"), sp, dps, 0.7), 1), "45–90" })
end
line()

---------------------------------------------------------------- 4. calibration
line(`## 4. Calibração por categoria (S2, α = {H.Alpha}, w = {H.Weight})`)
line()
line("R = poder ofensivo da build de referência da categoria; [F, C] = faixa em que um jogador solo fica dentro da meta; K = fator de vida sobre os itens; Vida ref. = vida do boss para o jogador de referência solo.")
line()
header({ "Categoria", "Meta (s)", "Ref.", "R", "F", "C", "Itens (vida)", "K", "Vida ref." })
for _, c in H.Categories do
	local k = cal[c.id]
	row({ c.id, `{c.target[1]}–{c.target[2]}`, c.ref, f(k.R), f(k.F), f(k.C), k.itemsHealth, f(k.K, 1), f(k.itemsHealth * k.K, 0) })
end
line()
line("Largura da faixa (C ÷ R = R ÷ F) por expoente:")
line()
header({ "α", "Standard (meta 2×)", "Enhanced/Ascended (1,5×)", "Greater Guardian (1,43×)" })
for _, a in H.Alphas do
	local function band(tmin: number, tmax: number): string
		return f((tmax / math.sqrt(tmin * tmax)) ^ (1 / (1 - a)))
	end
	row({ a, band(45, 90), band(120, 180), band(420, 600) })
end
line()

---------------------------------------------------------------- 5. durations
line("## 5. Duração solo por build e categoria (S2, segundos de luta)")
line()
local catIds = {}
for _, c in H.Categories do
	table.insert(catIds, c.id)
end
local head = { "Build (poder)" }
for _, id in catIds do
	table.insert(head, id)
end
header(head)
for _, b in H.Builds do
	local cells = { `{b.id} ({f(power[b.id].offense)})` }
	for _, id in catIds do
		local t = M.fightTime(cal[id], { { power = power[b.id].offense } }, REF_DPS, H.Weight, "S2")
		local c = catById[id]
		local mark = if t < c.target[1] then "↓" elseif t > c.target[2] then "↑" else ""
		table.insert(cells, f(t, 0) .. mark)
	end
	row(cells)
end
line()
line("↓ abaixo da meta (domina), ↑ acima (desafio maior ou despreparado).")
line()

---------------------------------------------------------------- 6. multiplayer
line("## 6. Multiplayer: grupo de jogadores iguais (Ascended, poder = referência)")
line()
line("Tempo do grupo ÷ tempo solo. S2 = expoente por jogador (PROPOSTA); S1 = expoente sobre o total do grupo. Peso w para cada participante além do mais forte.")
line()
local head6 = { "N" }
for _, w in H.Weights do
	table.insert(head6, `S2 w={w}`)
end
for _, w in H.Weights do
	table.insert(head6, `S1 w={w}`)
end
header(head6)
local asc = cal.Ascended
local solo = M.fightTime(asc, { { power = asc.R } }, REF_DPS, 1, "S2")
for _, n in H.GroupSizes do
	local cells = { n }
	for _, mode in { "S2", "S1" } do
		for _, w in H.Weights do
			local players = {}
			for _ = 1, n do
				table.insert(players, { power = asc.R })
			end
			table.insert(cells, f(M.fightTime(asc, players, REF_DPS, w, mode) / solo))
		end
	end
	row(cells)
end
line()

line("### 6.1 Disparidade de poder (S2, w = 0,65)")
line()
line("Piso F só no maior termo (PROPOSTA: extras contam pela capacidade real) × piso para todos (comparação).")
line()
header({ "Cenário", "Categoria", "Tempo (s), piso no 1º", "Tempo (s), piso em todos", "Solo do mais forte (s)", "Solo do mais fraco (s)" })
local function scenario(label: string, catId: string, powers: { number })
	local k = cal[catId]
	local players = {}
	local strongest, weakest = 0, math.huge
	for _, p in powers do
		table.insert(players, { power = p })
		strongest = math.max(strongest, p)
		weakest = math.min(weakest, p)
	end
	row({ label, catId, f(M.fightTime(k, players, REF_DPS, H.Weight, "S2"), 0), f(M.fightTime(k, players, REF_DPS, H.Weight, "S2", nil, true), 0),
		f(M.fightTime(k, { { power = strongest } }, REF_DPS, H.Weight, "S2"), 0),
		f(M.fightTime(k, { { power = weakest } }, REF_DPS, H.Weight, "S2"), 0) })
end
local pE, pM, pEarly, pMax = power.EndReady.offense, power.MidReady.offense, power.EarlyReady.offense, power.EndMax.offense
scenario("End + 1 iniciante", "Standard", { pE, 1 })
scenario("End + 3 iniciantes", "Standard", { pE, 1, 1, 1 })
scenario("End + 10 iniciantes", "Standard", { pE, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 })
scenario("Iniciante + End (Ascended)", "Ascended", { 1, pE })
scenario("4 End + 1 Mid (Ascended)", "Ascended", { pE, pE, pE, pE, pM })
scenario("Mid + End (Enhanced)", "Enhanced", { pM, pE })
scenario("2 End máximo (Ascended)", "Ascended", { pMax, pMax })
line()

line("### 6.2 Sinergia: suporte contado pelo impacto (S2, Ascended)")
line()
header({ "Grupo", "Poderes equivalentes", "Tempo (s)", "÷ 4 DPS" })
do
	local base4 = {}
	for _ = 1, 4 do
		table.insert(base4, { power = pE })
	end
	local t4 = M.fightTime(asc, base4, REF_DPS, H.Weight, "S2")
	local function group(label: string, players: { any })
		local eq = M.groupTerms(players)
		local parts = {}
		for _, v in eq do
			table.insert(parts, f(v))
		end
		local t = M.fightTime(asc, players, REF_DPS, H.Weight, "S2")
		row({ label, table.concat(parts, ", "), f(t, 0), f(t / t4) })
	end
	group("4 DPS", base4)
	group("3 DPS + Buffer", { { power = pE }, { power = pE }, { power = pE }, { power = power.Buffer.offense, amp = power.Buffer.amp } })
	group("3 DPS + Healer", { { power = pE }, { power = pE }, { power = pE }, { power = power.Healer.offense } })
	group("3 DPS + Tank", { { power = pE }, { power = pE }, { power = pE }, { power = power.Tank.offense } })
	group("2 DPS + Buffer + Healer", { { power = pE }, { power = pE }, { power = power.Buffer.offense, amp = power.Buffer.amp }, { power = power.Healer.offense } })
	group("Buffer solo", { { power = power.Buffer.offense, amp = power.Buffer.amp } })
	group("Healer solo", { { power = power.Healer.offense } })
end
line()

---------------------------------------------------------------- 7. survival
line("## 7. Dano do boss, sobrevivência e builds dependentes de cura")
line()
line(`Exposição X = dano recebido na luta ÷ vida disponível (vida + regeneração/autocura/autoescudo ao longo da luta) com DR. X < 1 sobrevive em média. Pressão = {H.Pressure} × dano do boss/s em alcance corpo a corpo (hipótese), esquiva do perfil eficiente ({pct(H.Dodge.efficient)}). Kd calibrado para o jogador de referência ter X = {H.ReferenceExposure}. Fator por alvo = (defesa ÷ ref.)^{H.Beta}, faixa ×{H.DefenseBand}.`)
line()
local function exposure(catId: string, buildId: string, dodge: number, healIn: number?, targets: number?, defenseMode: string?): number
	local k, c = cal[catId], catById[catId]
	local s = statsOf[buildId]
	local refId = c.ref
	local refStats, refPow = statsOf[refId], power[refId]
	local function available(stats: any, pw: any, t: number, heal: number): number
		local sustain = stats.HealthRegen * stats.MaxHealth + pw.healSelf + heal
		return stats.MaxHealth + sustain * t
	end
	local tRef = k.tMid
	local inRef = refStats.MaxHealth -- placeholder replaced by calibration below
	local dmgItems = itemsDamage(c.items)
	-- Kd so that the reference player (efficient dodge, solo) has X = ReferenceExposure.
	local refAvail = available(refStats, refPow, tRef, 0)
	local kd = H.ReferenceExposure * refAvail / ((1 - refStats.DamageReduction) * tRef * H.Pressure * dmgItems * (1 - H.Dodge.efficient))
	inRef = kd
	local t = M.fightTime(k, { { power = power[buildId].offense } }, REF_DPS, H.Weight, "S2")
	local pw = power[buildId]
	local factor = 1
	if defenseMode ~= "none" then
		local rd = refPow.defense
		factor = (M.clamp(pw.defense, rd / H.DefenseBand, rd * H.DefenseBand) / rd) ^ H.Beta
	end
	local incoming = H.Pressure * dmgItems * inRef * factor * (1 - dodge) * (1 - s.DamageReduction) / (targets or 1)
	return incoming * t / available(s, pw, t, healIn or 0)
end
header({ "Categoria", "Dano dos itens", "Kd (× dano dos itens)", "Dano/s no jogador de referência (sem esquiva)", "Hoje (dano dos itens, solo)" })
for _, c in H.Categories do
	local k = cal[c.id]
	local refStats, refPow = statsOf[c.ref], power[c.ref]
	local avail = refStats.MaxHealth + (refStats.HealthRegen * refStats.MaxHealth + refPow.healSelf) * k.tMid
	local dmg = itemsDamage(c.items)
	local kd = H.ReferenceExposure * avail / ((1 - refStats.DamageReduction) * k.tMid * H.Pressure * dmg * (1 - H.Dodge.efficient))
	row({ c.id, dmg, f(kd), f(H.Pressure * dmg * kd, 1), f(H.Pressure * dmg, 1) })
end
line()
header({ "Build", "Standard", "Enhanced", "Ascended", "Ascended casual", "Ascended sem fator de defesa" })
for _, b in H.Builds do
	row({ b.id, f(exposure("Standard", b.id, H.Dodge.efficient)), f(exposure("Enhanced", b.id, H.Dodge.efficient)),
		f(exposure("Ascended", b.id, H.Dodge.efficient)), f(exposure("Ascended", b.id, H.Dodge.casual)),
		f(exposure("Ascended", b.id, H.Dodge.efficient, nil, nil, "none")) })
end
line()
line(`Glass (Ascended, eficiente) recebendo a cura de um Healer (HP/s = {f(power.Healer.healAlly, 1)}): X = {f(exposure("Ascended", "Glass", H.Dodge.efficient, power.Healer.healAlly))} (sem cura {f(exposure("Ascended", "Glass", H.Dodge.efficient))}).`)
line()

---------------------------------------------------------------- 8. contribution
line("## 8. Contribuição e elegibilidade")
line()
local C = H.Contribution
line(`Regras: V1 = atual (dano ≥ {pct(C.ThetaMax)}). E1 = pontuação combinada ≥ {pct(C.ThetaMax)}. E2 = combinada ≥ θ(N) = min({pct(C.ThetaMax)}, {C.Lambda}/N). E3 (PROPOSTA) = E2 ou (pontuação no tamanho do próprio boss ≥ {C.Nu} e combinada ≥ {pct(C.ThetaMin, 1)}). Pontuação = parte do dano + suporte normalizado (crédito real × min(1, poder médio ÷ poder do beneficiado)) + {C.Mu} × mitigação (cura efetiva e absorção em outros ÷ max(necessidade, {C.NeedFloor} × vida somada)).`)
line()
header({ "Cenário", "Jogador", "Dano", "Suporte real", "Suporte norm.", "Mitigação", "Pontuação", "No próprio boss", "θ(N)", "V1", "E1", "E2", "E3" })
local function yes(v: boolean): string
	return if v then "sim" else "não"
end
local function contrib(label: string, catId: string, participants: { any }, need: number, show: { string }?, minMult: number?)
	local result = M.contribution(H, cal[catId], participants, need, H.Weight, minMult)
	for _, r in result do
		if not show or table.find(show, r.id) then
			row({ label, r.id, pct(r.share, 1), pct(r.supportReal, 1), pct(r.supportNorm, 1), pct(r.mitigation, 1), pct(r.score, 1),
				f(r.soloScore), pct(r.theta, 1), yes(r.V1), yes(r.E1), yes(r.E2), yes(r.E3) })
		end
	end
end
local hpE = H.Stats.EndReady.MaxHealth
local function dps(id: string, p: number?): any
	return { id = id, power = p or pE, maxHealth = hpE }
end
contrib("Healer + 3 DPS (necessidade 1,5× vida)", "Ascended", { dps("DPS1"), dps("DPS2"), dps("DPS3"), { id = "Healer", power = power.Healer.offense, heal = 0.35 * 1.5 * 4 * hpE, maxHealth = hpE } }, 1.5 * 4 * hpE, { "DPS1", "Healer" })
contrib("Healer + 3 DPS (luta fácil, necessidade 0,1×)", "Ascended", { dps("DPS1"), dps("DPS2"), dps("DPS3"), { id = "Healer", power = power.Healer.offense, heal = 0.1 * 4 * hpE * 0.8, maxHealth = hpE } }, 0.1 * 4 * hpE, { "Healer" })
contrib("Curador puro (quase sem dano) + 3 DPS", "Ascended", { dps("DPS1"), dps("DPS2"), dps("DPS3"), { id = "Curador puro", power = power.Turtle.offense, perf = 0.2, heal = 0.3 * 1.5 * 4 * hpE, maxHealth = hpE } }, 1.5 * 4 * hpE, { "Curador puro" })
contrib("Curador puro só com sobrecura", "Ascended", { dps("DPS1"), dps("DPS2"), dps("DPS3"), { id = "Curador puro", power = power.Turtle.offense, perf = 0.2, heal = 0.02 * 1.5 * 4 * hpE, overheal = 3000, maxHealth = hpE } }, 1.5 * 4 * hpE, { "Curador puro" })
contrib("Tank + 3 DPS (absorve 15%)", "Ascended", { dps("DPS1"), dps("DPS2"), dps("DPS3"), { id = "Tank", power = power.Tank.offense, absorb = 0.15 * 1.5 * 4 * hpE, maxHealth = hpE } }, 1.5 * 4 * hpE, { "Tank" })
contrib("Buffer real + 3 DPS", "Ascended", { dps("DPS1"), dps("DPS2"), dps("DPS3"), { id = "Buffer", power = power.Buffer.offense, amp = power.Buffer.amp, mult = 1.2, maxHealth = hpE } }, 1.5 * 4 * hpE, { "DPS1", "Buffer" })
contrib("Buff mínimo (+5%) num gigante", "Standard", { { id = "Gigante", power = pMax, maxHealth = 551 }, { id = "Buffer fraco", power = 1, amp = math.log(1.05), mult = 1.05, maxHealth = 100, perf = 0.05 } }, 0, nil)
do
	local giants = {}
	for i = 1, 7 do
		table.insert(giants, { id = `Gigante{i}`, power = pMax, maxHealth = 551 })
	end
	table.insert(giants, { id = "Aura +5%", power = 1, amp = math.log(1.05), mult = 1.05, maxHealth = 100, perf = 0.05 })
	contrib("Aura +5% em 7 gigantes", "Ascended", giants, 1.5 * 8 * 500, { "Gigante1", "Aura +5%" })
	contrib("Aura +5% em 7 gigantes, piso +10%", "Ascended", giants, 1.5 * 8 * 500, { "Aura +5%" }, H.Contribution.SupportMinMult)
end
contrib("Parasita em grupo forte (ataca 10%)", "Ascended", { dps("E1"), dps("E2"), dps("E3"), dps("E4"), dps("E5"), dps("E6"), dps("E7"), { id = "Parasita", power = 1, alive = 0.1, maxHealth = 100 } }, 1.5 * 8 * hpE, { "E1", "Parasita" })
contrib("AFK forte", "Ascended", { dps("A"), dps("B"), { id = "AFK", power = pMax, perf = 0, facts = 0, maxHealth = 551 } }, 1.5 * 3 * hpE, { "AFK" })
contrib("Ciclo de cura (aliado se expõe: necessidade 3×)", "Ascended", { dps("DPS1"), dps("Exposto"), { id = "Healer", power = power.Healer.offense, heal = 0.5 * 3 * 3 * hpE, maxHealth = hpE } }, 3 * 3 * hpE, { "Healer" })
contrib("Sobrecura (cura em vida cheia)", "Ascended", { dps("DPS1"), dps("DPS2"), { id = "Healer", power = power.Healer.offense, heal = 0.02 * 1.5 * 3 * hpE, overheal = 3000, maxHealth = hpE } }, 1.5 * 3 * hpE, { "Healer" })
do
	local big = {}
	for i = 1, 5 do
		table.insert(big, dps(`End{i}`))
	end
	for i = 1, 10 do
		table.insert(big, { id = `Mid{i}`, power = pM, maxHealth = 160 })
	end
	for i = 1, 5 do
		table.insert(big, { id = `Novo{i}`, power = 1, maxHealth = 100 })
	end
	contrib("20 misturados (5 End, 10 Mid, 5 novatos)", "Ascended", big, 1.5 * 20 * 200, { "End1", "Mid1", "Novo1" })
	local carried = { dps("End") }
	for i = 1, 10 do
		table.insert(carried, { id = `Novo{i}`, power = 1, maxHealth = 100 })
	end
	contrib("End + 10 novatos (Standard)", "Standard", carried, 1.5 * 11 * 100, { "End", "Novo1" })
	local heavy = {}
	for i = 1, 5 do
		table.insert(heavy, { id = `Max{i}`, power = pMax, maxHealth = 551 })
	end
	for i = 1, 15 do
		table.insert(heavy, { id = `Novo{i}`, power = 1, maxHealth = 100 })
	end
	contrib("5 End máximo + 15 novatos (Ascended)", "Ascended", heavy, 1.5 * 20 * 200, { "Max1", "Novo1" })
end
line()

line("### 8.1 Grupos de jogadores iguais com variação de desempenho (Monte Carlo)")
line()
line(`Desempenho individual lognormal (σ = {C.Noise}), {C.Trials} lutas por tamanho. Parte dos jogadores elegíveis.`)
line()
header({ "N", "V1 (5%)", "E2 λ=0,25", "E2 λ=0,35", "E3 (λ=0,3)" })
do
	local next = M.rng(H.Seed)
	for _, n in H.GroupSizes do
		local counts = { V1 = 0, L25 = 0, L35 = 0, E3 = 0 }
		for _ = 1, C.Trials do
			local players = {}
			for i = 1, n do
				table.insert(players, { id = `P{i}`, power = pE, perf = math.exp(C.Noise * M.normal(next)), maxHealth = hpE })
			end
			local res = M.contribution(H, asc, players, 1.5 * n * hpE, H.Weight)
			for _, r in res do
				if r.V1 then
					counts.V1 += 1
				end
				if r.score >= math.min(C.ThetaMax, 0.25 / n) then
					counts.L25 += 1
				end
				if r.score >= math.min(C.ThetaMax, 0.35 / n) then
					counts.L35 += 1
				end
				if r.E3 then
					counts.E3 += 1
				end
			end
		end
		local total = n * C.Trials
		row({ n, pct(counts.V1 / total, 1), pct(counts.L25 / total, 1), pct(counts.L35 / total, 1), pct(counts.E3 / total, 1) })
	end
end
line()

---------------------------------------------------------------- 9. F3-a
line("## 9. F3-a: XP e Mastery XP de quem farma conteúdo muito abaixo do próprio poder")
line()
line(`Fator = min(1, (τ × C ÷ P)^α), P = poder teórico sem o teto (S2), τ = {H.Tau} (PROPOSTA). Só XP e MXP; moedas, drops, pity e elegibilidade não mudam. Modelo de luta da Fase 2 (p, derrota, tempo fixo, perfis), duração da luta pelo S2.`)
line()
local function farm(catId: string, profile: any, p: number, tau: number?): any
	local c, k = catById[catId], cal[catId]
	local r = M.rates(H, k, H.Fight[catId], profile, p, REF_DPS, SLOPE)
	local factor = if tau then M.f3a(k, p, tau) else 1
	local xp = 3600 * r.p * xpPerWin(c) * factor / r.attempt
	local mxp = 3600 * (r.p * mxpPerFight(c, true, factor) + (1 - r.p) * mxpPerFight(c, false, factor)) / r.attempt
	local coins = 3600 * r.p * coinsPerWin(c) / r.attempt
	return { xp = xp, mxp = mxp, coins = coins, factor = factor, r = r }
end
header({ "Perfil", "Poder", "Standard: fator", "XP/h sem → com", "MXP/h sem → com", "÷ Ascended (XP) sem → com", "÷ Ascended (MXP) sem → com" })
for _, pid in { "efficient", "optimized" } do
	local prof = profiles[pid]
	for _, p in H.PowerSweep do
		local std0, std1 = farm("Standard", prof, p), farm("Standard", prof, p, H.Tau)
		local asc0 = farm("Ascended", prof, math.max(p, cal.Ascended.F))
		local asc1 = farm("Ascended", prof, math.max(p, cal.Ascended.F), H.Tau)
		row({ pid, f(p, 1), f(std1.factor), `{f(std0.xp, 0)} → {f(std1.xp, 0)}`, `{f(std0.mxp, 0)} → {f(std1.mxp, 0)}`,
			`{f(std0.xp / asc0.xp)} → {f(std1.xp / asc1.xp)}`, `{f(std0.mxp / asc0.mxp)} → {f(std1.mxp / asc1.mxp)}` })
	end
end
line()
line("Sensibilidade a τ (eficiente, Standard, fator de XP/MXP):")
line()
local headTau = { "Poder" }
for _, t in H.Taus do
	table.insert(headTau, `τ = {t}`)
end
header(headTau)
for _, p in H.PowerSweep do
	local cells = { f(p, 1) }
	for _, t in H.Taus do
		table.insert(cells, f(M.f3a(cal.Standard, p, t)))
	end
	row(cells)
end
line()
line("Iniciante em conteúdo acima (fator): ")
for _, catId in { "Enhanced", "Ascended" } do
	line(`- {catId}: poder {f(pEarly)} → fator {f(M.f3a(cal[catId], pEarly, H.Tau))}; poder {f(pM)} → {f(M.f3a(cal[catId], pM, H.Tau))}.`)
end
line()

line("Conteúdo da própria fase contra Standard, End preparado (eficiente):")
line()
for _, tau in H.Taus do
	local s, a = farm("Standard", profiles.efficient, pE, tau), farm("Ascended", profiles.efficient, pE, tau)
	line(`- τ = {tau}: Standard ÷ Ascended em XP/h {f(s.xp / a.xp)}, em MXP/h {f(s.mxp / a.mxp)}.`)
end
do
	local s, a = farm("Standard", profiles.efficient, pE, H.Tau), farm("Ascended", profiles.efficient, pE, H.Tau)
	local current = rt.Mastery.CategoryMult.Ascended
	line(`- Para a MXP/h do Ascended empatar com a do Standard (τ = {H.Tau}), o multiplicador de Mastery do Ascended iria de {current} para cerca de {f(current * s.mxp / a.mxp, 1)}.`)
end
line()

---------------------------------------------------------------- 10. coins
line("## 10. Moedas com a nova escala (fórmula de moedas inalterada)")
line()
local endEff = 0
for catId, share in H.EndDay.mix do
	endEff += share * farm(catId, profiles.efficient, pE).coins
end
line(`Referência: End eficiente na mistura End ({f(endEff, 0)} moedas/h com a duração do S2; a Fase 3 estimou 4705 com as durações da Fase 2).`)
line()
header({ "Poder", "Standard moedas/h (eficiente)", "÷ End eficiente", "Vitórias/h", "Bot 24 h (otimizado, ×1,2 tempo, p −0,15)" })
for _, p in H.PowerSweep do
	local s = farm("Standard", profiles.efficient, p)
	local botProfile = { id = "bot", p = profiles.optimized.p - 0.15, win = profiles.optimized.win * 1.2, fixed = profiles.optimized.fixed }
	local bot = farm("Standard", botProfile, p)
	row({ f(p, 1), f(s.coins, 0), f(s.coins / endEff), f(s.r.winsPerHour, 1), f(bot.coins * 24, 0) })
end
line()

---------------------------------------------------------------- 11. modifiers
line("## 11. Economia de modificadores")
line()
line(`Cada nível é um pacote de dificuldade de UM modificador (PROPOSTA). O bônus não é escolhido: sai da conta para o jogador eficiente na referência da categoria ganhar a margem de progressão por hora (XP, MXP, drops) depois do tempo e do risco extras. O preço por uso deixa as moedas/h do criador em {pct(1 + H.CoinMargin)} do normal (sumidouro). Variante A: o bônus vale também para moedas. Variante C: só XP, MXP e drops. Bônus de vários modificadores somam; no máximo {H.MaxSpecial} Special por boss.`)
line()
local MOD_CATS = { "Standard", "Enhanced", "Ascended" }
local TIERS = { "Common", "Advanced", "Special" }
local calib = { A = {}, C = {} }
for _, variant in { "A", "C" } do
	for _, catId in MOD_CATS do
		local base = M.rates(H, cal[catId], H.Fight[catId], profiles.efficient, cal[catId].R, REF_DPS, SLOPE)
		calib[variant][catId] = {}
		for _, tier in TIERS do
			calib[variant][catId][tier] = M.calibrateModifier(H, base, H.Fight[catId], profiles.efficient, tier, SLOPE, variant)
		end
	end
end
header({ "Categoria", "Nível", "Usos", "Vida / dano / uptime", "Margem", "Tentativa", "p eficiente", "Bônus derivado", "Preço/uso A", "Pacote A", "Preço/uso C", "Pacote C" })
for _, catId in MOD_CATS do
	local cpw = coinsPerWin(catById[catId])
	for _, tier in TIERS do
		local m = H.Modifiers[tier]
		local a, c = calib.A[catId][tier], calib.C[catId][tier]
		row({ catId, tier, m.uses, `{f(m.health)} / {f(m.damage)} / {f(m.uptime)}`, pct(m.margin), `×{f(a.ratio)}`, f(a.p), pct(a.bonus),
			f(a.price * cpw, 1), f(a.price * cpw * m.uses, 0), f(c.price * cpw, 1) .. (if c.rawPrice < H.MinPrice then "*" else ""), f(c.price * cpw * m.uses, 0) })
	end
end
line()
line("\\* preço mínimo: na variante C o tempo e o risco extras já deixam as moedas do criador abaixo da meta.")
line()
local function modRow(catId: string, pid: string, tiers: { string }, payers: number, potion: number, stack: string, variant: string, slope: number?): any
	local c = catById[catId]
	local prof = profiles[pid]
	local fight = H.Fight[catId]
	local base = M.rates(H, cal[catId], fight, prof, cal[catId].R, REF_DPS, slope or SLOPE)
	local mod = M.modified(H, base, fight, prof, tiers, slope or SLOPE, calib[variant][catId])
	local cpw, xpw = coinsPerWin(c), xpPerWin(c)
	local function mult(bonus: number): number
		return if stack == "add" then 1 + potion + bonus else (1 + potion) * (1 + bonus)
	end
	local coinBonus = if variant == "A" then mod.bonus else 0
	local coins0 = 3600 * base.p * cpw * (1 + potion) / base.attempt
	local coins1 = 3600 * (mod.p * cpw * mult(coinBonus) - mod.price * cpw / payers) / mod.attempt
	local xp0 = 3600 * base.p * xpw * (1 + potion) / base.attempt
	local xp1 = 3600 * mod.p * xpw * mult(mod.bonus) / mod.attempt
	return { coins = coins1 / coins0, xp = xp1 / xp0, p0 = base.p, p1 = mod.p, t = mod.tWin / base.tWin, coins0 = coins0, coins1 = coins1, xp0 = xp0, xp1 = xp1 }
end
line("Resultado por hora (× sem modificador). Criador = paga todos os usos; grupo 4 = quatro jogadores revezando quem cria (cada um paga 1/4); participante = nunca paga. Progressão = XP, MXP e drops (mesmo fator).")
line()
header({ "Categoria", "Modificadores", "Perfil", "p sem → com", "Duração da luta", "A criador", "A grupo 4", "A participante", "C criador", "C grupo 4", "C participante", "Progressão" })
local packs = {
	Standard = { { "Common" }, { "Special" } },
	Enhanced = { { "Advanced", "Advanced" }, { "Special", "Advanced" } },
	Ascended = { { "Common", "Common", "Common" }, { "Advanced", "Advanced", "Advanced" }, { "Special", "Advanced", "Advanced" }, { "Special", "Special", "Special" } },
}
for _, catId in MOD_CATS do
	for _, tiers in packs[catId] do
		local specials = 0
		for _, t in tiers do
			if t == "Special" then
				specials += 1
			end
		end
		local label = table.concat(tiers, "+") .. (if specials > H.MaxSpecial then " (recusado)" else "")
		for _, pid in { "casual", "efficient", "optimized" } do
			local a1, a4, ap = modRow(catId, pid, tiers, 1, 0, "add", "A"), modRow(catId, pid, tiers, 4, 0, "add", "A"), modRow(catId, pid, tiers, math.huge, 0, "add", "A")
			local c1, c4, cp = modRow(catId, pid, tiers, 1, 0, "add", "C"), modRow(catId, pid, tiers, 4, 0, "add", "C"), modRow(catId, pid, tiers, math.huge, 0, "add", "C")
			row({ catId, label, pid, `{f(a1.p0)} → {f(a1.p1)}`, `×{f(a1.t)}`, `×{f(a1.coins)}`, `×{f(a4.coins)}`, `×{f(ap.coins)}`,
				`×{f(c1.coins)}`, `×{f(c4.coins)}`, `×{f(cp.coins)}`, `×{f(a1.xp)}` })
		end
	end
end
line()
line("Sensibilidade do risco (SlopeP 0,3 em vez de 0,15), Ascended solo, variante A:")
line()
header({ "Modificadores", "Perfil", "Moedas/h 0,15", "Moedas/h 0,3", "Progressão 0,15", "Progressão 0,3" })
for _, tiers in { { "Advanced", "Advanced", "Advanced" }, { "Special", "Advanced", "Advanced" } } do
	for _, pid in { "casual", "efficient", "optimized" } do
		local a, b = modRow("Ascended", pid, tiers, 1, 0, "add", "A"), modRow("Ascended", pid, tiers, 1, 0, "add", "A", 0.3)
		row({ table.concat(tiers, "+"), pid, `×{f(a.coins)}`, `×{f(b.coins)}`, `×{f(a.xp)}`, `×{f(b.xp)}` })
	end
end
line()
line(`Empilhamento com poções (bônus médio {pct(H.EndDay.potionBonus)} do End otimizado, Fase 3), Ascended otimizado solo com Special+Advanced+Advanced, variante A:`)
line()
header({ "Empilhamento", "Moedas/h", "Progressão/h", "Multiplicador final de XP" })
for _, stack in { "add", "mul" } do
	local r = modRow("Ascended", "optimized", { "Special", "Advanced", "Advanced" }, 1, H.EndDay.potionBonus, stack, "A")
	local bonus = calib.A.Ascended.Special.bonus + 2 * calib.A.Ascended.Advanced.bonus
	local final = if stack == "add" then 1 + H.EndDay.potionBonus + bonus else (1 + H.EndDay.potionBonus) * (1 + bonus)
	row({ if stack == "add" then "aditivo (mais uma fonte do GainModifiers)" else "multiplicativo (como o xpMultiplier reservado)", `×{f(r.coins)}`, `×{f(r.xp)}`, `×{f(final)}` })
end
line()
for _, variant in { "A", "C" } do
	local day0, day1, day4, xp0, xp1 = 0, 0, 0, 0, 0
	local plan = { Enhanced = { "Special", "Advanced" }, Ascended = { "Special", "Advanced", "Advanced" } }
	for catId, share in H.EndDay.mix do
		local hours = H.EndDay.hours * share
		if plan[catId] then
			local r = modRow(catId, "optimized", plan[catId], 1, H.EndDay.potionBonus, "add", variant)
			local r4 = modRow(catId, "optimized", plan[catId], 4, H.EndDay.potionBonus, "add", variant)
			day0 += r.coins0 * hours
			day1 += r.coins1 * hours
			day4 += r4.coins1 * hours
			xp0 += r.xp0 * hours
			xp1 += r.xp1 * hours
		else
			local g = farm(catId, profiles.optimized, pE)
			day0 += g.coins * (1 + H.EndDay.potionBonus) * hours
			day1 += g.coins * (1 + H.EndDay.potionBonus) * hours
			day4 += g.coins * (1 + H.EndDay.potionBonus) * hours
			xp0 += g.xp * (1 + H.EndDay.potionBonus) * hours
			xp1 += g.xp * (1 + H.EndDay.potionBonus) * hours
		end
	end
	line(`- Variante {variant}, dia do End otimizado (5 h, mistura da Fase 3, poções médias, Special+Advanced no Enhanced e Special+Advanced+Advanced no Ascended): combate {f(day0, 0)} → {f(day1, 0)} moedas solo ({pct(day1 / day0 - 1, 1)}), {f(day4, 0)} em grupo de 4 revezando ({pct(day4 / day0 - 1, 1)}); XP do dia {pct(xp1 / xp0 - 1, 1)}. No líquido da Fase 3 ({H.EndDay.net}): {f(H.EndDay.net + day1 - day0, 0)} solo, {f(H.EndDay.net + day4 - day0, 0)} em grupo.`)
end
line()
line("Arbitragem se o preço fosse fixo (calibrado no Standard) e o modificador universal: lucro por uso de um Common, eficiente, variante A.")
line()
header({ "Categoria", "Moedas por vitória", "Bônus em moedas esperado/uso", "Preço fixo do Standard", "Lucro/uso" })
do
	local std = calib.A.Standard.Common
	local fixed = std.price * coinsPerWin(catById.Standard)
	for _, catId in MOD_CATS do
		local base = M.rates(H, cal[catId], H.Fight[catId], profiles.efficient, cal[catId].R, REF_DPS, SLOPE)
		local gain = base.p * coinsPerWin(catById[catId]) * std.bonus
		row({ catId, coinsPerWin(catById[catId]), f(gain, 1), f(fixed, 1), f(gain - fixed, 1) })
	end
end
line()

---------------------------------------------------------------- 12. manipulation
line("## 12. Tentativas de manipulação (quantificadas)")
line()
do
	local gain = rot.E0x.REF.dps / rot.E0.REF.dps - 1
	local gainEnd = rot.E0x.EndReady.dps / rot.E0.EndReady.dps - 1
	line(`- **Tolerância de cooldown** (cliente modificado, −0,1 s em todo cooldown, aceito pelo servidor): +{pct(gain, 1)} de DPS na referência, +{pct(gainEnd, 1)} no End. M1 vai de 0,5 s para 0,4 s (+25% no M1).`)
	local k = cal.Standard
	local newbie = M.fightTime(k, { { power = pEarly } }, REF_DPS, H.Weight, "S2")
	local griefed = M.fightTime(k, { { power = pEarly }, { power = 0.0001 } }, REF_DPS, H.Weight, "S2")
	local griefTerms = M.groupFactor(k, { pEarly, pMax }, H.Weight, "S2") / M.groupFactor(k, { pEarly }, H.Weight, "S2")
	local ka = cal.Ascended
	local griefAsc = M.groupFactor(ka, { pE, pMax }, H.Weight, "S2") / M.groupFactor(ka, { pE }, H.Weight, "S2")
	local griefedAll = M.fightTime(k, { { power = pEarly }, { power = 0.0001 } }, REF_DPS, H.Weight, "S2", nil, true)
	line(`- **AFK forte entrando na janela** (poder máximo sem atacar): a vida do Standard de um Early preparado sobe ×{f(griefTerms)} (o teto C limita), no Ascended de um End preparado ×{f(griefAsc)}. Luta do Early sozinho {f(newbie, 0)} s; com o AFK, {f(newbie * griefTerms, 0)} s. Um AFK de poder ~0 não muda nada com o piso só no 1º termo ({f(griefed, 0)} s); com piso em todos, {f(griefedAll, 0)} s.`)
	line(`- **Regra de ausência (PROPOSTA)**: participante sem nenhum fato efetivo até o fim da janela + 30 s sai da escala, com a fração de vida preservada; a luta do Early volta a {f(newbie, 0)} s. Não conflita com \"morte ou saída não reduzem\": quem nunca contribuiu não morreu nem saiu, nunca entrou de fato.`)
	local low = M.fightTime(cal.Ascended, { { power = pE * 0.5 } }, REF_DPS, H.Weight, "S2")
	line(`- **Entrar com loadout fraco** (metade do poder End): luta Ascended {f(low, 0)} s contra {f(M.fightTime(cal.Ascended, { { power = pE } }, REF_DPS, H.Weight, "S2"), 0)} s com o loadout completo. Não compensa enquanto o loadout ficar travado em combate.`)
	local buf = M.groupTerms({ { power = pE }, { power = pE }, { power = pE }, { power = 0.3, amp = 0.3 } })
	line(`- **Suporte declarando ampliação alta** (ln 0,3 = +35% para 3 aliados): poder equivalente do suporte {f(buf[4])} (conta pelo impacto, então a escala absorve a ampliação dentro do teto).`)
end
line()

print(table.concat(out, "\n"))
