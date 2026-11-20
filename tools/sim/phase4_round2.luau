-- Phase 4, round 2: the owner's decisions of 2026-11-20 applied to the planning
-- simulation. Reuses phase4_model.luau and phase4_params.luau (Round2 block).
-- Sections: K on a fixed reference health (D3), uniform raw boss damage
-- (D5/N2, the per-target factor was rejected), late activation (D6), rewards above one's access level (D6), support
-- credit and healing loops (D8/D9), MXP normalisation and F3-a (D10), modifier
-- prices and the host-only coin variant (D11), bots (D13). Round 3 (sections
-- 9-15): N1 light compositions, E3 effort path, N7 credit budget, N6 strong
-- groups, N4 MXP cap above access, N8 integer prices, D7 MagmaHeart Earth/Lava.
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

---------------------------------------------------------------- 2. D5 / N2
line("## 2. D5/N2: dano bruto uniforme (REGRA)")
line()
line(`O fator por alvo e o β foram **rejeitados** (REGRA I12, contrato seção 5.1). O mesmo golpe tem o mesmo dano bruto para todos os alvos nas mesmas condições; a defesa (vida, DR, barreiras, autocura) só reduz o dano **efetivo** de quem a tem; nenhum componente defensivo, individual ou do grupo, entra no dano do boss. O poder defensivo fica só para análise de sobrevivência e balanceamento. Modelo de exposição da rodada 1: pressão {f(H.Pressure)} × dano dos itens × Kd × g(N), esquiva eficiente {pct(H.Dodge.efficient, 0)}; Kd calibrado para o jogador de referência solo ter exposição {f(H.ReferenceExposure)}. Em grupo, a pressão se divide entre os N alvos. X = dano recebido na luta ÷ vida disponível (sem cura de aliados).`)
line()
local function kdOf(catId: string): number
	local k, c = cal[catId], catById[catId]
	local refStats, refPow = statsOf[c.ref], power[c.ref]
	local avail = refStats.MaxHealth + (refStats.HealthRegen * refStats.MaxHealth + refPow.healSelf) * k.tMid
	return H.ReferenceExposure * avail / ((1 - refStats.DamageReduction) * k.tMid * H.Pressure * itemsDamage(c.items) * (1 - H.Dodge.efficient))
end
local function sustainOf(buildId: string, healIn: number?): number
	local s, pw = statsOf[buildId], power[buildId]
	return s.HealthRegen * s.MaxHealth + pw.healSelf + (healIn or 0)
end
-- Raw damage per second of boss pressure: items x Kd x g(N). It never reads the target.
local function rawPressure(catId: string, n: number): number
	return H.Pressure * itemsDamage(catById[catId].items) * kdOf(catId) * M.groupDamage(H, n, H.Weight)
end
local function incoming(catId: string, buildId: string, n: number): number
	return rawPressure(catId, n) / n * (1 - H.Dodge.efficient) * (1 - statsOf[buildId].DamageReduction)
end
local function survival(catId: string, buildId: string, n: number): number
	local net = incoming(catId, buildId, n) - sustainOf(buildId)
	return if net > 0 then statsOf[buildId].MaxHealth / net else math.huge
end
local function exposureX(catId: string, buildId: string, n: number, t: number): number
	return incoming(catId, buildId, n) * t / (statsOf[buildId].MaxHealth + sustainOf(buildId) * t)
end
local function secs(x: number): string
	return if x == math.huge then "∞" else f(x, 0)
end
header({ "Build", "Categoria", "Defesa ÷ ref. (análise)", "Dano bruto ÷ ref.", "DR", "X", "Morre sem cura em (s)" })
for _, case in { { "EarlyReady", "Standard" }, { "Tank", "Standard" }, { "EndReady", "Ascended" }, { "Glass", "Ascended" }, { "Tank", "Ascended" }, { "Healer", "Ascended" }, { "Turtle", "Ascended" }, { "EndMax", "Ascended" } } do
	local b, catId = case[1], case[2]
	local t = M.fightTime(cal[catId], { { power = power[b].offense } }, REF_DPS, H.Weight, "S2")
	local rd = power[catById[catId].ref].defense
	row({ b, catId, f(power[b].defense / rd), f(rawPressure(catId, 1) / rawPressure(catId, 1)), pct(statsOf[b].DamageReduction, 0),
		f(exposureX(catId, b, 1, t)), secs(survival(catId, b, 1)) })
end
line()
line("Grupos no Ascended (pressão dividida entre os alvos, sem cura):")
line()
header({ "Grupo", "Luta (s)", "Jogador", "Dano bruto/s do golpe (igual para todos)", "X", "Dano recebido do grupo", "Cura do Healer cobre" })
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
	local need = 0
	for _, id in group.ids do
		need += incoming("Ascended", id, n) * t
	end
	local healer = if table.find(group.ids, "Healer") then power.Healer.healAlly * t else 0
	local seen = {}
	for _, id in group.ids do
		if not seen[id] then
			seen[id] = true
			row({ group.label, f(t, 0), id, f(rawPressure("Ascended", n), 1), f(exposureX("Ascended", id, n, t)), f(need, 0),
				if healer > 0 then pct(healer / need, 0) else "—" })
		end
	end
end
line()
line("- Dobrar a vida efetiva dobra a sobrevivência (×2,00): o investimento em defesa rende vantagem integral, sem compensação no dano do boss.")
line("- Verificação: o dano bruto depende só dos itens, de Kd e de g(N) (quantidade de participantes contabilizados). Trocar o Tank por um Glass no mesmo grupo não muda o dano bruto do golpe; muda só o dano efetivo de quem recebe.")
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
		perWin = perWin, perLoss = perLoss,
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
local intPriceOf: (string, string) -> (number, number) -- defined in section 14
local function calibrate2(catId: string, tier: string, variant: string, kappa: number?): any
	local base = M.rates(H, cal[catId], H.Fight[catId], profiles.efficient, cal[catId].R, REF_DPS, SLOPE)
	local a = M.calibrateModifier(H, base, H.Fight[catId], profiles.efficient, tier, SLOPE, "A")
	if variant == "C2i" then
		return { bonus = a.bonus, price = intPriceOf(catId, tier) / coinsPerWin(catById[catId]), ratio = a.ratio }
	end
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
		pay, coinShare = 1, if variant == "C2" or variant == "C2i" then 0 else 1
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

---------------------------------------------------------------- round 3
local R3 = H.Round3
line("---")
line()
line("# Rodada 3: validações pedidas na aprovação de N1–N9 (2026-11-20)")
line()

---------------------------------------------------------------- 9. N1
local XH = R3.XpHealth
local function xpFactor(health: number, href: number): number
	return M.clamp(health / href, XH.Min, XH.Max)
end
local function compRates(catId: string, health: number): any
	local k = table.clone(cal[catId])
	k.itemsHealth = health
	return M.rates(H, k, H.Fight[catId], profiles.efficient, cal[catId].R, REF_DPS, SLOPE)
end
line("## 9. N1: XP × vida intrínseca dos itens (validação contra composições leves)")
line()
line(`Fator = clamp(H_itens ÷ H_ref_c, {f(XH.Min, 2)}, {f(XH.Max, 2)}) sobre o XP por vitória (aprovado; limites provisórios). Perfil eficiente, jogador de referência da categoria. As moedas já seguem a vida pelo \`PerHealth\` e não recebem o fator. Vitórias/h também medem drops/h (chance e pity por vitória não mudam).`)
line()
header({ "Categoria", "Composição", "Vida dos itens", "Fator", "Luta (s)", "Vitórias/h", "XP/h sem fator", "XP/h com fator", "XP/h ÷ referência (com fator)" })
local scan = {}
for _, catId in OA.Order do
	local c = catById[catId]
	local href = cal[catId].itemsHealth
	local refR = compRates(catId, href)
	for _, case in { { "mais leve", lightest }, { "mais leve com 3 itens", lightest3 }, { "referência", { health = href } }, { "mais pesada", heaviest } } do
		local r = compRates(catId, case[2].health)
		local fac = xpFactor(case[2].health, href)
		row({ catId, case[1], case[2].health, f(fac), f(r.tWin, 0), f(r.winsPerHour, 1), f(r.winsPerHour * xpPerWin(c), 0),
			f(r.winsPerHour * xpPerWin(c) * fac, 0), f(r.winsPerHour * fac / refR.winsPerHour) })
	end
	local s = { lo = math.huge, hi = 0, lo0 = math.huge, hi0 = 0, clampedLow = 0 }
	for _, combo in combos do
		local ratio0 = compRates(catId, combo.health).winsPerHour / refR.winsPerHour
		local ratio = ratio0 * xpFactor(combo.health, href)
		s.lo, s.hi = math.min(s.lo, ratio), math.max(s.hi, ratio)
		s.lo0, s.hi0 = math.min(s.lo0, ratio0), math.max(s.hi0, ratio0)
		if combo.health / href < XH.Min then
			s.clampedLow += 1
		end
	end
	scan[catId] = s
end
line()
line(`Todas as {#combos} composições válidas (XP/h ÷ composição de referência, mesmo jogador):`)
line()
header({ "Categoria", "Sem fator: mín – máx", "Com fator: mín – máx", "Composições abaixo do limite inferior" })
for _, catId in OA.Order do
	local s = scan[catId]
	row({ catId, `{f(s.lo0)} – {f(s.hi0)}`, `{f(s.lo)} – {f(s.hi)}`, s.clampedLow })
end
line()
line("Acima do acesso a recompensa é a referência fixa da categoria acessível (R1), e uma composição leve encurta a luta. Proposta: aplicar também `min(1, fator)` ao XP e às moedas de quem está acima do acesso (só reduz; nunca infla a referência):")
line()
header({ "Early preparado + 4 End (Ascended)", "Luta (s)", "Vitórias/h", "XP/h sem fator", "XP/h com min(1, fator)", "Moedas/h sem fator", "Moedas/h com min(1, fator)" })
do
	local saved = cal.Ascended
	for _, case in { { "composição de referência", saved.itemsHealth }, { "composição mais leve", lightest.health } } do
		local k = table.clone(saved)
		k.itemsHealth = case[2]
		cal.Ascended = k
		local r = participate("Ascended", { pE, pE, pE, pE }, pEarly, profiles.efficient, "Standard", OA.Bonus)
		cal.Ascended = saved
		local fac = math.min(1, xpFactor(case[2], saved.itemsHealth))
		row({ case[1], f(r.tWin, 0), f(r.wins, 1), f(r.xp, 0), f(r.xp * fac, 0), f(r.coins, 0), f(r.coins * fac, 0) })
	end
end
line()

---------------------------------------------------------------- 10. E3 effort path
local EF = R3.Effort
line("## 10. E3: caminho por esforço para iniciantes em grupos muito fortes")
line()
line("O caminho por parte (S ≥ θ(N)) não muda. Três métricas para o caminho por esforço:")
line()
line(`- **Atual:** Ŝ = S × vida do encontro ÷ vida solo do próprio jogador **na categoria do boss** (com o piso F dela) ≥ {f(C.Nu, 2)} e S ≥ θ_min ({pct(C.ThetaMin, 1)}).`)
line("- **Ŝ acessível:** a mesma conta, com a vida solo na **categoria acessível** (a mesma referência da MXP e da recompensa).")
line(`- **π (proposta):** desempenho = (vida removida ÷ tempo vivo na arena desde a admissão) ÷ (DPS de referência × poder ofensivo do snapshot × uptime da categoria do boss) ≥ {f(EF.Pi, 2)}; mais vida removida ≥ {pct(EF.MinOwnBoss, 0)} do boss solo acessível do próprio jogador, tempo vivo na arena ≥ {pct(EF.MinAlive, 0)} do tempo desde a admissão e **atividade** ≥ {pct(EF.MinActive, 0)} do tempo vivo (um segundo é ativo se houve ação efetiva do jogador nos {EF.ActiveWindow} s anteriores: golpe, skill, cura, buff/debuff aplicado; a duração de um buff não conta). Sem θ_min. Na simulação a atividade é uma hipótese por comportamento.`)
line()
local function effortEval(catId: string, hosts: { number }, me: number, accCat: string, perf: number, alive: number?, activity: number?): any
	local k = cal[catId]
	local all = table.clone(hosts)
	table.insert(all, me)
	local players = {}
	for _, p in all do
		table.insert(players, { power = p })
	end
	local t = M.fightTime(k, players, REF_DPS, H.Weight, "S2")
	local others = 0
	for _, q in hosts do
		others += q
	end
	local share = me * perf / (others + me * perf)
	local theta = math.min(C.ThetaMax, C.Lambda / #all)
	local okShare = share >= theta
	local cur = eligibility(k, all, #all, share)
	local ka = cal[accCat]
	local hSolo = ka.itemsHealth * ka.K * (M.clamp(me, ka.F, ka.C) / ka.R) ^ ka.alpha
	local removed = share * groupHealth(k, all)
	local sAcc = removed / hSolo
	local aliveFrac = alive or 1
	local pi = (removed / (t * aliveFrac)) / (REF_DPS * me * k.uptime)
	return {
		t = t, share = share, theta = theta, cur = cur, sAcc = sAcc, pi = pi,
		okAcc = okShare or (sAcc >= C.Nu and share >= C.ThetaMin),
		okPi = okShare or (pi >= EF.Pi and sAcc >= EF.MinOwnBoss and aliveFrac >= EF.MinAlive and (activity or 1) >= EF.MinActive),
	}
end
local function needed(catId: string, hosts: { number }, me: number, accCat: string, key: string): number
	local lo, hi = 0.005, 20
	if effortEval(catId, hosts, me, accCat, lo)[key] then
		return lo
	end
	if not effortEval(catId, hosts, me, accCat, hi)[key] then
		return math.huge
	end
	for _ = 1, 40 do
		local mid = (lo + hi) / 2
		if effortEval(catId, hosts, me, accCat, mid)[key] then
			hi = mid
		else
			lo = mid
		end
	end
	return hi
end
local function nf(x: number): string
	return if x == math.huge then "nunca" else `×{f(x)}`
end
local function many2(count: number, p: number): { number }
	local list = {}
	for _ = 1, count do
		table.insert(list, p)
	end
	return list
end
local strong = {
	{ label = "1 End preparado + iniciante", cat = "Ascended", hosts = { pE } },
	{ label = "4 End preparados + iniciante", cat = "Ascended", hosts = many2(4, pE) },
	{ label = "2 End máximos + iniciante", cat = "Ascended", hosts = many2(2, pMax) },
	{ label = "4 End máximos + iniciante", cat = "Ascended", hosts = many2(4, pMax) },
	{ label = "19 End máximos + iniciante (extremo)", cat = "Ascended", hosts = many2(19, pMax) },
	{ label = "1 Mid preparado + iniciante (Enhanced)", cat = "Enhanced", hosts = { pM } },
}
line("Desempenho mínimo para ser elegível (1 = o dano esperado de um jogador desse poder; iniciante de poder 1,00 vivo o tempo todo):")
line()
header({ "Situação", "Luta (s)", "θ(N)", "S com desempenho 1", "Atual", "Ŝ acessível", "π" })
for _, sit in strong do
	local e = effortEval(sit.cat, sit.hosts, 1, "Standard", 1)
	row({ sit.label, f(e.t, 0), pct(e.theta, 2), pct(e.share, 2), nf(needed(sit.cat, sit.hosts, 1, "Standard", "cur")),
		nf(needed(sit.cat, sit.hosts, 1, "Standard", "okAcc")), nf(needed(sit.cat, sit.hosts, 1, "Standard", "okPi")) })
end
line()
line("Carry passivo e casos de borda (4 End máximos + iniciante 1,00):")
line()
header({ "Comportamento do iniciante", "Atividade (hipótese)", "S", "Ŝ acessível", "π", "Atual", "Ŝ acessível", "π" })
for _, case in {
	{ "1 golpe e parado (desempenho 0,02)", 0.02, 1, 0.04 },
	{ "golpes ocasionais (0,1)", 0.1, 1, 0.2 },
	{ "metade do tempo parado (0,25)", 0.25, 1, 0.5 },
	{ "esforço parcial (0,4)", 0.4, 1, 0.8 },
	{ "esforço real (0,6)", 0.6, 1, 1 },
	{ "esforço pleno (1,0)", 1, 1, 1 },
	{ "morreu aos 30% e não voltou (pleno enquanto vivo)", 0.3, 0.3, 1 },
	{ "morreu e voltou (vivo 70%, pleno enquanto vivo)", 0.7, 0.7, 1 },
} do
	local e = effortEval("Ascended", many2(4, pMax), 1, "Standard", case[2], case[3], case[4])
	row({ case[1], pct(case[4], 0), pct(e.share, 2), f(e.sAcc), f(e.pi), yes(e.cur), yes(e.okAcc), yes(e.okPi) })
end
line()

---------------------------------------------------------------- 11. N7 budget
local HB = R3.HealBudget
line("## 11. N7: orçamento de crédito de mitigação por aliado e encontro")
line()
line(`Crédito por aliado b (seção 5.2, η {f(SP.Excess, 2)}), limitado a um orçamento **fixo** B_b = {f(HB.Slack, 1)} × e × T_ref, definido na escala do encontro: e = necessidade esperada por participante por segundo (dano bruto do boss ÷ N × (1 − esquiva de referência)) e T_ref = duração esperada do encontro (vida do encontro ÷ DPS de referência do grupo pelo snapshot). O orçamento não cresce com a duração real. A cura real nunca é limitada: só o crédito (E3, relatório e MXP de suporte). Unidade: necessidade esperada de um aliado em T_ref = 1; 3 aliados + curador puro.`)
line()
header({ "Cenário", "T ÷ T_ref", "Cura efetiva total", "Crédito sem orçamento", "Crédito com orçamento", "m sem orçamento", "m com orçamento", "MXP de cura ÷ luta normal: sem / com" })
local function budgetRow(label: string, x: number, allies: { any })
	local sumH, sumE, cr0, cr1, den, base = 0, 0, 0, 0, 0, 0
	for _, a in allies do
		local E, R, Hh = a.E * x, a.R * x, a.H * x
		sumH += Hh
		sumE += E
		local c = math.min(Hh, E) + SP.Excess * math.max(0, Hh - E)
		cr0 += c
		cr1 += math.min(c, HB.Slack * a.E)
		den += math.min(R, E) + SP.Excess * math.max(0, R - E)
		base += math.min(a.H, a.E) + SP.Excess * math.max(0, a.H - a.E)
	end
	local d = math.max(den, sumE)
	row({ label, f(x, 1), f(sumH, 2), f(cr0, 2), f(cr1, 2), pct(cr0 / d), pct(cr1 / d), `{f(cr0 / base)} / {f(cr1 / base)}` })
end
local legit = { { E = 1, R = 1, H = 0.9 }, { E = 1, R = 1, H = 0.9 }, { E = 1, R = 1, H = 0.9 } }
local clumsy = { { E = 1, R = 2, H = 1.8 }, { E = 1, R = 1, H = 0.9 }, { E = 1, R = 1, H = 0.9 } }
local cycle = { { E = 1, R = 2, H = 1.9 }, { E = 1, R = 0.1, H = 0.05 }, { E = 1, R = 0.1, H = 0.05 } }
budgetRow("Luta normal, curador legítimo", 1, legit)
budgetRow("Luta normal, um aliado desajeitado (R 2)", 1, clumsy)
budgetRow("Luta longa por mortes", 1.5, legit)
budgetRow("No limite do orçamento", 2, legit)
budgetRow("Prolongamento artificial", 3, legit)
budgetRow("Prolongamento extremo", 5, legit)
budgetRow("Ciclo, luta normal", 1, cycle)
budgetRow("Ciclo + prolongamento", 3, cycle)
budgetRow("Ciclo + prolongamento extremo", 5, cycle)
line()

---------------------------------------------------------------- 12. N6 strong groups
line("## 12. N6: abuso de crédito de suporte em grupos extremamente fortes")
line()
line(`Crédito recomendado (seção 5.1: só efeitos aplicados por ação, sem o próprio autor, sem piso e sem normalização). Caminho por parte (S ≥ θ) e caminho por esforço π da seção 10 contando a vida removida **mais** o crédito de buff/debuff (as duas em vida do boss). Duração da luta pelo S2, com o autor contado na escala. Valor por hora, se elegível: recompensa da categoria acessível (+{pct(OA.Bonus, 0)} acima do acesso), perfil eficiente, comparado com o próprio farm (Standard para nível < 30, Ascended para nível 60).`)
line()
header({ "Cenário", "Luta (s)", "Uptime do buff", "Atividade (hipótese)", "Crédito", "S", "θ", "E3 por parte", "π com crédito", "E3 com π (dano + crédito)", "Moedas/h do autor se elegível (÷ próprio)", "XP/h (÷ próprio)" })
local function strongRow(label: string, catId: string, hosts: { number }, authorP: number, authorPerf: number, m: number, uptime: any, accCat: string, activity: number)
	local k = cal[catId]
	local all = table.clone(hosts)
	table.insert(all, authorP)
	local players = {}
	for _, p in all do
		table.insert(players, { power = p })
	end
	local t = M.fightTime(k, players, REF_DPS, H.Weight, "S2")
	local u = if type(uptime) == "number" then uptime else math.min(1, uptime.uses * uptime.dur / t)
	local others = 0
	for _, q in hosts do
		others += q
	end
	local mine = authorP * authorPerf
	local total = others * (1 + m * u) + mine
	local credit = others * m * u / total
	local s = mine / total + credit
	local theta = math.min(C.ThetaMax, C.Lambda / #all)
	local okShare = s >= theta
	local ka = cal[accCat]
	local hSolo = ka.itemsHealth * ka.K * (M.clamp(authorP, ka.F, ka.C) / ka.R) ^ ka.alpha
	local removed = s * groupHealth(k, all)
	local pi = removed / (t * REF_DPS * authorP * k.uptime)
	local okPi = okShare or (pi >= EF.Pi and removed >= EF.MinOwnBoss * hSolo and activity >= EF.MinActive)
	local ok = okPi
	local fight = H.Fight[catId]
	local prof = profiles.efficient
	local p = M.clamp(fight.p + prof.p + SLOPE * math.log(k.tMid / t), 0.05, 0.98)
	local attempt = p * t * prof.win + (1 - p) * fight.loss + fight.fixed * prof.fixed
	local wins = 3600 * p / attempt
	local bonus = if accCat == catId then 0 else OA.Bonus
	local coins = if ok then wins * REF_COINS[accCat] * (1 + bonus) else 0
	local xp = if ok then wins * REF_XP[accCat] * (1 + bonus) else 0
	local own = ownFarm(accCat, prof, if accCat == "Standard" then 1 else pE)
	row({ label, f(t, 0), pct(u, 0), pct(activity, 0), pct(credit, 2), pct(s, 2), pct(theta, 2), yes(okShare), f(pi), yes(okPi), `{f(coins, 0)} ({f(coins / own.coins)})`, `{f(xp, 0)} ({f(xp / own.xp)})` })
end
strongRow("Iniciante: um uso de +5% (8 s) em 4 End máximos, sem dano", "Ascended", many2(4, pMax), 1, 0, 0.05, { uses = 1, dur = 8 }, "Standard", 0.04)
strongRow("Iniciante: três usos de +10% (8 s) em 4 End máximos, sem dano", "Ascended", many2(4, pMax), 1, 0, 0.10, { uses = 3, dur = 8 }, "Standard", 0.11)
strongRow("Iniciante: +5% sustentado (90%, reaplicado a cada 8 s), sem dano, 4 End máximos", "Ascended", many2(4, pMax), 1, 0, 0.05, 0.9, "Standard", 0.6)
strongRow("Iniciante: +5% sustentado, sem dano, 19 End máximos", "Ascended", many2(19, pMax), 1, 0, 0.05, 0.9, "Standard", 0.6)
strongRow("Iniciante: +2% sustentado, sem dano, 19 End máximos", "Ascended", many2(19, pMax), 1, 0, 0.02, 0.9, "Standard", 0.6)
strongRow("Iniciante: +5% sustentado e atacando 30%, 4 End máximos", "Ascended", many2(4, pMax), 1, 0.3, 0.05, 0.9, "Standard", 1)
strongRow("End máximo só buffando +5% (90%) em 3 End máximos (nível 60)", "Ascended", many2(3, pMax), pMax, 0, 0.05, 0.9, "Ascended", 0.6)
line()

---------------------------------------------------------------- 13. N4 MXP cap
line("## 13. N4: MXP por ação efetiva acima do acesso (sem F3-a duplicada, sem ganho excessivo)")
line()
line(`MXP por fato, normalizada pela vida solo **com teto** da categoria acessível (seção 6), F3-a aplicada uma vez, independente da elegibilidade (o bônus de +{pct(OA.Bonus, 0)} só com E3). Teto proposto por encontro, só acima do acesso: MXP do encontro ≤ (1 + {pct(OA.Bonus, 0)}) × MXP por segundo de luta do próprio jogador contra o boss solo de referência da categoria acessível × duração da luta.`)
line()
header({ "Iniciante", "Situação", "E3", "MXP/h sem teto", "÷ próprio", "MXP/h com teto", "÷ próprio" })
do
	local sits = table.clone(situations)
	table.insert(sits, { label = "4 End máximos + iniciante", cat = "Ascended", hosts = many2(4, pMax) })
	for _, nb in newbies do
		local own = ownFarm("Standard", profiles.efficient, nb.power)
		local rateWin = mxpPerFight(catById.Standard, true, 1) / own.tWin
		local rateLoss = mxpPerFight(catById.Standard, false, 1) / H.Fight.Standard.loss
		for _, sit in sits do
			local r = participate(sit.cat, sit.hosts, nb.power, profiles.efficient, "Standard", OA.Bonus)
			local capW = (1 + OA.Bonus) * rateWin * r.tWin
			local capL = (1 + OA.Bonus) * rateLoss * H.Fight[sit.cat].loss
			local capped = 3600 * (r.p * math.min(r.perWin, capW) + (1 - r.p) * math.min(r.perLoss, capL)) / r.attempt
			row({ nb.label, sit.label, yes(r.ok), f(r.mxp, 0), f(r.mxp / own.mxp), f(capped, 0), f(capped / own.mxp) })
		end
	end
end
line()

---------------------------------------------------------------- 14. N8 integer prices
line("## 14. N8: C2 com preços inteiros por categoria e dificuldade")
line()
function intPriceOf(catId: string, tier: string): (number, number)
	local cpw = coinsPerWin(catById[catId])
	local raw = calibrate2(catId, tier, "C2").price * cpw
	local mins = R3.IntegerPriceMin[catId]
	local min = if mins then mins[table.find(TIERS, tier) :: number] else 1
	return math.max(min, math.ceil(raw - 1e-9)), raw
end
line(`Preço inteiro por uso = max(mínimo da categoria, arredondamento para cima do preço C2, κ {f(R2.ModifierPriceKappa, 2)}). Mínimos do Standard: {table.concat(R3.IntegerPriceMin.Standard, " / ")}. Pacotes: Common {H.Modifiers.Common.uses} usos, Advanced {H.Modifiers.Advanced.uses}, Special {H.Modifiers.Special.uses}. Os modificadores não dão moedas (C2 aprovada).`)
line()
header({ "Categoria", "Dificuldade", "Bônus de XP/MXP/drops (elegíveis)", "Preço pela fórmula", "Preço inteiro por uso", "Pacote", "Preço ÷ moedas de uma vitória de referência" })
for _, catId in MOD_CATS do
	local cpw = coinsPerWin(catById[catId])
	for _, tier in TIERS do
		local p, raw = intPriceOf(catId, tier)
		row({ catId, tier, `+{pct(calibrate2(catId, tier, "C2").bonus, 0)}`, f(raw, 1), p, `{H.Modifiers[tier].uses} × {p} = {H.Modifiers[tier].uses * p}`, pct(p / cpw) })
	end
end
line()
header({ "Categoria", "Modificadores", "Duração", "Progressão", "Criador: fórmula → inteiro", "Grupo 4: fórmula → inteiro" })
for _, catId in MOD_CATS do
	for _, tiers in packs[catId] do
		local a1, b1 = modRow2(catId, "efficient", tiers, "C2", "creator"), modRow2(catId, "efficient", tiers, "C2i", "creator")
		local a4, b4 = modRow2(catId, "efficient", tiers, "C2", "group4"), modRow2(catId, "efficient", tiers, "C2i", "group4")
		row({ catId, table.concat(tiers, "+"), `×{f(a1.t)}`, `×{f(a1.prog)}`, `×{f(a1.coins)} → ×{f(b1.coins)}`, `×{f(a4.coins)} → ×{f(b4.coins)}` })
	end
end
line()

---------------------------------------------------------------- 15. D7
line("## 15. D7: MagmaHeart e MagmaEruption como Earth/Lava (drops e diária de Earth)")
line()
line(`Contagem sobre as {#combos} composições válidas: em quantas cada drop é candidato (sem considerar posse) e quantas contam para a diária "derrotar boss de Earth". Os ids, o visual e os dados salvos não mudam (contrato, seção 9).`)
line()
local DROP_ORDER = { "ShadowFang", "MagmaHeart", "StormCrown" }
local function elementSet(ids: { string }, earth: boolean): { [string]: boolean }
	local set = {}
	for _, id in ids do
		local e = rt.Items[id].element
		if earth and id == "MagmaHeart" then
			e = "Earth"
		end
		set[e] = true
	end
	return set
end
local function countFor(earth: boolean, rules: any, lavaAsFire: boolean, legacyDrops: boolean?): ({ [string]: number }, number)
	local counts = { ShadowFang = 0, MagmaHeart = 0, StormCrown = 0 }
	local daily = 0
	for _, combo in combos do
		local set = elementSet(combo.ids, earth)
		local dropSet = if legacyDrops then elementSet(combo.ids, false) else table.clone(set)
		if lavaAsFire and table.find(combo.ids, "MagmaHeart") then
			dropSet.Fire = true
		end
		for _, id in DROP_ORDER do
			local rule = rules[id]
			if #combo.ids >= rule.minItems then
				for _, e in rule.elements do
					if dropSet[e] then
						counts[id] += 1
						break
					end
				end
			end
		end
		if set.Earth then
			daily += 1
		end
	end
	return counts, daily
end
local drops = rt.Reward.Drops
local fireEarth = table.clone(drops)
fireEarth.MagmaHeart = { elements = { "Fire", "Earth" }, minItems = drops.MagmaHeart.minItems }
header({ "Regra", "ShadowFang", "MagmaHeart", "StormCrown", "Diária de Earth" })
for _, case in {
	{ "Hoje (MagmaHeart = Fire)", false, drops, false },
	{ "Earth/Lava, regras atuais", true, drops, false },
	{ "Earth/Lava, MagmaHeart cai de Fire ou Earth", true, fireEarth, false },
	{ "Earth/Lava, Lava conta como Fire e como Earth nos drops", true, drops, true },
	{ "Earth/Lava, drops leem a Lava como Fire (sem mudança nos drops)", true, drops, false, true },
} do
	local counts, daily = countFor(case[2], case[3], case[4], case[5])
	row({ case[1], counts.ShadowFang, counts.MagmaHeart, counts.StormCrown, daily })
end
line()

print(table.concat(out, "\n"))
