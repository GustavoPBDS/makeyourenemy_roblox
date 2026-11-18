-- Read-only picture of the player's skills for the provisional Skills window
-- (contract docs/design-v2/PHASE1_CONTRACT.md section 10.1), served by the
-- GetSkillDetails remote. Every number is computed here from the real modules
-- (SkillService roles, ProgressionService rolls and counts, SubstatMath); the
-- client only formats. Never another player's data, never a change.
--
-- describe(player) -> {
--   skills = { { id, rarity, role = "active"|"passive"|"passiveClosed"|"none", slot?, eligible,
--                share, stats = { { stat, kind, q, full, applied } } } },   sorted by id
--   milestones = { { rarity, owned, reached, step, next, modifiers = { { stat, kind, value } } } },
--   slots = { level, activeOpen, activeLevels, passiveOpen, passiveLevels },
--   reroll = { costs, resource, crystalCost, crystals, coins, saved, pending?, unusable?, rev,
--              compare? = { abilityId, role, share, current = stats, candidate = stats } },
--   systemOn,
-- }
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local GameConfig = require(Config.GameConfig)
local PlayerStats = require(Config.PlayerStats)
local Substats = require(Config.Substats)
local Log = require(ReplicatedStorage.Shared.Log)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local RerollService = require(script.Parent.RerollService)
local SkillService = require(script.Parent.SkillService)
local SubstatMath = require(script.Parent.Progression.SubstatMath)

local MODULE = "SkillDetailsService"

local SkillDetailsService = {}

local lastRequest: { [Player]: number } = {}

-- Rarities in ascending multiplier order (stable for the window).
local function rarityOrder(): { string }
	local list = {}
	for rarity in Substats.Rarities do
		table.insert(list, rarity)
	end
	table.sort(list, function(a, b)
		local ma, mb = Substats.Rarities[a].multiplier, Substats.Rarities[b].multiplier
		return if ma == mb then a < b else ma < mb
	end)
	return list
end

local function copyModifiers(modifiers: { any }): { any }
	local list = {}
	for index, modifier in modifiers do
		list[index] = { stat = modifier.stat, kind = modifier.kind, value = modifier.value }
	end
	return list
end

-- Each substat of a roll at 100% and as applied with `share`.
local function describeStats(roll: any, rarity: string, share: number): { any }
	local full = SubstatMath.rollModifiers(roll, rarity, 1, Substats)
	local list = {}
	for index, modifier in full do
		local q = 0
		for _, entry in roll.stats do
			if entry.stat == modifier.stat then
				q = entry.q
				break
			end
		end
		list[index] = { stat = modifier.stat, kind = modifier.kind, q = q, full = modifier.value, applied = modifier.value * share }
	end
	return list
end

function SkillDetailsService.describe(player: Player): any
	local systemOn = ProgressionService.isSubstatSystemOn()
	local roles = SkillService.getRoles(player)
	local loadout, passives = SkillService.getLoadout(player), SkillService.getPassives(player)
	local activeSlot, passiveSlot = {}, {}
	for slot, abilityId in loadout do
		activeSlot[abilityId] = slot
	end
	for slot, abilityId in passives do
		passiveSlot[abilityId] = passiveSlot[abilityId] or slot
	end
	local rolled = {}
	for _, skill in ProgressionService.getRolledSkills(player) do
		rolled[skill.id] = skill
	end

	local skills = {}
	for abilityId, definition in Abilities do
		if ProgressionService.hasAbility(player, abilityId) then
			local role = roles[abilityId]
			if not role then
				role = if passiveSlot[abilityId] and rolled[abilityId] then "passiveClosed" else "none"
			end
			local share = if role == "active" then 1 elseif role == "passive" then Substats.PassiveShare else 0
			local skill = rolled[abilityId]
			table.insert(skills, {
				id = abilityId,
				rarity = definition.rarity or "",
				role = role,
				slot = if role == "active" then activeSlot[abilityId] elseif role ~= "none" then passiveSlot[abilityId] else nil,
				eligible = skill ~= nil,
				share = share,
				stats = if skill then describeStats(skill.roll, skill.rarity, share) else {},
			})
		end
	end
	table.sort(skills, function(a, b)
		return a.id < b.id
	end)

	local milestones = {}
	local counts = if systemOn then ProgressionService.getOwnedByRarity(player) else {}
	for _, rarity in rarityOrder() do
		local owned = counts[rarity] or 0
		local step = Substats.MilestoneStep
		table.insert(milestones, {
			rarity = rarity,
			owned = owned,
			reached = math.floor(owned / step),
			step = step,
			next = step - owned % step,
			modifiers = copyModifiers(SubstatMath.milestoneModifiers({ [rarity] = owned }, Substats, PlayerStats.Order)),
		})
	end

	local rerollView = RerollService.get(player)
	-- Current x candidate with the values of the skill's role now (both at the same share).
	local compare = nil
	local pending = rerollView.pending
	if pending and not pending.unusable then
		local definition = Abilities[pending.abilityId]
		local rarity = definition and definition.rarity
		if rarity and Substats.Rarities[rarity] then
			local current = nil
			for _, skill in skills do
				if skill.id == pending.abilityId then
					current = skill
				end
			end
			local share = if current then current.share else 0
			compare = {
				abilityId = pending.abilityId,
				role = if current then current.role else "none",
				share = share,
				current = describeStats({ stats = pending.current }, rarity, share),
				candidate = describeStats({ stats = pending.candidate }, rarity, share),
			}
		end
	end
	local reroll = {
		costs = table.clone(Substats.Reroll.Coins),
		resource = Substats.Reroll.Resource,
		crystalCost = Substats.Reroll.Crystals,
		crystals = PlayerDataService.getResource(player, Substats.Reroll.Resource),
		coins = PlayerDataService.getCoins(player) or 0,
		saved = PlayerDataService.isPersistent(player),
		pending = rerollView.pending,
		compare = compare,
		unusable = rerollView.reason == "PendingUnusable" or nil,
		rev = rerollView.rev or 0,
	}

	return {
		skills = skills,
		milestones = milestones,
		slots = {
			level = ProgressionService.getLevel(player),
			activeOpen = SkillService.getAvailableSlots(player),
			activeLevels = table.clone(GameConfig.Skills.SlotLevels),
			passiveOpen = SkillService.getAvailablePassiveSlots(player),
			passiveLevels = table.clone(GameConfig.Skills.PassiveSlotLevels),
		},
		reroll = reroll,
		systemOn = systemOn,
	}
end

-- Remote entry (Remotes.GetSkillDetails): rate limit, then the picture.
function SkillDetailsService.request(player: Player): any
	local now = os.clock()
	if now - (lastRequest[player] or -math.huge) < GameConfig.Skills.DetailsCooldown then
		Log.debug("SKILL_DETAILS_REFUSED", MODULE, { userId = player.UserId, reason = "TooFast" })
		return { ok = false, reason = "TooFast" }
	end
	lastRequest[player] = now
	if not PlayerDataService.isReady(player) then
		return { ok = false, reason = "NotReady" }
	end
	local details = SkillDetailsService.describe(player)
	details.ok = true
	return details
end

function SkillDetailsService.init()
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return SkillDetailsService
