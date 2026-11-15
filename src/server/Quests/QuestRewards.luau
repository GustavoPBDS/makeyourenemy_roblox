-- Grants what a quest gives. It only calls the entry points every other reward
-- already uses (ProgressionService.unlockAbility, grantXp and
-- PlayerDataService.addCoins): no reward rule lives here.
-- Nothing in this module yields, so a claim is atomic with the "claimed" mark
-- QuestService writes just before calling grant.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerDataService = require(script.Parent.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.Parent.ProgressionService)

export type Granted = { abilities: { string }, coins: number, totalCoins: number?, xp: number, level: number?, levelsGained: number }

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

-- Grants the rewards and tells what was actually given.
function QuestRewards.grant(player: Player, quest: any): Granted
	local rewards = quest.rewards or {}
	local granted: Granted = { abilities = {}, coins = 0, totalCoins = nil, xp = 0, level = nil, levelsGained = 0 }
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
	if rewards.xp then
		local result = ProgressionService.grantXp(player, rewards.xp)
		if result then
			granted.xp, granted.level, granted.levelsGained = result.xp, result.level, result.levelsGained
		end
	end
	return granted
end

return QuestRewards
