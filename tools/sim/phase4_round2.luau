-- Phase 4, round 2: the owner's decisions of 2026-11-20 applied to the planning
-- simulation. Reuses phase4_model.luau and phase4_params.luau (Round2 block).
-- Sections: K on a fixed reference health (D3), per-target x uniform boss damage
-- (D5), late activation (D6), rewards above one's access level (D6), support
-- credit and healing loops (D8/D9), MXP normalisation and F3-a (D10), modifier
-- prices and the host-only coin variant (D11), bots (D13).
-- Prints Markdown. Nothing here changes the game. Run:
--   .tools\lune\lune.exe run tools/sim/phase4_round2
local Env = require("../../tests/harness/Env")
local M = require("./phase4_model")
local H = require("./phase4_params")
local PH = require("./progression_params")
local R2 = H.Round2
local C = H.Contribution

local env = Env.new()
local Game = env.shared("Config.GameConfig")
local rt = {
	Formulas = env.server("Progression.StatFormulas"),
	Base = env.shared("Config.PlayerStats").Base,
	Abilities = env.shared("Config.Abilities"),
	Combat = Game.Combat,
	Game = Game,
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
	return (string.gsub(string.format(`%.{d or 2}f`, x), "%.", ","))
end
local function pct(x: number, d: number?): string
	return (string.gsub(string.format(`%.{d or 1}f%%`, x * 100), "%.", ","))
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
local function yes(v: boolean): string
	return if v then "sim" else "não"
end

local profiles = {}
for _, p in PH.Profiles do
	profiles[p.id] = p
end
local SLOPE = PH.SlopeP

---------------------------------------------------------------- builds, power, categories
local statsOf = {}
for _, b in H.Builds do
	statsOf[b.id] = if b.stats == "Base" then rt.Base else H.Stats[b.stats]
end
local E1 = { window = H.Window, step = H.Step, lock = "cast", tolerance = 0, travelStuds = H.TravelStuds }
local rot, power = {}, {}
for _, b in H.Builds do
	rot[b.id] = M.rotation(M.actions(rt, H, b), statsOf[b.id], E1)
end
for _, b in H.Builds do
	power[b.id] = M.power(H, statsOf[b.id], rot[b.id], rt.Base, rot.REF, H.Window)
end
local REF_DPS = rot.REF.dps
local pE, pM, pEarly, pMax = power.EndReady.offense, power.MidReady.offense, power.EarlyReady.offense, power.EndMax.offense

local catById = {}
for _, c in H.Categories do
	catById[c.id] = c
end
local function configOf(ids: { string }): any
	return rt.BossBuilder.buildConfig(rt.Game.DefaultFamily, ids)
end
local function itemsHealth(stage: string): number
	return assert(configOf(H.Composition[stage])).maxHealth
end
local function itemsDamage(stage: string): number
	return assert(configOf(H.Composition[stage])).damage
end
local cal = {}
for _, c in H.Categories do
	cal[c.id] = M.calibrate(c, power[c.ref].offense, REF_DPS, itemsHealth(c.items), H.Alpha)
end

local function coinsFor(ids: { string }, rewardCat: string): number
	local rules = rt.Reward.Coins
	local config = assert(configOf(ids))
	local coins = rules.Base + config.maxHealth * rules.PerHealth
	for _, id in ids do
		coins += rules.PerItemRarity[rt.Items[id].rarity] or 0
	end
	return math.floor(coins * rules.Scale * (rules.CategoryMult[rewardCat] or 1))
end
local function coinsPerWin(cat: any): number
	return coinsFor(H.Composition[cat.items], cat.reward)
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
local FINAL_BLOW = rt.Mastery.Sources.FinalBlow.Fire or 0
local function mxpPerFight(cat: any, won: boolean, factor: number, normalisation: number?): number
	local mult = rt.Mastery.CategoryMult[cat.reward] or 1
	local share = PH.ElementShare * (if won then 1 else PH.LossDamage)
	local mxp = DAMAGE_RULE_XP * share * mult * factor * (normalisation or 1)
	if won then
		mxp += FINAL_BLOW * PH.FinalBlowShare
	end
	return mxp
end
local function farm(catId: string, profile: any, p: number, tau: number?, normalisation: number?): any
	local c, k = catById[catId], cal[catId]
	local r = M.rates(H, k, H.Fight[catId], profile, p, REF_DPS, SLOPE)
	local factor = if tau then M.f3a(k, p, tau) else 1
	local xp = 3600 * r.p * xpPerWin(c) * factor / r.attempt
	local mxp = 3600 * (r.p * mxpPerFight(c, true, factor, normalisation) + (1 - r.p) * mxpPerFight(c, false, factor, normalisation)) / r.attempt
	local coins = 3600 * r.p * coinsPerWin(c) / r.attempt
	return { xp = xp, mxp = mxp, coins = coins, factor = factor, r = r }
end
local function groupHealth(k: any, powers: { number }): number
	return k.itemsHealth * k.K * M.groupFactor(k, powers, H.Weight, "S2")
end
local function eligibility(k: any, powers: { number }, index: number, score: number): (boolean, number, number, string?)
	local n = #powers
	local theta = math.min(C.ThetaMax, C.Lambda / n)
	local own = (M.clamp(powers[index], k.F, k.C) / k.R) ^ k.alpha
	local soloS = score * M.groupFactor(k, powers, H.Weight, "S2") / own
	if score >= theta then
		return true, theta, soloS, "Share"
	elseif soloS >= C.Nu and score >= C.ThetaMin then
		return true, theta, soloS, "Effort"
	end
	return false, theta, soloS, nil
end

line("# Fase 4, rodada 2: simulação das decisões do dono (2026-11-20)")
line()
line(`Gerado por \`tools/sim/phase4_round2.luau\`. **Nenhum valor do jogo foi alterado.** Mesmo runtime e mesmas hipóteses de \`SIMULATION_PHASE4_2026-11-20.md\` (execução E1, α {f(H.Alpha)}, w {f(H.Weight)}, piso só no maior termo), mais o bloco \`Round2\` de \`phase4_params.luau\`. Skills \`SYN_*\` e builds são sintéticas.`)
line()
line(`Poderes ofensivos usados: referência 1,00; Early preparado {f(pEarly)}; Mid preparado {f(pM)}; End preparado {f(pE)}; End máximo {f(pMax)}.`)
line()

---------------------------------------------------------------- 1. D3
line("## 1. D3: K sobre uma vida-base de referência fixa")
line()
line("`H = H_itens(boss real) × K_c × G`, com `K_c = R_c × DPS_ref × uptime_c × T_meio ÷ H_ref_c`, e `H_ref_c` é a vida da composição de referência da categoria, **fixa** na config. Os itens escolhidos pelo host continuam mudando a vida (e a duração) na proporção `H_itens ÷ H_ref_c`; `K_c` não é recalculado por boss.")
line()
local combos = {}
do
	local ids = {}
	for id, item in rt.Items do
		if type(item) == "table" and item.health then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	local function try(list: { string })
		local config = configOf(list)
		if config then
			table.insert(combos, { ids = table.clone(list), health = config.maxHealth })
		end
	end
	for a = 1, #ids do
		try({ ids[a] })
		for b = a + 1, #ids do
			try({ ids[a], ids[b] })
			for c = b + 1, #ids do
				try({ ids[a], ids[b], ids[c] })
			end
		end
	end
	table.sort(combos, function(x, y)
		return x.health < y.health
	end)
end
local lightest, heaviest = combos[1], combos[#combos]
local lightest3 = nil
for _, combo in combos do
	if #combo.ids == 3 then
		lightest3 = combo
		break
	end
end
local richest = combos[1]
for _, combo in combos do
	if coinsFor(combo.ids, "Standard") > coinsFor(richest.ids, "Standard") then
		richest = combo
	end
end
line(`Composições válidas de 1 a 3 itens: {#combos}. Mais leve: {table.concat(lightest.ids, " + ")} ({lightest.health} de vida). Mais leve com 3 itens: {table.concat(lightest3.ids, " + ")} ({lightest3.health}). Mais pesada: {table.concat(heaviest.ids, " + ")} ({heaviest.health}). Mais rica em moedas: {table.concat(richest.ids, " + ")}.`)
line()
header({ "Categoria", "Composição de referência", "H_ref", "K", "Duração da referência", "Com a mais leve", "Com a mais pesada", "Moedas: ref / leve / pesada" })
for _, catId in { "Standard", "Enhanced", "Ascended" } do
	local c, k = catById[catId], cal[catId]
	local href = k.itemsHealth
	row({ catId, table.concat(H.Composition[c.items], " + "), href, f(k.K, 1), `{f(k.tMid, 0)} s`,
		`{f(k.tMid * lightest.health / href, 0)} s`, `{f(k.tMid * heaviest.health / href, 0)} s`,
		`{coinsPerWin(c)} / {coinsFor(lightest.ids, c.reward)} / {coinsFor(heaviest.ids, c.reward)}` })
end
line()
line("Por hora, jogador de referência da categoria (eficiente), mudando só a composição escolhida pelo host (XP por vitória é fixo por categoria; moedas seguem a vida e a raridade dos itens):")
line()
header({ "Categoria", "Composição", "Vida dos itens", "Luta (s)", "p", "Vitórias/h", "Moedas/h", "XP/h", "Rare/h (se for candidato)" })
for _, catId in { "Standard", "Ascended" } do
	local c = catById[catId]
	for _, case in { { "mais leve", lightest }, { "mais leve com 3 itens", lightest3 }, { "referência", { ids = H.Composition[c.items], health = cal[catId].itemsHealth } }, { "mais pesada", heaviest } } do
		local k = table.clone(cal[catId])
		k.itemsHealth = case[2].health
		local r = M.rates(H, k, H.Fight[catId], profiles.efficient, cal[catId].R, REF_DPS, SLOPE)
		local rare = 0
		for k2 = 0, rt.Reward.Pity.Rare - 1 do
			rare += (1 - rt.Reward.DropChance.Rare) ^ k2
		end
		row({ catId, case[1], case[2].health, f(r.tWin, 0), f(r.p), f(r.winsPerHour, 1), f(r.winsPerHour * coinsFor(case[2].ids, c.reward), 0),
			f(r.winsPerHour * xpPerWin(c), 0), f(r.winsPerHour / rare, 2) })
	end
end
line()

---------------------------------------------------------------- 2. D5
line("## 2. D5: dano do boss por alvo (β = 0,3) × dano-base uniforme")
line()
line(`Mesmo modelo de exposição da rodada 1: pressão {f(H.Pressure)} × dano dos itens × Kd, esquiva eficiente {pct(H.Dodge.efficient, 0)}; Kd calibrado para o jogador de referência solo ter exposição {f(H.ReferenceExposure)}. Por alvo: × (clamp(defesa, ref/2, 2·ref) ÷ ref)^{f(H.Beta, 1)}, com a defesa do **snapshot**. Uniforme: fator 1 para todos. Em grupo, a pressão se divide entre os N alvos e é multiplicada por g(N). X = dano recebido na luta ÷ vida disponível (sem cura de aliados).`)
line()
local function kdOf(catId: string): number
	local k, c = cal[catId], catById[catId]
	local refStats, refPow = statsOf[c.ref], power[c.ref]
	local avail = refStats.MaxHealth + (refStats.HealthRegen * refStats.MaxHealth + refPow.healSelf) * k.tMid
	return H.ReferenceExposure * avail / ((1 - refStats.DamageReduction) * k.tMid * H.Pressure * itemsDamage(c.items) * (1 - H.Dodge.efficient))
end
local function defenseFactor(catId: string, buildId: string, mode: string): number
	if mode == "uniform" then
		return 1
	end
	local rd = power[catById[catId].ref].defense
	return (M.clamp(power[buildId].defense, rd / H.DefenseBand, rd * H.DefenseBand) / rd) ^ H.Beta
end
local function sustainOf(buildId: string, healIn: number?): number
	local s, pw = statsOf[buildId], power[buildId]
	return s.HealthRegen * s.MaxHealth + pw.healSelf + (healIn or 0)
end
local function incoming(catId: string, buildId: string, mode: string, n: number): number
	local s = statsOf[buildId]
	return H.Pressure * itemsDamage(catById[catId].items) * kdOf(catId) * defenseFactor(catId, buildId, mode)
		* M.groupDamage(H, n, H.Weight) / n * (1 - H.Dodge.efficient) * (1 - s.DamageReduction)
end
local function survival(catId: string, buildId: string, mode: string, n: number): number
	local net = incoming(catId, buildId, mode, n) - sustainOf(buildId)
	return if net > 0 then statsOf[buildId].MaxHealth / net else math.huge
end
local function exposureX(catId: string, buildId: string, mode: string, n: number, t: number): number
	return incoming(catId, buildId, mode, n) * t / (statsOf[buildId].MaxHealth + sustainOf(buildId) * t)
end
local function secs(x: number): string
	return if x == math.huge then "∞" else f(x, 0)
end
header({ "Build", "Categoria", "Defesa ÷ ref.", "Fator por alvo", "X uniforme", "X por alvo", "Morre sem cura em (s): uniforme / por alvo" })
for _, case in { { "EarlyReady", "Standard" }, { "Tank", "Standard" }, { "EndReady", "Ascended" }, { "Glass", "Ascended" }, { "Tank", "Ascended" }, { "Healer", "Ascended" }, { "Turtle", "Ascended" }, { "EndMax", "Ascended" } } do
	local b, catId = case[1], case[2]
	local t = M.fightTime(cal[catId], { { power = power[b].offense } }, REF_DPS, H.Weight, "S2")
	local rd = power[catById[catId].ref].defense
	row({ b, catId, f(power[b].defense / rd), f(defenseFactor(catId, b, "target"), 3), f(exposureX(catId, b, "uniform", 1, t)),
		f(exposureX(catId, b, "target", 1, t)), `{secs(survival(catId, b, "uniform", 1))} / {secs(survival(catId, b, "target", 1))}` })
end
line()
line("Grupos no Ascended (pressão dividida entre os alvos, sem cura):")
line()
header({ "Grupo", "Luta (s)", "Jogador", "X uniforme", "X por alvo", "Dano recebido do grupo: uniforme → por alvo", "Cura do Healer cobre" })
for _, group in {
	{ label = "Tank + Healer + Glass + End", ids = { "Tank", "Healer", "Glass", "EndReady" } },
	{ label = "4 End preparados", ids = { "EndReady", "EndReady", "EndReady", "EndReady" } },
	{ label = "Tank + 3 Glass", ids = { "Tank", "Glass", "Glass", "Glass" } },
} do
	local players = {}
	for _, id in group.ids do
		table.insert(players, { power = power[id].offense })
	end
	local n = #group.ids
	local t = M.fightTime(cal.Ascended, players, REF_DPS, H.Weight, "S2")
	local needU, needT = 0, 0
	for _, id in group.ids do
		needU += incoming("Ascended", id, "uniform", n) * t
		needT += incoming("Ascended", id, "target", n) * t
	end
	local healer = if table.find(group.ids, "Healer") then power.Healer.healAlly * t else 0
	local seen = {}
	for _, id in group.ids do
		if not seen[id] then
			seen[id] = true
			row({ group.label, f(t, 0), id, f(exposureX("Ascended", id, "uniform", n, t)), f(exposureX("Ascended", id, "target", n, t)),
				`{f(needU, 0)} → {f(needT, 0)} ({pct(needT / needU - 1)})`, if healer > 0 then `{pct(healer / needU, 0)} → {pct(healer / needT, 0)}` else "—" })
		end
	end
end
line()
line(`Valor da defesa dentro da faixa: dobrar a vida efetiva dobra a sobrevivência no uniforme e a multiplica por 2^{f(1 - H.Beta, 1)} = {f(2 ^ (1 - H.Beta))} por alvo.`)
line()

---------------------------------------------------------------- 3. D6 late activation
line("## 3. D6: entrada tardia (escala aplicada antes da primeira ação relevante)")
line()
line("O participante entra na escala no primeiro fato relevante; a escala é recalculada **antes** de o efeito resolver, com a fração de vida preservada. f = fração de vida que ainda restava nesse momento. Tempo total = tempo do host sozinho até f + resto com os dois.")
line()
header({ "Cenário", "f", "Vida restante ×", "Tempo total (s)", "÷ entrada imediata", "÷ host sozinho", "Parte do entrante", "θ", "Ŝ", "E3" })
local function late(catId: string, hosts: { number }, entrant: number, frac: number): any
	local k = cal[catId]
	local dA = 0
	for _, p in hosts do
		dA += p
	end
	local all = table.clone(hosts)
	table.insert(all, entrant)
	local hA, hAB = groupHealth(k, hosts), groupHealth(k, all)
	local unit = REF_DPS * k.uptime
	local t1 = (1 - frac) * hA / (dA * unit)
	local t2 = frac * hAB / ((dA + entrant) * unit)
	local share = frac * entrant / (dA + entrant)
	local ok, theta, soloS = eligibility(k, all, #all, share)
	return { total = t1 + t2, now = hAB / ((dA + entrant) * unit), solo = hA / (dA * unit), share = share, theta = theta, soloS = soloS, bump = hAB / hA, ok = ok }
end
for _, sc in {
	{ "Early (host) + End entra", "Standard", { pEarly }, pE },
	{ "End (host) + iniciante entra", "Standard", { pE }, 1 },
	{ "End (host) + End máximo entra", "Ascended", { pE }, pMax },
	{ "End (host) + iniciante entra", "Ascended", { pE }, 1 },
} do
	for _, frac in R2.LateFractions do
		local r = late(sc[2], sc[3], sc[4], frac)
		row({ `{sc[1]} ({sc[2]})`, pct(frac, 0), f(r.bump), f(r.total, 0), f(r.total / r.now), f(r.total / r.solo), pct(r.share), pct(r.theta), f(r.soloS), yes(r.ok) })
	end
end
line()

---------------------------------------------------------------- 4. D6 rewards above access
local OA = R2.OverAccess
local REF_COINS, REF_XP = {}, {}
for _, id in OA.Order do
	REF_COINS[id] = coinsPerWin(catById[id])
	REF_XP[id] = xpPerWin(catById[id])
end
local function accessOf(level: number): string
	local best = "Standard"
	for _, id in OA.Order do
		if level >= OA.CreateLevel[id] then
			best = id
		end
	end
	return best
end
local function rewardCategory(level: number, bossCat: string): (string, number)
	local acc = accessOf(level)
	if table.find(OA.Order, bossCat) <= table.find(OA.Order, acc) then
		return bossCat, 0
	end
	return acc, OA.Bonus
end
line("## 4. D6: recompensa acima do próprio acesso")
line()
line(`Regra simulada (PROPOSTA R1): elegível (E3) numa categoria acima do acesso recebe, **por vitória**, a recompensa de referência da maior categoria que pode criar × (1 + {pct(OA.Bonus, 0)}); o bônus é fixo, não cresce com o número de categorias ultrapassadas. Referência fixa por categoria (composição de referência), não a composição do host. MXP por fato, normalizada pela vida solo de referência da categoria acessível com o snapshot do jogador e com o multiplicador de Mastery dela. Drops: tabela da categoria acessível, chance normal × (1 + bônus), pity +1 por vitória elegível. R2 (comparação): a mesma recompensa × (duração ÷ T_meio da categoria acessível), limitada a [1, T_max da categoria do boss ÷ T_meio da acessível].`)
line()
line("### 4.1 Matriz de categoria de recompensa")
line()
header({ "Nível do jogador", "Boss Standard", "Boss Enhanced", "Boss Ascended" })
for _, level in { 1, 29, 30, 59, 60 } do
	local cells = { tostring(level) }
	for _, bossCat in OA.Order do
		local rc, bonus = rewardCategory(level, bossCat)
		table.insert(cells, if bonus > 0 then `{rc} +{pct(bonus, 0)}` else rc)
	end
	row(cells)
end
line()
line("### 4.2 Referências fixas e o que o host consegue inflar")
line()
header({ "Categoria", "Moedas de referência", "XP de referência", "Multiplicador de MXP", "Moedas legítimas com a composição mais pesada / mais rica" })
for _, id in OA.Order do
	local c = catById[id]
	row({ id, REF_COINS[id], REF_XP[id], f(rt.Mastery.CategoryMult[c.reward] or 1, 1), `{coinsFor(heaviest.ids, c.reward)} / {coinsFor(richest.ids, c.reward)}` })
end
line()
line(`Boss Ascended com a composição mais rica: participante nível 60 recebe {coinsFor(richest.ids, "Ascended")} moedas; nível 1–29 recebe {f(REF_COINS.Standard * (1 + OA.Bonus), 1)} (Standard de referência +15%), com qualquer composição; nível 30–59 recebe {f(REF_COINS.Enhanced * (1 + OA.Bonus), 1)}.`)
line()

local RARITIES = {}
for rarity, chance in rt.Reward.DropChance do
	table.insert(RARITIES, { id = rarity, chance = chance, pity = rt.Reward.Pity[rarity] })
end
table.sort(RARITIES, function(a, b)
	return a.chance > b.chance
end)
local function defeatsPerDrop(chance: number, pity: number): number
	local q = math.min(1, chance)
	local e = 0
	for k = 0, pity - 1 do
		e += (1 - q) ^ k
	end
	return e
end
local RARE = rt.Reward.DropChance.Rare
local RARE_PITY = rt.Reward.Pity.Rare

local function ownFarm(catId: string, profile: any, p: number): any
	local c = catById[catId]
	local r = M.rates(H, cal[catId], H.Fight[catId], profile, p, REF_DPS, SLOPE)
	local mxp = 3600 * (r.p * mxpPerFight(c, true, 1) + (1 - r.p) * mxpPerFight(c, false, 1)) / r.attempt
	return {
		tWin = r.tWin, p = r.p, attempt = r.attempt, wins = r.winsPerHour, coins = r.winsPerHour * REF_COINS[catId], xp = r.winsPerHour * REF_XP[catId],
		mxp = mxp, rare = r.winsPerHour / defeatsPerDrop(RARE, RARE_PITY), share = 1, soloS = 1, ok = true, coinsT = r.winsPerHour * REF_COINS[catId],
	}
end
local function participate(catId: string, hosts: { number }, me: number, profile: any, accCat: string, bonus: number, perf: number?): any
	local k = cal[catId]
	local all = table.clone(hosts)
	table.insert(all, me)
	local players = {}
	for _, p in all do
		table.insert(players, { power = p })
	end
	local tFight = M.fightTime(k, players, REF_DPS, H.Weight, "S2")
	local tWin = tFight * profile.win
	local fight = H.Fight[catId]
	local p = M.clamp(fight.p + profile.p + SLOPE * math.log(k.tMid / tFight), 0.05, 0.98)
	local attempt = p * tWin + (1 - p) * fight.loss + fight.fixed * profile.fixed
	local others = 0
	for _, q in hosts do
		others += q
	end
	local mine = me * (perf or 1)
	local share = mine / (others + mine)
	local ok, theta, soloS = eligibility(k, all, #all, share)
	local wins = 3600 * p / attempt
	local b = if ok then bonus else 0
	local ka = cal[accCat]
	local hSolo = ka.itemsHealth * ka.K * (M.clamp(me, ka.F, ka.C) / ka.R) ^ ka.alpha
	local equivalents = share * groupHealth(k, all) / hSolo
	local mult = rt.Mastery.CategoryMult[catById[accCat].reward] or 1
	local perWin = DAMAGE_RULE_XP * PH.ElementShare * equivalents * mult * (1 + b) + FINAL_BLOW * PH.FinalBlowShare * share
	local perLoss = DAMAGE_RULE_XP * PH.ElementShare * equivalents * PH.LossDamage * mult * (1 + b)
	local stretch = M.clamp(tWin / ka.tMid, 1, catById[catId].target[2] / ka.tMid)
	return {
		tWin = tWin, p = p, attempt = attempt, wins = wins, share = share, theta = theta, soloS = soloS, ok = ok,
		coins = if ok then wins * REF_COINS[accCat] * (1 + b) else 0,
		xp = if ok then wins * REF_XP[accCat] * (1 + b) else 0,
		mxp = 3600 * (p * perWin + (1 - p) * perLoss) / attempt,
		rare = if ok then wins / defeatsPerDrop(RARE * (1 + b), RARE_PITY) else 0,
		coinsT = if ok then wins * REF_COINS[accCat] * (1 + b) * stretch else 0,
	}
end

line("### 4.3 Iniciante (nível < 30): bosses próprios × participar de Ascended com avançados")
line()
line(`Perfil eficiente (modelo de luta da Fase 2: p, derrota e tempo fixo por tentativa; o participante espera o mesmo tempo fixo do host). Drop: um item Rare como candidato (chance {pct(RARE, 0)}, pity {RARE_PITY}). ÷ próprio = mesma métrica farmando Standard sozinho.`)
line()
local function perfNeeded(catId: string, hosts: { number }, me: number, accCat: string): number
	local lo, hi = 0.01, 20
	if participate(catId, hosts, me, profiles.efficient, accCat, OA.Bonus, lo).ok then
		return lo
	end
	for _ = 1, 40 do
		local mid = (lo + hi) / 2
		if participate(catId, hosts, me, profiles.efficient, accCat, OA.Bonus, mid).ok then
			hi = mid
		else
			lo = mid
		end
	end
	return hi
end
header({ "Iniciante", "Situação", "Luta (s)", "p", "Vitórias/h", "Parte", "Ŝ", "E3", "Desempenho mínimo p/ E3", "Moedas/h", "XP/h", "MXP/h", "Rare/h", "÷ próprio: moedas / XP / MXP / drops", "R2: moedas/h (÷ próprio)" })
local newbies = { { label = "referência (1,00)", power = 1 }, { label = `Early preparado ({f(pEarly)})`, power = pEarly } }
local situations = {
	{ label = "1 End preparado + iniciante", cat = "Ascended", hosts = { pE } },
	{ label = "4 End preparados + iniciante", cat = "Ascended", hosts = { pE, pE, pE, pE } },
	{ label = "2 End máximos + iniciante", cat = "Ascended", hosts = { pMax, pMax } },
	{ label = "1 Mid preparado + iniciante (Enhanced)", cat = "Enhanced", hosts = { pM } },
}
local own4 = {}
for _, nb in newbies do
	local own = ownFarm("Standard", profiles.efficient, nb.power)
	own4[nb.label] = own
	row({ nb.label, "Standard próprio, sozinho", f(own.tWin, 0), f(own.p), f(own.wins, 1), "100%", "—", "sim", "—", f(own.coins, 0), f(own.xp, 0), f(own.mxp, 0), f(own.rare, 2), "1 / 1 / 1 / 1", f(own.coins, 0) })
	for _, sit in situations do
		local r = participate(sit.cat, sit.hosts, nb.power, profiles.efficient, "Standard", OA.Bonus)
		local need = perfNeeded(sit.cat, sit.hosts, nb.power, "Standard")
		row({ nb.label, sit.label, f(r.tWin, 0), f(r.p), f(r.wins, 1), pct(r.share), f(r.soloS), yes(r.ok), `×{f(need)}`, f(r.coins, 0), f(r.xp, 0), f(r.mxp, 0), f(r.rare, 2),
			`{f(r.coins / own.coins)} / {f(r.xp / own.xp)} / {f(r.mxp / own.mxp)} / {f(r.rare / own.rare)}`, `{f(r.coinsT, 0)} ({f(r.coinsT / own.coins)})` })
	end
end
line()

line("### 4.4 Servidor ocupado: a arena é uma só (FIFO)")
line()
line("Um End preparado encadeia Ascended; o iniciante enfileira o próprio Standard a cada vez. A FIFO alterna: uma tentativa de Ascended, uma de Standard. Por hora, para o iniciante (referência 1,00, eficiente):")
line()
header({ "Caso", "Ciclo (s)", "Moedas/h", "XP/h", "MXP/h", "Rare/h", "÷ servidor vazio (moedas)" })
do
	local nb = 1
	local own = ownFarm("Standard", profiles.efficient, nb)
	local stdAttempt = own.attempt
	local soloAsc = M.rates(H, cal.Ascended, H.Fight.Ascended, profiles.efficient, pE, REF_DPS, SLOPE)
	local part = participate("Ascended", { pE }, nb, profiles.efficient, "Standard", OA.Bonus)
	local perStd = { coins = own.p * REF_COINS.Standard, xp = own.p * REF_XP.Standard, mxp = own.mxp * stdAttempt / 3600, rare = own.p / defeatsPerDrop(RARE, RARE_PITY) }
	local cycleA = soloAsc.attempt + stdAttempt
	local cycleB = part.attempt + stdAttempt
	local function per(cycle: number, extra: any?): any
		local e = extra or { coins = 0, xp = 0, mxp = 0, rare = 0 }
		return { coins = 3600 * (perStd.coins + e.coins) / cycle, xp = 3600 * (perStd.xp + e.xp) / cycle, mxp = 3600 * (perStd.mxp + e.mxp) / cycle, rare = 3600 * (perStd.rare + e.rare) / cycle }
	end
	local a = per(cycleA)
	local extra = { coins = part.coins * part.attempt / 3600, xp = part.xp * part.attempt / 3600, mxp = part.mxp * part.attempt / 3600, rare = part.rare * part.attempt / 3600 }
	local b = per(cycleB, extra)
	row({ "Servidor vazio: só Standard próprio", f(stdAttempt, 0), f(own.coins, 0), f(own.xp, 0), f(own.mxp, 0), f(own.rare, 2), "1,00" })
	row({ "Ocupado, sem participar (espera o Ascended)", f(cycleA, 0), f(a.coins, 0), f(a.xp, 0), f(a.mxp, 0), f(a.rare, 2), f(a.coins / own.coins) })
	row({ "Ocupado, participando do Ascended (R1)", f(cycleB, 0), f(b.coins, 0), f(b.xp, 0), f(b.mxp, 0), f(b.rare, 2), f(b.coins / own.coins) })
end
line()

line("### 4.5 Nível 30–59 (Mid preparado) no Ascended: referência Enhanced +15%")
line()
header({ "Situação", "Luta (s)", "Parte", "E3", "Moedas/h", "XP/h", "MXP/h", "÷ Enhanced próprio: moedas / XP / MXP" })
do
	local own = ownFarm("Enhanced", profiles.efficient, pM)
	row({ "Enhanced próprio, sozinho", f(own.tWin, 0), "100%", "sim", f(own.coins, 0), f(own.xp, 0), f(own.mxp, 0), "1 / 1 / 1" })
	for _, hosts in { { pE }, { pE, pE, pE } } do
		local r = participate("Ascended", hosts, pM, profiles.efficient, "Enhanced", OA.Bonus)
		row({ `{#hosts} End + Mid (Ascended)`, f(r.tWin, 0), pct(r.share), yes(r.ok), f(r.coins, 0), f(r.xp, 0), f(r.mxp, 0), `{f(r.coins / own.coins)} / {f(r.xp / own.xp)} / {f(r.mxp / own.mxp)}` })
	end
end
line()

line("### 4.6 Sensibilidade ao bônus (Early preparado com 4 End, moedas por hora ÷ próprio)")
line()
header({ "Bônus", "Moedas/h", "÷ próprio", "Uma vitória Enhanced e uma Ascended pagam" })
for _, bonus in OA.BonusSweep do
	local r = participate("Ascended", { pE, pE, pE, pE }, pEarly, profiles.efficient, "Standard", bonus)
	local own = own4[newbies[2].label]
	row({ pct(bonus, 0), f(r.coins, 0), f(r.coins / own.coins), `{f(REF_COINS.Standard * (1 + bonus), 1)} e {f(REF_COINS.Standard * (1 + bonus), 1)} moedas (não acumula)` })
end
line()

line("### 4.7 Drops e pity: vitórias elegíveis por item (um candidato, pity da raridade)")
line()
header({ "Raridade", "Chance", "Pity", "Vitórias por item", "Com +15% de chance", "Diferença" })
for _, r in RARITIES do
	local a, b = defeatsPerDrop(r.chance, r.pity), defeatsPerDrop(r.chance * (1 + OA.Bonus), r.pity)
	row({ r.id, pct(r.chance, 0), r.pity, f(a), f(b), pct(b / a - 1) })
end
line()

---------------------------------------------------------------- 5. D8/D9 support
local SP = R2.Support
line("## 5. D8/D9: crédito de suporte sem piso de +10% e ciclos de dano e cura")
line()
line("### 5.1 Normalizações do crédito de buff/debuff")
line()
line(`Crédito real = dano extra que o efeito causou (atribuição do \`StatFormulas.attributeDamage\`, sem o próprio autor) ÷ dano total do encontro. N0 sem normalização; N1 × min(1, poder médio ÷ poder do beneficiado); N2 × min(1, {SP.AuthorKappa} × poder do autor ÷ poder do beneficiado); N3 × min(1, uptime ÷ {f(SP.ImpactU0, 1)}); N4 k-ésimo maior crédito × k^-{f(SP.CountExp, 1)}. **Recomendado** = N0 só de efeitos ativos (passivas = 0). Pontuação S = dano próprio + crédito; E3 com θ(N), Ŝ (vida do encontro ÷ boss solo do autor) e θ_min.`)
line()
local function buffScenario(label: string, catId: string, author: any, others: { any }, effects: { any })
	local k = cal[catId]
	local players = { author }
	for _, o in others do
		table.insert(players, o)
	end
	local n = #players
	local powers, sumP = {}, 0
	for _, p in players do
		table.insert(powers, p.power)
		sumP += p.power
	end
	local mean = sumP / n
	local dmg, total = {}, 0
	for i, p in players do
		local amp = 0
		if i > 1 then
			for _, e in effects do
				amp += e.m * e.u
			end
		end
		dmg[i] = p.power * (p.perf or 1) * (1 + amp)
		total += dmg[i]
	end
	local own = dmg[1] / total
	local credits = { N0 = 0, N1 = 0, N2 = 0, N3 = 0, N4 = 0 }
	local list = {}
	for i = 2, n do
		local p = players[i]
		local c = 0
		for _, e in effects do
			c += p.power * (p.perf or 1) * e.m * e.u / total
		end
		local impact = 0
		for _, e in effects do
			impact = math.max(impact, math.min(1, e.u / SP.ImpactU0))
		end
		credits.N0 += c
		credits.N1 += c * math.min(1, mean / p.power)
		credits.N2 += c * math.min(1, SP.AuthorKappa * author.power / p.power)
		credits.N3 += c * impact
		table.insert(list, c)
	end
	table.sort(list, function(a, b)
		return a > b
	end)
	for i, c in list do
		credits.N4 += c * i ^ -SP.CountExp
	end
	local passive = false
	for _, e in effects do
		passive = passive or e.passive == true
	end
	credits.Rec = if passive then 0 else credits.N0
	local cells = { label, n }
	local marks = {}
	for _, key in { "N0", "N1", "N2", "N3", "N4", "Rec" } do
		local s = own + credits[key]
		local ok = eligibility(k, powers, 1, s)
		table.insert(cells, pct(credits[key]))
		table.insert(marks, if ok then "✓" else "✗")
	end
	local theta = math.min(C.ThetaMax, C.Lambda / n)
	table.insert(cells, 3, pct(theta, 2))
	table.insert(cells, 4, pct(own))
	table.insert(cells, table.concat(marks, " "))
	row(cells)
end
header({ "Cenário", "N", "θ", "Dano próprio", "N0", "N1", "N2", "N3", "N4", "Recomendado", "E3: N0 N1 N2 N3 N4 Rec" })
local function many(count: number, p: number, perf: number?): { any }
	local list = {}
	for _ = 1, count do
		table.insert(list, { power = p, perf = perf })
	end
	return list
end
local buffer = power.Buffer.offense
local supportOnly = power.Turtle.offense
buffScenario("Buffer real: +20% e debuff +15%, 40% de uptime", "Ascended", { power = buffer }, many(3, pE), { { m = 0.2, u = 0.4 }, { m = 0.15, u = 0.4 } })
buffScenario("Buff pequeno sustentado +5% (90%), autor sem dano", "Ascended", { power = supportOnly, perf = 0 }, many(3, pE), { { m = 0.05, u = 0.9 } })
buffScenario("Buff pequeno sustentado +8% (90%), autor sem dano", "Ascended", { power = supportOnly, perf = 0 }, many(3, pE), { { m = 0.08, u = 0.9 } })
buffScenario("Buff +5% sustentado (90%) e autor atacando 50%", "Ascended", { power = buffer, perf = 0.5 }, many(3, pE), { { m = 0.05, u = 0.9 } })
buffScenario("Buff simbólico +5%: um uso de 8 s em 300 s", "Ascended", { power = supportOnly, perf = 0 }, many(3, pE), { { m = 0.05, u = 8 / 300 } })
buffScenario("Iniciante sustentando +5% (90%) em 7 gigantes", "Ascended", { power = 1 }, many(7, pMax), { { m = 0.05, u = 0.9 } })
buffScenario("Aura passiva +5% em 7 gigantes (sem ação)", "Ascended", { power = 1, perf = 0 }, many(7, pMax), { { m = 0.05, u = 1, passive = true } })
buffScenario("Iniciante +20% (40%) num gigante, dupla", "Ascended", { power = 1 }, many(1, pMax), { { m = 0.2, u = 0.4 } })
do
	local mixed = many(4, pE)
	for _, p in many(10, pM) do
		table.insert(mixed, p)
	end
	for _, p in many(5, 1) do
		table.insert(mixed, p)
	end
	buffScenario("AoE +5% (90%) em 19 aliados (20 misturados)", "Ascended", { power = pM, perf = 0.3 }, mixed, { { m = 0.05, u = 0.9 } })
	buffScenario("AoE +2% (100%) em 19 aliados, autor sem dano", "Ascended", { power = pM, perf = 0 }, mixed, { { m = 0.02, u = 1 } })
end
buffScenario("Debuffer: boss recebe +15% (40%), grupo de 4", "Ascended", { power = buffer }, many(3, pE), { { m = 0.15, u = 0.4 } })
line()

line("### 5.2 Cura, escudo e ciclos: necessidade esperada por beneficiado")
line()
line(`Unidade: necessidade esperada de cada aliado E_b = 1 (dano dos ataques do boss que o alcançaram × (1 − esquiva de referência {pct(SP.DodgeRef, 0)})). R_b = dano real recebido do boss, H_b = cura/absorção efetiva do autor nele (sem sobrecura, sem autocura). Antiga = ΣH ÷ max(ΣR, ΣE). Nova(η) = Σ[min(H_b, E_b) + η·max(0, H_b − E_b)] ÷ max(Σ[min(R_b, E_b) + η·max(0, R_b − E_b)], ΣE). Como um aliado só recebe no máximo E_b ÷ (1 − esquiva de referência) dos ataques que o alcançaram, o excesso por beneficiado é limitado.`)
line()
local function cycleRow(label: string, allies: { any }, ownDamage: number, n: number)
	local sumH, sumR, sumE = 0, 0, 0
	for _, a in allies do
		sumH += a.H
		sumR += a.R
		sumE += a.E
	end
	local old = sumH / math.max(sumR, sumE)
	local cells = { label, pct(old) }
	local recommended = 0
	for _, eta in SP.ExcessSweep do
		local num, den = 0, 0
		for _, a in allies do
			num += math.min(a.H, a.E) + eta * math.max(0, a.H - a.E)
			den += math.min(a.R, a.E) + eta * math.max(0, a.R - a.E)
		end
		local m = num / math.max(den, sumE)
		table.insert(cells, pct(m))
		if eta == SP.Excess then
			recommended = m
		end
	end
	local theta = math.min(C.ThetaMax, C.Lambda / n)
	local s = ownDamage + C.Mu * recommended
	table.insert(cells, pct(s))
	table.insert(cells, `{pct(theta, 2)}: {yes(s >= theta)}`)
	row(cells)
end
local etaHead = {}
for _, eta in SP.ExcessSweep do
	table.insert(etaHead, `Nova η={f(eta, 2)}`)
end
header({ "Cenário (3 aliados + curador puro, 1% de dano)", "Antiga", etaHead[1], etaHead[2], etaHead[3], `S (η {f(SP.Excess, 2)})`, "θ: E3" })
cycleRow("Legítimo, aliados esquivam bem (R 0,7), cura 0,5 em cada", { { E = 1, R = 0.7, H = 0.5 }, { E = 1, R = 0.7, H = 0.5 }, { E = 1, R = 0.7, H = 0.5 } }, 0.01, 4)
cycleRow("Legítimo, aliados na referência (R 1), cura 0,8 em cada", { { E = 1, R = 1, H = 0.8 }, { E = 1, R = 1, H = 0.8 }, { E = 1, R = 1, H = 0.8 } }, 0.01, 4)
cycleRow("Legítimo, um aliado desajeitado (R 2) curado 1,6", { { E = 1, R = 2, H = 1.6 }, { E = 1, R = 0.7, H = 0.4 }, { E = 1, R = 0.7, H = 0.4 } }, 0.01, 4)
cycleRow("Ciclo: luta fácil (R 0,1), um aliado se expõe (R 2), curado 1,9", { { E = 1, R = 2, H = 1.9 }, { E = 1, R = 0.1, H = 0.05 }, { E = 1, R = 0.1, H = 0.05 } }, 0.01, 4)
cycleRow("Ciclo extremo: o exposto entra em todos os ataques (E 2, R 4), curado 3,9", { { E = 2, R = 4, H = 3.9 }, { E = 1, R = 0.1, H = 0.05 }, { E = 1, R = 0.1, H = 0.05 } }, 0.01, 4)
cycleRow("Luta fácil sem ciclo (R 0,1), cura 0,08 em cada", { { E = 1, R = 0.1, H = 0.08 }, { E = 1, R = 0.1, H = 0.08 }, { E = 1, R = 0.1, H = 0.08 } }, 0.01, 4)
cycleRow("Só sobrecura (cura efetiva 0,02 em cada)", { { E = 1, R = 0.7, H = 0.02 }, { E = 1, R = 0.7, H = 0.02 }, { E = 1, R = 0.7, H = 0.02 } }, 0.01, 4)
cycleRow("Dupla: curador + 1 DPS na referência, cura 0,8", { { E = 1, R = 1, H = 0.8 } }, 0.01, 2)
cycleRow("Tanque: escudos em aliados absorvem 0,15 de cada", { { E = 1, R = 0.9, H = 0.15 }, { E = 1, R = 0.9, H = 0.15 }, { E = 1, R = 0.9, H = 0.15 } }, 0.15, 4)
line()

line("### 5.3 Dano em escudos do boss e mecânicas")
line()
do
	local mech = R2.Mechanics
	local pool = 1 + mech.Shield + mech.Crystal * mech.Crystals
	header({ "Jogador", "O que fez", "d só com vida do boss", "d com escudo e mecânicas" })
	local hpOnly = { A = 0.6, B = 0.4, C = 0 }
	local full = { A = 0.6 / pool, B = (0.4 + mech.Shield) / pool, C = mech.Crystal * mech.Crystals / pool }
	row({ "A", "60% da vida", pct(hpOnly.A), pct(full.A) })
	row({ "B", `40% da vida + todo o escudo ({pct(mech.Shield, 0)} da vida)`, pct(hpOnly.B), pct(full.B) })
	row({ "C", `destruiu os {mech.Crystals} cristais ({pct(mech.Crystal, 0)} da vida cada)`, pct(hpOnly.C), pct(full.C) })
end
line()

---------------------------------------------------------------- 6. D10
line("## 6. D10: a normalização da MXP não duplica a F3-a")
line()
line(`Standard, perfil eficiente, τ {f(H.Tau, 1)}. **Proposto:** MXP por fato normalizada pela vida solo **com** o clamp do S2 (a vida que o boss realmente teria contra o jogador sozinho) × F3-a. **Duplicado:** normalizada pela vida solo **sem** o teto (cresce com P acima de C) × F3-a, como o texto da rodada 1 sugeria.`)
line()
header({ "Poder", "F3-a", "Vida solo com teto ÷ sem teto", "MXP/h sem F3-a", "MXP/h proposto", "MXP/h duplicado", "Duplicado ÷ proposto" })
do
	local k = cal.Standard
	for _, p in H.PowerSweep do
		local capped = (M.clamp(p, k.F, k.C) / k.R) ^ k.alpha
		local uncapped = (math.max(p, k.F) / k.R) ^ k.alpha
		local ratio = capped / uncapped
		local none = farm("Standard", profiles.efficient, p)
		local proposed = farm("Standard", profiles.efficient, p, H.Tau)
		local double = farm("Standard", profiles.efficient, p, H.Tau, ratio)
		row({ f(p, 1), f(proposed.factor), f(ratio), f(none.mxp, 0), f(proposed.mxp, 0), f(double.mxp, 0), f(double.mxp / proposed.mxp) })
	end
end
line()

---------------------------------------------------------------- 7. D11
line("## 7. D11: preços da variante C por faixa e variante H (bônus de moedas só para o host)")
line()
line(`Bônus de progressão derivado como na rodada 1 (margens 8/12/18%). **C2:** sem bônus de moedas; preço/uso = κ × margem × (tentativa₁ ÷ tentativa₀) × moedas de uma vitória de referência da categoria, κ = {f(R2.ModifierPriceKappa, 2)} (comparação κ = {f(R2.ModifierPriceKappaSweep[2], 2)}), mínimo {pct(H.MinPrice, 0)}. **H:** o bônus de progressão vale para todos os elegíveis; o bônus de moedas só para o host, com o preço da variante A. Grupo 4 = quatro revezando quem cria.`)
line()
local MOD_CATS = { "Standard", "Enhanced", "Ascended" }
local TIERS = { "Common", "Advanced", "Special" }
local function calibrate2(catId: string, tier: string, variant: string, kappa: number?): any
	local base = M.rates(H, cal[catId], H.Fight[catId], profiles.efficient, cal[catId].R, REF_DPS, SLOPE)
	local a = M.calibrateModifier(H, base, H.Fight[catId], profiles.efficient, tier, SLOPE, "A")
	if variant ~= "C2" then
		return { bonus = a.bonus, price = a.price, ratio = a.ratio }
	end
	local m = H.Modifiers[tier]
	return { bonus = a.bonus, price = math.max(H.MinPrice, (kappa or R2.ModifierPriceKappa) * m.margin * a.ratio), ratio = a.ratio }
end
header({ "Categoria", "Moedas/vitória", "Common: bônus, preço/uso (pacote de 5)", "Advanced: bônus, preço (pacote de 3)", "Special: bônus, preço (1)", "Preços com κ 0,5" })
for _, catId in MOD_CATS do
	local cpw = coinsPerWin(catById[catId])
	local cells = { catId, cpw }
	local alt = {}
	for _, tier in TIERS do
		local m = H.Modifiers[tier]
		local c2 = calibrate2(catId, tier, "C2")
		local c5 = calibrate2(catId, tier, "C2", R2.ModifierPriceKappaSweep[2])
		table.insert(cells, `+{pct(c2.bonus, 0)}, {f(c2.price * cpw, 1)} ({f(c2.price * cpw * m.uses, 0)})`)
		table.insert(alt, f(c5.price * cpw, 1))
	end
	table.insert(cells, table.concat(alt, " / "))
	row(cells)
end
line()
local function modRow2(catId: string, pid: string, tiers: { string }, variant: string, role: string, potion: number?, kappa: number?): any
	local prof = profiles[pid]
	local fight = H.Fight[catId]
	local base = M.rates(H, cal[catId], fight, prof, cal[catId].R, REF_DPS, SLOPE)
	local cb = {}
	for _, t in tiers do
		cb[t] = calibrate2(catId, t, variant, kappa)
	end
	local mod = M.modified(H, base, fight, prof, tiers, SLOPE, cb)
	local cpw = coinsPerWin(catById[catId])
	local pay, coinShare = 0, 0
	if role == "creator" then
		pay, coinShare = 1, if variant == "C2" then 0 else 1
	elseif role == "group4" then
		pay, coinShare = 0.25, if variant == "A" then 1 elseif variant == "H" then 0.25 else 0
	else
		pay, coinShare = 0, if variant == "A" then 1 else 0
	end
	local pot = potion or 0
	local coins0 = base.p * cpw * (1 + pot) / base.attempt
	local coins1 = (mod.p * cpw * (1 + pot + coinShare * mod.bonus) - pay * mod.price * cpw) / mod.attempt
	local prog = (mod.p * (1 + pot + mod.bonus) / mod.attempt) / (base.p * (1 + pot) / base.attempt)
	return { coins = coins1 / coins0, prog = prog, t = mod.tWin / base.tWin, coins0 = coins0 * 3600, coins1 = coins1 * 3600 }
end
header({ "Categoria", "Modificadores", "Perfil", "Duração", "Progressão (todos os elegíveis)", "C2 criador", "C2 grupo 4", "C2 participante", "H criador", "H grupo 4", "H participante", "A grupo 4 (rodada 1)" })
local packs = {
	Standard = { { "Common" }, { "Special" } },
	Enhanced = { { "Advanced", "Advanced" }, { "Special", "Advanced" } },
	Ascended = { { "Common", "Common", "Common" }, { "Advanced", "Advanced", "Advanced" }, { "Special", "Advanced", "Advanced" } },
}
for _, catId in MOD_CATS do
	for _, tiers in packs[catId] do
		for _, pid in { "casual", "efficient", "optimized" } do
			local c1, c4, cp = modRow2(catId, pid, tiers, "C2", "creator"), modRow2(catId, pid, tiers, "C2", "group4"), modRow2(catId, pid, tiers, "C2", "participant")
			local h1, h4, hp = modRow2(catId, pid, tiers, "H", "creator"), modRow2(catId, pid, tiers, "H", "group4"), modRow2(catId, pid, tiers, "H", "participant")
			local a4 = modRow2(catId, pid, tiers, "A", "group4")
			row({ catId, table.concat(tiers, "+"), pid, `×{f(c1.t)}`, `×{f(c1.prog)}`, `×{f(c1.coins)}`, `×{f(c4.coins)}`, `×{f(cp.coins)}`,
				`×{f(h1.coins)}`, `×{f(h4.coins)}`, `×{f(hp.coins)}`, `×{f(a4.coins)}` })
		end
	end
end
line()
do
	local plan = { Enhanced = { "Special", "Advanced" }, Ascended = { "Special", "Advanced", "Advanced" } }
	for _, case in { { "C2", R2.ModifierPriceKappa }, { "C2", R2.ModifierPriceKappaSweep[2] }, { "H", nil } } do
		local variant, kappa = case[1], case[2]
		local day0, day1, day4 = 0, 0, 0
		for catId, share in H.EndDay.mix do
			local hours = H.EndDay.hours * share
			if plan[catId] then
				local r1 = modRow2(catId, "optimized", plan[catId], variant, "creator", H.EndDay.potionBonus, kappa)
				local r4 = modRow2(catId, "optimized", plan[catId], variant, "group4", H.EndDay.potionBonus, kappa)
				day0 += r1.coins0 * hours
				day1 += r1.coins1 * hours
				day4 += r4.coins1 * hours
			else
				local g = farm(catId, profiles.optimized, pE).coins * (1 + H.EndDay.potionBonus) * hours
				day0 += g
				day1 += g
				day4 += g
			end
		end
		local label = if variant == "C2" then `C2 (κ {f(kappa :: number, 2)})` else "H"
		line(`- {label}, dia do End otimizado (5 h, todas as lutas de Enhanced/Ascended modificadas, poções médias): combate {f(day0, 0)} → {f(day1, 0)} solo ({pct(day1 / day0 - 1)}), {f(day4, 0)} em grupo de 4 ({pct(day4 / day0 - 1)}). Líquido da Fase 3 ({H.EndDay.net}) → {f(H.EndDay.net + day1 - day0, 0)} solo, {f(H.EndDay.net + day4 - day0, 0)} em grupo.`)
	end
end
do
	local tiers = { "Special", "Advanced", "Advanced" }
	local bonusSum = 0
	for _, t in tiers do
		bonusSum += calibrate2("Ascended", t, "C2").bonus
	end
	local health, uptime = 1, 1
	for _, t in tiers do
		health *= H.Modifiers[t].health
		uptime *= H.Modifiers[t].uptime
	end
	line(`- Iniciante elegível num Ascended com Special+Advanced+Advanced: XP por vitória = XP de referência do Standard × (1 + 0,15 + {f(bonusSum, 2)}) = {f(REF_XP.Standard * (1 + OA.Bonus + bonusSum), 0)} (sem modificadores: {f(REF_XP.Standard * (1 + OA.Bonus), 0)}); a luta dura ×{f(health / uptime)}. O bônus soma com o de acesso e com as poções (aditivo).`)
end
line()

---------------------------------------------------------------- 8. D13
line("## 8. D13: moedas/h × 24 e a tabela de bots")
line()
line("A tabela da rodada 1 usou **perfis diferentes** nas duas colunas. Moedas/h = jogador eficiente (tempo fixo de 60 s por tentativa no Standard, velocidade e taxa de vitória de referência). Bot = perfil otimizado com piora de execução: tempo fixo ×0,6 (36 s: reinvoca na hora, sem pausa nem deslocamento perdido), luta ×0,96 do eficiente (otimizado 0,8 × 1,2) e p −0,05 em relação ao eficiente (otimizado +0,10, −0,15). Nada de fonte extra: a diferença é só o ritmo.")
line()
header({ "Poder", "Eficiente: moedas/h", "× 24", "Eficiente: tentativas/h", "Bot: moedas/h", "Bot × 24 (tabela da rodada 1)", "Bot: tentativas/h", "Bot ÷ eficiente" })
do
	local bot = { id = "bot", p = profiles.optimized.p - 0.15, win = profiles.optimized.win * 1.2, fixed = profiles.optimized.fixed }
	for _, p in H.PowerSweep do
		local e, b = farm("Standard", profiles.efficient, p), farm("Standard", bot, p)
		row({ f(p, 1), f(e.coins, 0), f(e.coins * 24, 0), f(3600 / e.r.attempt, 1), f(b.coins, 0), f(b.coins * 24, 0), f(3600 / b.r.attempt, 1), f(b.coins / e.coins) })
	end
end
line()
line("Com poder alto a luta fica curta e o tempo fixo domina a tentativa; por isso a vantagem do bot cresce com o poder.")

print(table.concat(out, "\n"))
