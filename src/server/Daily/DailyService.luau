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

local function push(player: Player, update: any)
	if updateRemote and player.Parent == Players then
		updateRemote:FireClient(player, update)
	end
end

---------------------------------------------------------------- rules
-- Pure rules on a `daily` table, shared by the saved profile and the admin
-- sandbox, so the sandbox proves the same idempotence the game relies on.

-- Moves `daily` to `today`: rolls the cycle (misses) and draws the new set.
local function rollTo(player: Player, daily: any, today: number)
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
end

-- Marks a done mission's reward as given; refuses (false, reason) a second time.
local function markRewarded(daily: any, index: number): (boolean?, string?)
	local mission = daily.missions and daily.missions[index]
	if not mission or not mission.done or mission.rewarded then
		return false, "AlreadyGranted"
	end
	mission.rewarded = true
	return nil
end

-- Counts the day in the cycle when enough missions are done; nil + reason if not
-- (not enough, or this day was already counted).
local function countToday(daily: any): (any?, string?)
	local done = 0
	for _, mission in daily.missions or {} do
		if mission.done then
			done += 1
		end
	end
	if #(daily.missions or {}) == 0 or done < math.min(Daily.Required, #daily.missions) then
		return nil, "NotEnough"
	end
	local cycle = DailyCycle.read(daily.cycle)
	local result = DailyCycle.count(cycle, daily.dayId)
	if not result then
		return nil, "AlreadyCounted"
	end
	daily.cycle = cycle
	return result
end

-- What counting a day gives: coins/resources (atomic) and XP (after).
local function dayGain(stage: any, result: any): (any, number)
	local bonus = Daily.DayBonus[stage] or Daily.DayBonus.Early
	if result.completed then
		return { resources = table.clone(Daily.CycleReward) }, 0
	end
	local item = Daily.DayItems[result.day]
	return { coins = bonus.coins, resources = if item then { [item] = 1 } else nil }, bonus.xp
end

local function missionRule(stage: any): any
	return Daily.MissionReward[stage] or Daily.MissionReward.Early
end

---------------------------------------------------------------- the day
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
		if daily.dayId ~= today then
			rollTo(player, daily, today)
		end
	end, false)
	return ok
end

local function section(player: Player): any
	return PlayerDataService.getSection(player, "daily")
end

-- The day's 3rd done mission counts the day: bonus (days 1-6) or the cycle reward (day 7).
-- True if it was counted now.
local function countDay(player: Player): boolean
	local daily = section(player) -- a copy: the preview changes nothing
	local result = countToday(daily)
	if not result then
		return false
	end
	local gain, xp = dayGain(daily.stage, result)
	local ok = PlayerDataService.exchange(player, {}, gain, "daily", function(data)
		local again, why = countToday(data)
		if not again or again.day ~= result.day then
			return false, why or "AlreadyCounted"
		end
		return nil
	end, true)
	if not ok then
		return false
	end
	if result.completed then
		PlayerDataService.requestSave(player)
	else
		ProgressionService.grantXp(player, xp)
	end
	push(player, { kind = if result.completed then "CycleCompleted" else "DayCounted", day = result.day, cycle = result.completed })
	return true
end

-- Grants a done mission's reward once. True if it was granted now.
local function reward(player: Player, index: number): boolean
	local rule = missionRule(section(player).stage)
	local ok = PlayerDataService.exchange(player, {}, { coins = rule.coins }, "daily", function(data)
		return markRewarded(data, index)
	end, true)
	if ok then
		ProgressionService.grantXp(player, rule.xp)
		push(player, { kind = "Completed", index = index, reward = { coins = rule.coins, xp = rule.xp } })
	end
	return ok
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

---------------------------------------------------------------- administration
-- ADMINISTRATION ONLY (Owner Panel, Admin/DailyActions): nothing below is called
-- from elsewhere.

-- Read for the panel and tests.
function DailyService.describe(player: Player): any
	ensure(player)
	return view(player)
end

local function summarize(daily: any): string
	local parts = {}
	for index, mission in daily.missions or {} do
		table.insert(parts, `{index}:{mission.id} {math.min(mission.value or 0, mission.target)}/{mission.target}{if mission.rewarded then " paid" elseif mission.done then " done" else ""}`)
	end
	local cycle = DailyCycle.read(daily.cycle)
	local missions = if #parts > 0 then table.concat(parts, ", ") else "no set"
	return `day {tostring(daily.dayId)} {tostring(daily.stage)} | {missions} | cycle #{cycle.number} day {cycle.n}/{Daily.CycleLength} missed {cycle.missed} resets {cycle.resets} counted {tostring(cycle.countedDay == daily.dayId)} | skipped {#(daily.skipped or {})}`
end

function DailyService.adminSummary(player: Player): string
	ensure(player)
	return summarize(section(player))
end

-- Completes mission `index` of today's real set through the normal path: the
-- reward and the day count go through the same once-only exchange as playing.
function DailyService.adminCompleteMission(player: Player, index: number): (boolean, string?)
	if not PlayerDataService.isPersistent(player) then
		return false, "NotPersistent"
	elseif not ensure(player) then
		return false, "NotReady"
	end
	local mission = (section(player).missions or {})[index]
	if not mission then
		return false, "NoMission"
	elseif mission.done then
		return false, "AlreadyDone"
	end
	PlayerDataService.update(player, "daily", function(data)
		data.missions[index].value, data.missions[index].done = mission.target, true
	end, false)
	reward(player, index)
	countDay(player)
	return true
end

-- Duplication probe: retries every reward and the day count of today's real
-- set. Already granted ones must be refused; the answer counts what was paid.
function DailyService.adminRetryRewards(player: Player): (boolean, string?)
	if not ensure(player) then
		return false, "NotPersistent"
	end
	local paid = 0
	for index in section(player).missions or {} do
		if reward(player, index) then
			paid += 1
		end
	end
	local counted = countDay(player)
	return true, `paid {paid} counted {tostring(counted)}`
end

-- Isolated scenario: an in-memory copy of the target's `daily` with its own
-- clock offset. Same rules (roll, misses, once-only flags, day count), nothing
-- saved or granted, the real calendar untouched. Gone when the player leaves.
type Sandbox = { daily: any, offset: number, coins: number, xp: number, resources: { [string]: number }, refused: number }
local sandboxes: { [Player]: Sandbox } = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

local function sandboxSummary(box: Sandbox): string
	local items = {}
	for resourceId, amount in box.resources do
		table.insert(items, `{resourceId} {amount}`)
	end
	table.sort(items)
	return `[sandbox +{box.offset // 3600}h] {summarize(box.daily)} | would grant coins {box.coins} xp {box.xp} items {if #items > 0 then table.concat(items, ", ") else "-"} | refused {box.refused}`
end

function DailyService.adminSandboxSummary(player: Player): string
	local box = sandboxes[player]
	return if box then sandboxSummary(box) else "no sandbox"
end

function DailyService.adminSandboxStart(player: Player): (boolean, string?)
	ensure(player)
	sandboxes[player] = { daily = deepCopy(section(player)), offset = 0, coins = 0, xp = 0, resources = {}, refused = 0 }
	return true
end

function DailyService.adminSandboxEnd(player: Player): (boolean, string?)
	if not sandboxes[player] then
		return false, "NoSandbox"
	end
	sandboxes[player] = nil
	return true
end

-- Moves the sandbox clock forward and rolls its day (misses, new set).
function DailyService.adminSandboxAdvance(player: Player, hours: number): (boolean, string?)
	local box = sandboxes[player]
	if not box then
		return false, "NoSandbox"
	end
	box.offset += hours * 3600
	local today = TimeService.dayId(TimeService.now() + box.offset)
	if type(box.daily.dayId) ~= "number" or box.daily.dayId < today then
		rollTo(player, box.daily, today)
	end
	return true
end

-- Completes sandbox mission `index` (again, if already done: the once-only flag
-- must refuse it) and counts the day when enough are done.
function DailyService.adminSandboxComplete(player: Player, index: number): (boolean, string?)
	local box = sandboxes[player]
	if not box then
		return false, "NoSandbox"
	end
	local mission = (box.daily.missions or {})[index]
	if not mission then
		return false, "NoMission"
	end
	mission.value, mission.done = mission.target, true
	if markRewarded(box.daily, index) == false then
		box.refused += 1
	else
		local rule = missionRule(box.daily.stage)
		box.coins += rule.coins
		box.xp += rule.xp
	end
	local result = countToday(box.daily)
	if result then
		local gain, xp = dayGain(box.daily.stage, result)
		box.coins += gain.coins or 0
		box.xp += xp
		for resourceId, amount in gain.resources or {} do
			box.resources[resourceId] = (box.resources[resourceId] or 0) + amount
		end
	end
	return true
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
		sandboxes[player] = nil
	end)
end

return DailyService
