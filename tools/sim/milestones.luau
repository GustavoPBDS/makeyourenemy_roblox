-- Stage E, focused report: milestone strength under the runtime Passive Loadout
-- (level 60: 4 actives at 100%, 20 chosen passives at PassiveShare, others 0%).
-- Compares the runtime milestones (P3) with alternative configurations
-- (params.MilestoneVariants, HYPOTHESIS, run on the real formulas through
-- Model.withConfig) on power, build specialisation, reroll value, Mastery
-- weight and stat saturation.
-- Changes no value. Run from the project root:
--   .tools\lune\lune.exe run tools/sim/milestones [seed] [--quick] [--out <file.md>]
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
local run, with, pct, num, gain = L.run, L.with, L.pct, L.num, L.gain

local lines = {}
local function say(text: string?)
	table.insert(lines, text or "")
end

local SIZES = P.FocusCollections
local MASTERY = 50
local ACTIVES, PASSIVES = Model.slotsAt(L.rt, 60) -- runtime slots at level 60
local REROLLED = ACTIVES + PASSIVES

-- The adopted system with one milestone variant.
local function base(variant: any, fields: any): any
	local spec = { variant = variant, level = 60, mastery = MASTERY, method = "power" }
	return with(spec, fields or {})
end

local started = os.clock()
say("# Marcos de coleção com o Passive Loadout adotado (simulação focada)")
say()
say(`Gerado por \`tools/sim/milestones.luau\`, semente {seed}, {PLAYERS} jogadores por cenário{if quick then " (modo --quick)" else ""}. **Nenhum valor foi alterado.**`)
say()
say(`**Runtime** (módulos reais pelo harness): sorteio, valores, qualidade, fórmulas de substats e marcos decrescentes, atributos finais, limites (Speed 32, DR base Common 0,2 p.p.), Passive Loadout no nível 60 ({ACTIVES} ativas a 100%, {PASSIVES} passivas a {pct(L.rt.Config.PassiveShare, 0)}, demais 0%).`)
say(`**Hipótese**: distribuição H1 (H2, uniforme e só Mythic na saturação), 6 iniciais Common, as variantes de marcos que não são "Runtime" (cópia da configuração real com valores trocados), Mastery projetada {MASTERY} (V2 §7) salvo onde indicado, escolha das skills pelo jogador (heurística).`)
say()
say("Variantes de marcos:")
for _, variant in P.MilestoneVariants do
	say(`- **{variant.id}**: {variant.label}.`)
end
say()
say("Escolha padrão = **potência geral** (ativas e passivas = skills de maior soma de substats); builds de objetivo na seção B.")
say()

say("## A. Poder geral (H1, potência geral): p50")
for _, size in SIZES do
	say()
	say(`### {size} skills`)
	say()
	say(`| Marcos | {L.STAT_HEAD} | Dano esp. | EHP | Regen HP/s | Participação at / pass / marcos / Mastery |`)
	say(`|---|{L.STAT_ALIGN}|---:|---:|---:|---|`)
	for _, variant in P.MilestoneVariants do
		local s = run(base(variant, { size = size }))
		say(`| {variant.id} | {L.statRow(s)} | {num(s.expected.p50)} | {num(s.ehp.p50)} | {num(s.regenHp.p50, 3)} | {L.shares(s)} |`)
	end
end
say()

say("## B. Especialização: build no objetivo relativa à escolha aleatória da mesma variante (H1, p50)")
say()
say("| Skills | Marcos | Dano (build dano) | Crítico (build crítico) | EHP (build sobrevivência) | Speed (build velocidade) | Dano da build sobrevivência | EHP da build dano |")
say("|---:|---|---|---|---|---|---|---|")
for _, size in SIZES do
	for _, variant in P.MilestoneVariants do
		local function go(method: string)
			return run(base(variant, { size = size, method = method }))
		end
		local r, d, c, sv, sp = go("random"), go("damage"), go("crit"), go("survival"), go("speed")
		say(`| {size} | {variant.id} | {num(d.expected.p50)} ({gain(d.expected.p50, r.expected.p50)}) | {num(c.critTerm.p50, 3)} ({gain(c.critTerm.p50, r.critTerm.p50)}) | {num(sv.ehp.p50)} ({gain(sv.ehp.p50, r.ehp.p50)}) | {num(sp.Speed.p50, 2)} ({gain(sp.Speed.p50, r.Speed.p50)}) | {gain(sv.expected.p50, r.expected.p50)} | {gain(d.ehp.p50, r.ehp.p50)} |`)
	end
end
say()

say("## C. Reroll (H1, build de dano): ganho de dano esperado p50 sobre nenhum reroll")
say(`N = tentativas **por skill**; cada tentativa custa {L.COSTS.crystals} cristal(is) + as moedas da raridade (\`Config/Substats.Reroll\`, D3). Total = N × skills rerroladas ({ACTIVES} ativas + {PASSIVES} passivas = {REROLLED}): N = 1 custa {REROLLED} cristais, N = 100 custa {100 * REROLLED}. Última coluna: só as {ACTIVES} ativas com N = 100 ({100 * ACTIVES} cristais).`)
say()
say(`| Skills | Marcos | N=1 | N=5 | N=10 | N=25 | N=100 | Só ativas, N=100 |`)
say("|---:|---|---:|---:|---:|---:|---:|---:|")
for _, size in SIZES do
	for _, variant in P.MilestoneVariants do
		local spec = base(variant, { size = size, method = "damage", roles = { active = true, passive = true } })
		local zero = run(spec).expected.p50
		local cells = {}
		for _, attempts in P.RerollSteps do
			if attempts > 0 then
				local s = run(with(spec, { rerolls = attempts }))
				assert(math.abs(s.crystals.mean - L.COSTS.crystals * attempts * math.min(REROLLED, size)) < 1e-6, "the runtime crystals per attempt")
				table.insert(cells, gain(s.expected.p50, zero))
			end
		end
		local onlyActive = run(with(spec, { rerolls = 100, roles = { active = true } }))
		say(`| {size} | {variant.id} | {table.concat(cells, " | ")} | {gain(onlyActive.expected.p50, zero)} |`)
	end
end
say()

say("## D. Importância da Mastery projetada (H1, potência geral): p50")
say()
say("| Skills | Marcos | Dano esp. M0 / M50 / M100 | EHP M0 / M50 / M100 | Ganho M0→M100 dano / EHP | Participação da Mastery em M100 |")
say("|---:|---|---|---|---|---:|")
for _, size in SIZES do
	for _, variant in P.MilestoneVariants do
		local m = {}
		for _, level in { 0, 50, 100 } do
			m[level] = run(base(variant, { size = size, mastery = level }))
		end
		say(`| {size} | {variant.id} | {num(m[0].expected.p50)} / {num(m[50].expected.p50)} / {num(m[100].expected.p50)} | {num(m[0].ehp.p50)} / {num(m[50].ehp.p50)} / {num(m[100].ehp.p50)} | {gain(m[100].expected.p50, m[0].expected.p50)} / {gain(m[100].ehp.p50, m[0].ehp.p50)} | {pct(m[100].shareMastery.mean, 0)} |`)
	end
end
say()

say("## E. Saturação (potência geral): % de jogadores no limite de Speed 32 / DR 75% / Regen 5%/s")
for _, distId in { "H1-realista", "H2-rara", "uniforme", "so-mythic" } do
	say()
	say(`### {distId}`)
	say()
	local head = {}
	for _, size in SIZES do
		table.insert(head, tostring(size))
	end
	say(`| Marcos | Mastery | {table.concat(head, " | ")} |`)
	say(`|---|---:|{string.rep("---|", #SIZES)}`)
	for _, variant in P.MilestoneVariants do
		for _, level in { 0, 100 } do
			local cells = {}
			for _, size in SIZES do
				local s = run(base(variant, { dist = distId, size = size, mastery = level, cache = distId == "H1-realista" }))
				table.insert(cells, `{pct(s.cappedSpeed.mean, 0)} / {pct(s.cappedDamageReduction.mean, 0)} / {pct(s.cappedHealthRegen.mean, 0)}`)
			end
			say(`| {variant.id} | {level} | {table.concat(cells, " | ")} |`)
		end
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
