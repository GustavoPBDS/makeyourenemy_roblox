-- Owner administration: the single entry for every administrative request.
--
-- Authorization: only the player whose numeric UserId equals
-- Admin/AdminConfig.OwnerUserId (0 = administration off). Checked here, on the
-- server, on EVERY request. Nothing else grants access: not a username, not
-- DevMode, not friendship, group rank or owning a private server. The panel in
-- the client is only a view; a request from anyone else is refused whatever it says.
--
-- This module only authorizes, validates, dispatches and records. The rules of
-- each change stay in the service that owns them (ProgressionService,
-- InventoryService, QuestService, ArenaService...). There is no way to run
-- arbitrary code: a request names one action of a fixed list and one value.
--
-- ADDING AN ACTION: one more entry in a module of server/Admin (or a new module
-- listed in ACTION_MODULES). The panel is built from the catalog this service
-- sends, so no client change is needed.
--   { name = "UniqueName", label = "Button text",
--     arg = { kind = "number", min = a, max = b }    whole number in the range
--         | { kind = "skill" | "item" | "quest" }    an existing id (official skills only)
--         | nil                                       no value
--     needsTarget = false      the action is not about a player (arena)
--     destructive = true       refused unless the request carries confirm = true
--     blockedInCombat = true   refused while the target takes part in an encounter
--     persistent = true        changes saved data: a priority save is requested
--     run = function(context) -> ok, reason?, before?, after?
--           context = { admin = Player, target = Player?, value = validated value } }
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local Items = require(Config.Items)
local Log = require(ReplicatedStorage.Shared.Log)
local AdminConfig = require(script.Parent.Admin.AdminConfig)
local ArenaService = require(script.Parent.ArenaService)
local InventoryService = require(script.Parent.InventoryService)
local MasteryService = require(script.Parent.MasteryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local ProgressionService = require(script.Parent.ProgressionService)
local QuestService = require(script.Parent.QuestService)
local QuestCatalog = require(script.Parent.Quests.QuestCatalog)
local SkillService = require(script.Parent.SkillService)
local RerollService = require(script.Parent.RerollService)

local MODULE = "AdminService"
local ACTION_MODULES = { "ProgressionActions", "SkillActions", "InventoryActions", "ResourceActions", "QuestActions", "PlayerActions", "ArenaActions", "MasteryActions", "DailyActions", "EconomyActions" }
local REFRESH = "Refresh" -- built in: only returns the current picture
local MAX_ID_LENGTH = 100

local AdminService = {}
local actions: { [string]: any } = {}
local catalog: { any } = {} -- what the panel needs to draw each action, in order
local history: { any } = {} -- most recent last; at most AdminConfig.LogSize
local lastRequest: { [Player]: number } = {}
local lastWarning: { [number]: number } = {}

for _, moduleName in ACTION_MODULES do
	local group = require(script.Parent.Admin[moduleName])
	for _, action in group.actions do
		assert(actions[action.name] == nil and action.name ~= REFRESH, `duplicate admin action {action.name}`)
		actions[action.name] = action
		table.insert(catalog, {
			name = action.name,
			label = action.label,
			category = group.category,
			arg = action.arg,
			destructive = action.destructive == true,
			needsTarget = action.needsTarget ~= false,
		})
	end
end

---------------------------------------------------------------- authorization
-- The only authorization rule of the game's administration.
function AdminService.isOwner(player: Player): boolean
	local ownerId = AdminConfig.OwnerUserId
	return type(ownerId) == "number" and ownerId > 0 and typeof(player) == "Instance" and player:IsA("Player") and player.UserId == ownerId
end

---------------------------------------------------------------- validation
local function isWhole(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge and value % 1 == 0
end

local function isId(value: any): boolean
	return type(value) == "string" and value ~= "" and #value <= MAX_ID_LENGTH
end

-- (true, clean value) or (false).
local function readValue(spec: any, value: any): (boolean, any)
	if spec == nil then
		return true, nil
	elseif spec.kind == "number" then
		return isWhole(value) and value >= spec.min and value <= spec.max, value
	elseif spec.kind == "skill" then
		-- Grantable skills only, as in options.skill: not test content, not a starter skill.
		return isId(value) and Abilities[value] ~= nil and not Abilities[value].provisional and not Abilities[value].starter, value
	elseif spec.kind == "item" then
		return isId(value) and Items[value] ~= nil, value
	elseif spec.kind == "quest" then
		return QuestCatalog.get(value) ~= nil, value
	end
	return false, nil
end

local function findPlayer(userId: any): Player?
	return if isWhole(userId) then Players:GetPlayerByUserId(userId) else nil
end

---------------------------------------------------------------- record
local function record(admin: Player, target: Player?, actionName: string, value: any, ok: boolean, reason: string?, before: any, after: any)
	local entry = {
		at = os.time(),
		admin = admin.UserId,
		target = target and target.UserId,
		action = actionName,
		value = if value == nil then nil else tostring(value),
		before = if before == nil then nil else tostring(before),
		after = if after == nil then nil else tostring(after),
		ok = ok,
		reason = reason,
	}
	table.insert(history, entry)
	while #history > AdminConfig.LogSize do
		table.remove(history, 1)
	end
	Log.info("ADMIN_ACTION", MODULE, entry)
end

-- The administrative record kept in memory, oldest first (a copy).
function AdminService.getHistory(): { any }
	return table.clone(history)
end

---------------------------------------------------------------- what the panel shows
local function describePlayer(player: Player)
	local ready = PlayerDataService.isReady(player)
	local info: any = { userId = player.UserId, name = player.Name, ready = ready }
	if not ready then
		return info
	end
	local loadout, slots = SkillService.getLoadout(player), {}
	for slot = 1, 4 do
		slots[slot] = loadout[slot] or ""
	end
	local quests = {}
	for _, view in QuestService.getAdminViews(player) do
		local objectives = {}
		for _, step in view.steps do
			for _, objective in step.objectives or {} do
				table.insert(objectives, `{objective.text}: {objective.value} / {objective.target}`)
			end
		end
		table.insert(quests, { id = view.id, name = view.name, status = view.status, secret = view.secret, rewardTaken = view.rewardTaken, objectives = objectives })
	end
	info.persistent = PlayerDataService.isPersistent(player)
	info.inCombat = ArenaService.getBossFor(player) ~= nil
	info.level = ProgressionService.getLevel(player)
	info.xp = ProgressionService.getXp(player)
	info.xpToNext = ProgressionService.getXpToNext(player)
	info.stage = ProgressionService.getStage(player)
	info.openSlots = SkillService.getAvailableSlots(player)
	info.stats = table.clone(PlayerStatsService.get(player))
	info.skills = ProgressionService.getUnlockedAbilities(player)
	info.loadout = slots
	local passives, passiveSlots = SkillService.getPassives(player), {} -- dense list: sparse tables do not cross remotes intact
	for slot = 1, SkillService.PASSIVE_SLOT_COUNT do
		passiveSlots[slot] = passives[slot] or ""
	end
	info.passives = passiveSlots
	info.pendingReroll = RerollService.describe(player) -- every saved pending: field, abilityId, txn, usable, visible
	info.coins = PlayerDataService.getCoins(player) or 0
	info.items = InventoryService.getItemIds(player)
	info.resources = PlayerDataService.getResources(player)
	info.quests = quests
	info.mastery = MasteryService.describe(player) -- running track, or nil
	return info
end

local function listIds(source: { [string]: any }, keep: (id: string, definition: any) -> boolean): { string }
	local ids = {}
	for id, definition in source do
		if keep(id, definition) then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

local function snapshot(target: Player)
	local players = {}
	for _, player in Players:GetPlayers() do
		table.insert(players, { userId = player.UserId, name = player.Name })
	end
	table.sort(players, function(a, b)
		return a.userId < b.userId
	end)
	local recent = {}
	for index = math.max(1, #history - AdminConfig.LogShown + 1), #history do
		table.insert(recent, history[index])
	end
	return {
		players = players,
		target = describePlayer(target),
		arena = ArenaService.getStatus(),
		actions = catalog,
		options = {
			skill = listIds(Abilities, function(_, definition)
				return not definition.provisional and not definition.starter -- a starter skill is everyone's: nothing to grant or remove
			end),
			item = listIds(Items, function(id)
				return not InventoryService.isStarter(id)
			end),
			quest = table.clone(QuestCatalog.order),
		},
		log = recent,
	}
end

---------------------------------------------------------------- the request
-- AdminRequest remote. Every argument is untrusted.
-- Returns { ok, reason, saved, data }:
--   saved   "Pending" (applied in memory; the save was requested), "Confirmed"
--           (Save now), "SessionOnly" (this session is not saved at all)
--   data    the current picture (only ever sent to the owner)
function AdminService.handle(player: Player, actionName: any, targetUserId: any, value: any, confirm: any)
	if not AdminService.isOwner(player) then
		-- The panel script of every client asks once whether it may exist: quiet.
		-- Anything else from a non-owner is someone trying.
		local now = os.clock()
		if actionName ~= REFRESH and now - (lastWarning[player.UserId] or -math.huge) >= AdminConfig.WarnInterval then
			lastWarning[player.UserId] = now
			Log.warn("ADMIN_UNAUTHORIZED", MODULE, { userId = player.UserId, action = string.sub(tostring(actionName), 1, 40) })
		end
		return { ok = false, reason = "Unauthorized" }
	end

	local now = os.clock()
	if now - (lastRequest[player] or -math.huge) < AdminConfig.ActionCooldown then
		return { ok = false, reason = "TooFast" }
	end
	lastRequest[player] = now

	local shown = findPlayer(targetUserId) or player -- whose data the answer carries
	local function refuse(reason: string)
		return { ok = false, reason = reason, data = snapshot(shown) }
	end
	if actionName == REFRESH then
		return { ok = true, data = snapshot(shown) }
	end

	local action = if type(actionName) == "string" then actions[actionName] else nil
	if not action then
		return refuse("UnknownAction")
	end
	local target: Player? = nil
	if action.needsTarget ~= false then
		target = findPlayer(targetUserId)
		if not target then
			return refuse("InvalidTarget")
		elseif not PlayerDataService.isReady(target) then
			return refuse("TargetNotReady")
		end
	end
	local valid, clean = readValue(action.arg, value)
	if not valid then
		return refuse("InvalidValue")
	elseif action.destructive and confirm ~= true then
		return refuse("NeedsConfirmation")
	elseif action.blockedInCombat and target and ArenaService.getBossFor(target) then
		record(player, target, action.name, clean, false, "InCombat", nil, nil)
		return refuse("InCombat") -- would interfere with the fight: try again after it
	end

	local ok, reason, before, after = action.run({ admin = player, target = target, value = clean })
	record(player, target, action.name, clean, ok == true, reason, before, after)
	if not ok then
		return refuse(reason or "Failed")
	end
	local saved = nil
	if target and action.name == "SaveNow" then
		saved = "Confirmed"
	elseif target and action.persistent then
		PlayerDataService.requestSave(target)
		saved = if PlayerDataService.isPersistent(target) then "Pending" else "SessionOnly"
	end
	return { ok = true, saved = saved, data = snapshot(if shown:IsDescendantOf(Players) then shown else player) }
end

Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

return AdminService
