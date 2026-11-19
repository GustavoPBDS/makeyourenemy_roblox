-- Combat facts with authorship (Phase 2 contract, section 3). The systems that
-- apply an effect (CombatService, StatusEffects, BossAbilityService, ArenaService)
-- call the functions below at the point where the effect already happened and
-- was measured; this module adds the common context, records the fact once in
-- the EncounterLedger and announces it through GameEvents. Nothing here comes
-- from a client.
--
-- Common context of every fact (contract 3.2):
--   factId        increasing integer of this server (logs, de-duplication)
--   encounterKey  "<run>:<encounter id>", run = JobId, or a GUID made once when
--                 the JobId is empty (Studio): unique outside this server
--   category      the boss's category ("Standard", ...)
--   kind, encounterKind  type of the encounter ("Public"). StatusApplied uses
--                 `kind` for the status kind ("DoT"); `encounterKind` always holds
--                 the encounter's
--   abilityId     nil for the basic attack, "Dash" for the dash; `ability` = definition
--   element, derived  of that skill (`derived` = ability.derivedElement, nil today)
--   target        "Boss" or the Player hit; `beneficiary` for heals/shields/buffs
--   soloHealth    health the boss would have against the author alone (EncounterScaling)
--   at            os.clock() of the server
-- The Player passed to GameEvents.fire is always the author (for PlayerDamaged:
-- the player who took the damage).
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local Abilities = require(Config.Abilities)
local GameConfig = require(Config.GameConfig)
local GameEvents = require(script.Parent.Parent.GameEvents)
local EncounterScaling = require(script.Parent.Parent.EncounterScaling)
local StatFormulas = require(script.Parent.Parent.Progression.StatFormulas)
local EncounterLedger = require(script.Parent.EncounterLedger)

local CombatFacts = {}

-- Facts that exist today. A Mastery source or proof that needs a missing one is
-- "unavailable" (contract 3.6 / 6.4), never completed by itself.
CombatFacts.Capabilities = table.freeze({
	Damage = true, -- DamageDealt: hits, areas, killing blow
	Burn = true, -- StatusApplied + DamageDealt per tick (delivery "Status")
	Dodge = true, -- Dodged: Dash or a movement skill out of a boss area
	PlayerDamaged = true,
	EncounterEnded = true,
	Heal = false, -- HealDone: no healing mechanic
	Absorb = false, -- DamageAbsorbed: no shield
	Buff = false, -- no buff exists: `attributed` stays empty
	Debuff = false,
	Interrupt = false, -- Interrupted: no interrupt
})

-- Behaviour kinds that move the player (a dodge may come from them).
local MOVEMENT_KINDS = { Dash = true }

local lastFactId = 0
local run: string? = nil
-- Last movement of each player, as registered by the server when it accepted it.
local movements: { [Player]: { at: number, abilityId: string, ability: any } } = {}
-- Extension point for temporary modifiers with an author (future buffs/debuffs):
-- name -> function(attacker, boss) -> { { userId, kind = "buff"|"debuff", mult } }.
local modifierSources: { [string]: (Player, any) -> { any }? } = {}

function CombatFacts.run(): string
	if not run then
		run = if type(game.JobId) == "string" and game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)
	end
	return run :: string
end

function CombatFacts.encounterKey(encounterId: number): string
	return `{CombatFacts.run()}:{encounterId}`
end

-- Id of a skill definition ("Dash" for the fixed dash), or nil (basic attack).
function CombatFacts.abilityIdOf(ability: any): string?
	if ability == nil then
		return nil
	elseif ability == GameConfig.Combat.Dash then
		return "Dash"
	end
	for id, def in Abilities do
		if def == ability then
			return id
		end
	end
	return nil
end

function CombatFacts.isMovement(ability: any): boolean
	return type(ability) == "table" and MOVEMENT_KINDS[ability.kind] == true
end

local function soloHealthOf(boss, player: Player?): number?
	local config = boss and boss.config
	if not config or type(config.maxHealth) ~= "number" then
		return nil
	end
	return EncounterScaling.soloHealth(config.maxHealth, player)
end

local function context(player: Player?, boss, ability: any): { [string]: any }
	lastFactId += 1
	local encounter = boss and boss.encounter
	return {
		factId = lastFactId,
		encounterKey = encounter and encounter.key,
		category = boss and boss.config and (boss.config.category or "Standard"),
		kind = encounter and encounter.kind,
		encounterKind = encounter and encounter.kind,
		abilityId = CombatFacts.abilityIdOf(ability),
		ability = ability,
		element = type(ability) == "table" and ability.element or nil,
		derived = type(ability) == "table" and ability.derivedElement or nil,
		target = "Boss",
		soloHealth = soloHealthOf(boss, player),
		at = os.clock(),
	}
end

-- Records the fact in the ledger, then announces it. One call per effect.
local function emit(name: string, player: Player, fact: { [string]: any })
	EncounterLedger.recordFact(name, player.UserId, fact)
	GameEvents.fire(name, player, fact)
	return fact
end

---------------------------------------------------------------- modifiers
function CombatFacts.addModifierSource(name: string, source: (Player, any) -> { any }?)
	modifierSources[name] = source
end

function CombatFacts.removeModifierSource(name: string)
	modifierSources[name] = nil
end

-- Temporary modifiers with an author active on this hit (empty in production).
function CombatFacts.modifiersFor(attacker: Player, boss): { any }
	local list = {}
	for _, source in modifierSources do
		for _, modifier in source(attacker, boss) or {} do
			table.insert(list, modifier)
		end
	end
	return list
end

---------------------------------------------------------------- facts
-- Health actually removed from the boss (no overkill). info = { delivery =
-- "Hit"|"Area"|"Status", statusId, critical, killing, modifiers }.
function CombatFacts.damageDealt(player: Player, boss, ability: any, removed: number, info: { [string]: any })
	local fact = context(player, boss, ability)
	fact.amount = removed
	fact.delivery = info.delivery or "Hit"
	fact.statusId = info.statusId
	fact.critical = info.critical == true
	fact.killing = info.killing == true
	fact.normalized = if fact.soloHealth then removed / fact.soloHealth else 0
	local attributed = StatFormulas.attributeDamage(removed, info.modifiers, player.UserId)
	for _, part in attributed do
		local author = Players:GetPlayerByUserId(part.userId)
		local health = soloHealthOf(boss, author)
		part.normalized = if health then part.amount / health else 0
	end
	fact.attributed = attributed
	return emit("DamageDealt", player, fact)
end

-- Damage a player took from a boss, after DamageReduction (health removed).
function CombatFacts.playerDamaged(player: Player, boss, amount: number, bossAbilityId: string?, prevented: number, maxHealth: number)
	local fact = context(player, boss, nil)
	fact.target = player
	fact.amount = amount
	fact.bossAbilityId = bossAbilityId
	fact.prevented = prevented
	fact.normalized = amount / math.max(maxHealth, 1)
	return emit("PlayerDamaged", player, fact)
end

-- A status put on a living boss that is not immune (Burn today: kind "DoT").
function CombatFacts.statusApplied(player: Player, boss, ability: any, spec)
	local fact = context(player, boss, ability)
	fact.statusId = spec.id
	fact.kind = "DoT"
	fact.duration = spec.duration
	return emit("StatusApplied", player, fact)
end

-- The server accepted a movement action (the Dash or a movement skill).
function CombatFacts.noteMovement(player: Player, abilityId: string, ability: any)
	movements[player] = { at = os.clock(), abilityId = abilityId, ability = ability }
end

-- The movement used at or after `since`, or nil.
function CombatFacts.movementSince(player: Player, since: number)
	local movement = movements[player]
	return if movement and movement.at >= since then movement else nil
end

-- A boss area the player was inside when it was telegraphed, left with a
-- movement during the windup and that resolved without hitting them.
function CombatFacts.dodged(player: Player, boss, bossAbilityId: string, windup: number, movement)
	local via = movement.ability
	local fact = context(player, boss, nil)
	fact.bossAbilityId = bossAbilityId
	fact.windup = windup
	fact.viaAbilityId = movement.abilityId
	fact.element = type(via) == "table" and via.element or nil
	fact.derived = type(via) == "table" and via.derivedElement or nil
	return emit("Dodged", player, fact)
end

-- Once per participant when the encounter ends. `summary` = their ledger entry.
function CombatFacts.encounterEnded(player: Player, boss, result: string, duration: number, summary: any)
	local fact = context(player, boss, nil)
	fact.target = nil
	fact.result = result
	fact.duration = duration
	fact.summary = summary
	GameEvents.fire("EncounterEnded", player, fact) -- the ledger is already closed
	return fact
end

Players.PlayerRemoving:Connect(function(player)
	movements[player] = nil
end)

return CombatFacts
