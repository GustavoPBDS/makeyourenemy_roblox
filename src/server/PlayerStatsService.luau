-- Final attributes of each player, computed from named sources of modifiers and
-- applied to the character. Formulas: Progression/StatFormulas; values and
-- composition rules: Config/PlayerStats.
--
-- A source is one origin of modifiers ("Substats" from SkillService and
-- "CollectionMilestones" from ProgressionService today; mastery, blessing,
-- consumables and temporary buffs later). setSource REPLACES what that origin
-- contributes, so applying the same source again can never stack.
-- Stats are recomputed only when a source changes, never per frame. Nothing
-- here is saved: stats are always derived from what the player owns.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local PlayerStats = require(Config.PlayerStats)
local Log = require(ReplicatedStorage.Shared.Log)
local StatFormulas = require(script.Parent.Progression.StatFormulas)

local MODULE = "PlayerStatsService"
local ATTRIBUTE_PREFIX = "Stat" -- Player attributes StatMaxHealth, StatSpeed... (read by the client UI)
local DEFAULT_REGEN_SCRIPT = "Health" -- Roblox's own regeneration script inside every character

type Entry = {
	sources: { [string]: { StatFormulas.Modifier } },
	stats: StatFormulas.Stats,
	character: Model?, -- character the stats were last applied to
	maxHealth: number?, -- values last written to that character
	speed: number?,
}

local PlayerStatsService = {}
local entries: { [Player]: Entry } = {}
local listeners: { (player: Player, stats: StatFormulas.Stats) -> () } = {}

local function getEntry(player: Player): Entry
	local entry = entries[player]
	if not entry then
		entry = { sources = {}, stats = (StatFormulas.compute({})), character = nil, maxHealth = nil, speed = nil }
		entries[player] = entry
	end
	return entry
end

local function getLivingHumanoid(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

-- Writes MaxHealth and Speed to the character, and publishes the stats.
-- A new character starts at full health. A change of MaxHealth on a living
-- character keeps its health percentage: it never heals to full, and applying
-- the same value again changes nothing.
local function apply(player: Player, entry: Entry)
	local stats = entry.stats
	for _, stat in PlayerStats.Order do
		if player:GetAttribute(ATTRIBUTE_PREFIX .. stat) ~= stats[stat] then
			player:SetAttribute(ATTRIBUTE_PREFIX .. stat, stats[stat])
		end
	end
	local humanoid = getLivingHumanoid(player)
	if not humanoid then
		return
	end
	if entry.character ~= player.Character then
		entry.character = player.Character
		humanoid.MaxHealth = stats.MaxHealth
		humanoid.Health = stats.MaxHealth
		humanoid.WalkSpeed = stats.Speed
	else
		if entry.maxHealth ~= stats.MaxHealth then
			local fraction = humanoid.Health / humanoid.MaxHealth
			humanoid.MaxHealth = stats.MaxHealth
			humanoid.Health = fraction * stats.MaxHealth
		end
		if entry.speed ~= stats.Speed then
			humanoid.WalkSpeed = stats.Speed
		end
	end
	entry.maxHealth, entry.speed = stats.MaxHealth, stats.Speed
end

local function recompute(player: Player, entry: Entry)
	local stats, rejected = StatFormulas.compute(entry.sources)
	for _, problem in rejected do
		Log.warn("STATS_MODIFIER_REJECTED", MODULE, { userId = player.UserId, modifier = problem })
	end
	local changed = false
	for _, stat in PlayerStats.Order do
		changed = changed or stats[stat] ~= entry.stats[stat]
	end
	if not changed then
		return
	end
	entry.stats = stats
	apply(player, entry)
	for _, listener in listeners do
		task.spawn(listener, player, stats)
	end
end

---------------------------------------------------------------- public API
-- Final stats of the player (read-only table). Base stats for nil or unknown players.
function PlayerStatsService.get(player: Player?): StatFormulas.Stats
	local entry = player and entries[player]
	return if entry then entry.stats else (StatFormulas.compute({}))
end

-- Sets everything one origin contributes, replacing what it contributed before.
function PlayerStatsService.setSource(player: Player, sourceId: string, modifiers: { StatFormulas.Modifier })
	if not player:IsDescendantOf(Players) then
		return
	end
	local entry = getEntry(player)
	entry.sources[sourceId] = table.clone(modifiers)
	recompute(player, entry)
end

function PlayerStatsService.clearSource(player: Player, sourceId: string)
	local entry = entries[player]
	if entry and entry.sources[sourceId] then
		entry.sources[sourceId] = nil
		recompute(player, entry)
	end
end

-- callback(player, stats) whenever a player's final stats change.
function PlayerStatsService.onChanged(callback: (player: Player, stats: StatFormulas.Stats) -> ())
	table.insert(listeners, callback)
end

---------------------------------------------------------------- lifecycle
-- Roblox puts a regeneration script named "Health" in every character. Ours
-- replaces it, so that one is removed whenever it shows up.
local function removeDefaultRegen(character: Model)
	local function check(child: Instance)
		if child.Name == DEFAULT_REGEN_SCRIPT and child:IsA("Script") then
			task.defer(child.Destroy, child)
		end
	end
	for _, child in character:GetChildren() do
		check(child)
	end
	character.ChildAdded:Connect(check) -- goes away with the character
end

local function onCharacterAdded(player: Player, character: Model)
	removeDefaultRegen(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and player.Character == character and player:IsDescendantOf(Players) then
		apply(player, getEntry(player))
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

-- Health regeneration: HealthRegen * MaxHealth per second, in fractional steps,
-- never above MaxHealth and never for the dead.
local function regenerate(deltaTime: number)
	for _, player in Players:GetPlayers() do
		local regen = PlayerStatsService.get(player).HealthRegen
		local humanoid = regen > 0 and getLivingHumanoid(player)
		if humanoid and humanoid.Health < humanoid.MaxHealth then
			humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * regen * deltaTime)
		end
	end
end

function PlayerStatsService.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		entries[player] = nil
	end)
	task.spawn(function()
		while true do
			regenerate(task.wait(PlayerStats.RegenInterval))
		end
	end)
end

return PlayerStatsService
