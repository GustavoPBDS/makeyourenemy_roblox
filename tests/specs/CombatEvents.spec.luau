-- Combat facts with authorship (Phase 2 contract, sections 3 and 10, stage E-A):
-- DamageDealt (no overkill, killing, delivery, normalisation, attribution),
-- PlayerDamaged, StatusApplied (Burn), Dodged, EncounterEnded and the ledger.
-- Facts are real (arena, remotes, skills); heal/absorb/interrupt and buff
-- attribution have no mechanic, so they are SIMULATED here with synthetic
-- facts and a synthetic modifier source.
return function(T)
	local V3 = T.Vector3.new
	local FACTS = { "DamageDealt", "PlayerDamaged", "StatusApplied", "Dodged", "EncounterEnded", "BossDefeated" }

	-- `count` players in the arena (p1 summoned), all sturdy, no boss AI, no crits.
	-- `skill` (optional) is equipped in p1's slot 1 before the fight.
	local function arena(count: number, skill: string?)
		local env = T.env()
		env.random.force = 0.99
		env.boot({ ai = false })
		local p = {}
		for index = 1, count do
			p[index] = env.addPlayer(index)
		end
		if skill then
			env.equip(p[1], 1, skill)
		end
		assert(env.summon(p[1]).ok)
		for index = 2, count do
			env.pressGate(p[index])
		end
		for _, player in p do
			env.sturdy(player)
		end
		local a = {
			env = env,
			p = p,
			model = env.bossModels()[1],
			boss = env.arenaBoss(p[1]),
			facts = {},
			Facts = env.server("Combat.CombatFacts"),
			Ledger = env.server("Combat.EncounterLedger"),
			Scaling = env.server("EncounterScaling"),
		}
		for _, name in FACTS do
			env.server("GameEvents").on(name, function(player, fact)
				table.insert(a.facts, { name = name, player = player, fact = fact })
			end)
		end
		env.advance(1.1) -- an arena tick: everyone is a participant (and in the ledger)
		return a
	end

	local function of(a, name: string, player: any?): { any }
		local list = {}
		for _, entry in a.facts do
			if entry.name == name and (player == nil or entry.player == player) then
				table.insert(list, entry.fact)
			end
		end
		return list
	end

	local function basic(a, player)
		a.env.nextToBoss(player)
		a.env.advance(a.env.GameConfig.Combat.BasicCooldown)
		a.env.fire("BasicAttack", player)
	end

	---------------------------------------------------------------- DamageDealt
	T.test("killing hit: one fact, no overkill, killing = true, context filled", function()
		local a = arena(1)
		basic(a, a.p[1])
		local first = of(a, "DamageDealt")[1]
		T.eq(first.amount, a.env.GameConfig.Combat.BasicDamage)
		T.eq(first.killing, false)
		T.eq(first.delivery, "Hit")
		T.eq(first.abilityId, nil, "basic attack has no ability")
		T.eq(first.category, "Standard")
		T.eq(first.kind, "Public")
		T.eq(first.target, "Boss")
		T.ok(type(first.at) == "number" and type(first.factId) == "number")
		T.eq(#first.attributed, 0, "no buff exists: nothing attributed")

		a.boss.humanoid.Health = 3 -- less than one hit
		basic(a, a.p[1])
		local hits = of(a, "DamageDealt")
		T.eq(#hits, 2, "the killing hit is a single fact")
		T.eq(hits[2].amount, 3, "no overkill")
		T.eq(hits[2].killing, true)
		T.ok(hits[2].factId > hits[1].factId, "factId grows")
		basic(a, a.p[1])
		T.eq(#of(a, "DamageDealt"), 2, "nothing after death")
	end)

	T.test("soloHealth is the boss's health against the author alone; normalized = amount / soloHealth", function()
		local a = arena(2)
		local strong = a.p[2]
		a.env.server("PlayerStatsService").setSource(strong, "TestPower", { { stat = "Damage", kind = "flat", value = 2 } })
		a.env.advance(1.1) -- rescale with the stronger player
		basic(a, a.p[1])
		basic(a, strong)
		local base = a.boss.config.maxHealth
		local weakFact, strongFact = of(a, "DamageDealt", a.p[1])[1], of(a, "DamageDealt", strong)[1]
		T.eq(weakFact.soloHealth, a.Scaling.soloHealth(base, a.p[1]))
		T.eq(weakFact.soloHealth, base, "a base player alone faces the base health")
		T.ok(strongFact.soloHealth > weakFact.soloHealth, "a stronger author is normalised by a bigger boss")
		T.ok(a.boss.humanoid.MaxHealth > weakFact.soloHealth, "the shared boss is bigger than either solo boss")
		T.near(weakFact.normalized, weakFact.amount / weakFact.soloHealth, 1e-9)
		T.near(strongFact.normalized, strongFact.amount / strongFact.soloHealth, 1e-9)
	end)

	T.test("encounterKey: run + encounter id, different for every encounter", function()
		local a = arena(1)
		basic(a, a.p[1])
		local key1 = of(a, "DamageDealt")[1].encounterKey
		T.eq(key1, `{a.Facts.run()}:{a.boss.encounter.id}`)
		T.ok(a.Facts.run() ~= "", "run is never empty")
		a.boss.humanoid.Health = 1
		basic(a, a.p[1])
		a.env.advance(a.env.GameConfig.Arena.CleanupDelay + 1)
		assert(a.env.summon(a.p[1]).ok)
		a.env.sturdy(a.p[1])
		a.env.advance(1.1)
		basic(a, a.p[1])
		local hits = of(a, "DamageDealt")
		T.ok(hits[#hits].encounterKey ~= key1, "second encounter has its own key")
	end)

	---------------------------------------------------------------- Fireball: area + Burn
	T.test("Fireball: one Area fact for the burst, StatusApplied once, one Status fact per Burn tick", function()
		local a = arena(1, "Fireball")
		local env, player = a.env, a.p[1]
		local def = env.shared("Config.Abilities").Fireball
		a.boss.config.maxHealth = 1e5
		env.advance(1.1)
		env.place(player, a.model.PrimaryPart.Position + V3(20, 0, 0))
		env.fire("UseAbility", player, 1, V3(-1, 0, 0))
		env.advance(def.castTime + 1 + def.status.duration + 0.2)

		local hits = of(a, "DamageDealt")
		local areas, ticks = {}, {}
		for _, hit in hits do
			T.eq(hit.abilityId, "Fireball")
			T.eq(hit.element, "Fire")
			T.eq(hit.derived, nil, "no derived element exists yet")
			table.insert(if hit.delivery == "Area" then areas else ticks, hit)
		end
		T.eq(#areas, 1, "one boss in the blast: one fact")
		T.eq(areas[1].amount, def.damage)
		T.eq(#ticks, def.status.duration / def.status.interval, "one fact per tick")
		for _, tick in ticks do
			T.eq(tick.delivery, "Status")
			T.eq(tick.statusId, "Burn")
			T.eq(tick.amount, def.status.damage)
		end
		local applied = of(a, "StatusApplied")
		T.eq(#applied, 1)
		T.eq(applied[1].statusId, "Burn")
		T.eq(applied[1].kind, "DoT")
		T.eq(applied[1].encounterKind, "Public")
		T.eq(applied[1].duration, def.status.duration)
		T.eq(applied[1].abilityId, "Fireball")
	end)

	---------------------------------------------------------------- PlayerDamaged + Dodged
	-- Earth Slam (a circle around the boss) cast for real by BossAbilityService.
	local function slam(a)
		local service = a.env.server("BossAbilityService")
		local root = a.model.PrimaryPart
		a.env.scheduler.task.spawn(function()
			service.cast(a.boss, "EarthSlam", root, a.env.root(a.p[1]), function()
				return a.boss:IsAlive()
			end)
		end)
		return a.env.shared("Config.BossAbilities").EarthSlam
	end

	T.test("dodges: valid only inside at the telegraph + Dash during the windup + not hit; PlayerDamaged after reduction", function()
		local a = arena(5)
		local env, p = a.env, a.p
		local center = a.model.PrimaryPart.Position
		local dashed, walked, stayed, outside, early = p[1], p[2], p[3], p[4], p[5]
		env.server("PlayerStatsService").setSource(stayed, "TestArmor", { { stat = "DamageReduction", kind = "flat", value = 0.25 } })
		for index, player in p do
			env.place(player, center + V3(4, 0, index - 3))
		end
		env.place(outside, center + V3(40, 0, 0))
		env.fire("UseAbility", early, "Dash", V3(1, 0, 0)) -- dashed BEFORE the telegraph
		env.advance(0.1)

		local def = slam(a)
		env.advance(0.1)
		for _, player in { dashed, stayed, outside } do
			env.fire("UseAbility", player, "Dash", V3(1, 0, 0))
		end
		for _, player in { dashed, walked, early } do
			env.place(player, center + V3(40, 0, 0)) -- out of the area in time
		end
		env.advance(def.windup + 0.2)

		local dodges = of(a, "Dodged")
		T.eq(#dodges, 1, "only the player who dashed out")
		T.eq(of(a, "Dodged", dashed)[1].bossAbilityId, "EarthSlam")
		T.eq(dodges[1].viaAbilityId, "Dash")
		T.eq(dodges[1].element, nil, "the Dash has no element")
		T.eq(dodges[1].windup, def.windup)
		T.ok(dodges[1].encounterKey ~= nil)

		local hit = of(a, "PlayerDamaged")
		T.eq(#hit, 1, "only who stayed inside was hit")
		T.eq(hit[1].target, stayed)
		local raw = math.floor(a.boss:GetDamage() * def.damageMult)
		T.near(hit[1].amount, raw * 0.75, 1e-6, "after DamageReduction")
		T.near(hit[1].prevented, raw * 0.25, 1e-6)
		T.eq(hit[1].bossAbilityId, "EarthSlam")
		T.near(hit[1].normalized, hit[1].amount / env.humanoid(stayed).MaxHealth, 1e-12)
		T.eq(a.Ledger.get(dodges[1].encounterKey, dashed.UserId).dodges, 1)
		T.near(a.Ledger.get(dodges[1].encounterKey, stayed.UserId).taken, hit[1].normalized, 1e-12)
	end)

	T.test("no dodge without a real attack, nor from an attack that never resolves", function()
		local a = arena(1)
		local env, player = a.env, a.p[1]
		env.place(player, a.model.PrimaryPart.Position + V3(4, 0, 0))
		env.fire("UseAbility", player, "Dash", V3(1, 0, 0)) -- no attack at all
		env.advance(1)
		T.eq(#of(a, "Dodged"), 0)

		env.advance(env.GameConfig.Combat.Dash.cooldown)
		local service = env.server("BossAbilityService")
		local active = true
		env.scheduler.task.spawn(function()
			service.cast(a.boss, "EarthSlam", a.model.PrimaryPart, env.root(player), function()
				return active
			end)
		end)
		env.advance(0.1)
		env.fire("UseAbility", player, "Dash", V3(1, 0, 0))
		env.place(player, a.model.PrimaryPart.Position + V3(40, 0, 0))
		active = false -- the attack is cancelled before it resolves
		env.advance(2)
		T.eq(#of(a, "Dodged"), 0)
	end)

	T.test("a dodge counts once per cast: a whole Barrage dodged strike after strike is one fact", function()
		local a = arena(1)
		local env, player = a.env, a.p[1]
		env.GameConfig.Combat.Dash.cooldown = 0 -- several dashes inside one cast
		local def = env.shared("Config.BossAbilities").StormCall
		def.spread = def.radius * 0.5 -- every strike lands on the player
		local service = env.server("BossAbilityService")
		env.place(player, a.model.PrimaryPart.Position + V3(10, 0, 0))
		env.scheduler.task.spawn(function()
			service.cast(a.boss, "StormCall", a.model.PrimaryPart, env.root(player), function()
				return a.boss:IsAlive()
			end)
		end)
		for step = 1, def.count do
			env.advance(0.05)
			env.fire("UseAbility", player, "Dash", V3(1, 0, 0))
			env.place(player, a.model.PrimaryPart.Position + V3(step * 12 - 30, 0, 0)) -- a new spot every time
			env.advance(def.interval - 0.05)
		end
		env.advance(def.windup + 1)
		T.eq(#of(a, "PlayerDamaged"), 0, "every strike missed")
		T.eq(#of(a, "Dodged"), 1, "one dodge for the whole cast")
	end)

	---------------------------------------------------------------- EncounterEnded + ledger
	T.test("EncounterEnded: once per participant with the ledger; drop eligibility unchanged", function()
		local a = arena(2)
		local env, p = a.env, a.p
		basic(a, p[1])
		basic(a, p[1])
		local key = of(a, "DamageDealt")[1].encounterKey
		T.ok(a.Ledger.get(key, p[1].UserId).damage > 0, "readable while the fight lasts")
		a.boss.humanoid.Health = 2
		basic(a, p[1])
		env.advance(0.5)

		local ended = of(a, "EncounterEnded")
		T.eq(#ended, 2, "one per participant")
		T.eq(#of(a, "EncounterEnded", p[1]), 1)
		T.eq(#of(a, "EncounterEnded", p[2]), 1)
		local mine, theirs = of(a, "EncounterEnded", p[1])[1], of(a, "EncounterEnded", p[2])[1]
		T.eq(mine.result, "Victory")
		T.eq(mine.encounterKey, key)
		T.ok(mine.duration > 0)
		T.eq(mine.summary.killingBlow, true, "the killing fact made it into the ledger")
		local total = 0
		for _, hit in of(a, "DamageDealt", p[1]) do
			total += hit.normalized
		end
		T.near(mine.summary.damage, total, 1e-9)
		T.near(mine.summary.damageByElement.Fire or 0, 0, 0, "basic attacks have no element")
		T.eq(mine.summary.snapshot.level, env.server("ProgressionService").getLevel(p[1]))
		T.eq(mine.summary.snapshot.category, "Standard")
		T.ok(mine.summary.snapshot.power > 0 and mine.summary.snapshot.totalPower > 0)
		T.eq(theirs.summary.damage, 0)
		T.eq(a.Ledger.get(key, p[1].UserId), nil, "cleared when the encounter ends")
		T.eq(#of(a, "BossDefeated", p[1]), 1, "the killer had >= 5% of the life: rewarded")
		T.eq(#of(a, "BossDefeated", p[2]), 0, "a participant without 5% is still not rewarded")
		env.advance(10)
		T.eq(#of(a, "EncounterEnded"), 2, "never announced twice")
	end)

	T.test("EncounterEnded result: Wipe after a group defeat (deaths in the ledger), Ended when stopped", function()
		local a = arena(1)
		local env = a.env
		env.kill(a.p[1])
		env.advance(env.GameConfig.Arena.WipeCheckDelay + 0.5)
		local ended = of(a, "EncounterEnded")
		T.eq(#ended, 1)
		T.eq(ended[1].result, "Wipe")
		T.eq(ended[1].summary.deaths, 1)

		local b = arena(1)
		b.env.server("ArenaService").forceEnd()
		b.env.advance(0.5)
		T.eq(of(b, "EncounterEnded")[1].result, "Ended")
	end)

	---------------------------------------------------------------- attribution (synthetic)
	T.test("SIMULATED attribution formula: removed * (1 - 1/M), split by ln(m), no self-credit, never above removed", function()
		local env = T.env()
		local F = env.server("Progression.StatFormulas")
		local parts = F.attributeDamage(100, {
			{ userId = 2, kind = "buff", mult = 1.2 },
			{ userId = 3, kind = "debuff", mult = 1.1 },
			{ userId = 1, kind = "buff", mult = 1.5 }, -- the attacker's own: counts in M, no credit
			{ userId = 4, kind = "buff", mult = 0.8 }, -- not an increase: ignored
			{ userId = 5, kind = "buff", mult = 0 / 0 }, -- invalid: ignored
		}, 1)
		T.eq(#parts, 2)
		local attributable = 100 * (1 - 1 / (1.2 * 1.1 * 1.5))
		local logs = math.log(1.2) + math.log(1.1) + math.log(1.5)
		T.eq(parts[1].userId, 2)
		T.near(parts[1].amount, attributable * math.log(1.2) / logs, 1e-9)
		T.eq(parts[2].kind, "debuff")
		T.near(parts[2].amount, attributable * math.log(1.1) / logs, 1e-9)
		T.ok(parts[1].amount + parts[2].amount < 100)
		-- however many supporters, the total stays below the damage removed
		local many = {}
		for userId = 2, 60 do
			table.insert(many, { userId = userId, kind = "buff", mult = 3 })
		end
		local sum = 0
		for _, part in F.attributeDamage(50, many, 1) do
			sum += part.amount
		end
		T.ok(sum <= 50 and sum > 49.9)
		T.eq(#F.attributeDamage(50, {}, 1), 0)
		T.eq(#F.attributeDamage(0, many, 1), 0)
		-- a tiny buff on a strong player is a tiny credit, not the hit
		local tiny = F.attributeDamage(1000, { { userId = 2, kind = "buff", mult = 1.01 } }, 1)
		T.near(tiny[1].amount, 1000 * (1 - 1 / 1.01), 1e-9)
	end)

	T.test("SIMULATED buff source: the damageBoss hook fills `attributed` and the ledger, both sides", function()
		local a = arena(2)
		local supporter = a.p[2]
		a.Facts.addModifierSource("SyntheticBuff", function(attacker)
			return if attacker == a.p[1] then { { userId = supporter.UserId, kind = "buff", mult = 1.25 } } else {}
		end)
		basic(a, a.p[1])
		a.Facts.removeModifierSource("SyntheticBuff")
		local hit = of(a, "DamageDealt", a.p[1])[1]
		T.eq(#hit.attributed, 1)
		T.near(hit.attributed[1].amount, hit.amount * (1 - 1 / 1.25), 1e-9)
		T.ok(hit.attributed[1].amount < hit.amount)
		local ledger = a.Ledger.get(hit.encounterKey, supporter.UserId)
		T.near(ledger.attributedBuff, hit.attributed[1].normalized, 1e-12)
		T.ok(a.Ledger.get(hit.encounterKey, a.p[1].UserId).supportReceived[supporter.UserId] > 0)
		basic(a, a.p[1])
		T.eq(#of(a, "DamageDealt", a.p[1])[2].attributed, 0, "nothing once the source is gone")
	end)

	T.test("SIMULATED heal/absorb/interrupt facts land in the ledger; capabilities say they do not exist", function()
		local env = T.env()
		local Facts, Ledger = env.server("Combat.CombatFacts"), env.server("Combat.EncounterLedger")
		local p1, p2 = env.addPlayer(1), env.addPlayer(2)
		Ledger.open("k")
		Ledger.recordFact("HealDone", 1, { encounterKey = "k", beneficiary = p1, normalized = 0.1 })
		Ledger.recordFact("HealDone", 1, { encounterKey = "k", beneficiary = p2, normalized = 0.2 })
		Ledger.recordFact("DamageAbsorbed", 1, { encounterKey = "k", beneficiary = p2, normalized = 0.05 })
		Ledger.recordFact("Interrupted", 1, { encounterKey = "k" })
		Ledger.recordFact("Dodged", 1, { encounterKey = "closed" }) -- unknown encounter: ignored
		local entry = Ledger.get("k", 1)
		T.near(entry.healingSelf, 0.1, 1e-12)
		T.near(entry.healingOthers, 0.2, 1e-12)
		T.near(entry.absorbed, 0.05, 1e-12)
		T.eq(entry.interrupts, 1)
		T.eq(Ledger.get("closed", 1), nil)
		T.eq(Facts.Capabilities.Damage and Facts.Capabilities.Burn and Facts.Capabilities.Dodge, true)
		T.eq(Facts.Capabilities.Heal or Facts.Capabilities.Absorb or Facts.Capabilities.Buff or Facts.Capabilities.Interrupt, false)
		local names = env.server("GameEvents").Names
		for _, name in { "HealDone", "DamageAbsorbed", "Interrupted", "BuffApplied", "DebuffApplied" } do
			T.eq(names[name], nil, `{name} is contract only`)
		end
	end)

	---------------------------------------------------------------- server only / consumers
	T.test("facts come only from the server: nothing a client sends makes one", function()
		local a = arena(1)
		local env, player = a.env, a.p[1]
		env.place(player, a.model.PrimaryPart.Position + V3(40, 0, 0))
		env.advance(1)
		env.fire("BasicAttack", player) -- out of range
		env.fire("UseAbility", player, "Dodged", V3(1, 0, 0))
		env.fire("UseAbility", player, "Burn", V3(1, 0, 0))
		env.invoke("Reroll", player, "DamageDealt")
		env.advance(2)
		T.eq(#a.facts, 0)
		T.eq(env.find("ReplicatedStorage.Shared"):FindFirstChild("GameEvents"), nil, "the event bus is not replicated")
		T.eq(env.find("ReplicatedStorage.Remotes"):FindFirstChild("DamageDealt"), nil)
	end)

	T.test("quest listeners still read DamageDealt the same way", function()
		local a = arena(1)
		basic(a, a.p[1])
		local hit = of(a, "DamageDealt")[1]
		local DealDamage = a.env.server("Quests.ObjectiveTypes").Types.DealDamage
		T.eq(DealDamage.amount({}, hit), hit.amount)
		T.eq(DealDamage.amount({ basic = true }, hit), hit.amount)
		T.eq(DealDamage.amount({ element = "Fire" }, hit), 0)
	end)
end
