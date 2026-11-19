-- Public arena: one shared boss encounter per server, entered through the Boss Gate.
-- Server-authoritative state machine:
--   IDLE -> RESERVED (a player is configuring) -> STARTING -> ACTIVE -> CLEANUP -> IDLE
-- Every encounter has an id and a kind. Only "Public" exists today; a future solo
-- tutorial encounter would be a second kind with its own arena and participant rule.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Log = require(ReplicatedStorage.Shared.Log)
local Boss = require(script.Parent.Boss)
local BossBuilder = require(script.Parent.BossBuilder)
local CombatService = require(script.Parent.CombatService)
local EncounterScaling = require(script.Parent.EncounterScaling)
local InventoryService = require(script.Parent.InventoryService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local RewardService = require(script.Parent.RewardService)
local CombatFacts = require(script.Parent.Combat.CombatFacts)
local EncounterLedger = require(script.Parent.Combat.EncounterLedger)

local ArenaEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ArenaEvent")

local MODULE = "ArenaService"
local Rules = GameConfig.Arena
local PROMPT_NAME = "BossGatePrompt"

local State = { Idle = "IDLE", Reserved = "RESERVED", Starting = "STARTING", Active = "ACTIVE", Cleanup = "CLEANUP" }
local EncounterKind = { Public = "Public" }

local state = State.Idle
local reservedBy: Player? = nil
local reserveToken = 0 -- invalidates pending reservation timeouts
local encounterCounter = 0
-- { id, kind, boss, emptySince,
--   share = { [userId] = fraction of the boss's life removed },
--   presence = { [userId] = { power, lastSeen, lastActive } } }
local encounter = nil
local participants: { Player } = {} -- living players inside the arena
local queue: { Player } = {} -- FIFO of players waiting to summon; one entry per player
local promptPart: BasePart? = nil
-- Players who died in the arena: [userId] = { encounterId, untilTime }. Keyed by
-- UserId so rejoining the server does not clear it; cleared when the encounter ends.
local returnLocks: { [number]: { encounterId: number, untilTime: number } } = {}
local pendingGateRespawn: { [Player]: boolean } = {} -- next spawn goes to the forest gate
-- Players the server itself put in the arena (gate or summon), by UserId. Standing
-- inside the arena is not enough to take part: the client controls its character's
-- position. Revoked when the server takes the player out, on death, on a new
-- character and on leaving the server; getting it back always goes through the gate.
local arenaAccess: { [number]: boolean } = {}
local lastAction: { [Player]: number } = {}
local lastCreate: { [Player]: number } = {}
local rng = Random.new()

local ArenaService = {}

---------------------------------------------------------------- world lookups
local function resolve(path: { string }): Instance?
	local node: Instance? = Workspace
	for _, name in path do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- Positions of the arena markers, or nil while the arena is not installed.
local function getMarkers()
	local arena = resolve(Rules.ArenaPath)
	local center = arena and arena:FindFirstChild("Center")
	local playerSpawn = arena and arena:FindFirstChild("PlayerSpawn")
	local bossSpawn = arena and arena:FindFirstChild("BossSpawn")
	if center and playerSpawn and bossSpawn and center:IsA("BasePart") and playerSpawn:IsA("BasePart") and bossSpawn:IsA("BasePart") then
		return { center = center.Position, playerSpawn = playerSpawn.Position, bossSpawn = bossSpawn.Position }
	end
	return nil
end

-- Where the gate prompt goes: an InteractionPoint attachment if the gate has one,
-- else the middle of the gate model.
local function findGateCFrame(): CFrame?
	local gate = resolve(Rules.GatePath)
	if not gate then
		return nil
	end
	local point = gate:FindFirstChild("InteractionPoint", true)
	if point and point:IsA("Attachment") then
		return point.WorldCFrame
	end
	local model = if gate:IsA("Model") then gate else gate:FindFirstChildWhichIsA("Model", true)
	if model then
		return (model:GetBoundingBox())
	end
	local part = if gate:IsA("BasePart") then gate else gate:FindFirstChildWhichIsA("BasePart", true)
	return part and part.CFrame
end

local function getHubPosition(): Vector3
	local spawn = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		return spawn.Position + Vector3.new(0, spawn.Size.Y / 2, 0)
	end
	return Rules.HubFallback
end

local function isPositionInArena(position: Vector3, markers): boolean
	local offset = position - markers.center
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= Rules.Radius and math.abs(offset.Y) <= Rules.HeightTolerance
end

-- Alive and standing inside the arena, however the player got there.
local function isPhysicallyInArena(player: Player, markers): boolean
	local root = CombatService.getAliveRoot(player)
	return root ~= nil and markers ~= nil and isPositionInArena(root.Position, markers)
end

-- True while the death lockout of the current encounter applies to this user.
local function isLockedOut(userId: number): boolean
	local lock = returnLocks[userId]
	return lock ~= nil and encounter ~= nil and lock.encounterId == encounter.id and lock.untilTime > os.clock()
end

-- In the arena with the server's permission: admitted by the server, still
-- physically there, and not serving a death lockout of the current encounter.
local function isInArena(player: Player, markers): boolean
	return arenaAccess[player.UserId] == true and not isLockedOut(player.UserId) and isPhysicallyInArena(player, markers)
end

-- Ground near the forest gate, for players who died in the arena.
local function getGateRespawnPosition(): Vector3
	if not promptPart then
		return getHubPosition()
	end
	local spot = promptPart.Position + Rules.GateRespawnOffset
	local ignored = { promptPart.Parent :: Instance } -- Workspace.Runtime (bosses, prompt)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	local hit = Workspace:Raycast(spot + Vector3.new(0, 10, 0), Vector3.new(0, -100, 0), params)
	return if hit then hit.Position else spot
end

---------------------------------------------------------------- helpers
local function notify(player: Player, kind: string, code: string?, value: number?)
	ArenaEvent:FireClient(player, kind, code, value)
end

local function setState(newState: string)
	Log.debug("ARENA_STATE", MODULE, { from = state, to = newState, encounter = encounter and encounter.id })
	state = newState
end

-- Per-player rate limit shared by gate and return requests.
local function allowAction(player: Player): boolean
	local now = os.clock()
	if now - (lastAction[player] or 0) < Rules.ActionCooldown then
		return false
	end
	lastAction[player] = now
	return true
end

-- Yields briefly (streaming). Returns false if the character is gone.
local function teleport(player: Player, position: Vector3, lookAt: Vector3?): boolean
	local character = player.Character
	if not character or not CombatService.getAliveRoot(player) then
		return false
	end
	pcall(function() -- only matters with StreamingEnabled; may fail harmlessly
		player:RequestStreamAroundAsync(position)
	end)
	local root = CombatService.getAliveRoot(player)
	if player.Character ~= character or not root then
		return false
	end
	local target = position + Vector3.new(0, Rules.TeleportLift, 0)
	local facing = lookAt and Vector3.new(lookAt.X, target.Y, lookAt.Z)
	character:PivotTo(if facing and (facing - target).Magnitude > 1 then CFrame.lookAt(target, facing) else CFrame.new(target))
	root.AssemblyLinearVelocity = Vector3.zero
	return true
end

-- Recomputes the boss scale from who is fighting. Players who just left still
-- count for LeaveGrace, and players who stopped dealing damage count less.
local function applyScaling(current)
	local scaling = Rules.Scaling
	local now = os.clock()
	local joined = {}
	for _, player in participants do
		local entry = current.presence[player.UserId]
		if not entry then
			entry = { lastActive = now }
			current.presence[player.UserId] = entry
			table.insert(joined, player)
		end
		entry.power = EncounterScaling.getPlayerPower(player)
		entry.lastSeen = now
	end
	local total = 0
	for userId, entry in current.presence do
		if now - entry.lastSeen > scaling.LeaveGrace then
			current.presence[userId] = nil
		else
			total += entry.power * (if now - entry.lastActive > scaling.IdleAfter then scaling.IdleWeight else 1)
		end
	end
	current.boss:SetScale(EncounterScaling.compute(total))
	-- Ledger snapshot of who joined (only the first one per player is kept).
	local info = current.boss.encounter
	for _, player in joined do
		EncounterLedger.join(info.key, player.UserId, {
			power = current.presence[player.UserId].power,
			level = ProgressionService.getLevel(player),
			totalPower = total,
			category = info.category,
		})
	end
end

local function refreshParticipants()
	local markers = getMarkers()
	local list = {}
	for _, player in Players:GetPlayers() do
		local inside = isInArena(player, markers)
		if player:GetAttribute("InArena") ~= inside then
			player:SetAttribute("InArena", inside) -- the client HUD reads this
		end
		if inside then
			table.insert(list, player)
		end
	end
	participants = list
	-- Scaling is applied in the same step that makes a newcomer a participant,
	-- so nobody can hit the boss before it has been scaled for them.
	if state == State.Active and encounter and encounter.boss then
		applyScaling(encounter)
	end
end

local function teleportToArena(player: Player, markers): boolean
	local angle = rng:NextNumber(0, math.pi * 2)
	local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(0, Rules.ArrivalSpread)
	local ok = teleport(player, markers.playerSpawn + offset, markers.bossSpawn)
	if ok and player:IsDescendantOf(Players) then
		arenaAccess[player.UserId] = true -- the only place access is granted
	end
	refreshParticipants()
	return ok
end

---------------------------------------------------------------- queue and reservation
-- Nothing in this section yields, so every check-and-change is atomic.
local advanceQueue: () -> ()

-- The client HUD reads QueuePosition (0 = not waiting).
local function publishQueue()
	for _, player in Players:GetPlayers() do
		local position = table.find(queue, player) or 0
		if player:GetAttribute("QueuePosition") ~= position then
			player:SetAttribute("QueuePosition", position)
		end
	end
end

-- Always joins at the end; one request per player. Returns false if already waiting.
local function enqueue(player: Player): boolean
	if reservedBy == player or table.find(queue, player) then
		return false
	end
	table.insert(queue, player)
	publishQueue()
	return true
end

local function dequeue(player: Player): boolean
	local index = table.find(queue, player)
	if not index then
		return false
	end
	table.remove(queue, index)
	publishQueue()
	return true
end

local function releaseReservation(reason: string)
	if state ~= State.Reserved then
		return
	end
	local player = reservedBy
	reservedBy = nil
	reserveToken += 1
	setState(State.Idle)
	if player and reason ~= "Cancelled" and player:IsDescendantOf(Players) then
		notify(player, "ReservationEnded", reason)
	end
	advanceQueue() -- the turn passes to whoever is next
end

-- Exclusive window to configure and confirm the next boss.
local function reserve(player: Player, fromQueue: boolean?)
	reservedBy = player
	reserveToken += 1
	local token = reserveToken
	setState(State.Reserved)
	task.delay(Rules.ReserveTimeout, function()
		if state == State.Reserved and reserveToken == token then
			releaseReservation("Expired")
		end
	end)
	notify(player, "OpenCreator", if fromQueue then "YourTurn" else nil)
end

-- Gives the free arena to the first player still waiting.
advanceQueue = function()
	while state == State.Idle and #queue > 0 do
		local nextPlayer = table.remove(queue, 1)
		publishQueue()
		if nextPlayer:IsDescendantOf(Players) then
			reserve(nextPlayer, true)
		end
	end
end

-- HUD button (arena only): ask for a turn, or give it up.
function ArenaService.toggleQueue(player: Player)
	if not allowAction(player) then
		return
	end
	if dequeue(player) then
		notify(player, "Notice", "LeftQueue")
	elseif reservedBy == player then
		notify(player, "OpenCreator")
	elseif not isInArena(player, getMarkers()) then
		return
	elseif state == State.Idle and #queue == 0 then
		reserve(player) -- nobody waiting: summon right away
	elseif enqueue(player) then
		notify(player, "Notice", "Queued")
	end
end

function ArenaService.cancelReservation(player: Player)
	if state == State.Reserved and reservedBy == player then
		releaseReservation("Cancelled")
	end
end

---------------------------------------------------------------- encounter
-- After the encounter ends: closes its ledger and announces EncounterEnded once
-- to every participant still on the server, with their summary. Deferred so the
-- killing hit's own fact (announced right after the boss dies) is in the ledger.
local function closeLedger(target, result: string, endedAt: number)
	local boss = target.boss
	local key = boss and boss.encounter and boss.encounter.key
	if not key then
		return
	end
	local ids = EncounterLedger.participants(key)
	local entries = EncounterLedger.close(key)
	local duration = endedAt - (boss.encounterStartedAt or endedAt)
	for _, userId in ids do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			CombatFacts.encounterEnded(player, boss, result, duration, entries[userId])
		end
	end
end

-- Ends the current encounter exactly once. `defeated` = killed by validated damage.
-- `reason` (optional) explains an ending without victory, e.g. "Wipe".
local function finishEncounter(target, defeated: boolean, reason: string?)
	if encounter ~= target or state == State.Cleanup then
		return
	end
	setState(State.Cleanup)
	table.clear(returnLocks) -- locks only apply to the fight they came from
	if reason == "Wipe" then
		for _, player in Players:GetPlayers() do
			if target.share[player.UserId] or target.presence[player.UserId] then
				notify(player, "Notice", "GroupDefeated")
			end
		end
	end
	local boss = target.boss
	local rewarded = 0
	if defeated and boss then
		-- Shares are tracked per UserId, so leaving and returning never counts twice,
		-- and RewardService allows one grant per player per boss. Each player rolls
		-- their own drops with the usual chances.
		for _, player in Players:GetPlayers() do
			local share = target.share[player.UserId]
			if share and share >= Rules.RewardMinShare then
				RewardService.grantBossDefeat(player, boss)
				rewarded += 1
			end
		end
	elseif boss then
		boss:Destroy()
	end
	Log.info("ARENA_ENCOUNTER_ENDED", MODULE, {
		encounter = target.id,
		kind = target.kind,
		defeated = defeated,
		reason = reason or (if defeated then "Victory" else "Cancelled"),
		rewarded = rewarded,
	})
	local result = if defeated then "Victory" elseif reason == "Wipe" then "Wipe" else "Ended"
	task.defer(closeLedger, target, result, os.clock())

	task.delay(Rules.CleanupDelay, function()
		if encounter == target then
			encounter = nil
			setState(State.Idle)
			advanceQueue()
		end
	end)
end

local function fail(player: Player, reason: string)
	Log.debug("BOSS_CONFIG_REJECTED", MODULE, { userId = player.UserId, reason = reason })
	return { ok = false, reason = reason }
end

-- CreateBoss remote. Arguments are untrusted. Only the player holding the
-- reservation can summon, so two players can never summon at the same time.
function ArenaService.summon(player: Player, familyId: any, itemIds: any)
	if state ~= State.Reserved or reservedBy ~= player then
		return fail(player, "NotReserved")
	end
	local now = os.clock()
	if now - (lastCreate[player] or 0) < GameConfig.CreateBossCooldown then
		return fail(player, "TooFast")
	end
	lastCreate[player] = now

	local config, reason = BossBuilder.buildConfig(familyId, itemIds)
	if not config then
		return fail(player, reason or "Unknown")
	end
	for _, itemId in config.itemIds do
		if not InventoryService.owns(player, itemId) then
			return fail(player, "ItemNotOwned")
		end
	end
	local markers = getMarkers()
	if not markers then
		return fail(player, "ArenaMissing")
	end
	if not CombatService.getAliveRoot(player) then
		return fail(player, "NoCharacter")
	end

	-- Commit. Nothing above yields, so the checks and this transition are atomic.
	reservedBy = nil
	reserveToken += 1
	encounterCounter += 1
	local current = { id = encounterCounter, kind = EncounterKind.Public, boss = nil, share = {}, presence = {}, emptySince = nil }
	encounter = current
	setState(State.Starting)

	teleportToArena(player, markers) -- yields
	local bossCFrame = CFrame.lookAt(markers.bossSpawn, Vector3.new(markers.playerSpawn.X, markers.bossSpawn.Y, markers.playerSpawn.Z))
	local boss, spawnReason = Boss.new(player, config, bossCFrame, { -- yields
		startDelay = Rules.StartDelay,
		getTargets = function()
			return participants
		end,
	})
	if not boss then
		encounter = nil
		setState(State.Idle)
		advanceQueue()
		arenaAccess[player.UserId] = nil
		if player:IsDescendantOf(Players) then
			teleport(player, getHubPosition())
		end
		refreshParticipants()
		return fail(player, spawnReason or "SpawnFailed")
	end

	current.boss = boss
	boss.encounterStartedAt = os.clock() -- facts of this fight, read when it is won (RewardService)
	boss.deaths = {}
	-- Identity of this fight for combat facts and the ledger (server/Combat).
	boss.encounter = { id = current.id, key = CombatFacts.encounterKey(current.id), kind = current.kind, category = config.category or "Standard" }
	EncounterLedger.open(boss.encounter.key)
	boss.model:SetAttribute("EncounterId", current.id)
	boss.onDamaged = function(attacker: Player?, amount: number)
		-- `amount` is the health actually removed (no overkill). It is measured against
		-- the max health at this moment, so earlier shares survive later rescaling.
		if attacker and amount > 0 then
			local userId = attacker.UserId
			current.share[userId] = (current.share[userId] or 0) + amount / boss.humanoid.MaxHealth
			local entry = current.presence[userId]
			if entry then
				entry.lastActive = os.clock()
			end
		end
	end
	boss.onDefeated = function()
		finishEncounter(current, true)
	end
	boss.onDestroyed = function() -- removed without being defeated (fell, cancelled...)
		finishEncounter(current, false)
	end
	setState(State.Active)
	refreshParticipants()

	Log.info("ARENA_ENCOUNTER_STARTED", MODULE, {
		encounter = current.id,
		userId = player.UserId,
		family = config.familyId,
		items = table.concat(config.itemIds, ","),
	})
	return { ok = true, boss = config }
end

-- The boss this player may attack right now (nil outside the arena).
function ArenaService.getBossFor(player: Player)
	if state == State.Active and encounter and encounter.boss and table.find(participants, player) then
		return encounter.boss
	end
	return nil
end

---------------------------------------------------------------- player actions
local function onGateTriggered(player: Player)
	if not allowAction(player) then
		return
	end
	local root = CombatService.getAliveRoot(player)
	if not root or not promptPart or (root.Position - promptPart.Position).Magnitude > Rules.GateRange then
		return
	end
	-- No profile yet: the player may not reserve, queue or join. Rewards and item
	-- ownership need the data, so nobody takes part in an encounter without it.
	if not PlayerDataService.isReady(player) then
		notify(player, "Notice", "DataLoading")
		return
	end
	local markers = getMarkers()
	if not markers then
		Log.warn("ARENA_MISSING", MODULE, { expected = "Workspace." .. table.concat(Rules.ArenaPath, ".") .. " with Center, PlayerSpawn, BossSpawn" })
		notify(player, "Notice", "ArenaMissing")
		return
	end

	if state == State.Active then
		-- Died in this fight: must wait before coming back. Checked here because the
		-- gate is the only way into the arena (there is no client-driven teleport).
		local lock = returnLocks[player.UserId]
		local remaining = if lock and encounter and lock.encounterId == encounter.id then lock.untilTime - os.clock() else 0
		if remaining > 0 then
			notify(player, "Notice", "ReturnWait", math.ceil(remaining))
		elseif teleportToArena(player, markers) then
			notify(player, "Notice", "JoinedBattle")
		end
	elseif state == State.Reserved and reservedBy == player then
		notify(player, "OpenCreator")
	elseif state == State.Idle and #queue == 0 then
		reserve(player) -- free arena, nobody waiting: summon right away
	else
		-- Someone else has the turn (or the arena is changing state): wait in line.
		local joined = enqueue(player)
		notify(player, "Notice", if joined then "Queued" else "AlreadyQueued")
		advanceQueue() -- no-op unless the arena is free
	end
end

function ArenaService.returnToHub(player: Player)
	if not allowAction(player) or not isPhysicallyInArena(player, getMarkers()) then
		return
	end
	arenaAccess[player.UserId] = nil
	teleport(player, getHubPosition())
	refreshParticipants()
end

---------------------------------------------------------------- administration
-- ADMINISTRATION ONLY: called by AdminService after it authorized the owner.
-- They use the same clean-up paths as the game itself.

-- A picture of the arena. Players are given as UserIds.
function ArenaService.getStatus()
	local function ids(list: { Player }): { number }
		local result = {}
		for _, player in list do
			table.insert(result, player.UserId)
		end
		return result
	end
	local boss = encounter and encounter.boss
	return {
		state = state,
		encounterId = encounter and encounter.id,
		reservedBy = reservedBy and reservedBy.UserId,
		participants = ids(participants),
		queue = ids(queue),
		boss = if boss and boss:IsAlive()
			then { element = boss.config.element, familyId = boss.config.familyId, itemIds = table.clone(boss.config.itemIds), health = boss.humanoid.Health, maxHealth = boss.humanoid.MaxHealth }
			else nil,
	}
end

-- Ends what is going on in the arena without a victory: a running encounter is
-- finished as not defeated (no reward, boss destroyed, queue advances as usual);
-- a reservation is released. (true) or (false, reason): "Busy" while a boss is
-- being created, "NothingToEnd" when the arena is free or already cleaning up.
function ArenaService.forceEnd(): (boolean, string?)
	if state == State.Reserved then
		releaseReservation("AdminEnded")
		return true, nil
	elseif state == State.Active and encounter then
		finishEncounter(encounter, false, "Admin")
		return true, nil
	elseif state == State.Starting then
		return false, "Busy"
	end
	return false, "NothingToEnd"
end

-- Empties the summon queue. Returns how many players were waiting.
function ArenaService.clearQueue(): number
	local waiting = table.clone(queue)
	table.clear(queue)
	publishQueue()
	for _, player in waiting do
		if player:IsDescendantOf(Players) then
			notify(player, "Notice", "LeftQueue")
		end
	end
	return #waiting
end

-- Moves a player's character: "Hub", "Gate" (the ground near the Boss Gate) or a
-- position. Never grants arena access, and takes it away: after an administrative
-- teleport the only way into a fight is still the gate. Yields briefly.
function ArenaService.moveOut(player: Player, destination: any): boolean
	local position = if destination == "Hub"
		then getHubPosition()
		elseif destination == "Gate" then getGateRespawnPosition()
		elseif typeof(destination) == "Vector3" then destination
		else nil
	if not position then
		return false
	end
	arenaAccess[player.UserId] = nil
	local moved = teleport(player, position)
	refreshParticipants()
	return moved
end

---------------------------------------------------------------- death in the arena
-- A participant who dies respawns at the forest gate and is locked out of this
-- fight for DeathReturnCooldown. Their damage share is kept. Deaths elsewhere are
-- ignored here and use the normal respawn.
local function onCharacterDied(player: Player, character: Model)
	local current = encounter
	local markers = getMarkers()
	local root = character:FindFirstChild("HumanoidRootPart")
	if state ~= State.Active or not current or not markers or not root or not root:IsA("BasePart") then
		return
	end
	if not arenaAccess[player.UserId] or not isPositionInArena(root.Position, markers) then
		return -- not a participant: normal respawn, nothing to lock
	end
	arenaAccess[player.UserId] = nil
	if current.boss then
		current.boss.deaths[player.UserId] = true
		EncounterLedger.noteDeath(current.boss.encounter.key, player.UserId)
	end
	returnLocks[player.UserId] = { encounterId = current.id, untilTime = os.clock() + Rules.DeathReturnCooldown }
	pendingGateRespawn[player] = true

	-- Group defeat: a short while after a death, if nobody is left alive in the arena,
	-- the fight is lost. (An arena emptied by people walking out uses EmptyTimeout.)
	task.delay(Rules.WipeCheckDelay, function()
		if encounter == current and state == State.Active then
			refreshParticipants()
			if #participants == 0 then
				finishEncounter(current, false, "Wipe")
			end
		end
	end)
end

local function onCharacterAdded(player: Player, character: Model)
	arenaAccess[player.UserId] = nil -- a new character is never in the arena by the server's hand
	if pendingGateRespawn[player] then
		pendingGateRespawn[player] = nil
		task.spawn(function()
			character:WaitForChild("HumanoidRootPart", 10)
			task.wait(0.2) -- after the engine has placed the character at its spawn
			if player.Character == character then
				teleport(player, getGateRespawnPosition())
			end
		end)
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			onCharacterDied(player, character)
		end)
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

---------------------------------------------------------------- lifecycle
local function update()
	refreshParticipants()
	local current = encounter
	if state ~= State.Active or not current or not current.boss then
		return
	end
	-- Boss bar: the same shares that decide drops, replicated as one attribute on the
	-- boss model ("userId:share;..."), at most once per tick and only when changed.
	local parts = {}
	for userId, share in current.share do
		table.insert(parts, string.format("%d:%.4f", userId, share))
	end
	table.sort(parts)
	local shares = table.concat(parts, ";")
	if current.boss.model:GetAttribute("Shares") ~= shares then
		current.boss.model:SetAttribute("Shares", shares)
	end
	if #participants == 0 then
		current.emptySince = current.emptySince or os.clock()
		if os.clock() - current.emptySince >= Rules.EmptyTimeout then
			finishEncounter(current, false)
		end
		return
	end
	current.emptySince = nil
end

function ArenaService.start()
	local gateCFrame = findGateCFrame()
	if gateCFrame then
		local part = Instance.new("Part")
		part.Name = PROMPT_NAME
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = 1
		part.Size = Vector3.one
		part.CFrame = gateCFrame
		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = "Boss Gate"
		prompt.ActionText = "Enter"
		prompt.KeyboardKeyCode = GameConfig.Controls.InteractKey
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = Rules.PromptDistance
		prompt.Parent = part
		prompt.Triggered:Connect(onGateTriggered)
		part.Parent = Boss.getFolder().Parent -- Workspace.Runtime
		promptPart = part
	else
		Log.warn("ARENA_GATE_MISSING", MODULE, { expected = "Workspace." .. table.concat(Rules.GatePath, ".") })
	end

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		pendingGateRespawn[player] = nil
		arenaAccess[player.UserId] = nil
		lastAction[player] = nil
		lastCreate[player] = nil
		dequeue(player)
		if reservedBy == player then
			releaseReservation("Cancelled")
		end
	end)

	task.spawn(function()
		while true do
			update()
			task.wait(Rules.TickInterval)
		end
	end)
end

return ArenaService
