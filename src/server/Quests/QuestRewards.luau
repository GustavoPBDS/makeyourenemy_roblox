-- Grants what a quest gives. It only calls the entry points every other reward
-- already uses (ProgressionService.unlockAbility, grantXp,
-- PlayerDataService.addCoins and ResourceService.grant): no reward rule lives here.
-- Nothing in this module yields, so a claim is atomic with the "claimed" mark
-- QuestService writes just before calling grant.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.Parent.ProgressionService)
local ResourceService = require(script.Parent.Parent.ResourceService)

export type Granted = { abilities: { string }, coins: number, totalCoins: number?, xp: number, level: number?, levelsGained: number, resources: { [string]: number }? }

local QuestRewards = {}

local function sourceOf(quest: any): string
	return GameConfig.Quests.Categories[quest.category or "Skill"].source
end

-- A skill the player already has (from any source) is simply not granted again.
-- Test content is never collected, so a test quest "grants" nothing.
local function isHarmless(quest: any, reason: string?): boolean
	return reason == "AlreadyUnlocked" or (reason == "Provisional" and quest.provisional == true)
end

-- (true) if every reward can be granted now, else (false, reason).
function QuestRewards.check(player: Player, quest: any): (boolean, string?)
	local rewards = quest.rewards or {}
	for _, abilityId in rewards.abilities or {} do
		local ok, reason = ProgressionService.canUnlockAbility(player, abilityId, sourceOf(quest))
		if not ok and not isHarmless(quest, reason) then
			return false, reason
		end
	end
	return true, nil
end

-- "ReforgeCrystal:2,..." for logs (sorted, stable).
function QuestRewards.describeResources(resources: { [string]: number }?): string
	local parts = {}
	for resourceId, amount in resources or {} do
		table.insert(parts, `{resourceId}:{amount}`)
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

-- Grants the rewards and tells what was actually given.
function QuestRewards.grant(player: Player, quest: any): Granted
	local rewards = quest.rewards or {}
	local granted: Granted = { abilities = {}, coins = 0, totalCoins = nil, xp = 0, level = nil, levelsGained = 0, resources = nil }
	for _, abilityId in rewards.abilities or {} do
		if ProgressionService.unlockAbility(player, abilityId, sourceOf(quest)) then
			table.insert(granted.abilities, abilityId)
		end
	end
	if rewards.coins then
		local total = PlayerDataService.addCoins(player, rewards.coins)
		if total then
			granted.coins, granted.totalCoins = rewards.coins, total
		end
	end
	for resourceId, amount in rewards.resources or {} do
		if ResourceService.grant(player, resourceId, amount, "Quest") then
			granted.resources = granted.resources or {} -- absent when the quest gives no resource
			granted.resources[resourceId] = amount
		end
	end
	if rewards.xp then
		local result = ProgressionService.grantXp(player, rewards.xp)
		if result then
			granted.xp, granted.level, granted.levelsGained = result.xp, result.level, result.levelsGained
		end
	end
	return granted
end

return QuestRewards
