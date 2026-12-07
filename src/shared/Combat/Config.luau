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
		SteerRate = 260, -- deg/s the forward lunge can bend toward the player's move input (flat only)
		SteerDeadAngle = 15, -- input within this angle of the heading counts as straight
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

	-- CaseOh ("The Heavyweight"). Every tunable for his kit lives here (provisional numbers, balance later).
	CaseOh = {
		-- HEAVYWEIGHT: first row whose Above < health fraction wins. Speed is the fractional movement penalty.
		Heavyweight = {
			{ Above = 0.75, Bonus = 0, Resistance = 0, Speed = 0, Tier = 0 },
			{ Above = 0.50, Bonus = 0.10, Resistance = 0.05, Speed = 0.10, Tier = 1 },
			{ Above = 0.25, Bonus = 0.20, Resistance = 0.10, Speed = 0.20, Tier = 2 },
			{ Above = -1, Bonus = 0.35, Resistance = 0.15, Speed = 0.30, Tier = 3 },
		},
		-- Heavy 4-hit chain: slower wind-ups and longer recovery than the universal chain, bigger finisher.
		M1 = {
			Damage = { 4, 4, 5, 6 },
			Windup = { 0.16, 0.16, 0.2, 0.3 },
			Recovery = { 0.5, 0.5, 0.56, 1.15 },
			Hitstun = { 0.5, 0.5, 0.55 },
			FinisherRagdoll = 1.5,
			FinisherKnockback = 26, -- heavy shove, but keeps them close enough for the Earthquake combo
			Reach = 5,
		},
		Awakening = {
			TransformTime = 7.5, -- 6-8 s cinematic; phase boundaries below are client presentation marks
			PopTime = 6.3, -- awakening shockwave (phase 5)
			BlastRadius = 32,
			BlastPush = 46,
			Phases = { 1.0, 2.5, 4.5, 6.0, 7.5 },
		},
		-- Normal moveset ---------------------------------------------------------------------------------
		Earthquake = {
			Windup = 0.45, -- crouch -> jump -> slam (impact exactly at this time; fast, readable crouch tell)
			Crouch = 0.16,
			JumpSpeed = 48, -- studs/s launch (about 6 studs of height)
			SlamSpeed = 95,
			ComboWindow = 3.5, -- after landing a 4th M1 hit he can follow with a boosted Earthquake
			ComboDamageMult = 1.6,
			ComboRadius = 40, -- the finisher knocks the target away; the follow-up still reaches them
			ComboHeight = 24,
			ComboKnockback = 100,
			ComboRagdoll = 1.8,
			ComboLift = 32,
			Radius = 15,
			MaxHeight = 7, -- airborne targets above this are not hit by a ground shockwave
			Ragdoll = 0.9,
			Knockback = 40,
			Lift = 16,
			Recovery = 0.5,
		},
		Banned = {
			Windup = 0.28,
			GrabReach = 4.6,
			GrabSize = { 6.5, 6.5, 8 },
			MissRecovery = 1.0, -- whiff is punishable
			Pull = 0.4,
			Slam1At = 0.55, -- seconds after the pull ends
			Gap = 0.55, -- slam -> lift -> slam spacing
			ThrowSpeed = 62,
			ThrowRagdoll = 1.6,
			Hits = { 6, 8, 8 },
		},
		Lego = {
			Window = 0.9, -- counter stance duration
			ActivationDelay = 0.12,
			PunchDelay = 0.5, -- after the trigger: turn + wind back
			Recovery = 0.85, -- failed counter / after the punch
			Knockback = 78,
			Lift = 18,
			Ragdoll = 1.7,
			ChainImmunity = 5, -- the same attacker cannot be countered again for this long
		},
		Perfect = {
			WindupLength = 1.0, -- press 4 -> cue peak
			WindowMs = 150, -- total width of the perfect window, centred on the cue
			LatencyCompMax = 0.12, -- max one-way latency (s) credited to the player's press
			AutoResolve = 0.14, -- normal punch fires this long after the window closes if no second press
			NormalDamage = 12,
			PerfectDamage = 24,
			Reach = 5.5,
			NormalKnockback = 52,
			PerfectKnockback = 120,
			PerfectRagdoll = 2.0,
			NormalRagdoll = 0.6,
			Recovery = 0.7,
		},
		-- Awakened moveset -------------------------------------------------------------------------------
		Gun = {
			Reveal = 0.9,
			Charge = 2.8, -- the buildup is the point of the move
			AimLock = 0.9, -- aim is frozen for the last N seconds of the charge
			Release = 0.22,
			-- Barrage (minigun): after the charge he sprays BarrageTime seconds of bullets out of the muzzle, along the
			-- way he is facing (he can keep turning, so he really aims). Each tick fires BulletsPerTick bullets inside a
			-- Spread-degree cone; the server resolves them as hitscan from the same seed the clients draw them with.
			-- Two phases: Phase1Time of normal ammo, a ReloadTime pause where he stops and says RELOAD, then Phase2Time of
			-- BIG ammo (bigger cone, bigger hit radius, much bigger tracers). Ability Hits = { phase 1 budget, phase 2 budget }.
			Phase1Time = 5.5,
			ReloadTime = 1.4,
			Phase2Time = 5,
			BarrageTime = 10.5, -- total firing time (Phase1Time + Phase2Time)
			BulletsPerTick = 5,
			Spread = 17, -- degrees (half-angle, yaw; pitch uses 60% of it)
			BulletRange = 170,
			BulletRadius = 4.6, -- hit radius around a victim's centre
			BulletSpeed = 380, -- client tracer speed (cosmetic)
			TargetHits = 16, -- phase 1: per-victim budget is split in this many hits
			HitInterval = 0.33, -- a victim cannot take two barrage hits closer together than this
			Big = {
				BulletsPerTick = 4,
				Spread = 24,
				BulletRange = 190,
				BulletRadius = 8.5,
				TargetHits = 15, -- phase 2: 65 / 15 = 4.3 base per hit (phase 1 is 2.2 per hit)
				Scale = 2.8, -- tracer size multiplier (cosmetic)
			},
			FinaleRadius = 40,
			FinaleKnockback = 70,
			FinaleRagdoll = 1.7,
			Recovery = 1.0,
			AimTurnRate = 55, -- degrees per second the aim may slew while unlocked
			Silence = 0.15, -- sound ducking right before the beam
			BodySlack = 1.5, -- extra radius added to a blast for a victim's body
			CameraFov = 12, -- degrees the caster's FOV narrows over the charge (local only)
		},
		Cow = {
			Point = 0.45,
			Scrape = 0.7,
			Distance = 90,
			StartSpeed = 22,
			EndSpeed = 78,
			Width = 8,
			CarryTime = 0.5,
			Ragdoll = 1.6,
			Launch = 80,
			MaxCarried = 4,
			SpawnAhead = 6, -- cow starts this far in front of the caster
			CenterHeight = 3, -- server collision box centre above the ground
			Length = 9, -- collision box length along the run
			Height = 7, -- collision box height
			BodySlack = 1.5, -- extra radius added for a victim's body
			CatchDamage = 8, -- damage on catch; the rest of the move's damage lands on the launch
			Lift = 26, -- upward launch velocity at the final impact
			Tick = 1 / 30, -- server simulation step
		},
		Avalanche = {
			Crouch = 0.8,
			Rise = 0.75,
			HangTime = 0.25,
			Fall = 0.45,
			JumpHeight = 120,
			TargetRange = 70, -- the landing marker follows the caster's facing up to this far
			ImpactRadius = 14,
			ImpactDamage = 20,
			WaveSpeed = 42,
			WaveRadius = 78,
			WaveWidth = 10,
			WaveDamage = 25, -- total budget 45 = impact + wave
			WaveRagdoll = 1.4,
			WaveKnockback = 58,
			MaxRocks = 70,
			WaveHeight = 9, -- victims higher than this above the ground are over the wave (jump it)
			Rings = 5, -- cosmetic debris rings
			Tail = 1.2, -- cosmetic tail after the wave ends before everything is retired
			Recovery = 0.7, -- caster recovery after the landing
			Knockback = 62, -- impact knockback
			ImpactRagdoll = 1.0,
			CameraFov = 16, -- caster-only FOV widening at the apex
		},
		Snack = {
			Windup = 0.5,
			LungeSpeed = 70,
			LungeTime = 0.32,
			GrabReach = 5.5,
			MissRecovery = 1.3,
			LiftTime = 0.9,
			ChewTime = 1.4,
			SpitSpeed = 70,
			SpitRagdoll = 1.8,
			Heal = 8,
			Damage = 60,
			GrabSize = { 6.5, 7, 6.5 }, -- width, height (depth is GrabReach + 1)
			SwallowAt = 0.6, -- seconds into the eat phase when the victim is gulped
			FinishTime = 0.9, -- burp gesture after a kill
			SpitRecovery = 0.7, -- caster recovery after spitting the victim out
			SafetyRestore = 7, -- client safety timer: visibility and camera are always restored by then
		},
		-- Presentation toggles (client reads these; also exposed as player attributes by the dev panel).
		ReducedShake = false,
		ReducedFlashing = false,
	},

	-- Joe ("The Keeper of the Keys"): restricted supernatural-control character. Provisional numbers.
	Joe = {
		-- Weaker fists than the dedicated brawlers; same timing as the universal chain.
		M1 = { Damage = { 3, 3, 3, 4 } },
		-- Passive (provisional, can be switched off without affecting anything else).
		Paranoia = {
			Enabled = true,
			Radius = 22,
			RattleAt = 5, -- seconds near him during active combat
			ShadowsAt = 10,
			BonusAt = 15,
			Bonus = 0.10, -- damage bonus against that one opponent
			CombatMemory = 6, -- "active combat" = either side dealt/took damage this recently
			Grace = 1.5, -- brief disengagement keeps progress
			Decay = 3, -- after the grace, progress drains this many times faster than it builds
			Tick = 0.25,
		},
		Awakening = { TransformTime = 8.5, PopTime = 7.9, Phases = { 2.0, 3.0, 5.0, 7.0, 8.5 } },

		Chat = {
			Windup = 0.4, -- point + chat bubble
			Gap = 0.26, -- jab -> hook -> body -> forward strike
			Pause = 0.35, -- pull the fist back
			Step = 14, -- studs/s forward on each punch
			Reach = 4.5,
			Size = { 6.5, 6, 7 },
			Hitstun = 0.4,
			Knockback = 52,
			Ragdoll = 1.2,
			Recovery = 0.6,
		},
		Hello = {
			Range = 40,
			Confusion = 0.55,
			Sink = 0.35,
			Telegraph = 0.45, -- visible reappearance before the strike lands
			Behind = 4, -- studs from the target
			StrikeRange = 7,
			Knockback = 55,
			Ragdoll = 1.1,
			Recovery = 0.55,
			FailHop = 12, -- no target: short controlled step forward
		},
		Smile = {
			ActivationDelay = 0.12,
			Window = 1.2,
			Delay = 0.65, -- turn -> grip -> gather
			Recovery = 0.9,
			TriggerRange = 14,
			ChainImmunity = 5,
			Knockback = 85,
			Lift = 20,
			Ragdoll = 1.8,
		},
		Keys = {
			Summon = 0.55,
			Orient = 0.3,
			Interval = 0.12,
			Speed = 150,
			Range = 90,
			Radius = 3,
			MaxPitch = 35,
			Hitstun = 0.25,
			FinalScale = 2,
			Knockback = 55,
			Ragdoll = 1.1,
			Recovery = 0.45,
		},
		Arsenal = { -- I HAVE THE KEYS!
			Portals = 0.8,
			Suspend = 0.7,
			Command = 0.5, -- keys turn, brief pause
			Volleys = 10, -- authoritative projectiles (cosmetic keys are extra and never damage)
			Interval = 0.14,
			Speed = 190,
			Range = 130,
			Radius = 4.5,
			Spread = 9, -- degrees
			MaxPitch = 30,
			MaxTurn = 35, -- degrees per second the aim may follow his facing
			FinalHold = 0.6,
			FinalSpeed = 170,
			FinalRadius = 6,
			BlastRadius = 16,
			Knockback = 80,
			Ragdoll = 1.7,
			CosmeticKeys = 20,
			Recovery = 0.7,
		},
		Reality = {
			Range = 45,
			Distort = 0.5,
			Apparitions = 1.1,
			Clones = 4,
			Telegraph = 0.5,
			Front = 4,
			StrikeRange = 8,
			Knockback = 70,
			Lift = 18,
			Ragdoll = 1.5,
			Recovery = 0.7,
		},
		Door = {
			Distance = 16, -- door rises this far ahead
			Summon = 0.8,
			Unlock = 0.8,
			Pull = 2.2,
			PullRadius = 28,
			PullSpeedStart = 4, -- studs/s; walking (22) or dashing beats it
			PullSpeedEnd = 17,
			CaptureRadius = 7, -- touching this = captured
			GripRadius = 11, -- still this close when the door shuts = captured
			MaxCaptured = 4,
			Locked = 1.8,
			Eject = 75,
			Lift = 28,
			Ragdoll = 1.7,
			Recovery = 0.6,
		},
		Confession = {
			Windup = 0.45,
			GrabReach = 6,
			Size = { 6.5, 7, 7 },
			MissRecovery = 1.2,
			Cinematic = 11, -- seconds the pair is held while the client plays the spacecraft scene
			CaseOhVariant = true, -- CaseOh sees his own past self (client presentation only)
			Knockback = 70,
			Ragdoll = 1.8,
			Recovery = 0.6,
		},
	},

	-- Secret simultaneous-awakening event (CaseOh + Joe). Hidden: never described in character UI.
	Incident = {
		Enabled = true,
		Window = 3, -- seconds the first presser waits for the counterpart
		Distance = 40,
		OncePerServer = true,
		-- cinematic timeline (seconds)
		Recognition = 3,
		Flashback = 6,
		Confrontation = 3.5,
		Countdown = 3,
		Duration = 5,
		SuddenDeath = 2,
		MaxSuddenDeaths = 2, -- then: most accepted presses overall, then a server coin flip
		Resolving = 1,
		Victory = { caseoh = 6, joe = 8 },
		Tolerance = 0.15, -- late-delivery allowance after the deadline (server receive time only)
		MaxPressesPerSecond = 14, -- same cap for both; limits remote spam, cannot detect all macros
		StageSpacing = 18,
		AtmosphereTail = 3,
		-- awakened slot that starts on cooldown for the winner (mandatory design rule, do not rebalance)
		WinnerCooldownSlot = { caseoh = 1, joe = 4 },
	},

	-- Restricted characters. Server-enforced. Add approved account UserIds here.
	Access = {
		joe = {
			Public = false, -- flip to release him to everyone
			Creator = true, -- the experience owner (user-owned experiences)
			StudioDefault = true, -- Studio test sessions start granted (dev panel can revoke)
			UserIds = {} :: { number },
			-- timed promotions: { StartsAt = unixSeconds, EndsAt = unixSeconds }
			Events = {} :: { { StartsAt: number, EndsAt: number } },
		},
	},

	Dummy = {
		AttackRange = 7,
		AttackInterval = 1.4,
		SightRange = 40,
		CounterDelay = 0.3,
	},
}

return table.freeze(Config)
