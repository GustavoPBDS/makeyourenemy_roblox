-- Shared runner of the stage E reports (substats.luau, milestones.luau): loads the
-- runtime modules through the test harness, builds cached collections, runs
-- one scenario for many players and formats numbers. No value and no formula
-- of its own (see model.luau); hypotheses come from params.luau.
local Env = require("../../tests/harness/Env")
local Model = require("./model")
local P = require("./params")

return function(seed: number, PLAYERS: number)
	-- Runtime modules: one environment as the game has it, one with the stat limits
	-- lifted (only to see how far a value would go past its limit).
	local function runtime(liftLimits: boolean): any
		local env = Env.new()
		local PlayerStats = env.shared("Config.PlayerStats")
		if liftLimits then
			for _, limit in PlayerStats.Limits do
				limit.min, limit.max = -math.huge, math.huge
			end
		end
		return {
			Roller = env.server("Progression.SubstatRoller"),
			Math = env.server("Progression.SubstatMath"),
			Formulas = env.server("Progression.StatFormulas"),
			Config = env.shared("Config.Substats"),
			PlayerStats = PlayerStats,
			GameConfig = env.shared("Config.GameConfig"),
		}
	end
	local rt = runtime(false)
	local rawRt = runtime(true)
	local ORDER = rt.PlayerStats.Order
	local LIMITS = rt.PlayerStats.Limits
	local WATCHED = { "DamageReduction", "Speed", "HealthRegen" } -- stats whose limit bonuses can reach
	local COSTS = { coins = P.RerollCoins, crystals = P.RerollCrystals }
	local SOURCES = { "Active", "Inactive", "Milestones", "Mastery" }

	local DIST = {}
	for index, dist in P.Distributions do
		DIST[dist.id] = index
	end

	-- Collections depend only on (seed, distribution, size, player): every system,
	-- method and scenario compares the same players. Cached for the H1 sections.
	-- A variant whose overrides change how rolls are drawn gets its own collections.
	local ROLL_KEYS = { "Quality", "Rarities", "Base", "RuleVersion" }
	local variants = {}
	local function runtimeFor(variant: any?): (any, string)
		if not variant or not variant.config then
			return rt, ""
		end
		local entry = variants[variant.id]
		if not entry then
			local rollKey = ""
			for _, key in ROLL_KEYS do
				if variant.config[key] ~= nil then
					rollKey = variant.id
				end
			end
			entry = { rt = Model.withConfig(rt, variant.config), rollKey = rollKey }
			variants[variant.id] = entry
		end
		return entry.rt, entry.rollKey
	end

	local cache = {}
	local function collectionOf(vrt: any, rollKey: string, distId: string, size: number, player: number, keep: boolean): { any }
		local key = `{rollKey}|{distId}|{size}|{player}`
		local skills = cache[key]
		if not skills then
			local rng = Model.rng(Model.hash(seed, DIST[distId], size, player))
			skills = Model.collection(vrt, rng, size, P.Distributions[DIST[distId]].weights, P.Rarities)
			if keep then
				cache[key] = skills
			end
		end
		return skills
	end

	local function evaluate(sources: { [string]: { any } }, vrt: any?): any
		local stats = rt.Formulas.compute(sources)
		local raw = rawRt.Formulas.compute(sources)
		local metrics = {
			expected = P.BaseDamage * rt.Formulas.expectedDamageMultiplier(stats),
			ehp = rt.Formulas.effectiveHealth(stats),
			regenHp = stats.HealthRegen * stats.MaxHealth, -- HealthRegen is a share of MaxHealth per second
			critTerm = 1 + stats.CritChance * stats.CritDamage,
		}
		for _, stat in ORDER do
			metrics[stat] = stats[stat]
		end
		for _, stat in WATCHED do
			metrics["capped" .. stat] = if raw[stat] >= LIMITS[stat].max then 1 else 0
			metrics["raw" .. stat] = raw[stat]
		end
		local units, total = {}, 0
		for _, name in SOURCES do
			units[name] = Model.units(vrt or rt, sources[name])
			total += units[name]
		end
		for _, name in SOURCES do
			metrics["share" .. name] = if total > 0 then units[name] / total else 0
		end
		return metrics
	end

	-- One scenario for PLAYERS players. spec fields (defaults): dist "H1-realista",
	-- size, variant (none = runtime config), system "passive" (runtime rule) or
	-- "unequipped" (pre-section-21 hypothesis), share (runtime PassiveShare; the
	-- legacy share for "unequipped"), milestones 1, level 60 -> active / passive
	-- slots open at that level (runtime; spec.actives / spec.passives override),
	-- method "random", mastery 0, rerolls 0, roles {active}, cache true, keepSources false.
	local function run(spec: any): (any, { any })
		local distId = spec.dist or "H1-realista"
		local vrt, rollKey = runtimeFor(spec.variant)
		local system = spec.system or "passive"
		local openActives, openPassives = Model.slotsAt(rt, spec.level or 60)
		local actives = spec.actives or openActives
		local passives = if system == "passive" then (spec.passives or openPassives) else 0
		local opts = {
			system = system,
			share = spec.share or (if system == "passive" then vrt.Config.PassiveShare else P.LegacyUnequippedShare),
			milestoneScale = spec.milestones or 1,
			starters = P.Starters,
			mastery = { level = spec.mastery or 0, table = P.Mastery },
		}
		local columns, kept = {}, {}
		local spent = { coins = {}, crystals = {} }
		for player = 1, PLAYERS do
			local skills = collectionOf(vrt, rollKey, distId, spec.size, player, spec.cache ~= false)
			local selectRng = Model.rng(Model.hash(seed, DIST[distId], spec.size, player, 77))
			local assignment, weights = Model.select(vrt, selectRng, skills, actives, passives, spec.method or "random", opts)
			if (spec.rerolls or 0) > 0 then
				skills = Model.cloneSkills(skills)
				weights = weights or Model.weights(vrt, vrt.Formulas.compute(Model.sources(vrt, skills, assignment, opts)), "damage")
				local rerollRng = Model.rng(Model.hash(seed, DIST[distId], spec.size, player, 99))
				local coins, crystals = Model.reroll(vrt, rerollRng, skills, assignment, spec.roles or { active = true }, spec.rerolls, weights :: any, COSTS)
				table.insert(spent.coins, coins)
				table.insert(spent.crystals, crystals)
			end
			local sources = Model.sources(vrt, skills, assignment, opts)
			for key, value in evaluate(sources, vrt) do
				columns[key] = columns[key] or {}
				table.insert(columns[key], value)
			end
			if spec.keepSources then
				table.insert(kept, sources)
			end
		end
		local summary = {}
		for key, values in columns do
			summary[key] = Model.percentiles(values)
		end
		summary.coins = Model.percentiles(spent.coins)
		summary.crystals = Model.percentiles(spent.crystals)
		return summary, kept
	end

	local function with(base: any, fields: any): any
		local spec = table.clone(base)
		for key, value in fields do
			spec[key] = value
		end
		return spec
	end

	---------------------------------------------------------------- formatting
	local function pct(value: number, digits: number?): string
		return string.format(`%.{digits or 1}f%%`, value * 100)
	end
	local function num(value: number, digits: number?): string
		return string.format(`%.{digits or 1}f`, value)
	end
	local function gain(value: number, reference: number): string
		return string.format("%+.1f%%", (value / reference - 1) * 100)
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
	local GOAL = { random = "aleatória", power = "potência geral", damage = "otimizada: dano", crit = "otimizada: crítico", survival = "otimizada: sobrevivência", speed = "otimizada: velocidade" }

	local function statRow(summary: any): string
		local cells = {}
		for _, stat in ORDER do
			table.insert(cells, show(stat, summary[stat].p50))
		end
		return table.concat(cells, " | ")
	end
	local STAT_HEAD = "HP | Regen | Dano | DR | Speed | CC | CD"
	local STAT_ALIGN = "---|---|---|---|---|---|---"
	local function shares(s: any, inactiveLabel: boolean?): string
		return `{pct(s.shareActive.mean, 0)} / {pct(s.shareInactive.mean, 0)} / {pct(s.shareMilestones.mean, 0)} / {pct(s.shareMastery.mean, 0)}`
	end

	return {
		rt = rt,
		rawRt = rawRt,
		ORDER = ORDER,
		LIMITS = LIMITS,
		WATCHED = WATCHED,
		COSTS = COSTS,
		SOURCES = SOURCES,
		DIST = DIST,
		cache = cache,
		collectionOf = collectionOf,
		evaluate = evaluate,
		run = run,
		with = with,
		pct = pct,
		num = num,
		gain = gain,
		show = show,
		SHORT = SHORT,
		GOAL = GOAL,
		statRow = statRow,
		STAT_HEAD = STAT_HEAD,
		STAT_ALIGN = STAT_ALIGN,
		shares = shares,
	}
end
