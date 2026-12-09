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
		PopTime = 20.1, -- seconds into the cinematic when the arena blast goes off (matches Awakening.client pop)
		BlastRadius = 100, -- studs; everyone in range is shoved outward
		BlastPush = 34, -- studs/s outward at the centre (halves at the edge): knocks enemies back, doesn't launch them
		TransformTime = 22, -- cinematic (spec said 4.5; owner wants it to run to the end of the drums, including the strike on the ground)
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
		HitboxDepth = 6, -- covers 1.5..7.5 studs ahead: what the arm visibly reaches
		MinRecovery = 0.22, -- floor for any attack-speed bonus (no endless chains)
		MaxRange = 8.5, -- server rejects hits whose target root is further than this
	},

	Block = {
		Guard = 40, -- damage the guard absorbs before breaking
		GuardRegenPerSecond = 12,
		GuardRegenDelay = 2,
		BreakStun = 1.5,
		ReleaseCooldown = 0.35,
		FrontDot = 0.0, -- attacker must be in front of the blocker's facing (dot > this)
	},

	-- Q dash. Each direction travels a fixed distance over a fixed time (DashMath curve), whatever the frame rate.
	-- Forward closes distance and can start a combo, Side repositions, Back disengages (longer recovery).
	-- Cooldowns are per group, so a forward dash never uses up the defensive sidestep.
	Dash = {
		Forward = { Distance = 32, Duration = 0.45, Recovery = 0.12, Cooldown = 3 },
		Side = { Distance = 16, Duration = 0.28, Recovery = 0.06, Cooldown = 1.8 },
		Back = { Distance = 20, Duration = 0.34, Recovery = 0.14, Cooldown = 2.2 },
		SteerRate = 140, -- deg/s the forward dash can bend toward the camera / move input
		StopDistance = 4.5, -- and stops here so the follow-up M1 connects
		CooldownLeeway = 0.1, -- network jitter allowance on the server's cooldown check
		ContactStun = 0.5, -- a forward dash that reaches an unblocking enemy staggers them (one M1 follow-up)
		ContactDamage = 0, -- the dash is a gap-closer: stun only
	},

	-- Anti-stun-lock: continuous hitstun + ragdoll on one victim is capped; a gap of ResetGap ends the chain.
	Combo = {
		MaxStunChain = 5, -- dash + full M1 chain + one ability fits; endless loops do not
		ResetGap = 0.7,
		Immunity = 1.3, -- no new stun for this long after a capped chain ends
		BlockedFinisherPunish = 0.4, -- extra recovery for an attacker whose 4th hit was blocked
	},

	CombatTag = { Duration = 12 }, -- seconds after the last hit given or taken before a fighter is out of combat
	CharacterSwitch = { Cooldown = 8 }, -- between switches; switching also needs you to be out of combat
	DoubleJump = { Speed = 55 }, -- upward speed of the one mid-air jump
	Trade = { -- two fighters facing each other whose swings land together bounce apart
		Window = 0.14, -- max seconds between the two swing starts
		Knockback = 42,
		Stun = 0.35,
	},
	AbilityBuffer = 0.4, -- an ability pressed this long before you are free still comes out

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
		-- THE 2011 JUPITER INCIDENT (his ultimate): the arena blast at the cinematic's pop deals this much at the centre
		-- (halves at the edge of Ultimate.BlastRadius), and every move he makes while awakened gets AwakenedBonus.
		UltBlastDamage = 45,
		AwakenedBonus = 0.5,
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
			SizeUp = 0.7, -- after the first trigger he grows while the attackers are held, then bricks them all
			SizeScale = 1.7, -- peak size multiplier
			BrickFall = 0.25, -- the brick drops on each held attacker this long before the hit lands
		},
		Perfect = {
			WindupLength = 1.0, -- press 4 -> cue peak
			WindowMs = 150, -- total width of the perfect window, centred on the cue
			LatencyCompMax = 0.12, -- max one-way latency (s) credited to the player's press
			AutoResolve = 0.14, -- normal punch fires this long after the window closes if no second press
			NormalDamage = 14,
			PerfectDamage = 42,
			Reach = 5.5,
			PerfectArc = { 18, 8, 14 }, -- hit box (w, h, d) of a PERFECT punch: everyone in front of him gets thrown
			NormalArc = { 9, 6, 8 },
			ArcRange = 15, -- max root distance for a victim in that box
			NormalKnockback = 52,
			PerfectKnockback = 120,
			PerfectRagdoll = 2.0,
			NormalRagdoll = 0.6,
			Recovery = 0.7,
		},
		-- Awakened moveset -------------------------------------------------------------------------------
		Gun = {
			Reveal = 1.5, -- pulling the minigun off his back
			Charge = 0.05, -- no wind-up: he pulls the gun out, says the line, and fires
			AimLock = 0.05, -- aim is frozen for the last N seconds of the charge
			Release = 0.05,
			-- Barrage (minigun): after the charge he sprays BarrageTime seconds of bullets out of the muzzle, along the
			-- way he is facing (he can keep turning, so he really aims). Each tick fires BulletsPerTick bullets inside a
			-- Spread-degree cone; the server resolves them as hitscan from the same seed the clients draw them with.
			-- Two phases: Phase1Time of normal ammo, a ReloadTime pause where he stops and says RELOAD, then Phase2Time of
			-- BIG ammo (slightly wider cone, bigger hit radius, much bigger tracers). Ability Hits = { phase 1 budget, phase 2 budget }.
			Phase1Time = 5.5,
			ReloadTime = 1.4,
			Phase2Time = 5,
			BarrageTime = 10.5, -- total firing time (Phase1Time + Phase2Time)
			BulletsPerTick = 14,
			Spread = 10, -- degrees (half-angle, yaw): a thick stream out of the barrel, not a fan
			PitchSpread = 5, -- degrees up and down
			BulletRange = 260, -- studs (was 170)
			CloseRange = 14, -- anyone this close in front of him is always hit (point blank)
			BulletRadius = 5.5, -- hit radius around a victim's centre
			BulletSpeed = 380, -- client tracer speed (cosmetic)
			TargetHits = 10, -- phase 1: per-victim budget is split in this many hits
			HitInterval = 0.33, -- a victim cannot take two barrage hits closer together than this
			Big = {
				BulletsPerTick = 12,
				Spread = 14,
				BulletRange = 280,
				BulletRadius = 10,
				TargetHits = 10, -- phase 2: 65 / 10 = 6.5 base per hit (phase 1 is 3.5 per hit)
				Scale = 2.1, -- bullet size multiplier (cosmetic)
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

	-- Kai Cenat ("The Hype King", in-game parody name in Streamer.DisplayName). Every tunable for his kit lives here
	-- (provisional numbers, balance later). Hype here is HIS passive meter ("Can't Stop Dancing"), unrelated to the
	-- shared ultimate meter Config.HypeMax.
	Kai = {
		Hype = {
			-- first row whose MinPoints <= points wins (points = valid hits, awakened gain is multiplied)
			Levels = {
				{ MinPoints = 0, AttackSpeed = 0, Dance = 0 },
				{ MinPoints = 5, AttackSpeed = 0.05, Dance = 0.15 },
				{ MinPoints = 10, AttackSpeed = 0.10, Dance = 0.30 },
				{ MinPoints = 15, AttackSpeed = 0.15, Dance = 0.50 },
				{ MinPoints = 20, AttackSpeed = 0.20, Dance = 0.75 },
			},
			MaxPoints = 24, -- hard cap: no infinite accumulation
			AttackSpeedCap = 0.20, -- never exceeded, awakened or not
			AwakenedGainMultiplier = 1.5,
			PerHit = 1,
			LossOnDamage = 3, -- points lost whenever Kai takes real damage
			LossOnDanceHit = 2, -- extra loss when he is punished mid-dance
			DecayDelay = 4, -- seconds out of combat before decay starts
			DecayPerSecond = 1.5,
			-- Max points one use of an ability can add, whatever its number of damage ticks
			MaxPerUse = {
				m1 = 1,
				just_gimme_my_money = 3,
				wheres_your_proof = 2,
				thats_lapis = 2,
				broken_chair = 1,
				firework_frenzy = 2,
				hundred_hour_marathon = 3,
				dance_domain = 1,
				chat_clip_that = 4,
			},
			PerTargetPerSecond = 3, -- hype from one target is rate-limited (hit-farming a dummy or a ragdoll)
			DummyHypeInStudio = true, -- dummies grant Hype only in Studio (development mode)
			DanceVariants = 4,
		},
		M1 = {
			Damage = { 3, 3, 4, 5 },
			Windup = { 0.1, 0.1, 0.13, 0.2 },
			Recovery = { 0.34, 0.34, 0.4, 0.95 },
			Hitstun = { 0.42, 0.42, 0.48 },
			FinisherRagdoll = 1.3,
			FinisherKnockback = 40,
			Reach = 4.5,
		},
		Awakening = {
			TransformTime = 7.5,
			PopTime = 6.4, -- the beat drop
			BlastRadius = 30,
			BlastPush = 40,
			Phases = { 1.5, 3.0, 5.5, 7.5 },
			-- shot changes inside the music-video phase (seconds from the start of the cinematic)
			BeatMarkers = { 3.0, 3.75, 4.5, 5.0, 5.5, 6.4 },
			Bpm = 128,
			MusicVolume = 0.35,
			DuckedVolume = 0.12,
			FarMusicDistance = 90,
		},
		-- Normal moveset -------------------------------------------------------------------------------
		Money = { -- JUST GIMME MY MONEY!
			Step = 0.14,
			PunchCount = 6,
			PunchStart = 0.17, -- seconds between punches at the start; shrinks to PunchEnd
			PunchEnd = 0.09,
			PunchReach = 4.6,
			PunchBox = { 6, 6, 6 },
			PunchStun = 0.45, -- hitstun only: never a grab
			PunchNudge = 6, -- studs/s keeps the victim in range without welding them
			CrouchTime = 0.28,
			JumpSpeed = 62,
			AirTime = 0.42,
			SlamSpeed = 110,
			LandReach = 5.5,
			LandBox = { 8, 8, 9 },
			LandRagdoll = 1.2,
			LandKnockback = 34,
			LandLift = 14,
			Recovery = 0.55,
		},
		Proof = { -- WHERE'S YOUR PROOF?!
			Windup = 0.26,
			GrabReach = 4,
			GrabSize = { 6, 6, 5 },
			MissRecovery = 0.9,
			Lift = 0.45,
			Slam1At = 0.3,
			Gap = 0.5,
			Slam3Wind = 0.35,
			Ragdoll = 1.6,
			Recovery = 0.5,
		},
		Lapis = { -- THAT'S LAPIS!
			Window = 1.0,
			TriggerRange = 14,
			ChainImmunity = 4,
			FailRecovery = 0.85,
			TurnTime = 0.22,
			SmashDelay = 0.28,
			DropkickDelay = 0.38,
			DropkickRagdoll = 1.5,
			DropkickKnockback = 52,
			DropkickLift = 16,
			Recovery = 0.6,
		},
		Chair = { -- Broken Chair
			Windup = 0.9, -- reveal -> pickup -> release
			ReleaseAt = 0.9,
			Speed = 120,
			Range = 95,
			Radius = 2.6, -- swept sphere: no tunnelling through thin walls or characters
			AimAssist = 0.35, -- seconds near the end of the windup the aim may still turn
			AimTurnRate = 220, -- deg/s
			Ragdoll = 1.3,
			Knockback = 44,
			Lift = 12,
			Recovery = 0.5,
			Fragments = 7,
		},
		-- Awakened moveset ------------------------------------------------------------------------------
		Firework = { -- FIREWORK FRENZY
			Reveal = 0.6,
			Flee = 0.7,
			FleeDistance = 14,
			Radius = 38, -- centre of the pile, ahead of Kai
			PileDistance = 22,
			Blasts = 5,
			FirstBlastAt = 1.0, -- warning time before the first damaging blast
			BlastGap = 0.42,
			BlastRadius = 15,
			FinalRadius = 34,
			FinalPause = 0.7,
			HitstunPerBlast = 0.35,
			FinalRagdoll = 1.6,
			FinalKnockback = 64,
			FinalLift = 30,
			Recovery = 0.9,
		},
		Marathon = { -- 100-HOUR MARATHON
			Armor = 0.7,
			Swing1At = 0.35,
			Swing2At = 0.55,
			Reach = 8,
			Box = { 12, 7, 12 }, -- wide horizontal arc, flat, forward only
			RollTime = 0.5,
			RollDistance = 15,
			SlamWarning = 0.55,
			SlamRadius = 20,
			SlamKnockback = 70,
			SlamLift = 26,
			SlamRagdoll = 1.7,
			Swing1Stun = 0.5,
			Swing2Ragdoll = 0.6,
			Recovery = 0.8,
		},
		Domain = { -- DANCE DOMAIN
			Prep = 0.55,
			Expansion = 1.0,
			Radius = 36,
			Duration = 2.8, -- the synchronized dance
			FinalBeat = 0.5,
			Knockback = 56,
			Lift = 22,
			Ragdoll = 1.4,
			CcImmunity = 5, -- seconds after release a target cannot be captured again
			MaxCaptured = 8,
			Recovery = 0.7,
		},
		Clip = { -- CHAT, CLIP THAT!
			LungeReach = 6,
			LungeBox = { 7, 7, 7 },
			LungeTime = 0.3,
			MissRecovery = 1.1,
			ComboPunches = 6,
			PunchGap = 0.1,
			SpinAt = 0.35,
			KickAt = 0.5,
			TransitionTime = 0.9,
			WindUp = 0.55,
			ClipTime = 1.5, -- clipping interface up
			CaptureAt = 0.6,
			FinalRagdoll = 2.0,
			FinalKnockback = 60,
			Recovery = 0.9,
			ChatLines = {
				"NAHHHH",
				"CLIP IT",
				"BRO IS DONE",
				"W COMBO",
				"GG",
				"HE'S COOKED",
				"WHAT WAS THAT",
				"AIN'T NO WAY",
			},
		},
		-- accessibility (also settable per player via attributes ReducedShake / ReducedFlashing / ReducedMotion)
		ReducedShake = false,
		ReducedFlashing = false,
		ReducedMotion = false,
		StageLimit = 40, -- max concurrent stage props (speakers, lights) a client builds per awakened Kai
	},

	-- Cuffem ("The Monsta"; in-game parody name lives in Streamer.DisplayName). Every tunable for his kit lives here
	-- (provisional numbers, balance later). All values are preliminary until playtested.
	Cuffem = {
		-- RUNNING MY MOUTH (passive, configurable, disableable with Enabled = false). Not health based, not a meter.
		Passive = {
			Enabled = true,
			StandRange = 14, -- an eligible enemy must be this close
			IdleTime = 2.2, -- seconds near an enemy without Cuffem attacking before he starts talking
			TauntTime = 1.1, -- he cannot act and keeps his guard down (a real hit cancels it)
			Cooldown = 20, -- internal cooldown between provocations
			DamageBonus = 0.15, -- ProvocationDamageBonus: the next offensive ability only
			CounterKnockbackBonus = 0.25, -- his next successful counter knocks back this much further
			BonusDuration = 10, -- unused bonus expires
			MaxTargetsPerProvoke = 1,
		},
		M1 = {
			Damage = { 3, 3, 4, 5 },
			Windup = { 0.09, 0.1, 0.13, 0.2 },
			Recovery = { 0.33, 0.35, 0.42, 0.95 },
			Hitstun = { 0.4, 0.42, 0.5 },
			FinisherRagdoll = 1.2,
			FinisherKnockback = 42,
			Reach = 4.6,
		},
		AwakenedM1 = { -- claw, wide swing, double-handed strike, headbutt/slam (heavier, still not CaseOh slow)
			Damage = { 4, 4, 5, 6 },
			Windup = { 0.12, 0.14, 0.16, 0.24 },
			Recovery = { 0.4, 0.42, 0.48, 1.0 },
			Hitstun = { 0.45, 0.45, 0.52 },
			FinisherRagdoll = 1.4,
			FinisherKnockback = 46,
			Reach = 5.2,
		},
		Awakening = {
			TransformTime = 8.0,
			PopTime = 6.9, -- the monster release
			Phases = { 1.5, 3.0, 5.0, 6.5, 8.0 },
			BlastRadius = 30,
			Scale = { Arms = 1.35, Torso = 1.12 }, -- visual only
			GreenTint = { 0.36, 0.62, 0.28 },
		},
		-- Normal moveset -------------------------------------------------------------------------------
		Gangsta = { -- GANGSTA GANGSTA GANGSTA!  3 + 3 + 4 + 10 = 20
			Step = 0.12,
			Windup = 0.16,
			PunchGaps = { 0.34, 0.34, 0.4 }, -- Gangsta 1 -> 2 -> 3 -> (anticipation) final
			FinalAnticipation = 0.45,
			Reach = 3.2, -- box centre ahead of him; with depth 6 it covers 0.2..6.2 studs so a stepped-in target is still hit
			Box = { 6, 6, 6 },
			Hitstun = { 0.5, 0.5, 0.55 },
			Nudge = 8, -- keeps the victim in range without welding them
			FinalKnockback = 52,
			FinalLift = 16,
			FinalRagdoll = 1.3,
			Recovery = 0.55,
			MissRecovery = 0.45,
		},
		Soundboard = { -- SOUNDBOARD  4 + 4 + 4 + 10 = 22; total per target capped
			Reveal = 0.55,
			Radius = 18, -- the maximum; pulses grow toward it
			PulseRadii = { 9, 12, 15 },
			PulseGap = 0.32,
			Pulses = 3,
			FinalWind = 0.5,
			FinalKnockback = 60,
			FinalLift = 22,
			FinalRagdoll = 1.2,
			PulseHitstun = 0.35,
			DamageCapPerTarget = 22,
			Recovery = 0.7,
			MaxSimultaneousAudio = 2, -- client: nearest boards only
		},
		Consequences = { -- DEAL WITH THE CONSEQUENCES  7 + 5 + 6 + 10 = 28 (retaliation only; the incoming hit is negated)
			Window = 1.5,
			TriggerRange = 12,
			Pause = 0.45, -- the dramatic "...and deal with the consequences"
			FailRecovery = 0.8,
			ChainImmunity = 4,
			GapHook = 0.3,
			GapBody = 0.2,
			GapBody2 = 0.2,
			GapUpper = 0.32,
			UpperKnockback = 54,
			UpperLift = 34,
			UpperRagdoll = 1.4,
			Recovery = 0.6,
		},
		Talking = { -- GANGSTA, I'M TALKING!  grab 6 + headbutt 8 + kick 10 = 24
			Windup = 0.35,
			Dash = 34, -- advancing speed
			DashTime = 0.2,
			GrabReach = 3.4, -- box centre; depth 6 covers ~0.4..6.4 studs ahead of where the dash ends
			GrabSize = { 5, 6, 6 },
			PullTime = 0.25,
			LineTime = 0.7, -- the second "I'M TALKING!" while holding the shoulders
			HeadbuttDelay = 0.15,
			KickDelay = 0.3,
			KickKnockback = 58,
			KickLift = 14,
			KickRagdoll = 1.2,
			MissRecovery = 0.85,
			Recovery = 0.6,
		},
		-- Awakened moveset -----------------------------------------------------------------------------
		River = { -- RIVER MONSTER  8 (emerge uppercut 20 + follow-up slam 15 = 35)
			PuddleTime = 0.5,
			DiveTime = 0.3,
			SwimMax = 2.6, -- steerable seconds
			SwimSpeed = 34,
			MaxTravel = 70, -- hard cap on distance from the dive point
			DetectRange = 6, -- auto-emerge under a valid enemy this close
			MinSwim = 0.5,
			EmergeBox = { 8, 8, 8 },
			EmergeKnockLift = 44,
			EmergeWind = 0.35,
			FollowUpDelay = 0.55,
			SlamSpeed = 100,
			SlamRagdoll = 1.3,
			MissRecovery = 0.9,
			Recovery = 0.6,
			VisibleShell = true, -- ripple + shell always visible: never fully invisible
			Vulnerable = true, -- he can still be hit while swimming (no invulnerability)
		},
		Toxic = { -- TOXIC FART  initial 15 + poison 4/s capped at 20 more (total 35)
			Rumble = 0.55,
			Buildup = 1.0,
			Radius = 25, -- maximum cloud radius (expands from StartRadius)
			StartRadius = 12,
			InitialRadius = 16,
			InitialKnockback = 36,
			InitialHitstun = 0.5,
			Duration = 5,
			TickInterval = 0.5,
			PoisonPerSecond = 4,
			MaxPoisonPerTarget = 20, -- plus the initial 15 = 35 max
			Recovery = 0.7,
			MaxActiveClouds = 3, -- server-wide soft cap; oldest expires early
			PoisonMinHealth = 1, -- poison can never kill below this (non-lethal tick floor)
			OverlapRule = "Highest", -- overlapping clouds do not stack: one poison record per victim
		},
		Papa = { -- SMILE IF YOU THINK PAPA HANDSOME  fear pulse 0 + double strike 30
			Approach = 0.7,
			GlassesRemove = 0.9,
			Reveal = 0.6,
			ConeLength = 22,
			ConeHalfAngleDeg = 40,
			StrikeLength = 14, -- the double-handed shockwave is shorter than the fear cone
			FearTime = 1.2, -- hard cap, never permanent
			StrikeDelay = 0.4,
			StrikeKnockback = 62,
			StrikeLift = 16,
			StrikeRagdoll = 1.2,
			Recovery = 0.9,
		},
		Monsta = { -- GANGSTA OR MONSTA?!  catch 6 + gangsta combo 12 + rampage 17 + final 30 = 65
			CatchReach = 12,
			CatchBox = { 7, 7, 9 },
			LungeSpeed = 70,
			LungeTime = 0.22,
			MissRecovery = 1.0,
			RevertTime = 0.9,
			GangstaGap = 0.32,
			TransformTime = 1.4,
			RampageGap = 0.24,
			FinalWind = 0.9,
			FinalKnockback = 90,
			FinalLift = 30,
			FinalRagdoll = 1.6,
			Recovery = 1.2,
			Watchdog = 14,
		},
		Fear = { MaxPerTarget = 1.2, ImmunityAfter = 4 }, -- reusable status: short, never stackable, then immune
		Poison = { MaxTotalPerTarget = 20 }, -- reusable status cap
		-- Accessibility mirrors Kai's (config default or player attribute)
		Accessibility = { ReducedShake = false, ReducedFlashing = false, ReducedMotion = false },
		StageLimit = 40,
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
		-- 27.5 s cinematic (door, throne room, ship, pyramid summit); the blast is the cut back to him at 26
		Awakening = { TransformTime = 27.5, PopTime = 26 },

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
