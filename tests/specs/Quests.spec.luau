-- Quest System V1: progress from server events, steps, secrets, prerequisites,
-- world objects and regions, rewards, persistence and the client boundary.
-- Every quest, skill and world object here is a test fixture: no official quest
-- exists yet. Each test builds its own catalog.
return function(T)
	local V3 = T.Vector3.new
	local AIM = V3(-1, 0, 0)

	local function addSkill(env, id: string, fields: { [string]: any }?)
		local catalog = env.shared("Config.Abilities")
		local def = table.clone(catalog.EnergyBlast)
		def.provisional = nil
		def.name = id
		for key, value in fields or {} do
			def[key] = value
		end
		catalog[id] = def
	end

	-- A quest definition; `objectives` is a shortcut for a single step.
	local function quest(fields: { [string]: any })
		local def = { name = fields.name or "Test quest", description = "A quest that only exists in tests." }
		for key, value in fields do
			def[key] = value
		end
		if def.objectives then
			def.steps = { { description = "Only step", objectives = def.objectives } }
			def.objectives = nil
		end
		return def
	end

	-- Real server whose quest catalog is exactly `quests`.
	local function game(count: number, quests: { [string]: any }, prepare: ((env: any) -> ())?)
		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
		addSkill(env, "TestFlame", { element = "Fire", damage = 11, cooldown = 4 })
		addSkill(env, "TestWave", { element = "Water", damage = 23, cooldown = 6 })
		addSkill(env, "TestGuard", { rarity = "Common" }) -- gets one substat roll when obtained
		addSkill(env, "TestElite", { requirements = { level = 10 } })
		local catalog = env.shared("Config.Quests")
		table.clear(catalog)
		for id, def in quests do
			catalog[id] = def
		end
		if prepare then
			prepare(env)
		end
		env.boot({ ai = false })
		local players = {}
		for userId = 1, count do
			players[userId] = env.addPlayer(userId)
		end
		return {
			env = env,
			p = players,
			Quests = env.server("QuestService"),
			Progression = env.server("ProgressionService"),
			Stats = env.server("PlayerStatsService"),
			Combat = env.server("CombatService"),
			Data = env.server("PlayerDataService"),
			LevelMath = env.server("Progression.LevelMath"),
			rules = env.GameConfig.Quests,
			at = function(x: number, z: number?) -- a spot of the hub, away from everything else
				return env.MAP.hub + V3(x, 3, z or 60)
			end,
		}
	end

	local function view(g, player, questId: string)
		for _, item in g.Quests.getViews(player) do
			if item.id == questId then
				return item
			end
		end
		return nil
	end

	-- Objective values of a quest as the player sees them, step by step ("?" = hidden).
	local function shown(g, player, questId: string): { any }
		local values = {}
		for _, step in view(g, player, questId).steps do
			for _, objective in step.objectives or { { done = false } } do
				table.insert(values, if objective.text then objective.value else "?")
			end
		end
		return values
	end

	local function saved(g, player, questId: string)
		local section = g.Data.getSection(player, "quests")
		return (section.states or {})[questId] or {}
	end

	local function updates(g, player, event: string?): { any }
		local list = {}
		for _, args in g.env.sent("QuestUpdate", player) do
			if event == nil or args[1].event == event then
				table.insert(list, args[1])
			end
		end
		return list
	end

	-- { ok, reason } from the real remote, past its rate limit.
	local function action(g, player, name: any, questId: any)
		g.env.advance(g.rules.ActionCooldown + 0.01)
		local result = g.env.invoke("QuestAction", player, name, questId)
		return { result.ok, result.reason }, result
	end

	local function reachLevel(g, player, level: number)
		local total = 0
		for current = g.Progression.getLevel(player), level - 1 do
			total += g.LevelMath.xpToNext(current)
		end
		if total > 0 then
			g.Progression.grantXp(player, total - g.Progression.getXp(player))
		end
		assert(g.Progression.getLevel(player) == level)
	end

	local function fight(g, player, items: { string }?)
		local result = g.env.summon(player, items)
		assert(result.ok, tostring(result.reason))
		return assert(g.env.arenaBoss(player))
	end

	-- Kills the boss with one validated hit and waits for the arena to be free again.
	local function finish(g, player, boss)
		g.Combat.damageBoss(player, boss, 1e9)
		g.env.advance(g.env.GameConfig.Arena.CleanupDelay + 10)
	end

	local function win(g, player, items: { string }?)
		finish(g, player, fight(g, player, items))
	end

	local function basicHit(g, player)
		g.env.nextToBoss(player)
		g.env.advance(g.env.GameConfig.Combat.BasicCooldown + 0.1)
		g.env.fire("BasicAttack", player)
	end

	local function rejoin(g, player)
		local userId = player.UserId
		g.env.removePlayer(player)
		return g.env.addPlayer(userId)
	end

	---------------------------------------------------------------- progress
	T.test("cumulative quest: every objective counts at once, and it completes when all are done", function()
		local g = game(1, {
			Hunt = quest({ objectives = {
				{ id = "bosses", type = "DefeatBoss", count = 2, description = "Defeat bosses" },
				{ id = "damage", type = "DealDamage", count = 25, description = "Deal damage" },
			} }),
		})
		local player = g.p[1]
		T.eq({ view(g, player, "Hunt").status, shown(g, player, "Hunt") }, { "Active", { 0, 0 } }, "counts without being accepted")

		local boss = fight(g, player)
		basicHit(g, player)
		basicHit(g, player)
		T.eq(shown(g, player, "Hunt"), { 0, 20 }, "damage counted hit by hit")
		finish(g, player, boss)
		T.eq(shown(g, player, "Hunt"), { 1, 25 }, "the damage objective stops at its target")
		T.eq(view(g, player, "Hunt").status, "Active")
		T.eq(#updates(g, player, "Completed"), 0)

		win(g, player)
		local done = view(g, player, "Hunt")
		T.eq({ done.status, done.canClaim, shown(g, player, "Hunt") }, { "Completed", true, { 2, 25 } })
		T.eq(#updates(g, player, "Completed"), 1, "announced once")
		win(g, player)
		T.eq(shown(g, player, "Hunt"), { 2, 25 }, "a finished quest stops counting")
		T.eq(#updates(g, player, "Completed"), 1)
		T.eq(#g.env.takeErrors(), 0)
	end)

	T.test("boss objectives follow the arena's reward rule: under 5% of the damage counts for nothing", function()
		local g = game(2, { Hunt = quest({ objectives = { { id = "bosses", type = "DefeatBoss", description = "Defeat a boss" } } }) })
		local leader, passenger = g.p[1], g.p[2]
		local boss = fight(g, leader)
		g.env.pressGate(passenger)
		T.ok(g.env.arenaBoss(passenger), "the second player joined the fight")
		g.Combat.damageBoss(passenger, boss, 1) -- far below 5%
		finish(g, leader, boss)
		T.eq(shown(g, leader, "Hunt"), { 1 })
		T.eq(shown(g, passenger, "Hunt"), { 0 }, "took part, but earned no reward: no credit")
	end)

	T.test("boss filters and conditions: element, items, item count, time, no damage, no death", function()
		local g = game(2, {
			Trials = quest({ objectives = {
				{ id = "fire", type = "DefeatBoss", element = "Fire", description = "Fire boss" },
				{ id = "recipe", type = "DefeatBoss", items = { "TideOrb", "StoneFist" }, description = "Boss with two given items" },
				{ id = "big", type = "DefeatBoss", minItems = 3, description = "Boss with three items" },
				{ id = "fast", type = "DefeatBoss", maxTime = 20, description = "Quick win" },
				{ id = "clean", type = "DefeatBoss", noDamage = true, description = "Untouched" },
				{ id = "alive", type = "DefeatBoss", noDeath = true, count = 2, description = "Without dying" },
			} }),
		})
		local player, helper = g.p[1], g.p[2]

		-- A slow fight against a one-item water boss, taking a hit.
		local boss = fight(g, player, { "TideOrb" })
		g.env.advance(30)
		g.env.sturdy(player)
		g.Combat.damagePlayer(player, 5, boss)
		finish(g, player, boss)
		T.eq(shown(g, player, "Trials"), { 0, 0, 0, 0, 0, 1 }, "only 'without dying' matched")

		-- Dying in the fight, then winning it anyway (the damage share is kept).
		boss = fight(g, player, { "TideOrb" })
		g.env.pressGate(helper)
		g.Combat.damageBoss(player, boss, boss.humanoid.Health / 2)
		g.env.kill(player)
		g.Combat.damageBoss(helper, boss, 1e9)
		g.env.advance(g.env.GameConfig.Arena.CleanupDelay + 10)
		T.eq(shown(g, player, "Trials"), { 0, 0, 0, 1, 1, 1 }, "rewarded, quick and unhit, but died")
		T.eq(shown(g, helper, "Trials"), { 0, 0, 0, 1, 1, 1 }, "the helper did not die")
		g.env.respawn(player)

		-- A quick, clean win against a three-item boss with fire in it.
		win(g, player, { "EmberCore", "TideOrb", "StoneFist" })
		T.eq(shown(g, player, "Trials"), { 1, 1, 1, 1, 1, 2 })
		T.eq(view(g, player, "Trials").status, "Completed")
		T.eq(#g.env.takeErrors(), 0)
	end)

	T.test("damage and skill objectives: basic attack, a given skill, an element, and the Dash is not a skill", function()
		local g = game(1, {
			Arts = quest({ objectives = {
				{ id = "any", type = "DealDamage", count = 1e6, description = "Any damage" },
				{ id = "basic", type = "DealDamage", count = 1e6, basic = true, description = "Basic attacks" },
				{ id = "flame", type = "DealDamage", count = 1e6, skills = { "TestFlame" }, description = "With TestFlame" },
				{ id = "water", type = "DealDamage", count = 1e6, element = "Water", description = "With water skills" },
				{ id = "uses", type = "UseSkill", count = 50, description = "Use skills" },
				{ id = "fireUses", type = "UseSkill", count = 50, element = "Fire", description = "Use fire skills" },
				{ id = "dashes", type = "UseSkill", count = 50, skills = { "Dash" }, description = "Dash" },
			} }),
		})
		local player, env = g.p[1], g.env
		assert(g.Progression.unlockAbility(player, "TestFlame", "BossDrop"))
		assert(g.Progression.unlockAbility(player, "TestWave", "BossDrop"))
		env.equip(player, 1, "TestFlame")
		env.equip(player, 2, "TestWave")
		local boss = fight(g, player, { "StoneFist" })
		local bossPosition = env.bossModels()[1].PrimaryPart.Position
		local bossHealth = boss.humanoid.Health

		basicHit(g, player)
		T.eq(shown(g, player, "Arts"), { 10, 10, 0, 0, 0, 0, 0 })

		env.place(player, bossPosition + V3(15, 0, 0))
		env.fire("UseAbility", player, 1, AIM)
		env.advance(1)
		T.eq(shown(g, player, "Arts"), { 21, 10, 11, 0, 1, 1, 0 })
		env.fire("UseAbility", player, 2, AIM)
		env.advance(1)
		T.eq(shown(g, player, "Arts"), { 44, 10, 11, 23, 2, 1, 0 })

		env.fire("UseAbility", player, "Dash", AIM)
		env.advance(1)
		local after = shown(g, player, "Arts")
		T.eq({ after[5], after[6], after[7] }, { 2, 1, 1 }, "the Dash only counts where it is named")
		T.eq({ after[2], after[3], after[4] }, { 10, 11, 23 }, "dash damage is neither basic nor a skill of the filters")
		g.Combat.damageBoss(player, boss, 1e9)
		T.eq(shown(g, player, "Arts")[1], math.floor(bossHealth), "what counts is the health removed, not the overkill")
		T.eq(#env.takeErrors(), 0)
	end)

	T.test("sequential quest: a step only counts once the previous one is done", function()
		local g = game(1, {
			Path = quest({
				sequential = true,
				steps = {
					{ description = "Find the stone", objectives = { { id = "stone", type = "Interact", targets = { "Stone" }, description = "Touch the stone" } } },
					{ description = "Prove yourself", hidden = true, objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } },
					{ description = "Return", objectives = { { id = "back", type = "InteractRepeat", object = "Stone", description = "Touch the stone again" } } },
				},
			}),
			Echo = quest({
				sequential = true,
				steps = {
					{ description = "Ring once", objectives = { { id = "first", type = "InteractRepeat", object = "Bell", description = "Ring" } } },
					{ description = "Ring again", objectives = { { id = "second", type = "InteractRepeat", object = "Bell", description = "Ring" } } },
				},
			}),
		})
		local player, env = g.p[1], g.env
		local stone, bell = env.questObject("Stone", g.at(30)), env.questObject("Bell", g.at(60))
		local function statuses(questId: string)
			local list = {}
			for _, step in view(g, player, questId).steps do
				table.insert(list, step.status)
			end
			return list
		end

		win(g, player)
		T.eq(statuses("Path"), { "Active", "Locked", "Locked" })
		T.eq(saved(g, player, "Path").progress, nil, "a boss defeated before its step counts for nothing")
		T.eq(view(g, player, "Path").steps[2].text, nil, "the hidden step is not described yet")

		env.interact(player, stone)
		T.eq(statuses("Path"), { "Done", "Active", "Locked" })
		T.eq(view(g, player, "Path").steps[2].text, "Prove yourself", "revealed once reached")
		T.eq(shown(g, player, "Path"), { 1, 0, 0 }, "the same interaction did not count for the last step")
		env.interact(player, stone)
		T.eq(shown(g, player, "Path"), { 1, 0, 0 }, "step three is still closed")

		win(g, player)
		T.eq(statuses("Path"), { "Done", "Done", "Active" })
		env.interact(player, stone)
		T.eq(view(g, player, "Path").status, "Completed")

		-- One event never counts for a step and for the step it has just opened.
		env.interact(player, bell)
		T.eq(shown(g, player, "Echo"), { 1, 0 })
		env.interact(player, bell)
		T.eq(view(g, player, "Echo").status, "Completed")
	end)

	T.test("conditions of the present (level, collection) are read live, never asked from history", function()
		local g = game(1, {
			Growth = quest({ objectives = {
				{ id = "level", type = "ReachLevel", level = 5, description = "Reach level 5" },
				{ id = "own", type = "OwnSkills", count = 2, description = "Own two skills" },
				{ id = "wave", type = "UnlockSkills", skills = { "TestWave" }, description = "Unlock TestWave" },
			} }),
			Later = quest({
				sequential = true,
				steps = {
					{ description = "Open the gate", objectives = { { id = "gate", type = "Interact", targets = { "OldGate" }, description = "Open it" } } },
					{ description = "Be ready", objectives = { { id = "ready", type = "ReachLevel", level = 3, description = "Level 3" } } },
				},
			}),
		})
		local player, env = g.p[1], g.env
		T.eq(shown(g, player, "Growth"), { 1, 0, 0 }, "the current level is shown as progress")
		reachLevel(g, player, 3)
		assert(g.Progression.unlockAbility(player, "TestFlame", "BossDrop"))
		T.eq(shown(g, player, "Growth"), { 3, 1, 0 })
		T.eq(saved(g, player, "Growth").progress, nil, "nothing is stored until a condition is met")
		T.eq(saved(g, player, "Later").progress, nil, "level 3 does not count for a step that is not open")

		reachLevel(g, player, 6)
		T.eq(saved(g, player, "Growth").progress, { level = 5 })
		assert(g.Progression.unlockAbility(player, "TestWave", "BossDrop"))
		T.eq({ view(g, player, "Growth").status, shown(g, player, "Growth") }, { "Completed", { 5, 2, 1 } })
		T.eq(updates(g, player, "Completed")[1].quest.id, "Growth")

		env.interact(player, env.questObject("OldGate", g.at(30)))
		T.eq(view(g, player, "Later").status, "Completed", "the newly opened step was already true")
	end)

	T.test("prerequisites: nothing counts before them, nothing is credited afterwards, and quests chain", function()
		local g = game(1, {
			Veteran = quest({ prerequisites = { level = 3 }, objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } }),
			First = quest({ name = "First Bell", objectives = { { id = "bell", type = "Interact", targets = { "Bell" }, description = "Ring the bell" } } }),
			Second = quest({ prerequisites = { quests = { "First" } }, objectives = { { id = "level", type = "ReachLevel", level = 1, description = "Exist" } } }),
		})
		local player, env = g.p[1], g.env
		local locked = view(g, player, "Veteran")
		T.eq({ locked.status, locked.requirements }, { "Locked", { { text = "Reach level 3", met = false } } })
		win(g, player)
		T.eq(shown(g, player, "Veteran"), { 0 })

		env.clearSent()
		reachLevel(g, player, 3)
		T.eq(view(g, player, "Veteran").status, "Active")
		T.eq(shown(g, player, "Veteran"), { 0 }, "the earlier win is not invented afterwards")
		T.ok(#updates(g, player, "Refresh") >= 1, "the client is told the quest opened")
		win(g, player)
		T.eq(view(g, player, "Veteran").status, "Completed")

		T.eq(view(g, player, "Second").requirements, { { text = "Complete the quest First Bell", met = false } })
		T.eq(view(g, player, "Second").status, "Locked")
		env.interact(player, env.questObject("Bell", g.at(30)))
		T.eq(view(g, player, "First").status, "Completed")
		T.eq(view(g, player, "Second").status, "Completed", "opened by the first one and already true")
	end)

	T.test("secret quest: unknown to the client until touched, and revealed piece by piece", function()
		local g = game(1, {
			Whisper = quest({
				name = "The Whisper",
				secret = true,
				sequential = true,
				rewards = { coins = 5 },
				steps = {
					{ description = "Gather", objectives = {
						{ id = "fragments", type = "Interact", targets = { "FragA", "FragB" }, description = "Find the fragments" },
						{ id = "marks", type = "Interact", targets = { "MarkA" }, hidden = true, description = "Read the mark" },
					} },
					{ description = "The altar", hidden = true, objectives = { { id = "altar", type = "Interact", targets = { "Altar" }, description = "Offer them" } } },
				},
			}),
			Heir = quest({ prerequisites = { quests = { "Whisper" } }, objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } }),
		})
		local player, env = g.p[1], g.env
		local fragA, markA = env.questObject("FragA", g.at(30)), env.questObject("MarkA", g.at(60))

		T.eq(view(g, player, "Whisper"), nil)
		local listed = {}
		for _, item in env.invoke("GetQuests", player) do
			table.insert(listed, item.id)
		end
		T.eq(listed, { "Heir" }, "the remote does not list secret quests")
		T.eq(view(g, player, "Heir").requirements[1].text, "Complete a hidden quest", "nor does another quest name one")
		T.eq(action(g, player, "Claim", "Whisper"), { false, "UnknownQuest" })
		T.eq(action(g, player, "Activate", "Whisper"), { false, "UnknownQuest" }, "its existence is not confirmed")
		win(g, player)
		T.eq(#updates(g, player), 0, "nothing about it reaches the client")

		env.clearSent()
		env.interact(player, fragA)
		local revealed = view(g, player, "Whisper")
		T.eq({ revealed.secret, revealed.status, revealed.steps[1].text }, { true, "Active", "Gather" })
		T.eq(shown(g, player, "Whisper"), { 1, "?", "?" }, "hidden objective and hidden step stay unknown")
		T.eq({ revealed.steps[2].text, revealed.steps[2].objectives }, { nil, nil })
		T.eq(updates(g, player, "Discovery")[1].quest.id, "Whisper")
		T.eq(view(g, player, "Heir").requirements[1].text, "Complete the quest The Whisper")

		env.interact(player, markA)
		T.eq(shown(g, player, "Whisper"), { 1, 1, "?" }, "the hidden objective shows once it has progress")
		env.interact(player, env.questObject("FragB", g.at(90)))
		T.eq(view(g, player, "Whisper").steps[2].text, "The altar", "the hidden step shows once reached")
		local text = env.shared("QuestText").describe(revealed)
		T.ok(string.find(text, "???", 1, true) and not string.find(text, "altar", 1, true) and not string.find(text, "Read the mark", 1, true), "the text shows ??? for what was hidden")

		-- A secret quest can also be revealed by a condition.
		local g2 = game(1, { Omen = quest({ secret = true, reveal = { level = 2 }, objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } }) })
		T.eq(view(g2, g2.p[1], "Omen"), nil)
		reachLevel(g2, g2.p[1], 2)
		T.ok(view(g2, g2.p[1], "Omen"))
		local refresh = updates(g2, g2.p[1], "Refresh")
		T.eq(refresh[#refresh].quests[1].id, "Omen")
	end)

	---------------------------------------------------------------- the world
	T.test("unique discoveries count once each, however often and through whichever copy they are found", function()
		local g = game(1, { Shards = quest({ objectives = { { id = "pieces", type = "Interact", targets = { "A", "B", "C" }, count = 2, description = "Find two shards" } } }) })
		local player, env = g.p[1], g.env
		local first, copy, other = env.questObject("A", g.at(30)), env.questObject("A", g.at(60)), env.questObject("Z", g.at(90))
		env.interact(player, first)
		env.interact(player, first)
		env.interact(player, copy)
		env.interact(player, other)
		T.eq(shown(g, player, "Shards"), { 1 })
		T.eq(saved(g, player, "Shards").found, { pieces = { A = true } })

		env.advance(env.GameConfig.Data.PrioritySaveDelay + env.GameConfig.Data.MinSaveInterval + 2)
		T.eq(env.dataStore().data.u_1.quests.states.Shards.found, { pieces = { A = true } }, "a discovery is saved soon")

		player = rejoin(g, player)
		T.eq(shown(g, player, "Shards"), { 1 }, "kept after leaving")
		env.interact(player, env.questObject("A", g.at(120)))
		T.eq(shown(g, player, "Shards"), { 1 }, "and still not counted twice")
		env.interact(player, env.questObject("C", g.at(150)))
		T.eq(view(g, player, "Shards").status, "Completed", "two of the three are enough")
	end)

	T.test("sequence of interactions: only the exact order completes it", function()
		local g = game(1, { Lock = quest({ objectives = { { id = "order", type = "InteractSequence", sequence = { "L1", "L2", "L3" }, description = "Pull the levers in order" } } }) })
		local player, env = g.p[1], g.env
		local l1, l2, l3 = env.questObject("L1", g.at(30)), env.questObject("L2", g.at(60)), env.questObject("L3", g.at(90))
		local stranger = env.questObject("Stranger", g.at(120))
		local function pull(object): number
			env.interact(player, object)
			return shown(g, player, "Lock")[1]
		end
		T.eq(pull(l1), 1)
		T.eq(pull(l3), 0, "wrong lever: start over")
		T.eq(pull(l2), 0, "the second lever does nothing first")
		T.eq(pull(l1), 1)
		T.eq(pull(l2), 2)
		T.eq(pull(stranger), 2, "an object outside the sequence does not disturb it")
		T.eq(pull(l1), 1, "the first lever again restarts from one")
		T.eq(pull(l2), 2)
		T.eq(pull(l3), 3)
		T.eq(view(g, player, "Lock").status, "Completed")
	end)

	T.test("regions are discovered by a living character that is really inside them", function()
		local g = game(1, { Explorer = quest({ objectives = { { id = "places", type = "Discover", targets = { "Peak", "Cave" }, description = "Discover the places" } } }) })
		local player, env = g.p[1], g.env
		local peak, cave = env.questRegion("Peak", g.at(40)), env.questRegion("Cave", g.at(200))
		env.enterRegion(player, peak)
		env.enterRegion(player, peak)
		T.eq(shown(g, player, "Explorer"), { 1 }, "the same region counts once")

		env.place(player, g.at(40))
		env.enterRegion(player, cave, true) -- touch reported while the character is far away
		T.eq(shown(g, player, "Explorer"), { 1 })
		cave.Touched:Fire(env.find("Workspace")) -- something that is not a character
		cave.Touched:Fire(nil :: any)
		env.place(player, cave.Position)
		env.kill(player)
		env.enterRegion(player, cave, true)
		T.eq(shown(g, player, "Explorer"), { 1 }, "the dead discover nothing")

		env.respawn(player)
		env.enterRegion(player, cave)
		T.eq(view(g, player, "Explorer").status, "Completed")
		T.ok(#env.logs("WORLD_INTERACTION_REJECTED") >= 1)
	end)

	T.test("invalid interactions: distance, state of the character, identity of the object and spam are checked by the server", function()
		local g = game(2, { Lever = quest({ objectives = { { id = "pulls", type = "InteractRepeat", object = "Lever", count = 50, description = "Pull the lever" } } }) })
		local player, other, env = g.p[1], g.p[2], g.env
		local lever = env.questObject("Lever", g.at(30))
		local prompt = lever:FindFirstChildOfClass("ProximityPrompt")
		T.eq({ prompt.KeyboardKeyCode, prompt.MaxActivationDistance }, { env.GameConfig.Controls.InteractKey, g.rules.InteractDistance }, "key E, by the server")
		local function pulls(who): number
			return shown(g, who or player, "Lever")[1]
		end

		env.place(player, lever.Position + V3(g.rules.InteractDistance + g.rules.DistanceTolerance + 5, 0, 0))
		env.interact(player, lever, true)
		T.eq(pulls(), 0, "too far")
		env.interact(player, lever)
		T.eq(pulls(), 1)
		prompt.Triggered:Fire(player)
		prompt.Triggered:Fire(player)
		T.eq(pulls(), 1, "spam is ignored")
		T.eq(pulls(other), 0, "one player's interaction is not another's")

		env.kill(player)
		env.interact(player, lever, true)
		T.eq(pulls(), 1, "no character alive")
		env.respawn(player)

		lever:RemoveTag(g.rules.ObjectTag)
		env.interact(player, lever)
		T.eq(pulls(), 1, "no longer a quest object")
		lever:AddTag(g.rules.ObjectTag)
		for _, badId in { 12, "", false, string.rep("x", 500), "Other" } do
			lever:SetAttribute(g.rules.ObjectIdAttribute, badId)
			env.interact(player, lever)
		end
		T.eq(pulls(), 1, "the id is read from the object at the moment of use")
		lever:SetAttribute(g.rules.ObjectIdAttribute, "Lever")
		for _, notAPlayer in { false, "Player1", 7, {}, env.find("Workspace"), V3(1, 2, 3) } do
			env.advance(1)
			prompt.Triggered:Fire(notAPlayer)
		end
		prompt.Triggered:Fire(nil :: any)
		env.interact(player, lever)
		T.eq(pulls(), 2)
		T.eq(#lever:GetChildren(), 1, "tagging again did not create a second prompt")

		-- An object may ask for its own distance (clamped).
		local wide = env.questObject("Lever", g.at(200), { InteractDistance = 25 })
		env.place(player, wide.Position + V3(28, 0, 0))
		env.interact(player, wide, true)
		T.eq(pulls(), 3)
		env.place(player, wide.Position + V3(40, 0, 0))
		env.interact(player, wide, true)
		T.eq(pulls(), 3)
		local greedy = env.questObject("Lever", g.at(400), { InteractDistance = 1000 })
		env.place(player, greedy.Position + V3(g.rules.MaxInteractDistance + g.rules.DistanceTolerance + 5, 0, 0))
		env.interact(player, greedy, true)
		T.eq(pulls(), 3, "an object cannot ask for more than the maximum distance")

		-- Tagged but unusable: reported, and never given a prompt.
		local nameless = env.questObject(nil, g.at(300))
		T.eq(nameless:FindFirstChildOfClass("ProximityPrompt"), nil)
		T.ok(#env.logs("WORLD_OBJECT_INVALID") >= 1)
		T.eq(#env.takeErrors(), 0)
	end)

	T.test("an objective can require a condition at the moment of the interaction", function()
		local g = game(1, { Rite = quest({ objectives = { { id = "altar", type = "Interact", targets = { "Altar" }, requires = { equipped = { "TestFlame" } }, description = "Offer fire to the altar" } } }) })
		local player, env = g.p[1], g.env
		local altar = env.questObject("Altar", g.at(30))
		assert(g.Progression.unlockAbility(player, "TestFlame", "BossDrop"))
		env.interact(player, altar)
		T.eq(shown(g, player, "Rite"), { 0 }, "owned but not equipped")
		env.equip(player, 2, "TestFlame")
		env.interact(player, altar)
		T.eq(view(g, player, "Rite").status, "Completed")
	end)

	T.test("manual quests count only after being started, by the player or by an object of the world", function()
		local g = game(1, {
			Vow = quest({ activation = "Manual", objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } }),
			Pact = quest({ activation = "Manual", activationObject = "Shrine", objectives = { { id = "shrine", type = "InteractRepeat", object = "Shrine", count = 2, description = "Pray twice" } } }),
			Plain = quest({ objectives = { { id = "boss", type = "DefeatBoss", count = 9, description = "Defeat bosses" } } }),
			Oath = quest({ activation = "Manual", prerequisites = { level = 50 }, objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } }),
			Sealed = quest({ activation = "Manual", activationObject = "Shrine", prerequisites = { level = 50 }, objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } }),
		})
		local player, env = g.p[1], g.env
		win(g, player)
		T.eq(action(g, player, "Activate", "Oath"), { false, "RequirementNotMet" }, "a quest cannot be started before its prerequisites")
		local idle = view(g, player, "Vow")
		T.eq({ idle.status, idle.canActivate, shown(g, player, "Vow") }, { "Inactive", true, { 0 } })
		T.eq(action(g, player, "Activate", "Plain"), { false, "NotManual" })
		T.eq(action(g, player, "Activate", "Vow"), { true })
		T.eq(action(g, player, "Activate", "Vow"), { false, "AlreadyActive" })
		T.eq(view(g, player, "Vow").status, "Active")
		win(g, player)
		T.eq(view(g, player, "Vow").status, "Completed")

		local pact = view(g, player, "Pact")
		T.eq({ pact.status, pact.canActivate, pact.needsObject }, { "Inactive", false, true })
		T.eq(action(g, player, "Activate", "Pact"), { false, "NeedsObject" })
		local shrine = env.questObject("Shrine", g.at(30))
		env.interact(player, shrine)
		T.eq({ view(g, player, "Pact").status, shown(g, player, "Pact") }, { "Active", { 0 } }, "the interaction that starts it does not also count")
		env.interact(player, shrine)
		env.interact(player, shrine)
		T.eq(view(g, player, "Pact").status, "Completed")
		T.eq(saved(g, player, "Sealed").activated, nil, "the object does not start a quest whose prerequisites are missing")
		player = rejoin(g, player)
		T.eq({ view(g, player, "Vow").status, view(g, player, "Pact").status }, { "Completed", "Completed" })
	end)

	---------------------------------------------------------------- rewards
	T.test("rewards are granted once, through the single skill entry point, and survive leaving", function()
		local g = game(1, {
			Gift = quest({ rewards = { abilities = { "TestGuard" }, coins = 40, xp = 30 }, objectives = { { id = "chest", type = "Interact", targets = { "Chest" }, description = "Open the chest" } } }),
			Twin = quest({ rewards = { abilities = { "TestGuard" } }, objectives = { { id = "chest", type = "Interact", targets = { "Chest" }, description = "Open the chest" } } }),
		})
		local player, env = g.p[1], g.env
		T.eq(action(g, player, "Claim", "Gift"), { false, "NotCompleted" })
		env.interact(player, env.questObject("Chest", g.at(30)))
		T.eq({ view(g, player, "Gift").status, view(g, player, "Gift").canClaim }, { "Completed", true })
		T.eq(g.Progression.hasAbility(player, "TestGuard"), false, "completing is not claiming")

		local outcome, result = action(g, player, "Claim", "Gift")
		T.eq(outcome, { true })
		T.eq({ result.granted.abilities, result.granted.coins, result.granted.totalCoins, result.granted.xp }, { { "TestGuard" }, 40, 40, 30 })
		T.eq({ result.quest.status, result.quest.canClaim }, { "Claimed", false })
		T.ok(string.find(env.logs("PROGRESSION_ABILITY_UNLOCKED")[1], "SkillQuest", 1, true), "granted as a Skill Quest")
		local granted = g.Stats.get(player)
		T.ok(granted.MaxHealth + granted.HealthRegen + granted.Damage + granted.DamageReduction + granted.Speed + granted.CritChance + granted.CritDamage > 117.0001, "the skill's substats apply")
		T.eq({ g.Data.getCoins(player), g.Progression.getXp(player) }, { 40, 30 })

		T.eq(action(g, player, "Claim", "Gift"), { false, "AlreadyClaimed" })
		T.eq({ g.Quests.claim(player, "Gift") }, { false, "AlreadyClaimed", nil })

		-- Another quest that gives a skill the player already has: no second bonus.
		local _, twin = action(g, player, "Claim", "Twin")
		T.eq({ twin.ok, twin.granted.abilities }, { true, {} })
		T.eq(g.Stats.get(player), granted)
		T.eq(#env.logs("PROGRESSION_ABILITY_UNLOCKED"), 1)

		env.advance(env.GameConfig.Data.PrioritySaveDelay + env.GameConfig.Data.MinSaveInterval + 2)
		local stored = env.dataStore().data.u_1
		T.eq({ stored.quests.states.Gift, stored.abilities.unlocked, stored.currencies.coins }, { { found = { chest = { Chest = true } }, completed = true, claimed = true }, { TestGuard = true }, 40 }, "claim and reward are in the same save")

		player = rejoin(g, player)
		T.eq(action(g, player, "Claim", "Gift"), { false, "AlreadyClaimed" })
		T.eq(view(g, player, "Gift").status, "Claimed")
		T.eq({ g.Data.getCoins(player), g.Progression.getXp(player) }, { 40, 30 })
		env.advance(0.1)
		T.eq(g.Stats.get(player), granted, "one roll, from the saved collection")
	end)

	T.test("a quest can grant by itself, and a reward that cannot be given yet stays claimable", function()
		local g = game(1, {
			Auto = quest({ claim = "Auto", rewards = { coins = 7 }, objectives = { { id = "coin", type = "Interact", targets = { "Coin" }, description = "Pick it up" } } }),
			Elite = quest({ rewards = { abilities = { "TestElite" }, coins = 5 }, objectives = { { id = "tome", type = "Interact", targets = { "Tome" }, description = "Read the tome" } } }),
		})
		local player, env = g.p[1], g.env
		env.interact(player, env.questObject("Coin", g.at(30)))
		local completed = updates(g, player, "Completed")[1]
		T.eq({ completed.quest.id, completed.quest.status, completed.granted.coins }, { "Auto", "Claimed", 7 })
		T.eq(g.Data.getCoins(player), 7)
		T.eq(action(g, player, "Claim", "Auto"), { false, "AlreadyClaimed" })

		env.interact(player, env.questObject("Tome", g.at(60)))
		T.eq(action(g, player, "Claim", "Elite"), { false, "RewardUnavailable" }, "the skill asks for level 10")
		T.eq({ g.Data.getCoins(player), view(g, player, "Elite").status }, { 7, "Completed" }, "nothing was given or lost")
		reachLevel(g, player, 10)
		T.eq(action(g, player, "Claim", "Elite"), { true })
		T.eq({ g.Data.getCoins(player), g.Progression.hasAbility(player, "TestElite") }, { 12, true })
	end)

	T.test("the client can only ask to claim or start: bad requests change nothing", function()
		local g = game(2, { Gift = quest({ rewards = { coins = 40 }, objectives = { { id = "chest", type = "Interact", targets = { "Chest" }, description = "Open the chest" } } }) })
		local player, other, env = g.p[1], g.p[2], g.env
		env.interact(player, env.questObject("Chest", g.at(30)))
		for _, bad in { "Progress", "Complete", "claim", 1, true, {}, false } do
			T.eq(action(g, player, bad, "Gift"), { false, "InvalidAction" }, tostring(bad))
		end
		for _, bad in { "Nope", "", 5, {}, true, string.rep("G", 5000) } do
			T.eq(action(g, player, "Claim", bad), { false, "UnknownQuest" })
		end
		T.eq(action(g, other, "Claim", "Gift"), { false, "NotCompleted" }, "another player's completion is not mine")
		local soon = env.GameConfig.Data.PrioritySaveDelay + env.GameConfig.Data.MinSaveInterval + 2
		env.advance(soon) -- the completion is saved; the claim below is a change of its own
		T.eq(env.dataStore().data.u_1.quests.states.Gift.claimed, nil)
		T.eq(action(g, player, "Claim", "Gift"), { true })
		local burst = env.invoke("QuestAction", player, "Claim", "Gift")
		T.eq({ burst.ok, burst.reason }, { false, "TooFast" })
		env.advance(soon)
		T.eq({ env.dataStore().data.u_1.quests.states.Gift.claimed, env.dataStore().data.u_1.currencies.coins }, { true, 40 }, "a claim is saved with priority")
		T.eq({ g.Data.getCoins(player), g.Data.getCoins(other) }, { 40, 0 })
		T.eq(#env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- persistence
	T.test("counters wait for the autosave; finishing an objective is saved soon; all of it comes back", function()
		local g = game(1, {
			Casts = quest({ objectives = { { id = "casts", type = "UseSkill", count = 100, description = "Use skills" } } }),
			Spark = quest({ objectives = { { id = "spark", type = "UseSkill", count = 2, description = "Use two skills" } } }),
		})
		local player, env, settings = g.p[1], g.env, g.env.GameConfig.Data
		local soon = settings.PrioritySaveDelay + settings.MinSaveInterval + 2
		assert(g.Progression.unlockAbility(player, "TestFlame", "BossDrop"))
		env.equip(player, 1, "TestFlame")
		env.advance(soon) -- the unlock and the loadout are saved
		local store = env.dataStore()
		local writes = store.writes

		env.fire("UseAbility", player, 1, AIM)
		env.advance(soon)
		T.eq(saved(g, player, "Casts").progress, { casts = 1 })
		T.eq(store.writes, writes, "a counter does not ask for a save")
		T.eq(store.data.u_1.quests.states, nil)

		env.fire("UseAbility", player, 1, AIM) -- finishes Spark
		env.advance(soon)
		T.eq(store.data.u_1.quests.states, { Casts = { progress = { casts = 2 } }, Spark = { progress = { spark = 2 }, completed = true } }, "an achievement is saved with priority")

		player = rejoin(g, player)
		T.eq({ shown(g, player, "Casts"), view(g, player, "Spark").status }, { { 2 }, "Completed" })
		T.eq(#updates(g, player, "Completed"), 0, "not announced again on return")
	end)

	T.test("saved quest data is never trusted, old saves without the section load, unknown quests are kept", function()
		local quests = { Hunt = quest({ objectives = {
			{ id = "bosses", type = "DefeatBoss", count = 2, description = "Defeat bosses" },
			{ id = "pieces", type = "Interact", targets = { "A", "B" }, description = "Find" },
		} }) }
		local g = game(0, quests)
		local env = g.env
		local Schema = env.server("Data.ProfileSchema")
		local store = env.dataStore()

		local damaged = Schema.newDocument(0)
		damaged.quests = {
			states = {
				Hunt = { progress = { bosses = "many", pieces = -4, gone = 3 }, found = { pieces = { A = "yes", Z = true }, bosses = 5 }, completed = "true", claimed = 1 },
				Removed = { completed = true, claimed = true },
			},
		}
		store.data.u_1 = damaged
		local old = Schema.newDocument(0)
		old.quests = nil
		old.currencies.coins = 9
		old.items = { MagmaHeart = true }
		store.data.u_2 = old
		local odd = Schema.newDocument(0)
		odd.quests = { states = 5 }
		store.data.u_3 = odd

		local a, b, c = env.addPlayer(1), env.addPlayer(2), env.addPlayer(3)
		for _, player in { a, b, c } do
			T.ok(g.Data.isReady(player), "loaded")
			T.eq({ view(g, player, "Hunt").status, shown(g, player, "Hunt") }, { "Active", { 0, 0 } })
		end
		T.eq(action(g, a, "Claim", "Hunt"), { false, "NotCompleted" }, "a damaged 'completed' is not a completion")
		T.eq({ g.Data.getCoins(b), g.Data.hasItem(b, "MagmaHeart") }, { 9, true }, "the old save kept everything")

		for _, player in { a, b, c } do
			env.interact(player, env.questObject("A", g.at(30 * player.UserId)))
			T.eq(shown(g, player, "Hunt"), { 0, 1 })
		end
		env.removePlayer(a)
		env.removePlayer(b)
		T.eq(store.data.u_1.quests.states.Removed, { completed = true, claimed = true }, "a quest this version does not have is left alone")
		T.eq(store.data.u_2.quests.states.Hunt, { found = { pieces = { A = true } } })
		T.eq(store.data.u_2.currencies.coins, 9)
		T.eq(#env.takeErrors(), 0)
	end)

	---------------------------------------------------------------- catalog and client text
	T.test("a quest with a configuration mistake is reported and left out; the others work", function()
		local objective = { id = "boss", type = "DefeatBoss", description = "Defeat a boss" }
		local bad = {
			NoText = { name = "x", steps = { { description = "s", objectives = { objective } } } },
			NoSteps = quest({ steps = {} }),
			UnknownType = quest({ objectives = { { id = "a", type = "Teleport", description = "x" } } }),
			TwiceId = quest({ objectives = { objective, objective } }),
			NoObjectiveText = quest({ objectives = { { id = "a", type = "DefeatBoss" } } }),
			BadElement = quest({ objectives = { { id = "a", type = "DefeatBoss", element = "Ice", description = "x" } } }),
			NoTargets = quest({ objectives = { { id = "a", type = "Interact", description = "x" } } }),
			TooMany = quest({ objectives = { { id = "a", type = "Interact", targets = { "A" }, count = 2, description = "x" } } }),
			ShortSequence = quest({ objectives = { { id = "a", type = "InteractSequence", sequence = { "A" }, description = "x" } } }),
			LiveRequires = quest({ objectives = { { id = "a", type = "ReachLevel", level = 2, requires = { level = 2 }, description = "x" } } }),
			UnknownSkill = quest({ rewards = { abilities = { "Nope" } }, objectives = { objective } }),
			TestReward = quest({ rewards = { abilities = { "EnergyBlast" } }, objectives = { objective } }),
			BadCoins = quest({ rewards = { coins = -5 }, objectives = { objective } }),
			UnknownReward = quest({ rewards = { gems = 5 }, objectives = { objective } }),
			UnknownRequirement = quest({ prerequisites = { mood = "good" }, objectives = { objective } }),
			MissingQuest = quest({ prerequisites = { quests = { "Nowhere" } }, objectives = { objective } }),
			Itself = quest({ prerequisites = { quests = { "Itself" } }, objectives = { objective } }),
			ObjectWithoutManual = quest({ activationObject = "Shrine", objectives = { objective } }),
			BadCategory = quest({ category = "Daily", objectives = { objective } }),
		}
		local quests = { Good = quest({ objectives = { objective } }) }
		local count = 0
		for id, def in bad do
			quests[id] = def
			count += 1
		end
		local g = game(1, quests)
		local catalog = g.env.server("Quests.QuestCatalog")
		T.eq(catalog.order, { "Good" })
		T.eq(#catalog.problems, count, table.concat(catalog.problems, " | "))
		T.eq(#g.env.logs("QUEST_CONFIG_INVALID"), count)
		win(g, g.p[1])
		T.eq(view(g, g.p[1], "Good").status, "Completed")
		T.eq(action(g, g.p[1], "Claim", "UnknownType"), { false, "UnknownQuest" })
	end)

	T.test("the shipped catalog is valid, and its test quest exists only in development and grants nothing", function()
		local public = T.env()
		public.GameConfig.DevMode = false
		public.boot({ ai = false })
		T.eq(public.server("Quests.QuestCatalog").problems, {})
		T.eq(public.server("Quests.QuestCatalog").order, {}, "no official quest yet, and no test content in a public build")
		T.eq(public.invoke("GetQuests", public.addPlayer(1)), {})

		local env = T.env()
		env.shared("Config.PlayerStats").Base.CritChance = 0
		env.boot({ ai = false })
		local player = env.addPlayer(1)
		local Quests = env.server("QuestService")
		T.eq(env.server("Quests.QuestCatalog").problems, {})
		T.eq(Quests.getViews(player)[1].id, "TestTrial")

		env.equip(player, 1, "EnergyBlast")
		assert(env.summon(player, { "StoneFist" }).ok)
		env.place(player, env.bossModels()[1].PrimaryPart.Position + V3(15, 0, 0))
		for _ = 1, 4 do
			env.fire("UseAbility", player, 1, AIM)
			env.advance(env.shared("Config.Abilities").EnergyBlast.cooldown + 0.2)
		end
		env.server("CombatService").damageBoss(player, env.arenaBoss(player), 1e9)
		env.advance(env.GameConfig.Arena.CleanupDelay + 10)
		local trial = Quests.getViews(player)[1]
		T.eq({ trial.steps[1].status, trial.steps[2].status, trial.steps[2].text }, { "Done", "Active", "Find the test beacon" })
		env.interact(player, env.questObject("TestBeacon", env.MAP.hub + V3(30, 3, 60)))
		T.eq(Quests.getViews(player)[1].status, "Completed")
		env.advance(1)
		local result = env.invoke("QuestAction", player, "Claim", "TestTrial")
		T.eq({ result.ok, result.granted.abilities, result.quest.status }, { true, {}, "Claimed" }, "the test skill is never collected")
		T.eq(env.server("PlayerDataService").getSection(player, "abilities").unlocked, nil)
		T.eq(#env.takeErrors(), 0)
	end)

	T.test("pending-reward indicators are derived from the quests: only claimable ones count, and they follow completion, claim and rejoin", function()
		local chest = { type = "Interact", targets = { "Chest" }, description = "Open the chest" }
		local function chestQuest(fields)
			fields.objectives = { { id = "chest", type = chest.type, targets = chest.targets, description = chest.description } }
			return quest(fields)
		end
		local g = game(1, {
			First = chestQuest({ rewards = { coins = 1 } }),
			Second = chestQuest({ rewards = { coins = 2 } }),
			Given = chestQuest({ claim = "Auto", rewards = { coins = 4 } }),
			Hidden = quest({ secret = true, objectives = { { id = "boss", type = "DefeatBoss", description = "Defeat a boss" } } }),
			Open = quest({ objectives = { { id = "boss", type = "DefeatBoss", count = 5, description = "Defeat bosses" } } }),
		})
		local player, env = g.p[1], g.env
		local Notifications, Text = env.shared("Notifications"), env.shared("QuestText")

		-- What the client does: keep the views it was sent, count the claimable ones.
		local store = Notifications.new()
		local heard = {}
		store.onChanged(function(channel, total)
			table.insert(heard, `{channel}={total}`)
		end)
		local views = {}
		local function recount()
			store.set("Skills", "Quests", #Text.claimable(views))
		end
		local function load(who)
			table.clear(views)
			for _, item in env.invoke("GetQuests", who) do
				views[item.id] = item
			end
			recount()
		end
		local function applyPushes(who)
			for _, update in updates(g, who) do
				if update.event == "Refresh" then
					table.clear(views)
					for _, item in update.quests do
						views[item.id] = item
					end
				else
					views[update.quest.id] = update.quest
				end
			end
			env.clearSent()
			recount()
		end

		load(player)
		T.eq(store.get("Skills"), 0, "nothing to claim: no indicator")
		env.interact(player, env.questObject("Chest", g.at(30)))
		applyPushes(player)
		T.eq(store.get("Skills"), 2, "two quests waiting; the one that grants by itself and the unfinished ones do not count")
		T.eq(views.Hidden, nil, "an unrevealed secret quest is not even known")

		local _, result = action(g, player, "Claim", "First")
		views.First = result.quest
		recount()
		T.eq(store.get("Skills"), 1)
		recount()
		load(player) -- opening the window asks again: it changes nothing
		T.eq(store.get("Skills"), 1, "looking does not clear it")

		player = rejoin(g, player)
		store.set("Skills", "Quests", 0)
		load(player)
		T.eq(store.get("Skills"), 1, "rebuilt from the saved quests")
		_, result = action(g, player, "Claim", "Second")
		views.Second = result.quest
		recount()
		T.eq(store.get("Skills"), 0, "gone once nothing is claimable")
		T.eq(heard, { "Skills=2", "Skills=1", "Skills=0", "Skills=1", "Skills=0" }, "listeners hear changes only, never repeats")
		T.eq(env.dataStore().data.u_1.notifications, nil, "no counter is saved")

		-- The store itself: sources of a channel add up; bad values count as nothing.
		store.set("Skills", "Relics", 3)
		store.set("Skills", "Quests", 2)
		T.eq({ store.get("Skills"), store.get("Inventory") }, { 5, 0 })
		for _, bad in { -1, 0, 0 / 0, math.huge, "2", false } do
			store.set("Skills", "Quests", bad :: any)
			T.eq(store.get("Skills"), 3)
		end
		store.set("Skills", "Relics", 2.9)
		T.eq(store.get("Skills"), 2)
		T.raises(function()
			store.set("Shop", "Quests", 1)
		end, "an unknown channel is a programming mistake")
		T.eq(Text.claimable(nil), {})
	end)

	T.test("frequent progress reaches the client in batches; a completion at once; the text matches the view", function()
		local g = game(1, { Casts = quest({ name = "Caster", rewards = { coins = 3 }, objectives = { { id = "casts", type = "UseSkill", count = 3, description = "Use skills" } } }) })
		local player, env = g.p[1], g.env
		assert(g.Progression.unlockAbility(player, "TestFlame", "BossDrop"))
		assert(g.Progression.unlockAbility(player, "TestWave", "BossDrop"))
		env.equip(player, 1, "TestFlame")
		env.equip(player, 2, "TestWave")
		env.clearSent()

		env.fire("UseAbility", player, 1, AIM)
		env.fire("UseAbility", player, 2, AIM)
		T.eq(#updates(g, player), 0, "nothing per use")
		env.advance(g.rules.NotifyDelay + 0.1)
		local batch = updates(g, player)
		T.eq({ #batch, batch[1].event, batch[1].quest.steps[1].objectives[1].value }, { 1, "Progress", 2 }, "one message for both")

		env.advance(10)
		env.fire("UseAbility", player, 1, AIM)
		local completed = updates(g, player, "Completed")
		T.eq(#completed, 1, "a completion does not wait")

		local Text = env.shared("QuestText")
		T.eq(Text.notice(completed[1]), "Quest complete: Caster!   Claim it in Skills.")
		T.eq(Text.notice(batch[1]), nil, "plain progress is silent")
		local text = Text.describe(completed[1].quest)
		for _, piece in { "Quest: Caster", "[x] Use skills  3 / 3", "Reward: 3 coins" } do
			T.ok(string.find(text, piece, 1, true), `missing "{piece}" in:\n{text}`)
		end
		T.eq(Text.granted({ abilities = { "TestFlame" }, coins = 3, xp = 0 }), "Received: TestFlame, 3 coins")
		T.eq(Text.reason("AlreadyClaimed"), "You already claimed this reward.")
	end)
end
