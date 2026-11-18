-- Quests: progress, completion, claiming and what the player is shown.
--
-- Progress is automatic: nothing has to be accepted. Systems announce facts on
-- GameEvents and this service applies them to the objectives that are counting
-- (quest available, step active). A Manual quest counts only after it is started.
-- The client never reports progress: it can only ask to claim or to start a quest.
--
-- Pieces (server/Quests): QuestCatalog (definitions, checked and indexed),
-- ObjectiveTypes (the reusable behaviours), QuestLogic (rules over one state),
-- Requirements (conditions "right now"), QuestRewards (granting).
--
-- Saved in the `quests` section, through PlayerDataService only:
--   quests = { states = { [questId] = state } }      (state: see QuestLogic)
-- Counters are saved by the autosave. Finishing an objective, a discovery,
-- starting, completing and claiming a quest ask for a priority save.
-- This module keeps no progress of its own: only rate limits and pending pushes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local GameEvents = require(script.Parent.GameEvents)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ObjectiveTypes = require(script.Parent.Quests.ObjectiveTypes)
local QuestLogic = require(script.Parent.Quests.QuestLogic)
local QuestRewards = require(script.Parent.Quests.QuestRewards)
local Requirements = require(script.Parent.Quests.Requirements)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local MODULE = "QuestService"
local SECTION = "quests"
local Rules = GameConfig.Quests
local Types = ObjectiveTypes.Types

local QuestService = {}
local lastAction: { [Player]: number } = {}
local pendingPush: { [Player]: { [string]: boolean } } = {} -- frequent progress not sent yet

local function readStates(player: Player): { [string]: any }
	local section = PlayerDataService.getSection(player, SECTION)
	local states = section and section.states
	return if type(states) == "table" then states else {}
end

-- The "quests" requirement must exist before the catalog checks the definitions.
local QuestCatalog
Requirements.register("quests", {
	validate = function(value): string?
		if type(value) ~= "table" or #value == 0 then
			return "must be a list of quest ids"
		end
		for _, questId in value do
			if type(questId) ~= "string" then
				return "must be a list of quest ids"
			end
		end
		return nil
	end,
	list = function(player, value)
		local states = readStates(player)
		local items = {}
		for _, questId in value do
			local quest = QuestCatalog.get(questId)
			local state = QuestLogic.readState(states[questId])
			local known = quest and (not quest.secret or QuestLogic.hasProgress(state))
			table.insert(items, {
				text = if known then `Complete the quest {quest.name}` else "Complete a hidden quest",
				met = quest ~= nil and state.completed,
			})
		end
		return items
	end,
})
QuestCatalog = require(script.Parent.Quests.QuestCatalog)

---------------------------------------------------------------- state of one quest
local function isStarted(quest: any, state: QuestLogic.State): boolean
	return quest.activation ~= "Manual" or state.activated
end

-- True while events and conditions may move this quest forward.
local function isRunning(player: Player, quest: any, state: QuestLogic.State): boolean
	return not state.completed and isStarted(quest, state) and Requirements.check(player, quest.prerequisites)
end

-- A secret quest is not shown (or named) before the player touched it.
local function isRevealed(player: Player, quest: any, state: QuestLogic.State): boolean
	return not quest.secret or QuestLogic.hasProgress(state) or (quest.reveal ~= nil and Requirements.check(player, quest.reveal))
end

-- Reads the Live objectives that are counting, marks the quest completed when
-- every step is done. Returns true if the state changed.
local function settle(player: Player, quest: any, state: QuestLogic.State): boolean
	local changed = false
	repeat
		local again = false -- a met objective may open the next step
		for _, objective in QuestLogic.activeObjectives(quest, state) do
			local kind = Types[objective.type]
			if kind.kind == "Live" and QuestLogic.latch(objective, state, kind.current(objective, player)) then
				again, changed = true, true
			end
		end
	until not again
	if not state.completed and QuestLogic.allDone(quest, state) then
		state.completed = true
		changed = true
	end
	return changed
end

local function commit(player: Player, changes: { [string]: QuestLogic.State }, important: boolean): boolean
	return (PlayerDataService.update(player, SECTION, function(section)
		if type(section.states) ~= "table" then
			section.states = {}
		end
		for questId, state in changes do
			section.states[questId] = QuestLogic.writeState(state)
		end
	end, important))
end

---------------------------------------------------------------- what the player sees
-- Everything the interface may know about one quest. Hidden text is not sent.
-- `full` (administration only) also shows what is hidden from the player.
local function buildView(player: Player, quest: any, state: QuestLogic.State, full: boolean?)
	local requirements = Requirements.list(player, quest.prerequisites)
	local available = true
	for _, item in requirements do
		available = available and item.met
	end
	-- `claimed` outlives a reset by the administration (the reward is never given
	-- twice), so it only means "Claimed" for a quest that is completed.
	local status = if state.completed
		then (if state.claimed then "Claimed" else "Completed")
		elseif not available then "Locked"
		elseif not isStarted(quest, state) then "Inactive"
		else "Active"
	local counting = status == "Active"
	local activeSteps = QuestLogic.activeSteps(quest, state)

	local steps = {}
	for index, step in quest.steps do
		local done = QuestLogic.stepDone(step, state)
		local active = counting and activeSteps[index] == true
		local objectives, touched = {}, false
		for _, objective in step.objectives do
			local target = QuestLogic.target(objective)
			local value = QuestLogic.value(objective, state)
			local kind = Types[objective.type]
			if active and kind.kind == "Live" and value < target then
				value = math.clamp(kind.current(objective, player), 0, target)
			end
			touched = touched or value > 0
			if objective.hidden and value <= 0 and not full then
				table.insert(objectives, { done = false }) -- "???"
			else
				table.insert(objectives, { text = objective.description, value = math.floor(value), target = target, done = value >= target })
			end
		end
		local shown = full or not step.hidden or done or touched or (quest.sequential and active)
		table.insert(steps, {
			text = if shown then step.description else nil,
			status = if done then "Done" elseif active then "Active" else "Locked",
			objectives = if shown then objectives else nil,
		})
	end

	local rewards = quest.rewards or {}
	return {
		id = quest.id,
		name = quest.name,
		description = quest.description,
		category = quest.category or "Skill",
		secret = quest.secret == true,
		sequential = quest.sequential == true,
		status = status,
		requirements = requirements,
		steps = steps,
		rewards = { abilities = table.clone(rewards.abilities or {}), coins = rewards.coins, xp = rewards.xp, resources = table.clone(rewards.resources or {}) },
		canClaim = state.completed and not state.claimed,
		rewardTaken = state.claimed, -- the reward was already given (it is never given twice)
		canActivate = status == "Inactive" and quest.activationObject == nil,
		needsObject = status == "Inactive" and quest.activationObject ~= nil,
	}
end

-- The quests this player may see, sorted by id.
function QuestService.getViews(player: Player): { any }
	local views = {}
	if not PlayerDataService.isReady(player) then
		return views
	end
	local states = readStates(player)
	for _, questId in QuestCatalog.order do
		local quest = QuestCatalog.quests[questId]
		local state = QuestLogic.readState(states[questId])
		if isRevealed(player, quest, state) then
			table.insert(views, buildView(player, quest, state))
		end
	end
	return views
end

local function send(player: Player, payload: any)
	-- Looked up when used: a remote missing from the place (rojo serve not
	-- restarted) must cost only these notices, never the start of the server.
	local remote = Remotes:FindFirstChild("QuestUpdate")
	if remote and player:IsDescendantOf(Players) then
		remote:FireClient(player, payload)
	end
end

-- event: "Progress" (silent), "Discovery" (progress worth a notice),
-- "Completed", "Claimed".
local function push(player: Player, quest: any, event: string, granted: any?)
	if not PlayerDataService.isReady(player) then
		return
	end
	local state = QuestLogic.readState(readStates(player)[quest.id])
	if isRevealed(player, quest, state) then
		send(player, { event = event, quest = buildView(player, quest, state), granted = granted })
	end
end

-- Damage and skill uses arrive many times per second: one push per NotifyDelay.
local function pushLater(player: Player, quest: any)
	local pending = pendingPush[player]
	if not pending then
		pending = {}
		pendingPush[player] = pending
		task.delay(Rules.NotifyDelay, function()
			if pendingPush[player] == pending then
				pendingPush[player] = nil
				for questId in pending do
					push(player, QuestCatalog.quests[questId], "Progress")
				end
			end
		end)
	end
	pending[quest.id] = true
end

-- Prerequisites, levels and collections changed: every view may be different.
local function pushAll(player: Player)
	if PlayerDataService.isReady(player) then
		send(player, { event = "Refresh", quests = QuestService.getViews(player) })
	end
end

---------------------------------------------------------------- claiming
-- Grants the rewards of a completed quest, once. Does not yield.
-- Returns (true, nil, granted) or (false, reason): "UnknownQuest", "NotReady",
-- "AlreadyClaimed", "NotCompleted", "RewardUnavailable".
function QuestService.claim(player: Player, questId: any): (boolean, string?, QuestRewards.Granted?)
	local quest = QuestCatalog.get(questId)
	if not quest then
		return false, "UnknownQuest", nil
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady", nil
	end
	local state = QuestLogic.readState(readStates(player)[quest.id])
	if not isRevealed(player, quest, state) then
		return false, "UnknownQuest", nil -- a secret quest is not confirmed to exist
	elseif state.claimed then
		return false, "AlreadyClaimed", nil
	elseif not state.completed then
		return false, "NotCompleted", nil
	end
	local grantable, problem = QuestRewards.check(player, quest)
	if not grantable then
		Log.warn("QUEST_REWARD_UNAVAILABLE", MODULE, { userId = player.UserId, quest = quest.id, reason = tostring(problem) })
		return false, "RewardUnavailable", nil
	end
	-- Marked before granting and with no yield in between: a second request finds
	-- it claimed, and both changes reach the same save.
	state.claimed = true
	if not commit(player, { [quest.id] = state }, true) then
		return false, "NotReady", nil
	end
	local granted = QuestRewards.grant(player, quest)
	Log.info("QUEST_CLAIMED", MODULE, { userId = player.UserId, quest = quest.id, abilities = table.concat(granted.abilities, ","), coins = granted.coins, xp = granted.xp, resources = QuestRewards.describeResources(granted.resources) })
	return true, nil, granted
end

-- After a commit: logs, auto claim and what the client is told.
local function report(player: Player, quest: any, completedNow: boolean, frequent: boolean)
	if completedNow then
		Log.info("QUEST_COMPLETED", MODULE, { userId = player.UserId, quest = quest.id })
		local granted = nil
		if quest.claim == "Auto" then
			local _, _, given = QuestService.claim(player, quest.id)
			granted = given
		end
		push(player, quest, "Completed", granted)
	elseif frequent then
		pushLater(player, quest)
	else
		push(player, quest, "Discovery")
	end
end

---------------------------------------------------------------- progress
-- Live objectives (level, collection...) of every quest that is counting. A
-- quest completed here may open another one, hence the passes.
local function refreshLive(player: Player)
	for _ = 1, #QuestCatalog.order + 1 do
		if not PlayerDataService.isReady(player) then
			return
		end
		local states = readStates(player)
		local changes, completed = {}, {}
		for _, quest in QuestCatalog.live do
			local state = QuestLogic.readState(states[quest.id])
			if isRunning(player, quest, state) and settle(player, quest, state) then
				changes[quest.id] = state
				if state.completed then
					table.insert(completed, quest)
				end
			end
		end
		if next(changes) == nil or not commit(player, changes, true) then
			return
		end
		for _, quest in completed do
			report(player, quest, true, false)
		end
		if #completed == 0 then
			return
		end
	end
end

-- Re-reads everything that depends on the player's present state. For systems
-- that change something a Live objective or a requirement looks at.
function QuestService.refresh(player: Player)
	refreshLive(player)
	pushAll(player)
end

local function onEvent(eventName: string, player: Player, payload: any)
	local listening = QuestCatalog.byEvent[eventName]
	local starters = if eventName == "WorldInteraction" then QuestCatalog.byActivationObject[payload.objectId] else nil
	if not (listening or starters) or not PlayerDataService.isReady(player) then
		return
	end
	local states = readStates(player)
	local changes: { [string]: QuestLogic.State } = {}
	local important = false

	-- A Manual quest started by interacting with its object. That interaction
	-- only starts it: the loop below still reads the quest as it was saved (not
	-- started), so it does not also count for an objective.
	for _, quest in starters or {} do
		local state = QuestLogic.readState(states[quest.id])
		if not state.activated and not state.completed and Requirements.check(player, quest.prerequisites) then
			state.activated = true
			settle(player, quest, state)
			changes[quest.id] = state
			important = true
			Log.info("QUEST_ACTIVATED", MODULE, { userId = player.UserId, quest = quest.id, by = "Object" })
		end
	end

	for _, quest in listening or {} do
		local state = QuestLogic.readState(states[quest.id])
		if state.completed or not isStarted(quest, state) then
			continue
		end
		-- Decided before anything is applied: one event never counts for a step
		-- and for the step it has just opened.
		local counting = {}
		for _, objective in QuestLogic.activeObjectives(quest, state) do
			local events = Types[objective.type].events
			if events and table.find(events, eventName) then
				table.insert(counting, objective)
			end
		end
		if #counting == 0 or not Requirements.check(player, quest.prerequisites) then
			continue
		end
		local touched = false
		for _, objective in counting do
			if Requirements.check(player, objective.requires) and QuestLogic.apply(objective, state, payload) then
				touched = true
				-- Worth a save soon: an objective finished, or a hand-made discovery.
				important = important or QuestLogic.isDone(objective, state) or Types[objective.type].kind ~= "Counter"
			end
		end
		if touched then
			settle(player, quest, state)
			changes[quest.id] = state
		end
	end

	if next(changes) == nil or not commit(player, changes, important) then
		return
	end
	local anyCompleted = false
	for questId, state in changes do
		anyCompleted = anyCompleted or state.completed
		report(player, QuestCatalog.quests[questId], state.completed, ObjectiveTypes.Frequent[eventName] == true)
	end
	if anyCompleted then
		QuestService.refresh(player) -- another quest may have been waiting for this one
	end
end

---------------------------------------------------------------- requests from the player
-- Starts a Manual quest. (true) or (false, reason): "UnknownQuest", "NotReady",
-- "NotManual", "NeedsObject", "AlreadyActive", "RequirementNotMet".
function QuestService.activate(player: Player, questId: any): (boolean, string?)
	local quest = QuestCatalog.get(questId)
	if not quest then
		return false, "UnknownQuest"
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady"
	end
	local state = QuestLogic.readState(readStates(player)[quest.id])
	if not isRevealed(player, quest, state) then
		return false, "UnknownQuest" -- a secret quest is not confirmed to exist
	elseif quest.activation ~= "Manual" then
		return false, "NotManual"
	elseif state.activated or state.completed then
		return false, "AlreadyActive"
	elseif quest.activationObject then
		return false, "NeedsObject"
	elseif not Requirements.check(player, quest.prerequisites) then
		return false, "RequirementNotMet"
	end
	state.activated = true
	settle(player, quest, state)
	if not commit(player, { [quest.id] = state }, true) then
		return false, "NotReady"
	end
	Log.info("QUEST_ACTIVATED", MODULE, { userId = player.UserId, quest = quest.id, by = "Player" })
	if state.completed then
		report(player, quest, true, false)
		QuestService.refresh(player)
	end
	return true, nil
end

-- QuestAction remote. Arguments are untrusted. Returns { ok, reason, quest, granted }.
function QuestService.handleAction(player: Player, action: any, questId: any)
	local now = os.clock()
	if now - (lastAction[player] or 0) < Rules.ActionCooldown then
		return { ok = false, reason = "TooFast" }
	end
	lastAction[player] = now

	local ok, reason, granted
	if action == "Claim" then
		ok, reason, granted = QuestService.claim(player, questId)
	elseif action == "Activate" then
		ok, reason = QuestService.activate(player, questId)
	else
		ok, reason = false, "InvalidAction"
	end
	if not ok then
		Log.debug("QUEST_ACTION_REJECTED", MODULE, { userId = player.UserId, action = tostring(action), reason = reason })
		return { ok = false, reason = reason }
	end
	local quest = QuestCatalog.get(questId)
	local view = buildView(player, quest, QuestLogic.readState(readStates(player)[quest.id]))
	return { ok = true, quest = view, granted = granted }
end

---------------------------------------------------------------- administration
-- ADMINISTRATION ONLY: called by AdminService after it authorized the owner.

-- Every quest of the catalog for this player, secret and hidden parts included.
function QuestService.getAdminViews(player: Player): { any }
	local views = {}
	if PlayerDataService.isReady(player) then
		local states = readStates(player)
		for _, questId in QuestCatalog.order do
			table.insert(views, buildView(player, QuestCatalog.quests[questId], QuestLogic.readState(states[questId]), true))
		end
	end
	return views
end

-- Marks a quest completed the way playing it would: every objective at its
-- target, every step done, then the normal completion (announcement, automatic
-- claim if the quest has one). The reward is NOT granted here: it is claimed as
-- usual, and never a second time. (true) or (false, reason): "UnknownQuest",
-- "NotReady", "AlreadyCompleted".
function QuestService.forceComplete(player: Player, questId: any): (boolean, string?)
	local quest = QuestCatalog.get(questId)
	if not quest then
		return false, "UnknownQuest"
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady"
	end
	local state = QuestLogic.readState(readStates(player)[quest.id])
	if state.completed then
		return false, "AlreadyCompleted"
	end
	for _, step in quest.steps do
		for _, objective in step.objectives do
			QuestLogic.fill(objective, state)
		end
	end
	state.activated = quest.activation == "Manual" or state.activated
	state.completed = true
	if not commit(player, { [quest.id] = state }, true) then
		return false, "NotReady"
	end
	report(player, quest, true, false)
	QuestService.refresh(player)
	return true, nil
end

-- Puts a quest back at the start: progress, discoveries, start and completion
-- are erased. Whether its reward was already given is KEPT, so doing the quest
-- again never grants it twice. (true) or (false, reason): "UnknownQuest",
-- "NotReady", "NothingToReset".
function QuestService.reset(player: Player, questId: any): (boolean, string?)
	local quest = QuestCatalog.get(questId)
	if not quest then
		return false, "UnknownQuest"
	elseif not PlayerDataService.isReady(player) then
		return false, "NotReady"
	end
	local state = QuestLogic.readState(readStates(player)[quest.id])
	if not (state.completed or state.activated or next(state.progress) or next(state.found)) then
		return false, "NothingToReset"
	end
	local fresh = QuestLogic.readState(nil)
	fresh.claimed = state.claimed
	if not commit(player, { [quest.id] = fresh }, true) then
		return false, "NotReady"
	end
	Log.info("QUEST_RESET", MODULE, { userId = player.UserId, quest = quest.id, rewardTaken = state.claimed })
	QuestService.refresh(player)
	return true, nil
end

---------------------------------------------------------------- lifecycle
local function onPlayerAdded(player: Player)
	if PlayerDataService.waitUntilReady(player) then -- yields until the profile is loaded
		refreshLive(player)
	end
end

function QuestService.start()
	local refreshEvents = {}
	for _, eventName in ObjectiveTypes.RefreshEvents do
		refreshEvents[eventName] = true
		GameEvents.on(eventName, QuestService.refresh)
	end
	for eventName in GameEvents.Names do
		if not refreshEvents[eventName] then
			GameEvents.on(eventName, function(player, payload)
				onEvent(eventName, player, payload)
			end)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastAction[player] = nil
		pendingPush[player] = nil
	end)
end

return QuestService
