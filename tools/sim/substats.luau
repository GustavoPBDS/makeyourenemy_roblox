-- Stage E (Game Design V2, Phase 1): balance simulation of substats, collection
-- milestones, projected Mastery and HYPOTHETICAL alternatives (share/milestone
-- variants, Passive Loadout). Outside src/ and Rojo; changes no value.
--
-- Run from the project root:
--   .tools\lune\lune.exe run tools/sim/substats [seed] [--quick] [--out <file.md>]
--
-- Every substat value, odd, quality range, share and milestone step comes from
-- the runtime (Config/Substats), rolls from server/Progression/SubstatRoller,
-- modifiers from server/Progression/SubstatMath, final stats from
-- server/Progression/StatFormulas and Config/PlayerStats, active slots by level
-- from Config/GameConfig: all loaded through the test harness, as the tests do.
-- tests/specs/Simulation.spec.luau checks that tools/sim/model.luau gives the
-- stats the running game gives. Hypotheses: tools/sim/params.luau.
local fs = require("@lune/fs")
local process = require("@lune/process")

local Model = require("./model")
local P = require("./params")

local seed, quick, out = 20261118, false, nil
do
	local index = 1
	while index <= #process.args do
		local arg = process.args[index]
		if arg == "--quick" then
			quick = true
		elseif arg == "--out" then
			index += 1
			out = process.args[index]
		elseif tonumber(arg) then
			seed = tonumber(arg) :: number
		end
		index += 1
	end
end
local PLAYERS = if quick then 40 else P.Players

local L = require("./lab")(seed, PLAYERS)
local rt, rawRt, ORDER, LIMITS, WATCHED, COSTS, SOURCES, DIST, cache, collectionOf, evaluate, run, with, pct, num, gain, show, SHORT, GOAL, statRow, STAT_HEAD, STAT_ALIGN, shares =
	L.rt, L.rawRt, L.ORDER, L.LIMITS, L.WATCHED, L.COSTS, L.SOURCES, L.DIST, L.cache, L.collectionOf, L.evaluate, L.run, L.with, L.pct, L.num, L.gain, L.show, L.SHORT, L.GOAL, L.statRow, L.STAT_HEAD, L.STAT_ALIGN, L.shares

local lines = {}
local function say(text: string?)
	table.insert(lines, text or "")
end

---------------------------------------------------------------- report
local started = os.clock()
local cfg = rt.Config
say("# Simulação de balanceamento V2, Fase 1, sobre o runtime integrado")
say()
say(`Gerado por \`tools/sim/substats.luau\`, semente {seed}, {PLAYERS} jogadores simulados por cenário{if quick then " (modo --quick)" else ""}.`)
say("**Nenhum valor de balanceamento foi alterado.** Recomendações são PROPOSTAS para o dono.")
say()
say("## Conferência: o que é runtime e o que é hipótese")
say("**Confirmado pelo runtime** (módulos reais carregados pelo harness, sem cópia de valores):")
say(`- sorteio: \`server/Progression/SubstatRoller\` (regra v{cfg.RuleVersion}); valores, chances, qualidade {cfg.Quality.Min}–{cfg.Quality.Max}, parcela passiva {pct(cfg.PassiveShare, 0)} (ativas 100%, demais 0%), marcos decrescentes \`MilestoneReturns\` e marco a cada {cfg.MilestoneStep}: \`Config/Substats\`;`)
say("- modificadores de rolagem e de marcos: `server/Progression/SubstatMath`; atributos finais, dano esperado, EHP e limites: `server/Progression/StatFormulas` + `Config/PlayerStats`; slots por nível: `GameConfig.Skills.SlotLevels` e `PassiveSlotLevels`;")
say("- `tests/specs/Simulation.spec.luau` (no `check`) confere que o modelo dá os mesmos atributos que o jogo rodando, com skills, rolagens e loadout reais.")
say()
say("**Hipotético** (nada disso é decisão nem existe no jogo):")
say("- distribuições de raridade e as 6 iniciais Common; Mastery (projeção do V2 §7, mesmo nível nos seis elementos);")
say("- os cenários A–E de parcela/marcos e o Passive Loadout (limites, desbloqueio por nível, 0% para as demais);")
say("- o comportamento do jogador: escolha aleatória, por potência geral (soma em unidades da base Common) ou otimizada por uma heurística de gradiente em duas passadas (não é otimizador exato); reroll mantém o melhor pacote pela mesma pontuação; custo de reroll lido de `Config/Substats.Reroll` (D3, valores PROVISÓRIOS do runtime).")
say(`- Dano esperado sobre um golpe base de {P.BaseDamage}. Base sem bônus: dano esperado 105, HP 100, EHP 100, regen 0,01 HP/s, Speed 16.`)
say("- \"Participação\" = parte de cada fonte no bônus total medido em unidades da base Common de cada atributo (convenção de relatório). Ordem: ativas / desequipadas (ou passivas) / marcos / Mastery.")
say()
say("Distribuições:")
for _, dist in P.Distributions do
	say("- `" .. dist.id .. "`: " .. dist.label)
end
say()

---------------------------------------------------------------- A..G: the previous report, on the runtime
say("## A. Tamanho da coleção (runtime: 4 ativas + 20 passivas no nível 60, escolha aleatória, sem reroll, Mastery 0): p50")
for _, dist in P.Distributions do
	say()
	say("### " .. dist.id)
	say()
	say(`| Skills | {STAT_HEAD} | Dano esp. p10 / p50 / p90 | EHP p50 | Regen HP/s | no limite DR / Speed / Regen |`)
	say(`|---:|{STAT_ALIGN}|---|---|---|---|`)
	for _, size in P.Collections do
		local s = run({ dist = dist.id, size = size, cache = dist.id == "H1-realista" })
		say(`| {size} | {statRow(s)} | {num(s.expected.p10)} / {num(s.expected.p50)} / {num(s.expected.p90)} | {num(s.ehp.p50)} | {num(s.regenHp.p50, 3)} | {pct(s.cappedDamageReduction.mean, 0)} / {pct(s.cappedSpeed.mean, 0)} / {pct(s.cappedHealthRegen.mean, 0)} |`)
	end
end
say()

say("## B. Builds no runtime (H1, nível 60, sem reroll, Mastery 0): p50")
say("Cada objetivo mede o que persegue: dano esperado, termo de crítico (1 + CC × CD), EHP, Speed.")
say()
say("| Skills | Escolha | Dano esp. | Crítico | EHP | Speed |")
say("|---:|---|---:|---:|---:|---:|")
for _, size in { 25, 100, 300, 1000 } do
	for _, method in { "random", "power", "damage", "crit", "survival", "speed" } do
		local s = run({ size = size, method = method })
		say(`| {size} | {GOAL[method]} | {num(s.expected.p50)} | {num(s.critTerm.p50, 3)} | {num(s.ehp.p50)} | {num(s.Speed.p50, 2)} |`)
	end
end
say()
say("Slots ativos (escolha aleatória → otimizada para dano), dano esperado p50:")
say()
say("| Skills | 2 slots | 3 slots | 4 slots |")
say("|---:|---|---|---|")
for _, size in { 25, 100, 300, 1000 } do
	local cells = {}
	for _, slots in P.Slots do
		local a = run({ size = size, actives = slots })
		local b = run({ size = size, actives = slots, method = "damage" })
		table.insert(cells, `{num(a.expected.p50)} → {num(b.expected.p50)} ({gain(b.expected.p50, a.expected.p50)})`)
	end
	say(`| {size} | {table.concat(cells, " | ")} |`)
end
say()

say("## C. Benefício marginal do reroll no runtime (H1, nível 60, build de dano, rerolls nas 4 ativas, Mastery 0)")
say("N tentativas por skill ativa; fica o melhor pacote. Ganho = dano esperado p50 sobre N = 0.")
say()
say("| Coleção | N | Dano esp. p50 / p90 | Ganho | Cristais | Moedas (média) |")
say("|---|---:|---|---:|---:|---:|")
for _, class in P.SizeClasses do
	local zero
	for _, attempts in P.RerollSteps do
		local s = run({ size = class.size, method = "damage", rerolls = attempts })
		zero = zero or s.expected.p50
		say(`| {class.label} ({class.size}) | {attempts} | {num(s.expected.p50)} / {num(s.expected.p90)} | {gain(s.expected.p50, zero)} | {num(s.crystals.mean, 0)} | {num(s.coins.mean, 0)} |`)
	end
end
say()

say("## D. Projeção com Mastery (não implementada; runtime no nível 60, aleatória): p50")
for _, distId in { "H1-realista", "uniforme" } do
	say()
	say("### " .. distId)
	say()
	say(`| Skills | Mastery | {STAT_HEAD} | Dano esp. | EHP | Regen HP/s | no limite DR / Speed / Regen |`)
	say(`|---:|---:|{STAT_ALIGN}|---|---|---|---|`)
	for _, size in { 100, 300, 1000 } do
		for _, level in P.MasteryLevels do
			local s = run({ dist = distId, size = size, mastery = level, cache = distId == "H1-realista" })
			say(`| {size} | {level} | {statRow(s)} | {num(s.expected.p50)} | {num(s.ehp.p50)} | {num(s.regenHp.p50, 3)} | {pct(s.cappedDamageReduction.mean, 0)} / {pct(s.cappedSpeed.mean, 0)} / {pct(s.cappedHealthRegen.mean, 0)} |`)
		end
	end
end
say()

say("## E. Contribuição de cada fonte por atributo (runtime no nível 60, H1, aleatória; coluna Desequipadas = passivas): mediana")
say("HP em % da base; Regen em p.p. de MaxHP/s; Dano, DR, CC, CD em p.p.; Speed em unidades. Antes do limite.")
for _, level in { 0, 100 } do
	for _, size in { 100, 300, 1000 } do
		local _, list = run({ size = size, mastery = level, keepSources = true })
		say()
		say(`### {size} skills, Mastery {level}`)
		say()
		say("| Atributo | Equipadas | Desequipadas | Marcos | Mastery | Total |")
		say("|---|---:|---:|---:|---:|---:|")
		for _, stat in ORDER do
			local cells, totals = {}, {}
			for _, source in SOURCES do
				local values = {}
				for index, sources in list do
					local value = Model.contribution(sources[source], stat)
					values[index] = value
					totals[index] = (totals[index] or 0) + value
				end
				table.insert(cells, Model.percentiles(values).p50)
			end
			local total = Model.percentiles(totals).p50
			local unit = if stat == "Speed" then 1 else 100
			local digits = if stat == "HealthRegen" or stat == "CritChance" then 3 else 2
			local text = {}
			for _, value in cells do
				table.insert(text, `{num(value * unit, digits)} ({if total > 0 then pct(value / total, 0) else "—"})`)
			end
			say(`| {SHORT[stat]} | {table.concat(text, " | ")} | {num(total * unit, digits)} |`)
		end
	end
end
say()

say("## F. Saturação: menor coleção em que metade dos jogadores atinge o limite (runtime no nível 60, aleatória)")
say()
say(`| Distribuição | Mastery | DR (limite {pct(LIMITS.DamageReduction.max, 0)}) | Speed (limite {LIMITS.Speed.max}) | Regen (limite {pct(LIMITS.HealthRegen.max, 0)}/s) |`)
say("|---|---:|---|---|---|")
for _, dist in P.Distributions do
	for _, level in { 0, 100 } do
		local found = {}
		for _, size in P.Collections do
			local s = run({ dist = dist.id, size = size, mastery = level, cache = dist.id == "H1-realista" })
			for _, stat in WATCHED do
				if not found[stat] and s["capped" .. stat].mean >= 0.5 then
					found[stat] = `{size} (bruto p50 {show(stat, s["raw" .. stat].p50)})`
				end
			end
		end
		say(`| {dist.id} | {level} | {found.DamageReduction or "não atinge até 1000"} | {found.Speed or "não atinge até 1000"} | {found.HealthRegen or "não atinge até 1000"} |`)
	end
end
say()
for key in cache do -- only H1 is used from here on
	if not string.find(key, "H1-realista", 1, true) then
		cache[key] = nil
	end
end

say("## G. Eficiência marginal de um substat Common equipado (qualidade 100%), jogador base")
say()
say("| Substat | Dano esperado | EHP | Regen HP/s |")
say("|---|---:|---:|---:|")
for _, stat in ORDER do
	local s = evaluate({ Active = rt.Math.rollModifiers({ stats = { { stat = stat, q = cfg.Quality.One } } }, "Common", 1, cfg), Inactive = {}, Milestones = {}, Mastery = {} })
	say(`| {SHORT[stat]} | {num(s.expected, 2)} | {num(s.ehp, 2)} | {num(s.regenHp, 3)} |`)
end
say()

---------------------------------------------------------------- H: share / milestone scenarios (HYPOTHESIS)
local MASTERY_H = 50
say(`## H. Cenários de parcela desequipada e peso dos marcos (HIPÓTESE histórica: regra anterior ao §21, toda desequipada dá a parcela; marcos do runtime escalados; H1, 4 slots, Mastery projetada {MASTERY_H})`)
say()
for _, scenario in P.Scenarios do
	say(`- {scenario.id}: desequipada {pct(scenario.share, 0)}, marcos {pct(scenario.milestones, 0)} dos do runtime`)
end
for _, size in { 25, 100, 300, 1000 } do
	say()
	say(`### {size} skills (escolha aleatória; última coluna: ganho da build otimizada para dano sobre a aleatória)`)
	say()
	say(`| Cenário | {STAT_HEAD} | Dano esp. | EHP | Regen HP/s | Regen %/s | Participação at / deseq / marcos / Mastery | Otimizada vs aleatória |`)
	say(`|---|{STAT_ALIGN}|---:|---:|---:|---:|---|---:|`)
	for _, scenario in P.Scenarios do
		local base = { system = "unequipped", size = size, share = scenario.share, milestones = scenario.milestones, mastery = MASTERY_H }
		local s = run(base)
		local o = run(with(base, { method = "damage" }))
		say(`| {scenario.id} | {statRow(s)} | {num(s.expected.p50)} | {num(s.ehp.p50)} | {num(s.regenHp.p50, 3)} | {pct(s.HealthRegen.p50, 3)} | {shares(s)} | {gain(o.expected.p50, s.expected.p50)} |`)
	end
end
say()
say(`### Reroll por cenário (build de dano, rerolls nas 4 ativas): ganho de dano esperado p50 sobre N = 0`)
say()
say("| Cenário | Coleção | N=1 | N=5 | N=10 | N=25 | N=100 | Cristais em N=100 |")
say("|---|---|---:|---:|---:|---:|---:|---:|")
for _, scenario in P.Scenarios do
	for _, class in P.SizeClasses do
		local base = { system = "unequipped", size = class.size, share = scenario.share, milestones = scenario.milestones, mastery = MASTERY_H, method = "damage" }
		local zero = run(base).expected.p50
		local cells, crystals = {}, 0
		for _, attempts in P.RerollSteps do
			if attempts > 0 then
				local s = run(with(base, { rerolls = attempts }))
				table.insert(cells, gain(s.expected.p50, zero))
				crystals = s.crystals.mean
			end
		end
		say(`| {scenario.id} | {class.label} ({class.size}) | {table.concat(cells, " | ")} | {num(crystals, 0)} |`)
	end
end
say()

---------------------------------------------------------------- I: Passive Loadout (HYPOTHESIS)
local SYSTEMS = { { id = "Anterior (20% desequipadas)", spec = { system = "unequipped" } } }
for _, limit in P.PassiveLimits do
	table.insert(SYSTEMS, { id = `Passivas {limit}{if limit == select(2, Model.slotsAt(rt, 60)) then " (runtime)" else ""}`, spec = { passives = limit } })
end
say(`## I. Limites de passivas (runtime: 20 no nível 60; os outros são HIPÓTESE; H1, 4 ativas a 100%, passivas a {pct(cfg.PassiveShare, 0)}, demais 0%, Mastery projetada {MASTERY_H})`)
for _, size in { 25, 100, 300, 1000 } do
	say()
	say(`### {size} skills`)
	say()
	say(`| Sistema | Escolha | {STAT_HEAD} | Dano esp. | EHP | Regen HP/s | Participação at / pass(deseq) / marcos / Mastery |`)
	say(`|---|---|{STAT_ALIGN}|---:|---:|---:|---|`)
	for _, system in SYSTEMS do
		for _, method in { "random", "power", "damage" } do
			local s = run(with(system.spec, { size = size, method = method, mastery = MASTERY_H }))
			say(`| {system.id} | {GOAL[method]} | {statRow(s)} | {num(s.expected.p50)} | {num(s.ehp.p50)} | {num(s.regenHp.p50, 3)} | {shares(s)} |`)
		end
	end
end
say()
say("### Especialização: cada build otimizada no seu objetivo, relativa à escolha aleatória do mesmo sistema (p50)")
say()
say("| Skills | Sistema | Dano (build dano) | Crítico (build crítico) | EHP (build sobrevivência) | Speed (build velocidade) | Dano da build sobrevivência | EHP da build dano |")
say("|---:|---|---|---|---|---|---|---|")
for _, size in { 25, 100, 300, 1000 } do
	for _, system in SYSTEMS do
		local function go(method: string)
			return run(with(system.spec, { size = size, method = method, mastery = MASTERY_H }))
		end
		local r, d, c, sv, sp = go("random"), go("damage"), go("crit"), go("survival"), go("speed")
		say(`| {size} | {system.id} | {num(d.expected.p50)} ({gain(d.expected.p50, r.expected.p50)}) | {num(c.critTerm.p50, 3)} ({gain(c.critTerm.p50, r.critTerm.p50)}) | {num(sv.ehp.p50)} ({gain(sv.ehp.p50, r.ehp.p50)}) | {num(sp.Speed.p50, 2)} ({gain(sp.Speed.p50, r.Speed.p50)}) | {gain(sv.expected.p50, r.expected.p50)} | {gain(d.ehp.p50, r.ehp.p50)} |`)
	end
end
say()
say("### Reroll no Passive Loadout (build de dano): ganho de dano esperado p50 sobre N = 0")
say()
say("| Sistema | Rerolls em | Coleção | N=1 | N=5 | N=10 | N=25 | N=100 | Cristais em N=100 |")
say("|---|---|---|---:|---:|---:|---:|---:|---:|")
for _, system in SYSTEMS do
	local roleSets = { { label = "4 ativas", roles = { active = true } } }
	if system.spec.system == "passive" then
		table.insert(roleSets, { label = "ativas + passivas", roles = { active = true, passive = true } })
	end
	for _, roleSet in roleSets do
		for _, class in P.SizeClasses do
			local base = with(system.spec, { size = class.size, method = "damage", mastery = MASTERY_H, roles = roleSet.roles })
			local zero = run(base).expected.p50
			local cells, crystals = {}, 0
			for _, attempts in P.RerollSteps do
				if attempts > 0 then
					local s = run(with(base, { rerolls = attempts }))
					table.insert(cells, gain(s.expected.p50, zero))
					crystals = s.crystals.mean
				end
			end
			say(`| {system.id} | {roleSet.label} | {class.label} ({class.size}) | {table.concat(cells, " | ")} | {num(crystals, 0)} |`)
		end
	end
end
say()

---------------------------------------------------------------- J: progressive passive slots (HYPOTHESIS)
say("## J. Desbloqueio progressivo (runtime: `SlotLevels` e `PassiveSlotLevels`; H1, build de dano, Mastery 0)")
say("Comparação com a regra anterior ao §21 (HIPÓTESE histórica). Nível tratado como independente do tamanho da coleção.")
say()
say("| Nível | Ativas | Passivas | Skills | Anterior: dano / EHP | Runtime: dano / EHP | Participação (runtime) at / pass / marcos |")
say("|---:|---:|---:|---:|---|---|---|")
for _, level in P.Levels do
	local actives, passives = Model.slotsAt(rt, level)
	for _, size in { 25, 100, 300 } do
		local a = run({ size = size, level = level, method = "damage", system = "unequipped" })
		local b = run({ size = size, level = level, method = "damage" })
		say(`| {level} | {actives} | {passives} | {size} | {num(a.expected.p50)} / {num(a.ehp.p50)} | {num(b.expected.p50)} / {num(b.ehp.p50)} | {pct(b.shareActive.mean, 0)} / {pct(b.shareInactive.mean, 0)} / {pct(b.shareMilestones.mean, 0)} |`)
	end
end
say()
say(string.format("_Tempo de execução: %.1f s._", os.clock() - started))

local text = table.concat(lines, "\n") .. "\n"
if out then
	fs.writeFile(out, text)
	print(`report written to {out}`)
else
	print(text)
end
