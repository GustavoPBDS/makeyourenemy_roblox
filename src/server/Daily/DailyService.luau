--!strict
-- Daily missions and the 7-day cycle (Game Design V2 §24/§25; contract
-- docs/design-v2/PHASE3_CONTRACT.md section 7). Progress comes only from server
-- facts (GameEvents); rewards are granted automatically, once, inside the same
-- atomic change that marks them (PlayerDataService.exchange); the day and the
-- cycle follow TimeService. Saved in the `daily` section:
--   v, dayId, rev, stage, missions = { { id, target, value, done, rewarded } },
--   cycle (Daily/DailyCycle), skipped = { dayId } (last days without a set)
-- Nothing works in a session that is never saved (NotPersistent).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local Daily = require(Config.Daily)
local GameConfig = require(Config.GameConfig)
local Mastery = require(Config.Mastery)
local Resources = require(Config.Resources)
local Log = require(ReplicatedStorage.Shared.Log)
local CombatFacts = require(script.Parent.Parent.Combat.CombatFacts)
local GameEvents = require(script.Parent.Parent.GameEvents)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.Parent.ProgressionService)
local TimeService = require(script.Parent.Parent.TimeService)
local ObjectiveTypes = require(script.Parent.Parent.Quests.ObjectiveTypes)
local QuestLogic = require(script.Parent.Parent.Quests.QuestLogic)
local Requirements = require(script.Parent.Parent.Quests.Requirements)
local DailyCycle = require(script.Parent.DailyCycle)
local DailyGenerator = require(script.Parent.DailyGenerator)

local MODULE = "DailyService"
local SKIPPED_KEPT = 7
local STAGES = { "Early", "Mid", "End" }

local DailyService = {}

local lastAsk: { [Player]: number } = {}
local updateRemote: RemoteEvent? = nil

---------------------------------------------------------------- catalog
-- Problems of a catalog (empty list = valid). Only Counter objective types
-- (facts that already exist) are accepted; rewards must name real resources.
function DailyService.validate(pool: any): { string }
	local problems = {}
	if type(pool) ~= "table" then
		return { "pool must be a table" }
	end
	for id, entry in pool do
		local where = `Daily.{tostring(id)}`
		local objective = type(entry) == "table" and entry.objective
		local def = type(objective) == "table" and ObjectiveTypes.Types[objective.type]
		if type(entry) ~= "table" or type(entry.name) ~= "string" or entry.name == "" then
			table.insert(problems, `{where}: needs a name`)
		elseif not def or def.kind ~= "Counter" then
			table.insert(problems, `{where}: objective must be a Counter type of Quests/ObjectiveTypes`)
		elseif type(entry.group) ~= "string" or type(entry.minutes) ~= "number" or entry.minutes <= 0 then
			table.insert(problems, `{where}: needs a group and minutes > 0`)
		elseif type(entry.targetByStage) ~= "table" then
			table.insert(problems, `{where}: needs targetByStage`)
		else
			for _, stage in STAGES do
				local target = entry.targetByStage[stage]
				if target ~= nil then
					local check = table.clone(objective)
					check.id, check.count = "o", target
					local problem = def.validate and def.validate(check)
					if problem then
						table.insert(problems, `{where}.{stage}: {problem}`)
					end
				end
			end
			if entry.requirements ~= nil then
				local problem = Requirements.validate(entry.requirements, where .. ".requirements")
				if problem then
					table.insert(problems, problem)
				end
			end
		end
	end
	for day, resourceId in Daily.DayItems do
		if not Resources.Definitions[resourceId] then
			table.insert(problems, `Daily.DayItems[{day}]: unknown resource {resourceId}`)
		end
	end
	for resourceId in Daily.CycleReward do
		if not Resources.Definitions[resourceId] then
			table.insert(problems, `Daily.CycleReward: unknown resource {resourceId}`)
		end
	end
	return problems
end

-- The official catalog when the owner filled it; the provisional one in DevMode.
local function activePool(): { [string]: any }?
	if next(Daily.Pool) ~= nil then
		return Daily.Pool
	end
	return if GameConfig.DevMode then Daily.DevPool else nil
end

local function checksFor(player: Player): DailyGenerator.Checks
	return {
		tagOn = function(tag)
			local content = (Mastery.Content :: any)[tag]
			if content ~= nil then
				return content == true
			end
			return (CombatFacts.Capabilities :: any)[tag] == true
		end,
		owns = function(abilityId)
			return ProgressionService.hasAbility(player, abilityId)
		end,
		ownsElement = function(element)
			for _, entry in ProgressionService.getCollection(player) do
				local def = Abilities[entry.id]
				if entry.owned and def and def.element == element then
					return true
				end
			end
			return false
		end,
		meets = function(requirements)
			return Requirements.check(player, requirements)
		end,
	}
end

local function objectiveOf(entry: any, target: number): any
	local objective = table.clone(entry.objective)
	objective.id, objective.count = "o", target
	return objective
end

---------------------------------------------------------------- the day
local function push(player: Player, update: any)
	if updateRemote and player.Parent == Players then
		updateRemote:FireClient(player, update)
	end
end

-- Rolls the section to today (cycle + new set) when the day changed. Does not yield.
local function ensure(player: Player): boolean
	if not PlayerDataService.isReady(player) or not PlayerDataService.isPersistent(player) then
		return false
	end
	local current = PlayerDataService.getSection(player, "daily")
	if type(current) == "table" and type(current.dayId) == "number" and current.dayId >= TimeService.dayId() then
		return true -- already today: nothing to write (most facts take this path)
	end
	local ok = PlayerDataService.update(player, "daily", function(daily)
		local today = TimeService.dayId()
		if type(daily.dayId) == "number" and today < daily.dayId then
			today = daily.dayId -- another server's clock behind: never back
		end
		if daily.dayId == today then
			return
		end
		local cycle = DailyCycle.read(daily.cycle)
		local skipped: { [number]: boolean } = {}
		local list = if type(daily.skipped) == "table" then daily.skipped else {}
		for _, dayId in list do
			if type(dayId) == "number" then
				skipped[dayId] = true
			end
		end
		DailyCycle.advance(cycle, today, skipped)
		local pool = activePool()
		local stage = ProgressionService.getStage(player)
		local drawn = pool and DailyGenerator.draw(pool, stage, DailyGenerator.seed(player.UserId, today, Daily.Revision), checksFor(player))
		local missions = {}
		for _, mission in drawn or {} do
			table.insert(missions, { id = mission.id, target = mission.target, value = 0, done = false, rewarded = false })
		end
		if not drawn then
			local kept = {}
			for _, dayId in list do
				if type(dayId) == "number" and dayId > today - SKIPPED_KEPT then
					table.insert(kept, dayId)
				end
			end
			table.insert(kept, today)
			daily.skipped = kept
			if pool then
				Log.info("DAILY_POOL_SHORT", MODULE, { userId = player.UserId, dayId = today, stage = stage })
			end
		end
		daily.v, daily.dayId, daily.rev, daily.stage = 1, today, Daily.Revision, stage
		daily.missions = missions
		daily.cycle = cycle
	end, false)
	return ok
end

local function section(player: Player): any
	return PlayerDataService.getSection(player, "daily")
end

-- The day's 3rd done mission counts the day: bonus (days 1-6) or the cycle reward (day 7).
local function countDay(player: Player)
	local daily = section(player)
	local done = 0
	for _, mission in daily.missions or {} do
		if mission.done then
			done += 1
		end
	end
	if done < math.min(Daily.Required, #(daily.missions or {})) then
		return
	end
	local preview = DailyCycle.read(daily.cycle)
	local result = DailyCycle.count(preview, daily.dayId)
	if not result then
		return
	end
	local stage = daily.stage
	local bonus = Daily.DayBonus[stage] or Daily.DayBonus.Early
	local gain: any
	if result.completed then
		gain = { resources = table.clone(Daily.CycleReward) }
	else
		local item = Daily.DayItems[result.day]
		gain = { coins = bonus.coins, resources = if item then { [item] = 1 } else nil }
	end
	local ok = PlayerDataService.exchange(player, {}, gain, "daily", function(data)
		local cycle = DailyCycle.read(data.cycle)
		local again = DailyCycle.count(cycle, data.dayId)
		if not again or again.day ~= result.day then
			return false, "AlreadyCounted"
		end
		data.cycle = cycle
	end, true)
	if not ok then
		return
	end
	if not result.completed then
		ProgressionService.grantXp(player, bonus.xp)
	else
		PlayerDataService.requestSave(player)
	end
	push(player, { kind = if result.completed then "CycleCompleted" else "DayCounted", day = result.day, cycle = result.completed })
end

local function reward(player: Player, index: number)
	local daily = section(player)
	local rule = Daily.MissionReward[daily.stage] or Daily.MissionReward.Early
	local ok = PlayerDataService.exchange(player, {}, { coins = rule.coins }, "daily", function(data)
		local mission = data.missions and data.missions[index]
		if not mission or not mission.done or mission.rewarded then
			return false, "AlreadyGranted"
		end
		mission.rewarded = true
	end, true)
	if ok then
		ProgressionService.grantXp(player, rule.xp)
		push(player, { kind = "Completed", index = index, reward = { coins = rule.coins, xp = rule.xp } })
	end
end

local listened: { [string]: boolean } = {}

local function onFact(player: Player, eventName: string, payload: any)
	local pool = activePool()
	if not pool or not ensure(player) then
		return
	end
	local daily = section(player)
	for index, mission in daily.missions or {} do
		if not mission.done then
			local entry = pool[mission.id]
			if not entry then
				-- the catalog lost this entry during the day: done, without reward
				PlayerDataService.update(player, "daily", function(data)
					data.missions[index].done, data.missions[index].rewarded = true, true
				end, false)
			else
				local def = ObjectiveTypes.Types[entry.objective.type]
				if def and table.find(def.events, eventName) then
					local objective = objectiveOf(entry, mission.target)
					local state = QuestLogic.readState({ progress = { o = mission.value } })
					if QuestLogic.apply(objective, state, payload) then
						local value, done = QuestLogic.value(objective, state), QuestLogic.isDone(objective, state)
						PlayerDataService.update(player, "daily", function(data)
							data.missions[index].value = value
							if done then
								data.missions[index].done = true
							end
						end, false)
						if done then
							reward(player, index)
						else
							push(player, { kind = "Progress", index = index, value = value })
						end
					end
				end
			end
		end
	end
	countDay(player)
end

---------------------------------------------------------------- read
local function view(player: Player): any
	local daily = section(player)
	local pool = activePool() or {}
	local missions = {}
	for _, mission in daily.missions or {} do
		local entry = pool[mission.id]
		local rule = Daily.MissionReward[daily.stage] or Daily.MissionReward.Early
		local normalized = entry and entry.objective.normalized == true
		table.insert(missions, {
			id = mission.id,
			text = if entry then (string.gsub(entry.name, "{n}", tostring(mission.target))) else mission.id,
			progress = { value = math.min(mission.value or 0, mission.target), target = mission.target, format = if normalized then "percent" else "count" },
			done = mission.done == true,
			reward = { coins = rule.coins, xp = rule.xp },
		})
	end
	local cycle = DailyCycle.read(daily.cycle)
	local nextDay = cycle.n + (if cycle.countedDay == daily.dayId then 0 else 1)
	local bonus = Daily.DayBonus[daily.stage] or Daily.DayBonus.Early
	return {
		ok = true,
		now = TimeService.now(),
		dayEndsAt = (TimeService.period("Day") :: any).endsAt,
		stage = daily.stage,
		available = #missions > 0,
		required = Daily.Required,
		missions = missions,
		cycle = {
			number = cycle.number,
			n = cycle.n,
			missed = cycle.missed,
			maxMissed = Daily.MaxMissed,
			length = Daily.CycleLength,
			countedToday = cycle.countedDay == daily.dayId,
			nextBonus = if nextDay >= Daily.CycleLength
				then { day = Daily.CycleLength, resources = Daily.CycleReward }
				else { day = math.max(nextDay, 1), coins = bonus.coins, xp = bonus.xp, item = Daily.DayItems[math.max(nextDay, 1)] },
		},
	}
end

-- GetDaily: no argument is read. Own rate limit.
function DailyService.request(player: Player): any
	local now = os.clock()
	if now - (lastAsk[player] or -math.huge) < GameConfig.Economy.DailyCooldown then
		return { ok = false, reason = "TooFast" }
	end
	lastAsk[player] = now
	if not PlayerDataService.isReady(player) then
		return { ok = false, reason = "NotReady" }
	elseif not PlayerDataService.isPersistent(player) then
		return { ok = false, reason = "NotPersistent" }
	end
	ensure(player)
	return view(player)
end

-- ADMINISTRATION ONLY (Owner Panel): read for the panel and tests.
function DailyService.describe(player: Player): any
	ensure(player)
	return view(player)
end

function DailyService.start()
	updateRemote = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("DailyUpdate") :: RemoteEvent?
	for _, pool in { Daily.Pool, Daily.DevPool } do
		for _, problem in DailyService.validate(pool) do
			Log.error("DAILY_CATALOG_INVALID", MODULE, { problem = problem })
		end
		for _, entry in pool do
			local def = type(entry) == "table" and type(entry.objective) == "table" and ObjectiveTypes.Types[entry.objective.type]
			for _, eventName in (def and def.events) or {} do
				if not listened[eventName] then
					listened[eventName] = true
					GameEvents.on(eventName, function(player, payload)
						onFact(player, eventName, payload)
					end)
				end
			end
		end
	end
	TimeService.onBoundary("Day", function()
		for _, player in Players:GetPlayers() do
			if ensure(player) then
				push(player, { kind = "Refresh" })
			end
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		if PlayerDataService.waitUntilReady(player) then
			ensure(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastAsk[player] = nil
	end)
end

return DailyService
