-- Decides and grants boss-defeat rewards (server only). One grant per boss.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Items = require(Config.Items)
local Rarities = require(Config.Rarities)
local Log = require(ReplicatedStorage.Shared.Log)
local GainModifiers = require(script.Parent.Economy.GainModifiers)
local GameEvents = require(script.Parent.GameEvents)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local RewardConfig = require(script.Parent.RewardConfig)

local RewardRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Reward")

local MODULE = "RewardService"
local rng = Random.new()

local RewardService = {}

-- Coins of a win (Phase 3 B1): half the original formula times the category,
-- times the player's Wealth bonus (combat coins only, B6). One floor at the end.
local function computeCoins(player: Player, bossConfig): number
	local rules = RewardConfig.Coins
	local coins = rules.Base + bossConfig.maxHealth * rules.PerHealth
	for _, itemId in bossConfig.itemIds do
		local item = Items[itemId]
		coins += (item and rules.PerItemRarity[item.rarity]) or 0
	end
	local categoryMult = rules.CategoryMult[bossConfig.category or "Standard"] or 1
	return math.floor(coins * rules.Scale * categoryMult * GainModifiers.multiplier(player, "Coins"))
end

-- XP for defeating this boss. `category` and `xpMultiplier` are optional fields
-- of the boss configuration, reserved for future boss tiers and modifiers.
-- The player's Experience bonus applies (combat XP only, Phase 3 B6).
local function computeXp(player: Player, bossConfig): number
	local rules = RewardConfig.Xp
	local categoryMult = rules.CategoryMult[bossConfig.category or "Standard"] or 1
	local modifierMult = if type(bossConfig.xpMultiplier) == "number" then bossConfig.xpMultiplier else 1
	return math.floor(rules.Base * categoryMult * modifierMult * GainModifiers.multiplier(player, "Xp"))
end

-- Unowned items this boss composition can drop, lowest rarity first.
local function getCandidates(player: Player, bossConfig): { string }
	local elements: { [string]: boolean } = {}
	for _, itemId in bossConfig.itemIds do
		local item = Items[itemId]
		if item then
			elements[item.element] = true
		end
	end

	local candidates = {}
	for itemId, rule in RewardConfig.Drops do
		if Items[itemId] and #bossConfig.itemIds >= rule.minItems and not InventoryService.owns(player, itemId) then
			for _, element in rule.elements do
				if elements[element] then
					table.insert(candidates, itemId)
					break
				end
			end
		end
	end
	table.sort(candidates, function(a, b)
		local orderA, orderB = Rarities[Items[a].rarity].order, Rarities[Items[b].rarity].order
		if orderA ~= orderB then
			return orderA < orderB
		end
		return a < b
	end)
	return candidates
end

-- At most one item per defeat. Misses are counted so the pity rule can guarantee the drop.
-- Fortune (Phase 3 B6) raises the random chance relatively, capped at 1; the
-- guaranteed (pity) drop and eligibility do not change.
local function rollItem(player: Player, bossConfig): string?
	local fortune = GainModifiers.multiplier(player, "DropChance")
	for _, itemId in getCandidates(player, bossConfig) do
		local rarity = Items[itemId].rarity
		local attempts = PlayerDataService.getDropMisses(player, itemId) + 1
		if attempts >= RewardConfig.Pity[rarity] or rng:NextNumber() < math.min(RewardConfig.DropChance[rarity] * fortune, 1) then
			PlayerDataService.setDropMisses(player, itemId, nil)
			return itemId
		end
		PlayerDataService.setDropMisses(player, itemId, attempts)
	end
	return nil
end

-- Called once per rewarded player when a boss is defeated. One grant per player per boss.
function RewardService.grantBossDefeat(player: Player, boss)
	boss.rewardedUserIds = boss.rewardedUserIds or {}
	if boss.rewardedUserIds[player.UserId] then
		Log.warn("REWARD_DUPLICATE_BLOCKED", MODULE, { operation = "grantBossDefeat", userId = player.UserId })
		return
	end
	if not player:IsDescendantOf(Players) then
		return
	end
	if not PlayerDataService.isReady(player) then
		-- Should not happen: the gate refuses players without a loaded profile.
		-- Never a silent loss, and the player is not marked as paid.
		Log.warn("REWARD_SKIPPED_NO_DATA", MODULE, { operation = "grantBossDefeat", userId = player.UserId })
		return
	end
	boss.rewardedUserIds[player.UserId] = true

	-- No yields below: coins, XP, pity counters and the item change together,
	-- under the same once-per-boss guard above.
	local coins = computeCoins(player, boss.config)
	local totalCoins = PlayerDataService.addCoins(player, coins)
	local itemId = rollItem(player, boss.config)
	if itemId and not InventoryService.addItem(player, itemId) then
		Log.error("REWARD_ITEM_FAILED", MODULE, { operation = "addItem", userId = player.UserId, itemId = itemId })
		itemId = nil
	end

	if itemId then
		Log.info("REWARD_ITEM_UNLOCKED", MODULE, { userId = player.UserId, itemId = itemId })
	end
	local progress = ProgressionService.grantXp(player, computeXp(player, boss.config))
	RewardRemote:FireClient(player, {
		coins = coins,
		totalCoins = totalCoins or PlayerDataService.getCoins(player) or 0,
		itemId = itemId,
		xp = if progress then progress.xp else 0,
		level = if progress then progress.level else ProgressionService.getLevel(player),
		levelsGained = if progress then progress.levelsGained else 0,
	})

	-- The same once-per-boss, rewarded-players-only moment is the "defeated a
	-- boss" fact for every other system.
	local config = boss.config
	local elements = { [config.element] = true }
	for _, bossItemId in config.itemIds do
		local item = Items[bossItemId]
		if item then
			elements[item.element] = true
		end
	end
	GameEvents.fire("BossDefeated", player, {
		familyId = config.familyId,
		itemIds = table.clone(config.itemIds),
		element = config.element,
		elements = elements,
		category = config.category or "Standard",
		duration = if boss.encounterStartedAt then os.clock() - boss.encounterStartedAt else math.huge,
		died = (boss.deaths and boss.deaths[player.UserId]) == true,
		damageTaken = (boss.damageTaken and boss.damageTaken[player.UserId]) or 0,
	})
end

return RewardService
