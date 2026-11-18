-- Stage E (Game Design V2, Phase 1): balance simulation of substats, collection
-- milestones and projected Mastery. Outside src/ and Rojo; changes no value.
--
-- Run from the project root:
--   .tools\lune\lune.exe run tools/sim/substats [seed] [--quick] [--out <file.md>]
--
-- The final stats, the expected damage and the effective HP come from the REAL
-- server/Progression/StatFormulas and Config/PlayerStats (loaded through the
-- test harness, as the tests do). Rolls and their modifiers come from the
-- PRELIMINARY tools/sim/model.luau until stage B (Desktop) is integrated; see
-- the "Conferência" section of the report. Values: tools/sim/params.luau
-- (PROVISIONAL copy of D1-D3 and HYPOTHESIS distributions).
local fs = require("@lune/fs")
local process = require("@lune/process")

local Env = require("../../tests/harness/Env")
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

-- Real formulas: one environment as the game has it, one with the limits lifted
-- (only to see how far a value would go past its limit).
local env = Env.new()
local Formulas = env.server("Progression.StatFormulas")
local PlayerStats = env.shared("Config.PlayerStats")
local rawEnv = Env.new()
local RawFormulas = rawEnv.server("Progression.StatFormulas")
for _, limit in rawEnv.shared("Config.PlayerStats").Limits do
	limit.min, limit.max = -math.huge, math.huge
end
local ORDER = PlayerStats.Order
local LIMITS = PlayerStats.Limits
local WATCHED = { "DamageReduction", "Speed", "HealthRegen" } -- stats whose limit can be reached by bonuses

local lines = {}
local function say(text: string?)
	table.insert(lines, text or "")
end

-- Conferência: once Config/Substats exists (stage B), compare it with the copy.
local conference = {}
do
	local ok, Substats = pcall(env.shared, "Config.Substats")
	if ok and type(Substats) == "table" then
		table.insert(conference, "`Config/Substats` encontrado: comparar com `tools/sim/params.luau` antes de usar os resultados (formato da etapa B ainda desconhecido por esta ferramenta).")
	else
		table.insert(conference, "`Config/Substats` ainda não existe (etapa B em andamento): valores lidos da cópia PROVISÓRIA em `tools/sim/params.luau`; sorteio e soma dos substats pelo modelo PRELIMINAR `tools/sim/model.luau`.")
	end
end

local function hash(...: number): number
	local h = 2166136261
	for _, value in { ... } do
		h = bit32.bxor(h, value % 4294967296)
		h = (h * 16777619) % 4294967296
	end
	return h
end

-- One simulated player -> metrics.
local function evaluate(sources: { [string]: { any } }): any
	local stats = Formulas.compute(sources)
	local raw = RawFormulas.compute(sources)
	local metrics = {
		expected = P.BaseDamage * Formulas.expectedDamageMultiplier(stats),
		ehp = Formulas.effectiveHealth(stats),
		regenHp = stats.HealthRegen * stats.MaxHealth, -- HealthRegen is a share of MaxHealth per second (Config/PlayerStats)
	}
	for _, stat in ORDER do
		metrics[stat] = stats[stat]
	end
	for _, stat in WATCHED do
		metrics["capped" .. stat] = if raw[stat] >= LIMITS[stat].max then 1 else 0
		metrics["raw" .. stat] = raw[stat]
	end
	return metrics, stats
end

local DIST = {}
for index, dist in P.Distributions do
	DIST[dist.id] = index
end

-- Runs one scenario for PLAYERS players. The collection of player i depends only
-- on (seed, distribution, size, i): strategies and Mastery levels compare the same players.
local function scenario(distId: string, size: number, slots: number, strategy: string, mastery: number, rerolls: number?, keepSources: boolean?)
	local dist = P.Distributions[DIST[distId]]
	local columns = {}
	local spent = { coins = {}, crystals = {} }
	local sourcesList = {}
	for player = 1, PLAYERS do
		local rng = Model.rng(hash(seed, DIST[distId], size, player))
		local skills = Model.collection(rng, P, ORDER, size, dist.weights)
		local pickRng = Model.rng(hash(seed, DIST[distId], size, player, slots, #strategy))
		local equipped = Model.pick(pickRng, P, skills, slots, strategy)
		if rerolls and rerolls > 0 then
			local coins, crystals = Model.reroll(pickRng, P, ORDER, skills, equipped, rerolls, if strategy == "survival" then "survival" else "damage")
			table.insert(spent.coins, coins)
			table.insert(spent.crystals, crystals)
		end
		local sources = Model.sources(P, ORDER, skills, equipped, mastery)
		local metrics = evaluate(sources)
		for key, value in metrics do
			columns[key] = columns[key] or {}
			table.insert(columns[key], value)
		end
		if keepSources then
			table.insert(sourcesList, sources)
		end
	end
	local summary = {}
	for key, values in columns do
		summary[key] = Model.percentiles(values)
	end
	summary.coins = Model.percentiles(spent.coins)
	summary.crystals = Model.percentiles(spent.crystals)
	return summary, sourcesList
end

---------------------------------------------------------------- formatting
local function pct(value: number, digits: number?): string
	return string.format(`%.{digits or 1}f%%`, value * 100)
end
local function num(value: number, digits: number?): string
	return string.format(`%.{digits or 1}f`, value)
end
local function show(stat: string, value: number): string
	if stat == "MaxHealth" then
		return num(value, 0)
	elseif stat == "Speed" then
		return num(value, 2)
	elseif stat == "HealthRegen" then
		return pct(value, 3) .. "/s"
	elseif stat == "CritChance" then
		return pct(value, 2)
	end
	return pct(value, 1)
end
local SHORT = { MaxHealth = "HP", HealthRegen = "Regen", Damage = "Dano", DamageReduction = "DR", Speed = "Speed", CritChance = "CC", CritDamage = "CD" }

local function statRow(summary: any, field: string): { string }
	local cells = {}
	for _, stat in ORDER do
		table.insert(cells, show(stat, summary[stat][field]))
	end
	return cells
end

---------------------------------------------------------------- report
local started = os.clock()
say("# Simulação de balanceamento V2, Fase 1 (PRELIMINAR)")
say()
say(`Gerado por \`tools/sim/substats.luau\`, semente {seed}, {PLAYERS} jogadores simulados por cenário{if quick then " (modo --quick)" else ""}.`)
say("**Nenhum valor de balanceamento foi alterado.** Recomendações são PROPOSTAS para o dono.")
say()
say("## Conferência e limites")
for _, text in conference do
	say("- " .. text)
end
say("- Atributos finais, dano esperado e HP efetivo: fórmulas REAIS (`server/Progression/StatFormulas`, `Config/PlayerStats`, limites atuais).")
say("- Distribuições de raridade e as 6 iniciais Common são **HIPÓTESES** (não há catálogo). Mastery é **projeção** da tabela do V2 §7 (não implementada), mesmo nível nos seis elementos.")
say("- Build \"dano\"/\"sobrevivência\" escolhe as skills por uma pontuação linear simples (aproximação, não um otimizador exato).")
say("- Dano esperado sobre um golpe base de " .. P.BaseDamage .. ". Base sem bônus: dano esperado 105, HP 100, EHP 100, regen 0,01 HP/s, Speed 16.")
say()
say("Distribuições usadas:")
for _, dist in P.Distributions do
	say("- `" .. dist.id .. "`: " .. dist.label)
end
say()

-- A. Collection size per distribution.
say("## A. Tamanho da coleção (4 slots, escolha ingênua, sem reroll, Mastery 0): mediana (p50)")
for _, dist in P.Distributions do
	say()
	say("### " .. dist.id)
	say()
	say("| Skills | HP | Regen | Dano | DR | Speed | CC | CD | Dano esp. p10 / p50 / p90 | EHP p50 | Regen HP/s | no limite DR / Speed / Regen |")
	say("|---:|---|---|---|---|---|---|---|---|---|---|---|")
	for _, size in P.Collections do
		local s = scenario(dist.id, size, 4, "naive", 0)
		local cells = statRow(s, "p50")
		say(`| {size} | {table.concat(cells, " | ")} | {num(s.expected.p10)} / {num(s.expected.p50)} / {num(s.expected.p90)} | {num(s.ehp.p50)} | {num(s.regenHp.p50, 3)} | {pct(s.cappedDamageReduction.mean, 0)} / {pct(s.cappedSpeed.mean, 0)} / {pct(s.cappedHealthRegen.mean, 0)} |`)
	end
end
say()

-- B. Builds.
say("## B. Builds (H1-realista, sem reroll, Mastery 0): dano esperado e EHP, p50 (p10–p90)")
say()
say("| Skills | Slots | Ingênua: dano / EHP | Otimizada dano: dano / EHP | Otimizada sobrevivência: dano / EHP |")
say("|---:|---:|---|---|---|")
for _, size in { 25, 100, 300, 1000 } do
	for _, slots in P.Slots do
		local cells = {}
		for _, strategy in { "naive", "damage", "survival" } do
			local s = scenario("H1-realista", size, slots, strategy, 0)
			table.insert(cells, `{num(s.expected.p50)} ({num(s.expected.p10)}–{num(s.expected.p90)}) / {num(s.ehp.p50)}`)
		end
		say(`| {size} | {slots} | {table.concat(cells, " | ")} |`)
	end
end
say()

-- C. Reroll.
say("## C. Reroll otimizado (H1-realista, 4 slots, build de dano, Mastery 0)")
say("Cada skill equipada recebe N tentativas; fica o melhor pacote pela pontuação de dano. Custo D3 (PROVISÓRIO).")
say()
say("| Skills | Tentativas por skill | Dano esp. p50 / p90 / máx | Dano (stat) p50 | CC p50 | CD p50 | Moedas gastas (média) | Cristais (média) |")
say("|---:|---:|---|---|---|---|---:|---:|")
for _, size in { 25, 100, 300 } do
	for _, attempts in { 0, 5, 20, 100 } do
		local s = scenario("H1-realista", size, 4, "damage", 0, attempts)
		say(`| {size} | {attempts} | {num(s.expected.p50)} / {num(s.expected.p90)} / {num(s.expected.max)} | {show("Damage", s.Damage.p50)} | {show("CritChance", s.CritChance.p50)} | {show("CritDamage", s.CritDamage.p50)} | {num(s.coins.mean, 0)} | {num(s.crystals.mean, 0)} |`)
	end
end
say()

-- D. Mastery projection.
say("## D. Projeção com Mastery (não implementada; 4 slots, ingênua, sem reroll): p50")
for _, distId in { "H1-realista", "uniforme" } do
	say()
	say("### " .. distId)
	say()
	say("| Skills | Mastery | HP | Regen | Dano | DR | Speed | CC | CD | Dano esp. | EHP | Regen HP/s | no limite DR / Speed / Regen |")
	say("|---:|---:|---|---|---|---|---|---|---|---|---|---|---|")
	for _, size in { 100, 300, 1000 } do
		for _, level in P.MasteryLevels do
			local s = scenario(distId, size, 4, "naive", level)
			say(`| {size} | {level} | {table.concat(statRow(s, "p50"), " | ")} | {num(s.expected.p50)} | {num(s.ehp.p50)} | {num(s.regenHp.p50, 3)} | {pct(s.cappedDamageReduction.mean, 0)} / {pct(s.cappedSpeed.mean, 0)} / {pct(s.cappedHealthRegen.mean, 0)} |`)
		end
	end
end
say()

-- E. Contributions.
say("## E. Contribuição de cada fonte (H1-realista, 4 slots, ingênua): mediana do valor somado por fonte")
say("HP em % da base; Regen em p.p. de MaxHP/s; Dano, DR, CC, CD em p.p.; Speed em unidades. Antes do limite.")
for _, level in { 0, 100 } do
	for _, size in { 100, 300, 1000 } do
		local _, list = scenario("H1-realista", size, 4, "naive", level, 0, true)
		say()
		say(`### {size} skills, Mastery {level}`)
		say()
		say("| Atributo | Substats equipados | Substats desequipados | Marcos de coleção | Mastery | Total |")
		say("|---|---:|---:|---:|---:|---:|")
		for _, stat in ORDER do
			local cells, totals = {}, {}
			for _, source in { "SubstatsEquipped", "SubstatsUnequipped", "CollectionMilestones", "Mastery" } do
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

-- F. Saturation.
say("## F. Saturação: menor coleção em que metade dos jogadores atinge o limite (4 slots, ingênua)")
say()
say("| Distribuição | Mastery | DR (limite " .. pct(LIMITS.DamageReduction.max, 0) .. ") | Speed (limite " .. LIMITS.Speed.max .. ") | Regen (limite " .. pct(LIMITS.HealthRegen.max, 0) .. "/s) |")
say("|---|---:|---|---|---|")
for _, dist in P.Distributions do
	for _, level in { 0, 100 } do
		local found = {}
		for _, size in P.Collections do
			local s = scenario(dist.id, size, 4, "naive", level)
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

-- G. Marginal efficiency of one Common substat, equipped, on a base player (V2 section 3).
say("## G. Eficiência marginal de um substat Common equipado (qualidade 100%), jogador base")
say()
say("| Substat | Dano esperado | EHP | Regen HP/s |")
say("|---|---:|---:|---:|")
for _, stat in ORDER do
	local base = P.BaseCommon[stat]
	local s = evaluate({ Only = { { stat = stat, kind = base.kind, value = base.value } } })
	say(`| {SHORT[stat]} | {num(s.expected, 2)} | {num(s.ehp, 2)} | {num(s.regenHp, 3)} |`)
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
