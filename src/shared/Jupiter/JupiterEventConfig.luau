--!strict
-- JUPITER 2011 world event: every tunable lives here (the combat constants stay in Combat/Config.luau).
-- Starting values from the design brief; all are meant to be tuned after playtests.
local JupiterEventConfig = {
	-- Scheduling. AutoSchedule is OFF until the acceptance list in docs/jupiter-2011.md is met: an unfinished
	-- event must never start by itself on a live server. Developer commands work regardless.
	Schedule = {
		AutoSchedule = false,
		IntervalMinMinutes = 45,
		IntervalMaxMinutes = 90,
		Probability = 1, -- chance that a due roll actually starts the event (else it re-rolls the interval)
		MinPlayers = 2,
		CooldownSeconds = 120, -- after cleanup, before another event can start (dev commands too)
	},

	Warning = {
		Seconds = 30,
		ShipVisibleAt = 10, -- seconds left: the spaceship becomes visible
		EnginesAt = 5, -- seconds left: engines activate
	},

	-- Placeholder durations until the Phase 2 cinematics exist. The brief targets 20-30 s for the real one.
	-- Boarding = the beam (ship hovering over Earth), Departure = the flight to Jupiter inside the ship.
	Travel = { BoardingSeconds = 5, DepartureSeconds = 26, FadeSeconds = 0.8 },
	Ship = {
		InteriorOrigin = { X = 0, Y = 6000, Z = 0 }, -- the interior is one shared room, far from Earth and Jupiter
		HoverHeight = 380, -- studs above the boarding centroid
		ApproachFrom = 900, -- extra studs above the hover point when the ship first becomes visible
	},
	Exploration = { Seconds = 15 }, -- calm before the first hostile activity

	-- Safety nets. Nothing may strand a player or leave a timer running.
	Safety = {
		MaxEventSeconds = 1800, -- hard cap: after this the event is forced back to Earth
		MaxClientLockSeconds = 45, -- clients drop any overlay/camera lock after this long without a server update
		BoundsCheckSeconds = 1, -- how often participants are checked for falling out of the Jupiter map
		BoundsFloorBelowOrigin = 250, -- studs below the landing platform that counts as "fell out"
		ReturnLift = 4, -- studs above the saved Earth position participants return to
	},

	Survival = {
		StartDelay = 5, -- after the exploration calm, before wave 1's announcement
		IntermissionSeconds = 6, -- announcement before each wave
		RecoverySeconds = 12, -- between waves: heal and revive
		RecoveryHealFraction = 0.6,
		MaxWaveSeconds = 200, -- leftover unreachable enemies dissolve after this
		SpawnMinDistance = 55, -- enemies never appear closer than this to a participant
		SpawnBatch = 3,
		SpawnInterval = 0.5,
		FrozenWatchers = 8, -- infected left standing, frozen, after the last wave
	},

	-- Boss Mateo. Damage is on the combat scale (player MaxHealth 100). "Lethal" attacks (see BossRules) are meant to
	-- one-shot careless players but are always telegraphed and dodgeable or shelterable.
	Boss = {
		Name = "MATEO O ALGO",
		Title = "THE FALSE KEYMASTER",
		Scale = 5, -- times a standard character
		WalkSpeed = 15,
		MeleeReach = 40,
		Damage = {
			KeyBarrage = 14,
			KeyFist = 42,
			GravitySlam = 55,
			JudgmentKey = 120,
			KeyExecution = 70,
			KeyRain = 65,
			Lockdown = 140,
			FinalExpedition = 9999,
		},
		ExecutionImpacts = 12, -- base marked points (+2 per extra participant, capped)
		ExecutionCap = 30,
		RainImpacts = 9,
		RainCap = 22,
		ArmyBase = 4, -- elite infected per portal wave (+1 per extra participant, capped by MaxActiveEnemies)
		LockdownSeconds = 6,
		LockdownPull = 14, -- studs/s toward the centre (player walk speed is faster: escape is always possible)
		LockdownRadius = 32,
		FinalWarnSeconds = 9,
		PossessionSeconds = 5,
		ArenaUnreachableMargin = 70, -- beyond arena radius + this, or this high above the floor: attacks are vetoed
		MaxHeightAboveFloor = 45,
		IntroSeconds = 22,
	},

	Players = {
		-- "Spectate": dead participants watch from the spectator deck and are revived between waves.
		-- "RespawnAtLanding": they respawn on the pad immediately (used before the survival phase).
		DeathPolicy = "Spectate",
		DisablePvP = true, -- ordinary player-versus-player damage is off while the event runs
	},

	-- Boss and enemy scaling (applied by later phases). The combat scale is MaxHealth 100 and a 15-damage M1 chain,
	-- so these totals are "damage budget" numbers, not HP in the usual Roblox sense; tune against real kit damage.
	Scaling = {
		BossBaseHealth = 600,
		BossHealthPerPlayer = 250,
		BossDamageScale = 0.55, -- keys hurt less than the first draft (playtest: "the keys do a lot of dmg")
		EnemyCountPerPlayer = 0.6, -- multiplier step per participant beyond the first
		EnemyHealthPerPlayer = 0.25,
		MaxActiveEnemies = 40, -- server-wide hard cap, whatever the wave asks for
		Difficulty = 1,
	},

	-- Where Jupiter lives: the same place, far above the Earth map (see docs/jupiter-2011.md, "World architecture").
	World = {
		Origin = { X = 0, Y = 3000, Z = 0 }, -- plain numbers so Lune can load this module
		FolderName = "JupiterWorld",
	},

	-- Developer commands: Studio always; otherwise only these users (and the experience creator on user-owned games).
	Dev = {
		DevUserIds = {} :: { number },
		Prefix = "/jupiter",
	},
}

return table.freeze(JupiterEventConfig)
