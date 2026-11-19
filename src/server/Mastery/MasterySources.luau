--!strict
-- Which Mastery XP a combat fact is worth (Phase 2 contract 4.3, 4.4; decisions
-- A2 and A4). Pure: the per-player memory of uncredited dodges is passed in.
-- Facts are the server's own (GameEvents, contract section 3); a fact without
-- an element of Config/Mastery gives nothing, and so does a cast without effect
-- (it produces no fact).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Mastery = require(Config.Mastery)
local DerivedElements = require(Config.DerivedElements)

local MasterySources = {}

local OFFICIAL: { [string]: boolean } = {}
for _, element in Mastery.Elements do
	OFFICIAL[element] = true
end

local function positive(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value ~= math.huge
end

-- Official element credited by a fact: its `element`, or the official element
-- of its `derived` one, or those of the skill definition it carries.
function MasterySources.elementOf(fact: any): string?
	if type(fact) ~= "table" then
		return nil
	end
	local ability = type(fact.ability) == "table" and fact.ability or nil
	for _, candidate in { fact.element, fact.derived and DerivedElements[fact.derived], ability and ability.element, ability and ability.derivedElement and DerivedElements[ability.derivedElement] } do
		if type(candidate) == "string" and OFFICIAL[candidate] then
			return candidate
		end
	end
	return nil
end

function MasterySources.categoryMult(fact: any): number
	local mult = type(fact) == "table" and Mastery.CategoryMult[fact.category]
	return if positive(mult) then mult else 1
end

-- The DamageDealt rule that applies (the first that matches), or nil.
function MasterySources.damageRule(fact: any, element: string): any?
	for _, rule in Mastery.Sources.Damage do
		if (rule.element == nil or rule.element == element) and (rule.status == nil or rule.status == fact.statusId) and (rule.delivery == nil or rule.delivery == fact.delivery) then
			return rule
		end
	end
	return nil
end

-- Uncredited dodges of one player: { { at, encounterKey } }, oldest first.
export type DodgeMemory = { { at: number, encounterKey: any } }

local function prune(memory: DodgeMemory, now: number)
	while memory[1] and now - memory[1].at > Mastery.WindDodgeWindow do
		table.remove(memory, 1)
	end
end

-- MXP of one DamageDealt fact: (element, mxp) or nil. Damage only counts with an
-- effective amount and its `normalized` share. A killing blow adds the
-- element's FinalBlow bonus. An effective Wind hit also credits the oldest
-- uncredited dodge of the same encounter within the window (A2), once.
function MasterySources.fromDamage(fact: any, memory: DodgeMemory, now: number): (string?, number)
	local element = MasterySources.elementOf(fact)
	if not element or not positive(fact.amount) then
		return nil, 0
	end
	local mxp = 0
	local rule = MasterySources.damageRule(fact, element)
	if rule and positive(fact.normalized) then
		mxp += rule.xp * fact.normalized
	end
	if fact.killing == true then
		mxp += Mastery.Sources.FinalBlow[element] or 0
	end
	if element == "Wind" then
		prune(memory, now)
		for index, dodge in memory do
			if dodge.encounterKey == fact.encounterKey then
				table.remove(memory, index)
				mxp += Mastery.Sources.Dodge
				break
			end
		end
	end
	return element, mxp * MasterySources.categoryMult(fact)
end

-- A Dodged fact: credited to Wind at once when the dodge came from a Wind skill;
-- otherwise (the universal Dash) remembered for a Wind hit within the window.
-- Returns ("Wind", mxp) or (nil, 0).
function MasterySources.fromDodge(fact: any, memory: DodgeMemory, now: number): (string?, number)
	if type(fact) ~= "table" then
		return nil, 0
	end
	local element = fact.element
	if type(element) ~= "string" or not OFFICIAL[element] then
		element = fact.derived and DerivedElements[fact.derived] or nil
	end
	if element == "Wind" then
		return "Wind", Mastery.Sources.Dodge * MasterySources.categoryMult(fact)
	end
	prune(memory, now)
	table.insert(memory, { at = now, encounterKey = fact.encounterKey })
	return nil, 0
end

return MasterySources
