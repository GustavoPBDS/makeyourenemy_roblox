--!strict
-- Draws the day's missions (contract section 7.2). Deterministic: the same
-- player, day and catalog revision always give the same set, whatever server,
-- reconnection or loadout (the filters read the collection, never the loadout).
-- The `can` callbacks answer for the player; this module keeps no state.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Daily = require(ReplicatedStorage.Shared.Config.Daily)

export type Mission = { id: string, target: number }
export type Checks = {
	tagOn: (tag: string) -> boolean, -- content tag or combat capability is on
	owns: (abilityId: string) -> boolean, -- in the player's collection
	ownsElement: (element: string) -> boolean, -- owns a skill of this element
	meets: (requirements: any) -> boolean, -- Quests/Requirements
}

local DailyGenerator = {}

-- 32-bit FNV-1a over text: a stable seed (no engine Random, no os.time).
function DailyGenerator.seed(userId: number, dayId: number, revision: number): number
	local text = `{userId}:{dayId}:{revision}`
	local hash = 2166136261
	for index = 1, #text do
		hash = bit32.bxor(hash, string.byte(text, index))
		hash = (hash * 16777619) % 4294967296
	end
	return hash
end

local function generator(seed: number): () -> number
	local state = seed % 2147483646 + 1
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local SKILL_TYPES = { DealDamage = true, FinalBlow = true, UseSkill = true }

-- True if every requirement of the entry is available to this player now.
function DailyGenerator.doable(entry: any, checks: Checks): boolean
	for _, tag in entry.requires or {} do
		if not checks.tagOn(tag) then
			return false
		end
	end
	local objective = entry.objective
	for _, abilityId in objective.skills or {} do
		if abilityId ~= "Dash" and not checks.owns(abilityId) then
			return false
		end
	end
	if objective.element and SKILL_TYPES[objective.type] and not checks.ownsElement(objective.element) then
		return false
	end
	if entry.requirements ~= nil and not checks.meets(entry.requirements) then
		return false
	end
	return true
end

-- The day's missions, or nil when fewer than Daily.Required doable entries of
-- distinct groups exist (the day is skipped, never a miss).
function DailyGenerator.draw(pool: { [string]: any }, stage: string, seed: number, checks: Checks): { Mission }?
	local candidates = {}
	local groups = {}
	for id, entry in pool do
		if entry.targetByStage[stage] ~= nil and DailyGenerator.doable(entry, checks) then
			table.insert(candidates, id)
			groups[entry.group] = true
		end
	end
	local groupCount = 0
	for _ in groups do
		groupCount += 1
	end
	if groupCount < Daily.Required then
		return nil
	end
	table.sort(candidates) -- pairs order is not stable; the draw must be
	local count = math.min(Daily.Missions, groupCount)
	local rand = generator(seed)
	local best, bestGap = nil, math.huge
	for _ = 1, Daily.DrawAttempts do
		local left = table.clone(candidates)
		local picked, used, minutes = {}, {}, 0
		while #picked < count and #left > 0 do
			local total = 0
			for _, id in left do
				total += pool[id].weight or 1
			end
			local roll, chosen = rand() * total, #left
			for index, id in left do
				roll -= pool[id].weight or 1
				if roll < 0 then
					chosen = index
					break
				end
			end
			local id = table.remove(left, chosen) :: string
			local entry = pool[id]
			if not used[entry.group] then
				used[entry.group] = true
				minutes += entry.minutes
				table.insert(picked, { id = id, target = entry.targetByStage[stage] })
			end
		end
		local gap = math.max(Daily.MinMinutes - minutes, minutes - Daily.MaxMinutes, 0)
		if gap < bestGap then
			best, bestGap = picked, gap
		end
		if gap == 0 then
			break
		end
	end
	return best
end

return DailyGenerator
