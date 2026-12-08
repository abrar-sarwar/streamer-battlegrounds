--!strict
-- CaseOh's procedural R15 clips (his own animation identity). Registered by Clips.luau as "caseoh_<Name>".
-- Temporary authoring format: Studio/local KeyframeSequences, same as every other clip until the Blender pipeline lands.
--
-- Identity: a heavy brawler. Wide planted stance, fists up but shoulders relaxed, a low pelvis, big pelvis sway and
-- footfall dips in locomotion, torso momentum in every swing. Nothing here is Speed's clip slowed down: the base
-- stance, the gaits and every move are authored for this body with their own anticipation / weight transfer /
-- impact / follow-through / recovery.
--
-- Conventions (same as Clips.luau): joints are named by Part1; angles in degrees; +rx swings a limb forward;
-- +ry on the torso/pelvis turns the RIGHT side forward; right arm +rz = out, left arm -rz = out. Foot specs are
-- { footForward (studs from the root), lift (studs), spread (deg), toe (deg) } and are solved with 2-bone IK by mk().
-- Markers (Impact, Grab, Slam, Release...) sit on the exact contact frame.
return function(h: { [string]: any }): { [string]: any }
	local F = h.F
	local mk = h.mk
	local gait = h.gait
	local LIN = h.LIN
	local TAU: number = h.TAU
	local A4 = h.A4

	local MOVEMENT = Enum.AnimationPriority.Movement
	local ACTION = Enum.AnimationPriority.Action

	local sin, cos, pi = math.sin, math.cos, math.pi

	-- ───────────────────────── stance + pose builders ─────────────────────────
	-- CaseOh's neutral fight stance. Wide base, pelvis low, right foot leads, fists up with relaxed elbows.
	-- Head yaw / pitch are derived (see C) so he always looks down-range regardless of torso twist.
	local BASE: { [string]: any } = {
		py = -0.3,
		hip = { 0, 10, 0 },
		R = { 0.75, 0, 12 },
		L = { -0.65, 0, 12 },
		T = { -5, 10, 0 },
		RA = { 26, 0, 20 },
		RAL = { 108, 0, 0 },
		LA = { 44, 0, -16 },
		LAL = { 104, 0, 0 },
	}

	-- Awakened (astronaut survivor) stance: tighter, lower, fists high at the chin, head sunk between the shoulders.
	local AWAKE: { [string]: any } = {
		py = -0.42,
		hip = { 0, 8, 0 },
		R = { 0.55, 0, 10 },
		L = { -0.5, 0, 10 },
		T = { -14, 8, 0 },
		Hp = 14,
		RA = { 60, 0, 10 },
		RAL = { 120, 0, 0 },
		LA = { 64, 0, -8 },
		LAL = { 118, 0, 0 },
	}

	-- Aiming stance for the gun: hips and chest square-ish to the target, right arm straight out.
	local AIM: { [string]: any } = {
		py = -0.4,
		pF = 0.1,
		hip = { 0, 26, 0 },
		R = { 1.0, 0, 14 },
		L = { -0.8, 0, 14 },
		T = { -10, 26, 0 },
		Hp = 4,
		RA = { 88, 0, -4 },
		RAL = { 6, 0, 0 },
		LA = { 62, 0, -14 },
		LAL = { 95, 0, 0 },
	}

	-- Heavy gunner: feet wide, knees bent, right side drawn back and leaning away from the weight of the minigun.
	-- The arms are driven to the gun's grips by IK; these angles are only what they blend from.
	local HEAVY: { [string]: any } = {
		py = -0.55,
		hip = { 0, -14, 0 },
		R = { 1.15, 0, 18 },
		L = { -1.1, 0, 18 },
		T = { 9, -16, 4 },
		Hp = -4,
		RA = { 15, 0, 28 },
		RAL = { 70, 0, 0 },
		LA = { 55, 0, 22 },
		LAL = { 45, 0, 0 },
	}

	-- Merge override tables (later wins).
	local function X(...: { [string]: any }): { [string]: any }
		local out: { [string]: any } = {}
		for _, t in { ... } do
			for k, v in t do
				out[k] = v
			end
		end
		return out
	end

	-- Full pose from BASE + overrides. Head: Hp = pitch, Hr = roll, Hy = extra yaw; yaw auto-counters the twist of
	-- the pelvis + chest so he keeps eyes on the opponent. An explicit H = { rx, ry, rz } wins.
	local function C(over: { [string]: any }?): { [string]: any }
		local spec = X(BASE, over or {})
		if not spec.H then
			local tw: number = spec.T[2] + spec.hip[2]
			spec.H = { spec.Hp or 6, -tw * 0.9 + (spec.Hy or 0), spec.Hr or 0 }
		end
		return mk(spec)
	end

	-- Keyframe from overrides. Pass the raw override table(s) via X() to build off a named stance.
	local function K(t: number, over: { [string]: any }?, marker: string?)
		return F(t, C(over), marker)
	end

	local function clip(len: number, frames: { any }, looped: boolean?, priority: any?)
		return { Length = len, Looped = looped, Priority = priority or A4, Frames = frames }
	end

	-- Sample a periodic function f(p) (p in 0..1) into n+1 linear frames; f(0) must equal f(1).
	local function loop(len: number, n: number, f: (number) -> { [string]: any }): { any }
		local frames = {}
		for i = 0, n do
			local p = i / n
			table.insert(frames, { T = len * p, Pose = C(f(p)), Ease = LIN })
		end
		return frames
	end

	-- ───────────────────────── locomotion ─────────────────────────
	local clips: { [string]: any } = {}

	-- Idle: wide stance, two breaths and one slow weight shift per 4.8 s, one small head check mid-loop.
	clips.FightStance = clip(
		4.8,
		loop(4.8, 24, function(p)
			local ph = TAU * p
			local br = sin(2 * ph) -- breath (period 2.4 s)
			local sh = sin(ph) -- weight shift side to side
			local turn = 0
			if p > 0.55 and p < 0.75 then
				turn = 9 * sin(pi * (p - 0.55) / 0.2) ^ 2
			end
			return {
				py = BASE.py - 0.025 * (1 - cos(2 * ph)) * 0.5 - 0.02 * math.abs(sh),
				px = 0.11 * sh,
				hip = { 0, 10, 2.2 * sh },
				R = { 0.75, 0.0, 12 - 1.2 * sh },
				L = { -0.65, 0.0, 12 + 1.2 * sh },
				T = { -5 + 1.8 * br, 10 + 1.2 * sh, -1.6 * sh },
				Hp = 5 - 1.2 * br,
				Hy = turn,
				Hr = 0.8 * sh,
				RA = { 26 + 2 * br, 0, 20 + 1.6 * br },
				RAL = { 108 - 2 * br, 0, 0 },
				LA = { 44 + 1.5 * br, 0, -16 - 1.4 * br },
				LAL = { 104 - 2 * br, 0, 0 },
			}
		end),
		true,
		MOVEMENT
	)

	-- Tense awakened idle: sunk, compact, fists at the chin, fast tiny shiver layered on slow heavy breathing.
	clips.FightStanceAwakened = clip(
		2.0,
		loop(2.0, 24, function(p)
			local ph = TAU * p
			local br = sin(ph)
			local sv = sin(ph * 8) -- 4 Hz shiver
			local sv2 = sin(ph * 6 + 1.3)
			return X(AWAKE, {
				py = AWAKE.py - 0.02 * (1 - cos(2 * ph)) * 0.5,
				px = 0.02 * sv,
				hip = { 0, 8, 1.2 * br },
				T = { -14 + 1.6 * br, 8 + 0.8 * sv2, 0.8 * sv },
				Hp = 14 - 1.0 * br,
				RA = { 60 + 1.6 * br + 1.0 * sv, 0, 10 + 0.6 * sv2 },
				RAL = { 120 - 1.5 * br + 1.2 * sv2, 0, 0 },
				LA = { 64 + 1.4 * br + 1.0 * sv2, 0, -8 - 0.6 * sv },
				LAL = { 118 - 1.5 * br + 1.2 * sv, 0, 0 },
			})
		end),
		true,
		MOVEMENT
	)

	-- Heavy walk: low centre of gravity, wide waddle, big pelvis roll/sway, deep footfall dip, fists up but loose.
	clips.Walk = clip(
		0.74,
		gait({
			len = 0.74,
			n = 16,
			amp = 33,
			mid = 2,
			kStance = 14,
			kSwing = 52,
			kLoad = 14,
			lean = 3,
			legOut = 9,
			sink = 0.16,
			bob = 0.13,
			hipYaw = 8,
			hipRoll = 9,
			sway = 0.3,
			torsoYaw = 12,
			blade = 4,
			shoulderRoll = 7,
			chestPop = 4,
			shrug = 0.08,
			armMid = 22,
			armSwing = 12,
			armOut = 20,
			armFlare = 4,
			elbowMid = 92,
			elbowAmp = 6,
			headPitch = 4,
			nod = 3,
			headTilt = 4,
			headLook = 0.8,
		}),
		true,
		MOVEMENT
	)

	clips.WalkBack = clip(
		0.82,
		gait({
			len = 0.82,
			n = 14,
			dir = -1,
			amp = 24,
			mid = -2,
			kStance = 18,
			kSwing = 44,
			kLoad = 10,
			lean = -4,
			legOut = 11,
			sink = 0.18,
			bob = 0.09,
			hipYaw = 5,
			hipRoll = 8,
			sway = 0.24,
			blade = 10,
			torsoYaw = 6,
			torsoLean = -3,
			shoulderRoll = 5,
			armMid = 42,
			armSwing = 6,
			armOut = 18,
			elbowMid = 104,
			elbowAmp = 4,
			headPitch = 5,
			nod = 2,
			headLook = 1.0,
		}),
		true,
		MOVEMENT
	)

	-- Strafe gait (own version: heavy sidestep, the trailing leg drags in with a weight dip). side: -1 left, +1 right.
	local LEG_UP, LEG_LOW = 0.95, 0.75
	local function strafe(side: number): { any }
		local frames = {}
		local len, n = 0.7, 14
		for i = 0, n do
			local p = i / n
			local c1, s1 = cos(TAU * p), sin(TAU * p)
			local c2 = cos(2 * TAU * p)
			local legs: { { number } } = {}
			local maxReach = 0
			for idx = 1, 2 do
				local pp = (p + (idx - 1) * 0.5) % 1
				local sw = math.max(0, -sin(TAU * pp))
				local lam = 5 + 18 * cos(TAU * pp)
				local a = 6 + 8 * cos(TAU * pp + 1)
				local k = -(22 + 46 * sw)
				local reach = (LEG_UP * cos(math.rad(a)) + LEG_LOW * cos(math.rad(a + k)))
					* cos(math.rad(lam))
				maxReach = math.max(maxReach, reach)
				legs[idx] = { a, k, lam }
			end
			local pose: { [string]: { number } } = {}
			local py = -(LEG_UP + LEG_LOW - maxReach) - 0.16 + 0.11 * -c2
			pose.LowerTorso = { -3, 10 + 4 * c1, -side * 6 + 7 * s1, 0.22 * s1, py, 0 }
			for idx, name in { "Right", "Left" } do
				local a, k, lam = legs[idx][1], legs[idx][2], legs[idx][3]
				pose[name .. "UpperLeg"] = { a + 3, 0, side * lam }
				pose[name .. "LowerLeg"] = { k, 0, 0 }
				pose[name .. "Foot"] = { -(a + k) * 0.9, 0, -side * lam }
				local bob = (if idx == 1 then s1 else -s1) * 4
				local ra = if idx == 1 then BASE.RA else BASE.LA
				local rl = if idx == 1 then BASE.RAL else BASE.LAL
				pose[name .. "UpperArm"] = { ra[1] + bob, 0, ra[3] }
				pose[name .. "LowerArm"] = { rl[1] - bob * 0.5, 0, 0 }
			end
			pose.UpperTorso = { -5 + 3 * c2, 10 - 4 * c1, side * 3 * s1 }
			pose.Head = { 5 + 3 * c2, -18, -side * 3 }
			table.insert(frames, { T = len * p, Pose = pose, Ease = LIN })
		end
		return frames
	end
	clips.StrafeL = clip(0.7, strafe(-1), true, MOVEMENT)
	clips.StrafeR = clip(0.7, strafe(1), true, MOVEMENT)

	-- Run: heavy sprint. Pounding footfalls (deep pelvis dip), chest and shoulders roll hard, head forward, arms
	-- pumping from big elbows. Momentum reads in the torso, not in the cadence.
	clips.Run = clip(
		0.52,
		gait({
			len = 0.52,
			n = 12,
			amp = 40,
			mid = 6,
			lift = 14,
			kStance = 22,
			kSwing = 88,
			kLoad = 30,
			lean = 16,
			legOut = 7,
			sink = 0.1,
			bob = 0.16,
			hipYaw = 9,
			hipRoll = 8,
			sway = 0.2,
			torsoYaw = 18,
			torsoLean = 10,
			shoulderRoll = 9,
			chestPop = 5,
			shrug = 0.1,
			armMid = 10,
			armSwing = 62,
			armOut = 10,
			elbowMid = 82,
			elbowAmp = 14,
			headPitch = 20,
			nod = 4,
			headTilt = 5,
			headLook = 0.9,
		}),
		true,
		MOVEMENT
	)

	-- Heavy landing: crash into a deep squat with the belly weight, arms thrown out for balance, rebound, settle.
	clips.Land = clip(0.35, {
		K(0, {
			py = 0.08,
			R = { 0.7, 0, 8 },
			L = { -0.6, 0, 8 },
			RA = { 30, 0, 40 },
			LA = { 30, 0, -40 },
		}),
		K(0.07, {
			py = -0.85,
			pF = 0.1,
			hip = { -10, 0, 0 },
			T = { -22, 0, 0 },
			Hp = 16,
			R = { 0.8, 0, 16 },
			L = { -0.6, 0, 16 },
			RA = { 40, 0, 52 },
			RAL = { 50, 0, 0 },
			LA = { 40, 0, -52 },
			LAL = { 50, 0, 0 },
		}, "Impact"),
		K(0.15, {
			py = -0.95,
			hip = { -12, 4, 0 },
			T = { -26, 4, 0 },
			Hp = 18,
			RA = { 34, 0, 48 },
			LA = { 34, 0, -48 },
		}),
		K(0.26, { py = -0.45, T = { -10, 8, 0 }, RA = { 30, 0, 26 }, LA = { 46, 0, -18 } }),
		K(0.35, nil),
	}, false, ACTION)

	-- ───────────────────────── combat basics ─────────────────────────
	-- M1 1: heavy right body punch. Rock back onto the rear leg, then the whole pelvis drives the fist low into the gut.
	clips.M1_1 = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.07, {
			pF = -0.18,
			py = -0.42,
			hip = { 0, -16, 0 },
			R = { 0.55, 0, 13 },
			L = { -0.85, 0, 13 },
			T = { -2, -20, 0 },
			Hp = 8,
			RA = { -22, 0, 16 },
			RAL = { 100, 0, 0 },
			LA = { 50, 0, -14 },
			LAL = { 100, 0, 0 },
		}),
		K(0.16, {
			pF = 0.5,
			py = -0.56,
			hip = { -6, 38, 0 },
			R = { 1.5, 0, 13 },
			L = { -0.75, 0, 13 },
			T = { -16, 38, 0 },
			Hp = 14,
			RA = { 64, 0, -4 },
			RAL = { 8, 0, 0 },
			LA = { 52, 0, -10 },
			LAL = { 105, 0, 0 },
		}, "Impact"),
		K(0.27, {
			pF = 0.62,
			py = -0.6,
			hip = { -8, 40, 0 },
			R = { 1.55, 0, 13 },
			L = { -0.7, 0, 13 },
			T = { -20, 40, 0 },
			Hp = 16,
			RA = { 68, 0, -4 },
			RAL = { 6, 0, 0 },
			LA = { 52, 0, -10 },
			LAL = { 105, 0, 0 },
		}),
		K(0.39, {
			pF = 0.25,
			py = -0.42,
			hip = { 0, 22, 0 },
			T = { -9, 22, 0 },
			RA = { 42, 0, 12 },
			RAL = { 62, 0, 0 },
		}),
		K(0.5, nil, "End"),
	})

	-- M1 2: left hook. Load onto the right leg, elbow out wide, then pivot and whip the torso through the hook.
	clips.M1_2 = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.07, {
			pF = -0.1,
			py = -0.46,
			hip = { 0, 26, 0 },
			R = { 0.85, 0, 12 },
			L = { -0.7, 0, 14 },
			T = { -3, 28, 0 },
			Hp = 8,
			RA = { 52, 0, 8 },
			RAL = { 120, 0, 0 },
			LA = { 25, 0, -68 },
			LAL = { 96, 0, 0 },
		}),
		K(0.16, {
			pF = 0.38,
			py = -0.5,
			hip = { -4, -34, 0 },
			R = { 0.6, 0, 12 },
			L = { 0.9, 0, 14 },
			T = { -8, -38, 4 },
			Hp = 8,
			RA = { 56, 0, 4 },
			RAL = { 124, 0, 0 },
			LA = { 84, 0, 22 },
			LAL = { 78, 0, 0 },
		}, "Impact"),
		K(0.27, {
			pF = 0.44,
			py = -0.52,
			hip = { -4, -38, 0 },
			R = { 0.5, 0, 12 },
			L = { 0.95, 0, 14 },
			T = { -10, -42, 4 },
			Hp = 10,
			RA = { 56, 0, 4 },
			RAL = { 124, 0, 0 },
			LA = { 80, 0, 26 },
			LAL = { 74, 0, 0 },
		}),
		K(0.39, {
			pF = 0.15,
			py = -0.4,
			hip = { 0, -6, 0 },
			T = { -6, -8, 0 },
			LA = { 50, 0, -8 },
			LAL = { 100, 0, 0 },
		}),
		K(0.5, nil, "End"),
	})

	-- M1 3: close-range body strike. Sink under the target, then explode up and in with the forearm and shoulder.
	clips.M1_3 = clip(0.55, {
		K(0, nil, "Windup"),
		K(0.09, {
			pF = 0.1,
			py = -0.68,
			hip = { -8, -6, 0 },
			R = { 0.9, 0, 14 },
			L = { -0.55, 0, 14 },
			T = { -20, -12, 0 },
			Hp = 14,
			RA = { 28, 0, -14 },
			RAL = { 128, 0, 0 },
			LA = { 52, 0, -18 },
			LAL = { 108, 0, 0 },
		}),
		K(0.2, {
			pF = 0.58,
			py = -0.36,
			hip = { -6, 30, 0 },
			R = { 1.25, 0, 13 },
			L = { -0.35, 0, 13 },
			T = { -22, 36, 0 },
			Hp = 12,
			RA = { 58, 0, -20 },
			RAL = { 46, 0, 0 },
			LA = { 54, 0, -14 },
			LAL = { 110, 0, 0 },
		}, "Impact"),
		K(0.31, {
			pF = 0.66,
			py = -0.4,
			hip = { -8, 32, 0 },
			R = { 1.3, 0, 13 },
			L = { -0.3, 0, 13 },
			T = { -26, 40, 0 },
			Hp = 14,
			RA = { 62, 0, -20 },
			RAL = { 44, 0, 0 },
		}),
		K(
			0.43,
			{ pF = 0.25, py = -0.44, T = { -12, 20, 0 }, RA = { 40, 0, 6 }, RAL = { 80, 0, 0 } }
		),
		K(0.55, nil, "End"),
	})

	-- M1 4: heavy two-handed finisher. Rise and arch back with both fists overhead, hang, then fall forward onto the
	-- target with the whole bodyweight and sag heavily in recovery (a big, punishable swing).
	clips.M1_4 = clip(1.15, {
		K(0, nil, "Windup"),
		K(0.14, {
			pF = -0.25,
			py = -0.18,
			hip = { 6, 0, 0 },
			R = { 0.55, 0, 12 },
			L = { -0.7, 0, 12 },
			T = { 10, 0, 0 },
			Hp = -10,
			RA = { 150, 0, 8 },
			RAL = { 40, 0, 0 },
			LA = { 150, 0, -8 },
			LAL = { 40, 0, 0 },
		}),
		K(0.24, {
			pF = -0.34,
			py = -0.12,
			hip = { 8, 0, 0 },
			R = { 0.5, 0, 13 },
			L = { -0.75, 0, 13 },
			T = { 15, 0, 0 },
			Hp = -14,
			RA = { 172, 0, 6 },
			RAL = { 32, 0, 0 },
			LA = { 172, 0, -6 },
			LAL = { 32, 0, 0 },
		}),
		K(0.3, {
			pF = 0.68,
			py = -0.88,
			hip = { -16, 0, 0 },
			R = { 1.5, 0, 12 },
			L = { -0.35, 0, 13 },
			T = { -40, 0, 0 },
			Hp = 20,
			RA = { 44, 0, 5 },
			RAL = { 12, 0, 0 },
			LA = { 44, 0, -5 },
			LAL = { 12, 0, 0 },
		}, "Impact"),
		K(0.45, {
			pF = 0.72,
			py = -0.95,
			hip = { -18, 0, 0 },
			R = { 1.55, 0, 12 },
			L = { -0.3, 0, 13 },
			T = { -44, 0, 0 },
			Hp = 22,
			RA = { 40, 0, 8 },
			RAL = { 14, 0, 0 },
			LA = { 40, 0, -8 },
			LAL = { 14, 0, 0 },
		}),
		K(0.72, {
			pF = 0.4,
			py = -0.78,
			hip = { -12, 6, 0 },
			T = { -28, 6, 0 },
			Hp = 16,
			RA = { 28, 0, 22 },
			RAL = { 40, 0, 0 },
			LA = { 30, 0, -22 },
			LAL = { 40, 0, 0 },
		}, "Recovery"),
		K(
			0.95,
			{ pF = 0.15, py = -0.5, T = { -14, 8, 0 }, RA = { 34, 0, 20 }, RAL = { 80, 0, 0 } }
		),
		K(1.15, nil, "End"),
	})

	-- Uppercut: drop into a deep crouch with the fist loaded low, then drive off the legs through the chin.
	clips.Uppercut = clip(0.85, {
		K(0, nil, "Windup"),
		K(0.14, {
			pF = -0.05,
			py = -1.0,
			hip = { -6, -10, 0 },
			R = { 0.9, 0, 14 },
			L = { -0.55, 0, 14 },
			T = { -16, -16, 0 },
			Hp = 14,
			RA = { -18, 0, 8 },
			RAL = { 42, 0, 0 },
			LA = { 54, 0, -14 },
			LAL = { 112, 0, 0 },
		}),
		K(0.22, {
			pF = 0.42,
			py = 0.0,
			hip = { 4, 34, 0 },
			R = { 1.0, 0, 8 },
			L = { -0.7, 0.05, 8 },
			T = { 8, 32, 0 },
			Hp = -10,
			RA = { 152, 0, -6 },
			RAL = { 14, 0, 0 },
			LA = { 56, 0, -10 },
			LAL = { 112, 0, 0 },
		}, "Impact"),
		K(0.32, {
			pF = 0.45,
			py = 0.02,
			hip = { 5, 36, 0 },
			R = { 1.05, 0, 8 },
			L = { -0.6, 0.15, 8 },
			T = { 10, 34, 0 },
			Hp = -12,
			RA = { 160, 0, -6 },
			RAL = { 10, 0, 0 },
		}),
		K(0.5, {
			pF = 0.2,
			py = -0.5,
			T = { -10, 20, 0 },
			Hp = 12,
			RA = { 90, 0, 8 },
			RAL = { 50, 0, 0 },
		}),
		K(0.85, nil, "End"),
	})

	-- Downslam (airborne M1): both fists hoisted overhead with the legs tucked, then the whole body folds down.
	clips.Downslam = clip(0.85, {
		K(0, nil, "Windup"),
		K(0.14, {
			py = 0.15,
			R = { 0.5, 0.5, 10 },
			L = { -0.5, 0.35, 10 },
			T = { 12, 0, 0 },
			Hp = -8,
			RA = { 160, 0, 10 },
			RAL = { 35, 0, 0 },
			LA = { 160, 0, -10 },
			LAL = { 35, 0, 0 },
		}),
		K(0.22, {
			pF = 0.55,
			py = -0.15,
			hip = { -20, 0, 0 },
			R = { 1.1, 0.1, 12 },
			L = { 0.1, 0.0, 12 },
			T = { -42, 0, 0 },
			Hp = 22,
			RA = { 50, 0, 4 },
			RAL = { 10, 0, 0 },
			LA = { 50, 0, -4 },
			LAL = { 10, 0, 0 },
		}, "Impact"),
		K(0.34, {
			pF = 0.6,
			py = -0.8,
			hip = { -18, 0, 0 },
			R = { 1.2, 0, 14 },
			L = { 0.0, 0, 14 },
			T = { -38, 0, 0 },
			Hp = 20,
			RA = { 46, 0, 6 },
			RAL = { 14, 0, 0 },
			LA = { 46, 0, -6 },
			LAL = { 14, 0, 0 },
		}),
		K(0.58, {
			pF = 0.25,
			py = -0.62,
			T = { -22, 6, 0 },
			RA = { 34, 0, 18 },
			RAL = { 60, 0, 0 },
			LA = { 36, 0, -18 },
		}),
		K(0.85, nil, "End"),
	})

	-- Block: braced wide, forearms up in front of the face, chin tucked, slow tense breathing. Same priority as Speed's.
	clips.Block = clip(
		0.9,
		loop(0.9, 6, function(p)
			local b = sin(TAU * p)
			return {
				py = -0.55 - 0.03 * (1 - cos(TAU * p * 2)) * 0.5,
				pF = 0.05,
				hip = { 0, 6, 0.8 * b },
				R = { 0.7, 0, 15 },
				L = { -0.6, 0, 15 },
				T = { -14 - 1.2 * b, 6, 0.6 * b },
				Hp = 16 + 1 * b,
				RA = { 64 + 2 * b, 0, -14 },
				RAL = { 118 - 3 * b, 0, 0 },
				LA = { 64 - 2 * b, 0, 14 },
				LAL = { 118 + 3 * b, 0, 0 },
			}
		end),
		true,
		ACTION
	)

	-- Dashes. Forward: coiled launch, a long glide with arms trailing as the speed bleeds off, then a heavy skid.
	clips.DashF = clip(0.9, {
		K(0, nil, "Windup"),
		K(0.06, {
			pF = 0.7,
			py = -0.55,
			hip = { -26, 0, 0 },
			R = { 1.7, 0.45, 8 },
			L = { -1.6, 0.25, 8 },
			T = { -18, 0, 0 },
			Hp = 20,
			RA = { -50, 0, 22 },
			RAL = { 40, 0, 0 },
			LA = { -50, 0, -22 },
			LAL = { 40, 0, 0 },
		}),
		K(0.3, {
			pF = 0.7,
			py = -0.5,
			hip = { -24, 0, 0 },
			R = { 1.6, 0.5, 8 },
			L = { -1.5, 0.3, 8 },
			T = { -18, 0, 0 },
			Hp = 20,
			RA = { -56, 0, 26 },
			RAL = { 35, 0, 0 },
			LA = { -56, 0, -26 },
			LAL = { 35, 0, 0 },
		}),
		K(0.55, {
			pF = 0.4,
			py = -0.6,
			hip = { -14, 0, 0 },
			R = { 1.35, 0, 13 },
			L = { -0.2, 0, 13 },
			T = { -10, 0, 0 },
			Hp = 12,
			RA = { 30, 0, 50 },
			RAL = { 40, 0, 0 },
			LA = { 30, 0, -50 },
			LAL = { 40, 0, 0 },
		}, "Recovery"),
		K(0.9, nil, "End"),
	})

	-- Back / side dashes: short heavy hops with the guard kept up, landing with a squat.
	clips.DashB = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.07, {
			pF = -0.5,
			py = -0.2,
			hip = { 9, 0, 0 },
			R = { 0.0, 0.4, 10 },
			L = { -1.4, 0.3, 10 },
			T = { 8, 6, 0 },
			Hp = -4,
			RA = { 70, 0, 14 },
			RAL = { 112, 0, 0 },
			LA = { 70, 0, -14 },
			LAL = { 112, 0, 0 },
		}),
		K(0.26, {
			pF = -0.5,
			py = -0.2,
			hip = { 9, 0, 0 },
			R = { 0.0, 0.3, 10 },
			L = { -1.4, 0.2, 10 },
			T = { 8, 6, 0 },
			Hp = -4,
		}),
		K(0.34, {
			pF = -0.2,
			py = -0.62,
			hip = { -8, 0, 0 },
			T = { -16, 8, 0 },
			RA = { 58, 0, 16 },
			LA = { 58, 0, -16 },
		}),
		K(0.5, nil, "End"),
	})

	local function sideDash(dir: number) -- dir: +1 right, -1 left
		local lead = { 0.55, 0.5, 26 }
		local trail = { -0.45, 0.25, -10 }
		local over = {
			px = dir * 0.6,
			py = -0.45,
			hip = { 0, 4, -dir * 8 },
			R = if dir > 0 then lead else trail,
			L = if dir > 0 then trail else lead,
			T = { -10, 4, dir * 8 },
			Hp = 10,
			Hr = -dir * 6,
			RA = { 50, 0, 16 + dir * 14 },
			LA = { 50, 0, -16 + dir * 14 },
		}
		return clip(0.5, {
			K(0, nil, "Windup"),
			K(0.07, over),
			K(0.26, X(over, { px = dir * 0.5 })),
			K(0.36, { px = dir * 0.15, py = -0.62, T = { -14, 6, dir * 3 }, Hp = 12 }),
			K(0.5, nil, "End"),
		})
	end
	clips.DashL = sideDash(-1)
	clips.DashR = sideDash(1)

	-- Hit reactions (Action priority like the shared ones). Flinch: the belly and torso absorb the blow and rebound.
	clips.Flinch = clip(0.5, {
		K(0, nil),
		K(0.06, {
			pF = -0.22,
			py = -0.42,
			hip = { 8, 6, 0 },
			R = { 0.4, 0, 13 },
			L = { -0.95, 0, 13 },
			T = { 16, 8, 0 },
			Hp = -12,
			RA = { 28, 0, 42 },
			RAL = { 62, 0, 0 },
			LA = { 28, 0, -42 },
			LAL = { 62, 0, 0 },
		}),
		K(0.18, {
			pF = -0.12,
			py = -0.44,
			hip = { 5, 8, 0 },
			T = { 8, 10, 0 },
			Hp = -2,
			RA = { 34, 0, 32 },
			RAL = { 76, 0, 0 },
			LA = { 34, 0, -32 },
			LAL = { 76, 0, 0 },
		}),
		K(0.3, { pF = 0.06, py = -0.36, T = { -10, 10, 0 }, Hp = 10 }),
		K(0.5, nil),
	}, false, ACTION)

	-- Stagger: guard-broken. Knocked back a step, windmilling arms, buckled, hands on the thighs gasping, then rise.
	clips.Stagger = clip(1.3, {
		K(0, nil),
		K(0.1, {
			pF = -0.5,
			py = -0.55,
			hip = { 12, 0, 6 },
			R = { 0.0, 0.1, 14 },
			L = { -1.15, 0.1, 14 },
			T = { 28, 0, 12 },
			Hp = -16,
			RA = { 70, 0, 56 },
			RAL = { 36, 0, 0 },
			LA = { 40, 0, -56 },
			LAL = { 36, 0, 0 },
		}),
		K(0.38, {
			pF = -0.75,
			py = -0.5,
			hip = { 8, 0, -6 },
			R = { -0.75, 0.25, 12 },
			L = { -1.3, 0, 12 },
			T = { 18, 0, -12 },
			Hp = -6,
			RA = { 40, 0, 50 },
			RAL = { 40, 0, 0 },
			LA = { 76, 0, -50 },
			LAL = { 36, 0, 0 },
		}),
		K(0.72, {
			pF = -0.1,
			py = -0.8,
			hip = { -10, 0, 0 },
			R = { 0.55, 0, 14 },
			L = { -0.7, 0, 14 },
			T = { -26, 0, 0 },
			Hp = 18,
			RA = { 38, 0, 12 },
			RAL = { 32, 0, 0 },
			LA = { 38, 0, -12 },
			LAL = { 32, 0, 0 },
		}),
		K(0.98, { py = -0.74, pF = 0, T = { -22, 4, 0 }, Hp = 16 }),
		K(1.3, nil),
	}, false, ACTION)

	-- GetUp: ragdoll recovery. On hands and one knee, press up with a grunt, then rise heavy.
	clips.GetUp = clip(1.2, {
		K(0, {
			pF = 0.3,
			py = -1.25,
			hip = { -20, 0, 0 },
			R = { 0.95, 0, 16 },
			L = { -0.4, 0, 16 },
			T = { -46, 0, 0 },
			Hp = 20,
			RA = { 78, 0, 14 },
			RAL = { 10, 0, 0 },
			LA = { 78, 0, -14 },
			LAL = { 10, 0, 0 },
		}),
		K(0.3, {
			pF = 0.3,
			py = -1.15,
			hip = { -22, 0, 0 },
			T = { -50, 0, 0 },
			Hp = 12,
			RA = { 84, 0, 16 },
			RAL = { 4, 0, 0 },
			LA = { 84, 0, -16 },
			LAL = { 4, 0, 0 },
		}),
		K(0.62, {
			pF = 0.15,
			py = -0.85,
			hip = { -14, 0, 0 },
			R = { 0.9, 0, 15 },
			L = { -0.55, 0, 15 },
			T = { -34, 0, 0 },
			Hp = 12,
			RA = { 52, 0, 20 },
			RAL = { 30, 0, 0 },
			LA = { 60, 0, -20 },
			LAL = { 30, 0, 0 },
		}, "Recovery"),
		K(0.92, { py = -0.5, T = { -14, 6, 0 }, RA = { 34, 0, 22 }, RAL = { 70, 0, 0 } }),
		K(1.2, nil, "End"),
	})

	-- ───────────────────────── base moveset ─────────────────────────
	-- Earthquake: plant the left foot and sink, the right foot climbs slowly, hang at the top, then the stomp lands
	-- exactly at 0.9 s with the full weight dropping through it.
	clips.EarthquakeStomp = clip(1.0, {
		K(0, nil, "Windup"),
		K(0.16, { -- coil: deep sink, arms swept back
			py = -0.7,
			hip = { -8, 0, 0 },
			R = { 0.6, 0, 12 },
			L = { -0.5, 0, 12 },
			T = { -14, 0, 0 },
			Hp = 10,
			RA = { -50, 0, 22 },
			RAL = { 30, 0, 0 },
			LA = { -50, 0, -22 },
			LAL = { 30, 0, 0 },
		}),
		K(0.3, { -- airborne apex: knees tucked, fists raised overhead
			py = 1.4,
			hip = { 0, 0, 0 },
			R = { 0.3, 1.5, 10 },
			L = { -0.2, 1.3, 10 },
			T = { 6, 0, 0 },
			Hp = -8,
			RA = { 150, 0, 14 },
			RAL = { 20, 0, 0 },
			LA = { 150, 0, -14 },
			LAL = { 20, 0, 0 },
		}),
		K(0.45, { -- slam: legs plant wide, whole body drops through both fists
			py = -0.85,
			pF = 0.1,
			hip = { -12, 0, 0 },
			R = { 0.9, 0, 18 },
			L = { -0.6, 0, 18 },
			T = { -32, 0, 0 },
			Hp = 18,
			RA = { 20, 0, 18 },
			RAL = { 20, 0, 0 },
			LA = { 20, 0, -18 },
			LAL = { 20, 0, 0 },
		}, "Impact"),
		K(0.6, {
			py = -0.9,
			pF = 0.1,
			hip = { -10, 0, 0 },
			R = { 0.9, 0, 18 },
			L = { -0.6, 0, 18 },
			T = { -28, 0, 0 },
			Hp = 16,
			RA = { 24, 0, 22 },
			LA = { 24, 0, -22 },
		}),
		K(
			0.8,
			{ py = -0.45, T = { -14, 0, 0 }, Hp = 8, RA = { 30, 0, 22 }, LA = { 34, 0, -22 } },
			"Recovery"
		),
		K(1.0, nil, "End"),
	})

	-- You Are Banned: quick one-handed reach (Grab at 0.28), the miss is a lunging stumble, the hold is a straining pull.
	local REACH_END = {
		pF = 0.55,
		py = -0.5,
		hip = { -4, 34, 0 },
		R = { 1.4, 0, 13 },
		L = { -0.7, 0, 13 },
		T = { -16, 32, 0 },
		Hp = 8,
		RA = { 88, 0, -4 },
		RAL = { 6, 0, 0 },
		LA = { 50, 0, -14 },
		LAL = { 104, 0, 0 },
	}
	clips.BannedReach = clip(0.28, {
		K(0, nil, "Windup"),
		K(0.09, {
			pF = -0.12,
			py = -0.42,
			hip = { 0, -8, 0 },
			R = { 0.6, 0, 13 },
			L = { -0.8, 0, 13 },
			T = { -4, -16, 0 },
			RA = { 30, 0, 24 },
			RAL = { 100, 0, 0 },
		}),
		K(0.28, REACH_END, "Grab"),
	})

	clips.BannedMiss = clip(1.0, {
		K(0, REACH_END),
		K(0.18, {
			pF = 0.95,
			py = -0.72,
			hip = { -14, 30, 0 },
			R = { 1.8, 0, 13 },
			L = { -0.4, 0, 13 },
			T = { -34, 30, 0 },
			Hp = 20,
			RA = { 108, 0, -22 },
			RAL = { 14, 0, 0 },
			LA = { 70, 0, 40 },
			LAL = { 40, 0, 0 },
		}),
		K(0.44, {
			pF = 1.15,
			py = -0.62,
			hip = { -12, -10, 4 },
			R = { 1.9, 0, 13 },
			L = { 1.0, 0.1, 13 },
			T = { -38, -12, 4 },
			Hp = 22,
			RA = { 60, 0, 56 },
			RAL = { 30, 0, 0 },
			LA = { 100, 0, -44 },
			LAL = { 20, 0, 0 },
		}),
		K(0.72, {
			pF = 0.5,
			py = -0.82,
			hip = { -10, 4, 0 },
			R = { 1.2, 0, 15 },
			L = { 0.4, 0, 15 },
			T = { -30, 4, 0 },
			Hp = 18,
			RA = { 30, 0, 14 },
			RAL = { 30, 0, 0 },
			LA = { 30, 0, -14 },
			LAL = { 30, 0, 0 },
		}, "Recovery"),
		K(1.0, nil, "End"),
	})

	clips.BannedHold = clip(
		1.2,
		loop(1.2, 6, function(p)
			local ph = TAU * p
			local pull = 0.5 - 0.5 * cos(ph) -- slow haul in, ease out
			local shake = sin(ph * 3)
			return {
				pF = 0.15 - 0.2 * pull,
				py = -0.5 - 0.04 * pull,
				hip = { 0, 22, 0 },
				R = { 1.15, 0, 13 },
				L = { -0.8, 0, 13 },
				T = { -8 + 5 * pull, 20, 0.8 * shake },
				Hp = 8,
				RA = { 88 + 2 * shake, 0, -8 },
				RAL = { 32 + 14 * pull, 0, 0 },
				LA = { 52, 0, -14 },
				LAL = { 104, 0, 0 },
			}
		end),
		true
	)

	-- Hold -> Lift -> Slam / Throw all share the grip pose so they chain without a pop.
	local GRIP = {
		pF = 0.0,
		py = -0.54,
		hip = { 0, 22, 0 },
		R = { 1.15, 0, 13 },
		L = { -0.8, 0, 13 },
		T = { -3, 20, 0 },
		Hp = 8,
		RA = { 88, 0, -8 },
		RAL = { 46, 0, 0 },
		LA = { 52, 0, -14 },
		LAL = { 104, 0, 0 },
	}
	local OVERHEAD = {
		pF = -0.2,
		py = -0.2,
		hip = { 6, 6, 0 },
		R = { 0.6, 0, 12 },
		L = { -0.7, 0, 12 },
		T = { 13, 4, 0 },
		Hp = -10,
		RA = { 168, 0, 8 },
		RAL = { 24, 0, 0 },
		LA = { 164, 0, -8 },
		LAL = { 28, 0, 0 },
	}

	clips.BannedLift = clip(0.55, {
		K(0, GRIP),
		K(
			0.14,
			X(GRIP, {
				py = -0.74,
				pF = -0.05,
				T = { -14, 14, 0 },
				Hp = 14,
				RA = { 70, 0, 4 },
				RAL = { 70, 0, 0 },
			})
		),
		K(
			0.38,
			X(OVERHEAD, { py = -0.1, T = { 10, 6, 0 }, RA = { 140, 0, 6 }, RAL = { 30, 0, 0 } })
		),
		K(0.55, OVERHEAD, "Recovery"),
	})

	clips.BannedSlam = clip(0.55, {
		K(0, OVERHEAD),
		K(0.1, X(OVERHEAD, { pF = -0.34, T = { 18, 4, 0 }, Hp = -14, RA = { 176, 0, 8 } })),
		K(0.3, {
			pF = 0.35,
			py = -0.5,
			hip = { -12, 4, 0 },
			R = { 1.2, 0, 13 },
			L = { -0.4, 0, 13 },
			T = { -22, 4, 0 },
			Hp = 12,
			RA = { 96, 0, 6 },
			RAL = { 16, 0, 0 },
			LA = { 96, 0, -6 },
			LAL = { 16, 0, 0 },
		}),
		K(0.45, {
			pF = 0.62,
			py = -0.86,
			hip = { -18, 4, 0 },
			R = { 1.5, 0, 13 },
			L = { -0.3, 0, 13 },
			T = { -44, 4, 0 },
			Hp = 22,
			RA = { 36, 0, 8 },
			RAL = { 10, 0, 0 },
			LA = { 36, 0, -8 },
			LAL = { 10, 0, 0 },
		}, "Slam"),
		K(0.55, {
			pF = 0.6,
			py = -0.9,
			hip = { -18, 4, 0 },
			T = { -46, 4, 0 },
			Hp = 24,
			RA = { 30, 0, 10 },
			RAL = { 12, 0, 0 },
			LA = { 30, 0, -10 },
			LAL = { 12, 0, 0 },
		}),
	})

	clips.BannedThrow = clip(0.5, {
		K(0, GRIP),
		K(
			0.13,
			X(GRIP, {
				pF = -0.22,
				py = -0.62,
				hip = { 4, 14, 0 },
				T = { 8, 10, 0 },
				Hp = -4,
				RA = { 60, 0, 22 },
				RAL = { 100, 0, 0 },
				LA = { 60, 0, -22 },
				LAL = { 100, 0, 0 },
			})
		),
		K(0.28, {
			pF = 0.62,
			py = -0.5,
			hip = { -14, 8, 0 },
			R = { 1.5, 0, 13 },
			L = { -0.3, 0, 13 },
			T = { -30, 6, 0 },
			Hp = 14,
			RA = { 98, 0, 10 },
			RAL = { 4, 0, 0 },
			LA = { 98, 0, -10 },
			LAL = { 4, 0, 0 },
		}, "Release"),
		K(0.5, {
			pF = 0.35,
			py = -0.5,
			T = { -16, 8, 0 },
			RA = { 56, 0, 18 },
			RAL = { 40, 0, 0 },
			LA = { 56, 0, -18 },
			LAL = { 40, 0, 0 },
		}, "Recovery"),
	})

	-- Lego Brick: a braced crouch, then a full-body rotation into one huge punch (Impact 0.55), or a spent slump on fail.
	local LEGO = {
		py = -0.62,
		hip = { 0, 6, 0 },
		R = { 0.75, 0, 16 },
		L = { -0.6, 0, 16 },
		T = { -20, 6, 0 },
		Hp = 24,
		RA = { 88, 0, -8 },
		RAL = { 130, 0, 0 },
		LA = { 92, 0, 8 },
		LAL = { 128, 0, 0 },
	}
	clips.LegoStance = clip(
		1.0,
		loop(1.0, 8, function(p)
			local ph = TAU * p
			local b = sin(ph)
			local tr = sin(ph * 5)
			return X(LEGO, {
				py = LEGO.py - 0.02 * (1 - cos(ph * 2)) * 0.5,
				T = { -20 - 1.2 * b, 6, 0.4 * tr },
				Hp = 24 + 1.0 * b,
				RA = { 88 + 1.0 * tr, 0, -8 },
				LA = { 92 - 1.0 * tr, 0, 8 },
			})
		end),
		true
	)

	clips.LegoPunch = clip(0.9, {
		K(0, LEGO, "Windup"),
		K(0.2, {
			pF = -0.3,
			py = -0.76,
			hip = { 0, -36, 0 },
			R = { 0.5, 0, 17 },
			L = { -0.85, 0, 17 },
			T = { -18, -52, 0 },
			Hp = 22,
			RA = { -40, 0, 28 },
			RAL = { 72, 0, 0 },
			LA = { 74, 0, -6 },
			LAL = { 96, 0, 0 },
		}),
		K(0.4, {
			pF = -0.36,
			py = -0.82,
			hip = { 0, -48, 0 },
			R = { 0.45, 0, 17 },
			L = { -0.9, 0, 17 },
			T = { -16, -66, 0 },
			Hp = 22,
			RA = { -52, 0, 32 },
			RAL = { 74, 0, 0 },
			LA = { 78, 0, -6 },
			LAL = { 96, 0, 0 },
		}, "ChargeStart"),
		K(0.55, {
			pF = 0.82,
			py = -0.62,
			hip = { -8, 52, 0 },
			R = { 1.75, 0, 15 },
			L = { -0.8, 0, 15 },
			T = { -22, 72, 0 },
			Hp = 14,
			RA = { 82, 0, -4 },
			RAL = { 0, 0, 0 },
			LA = { 40, 0, -14 },
			LAL = { 110, 0, 0 },
		}, "Impact"),
		K(0.68, {
			pF = 0.95,
			py = -0.68,
			hip = { -10, 56, 0 },
			R = { 1.85, 0, 15 },
			L = { -0.75, 0, 15 },
			T = { -26, 78, 0 },
			Hp = 16,
			RA = { 86, 0, -4 },
			RAL = { 0, 0, 0 },
		}),
		K(0.8, {
			pF = 0.5,
			py = -0.55,
			hip = { 0, 30, 0 },
			T = { -14, 34, 0 },
			RA = { 60, 0, 8 },
			RAL = { 40, 0, 0 },
		}),
		K(0.9, nil, "End"),
	})

	clips.LegoFail = clip(0.85, {
		K(0, LEGO),
		K(0.18, {
			py = -0.5,
			T = { -26, 4, 0 },
			Hp = 20,
			RA = { 30, 0, 26 },
			RAL = { 60, 0, 0 },
			LA = { 30, 0, -26 },
			LAL = { 60, 0, 0 },
		}),
		K(0.45, {
			py = -0.5,
			T = { -22, 6, 0 },
			Hp = 16,
			RA = { 18, 0, 30 },
			RAL = { 46, 0, 0 },
			LA = { 22, 0, -30 },
			LAL = { 46, 0, 0 },
		}, "Recovery"),
		K(0.85, nil, "End"),
	})

	-- Perfect Impact. Charge: plant wide, sink, rotate the shoulders away and haul the dominant fist back until the
	-- whole torso is a coiled spring. The clip ends on the held coil (PerfectChargeHold loops it with a faint tremor).
	local COIL = {
		pF = -0.28,
		py = -0.66,
		hip = { 0, -38, 0 },
		R = { 0.35, 0, 17 },
		L = { -0.95, 0, 17 },
		T = { -16, -64, 0 },
		Hp = 18,
		RA = { -58, 0, 30 },
		RAL = { 78, 0, 0 },
		LA = { 76, 0, -8 },
		LAL = { 98, 0, 0 },
	}
	clips.PerfectCharge = clip(1.0, {
		K(0, nil, "Windup"),
		K(0.3, {
			pF = -0.1,
			py = -0.58,
			hip = { 0, -12, 0 },
			R = { 0.55, 0, 16 },
			L = { -0.85, 0, 16 },
			T = { -10, -24, 0 },
			Hp = 12,
			RA = { 10, 0, 22 },
			RAL = { 100, 0, 0 },
		}),
		K(0.62, X(COIL, { T = { -14, -50, 0 }, hip = { 0, -28, 0 }, RA = { -40, 0, 28 } })),
		K(0.85, X(COIL, { T = { -16, -60, 0 }, hip = { 0, -34, 0 } }), "PerfectWindowStart"),
		K(1.0, COIL, "ChargeStart"),
	})

	clips.PerfectChargeHold = clip(
		0.5,
		loop(0.5, 8, function(p)
			local tr = sin(TAU * p * 4)
			return X(COIL, {
				T = { -16 + 0.6 * tr, -64 + 0.8 * tr, 0 },
				RA = { -58 + 1.2 * tr, 0, 30 },
				py = COIL.py - 0.01 * tr,
			})
		end),
		true
	)

	-- Perfect Normal: step and punch straight out of the coil.
	clips.PerfectNormal = clip(0.7, {
		K(0, COIL),
		K(0.05, X(COIL, { T = { -16, -68, 0 }, RA = { -62, 0, 30 } })),
		K(0.15, {
			pF = 0.75,
			py = -0.58,
			hip = { -8, 46, 0 },
			R = { 1.7, 0, 15 },
			L = { -0.75, 0, 15 },
			T = { -20, 64, 0 },
			Hp = 12,
			RA = { 86, 0, -4 },
			RAL = { 0, 0, 0 },
			LA = { 44, 0, -14 },
			LAL = { 108, 0, 0 },
		}, "Impact"),
		K(0.3, {
			pF = 0.86,
			py = -0.64,
			hip = { -8, 50, 0 },
			R = { 1.8, 0, 15 },
			L = { -0.7, 0, 15 },
			T = { -24, 68, 0 },
			Hp = 14,
			RA = { 90, 0, -4 },
			RAL = { 0, 0, 0 },
		}),
		K(0.5, {
			pF = 0.4,
			py = -0.5,
			hip = { 0, 24, 0 },
			T = { -12, 28, 0 },
			RA = { 56, 0, 10 },
			RAL = { 50, 0, 0 },
		}, "Recovery"),
		K(0.7, nil, "End"),
	})

	-- Perfect Hit: the same coil released harder: a diving lunge, longer reach, long heavy follow-through.
	clips.PerfectHit = clip(0.9, {
		K(0, COIL),
		K(0.05, X(COIL, { T = { -16, -72, 0 }, hip = { 0, -44, 0 }, RA = { -66, 0, 32 } })),
		K(0.15, {
			pF = 1.05,
			py = -0.74,
			hip = { -16, 58, 0 },
			R = { 2.0, 0, 16 },
			L = { -0.6, 0, 16 },
			T = { -34, 78, 0 },
			Hp = 18,
			RA = { 90, 0, -6 },
			RAL = { 0, 0, 0 },
			LA = { 30, 0, -22 },
			LAL = { 100, 0, 0 },
		}, "Impact"),
		K(0.32, {
			pF = 1.2,
			py = -0.82,
			hip = { -18, 62, 0 },
			R = { 2.05, 0, 16 },
			L = { -0.5, 0, 16 },
			T = { -40, 82, 0 },
			Hp = 20,
			RA = { 94, 0, -6 },
			RAL = { 0, 0, 0 },
		}),
		K(0.58, {
			pF = 0.7,
			py = -0.78,
			hip = { -12, 32, 0 },
			R = { 1.7, 0, 16 },
			T = { -30, 36, 0 },
			Hp = 18,
			RA = { 50, 0, 16 },
			RAL = { 30, 0, 0 },
			LA = { 40, 0, -22 },
			LAL = { 60, 0, 0 },
		}, "Recovery"),
		K(0.9, nil, "End"),
	})

	-- ───────────────────────── awakening cinematic ─────────────────────────
	-- AwakenStill (6.0 s): he stops dead, the posture caves, head drops; trembling, planted; fists slowly clench.
	local SLUMP = {
		py = -0.4,
		hip = { 0, 0, 0 },
		R = { 0.35, 0, 9 },
		L = { -0.35, 0, 9 },
		T = { -18, 0, 0 },
		Hp = 30,
		RA = { 8, 0, 12 },
		RAL = { 34, 0, 0 },
		LA = { 8, 0, -12 },
		LAL = { 34, 0, 0 },
	}
	local CLENCH = {
		py = -0.46,
		hip = { 0, 0, 0 },
		R = { 0.4, 0, 10 },
		L = { -0.4, 0, 10 },
		T = { -22, 0, 0 },
		Hp = 34,
		RA = { 34, 0, 10 },
		RAL = { 82, 0, 0 },
		LA = { 36, 0, -10 },
		LAL = { 82, 0, 0 },
	}
	local function lerpSpec(
		a: { [string]: any },
		b: { [string]: any },
		t: number
	): { [string]: any }
		local out: { [string]: any } = {}
		for k, av in a do
			local bv = b[k]
			if type(av) == "number" and type(bv) == "number" then
				out[k] = av + (bv - av) * t
			elseif type(av) == "table" and type(bv) == "table" then
				local arr = {}
				for i, x in av do
					arr[i] = x + ((bv[i] or x) - x) * t
				end
				out[k] = arr
			else
				out[k] = av
			end
		end
		return out
	end
	do
		local frames = {}
		table.insert(frames, K(0, nil, "Windup"))
		table.insert(
			frames,
			K(0.45, {
				py = -0.34,
				pF = -0.05,
				hip = { 0, 4, 0 },
				T = { -10, 6, 0 },
				Hp = 12,
				RA = { 18, 0, 16 },
				RAL = { 70, 0, 0 },
				LA = { 24, 0, -14 },
				LAL = { 66, 0, 0 },
			})
		)
		table.insert(frames, K(1.0, SLUMP, "Recovery"))
		local t = 1.15
		while t < 6.0 - 1e-6 do
			local k = if t < 4.5 then 0 else (t - 4.5) / 1.5 -- clench blend over the last 1.5 s
			k = k * k * (3 - 2 * k)
			local spec = lerpSpec(SLUMP, CLENCH, k)
			-- tremor: two unrelated frequencies per limb, stronger early, still alive at the end
			local amp = if t < 4.5 then 1.0 else 1.0 - 0.45 * k
			local s1, s2, s3 = sin(t * 31), sin(t * 23 + 1.1), sin(t * 17 + 2.3)
			local br = sin(TAU * t / 2.6)
			spec.px = 0.015 * s3
			spec.py = spec.py - 0.02 * (1 - cos(TAU * t / 2.6)) * 0.5
			spec.T = { spec.T[1] + 1.2 * br + 0.7 * amp * s1, spec.T[2], 0.8 * amp * s2 }
			spec.Hp = spec.Hp + 1.0 * br
			spec.RA = { spec.RA[1] + 1.8 * amp * s1, 0, spec.RA[3] + 1.2 * amp * s2 }
			spec.RAL = { spec.RAL[1] + 2.0 * amp * s2, 0, 0 }
			spec.LA = { spec.LA[1] + 1.8 * amp * s2, 0, spec.LA[3] - 1.2 * amp * s3 }
			spec.LAL = { spec.LAL[1] + 2.0 * amp * s3, 0, 0 }
			table.insert(frames, K(t, spec))
			t += 0.15
		end
		table.insert(frames, K(6.0, CLENCH, "End"))
		clips.AwakenStill = clip(6.0, frames)
	end

	-- AwakenRelease (1.5 s): head snaps up, chest opens, arms flare out, then he settles into the awakened guard.
	clips.AwakenRelease = clip(1.5, {
		K(0, CLENCH),
		K(
			0.28,
			X(
				CLENCH,
				{ py = -0.4, T = { -14, 0, 0 }, Hp = 24, RA = { 26, 0, 22 }, LA = { 28, 0, -22 } }
			)
		), -- inhale
		K(0.58, {
			py = -0.12,
			hip = { 0, 0, 0 },
			R = { 0.6, 0, 20 },
			L = { -0.55, 0, 20 },
			T = { 12, 0, 0 },
			Hp = -16,
			RA = { 24, 0, 78 },
			RAL = { 22, 0, 0 },
			LA = { 24, 0, -78 },
			LAL = { 22, 0, 0 },
		}, "Release"),
		K(0.88, {
			py = -0.16,
			R = { 0.6, 0, 20 },
			L = { -0.55, 0, 20 },
			T = { 14, 0, 0 },
			Hp = -20,
			RA = { 20, 0, 86 },
			RAL = { 16, 0, 0 },
			LA = { 20, 0, -86 },
			LAL = { 16, 0, 0 },
		}),
		K(
			1.2,
			X(
				AWAKE,
				{ py = -0.34, T = { -4, 8, 0 }, Hp = 4, RA = { 44, 0, 36 }, LA = { 48, 0, -30 } }
			)
		),
		K(1.5, AWAKE, "End"),
	})

	-- ───────────────────────── awakened moves ─────────────────────────
	-- I Got A Gun. Reveal (Config Reveal seconds, matches the gun's DRAW keys): reach over the shoulder, haul the
	-- minigun off his back, swing it round, then sink into the stance as it lands.
	clips.GunReveal = clip(1.5, {
		K(0, AWAKE, "Windup"),
		K(
			0.27,
			X(
				AWAKE,
				{ py = -0.5, T = { -18, -22, 0 }, Hp = 12, RA = { 165, 0, 20 }, RAL = { 90, 0, 0 } }
			),
			"Grab"
		),
		K(
			0.63,
			X(HEAVY, { py = -0.25, T = { 4, -48, -8 }, RA = { 110, 0, 55 }, LA = { 80, 0, 30 } })
		),
		K(
			0.96,
			X(
				HEAVY,
				{ py = -0.3, T = { 16, -10, 0 }, Hp = -10, RA = { 90, 0, 20 }, LA = { 95, 0, 10 } }
			)
		),
		K(1.2, X(HEAVY, { py = -0.85, T = { -12, -16, 4 }, Hp = 10 })),
		K(1.5, HEAVY, "End"),
	})

	-- Charge: the braced stance, shaking harder through each second (bounded so the loop stays seamless).
	clips.GunCharge = clip(
		1.0,
		loop(1.0, 16, function(p)
			local ph = TAU * p
			local swell = 0.6 + 0.4 * sin(pi * p) ^ 2
			local t1, t2 = sin(ph * 7), sin(ph * 11 + 0.8)
			return X(HEAVY, {
				py = HEAVY.py - 0.03 * swell * t1,
				T = { 9 + 1.4 * swell * t2, -16, 4 + 1 * swell * t1 },
			})
		end),
		true
	)

	clips.GunFire = clip(0.25, {
		K(0, AIM),
		K(
			0.04,
			X(AIM, {
				pF = -0.34,
				py = -0.52,
				T = { 10, 26, 2 },
				Hp = -12,
				RA = { 118, 0, 6 },
				RAL = { 30, 0, 0 },
				LA = { 86, 0, -26 },
			}),
			"Impact"
		),
		K(
			0.11,
			X(AIM, {
				pF = -0.26,
				py = -0.5,
				T = { 6, 26, 0 },
				Hp = -8,
				RA = { 108, 0, 4 },
				RAL = { 22, 0, 0 },
				LA = { 76, 0, -20 },
			})
		),
		K(
			0.25,
			X(
				AIM,
				{ pF = 0.0, py = -0.44, T = { -6, 26, 0 }, RA = { 94, 0, -2 }, RAL = { 10, 0, 0 } }
			)
		),
	})

	clips.GunLower = clip(1.0, {
		K(0, AIM),
		K(
			0.3,
			X(AIM, {
				pF = 0.0,
				py = -0.46,
				hip = { 0, 16, 0 },
				T = { -12, 16, 0 },
				RA = { 44, 0, 18 },
				RAL = { 50, 0, 0 },
				LA = { 62, 0, -10 },
			})
		),
		K(0.55, X(AWAKE, { py = -0.46, RA = { -6, 0, 32 }, RAL = { 36, 0, 0 } }), "Recovery"), -- holster at the hip
		K(1.0, AWAKE, "End"),
	})

	-- The Cow: Point (0.45) thrusts one arm out with the chest puffed; Shout (0.7) is the roaring hold.
	clips.CowPoint = clip(0.45, {
		K(0, AWAKE, "Windup"),
		K(
			0.13,
			X(AWAKE, {
				pF = -0.1,
				py = -0.44,
				T = { -2, 4, 0 },
				Hp = 0,
				RA = { 52, 0, 34 },
				RAL = { 90, 0, 0 },
			})
		),
		K(0.24, {
			pF = 0.2,
			py = -0.46,
			hip = { 0, 22, 0 },
			R = { 0.85, 0, 13 },
			L = { -0.6, 0, 13 },
			T = { 8, 24, 0 },
			Hp = -8,
			RA = { 96, 0, -6 },
			RAL = { 0, 0, 0 },
			LA = { 14, 0, -30 },
			LAL = { 104, 0, 0 },
		}, "Hit"),
		K(0.34, {
			pF = 0.24,
			py = -0.47,
			hip = { 0, 24, 0 },
			R = { 0.85, 0, 13 },
			L = { -0.6, 0, 13 },
			T = { 10, 26, 0 },
			Hp = -8,
			RA = { 100, 0, -6 },
			RAL = { 0, 0, 0 },
			LA = { 14, 0, -30 },
			LAL = { 104, 0, 0 },
		}),
		K(0.45, {
			pF = 0.22,
			py = -0.46,
			hip = { 0, 24, 0 },
			R = { 0.85, 0, 13 },
			L = { -0.6, 0, 13 },
			T = { 10, 26, 0 },
			Hp = -8,
			RA = { 96, 0, -6 },
			RAL = { 0, 0, 0 },
			LA = { 14, 0, -30 },
			LAL = { 104, 0, 0 },
		}, "End"),
	})

	clips.CowShout = clip(0.7, {
		K(0, {
			pF = 0.22,
			py = -0.46,
			hip = { 0, 24, 0 },
			T = { 10, 26, 0 },
			Hp = -8,
			RA = { 96, 0, -6 },
			RAL = { 0, 0, 0 },
			LA = { 14, 0, -30 },
			LAL = { 104, 0, 0 },
		}),
		K(
			0.16,
			X(AWAKE, {
				pF = -0.1,
				py = -0.4,
				hip = { 0, 8, 0 },
				R = { 0.7, 0, 15 },
				L = { -0.6, 0, 15 },
				T = { 16, 8, 0 },
				Hp = -26,
				RA = { 20, 0, 44 },
				RAL = { 90, 0, 0 },
				LA = { 24, 0, -44 },
				LAL = { 90, 0, 0 },
			})
		),
		K(
			0.3,
			X(AWAKE, {
				py = -0.4,
				T = { 18, 8, 1.5 },
				Hp = -30,
				RA = { 16, 0, 48 },
				RAL = { 96, 0, 0 },
				LA = { 20, 0, -48 },
				LAL = { 96, 0, 0 },
			})
		),
		K(
			0.46,
			X(AWAKE, {
				py = -0.4,
				T = { 16, 8, -1.5 },
				Hp = -28,
				RA = { 18, 0, 46 },
				RAL = { 94, 0, 0 },
				LA = { 22, 0, -46 },
				LAL = { 94, 0, 0 },
			})
		),
		K(0.7, AWAKE, "End"),
	})

	-- Avalanche. Crouch: sink hard, hands toward the floor, then whip the arms back to load the jump (held on the last frame).
	local JUMPLOAD = {
		pF = -0.1,
		py = -1.15,
		hip = { -12, 0, 0 },
		R = { 0.8, 0, 17 },
		L = { -0.5, 0, 17 },
		T = { -34, 0, 0 },
		Hp = 8,
		RA = { -34, 0, 18 },
		RAL = { 14, 0, 0 },
		LA = { -34, 0, -18 },
		LAL = { 14, 0, 0 },
	}
	clips.AvalancheCrouch = clip(0.8, {
		K(0, AWAKE, "Windup"),
		K(
			0.35,
			X(AWAKE, {
				py = -0.95,
				hip = { -10, 0, 0 },
				T = { -30, 0, 0 },
				Hp = 14,
				R = { 0.8, 0, 16 },
				L = { -0.5, 0, 16 },
				RA = { 52, 0, 14 },
				RAL = { 18, 0, 0 },
				LA = { 52, 0, -14 },
				LAL = { 18, 0, 0 },
			})
		),
		K(0.62, X(JUMPLOAD, { py = -1.1, RA = { 40, 0, 16 }, LA = { 40, 0, -16 } })),
		K(0.8, JUMPLOAD, "ChargeStart"),
	})

	-- Rise (airborne, going up): legs dangle and tuck, arms paddle for balance. Fall: a heavy dive, legs spread, fists together.
	clips.AvalancheRise = clip(
		1.0,
		loop(1.0, 8, function(p)
			local s, c = sin(TAU * p), cos(TAU * p)
			return {
				py = 0.1,
				Rr = { 22 + 8 * s, -52 - 10 * c, 10 },
				Lr = { 6 - 8 * s, -58 + 10 * c, 10 },
				hip = { -4, 0, 2 * s },
				T = { -8 + 2 * c, 0, 3 * s },
				Hp = -6,
				RA = { 74 + 16 * s, 0, 48 + 8 * c },
				RAL = { 30, 0, 0 },
				LA = { 74 - 16 * s, 0, -48 + 8 * c },
				LAL = { 30, 0, 0 },
			}
		end),
		true
	)

	clips.AvalancheFall = clip(
		0.6,
		loop(0.6, 6, function(p)
			local s = sin(TAU * p)
			return {
				py = 0.05,
				Rr = { 26 + 2 * s, -22, 22 },
				Lr = { -10 - 2 * s, -22, 22 },
				hip = { -8, 0, 0 },
				T = { -22 + 1.5 * s, 0, 0.8 * s },
				Hp = 14,
				RA = { 70, 0, -22 },
				RAL = { 58, 0, 0 },
				LA = { 70, 0, 22 },
				LAL = { 58, 0, 0 },
			}
		end),
		true
	)

	clips.AvalancheLand = clip(0.7, {
		K(0, {
			py = 0.05,
			Rr = { 26, -22, 22 },
			Lr = { -10, -22, 22 },
			hip = { -8, 0, 0 },
			T = { -22, 0, 0 },
			Hp = 14,
			RA = { 70, 0, -22 },
			RAL = { 58, 0, 0 },
			LA = { 70, 0, 22 },
			LAL = { 58, 0, 0 },
		}),
		K(0.06, {
			pF = 0.1,
			py = -1.25,
			hip = { -16, 0, 0 },
			R = { 0.95, 0, 20 },
			L = { -0.5, 0, 20 },
			T = { -52, 0, 0 },
			Hp = 12,
			RA = { 78, 0, 14 },
			RAL = { 8, 0, 0 },
			LA = { 78, 0, -14 },
			LAL = { 8, 0, 0 },
		}, "Impact"),
		K(0.2, {
			pF = 0.1,
			py = -1.3,
			hip = { -16, 0, 0 },
			R = { 0.95, 0, 20 },
			L = { -0.5, 0, 20 },
			T = { -54, 0, 0 },
			Hp = 10,
			RA = { 80, 0, 16 },
			RAL = { 6, 0, 0 },
			LA = { 80, 0, -16 },
			LAL = { 6, 0, 0 },
		}),
		K(
			0.46,
			X(AWAKE, {
				py = -0.78,
				hip = { -8, 4, 0 },
				T = { -34, 4, 0 },
				Hp = 16,
				RA = { 44, 0, 22 },
				RAL = { 40, 0, 0 },
				LA = { 44, 0, -22 },
				LAL = { 40, 0, 0 },
			}),
			"Recovery"
		),
		K(0.7, AWAKE, "End"),
	})

	-- Midnight Snack. Lunge: both arms scoop forward (Grab on the final frame); Miss: overbalanced stumble; Hold: straining
	-- lift; Eat / Spit / Burp: the comedic payoffs.
	local LUNGE = {
		pF = 0.9,
		py = -0.55,
		hip = { -18, 0, 0 },
		R = { 1.8, 0, 14 },
		L = { -0.5, 0, 14 },
		T = { -32, 0, 0 },
		Hp = 12,
		RA = { 100, 0, 16 },
		RAL = { 18, 0, 0 },
		LA = { 100, 0, -16 },
		LAL = { 18, 0, 0 },
	}
	clips.SnackLunge = clip(0.32, {
		K(0, AWAKE, "Windup"),
		K(
			0.1,
			X(AWAKE, {
				pF = -0.18,
				py = -0.62,
				T = { -18, 0, 0 },
				Hp = 16,
				RA = { 20, 0, 34 },
				LA = { 20, 0, -34 },
				R = { 0.6, 0, 14 },
				L = { -0.7, 0, 14 },
			})
		),
		K(0.32, LUNGE, "Grab"),
	})

	clips.SnackMiss = clip(1.3, {
		K(0, LUNGE),
		K(0.2, {
			pF = 1.3,
			py = -0.75,
			hip = { -22, 0, 0 },
			R = { 2.0, 0, 14 },
			L = { 0.2, 0, 14 },
			T = { -48, 0, 0 },
			Hp = 18,
			RA = { 70, 0, 52 },
			RAL = { 24, 0, 0 },
			LA = { 66, 0, -52 },
			LAL = { 24, 0, 0 },
		}),
		K(0.55, {
			pF = 1.5,
			py = -0.7,
			hip = { -16, 0, 0 },
			R = { 2.0, 0, 15 },
			L = { 1.5, 0, 15 },
			T = { -42, 0, 0 },
			Hp = 20,
			RA = { 80, 0, 40 },
			RAL = { 30, 0, 0 },
			LA = { 40, 0, -50 },
			LAL = { 30, 0, 0 },
		}),
		K(0.9, {
			pF = 0.6,
			py = -0.85,
			hip = { -10, 0, 0 },
			R = { 1.2, 0, 16 },
			L = { 0.3, 0, 16 },
			T = { -30, 0, 0 },
			Hp = 16,
			RA = { 36, 0, 14 },
			RAL = { 36, 0, 0 },
			LA = { 36, 0, -14 },
			LAL = { 36, 0, 0 },
		}, "Recovery"),
		K(1.3, AWAKE, "End"),
	})

	local HOLD = {
		pF = -0.1,
		py = -0.58,
		hip = { 6, 0, 0 },
		R = { 0.7, 0, 16 },
		L = { -0.55, 0, 16 },
		T = { 12, 0, 0 },
		Hp = -4,
		RA = { 142, 0, 12 },
		RAL = { 40, 0, 0 },
		LA = { 142, 0, -12 },
		LAL = { 40, 0, 0 },
	}
	clips.SnackHold = clip(
		1.2,
		loop(1.2, 8, function(p)
			local ph = TAU * p
			local s, s2 = sin(ph * 2), sin(ph * 5 + 0.6)
			return X(HOLD, {
				py = HOLD.py - 0.025 * (1 + s) * 0.5,
				T = { 12 + 1.0 * s, 0, 0.8 * s2 },
				RA = { 142 + 2.2 * s2, 0, 12 },
				LA = { 142 - 2.2 * s2, 0, -12 },
				RAL = { 40 + 3 * s, 0, 0 },
				LAL = { 40 - 3 * s, 0, 0 },
			})
		end),
		true
	)

	-- Eat: haul the opponent to the mouth, head back, chew (belly and shoulders pumping), one huge gulp, satisfied sigh.
	do
		local frames = {}
		table.insert(frames, K(0, HOLD))
		table.insert(
			frames,
			K(0.3, {
				py = -0.5,
				hip = { 4, 0, 0 },
				R = { 0.7, 0, 15 },
				L = { -0.55, 0, 15 },
				T = { 10, 0, 0 },
				Hp = -26,
				RA = { 82, 0, 4 },
				RAL = { 138, 0, 0 },
				LA = { 82, 0, -4 },
				LAL = { 138, 0, 0 },
			})
		)
		for i = 0, 5 do -- chewing: 0.42 .. 1.0 at 0.116 s
			local t = 0.42 + i * 0.116
			local up = if i % 2 == 0 then 1 else -1
			table.insert(
				frames,
				K(t, {
					py = -0.5 - 0.03 * (1 - up) * 0.5,
					hip = { 4, 0, 0 },
					R = { 0.7, 0, 15 },
					L = { -0.55, 0, 15 },
					T = { 10 + 3.5 * up, 0, 1.4 * up },
					Hp = -18 + 6 * up,
					RA = { 82, 0, 4 },
					RAL = { 138 + 3 * up, 0, 0 },
					LA = { 82, 0, -4 },
					LAL = { 138 + 3 * up, 0, 0 },
				})
			)
		end
		table.insert(
			frames,
			K(1.12, {
				py = -0.4,
				hip = { 8, 0, 0 },
				R = { 0.7, 0, 16 },
				L = { -0.55, 0, 16 },
				T = { 20, 0, 0 },
				Hp = -34,
				RA = { 40, 0, 40 },
				RAL = { 70, 0, 0 },
				LA = { 40, 0, -40 },
				LAL = { 70, 0, 0 },
			}, "Hit")
		) -- the gulp
		table.insert(
			frames,
			K(
				1.26,
				X(AWAKE, {
					py = -0.44,
					T = { -6, 6, 0 },
					Hp = 6,
					RA = { 44, 0, 24 },
					LA = { 48, 0, -22 },
				}),
				"Recovery"
			)
		)
		table.insert(frames, K(1.4, AWAKE, "End"))
		clips.SnackEat = clip(1.4, frames)
	end

	-- Spit: gag with a hand to the mouth, then heave the head and chest forward.
	clips.SnackSpit = clip(0.6, {
		K(0, AWAKE),
		K(
			0.16,
			X(AWAKE, {
				pF = -0.1,
				py = -0.62,
				T = { -34, 0, 0 },
				Hp = 24,
				RA = { 90, 0, 10 },
				RAL = { 120, 0, 0 },
				LA = { 40, 0, -30 },
				LAL = { 70, 0, 0 },
			})
		),
		K(
			0.3,
			X(AWAKE, {
				pF = 0.35,
				py = -0.5,
				hip = { -10, 0, 0 },
				T = { -22, 0, 0 },
				Hp = -8,
				RA = { 50, 0, 46 },
				RAL = { 30, 0, 0 },
				LA = { 50, 0, -46 },
				LAL = { 30, 0, 0 },
			}),
			"Release"
		),
		K(
			0.45,
			X(AWAKE, {
				pF = 0.2,
				py = -0.6,
				T = { -28, 0, 0 },
				Hp = 22,
				RA = { 70, 0, 14 },
				RAL = { 100, 0, 0 },
			})
		),
		K(0.6, AWAKE, "End"),
	})

	-- Burp: puff up, belch with the head thrown back, then pat the belly twice.
	clips.SnackBurp = clip(0.8, {
		K(0, AWAKE),
		K(
			0.15,
			X(AWAKE, {
				py = -0.36,
				T = { 4, 4, 0 },
				Hp = 2,
				RA = { 36, 0, 24 },
				RAL = { 70, 0, 0 },
				LA = { 40, 0, -22 },
				LAL = { 70, 0, 0 },
			})
		),
		K(
			0.3,
			X(AWAKE, {
				py = -0.34,
				T = { 14, 4, 0 },
				Hp = -20,
				RA = { 34, 0, 26 },
				RAL = { 74, 0, 0 },
				LA = { 38, 0, -24 },
				LAL = { 74, 0, 0 },
			}),
			"Hit"
		),
		K(
			0.42,
			X(AWAKE, {
				py = -0.42,
				T = { 2, 4, 2 },
				Hp = 6,
				RA = { 30, 0, -34 },
				RAL = { 78, 0, 0 },
				LA = { 38, 0, -20 },
				LAL = { 80, 0, 0 },
			})
		),
		K(
			0.52,
			X(AWAKE, {
				py = -0.46,
				T = { 0, 4, -2 },
				Hp = 8,
				RA = { 30, 0, -30 },
				RAL = { 92, 0, 0 },
				LA = { 38, 0, -20 },
				LAL = { 80, 0, 0 },
			})
		),
		K(
			0.62,
			X(AWAKE, {
				py = -0.42,
				T = { 2, 4, 2 },
				Hp = 6,
				RA = { 30, 0, -34 },
				RAL = { 78, 0, 0 },
				LA = { 38, 0, -20 },
				LAL = { 80, 0, 0 },
			})
		),
		K(0.8, AWAKE, "End"),
	})

	return clips
end
