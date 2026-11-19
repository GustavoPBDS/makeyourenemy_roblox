--!strict
-- Reward bonuses of eligible combat sources (Game Design V2 §25 B6; contract
-- docs/design-v2/PHASE3_CONTRACT.md section 4.2). Not combat attributes: those
-- are PlayerStatsService. Each origin registers under its own name (potions:
-- "Potion", later the Weekly Blessing: "Blessing"); bonuses of different
-- origins add up: multiplier = 1 + sum. Read only where the contract says:
--   Coins      RewardService, coins of a boss defeat
--   Xp         RewardService, XP of a boss defeat
--   DropChance RewardService, chance of an eligible random drop (never pity)
--   Mastery    MasteryService, natural MXP of effective actions
-- Never applied to quests, dailies, cycles, contracts, codes or admin grants.
local Players = game:GetService("Players")

local GainModifiers = {}

GainModifiers.Kinds = { Coins = true, Xp = true, DropChance = true, Mastery = true }

local sources: { [Player]: { [string]: { [string]: number } } } = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Sets the bonus of `sourceId` for one kind (0.25 = +25%); 0 or nil removes it.
-- Returns false for an unknown kind, a bad id or a negative / non-finite bonus.
function GainModifiers.setSource(player: Player, sourceId: string, kind: string, bonus: number?): boolean
	if typeof(player) ~= "Instance" or type(sourceId) ~= "string" or sourceId == "" or not GainModifiers.Kinds[kind] then
		return false
	end
	if bonus ~= nil and (not isFinite(bonus) or bonus < 0) then
		return false
	end
	local own = sources[player]
	if bonus == nil or bonus == 0 then
		if own and own[sourceId] then
			own[sourceId][kind] = nil
			if next(own[sourceId]) == nil then
				own[sourceId] = nil
			end
		end
		return true
	end
	own = own or {}
	sources[player] = own
	own[sourceId] = own[sourceId] or {}
	own[sourceId][kind] = bonus
	return true
end

-- Removes every bonus of `sourceId`.
function GainModifiers.clearSource(player: Player, sourceId: string)
	local own = sources[player]
	if own then
		own[sourceId] = nil
	end
end

-- 1 + the sum of the player's bonuses of `kind`.
function GainModifiers.multiplier(player: Player, kind: string): number
	local total = 1
	local own = sources[player]
	if own then
		for _, kinds in own do
			total += kinds[kind] or 0
		end
	end
	return total
end

Players.PlayerRemoving:Connect(function(player: Player)
	sources[player] = nil
end)

return GainModifiers
