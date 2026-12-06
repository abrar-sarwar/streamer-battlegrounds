--!strict
-- Universal combat constants. Server is authoritative; clients only read these for UI/FX.
-- Values are provisional design numbers (see "Game Design Decisions.md"); change them here, nowhere else.
local Config = {
	MaxHealth = 100, -- internal only, UI shows a bar with no numbers
	M1ComboLength = 4,
	AbilitySlots = 4,
	HypeMax = 100, -- ultimate meter capacity; internal only, UI shows a bar with no numbers

	-- Out-of-combat regeneration (server custom; Roblox default regen is reconciled away).
	Regen = { Delay = 10, PerSecond = 2 },

	-- Ultimate meter gains. Based on ACTUAL applied damage only.
	Ultimate = {
		PerDamageDealt = 0.60,
		PerDamageTaken = 0.25,
		Counter = 2,
		Kill = 10,
		AwakenDuration = 60, -- seconds of awakened play (owner: at least 1 minute); meter drains linearly across this
		PopTime = 16.1, -- seconds into the cinematic when the arena blast goes off (matches Awakening.client pop)
		BlastRadius = 100, -- studs; everyone in range is shoved outward
		BlastPush = 34, -- studs/s outward at the centre (halves at the edge): knocks enemies back, doesn't launch them
		TransformTime = 18, -- cinematic (spec said 4.5; owner wants 15-20s); awakened clock starts after it
	},

	M1 = {
		Damage = { 3, 3, 4, 5 },
		Windup = { 0.12, 0.12, 0.14, 0.2 }, -- swing start -> hit resolves
		Recovery = { 0.38, 0.38, 0.42, 1.0 }, -- swing start -> next M1 / action allowed
		ComboTimeout = 1.1, -- seconds since last swing start before the chain resets
		BufferWindow = 0.18, -- an M1 pressed this close to recovery end is queued, not dropped
		Hitstun = { 0.45, 0.45, 0.5 },
		FinisherRagdoll = 1.4,
		FinisherKnockback = 48,
		UppercutLaunch = 62,
		UppercutRagdoll = 1.8,
		DownslamRagdoll = 1.2,
		DownslamVelocity = -90,
		DownslamReachDown = 10, -- extra hitbox height so an aerial slam reaches the victim below
		Reach = 4.5, -- box centre distance in front of the root
		HitboxWidth = 6.5, -- plain numbers (not Vector3) so Lune can load this module in tests
		HitboxHeight = 6,
		HitboxDepth = 7,
		MaxRange = 9, -- server rejects hits whose target root is further than this
	},

	Block = {
		Guard = 40, -- damage the guard absorbs before breaking
		GuardRegenPerSecond = 12,
		GuardRegenDelay = 2,
		BreakStun = 1.5,
		ReleaseCooldown = 0.35,
		FrontDot = 0.0, -- attacker must be in front of the blocker's facing (dot > this)
	},

	-- Q dash is a lunge: explosive start that decays (fast, then slow, slow, slow). Distance travelled is
	-- Speed / Decay * (1 - e^(-Decay * Duration)): forward ~36 studs, side/back ~20.
	Dash = {
		Cooldown = 2.5,
		Recovery = 0.08,
		Forward = { Speed = 260, Decay = 3.4, Duration = 1.1 }, -- ~75 studs: bursts out at 260 studs/s, bleeds off to a crawl
		Side = { Speed = 100, Decay = 4.5, Duration = 0.5 },
		LungeRange = 70, -- forward dash homes toward an enemy this close...
		LungeDot = 0.5, -- ...inside this cone (cos of half-angle: 60 degrees)
		SteerRate = 260, -- deg/s the forward lunge can bend toward the player's move input (flat only)
		SteerDeadAngle = 15, -- input within this angle of the heading counts as straight (homing still allowed)
		StopDistance = 4.5, -- and stops here so the follow-up M1 connects
		ContactStun = 1.0, -- a lunge that reaches an enemy stuns them this long (blocked lunges just stop)
		ContactDamage = 0, -- the lunge is a gap-closer: stun only
	},

	Recover = { -- evasive recovery out of ragdoll
		Cooldown = 8,
		Speed = 55,
	},

	Movement = { WalkSpeed = 22, SprintSpeed = 34, StunWalkSpeed = 0 },

	Safety = {
		MaxActionsPerSecond = 30,
		MaxStunTime = 4, -- hard cap on any single stun/ragdoll
	},

	Dummy = {
		AttackRange = 7,
		AttackInterval = 1.4,
		SightRange = 40,
		CounterDelay = 0.3,
	},
}

return table.freeze(Config)
