-- Config integrity: cross-references and the fields the code reads without
-- checking. A broken entry here is a nil-arithmetic error at runtime in Studio.
return function(T)
	local function load()
		local env = T.env()
		return {
			env = env,
			Game = env.GameConfig,
			Items = env.shared("Config.Items"),
			Elements = env.shared("Config.Elements"),
			Rarities = env.shared("Config.Rarities"),
			Abilities = env.shared("Config.Abilities"),
			BossAbilities = env.shared("Config.BossAbilities"),
			BodyFamilies = env.shared("Config.BodyFamilies"),
			Accessories = env.shared("Config.Accessories"),
			Reward = env.server("RewardConfig"),
		}
	end

	local function positive(value: any, label: string)
		T.ok(type(value) == "number" and value > 0 and value == value and value ~= math.huge, label .. " must be a positive number")
	end

	T.test("items reference existing elements and rarities", function()
		local c = load()
		local orders = {}
		for id, item in c.Items do
			T.ok(c.Elements[item.element], `{id}.element "{item.element}" is not an official element`)
			T.ok(c.Rarities[item.rarity], `{id}.rarity "{item.rarity}" is not an official rarity`)
			for _, field in { "health", "damage", "speed", "order" } do
				T.eq(type(item[field]), "number", `{id}.{field}`)
			end
			T.eq(type(item.abilityId), "string", `{id}.abilityId`)
			T.no(orders[item.order], `{id}.order repeats {tostring(orders[item.order])}`)
			orders[item.order] = id
		end
	end)

	T.test("starter items and default family exist", function()
		local c = load()
		for _, id in c.Game.StarterItems do
			T.ok(c.Items[id], `StarterItems: unknown item {id}`)
		end
		local family = c.BodyFamilies[c.Game.DefaultFamily]
		T.ok(family and family.unlocked, "DefaultFamily must exist and be unlocked")
	end)

	T.test("body families have usable multipliers", function()
		local c = load()
		for id, family in c.BodyFamilies do
			for _, field in { "healthMult", "damageMult", "speedMult", "accessoryScale" } do
				positive(family[field], `{id}.{field}`)
			end
		end
	end)

	T.test("skills and the Dash have a behaviour module and the fields it reads", function()
		local c = load()
		local required = {
			Projectile = { "damage", "range", "speed", "radius" },
			Dash = { "damage", "distance", "duration", "radius" },
			ExplosiveProjectile = { "damage", "castTime", "spawnOffset", "range", "speed", "radius", "blastRadius" },
		}
		local definitions = { Dash = c.Game.Combat.Dash }
		for id, def in c.Abilities do
			definitions[id] = def
		end
		for id, def in definitions do
			T.ok(type(def.kind) == "string" and c.env.find("ServerScriptService.Server.Skills"):FindFirstChild(def.kind), `{id}.kind "{tostring(def.kind)}" has no module in server/Skills`)
			for _, field in required[def.kind] or {} do
				positive(def[field], `{id}.{field}`)
			end
			T.ok(def.cooldown > c.Game.Combat.CooldownTolerance, `{id}.cooldown must exceed Combat.CooldownTolerance`)
			T.ok(type(def.name) == "string" and def.name ~= "", `{id}.name`)
			if def.kind == "ExplosiveProjectile" then
				T.ok(def.blastRadius >= def.radius, `{id}.blastRadius must cover the direct hit radius`)
				T.ok(def.castTime + def.range / def.speed < def.cooldown, `{id}: one sphere at a time (cast + flight must end before the cooldown)`)
			end
			local status = def.status
			if status then -- server/StatusEffects
				T.ok(type(status.id) == "string" and status.id ~= "", `{id}.status.id`)
				for _, field in { "duration", "interval", "damage" } do
					positive(status[field], `{id}.status.{field}`)
				end
				T.ok(status.interval <= status.duration, `{id}.status: at least one tick`)
			end
		end
	end)

	T.test("skill catalog: official entries are complete; metadata points to things that exist", function()
		local c = load()
		local skills, progression = c.Game.Skills, c.env.shared("Config.Progression")
		for id, def in c.Abilities do
			T.ok(c.Items[id] == nil, `{id} is also a boss item id: skills and boss items are separate`)
			if not def.provisional then -- test content is exempt; real skills must be fully described
				T.ok(c.Elements[def.element], `{id}.element`)
				T.ok(c.Rarities[def.rarity], `{id}.rarity`)
				T.ok(type(def.description) == "string" and def.description ~= "", `{id}.description`)
				if def.starter then -- everyone has it: nothing to obtain
					T.no(def.requirements, `{id}: a starter skill has no requirements`)
				else
					T.ok(type(def.obtain) == "table" and #def.obtain > 0, `{id}.obtain: say how the skill can be obtained`)
				end
			else
				T.no(def.starter, `{id}: test content is not a starter skill`)
				if def.substatTest then -- DevMode test skill of one rarity (Game Design V2 D5)
					T.ok(c.Rarities[def.rarity], `{id}: a substat test skill has a rarity`)
				end
			end
			T.no(def.bonuses, `{id}: the bonuses field was retired (Game Design V2 D6): substats are rolled per player`)
			T.ok(def.substatTest == nil or def.provisional, `{id}: substatTest is test content only`)
			T.ok(def.element == nil or c.Elements[def.element], `{id}.element is not an official element`)
			T.ok(def.rarity == nil or c.Rarities[def.rarity], `{id}.rarity is not an official rarity`)
			for _, sourceId in def.obtain or {} do
				T.ok(skills.Sources[sourceId], `{id}.obtain: unknown source {tostring(sourceId)}`)
			end
			local level = def.requirements and def.requirements.level
			T.ok(level == nil or (type(level) == "number" and level >= 1 and level <= progression.MaxLevel), `{id}.requirements.level`)
		end
		local count = 0
		for _ in skills.Sources do
			count += 1
		end
		T.eq(count, 6, "the six official ways of obtaining skills")
	end)

	T.test("VFX assets: an id is empty (not published yet) or a real rbxassetid, never invented text", function()
		local c = load()
		local assets = c.env.shared("Config.VfxAssets")
		local function check(label: string, id: any)
			T.ok(id == "" or (type(id) == "string" and string.match(id, "^rbxassetid://%d+$") ~= nil), `{label}: "{tostring(id)}" must be "" or rbxassetid://<number>`)
		end
		for name, id in assets.Textures do
			check("Textures." .. name, id)
		end
		for name, id in assets.Animations do
			check("Animations." .. name, id)
		end
		for group, cues in assets.Sounds do
			for name, cue in cues do
				check(`Sounds.{group}.{name}`, cue.id)
				T.ok(type(cue.volume) == "number" and cue.volume >= 0, `Sounds.{group}.{name}.volume`)
			end
		end
	end)

	T.test("controls: M1 attack, Q dash, Z X C V slots, E only for interaction", function()
		local c = load()
		local controls, skills = c.Game.Controls, c.Game.Skills
		T.eq(controls.InteractKey.Name, "E", "the interaction key")
		T.eq(controls.DashKey.Name, "Q")
		local names = {}
		for slot, key in controls.SlotKeys do
			names[slot] = key.Name
		end
		T.eq(names, { "Z", "X", "C", "V" })
		T.eq(#skills.SlotLevels, #controls.SlotKeys, "one unlock level per slot")
		T.eq(skills.SlotLevels, { 1, 1, 30, 60 }, "Z and X from the start, C in Mid Game, V in Endgame")

		local used = { [controls.InteractKey.Name] = "interaction" }
		for label, key in { dash = controls.DashKey, slot1 = controls.SlotKeys[1], slot2 = controls.SlotKeys[2], slot3 = controls.SlotKeys[3], slot4 = controls.SlotKeys[4] } do
			T.no(used[key.Name], `{label} shares its key with {tostring(used[key.Name])}`)
			used[key.Name] = label
			-- Keys Roblox already uses for movement, jump, chat, menus and camera.
			T.no(table.find({ "W", "A", "S", "D", "Space", "Slash", "Escape", "Tab", "I", "O", "LeftShift", "F9" }, key.Name), `{label} conflicts with a default Roblox control`)
		end
		for id, def in c.Abilities do
			T.no(def.key, `{id}: skills have no key of their own; the slot decides`)
		end

		-- The Boss Gate prompt uses the interaction key from the config.
		c.env.boot({ ai = false })
		T.eq(c.env.gatePrompt().KeyboardKeyCode, controls.InteractKey)
	end)

	T.test("player stats, level curve and boss XP are well formed", function()
		local c = load()
		local stats, progression = c.env.shared("Config.PlayerStats"), c.env.shared("Config.Progression")
		T.eq(#stats.Order, 7, "seven stats")
		for _, stat in stats.Order do
			local base, limits = stats.Base[stat], stats.Limits[stat]
			T.ok(type(base) == "number" and limits and base >= limits.min and base <= limits.max, `{stat}: base must be inside its limits`)
			T.ok(stats.Kinds[stat] and table.find(stats.Kinds[stat], "flat"), `{stat}: must accept flat modifiers`)
		end
		T.ok(stats.Limits.DamageReduction.max < 1, "full damage reduction would make players immortal")
		T.ok(stats.Limits.Damage.min > -1 and stats.Limits.MaxHealth.min > 0)
		positive(stats.RegenInterval, "RegenInterval")

		T.ok(progression.MaxLevel >= 1 and progression.MaxLevel % 1 == 0, "MaxLevel")
		T.eq(progression.Stages[1].minLevel, 1, "the first stage starts at level 1")
		for index, stage in progression.Stages do
			T.ok(type(stage.id) == "string" and type(stage.name) == "string", `stage {index}`)
			T.ok(index == 1 or stage.minLevel > progression.Stages[index - 1].minLevel, "stages must be in ascending level order")
			T.ok(stage.minLevel <= progression.MaxLevel, `stage {stage.id} is unreachable`)
		end
		local StepCurve = T.env().server("Progression.StepCurve")
		local anchors = progression.Xp.Anchors
		T.eq(StepCurve.validate(anchors), nil, "Xp.Anchors")
		T.eq({ anchors[1].level, anchors[#anchors].level }, { 1, progression.MaxLevel }, "the XP curve goes from level 1 to MaxLevel")

		positive(c.Reward.Xp.Base, "RewardConfig.Xp.Base")
		positive(c.Reward.Xp.CategoryMult.Standard, "RewardConfig.Xp.CategoryMult.Standard")
		T.eq(c.Reward.Xp.CategoryMult, { Standard = 1, Enhanced = 3, Ascended = 7, Guardian = 10 }, "§22 player XP multipliers")
	end)

	T.test("XP curve smoothing (2026-11-19): anchors exact, only 50-69 change, no jump inside the ramp", function()
		local env = T.env()
		local StepCurve = env.server("Progression.StepCurve")
		local anchors = env.shared("Config.Progression").Xp.Anchors
		local smooth = StepCurve.build(anchors)
		local flatAnchors = {}
		for index, anchor in anchors do
			flatAnchors[index] = { level = anchor.level, total = anchor.total }
		end
		local flat = StepCurve.build(flatAnchors)
		for _, anchor in anchors do
			T.eq(StepCurve.cum(smooth, anchor.level), anchor.total, `anchor {anchor.level} kept`)
		end
		for level = 1, 99 do
			if level < 50 or level >= 70 then
				T.eq(StepCurve.need(smooth, level), StepCurve.need(flat, level), `level {level} unchanged`)
			end
			T.ok(StepCurve.need(smooth, level) >= 1, `level {level} costs at least 1`)
		end
		for level = 51, 69 do
			local change = StepCurve.need(smooth, level) - StepCurve.need(smooth, level - 1)
			T.ok(math.abs(change) <= 52, `level {level}: change {change} stays within the ramp`)
		end
		T.ok(StepCurve.validate({ { level = 1, total = 0, slope = 1 }, { level = 3, total = 10 } }) ~= nil, "no slope on the first anchor")
		T.ok(StepCurve.validate({ { level = 1, total = 0 }, { level = 11, total = 100, slope = -3 } }) ~= nil, "too steep: a level would cost < 1")
		T.eq(StepCurve.validate({ { level = 1, total = 0 }, { level = 11, total = 100, slope = -1 } }), nil)
	end)

	T.test("passive slots: one level per saved slot, ascending, reachable, the first open at level 1", function()
		local c = load()
		local levels = c.Game.Skills.PassiveSlotLevels
		local maxLevel = c.env.shared("Config.Progression").MaxLevel
		T.eq(#levels, c.env.server("Data.ProfileSchema").PASSIVE_SLOTS_MAX, "the saved format holds exactly these slots")
		T.eq(levels[1], 1)
		for slot, level in levels do
			T.ok(type(level) == "number" and level % 1 == 0 and level <= maxLevel, `slot {slot}: a reachable whole level`)
			T.ok(slot == 1 or level >= levels[slot - 1], "slots open in ascending level order")
		end
	end)

	T.test("persistence timings keep the session lock safe", function()
		local data = load().Game.Data
		for _, field in { "AutosaveInterval", "LockExpiry", "LoadTimeout", "LockRetryDelay", "RetryDelay", "MaxRetryDelay", "PrioritySaveDelay", "MinSaveInterval", "FlushTimeout", "FinalSaveWindow", "ShutdownSaveTimeout", "BudgetMaxWait" } do
			positive(data[field], "Data." .. field)
		end
		T.ok(data.Retries >= 1 and data.Retries % 1 == 0, "Data.Retries")
		-- Autosave is what renews the lock: several renewals must fit inside the expiry,
		-- even when one save uses all its retries.
		T.ok(data.AutosaveInterval * 3 + data.MaxRetryDelay * data.Retries <= data.LockExpiry, "LockExpiry must cover at least three autosave periods")
		-- A leaving player's last save must stop retrying before its lock can be taken over.
		T.ok(data.FinalSaveWindow + data.MaxRetryDelay * 2 < data.LockExpiry, "FinalSaveWindow must end before LockExpiry")
		T.ok(data.ShutdownSaveTimeout < 30, "BindToClose only has 30 seconds")
		T.ok(data.LockRetryDelay < data.LoadTimeout, "a locked profile must be retried within LoadTimeout")
		T.ok(data.PrioritySaveDelay <= data.MinSaveInterval and data.MinSaveInterval < data.AutosaveInterval, "priority saves must be quicker than the autosave")
		T.ok(data.RetryDelay <= data.MaxRetryDelay)
	end)

	T.test("boss abilities have the fields their kind needs", function()
		local c = load()
		local required = {
			Circle = { "radius" },
			Line = { "length", "width" },
			Barrage = { "radius", "count", "interval", "spread" },
		}
		for id, def in c.BossAbilities do
			T.ok(c.Elements[def.element], `{id}.element`)
			local fields = required[def.kind]
			T.ok(fields, `{id}.kind "{tostring(def.kind)}" is not handled by BossAbilityService`)
			for _, field in fields do
				positive(def[field], `{id}.{field}`)
			end
			if def.kind == "Circle" then
				T.ok(def.anchor == "Target" or def.anchor == "Self", `{id}.anchor must be "Target" or "Self"`)
			end
			for _, field in { "cooldown", "windup", "damageMult" } do
				positive(def[field], `{id}.{field}`)
			end
			T.ok(def.minRange >= 0 and def.minRange <= def.maxRange, `{id}: minRange must be within 0..maxRange`)
		end
	end)

	T.test("reward tables cover every rarity and only droppable items", function()
		local c = load()
		for rarity in c.Rarities do
			local chance, pity = c.Reward.DropChance[rarity], c.Reward.Pity[rarity]
			T.ok(type(chance) == "number" and chance > 0 and chance <= 1, `DropChance.{rarity} must be in (0, 1]`)
			T.ok(type(pity) == "number" and pity >= 1 and pity % 1 == 0, `Pity.{rarity} must be a whole number >= 1`)
			T.eq(type(c.Reward.Coins.PerItemRarity[rarity]), "number", `Coins.PerItemRarity.{rarity}`)
		end
		for id, rule in c.Reward.Drops do
			T.ok(c.Items[id], `Drops: unknown item {id}`)
			T.no(table.find(c.Game.StarterItems, id), `Drops: {id} is a starter item and can never drop`)
			T.ok(rule.minItems >= c.Game.Boss.MinItems and rule.minItems <= c.Game.Boss.MaxItems, `Drops.{id}.minItems is unreachable`)
			T.ok(#rule.elements > 0, `Drops.{id}.elements is empty`)
			for _, element in rule.elements do
				T.ok(c.Elements[element], `Drops.{id}: unknown element {element}`)
			end
		end
	end)

	T.test("accessories reference existing items and slots", function()
		local c = load()
		for id, def in c.Accessories.Items do
			T.ok(c.Items[id], `Accessories: unknown item {id}`)
			T.ok(c.Accessories.Slots[def.slot], `Accessories.{id}.slot`)
			for _, slot in def.fallbackSlots or {} do
				T.ok(c.Accessories.Slots[slot], `Accessories.{id}.fallbackSlots: {slot}`)
			end
		end
	end)

	T.test("arena, combat and boss rules are consistent", function()
		local c = load()
		local game, arena, scaling = c.Game, c.Game.Arena, c.Game.Arena.Scaling
		T.ok(game.Boss.MinItems >= 1 and game.Boss.MinItems <= game.Boss.MaxItems, "Boss.MinItems..MaxItems")
		for _, field in { "BaseHealth", "BaseDamage", "BaseSpeed", "DespawnDelay" } do
			positive(game.Boss[field], "Boss." .. field)
		end
		T.ok(game.Combat.CooldownTolerance < game.Combat.BasicCooldown, "CooldownTolerance must be below BasicCooldown")
		for _, field in { "Radius", "HeightTolerance", "GateRange", "ReserveTimeout", "CleanupDelay", "EmptyTimeout", "DeathReturnCooldown", "WipeCheckDelay", "TickInterval", "ActionCooldown" } do
			positive(arena[field], "Arena." .. field)
		end
		-- A defeated boss despawns DespawnDelay after dying; the next summon is only
		-- possible CleanupDelay after it. Two boss models must never coexist.
		T.ok(arena.CleanupDelay >= game.Boss.DespawnDelay, "Arena.CleanupDelay must be >= Boss.DespawnDelay")
		T.ok(arena.PromptDistance <= arena.GateRange, "PromptDistance must not exceed the server-side GateRange")
		T.ok(arena.RewardMinShare > 0 and arena.RewardMinShare <= 1, "RewardMinShare must be in (0, 1]")
		T.ok(scaling.MaxHealthMult >= 1 and scaling.MaxDamageMult >= 1, "scaling caps must be >= 1")
		T.ok(scaling.IdleWeight >= 0 and scaling.IdleWeight <= 1, "IdleWeight must be in 0..1")
		for _, field in { "HealthPerPower", "HealthExponent", "DamagePerPower", "DamageExponent", "LeaveGrace", "IdleAfter" } do
			positive(scaling[field], "Scaling." .. field)
		end
		positive(game.Data.AutosaveInterval, "Data.AutosaveInterval")
		T.ok(game.Data.Retries >= 1, "Data.Retries")
	end)
end
