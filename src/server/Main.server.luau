-- Server entry point: wires remotes to services.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityService = require(script.Parent.AbilityService)
local AdminService = require(script.Parent.AdminService)
local ArenaService = require(script.Parent.ArenaService)
local BoostService = require(script.Parent.Economy.BoostService)
local CombatService = require(script.Parent.CombatService)
local DailyService = require(script.Parent.Daily.DailyService)
local InventoryService = require(script.Parent.InventoryService)
local MasteryService = require(script.Parent.MasteryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)
local ProgressionService = require(script.Parent.ProgressionService)
local QuestService = require(script.Parent.QuestService)
local ResourceService = require(script.Parent.ResourceService)
local RerollService = require(script.Parent.RerollService)
local SkillDetailsService = require(script.Parent.SkillDetailsService)
local ShopService = require(script.Parent.Economy.ShopService)
local SkillService = require(script.Parent.SkillService)
local TimeService = require(script.Parent.TimeService)
local WorldInteractionService = require(script.Parent.WorldInteractionService)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- Services start before the remotes are wired. A remote declared in
-- default.project.json but missing from the place (rojo serve not restarted
-- after it was added) raises below; that must only cost the feature of that
-- remote, never the loading of player data, stats and progression.
TimeService.start()
PlayerStatsService.start()
ProgressionService.start()
SkillService.start()
ArenaService.start()
QuestService.start()
WorldInteractionService.start()
ResourceService.start()
RerollService.init()
SkillDetailsService.init()
MasteryService.start()
DailyService.start()
BoostService.start()
ShopService.start()

Remotes.GetInventory.OnServerInvoke = function(player: Player)
	local ready = PlayerDataService.waitUntilReady(player) -- yields until data is loaded
	return {
		itemIds = InventoryService.getItemIds(player),
		coins = PlayerDataService.getCoins(player) or 0,
		saved = ready and PlayerDataService.isPersistent(player), -- false only in a Studio session without saving
	}
end

-- Summons the public boss. Only works for the player holding the arena reservation.
Remotes.CreateBoss.OnServerInvoke = function(player: Player, familyId: any, itemIds: any)
	return ArenaService.summon(player, familyId, itemIds)
end

-- The only client -> server arena requests; both are validated and rate limited there.
Remotes.ArenaAction.OnServerEvent:Connect(function(player: Player, action: any)
	if action == "CancelReservation" then
		ArenaService.cancelReservation(player)
	elseif action == "ReturnToHub" then
		ArenaService.returnToHub(player)
	elseif action == "ToggleQueue" then
		ArenaService.toggleQueue(player)
	end
end)

-- No target is read from the client: it is always the arena boss, and only for participants.
Remotes.BasicAttack.OnServerEvent:Connect(function(player: Player)
	CombatService.basicAttack(player, ArenaService.getBossFor(player))
end)

-- `action` is "Dash" or a slot number: the client never names a skill, the server
-- looks up what is equipped. Arguments are untrusted; AbilityService validates them.
Remotes.UseAbility.OnServerEvent:Connect(function(player: Player, action: any, direction: any)
	AbilityService.use(player, ArenaService.getBossFor(player), action, direction)
end)

-- Loadout change: slot number and a skill id (nil empties the slot). Validated in SkillService.
Remotes.EquipSkill.OnServerInvoke = function(player: Player, slot: any, abilityId: any)
	local ok, reason = SkillService.equip(player, slot, abilityId)
	return { ok = ok, reason = reason }
end

-- Passive Loadout: slot number and a skill id (nil empties the slot). Validated in
-- SkillService.requestPassive (rate limit shared with EquipSkill). Never returns data.
Remotes.SetPassive.OnServerInvoke = function(player: Player, slot: any, abilityId: any)
	local ok, reason = SkillService.requestPassive(player, slot, abilityId)
	return { ok = ok, reason = reason }
end

-- Substat reroll (action "Get" | "Start" abilityId rev | "Accept" txn | "Decline" txn).
-- RerollService.request validates everything and holds its own rate limit.
-- Returns { ok, reason?, pending?, confirmed?, rev }; the client never sends a cost or a roll.
Remotes.Reroll.OnServerInvoke = function(player: Player, action: any, arg: any, rev: any)
	return RerollService.request(player, action, arg, rev)
end

-- Read only: the Skills window picture (substats at 100% and applied, milestones,
-- slots, reroll cost and pending), all computed on the server. Own rate limit.
Remotes.GetSkillDetails.OnServerInvoke = function(player: Player)
	return SkillDetailsService.request(player)
end

-- Read only: the Elemental Mastery of the running track (levels, reserve, open
-- proof and why it is unavailable). No argument is read. Own rate limit.
Remotes.GetMastery.OnServerInvoke = function(player: Player)
	return MasteryService.request(player)
end

-- Quests the player may see (secret ones are left out by the server).
Remotes.GetQuests.OnServerInvoke = function(player: Player)
	PlayerDataService.waitUntilReady(player) -- yields until data is loaded
	return QuestService.getViews(player)
end

-- "Claim" or "Activate" a quest. Progress is never reported by the client.
Remotes.QuestAction.OnServerInvoke = function(player: Player, action: any, questId: any)
	return QuestService.handleAction(player, action, questId)
end

-- Daily missions (read only; progress comes from server facts, rewards are
-- automatic). No argument is read. Own rate limit.
Remotes.GetDaily.OnServerInvoke = function(player: Player)
	return DailyService.request(player)
end

-- Phase 3 economy (Desktop, Economy/*): potions and merchants. The client sends
-- only a resource id, an offer id and a quantity; everything else is the server's.
Remotes.UseConsumable.OnServerInvoke = function(player: Player, resourceId: any)
	return BoostService.use(player, resourceId)
end
Remotes.ShopAction.OnServerInvoke = function(player: Player, action: any, offerId: any, quantity: any)
	return ShopService.handle(player, action, offerId, quantity)
end

-- Owner administration. Authorization (the owner's UserId) and every argument
-- are checked in AdminService on each request; nobody else gets anything.
Remotes.AdminRequest.OnServerInvoke = function(player: Player, action: any, targetUserId: any, value: any, confirm: any)
	return AdminService.handle(player, action, targetUserId, value, confirm)
end
