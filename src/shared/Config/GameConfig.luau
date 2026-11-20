--!strict
return {
	DevMode = true, -- enables DEBUG logs

	StarterItems = { "EmberCore", "TideOrb", "GaleFeather", "StoneFist", "GlowShard" },
	DefaultFamily = "HumanoidTitan",

	Boss = {
		MinItems = 1,
		MaxItems = 3,
		BaseHealth = 200,
		BaseDamage = 10,
		BaseSpeed = 14,
		SpawnDistance = 20, -- studs in front of the player
		DespawnDelay = 3, -- seconds after death
	},

	Combat = {
		BasicDamage = 10,
		BasicCooldown = 0.5, -- seconds
		-- Seconds a request may arrive before its scheduled time (network jitter). It never
		-- accumulates: the schedule counts from the scheduled time (server/Combat/CooldownGate).
		CooldownTolerance = 0.1,
		BasicRange = 6, -- studs between player and boss root
		HitHeightTolerance = 8, -- max vertical gap for ability hits
		-- The fixed dash on Q. Every player has it; it is not a skill and cannot be replaced.
		Dash = {
			name = "Dash",
			buttonTitle = "Dash",
			kind = "Dash",
			cooldown = 5,
			damage = 20,
			distance = 18, -- studs
			duration = 0.2, -- seconds
			radius = 5, -- hit radius around the dash path
		},
	},

	-- Official controls. M1 = basic attack. E is reserved for interacting with the
	-- world (gates, NPCs, altars, contracts...) and never triggers combat.
	Controls = {
		InteractKey = Enum.KeyCode.E,
		DashKey = Enum.KeyCode.Q,
		SlotKeys = { Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.C, Enum.KeyCode.V }, -- skill slots 1..4
	},

	-- Skill collection and loadout (catalog in Config/Abilities).
	Skills = {
		SlotLevels = { 1, 1, 30, 60 }, -- level that opens each slot: Z, X from the start; C in Mid Game; V in Endgame
		-- Passive Loadout (Game Design V2 §21, PROVISIONAL): level that opens each of the 20
		-- passive slots. As many entries as ProfileSchema.PASSIVE_SLOTS_MAX.
		PassiveSlotLevels = {
			1, 1, 1, 1, 1,
			10, 10, 10, 10, 10,
			30, 30, 30, 30, 30,
			60, 60, 60, 60, 60,
		},
		EquipCooldown = 0.25, -- seconds between loadout changes per player (active and passive share it)
		RerollCooldown = 0.5, -- seconds between reroll requests per player (Get, Start, Accept, Decline)
		DetailsCooldown = 0.5, -- seconds between GetSkillDetails requests per player (read only)
		-- The six official ways of obtaining a skill (id -> name shown to the player).
		-- Every one of them must go through ProgressionService.unlockAbility.
		Sources = {
			SkillQuest = "Skill Quest",
			BossDrop = "Boss Drop",
			GuardianDrop = "Guardian Drop",
			DailyReward = "Daily Reward",
			WeeklyContract = "Weekly Contract",
			Event = "Event",
		},
	},

	-- Switch of the V2 substat and collection milestone system (values in Config/Substats).
	-- On only while BOTH are true. Off: no roll is drawn, no bonus is given, and rolls
	-- already saved stay untouched; turned on later, skills already owned get their roll then.
	Substats = {
		Enabled = true,
		DevModeOnly = true, -- Game Design V2 §20 D8: only in development for now
	},

	-- How clients draw skills (client/Vfx; asset ids in Config/VfxAssets). Visual
	-- only: nothing here changes a hit. Guide: docs/ART_PIPELINE.md.
	Vfx = {
		-- Under ReplicatedStorage, outside Rojo (imported in Studio, all optional):
		MeshesPath = { "Assets", "Vfx" }, -- <look>/<name>: MeshParts a look may clone
		AnimationSourcesPath = { "Assets", "Animations" }, -- <name>: KeyframeSequence previewed in Studio until it is published
		MaxDistance = 300, -- studs from the camera beyond which an effect is not created
		-- Share of the particles drawn in each quality tier. The tier follows the
		-- player's graphics setting (1..10); Automatic is Medium on touch devices, High elsewhere.
		Quality = { Low = 0.4, Medium = 0.7, High = 1 },
		LowUpTo = 3,
		MediumUpTo = 6,
		ImpactGrace = 0.3, -- seconds a projectile visual waits at the end of its path for the server's impact
		-- client/Vfx/Preload: a published id that fails to load is tried again, up to Attempts in all,
		-- RetrySeconds x attempt apart (an upload can take minutes to be served), then reported once.
		Preload = { Attempts = 3, RetrySeconds = 8 },
		AimTurnTime = 0.25, -- seconds the caster keeps facing the aim after the throw
		SoundMinDistance = 12, -- studs at which a skill sound starts to fade
		SoundMaxDistance = 140,
	},

	-- Quests (catalog in Config/Quests) and the world objects that feed them.
	Quests = {
		-- Kinds of quest. `source` is the GameConfig.Skills.Sources id used when a
		-- quest of that kind grants a skill. Skill quests are permanent: they never
		-- expire. Daily, weekly, relic, awakening and event quests are future kinds.
		Categories = {
			Skill = { source = "SkillQuest" },
		},
		ActionCooldown = 0.5, -- seconds between claim / activate requests per player
		NotifyDelay = 1, -- seconds frequent progress (damage, skill uses) waits before reaching the client
		-- World objects: a tagged instance with a stable id in an attribute.
		ObjectTag = "QuestObject", -- Model or BasePart the player interacts with (E)
		ObjectIdAttribute = "QuestObjectId",
		RegionTag = "QuestRegion", -- BasePart whose volume is a place to discover
		RegionIdAttribute = "QuestRegionId",
		InteractDistance = 10, -- studs; an object may set its own in the attribute InteractDistance
		MaxInteractDistance = 30,
		DistanceTolerance = 6, -- extra studs the server accepts (lag, large models)
		InteractCooldown = 0.5, -- seconds between interactions per player
		RegionCooldown = 2, -- seconds before the same region is reported again for a player
	},

	BossAI = {
		ThinkInterval = 0.2, -- seconds between decisions
		StopDistance = 4, -- stops chasing inside this distance
		AttackRange = 6,
		AttackCooldown = 1.5,
		AttackWindup = 0.4, -- telegraph time before the hit lands
		GlobalCooldown = 1, -- pause after any attack/ability before the next one
		AbilityStartDelay = 2, -- seconds after spawn before the first ability
		AbilityStagger = 1.5, -- extra initial delay per additional ability
	},

	-- Phase 3 economy request limits (seconds per player; contract 8.3).
	Economy = {
		ShopCooldown = 0.3, -- ShopAction (Economy/ShopService)
		UseCooldown = 0.5, -- UseConsumable (Economy/BoostService)
		DailyCooldown = 1, -- GetDaily (Daily/DailyService)
	},

	-- Persistence (server/PlayerDataService). Seconds unless noted.
	Data = {
		StoreName = "PlayerData_v1",
		AutosaveInterval = 120, -- safety-net save; every autosave also renews the session lock
		LockExpiry = 900, -- a lock not renewed for this long belongs to a dead session and may be taken over
		LoadTimeout = 60, -- how long a load keeps trying before the player is removed
		LockRetryDelay = 5, -- between load attempts while another session holds the lock
		Retries = 3, -- attempts per periodic save (1 in Studio)
		RetryDelay = 2, -- first retry delay; doubles each attempt, plus jitter
		MaxRetryDelay = 30, -- cap for the retry delay
		PrioritySaveDelay = 2, -- important changes this close together share one save
		MinSaveInterval = 7, -- minimum spacing between two saves of the same profile
		FlushTimeout = 30, -- how long flush / applyReceipt wait for a confirmed save
		FinalSaveWindow = 600, -- keep retrying a leaving player's last save for this long (must stay below LockExpiry)
		ShutdownSaveTimeout = 25, -- same, during server shutdown (BindToClose allows 30)
		BudgetMaxWait = 30, -- longest wait for DataStore request budget before trying anyway
	},

	CreateBossCooldown = 1, -- seconds between CreateBoss requests per player

	-- Dynamic instances live in Workspace.<RuntimeFolder>; the static map is Workspace.GameWorld.
	World = { RuntimeFolder = "Runtime", BossesFolder = "Bosses", EffectsFolder = "Effects" },

	-- Public arena (one shared encounter per server). Paths are relative to Workspace.
	Arena = {
		GatePath = { "GameWorld", "FrozenForest", "BossGate" }, -- where the E prompt appears
		ArenaPath = { "GameWorld", "Arena" }, -- needs parts named Center, PlayerSpawn, BossSpawn
		Radius = 100, -- players within this distance of Center are participants
		HeightTolerance = 80,
		PromptDistance = 20,
		GateRange = 32, -- server check on the player who used the gate
		ReserveTimeout = 60, -- seconds to configure the boss before the arena is released
		StartDelay = 3, -- seconds before a fresh boss starts to act
		CleanupDelay = 5, -- seconds between the end of a fight and the next summon
		EmptyTimeout = 30, -- seconds with nobody in the arena before the fight is cancelled
		DeathReturnCooldown = 20, -- seconds a player who died in the arena must wait to re-enter that fight
		WipeCheckDelay = 3, -- seconds after a death before "nobody left alive" ends the fight as a defeat
		GateRespawnOffset = Vector3.new(0, 0, 18), -- from the gate prompt to the respawn spot (gate faces +Z)
		TickInterval = 1, -- participants and scaling are refreshed at this rate
		ActionCooldown = 1, -- seconds between gate / return requests per player
		ArrivalSpread = 6, -- random offset around PlayerSpawn
		TeleportLift = 4, -- studs above the destination
		HubFallback = Vector3.new(0, 6, 80), -- used only if the place has no SpawnLocation
		RewardMinShare = 0.05, -- minimum share of the boss's life a player must remove to earn rewards
		-- mult = min(Max, 1 + PerPower * (totalPower - 1) ^ Exponent); a solo starter player has power 1
		Scaling = {
			HealthPerPower = 0.7,
			HealthExponent = 0.85,
			MaxHealthMult = 6,
			DamagePerPower = 0.15,
			DamageExponent = 0.7,
			MaxDamageMult = 1.8,
			LeaveGrace = 20, -- seconds a player who left still counts (no gain from hopping out)
			IdleAfter = 60, -- seconds without dealing damage before a participant counts as idle
			IdleWeight = 0.3, -- share of an idle participant's power that still counts
			-- Player power estimate (server/EncounterScaling.getPlayerPower). PROVISIONAL.
			Power = { OffenseWeight = 1, SurvivalWeight = 0 },
		},
	},
}
