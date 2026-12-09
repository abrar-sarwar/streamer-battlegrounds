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
	Travel = { BoardingSeconds = 2, DepartureSeconds = 6, FadeSeconds = 0.6 },
	Exploration = { Seconds = 15 }, -- calm before the first hostile activity

	-- Safety nets. Nothing may strand a player or leave a timer running.
	Safety = {
		MaxEventSeconds = 1800, -- hard cap: after this the event is forced back to Earth
		MaxClientLockSeconds = 45, -- clients drop any overlay/camera lock after this long without a server update
		BoundsCheckSeconds = 1, -- how often participants are checked for falling out of the Jupiter map
		BoundsFloorBelowOrigin = 250, -- studs below the landing platform that counts as "fell out"
		ReturnLift = 4, -- studs above the saved Earth position participants return to
	},

	Players = {
		-- "RespawnAtLanding": dead participants respawn on Jupiter. "Spectate" arrives with the survival phase.
		DeathPolicy = "RespawnAtLanding",
		DisablePvP = true, -- ordinary player-versus-player damage is off while the event runs
	},

	-- Boss and enemy scaling (applied by later phases). The combat scale is MaxHealth 100 and a 15-damage M1 chain,
	-- so these totals are "damage budget" numbers, not HP in the usual Roblox sense; tune against real kit damage.
	Scaling = {
		BossBaseHealth = 5000,
		BossHealthPerPlayer = 1500,
		BossDamageScale = 1,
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
