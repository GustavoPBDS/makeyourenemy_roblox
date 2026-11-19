-- Game Design V2 Phase 2, stage M-B: Mastery wired to the REAL combat facts of
-- stage E-A (arena, remotes, Fireball, Burn, boss abilities), the GetMastery read
-- remote, the Owner Panel actions and the cycle validator (contract 6.3, 6.4, 10).
-- No Wind skill exists: the Wind hit after a real dodge is SIMULATED (a
-- synthetic DamageDealt in the E-A format), and so marked.
return function(T)
	local V3 = T.Vector3.new

	-- One player in the arena with Fireball in slot 1; `catalog` replaces the
	-- DevMode test proofs (nil keeps the real Config/Mastery.TestProofs).
	local function arena(catalog: any?, prepare: ((env: any) -> ())?)
		local env = T.env()
		env.random.force = 0.99
		if catalog then
			env.shared("Config.Mastery").TestProofs = catalog
		end
		env.server("Admin.AdminConfig").OwnerUserId = 1
		if prepare then
			prepare(env)
		end
		env.boot({ ai = false })
		local player = env.addPlayer(1)
		env.equip(player, 1, "Fireball")
		assert(env.summon(player).ok)
		env.sturdy(player)
		local a = {
			env = env,
			player = player,
			model = env.bossModels()[1],
			boss = env.arenaBoss(player),
			facts = {},
			Mastery = env.server("MasteryService"),
			Data = env.server("PlayerDataService"),
			Math = env.server("Mastery.MasteryMath"),
			config = env.shared("Config.Mastery"),
			def = env.shared("Config.Abilities").Fireball,
		}
		for _, name in { "DamageDealt", "StatusApplied", "Dodged", "EncounterEnded", "BossDefeated" } do
			env.server("GameEvents").on(name, function(who, fact)
				table.insert(a.facts, { name = name, player = who, fact = fact })
			end)
		end
		env.advance(1.1) -- an arena tick: a participant
		function a.entry(element: string, track: string?): any
			local section = a.Data.getSection(player, "mastery")
			local data = if track == "official" then section else section.test
			return data and data.elements and data.elements[element]
		end
		function a.total(element: string): number
			local entry = a.entry(element)
			return if entry then a.Math.cum(entry.level) + entry.xp else 0
		end
		function a.fireball()
			env.place(player, a.model.PrimaryPart.Position + V3(20, 0, 0))
			env.advance(a.def.cooldown + 0.1)
			env.fire("UseAbility", player, 1, V3(-1, 0, 0))
		end
		function a.of(name: string): { any }
			local list = {}
			for _, item in a.facts do
				if item.name == name then
					table.insert(list, item.fact)
				end
			end
			return list
		end
		return a
	end

	T.test("real Fireball: the burst (Area) and each Burn tick (Status) give Fire MXP by their own rule; kind = DoT is not read", function()
		local a = arena()
		a.fireball()
		a.env.advance(a.def.castTime + 1 + a.def.status.duration + 0.2)
		local expected, areas, ticks = 0, 0, 0
		for _, hit in a.of("DamageDealt") do
			T.eq({ hit.element, hit.category, hit.encounterKind }, { "Fire", "Standard", "Public" })
			if hit.delivery == "Area" then
				areas += 1
			elseif hit.delivery == "Status" and hit.statusId == "Burn" then
				ticks += 1
			end
			expected += 50 * hit.normalized * a.config.CategoryMult.Standard -- Explosion and Burn: 50 per 1.0
		end
		T.eq({ areas, ticks }, { 1, a.def.status.duration / a.def.status.interval })
		local applied = a.of("StatusApplied")[1]
		T.eq({ applied.kind, applied.encounterKind, applied.category }, { "DoT", "Public", "Standard" }, "the status kind and the encounter's kind travel apart")
		T.ok(expected > 1, "the fight gave MXP to count")
		T.near(a.total("Fire"), math.floor(expected + 1e-9), 1, "MXP = sum of rule * normalized (fractions carried)")
		T.eq(a.entry("Fire", "official"), nil, "DevMode: the official track receives nothing")
		local view = a.Mastery.describe(a.player)
		T.eq({ view.track, view.elements.Fire.open.id, view.elements.Fire.open.available }, { "test", "TestFire05", true })
		-- display fields of the Mastery UI: the reserve limit is B -> B + Step, the stage comes from the level
		T.eq({ view.elements.Fire.reserveCap, view.elements.Fire.stage }, { a.Math.cum(10) - a.Math.cum(5), "Apprentice" })
		T.eq({ a.Math.reserveCap(95), a.Math.stage(0), a.Math.stage(21), a.Math.stage(100) }, { 0, "Apprentice", "Adept", "Grandmaster" })
	end)

	T.test("Phase 3: the Mastery bonus (GainModifiers) multiplies natural MXP of a real Fireball, not admin grants", function()
		local a = arena()
		a.env.server("Economy.GainModifiers").setSource(a.player, "Potion", "Mastery", 0.35)
		a.fireball()
		a.env.advance(a.def.castTime + 1 + a.def.status.duration + 0.2)
		local expected = 0
		for _, hit in a.of("DamageDealt") do
			expected += 50 * hit.normalized * a.config.CategoryMult.Standard * 1.35
		end
		T.ok(expected > 1)
		T.near(a.total("Fire"), math.floor(expected + 1e-9), 1, "natural MXP x 1.35")
		local before = a.total("Water")
		local admin = a.env.server("AdminService")
		admin.handle(a.player, "AddMasteryXpWater", 1, 50)
		T.eq(a.total("Water") - before, 50, "an admin grant is never multiplied")
	end)

	T.test("real Dash dodge gives no Wind MXP; a SIMULATED Wind hit within the window credits it once, in the same encounter", function()
		local a = arena()
		local env, player = a.env, a.player
		local center = a.model.PrimaryPart.Position
		env.place(player, center + V3(4, 0, 0))
		local service = env.server("BossAbilityService")
		env.scheduler.task.spawn(function()
			service.cast(a.boss, "EarthSlam", a.model.PrimaryPart, env.root(player), function()
				return a.boss:IsAlive()
			end)
		end)
		env.advance(0.1)
		env.fire("UseAbility", player, "Dash", V3(1, 0, 0))
		env.place(player, center + V3(40, 0, 0))
		env.advance(env.shared("Config.BossAbilities").EarthSlam.windup + 0.2)
		local dodge = a.of("Dodged")[1]
		T.ok(dodge ~= nil, "a real, valid dodge")
		T.eq(a.entry("Wind"), nil, "the Dash alone gives nothing (A2)")
		local function windHit(key: any)
			env.server("GameEvents").fire("DamageDealt", player, { amount = 1, normalized = 0.1, element = "Wind", ability = { element = "Wind" }, delivery = "Hit", category = "Standard", encounterKind = "Public", encounterKey = key })
			env.advance(0.01)
		end
		windHit("other:1")
		T.eq(a.total("Wind"), 5, "another encounter: the damage only")
		windHit(dodge.encounterKey)
		T.eq(a.total("Wind"), 5 + 5 + a.config.Sources.Dodge, "same encounter, within 3 s: damage + the dodge")
		windHit(dodge.encounterKey)
		T.eq(a.total("Wind"), 5 + 5 + a.config.Sources.Dodge + 5, "the dodge is credited once")
	end)

	T.test("the killing blow is read before EncounterEnded: an encounter-scope FinalBlow proof completes; the 5% rule unchanged", function()
		local a = arena({ Fire = { [5] = { id = "K05", name = "kill", objectives = { { id = "k", type = "FinalBlow", element = "Fire", count = 1, scope = "encounter" } } } } })
		a.boss.humanoid.Health = 2
		a.fireball()
		a.env.advance(a.def.castTime + 1)
		local order = {}
		for _, item in a.facts do
			if item.name ~= "StatusApplied" then
				table.insert(order, if item.name == "DamageDealt" then (if item.fact.killing then "Kill" else "Hit") else item.name)
			end
		end
		T.eq(order[1], "Kill")
		T.ok(table.find(order, "EncounterEnded") ~= nil and table.find(order, "EncounterEnded") > table.find(order, "Kill"), "EncounterEnded after the killing fact")
		local fire = a.entry("Fire")
		T.eq(fire.gate, 5, "the proof of 5 was completed inside the encounter")
		T.eq(#a.of("BossDefeated"), 0, "2 HP removed is below 5% of the health: no reward, the 5% rule unchanged")
		T.eq(#a.of("EncounterEnded"), 1)
	end)

	T.test("a fact nothing credits nor listens to (PlayerDamaged) leaves the profile untouched", function()
		local a = arena()
		local before = a.Data.getSnapshot(a.player)
		a.env.server("GameEvents").fire("PlayerDamaged", a.player, { amount = 5, normalized = 0.05, category = "Standard", encounterKind = "Public", encounterKey = "run:1" })
		a.env.advance(0.01)
		T.eq(a.Data.getSnapshot(a.player), before)
	end)

	T.test("progress format comes from the server: normalized damage = percent at zero, fraction and complete; counts = count", function()
		local env = T.env()
		local P = env.server("Mastery.MasteryProofs")
		local index = P.index(env.shared("Config.Mastery").TestProofs)
		local five, ten = index.byElement.Fire[5], index.byElement.Fire[10]
		local function at(value: number?)
			return { level = 0, xp = 0, gate = 0, counters = value and { progress = { ["TestFire05/damage"] = value } } }
		end
		T.eq(P.progress(five, at(nil)).damage, { value = 0, target = 1, format = "percent" }, "zero is 0% / 100%, not 0 / 1")
		T.eq(P.progress(five, at(0.4)).damage, { value = 0.4, target = 1, format = "percent" }, "fraction")
		T.eq(P.progress(five, at(1)).damage.format, "percent", "complete (a whole value) is still a percentage")
		T.eq(P.progress(five, at(1)).damage.value, 1)
		T.eq(P.progress(ten, { level = 5, xp = 0, gate = 5 }).blows, { value = 0, target = 2, format = "count" }, "final blows are counted")
	end)

	T.test("GetMastery: read only, ignores hostile arguments, rate limited, off when no track runs", function()
		local a = arena()
		local env, player = a.env, a.player
		a.fireball()
		env.advance(a.def.castTime + 1 + a.def.status.duration + 0.5)
		local before = a.Data.getSnapshot(player)
		env.advance(1)
		local answer = env.invoke("GetMastery", player, { level = 100 }, "Fire", math.huge)
		T.eq(answer.ok, true)
		T.eq(answer.mastery.track, "test")
		T.eq(answer.mastery.elements.Fire.level, a.entry("Fire").level)
		T.eq(answer.mastery.elements.Fire.buff.stat, "Damage")
		T.eq(env.invoke("GetMastery", player).reason, "TooFast")
		T.eq(a.Data.getSnapshot(player), before, "nothing changed")
		env.GameConfig.DevMode = false
		env.advance(1)
		T.eq(env.invoke("GetMastery", player).reason, "MasteryOff", "production with Enabled = false")
		env.GameConfig.DevMode = true
	end)

	T.test("Owner Panel: MXP respects the reserve, only an open available proof completes, reset needs confirmation", function()
		local a = arena()
		local env, player = a.env, a.player
		local function admin(action: string, value: any?, confirm: any?)
			env.advance(env.server("Admin.AdminConfig").ActionCooldown + 0.01)
			local result = env.invoke("AdminRequest", player, action, player.UserId, value, confirm)
			return { result.ok, result.reason }, result
		end
		local before = a.total("Fire")
		local _, result = admin("AddMasteryXpFire", 100000)
		T.eq(result.ok, true)
		local fire = a.entry("Fire")
		T.eq({ fire.level, fire.gate }, { 4, 0 }, "blocked at 4 by the proof of 5")
		T.eq(a.Math.cum(fire.level) + fire.xp, math.min(before + 100000, a.Math.cum(10)), "reserve capped at cum(10), the rest discarded")
		T.eq(admin("CompleteMasteryProofFire"), { true, nil })
		fire = a.entry("Fire")
		T.eq({ fire.gate, fire.level }, { 5, 9 }, "the reserve is applied up to the next proof")
		admin("CompleteMasteryProofFire") -- 10 (open scope, available)
		admin("CompleteMasteryProofFire") -- 15
		admin("AddMasteryXpFire", 100000)
		fire = a.entry("Fire")
		T.eq({ fire.gate, fire.level }, { 15, 19 })
		T.eq(admin("CompleteMasteryProofFire"), { false, "Content:Enhanced" }, "an unavailable proof is never completed")
		T.eq(admin("CompleteMasteryProofWater"), { false, "NotDefined" }, "a missing proof neither")
		T.eq(env.server("PlayerStatsService").get(player).Damage - env.shared("Config.PlayerStats").Base.Damage, 3 * a.config.Buffs.Fire.value, "three milestones of MasteryTest")
		local _, info = admin("AddMasteryXpFire", 1)
		T.eq(info.data.target.mastery.elements.Fire.open.reason, "Content:Enhanced", "the panel shows why")
		T.eq(admin("ResetMastery"), { false, "NeedsConfirmation" })
		T.eq(admin("ResetMastery", nil, true), { true, nil })
		T.eq(a.entry("Fire").level, 0)
		T.eq(a.entry("Fire", "official"), nil, "the official track never touched")
	end)

	T.test("validator: cycles between proofs and skill Mastery requirements; capabilities; player requirements", function()
		local env = T.env()
		local P = env.server("Mastery.MasteryProofs")
		local function proof(id: string, requirements: any?, requires: any?)
			return { id = id, name = id, requirements = requirements, requires = requires, objectives = { { id = "k", type = "FinalBlow", scope = "open" } } }
		end
		local abilities = env.shared("Config.Abilities")
		abilities.SynS = { name = "S", element = "Fire", requirements = { level = 1, mastery = { Fire = 40 } } }
		abilities.SynT = { name = "T", element = "Fire", requirements = { mastery = { Fire = 39 } } }
		local function problems(catalog)
			return table.concat(P.validate(catalog, abilities), "\n")
		end
		T.ok(string.find(problems({ Fire = { [40] = proof("F40", { abilities = { "SynS" } }) } }), "cycle: Fire[40] -> Fire[40]", 1, true) ~= nil, "Fire 40 needs S, S needs Fire 40")
		T.eq(problems({ Fire = { [40] = proof("F40", { abilities = { "SynT" } }) } }), "", "S needs Fire 39 < 40: fine")
		T.ok(string.find(problems({ Fire = { [10] = proof("F10", { mastery = { Water = 10 } }) }, Water = { [10] = proof("W10", { mastery = { Fire = 12 } }) } }), "cycle:", 1, true) ~= nil, "between elements")
		T.eq(problems({ Fire = { [10] = proof("F10", { mastery = { Water = 10 } }) }, Water = { [10] = proof("W10", { mastery = { Fire = 9 } }) } }), "")
		T.ok(string.find(problems({ Fire = { [5] = proof("F05", { mastery = { Plasma = 3 } }) } }), "unknown element Plasma", 1, true) ~= nil)
		T.eq(problems({ Fire = { [5] = proof("F05", nil, { "Heal", "Damage" }) } }), "", "capabilities are valid tags")
		local index = P.index({ Fire = { [5] = proof("F05", nil, { "Heal" }) }, Water = { [5] = proof("W05", nil, { "Damage" }) } })
		T.eq({ P.availability(index.byElement.Fire[5]) }, { false, "Capability:Heal" }, "no healing mechanic: unavailable")
		T.eq({ P.availability(index.byElement.Water[5]) }, { true, nil })
	end)

	T.test("a done proof waits for the player's requirements (Mastery of another element)", function()
		local catalog = { Fire = { [5] = { id = "R05", name = "r", requirements = { mastery = { Water = 1 } }, objectives = { { id = "d", type = "DealDamage", element = "Fire", normalized = true, count = 0.01, scope = "cumulative" } } } } }
		local a = arena(catalog)
		a.fireball()
		a.env.advance(a.def.castTime + 1)
		T.eq(a.entry("Fire").gate, 0, "objective done, requirement not met: not completed")
		local open = a.Mastery.describe(a.player).elements.Fire.open
		T.eq(open.requirements, { { text = "Reach Water Mastery 1", met = false } })
		a.env.server("GameEvents").fire("DamageDealt", a.player, { amount = 1, normalized = 2, element = "Water", ability = { element = "Water" }, delivery = "Hit", category = "Standard", encounterKey = "x:1" })
		a.env.advance(0.01)
		T.ok(a.entry("Water").level >= 1)
		a.fireball()
		a.env.advance(a.def.castTime + 1)
		T.eq(a.entry("Fire").gate, 5, "completed by the next fact once Water 1 is reached")
	end)
end
