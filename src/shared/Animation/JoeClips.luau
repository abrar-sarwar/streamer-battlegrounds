--!strict
-- Joe's procedural R15 clips. Registered by Clips.luau as "joe_<Name>". Temporary authoring format, like the others.
--
-- Identity: calm. Upright, arms loose at the sides, no boxing guard, an occasional head tilt. Supernatural moves are
-- small, effortless hand gestures. Only TYPE IN CHAT! gets physically frustrated.
--
-- Conventions (same as CaseohClips): joints are named by Part1; degrees; +rx swings a limb forward; -rx on the torso
-- leans forward; -Hp drops the chin; +ry on torso/pelvis turns the right side forward; right arm +rz = out, left
-- arm -rz = out. RH / LH are wrists. Foot specs are { forward, lift, spread, toe } solved by mk().
--
-- Timing: each ability clip starts on the Fx stage named in its comment and is timed to Config.Joe. "Impact" is the
-- contact / release frame. Where the server resolves damage as it sends the stage (ChatFinal, HelloStrike,
-- SmilePunch) the clip opens nearly extended and the anticipation lives in the preceding clip.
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

	type Spec = { [string]: any }

	local BASE: Spec = {
		py = -0.06,
		hip = { 0, 0, 0 },
		R = { 0.08, 0, 4 },
		L = { -0.08, 0, 4 },
		T = { -2, 0, 0 },
		H = { 0, 0, 0 },
		RA = { 2, 0, 6 },
		RAL = { 8, 0, 0 },
		LA = { 2, 0, -6 },
		LAL = { 8, 0, 0 },
	}

	-- Awakened: even stiller. Chin down, arms held slightly away, fingers turned out.
	local AWAKE: Spec = {
		T = { 1, 0, 0 },
		H = { -12, 0, 7 },
		RA = { -2, 0, 17 },
		RAL = { 12, 0, 0 },
		RH = { 0, -30, 10 },
		LA = { -2, 0, -17 },
		LAL = { 12, 0, 0 },
		LH = { 0, 30, -10 },
	}

	local function X(...: Spec): Spec
		local out: Spec = {}
		for _, t in { ... } do
			for k, v in t do
				out[k] = v
			end
		end
		return out
	end

	local function C(over: Spec?): Spec
		local spec = X(BASE, over or {})
		local pose = mk(spec)
		pose.RightHand = spec.RH or { 0, 0, 0 }
		pose.LeftHand = spec.LH or { 0, 0, 0 }
		return pose
	end

	local function K(t: number, over: Spec?, marker: string?)
		return F(t, C(over), marker)
	end

	local function clip(len: number, frames: { any }, looped: boolean?, priority: any?)
		return { Length = len, Looped = looped, Priority = priority or A4, Frames = frames }
	end

	-- f(p), p in 0..1, sampled into linear frames; f(0) must equal f(1).
	local function loop(len: number, n: number, f: (number) -> Spec): { any }
		local frames = {}
		for i = 0, n do
			local p = i / n
			table.insert(frames, { T = len * p, Pose = C(f(p)), Ease = LIN })
		end
		return frames
	end

	-- 0 outside a..b, smooth bump to 1 inside.
	local function bump(p: number, a: number, b: number): number
		if p <= a or p >= b then
			return 0
		end
		return sin(pi * (p - a) / (b - a)) ^ 2
	end

	local clips: { [string]: any } = {}

	-- ───────────────────────── locomotion ─────────────────────────
	-- Idle: slow breathing, and once per loop a curious head tilt that holds a beat too long.
	clips.FightStance = clip(
		7.2,
		loop(7.2, 36, function(p)
			local br = sin(TAU * p * 3)
			local sh = sin(TAU * p)
			local tilt = math.min(1, bump(p, 0.52, 0.8) * 1.6)
			return {
				px = 0.04 * sh,
				T = { -2 + 1.1 * br, 1.5 * sh, -0.8 * sh },
				H = { -1 - 0.6 * br, 5 * tilt, 15 * tilt },
				RA = { 2 + br, 0, 6 + 0.8 * br },
				LA = { 2 + br, 0, -6 - 0.8 * br },
			}
		end),
		true,
		MOVEMENT
	)

	clips.AwakenedIdle = clip(
		5.0,
		loop(5.0, 30, function(p)
			local br = sin(TAU * p * 2)
			local tilt = bump(p, 0.6, 0.72)
			return X(AWAKE, {
				T = { 1 + 0.8 * br, 0, 0 },
				H = { -12, 0, 7 + 11 * tilt },
				RA = { -2 + br, 0, 17 + 1.5 * br },
				LA = { -2 + br, 0, -17 - 1.5 * br },
				RAL = { 12 + 6 * bump(p, 0.2, 0.34), 0, 0 }, -- a small twitch of the fingers' arm
			})
		end),
		true,
		MOVEMENT
	)

	local function walkSet(g: { [string]: number }): { any }
		local frames = gait(g)
		for _, f in frames do
			f.Pose.RightHand = { 0, 0, 0 }
			f.Pose.LeftHand = { 0, 0, 0 }
		end
		return frames
	end

	-- Unhurried walk: small bob, arms swinging loose.
	clips.Walk = clip(
		0.76,
		walkSet({
			len = 0.76,
			n = 16,
			amp = 30,
			mid = 2,
			kStance = 6,
			kSwing = 48,
			kLoad = 6,
			lean = 2,
			legOut = 2,
			bob = 0.05,
			hipYaw = 5,
			hipRoll = 3,
			sway = 0.08,
			torsoYaw = 6,
			armMid = 3,
			armSwing = 16,
			armOut = 6,
			elbowMid = 12,
			elbowAmp = 6,
			headPitch = -1,
			nod = 1,
			headLook = 1,
		}),
		true,
		MOVEMENT
	)

	clips.WalkBack = clip(
		0.84,
		walkSet({
			len = 0.84,
			n = 14,
			dir = -1,
			amp = 20,
			mid = -2,
			kStance = 10,
			kSwing = 38,
			lean = -2,
			legOut = 3,
			bob = 0.04,
			hipYaw = 3,
			hipRoll = 2,
			sway = 0.06,
			torsoYaw = 3,
			armMid = 4,
			armSwing = 8,
			armOut = 7,
			elbowMid = 14,
			elbowAmp = 3,
			headPitch = -2,
			headLook = 1,
		}),
		true,
		MOVEMENT
	)

	-- Run: he does not sprint like an athlete; a quiet forward lean with loose, low arms.
	clips.Run = clip(
		0.58,
		walkSet({
			len = 0.58,
			n = 16,
			amp = 46,
			mid = 8,
			kStance = 18,
			kSwing = 82,
			kLoad = 14,
			lean = 12,
			legOut = 2,
			bob = 0.11,
			hipYaw = 8,
			hipRoll = 3,
			torsoYaw = 10,
			armMid = -6,
			armSwing = 30,
			armOut = 9,
			elbowMid = 34,
			elbowAmp = 16,
			headPitch = 9,
			nod = 1,
			headLook = 1,
		}),
		true,
		MOVEMENT
	)

	local function strafe(side: number): { any }
		return loop(0.72, 14, function(p)
			local c1, s1 = cos(TAU * p), sin(TAU * p)
			local function leg(pp: number): { number }
				local sw = math.max(0, -sin(TAU * pp))
				local out = side * (4 + 13 * cos(TAU * pp))
				-- raw = { thigh, knee, spread (outward positive for that leg), foot }
				return { 6 + 18 * sw, -(10 + 36 * sw), out }
			end
			local r, l = leg(p), leg(p + 0.5)
			l[3] = -l[3]
			return {
				py = -0.1 - 0.04 * cos(2 * TAU * p),
				hip = { 0, 4 * c1, -side * 3 },
				Rr = r,
				Lr = l,
				T = { -3, -4 * c1, side * 2 },
				H = { 0, 0, -side * 1.5 },
				RA = { 2 + 4 * s1, 0, 9 },
				LA = { 2 - 4 * s1, 0, -9 },
			}
		end)
	end
	clips.StrafeL = clip(0.72, strafe(-1), true, MOVEMENT)
	clips.StrafeR = clip(0.72, strafe(1), true, MOVEMENT)

	clips.Land = clip(0.35, {
		K(0, { py = -0.2 }),
		K(
			0.06,
			{ py = -0.5, T = { -14, 0, 0 }, H = { 6, 0, 0 }, RA = { 8, 0, 18 }, LA = { 8, 0, -18 } },
			"Impact"
		),
		K(0.18, { py = -0.22, T = { -6, 0, 0 } }),
		K(0.35, nil, "End"),
	}, false, ACTION)

	-- ───────────────────────── combat basics ─────────────────────────
	-- Block: one open palm raised, head tilted, otherwise unbothered.
	local GUARD: Spec = {
		T = { 2, 14, 0 },
		H = { -4, -14, 9 },
		RA = { 84, 0, -12 },
		RAL = { 48, 0, 0 },
		RH = { 48, 0, 0 },
	}
	clips.Block = clip(
		1.2,
		loop(1.2, 8, function(p)
			local b = sin(TAU * p)
			return X(GUARD, { T = { 2 + 0.7 * b, 14, 0 }, RA = { 84 + 1.2 * b, 0, -12 } })
		end),
		true,
		ACTION
	)

	-- M1 chain (Config.M1.Windup: 0.12 / 0.12 / 0.14 / 0.2). Casual swats, not punches.
	local function m1(len: number, hit: number, wind: Spec, strike: Spec, follow: Spec)
		return clip(len, {
			K(0, nil, "Windup"),
			K(hit * 0.55, wind),
			K(hit, strike, "Impact"),
			K(hit + 0.08, follow),
			K(len, nil, "End"),
		})
	end
	-- 1: right back-hand flick across.
	clips.M1_1 = m1(0.38, 0.12, { T = { -2, -14, 0 }, RA = { 48, 0, -34 }, RAL = { 84, 0, 0 } }, {
		pF = 0.25,
		py = -0.16,
		R = { 0.7, 0, 5 },
		T = { -7, 26, 0 },
		H = { 0, -22, 3 },
		RA = { 90, 0, 8 },
		RAL = { 6, 0, 0 },
		RH = { 0, 0, 18 },
	}, {
		pF = 0.28,
		py = -0.17,
		R = { 0.7, 0, 5 },
		T = { -7, 32, 0 },
		H = { 0, -27, 3 },
		RA = { 86, 0, 38 },
		RAL = { 10, 0, 0 },
		RH = { 0, 0, 30 },
	})
	-- 2: left palm push.
	clips.M1_2 = m1(0.38, 0.12, { T = { 1, 16, 0 }, LA = { 18, 0, -14 }, LAL = { 106, 0, 0 } }, {
		pF = 0.28,
		py = -0.16,
		L = { 0.6, 0, 5 },
		T = { -8, -26, 0 },
		H = { 0, 24, -4 },
		LA = { 92, 0, 8 },
		LAL = { 4, 0, 0 },
		LH = { 50, 0, 0 },
	}, {
		pF = 0.3,
		py = -0.17,
		L = { 0.6, 0, 5 },
		T = { -9, -29, 0 },
		H = { 0, 27, -4 },
		LA = { 94, 0, 8 },
		LAL = { 2, 0, 0 },
		LH = { 60, 0, 0 },
	})
	-- 3: rising two-finger flick from the right hip.
	clips.M1_3 = m1(
		0.42,
		0.14,
		{ py = -0.2, T = { -8, -20, 0 }, H = { 0, 16, 0 }, RA = { -30, 0, 14 }, RAL = { 40, 0, 0 } },
		{
			pF = 0.3,
			py = -0.1,
			R = { 0.65, 0, 5 },
			T = { 2, 24, 0 },
			H = { 2, -20, -5 },
			RA = { 112, 0, -6 },
			RAL = { 18, 0, 0 },
			RH = { 35, 0, 0 },
		},
		{
			pF = 0.3,
			py = -0.08,
			R = { 0.65, 0, 5 },
			T = { 4, 28, 0 },
			H = { 3, -24, -6 },
			RA = { 138, 0, -2 },
			RAL = { 24, 0, 0 },
			RH = { 45, 0, 0 },
		}
	)
	-- 4: both hands drawn back, then one offhand double shove.
	clips.M1_4 = m1(1.0, 0.2, {
		pF = -0.2,
		T = { 8, 0, 0 },
		H = { -6, 0, 12 },
		RA = { 16, 0, 14 },
		RAL = { 112, 0, 0 },
		LA = { 16, 0, -14 },
		LAL = { 112, 0, 0 },
	}, {
		pF = 0.5,
		py = -0.28,
		R = { 1.1, 0, 6 },
		L = { -0.4, 0, 6 },
		T = { -14, 0, 0 },
		H = { 6, 0, 0 },
		RA = { 98, 0, -4 },
		RAL = { 4, 0, 0 },
		RH = { 55, 0, 0 },
		LA = { 98, 0, 4 },
		LAL = { 4, 0, 0 },
		LH = { 55, 0, 0 },
	}, {
		pF = 0.55,
		py = -0.3,
		R = { 1.1, 0, 6 },
		L = { -0.4, 0, 6 },
		T = { -17, 0, 0 },
		H = { 7, 0, 8 },
		RA = { 102, 0, 6 },
		RAL = { 2, 0, 0 },
		RH = { 65, 0, 0 },
		LA = { 102, 0, -6 },
		LAL = { 2, 0, 0 },
		LH = { 65, 0, 0 },
	})
	-- Uppercut: he lifts them with an upturned hand.
	clips.Uppercut = m1(0.85, 0.2, {
		py = -0.35,
		T = { -12, -14, 0 },
		H = { -4, 10, 0 },
		RA = { -14, 0, 18 },
		RAL = { 30, 0, 0 },
		RH = { 0, 90, 0 },
	}, {
		pF = 0.3,
		py = -0.04,
		T = { 8, 18, 0 },
		H = { 14, -14, 0 },
		RA = { 128, 0, -4 },
		RAL = { 22, 0, 0 },
		RH = { 20, 90, 0 },
	}, {
		pF = 0.2,
		py = -0.02,
		T = { 11, 20, 0 },
		H = { 22, -16, 5 },
		RA = { 166, 0, 0 },
		RAL = { 12, 0, 0 },
		RH = { 20, 90, 0 },
	})
	-- Downslam: palm up high, then pressed flat toward the floor.
	clips.Downslam = m1(0.85, 0.2, {
		T = { 10, 0, 0 },
		H = { 6, 0, 0 },
		RA = { 158, 0, 8 },
		RAL = { 40, 0, 0 },
		LA = { 10, 0, -24 },
	}, {
		py = -0.42,
		T = { -24, 12, 0 },
		H = { -14, -10, 0 },
		RA = { 48, 0, -4 },
		RAL = { 6, 0, 0 },
		RH = { 60, 0, 0 },
		LA = { -18, 0, -24 },
	}, {
		py = -0.46,
		T = { -27, 13, 0 },
		H = { -16, -11, 6 },
		RA = { 34, 0, -2 },
		RAL = { 4, 0, 0 },
		RH = { 70, 0, 0 },
		LA = { -22, 0, -24 },
	})

	-- Dashes: glides. The body leans, the arms trail, the head stays level.
	local function dash(len: number, glide: Spec)
		return clip(len, {
			K(0, nil, "Windup"),
			K(0.07, glide),
			K(len * 0.62, glide, "Recovery"),
			K(len, nil, "End"),
		})
	end
	clips.DashF = dash(0.35, {
		py = -0.25,
		hip = { -16, 0, 0 },
		Rr = { 28, -30, 0 },
		Lr = { -18, -48, 0 },
		T = { -12, 0, 0 },
		H = { 24, 0, 0 },
		RA = { -34, 0, 14 },
		LA = { -34, 0, -14 },
	})
	clips.DashB = dash(0.35, {
		py = -0.15,
		hip = { 10, 0, 0 },
		Rr = { 24, -36, 0 },
		Lr = { 2, -44, 0 },
		T = { 7, 0, 0 },
		H = { -14, 0, 0 },
		RA = { 28, 0, 16 },
		LA = { 28, 0, -16 },
	})
	local function side(dir: number)
		return dash(0.35, {
			px = 0.3 * dir,
			py = -0.18,
			hip = { 0, 0, -dir * 14 },
			Rr = { 6, -20, dir * 14 },
			Lr = { 6, -20, -dir * 14 },
			T = { -3, 0, -dir * 4 },
			H = { 0, 0, dir * 14 },
			RA = { 6, 0, 10 + 14 * math.max(0, -dir) },
			LA = { 6, 0, -10 - 14 * math.max(0, dir) },
		})
	end
	clips.DashL = side(-1)
	clips.DashR = side(1)

	clips.Flinch = clip(0.4, {
		K(0, nil),
		K(0.06, {
			pF = -0.2,
			T = { 14, -10, 4 },
			H = { 12, 8, 12 },
			RA = { 14, 0, 24 },
			LA = { -8, 0, -20 },
			RAL = { 30, 0, 0 },
		}, "Impact"),
		K(0.2, { pF = -0.1, T = { 5, -5, 2 }, H = { -4, 4, 14 }, RA = { 8, 0, 14 } }),
		K(0.4, nil),
	}, false, ACTION)

	-- Stagger: reels back, then slowly straightens and cocks his head at whoever did that.
	clips.Stagger = clip(1.2, {
		K(0, nil),
		K(0.1, {
			pF = -0.5,
			py = -0.3,
			L = { -1.0, 0, 6 },
			T = { 22, 0, 9 },
			H = { 16, 0, 0 },
			RA = { 52, 0, 40 },
			RAL = { 30, 0, 0 },
			LA = { 30, 0, -44 },
			LAL = { 30, 0, 0 },
		}, "Impact"),
		K(0.5, {
			pF = -0.35,
			py = -0.4,
			L = { -0.9, 0, 6 },
			T = { -18, 0, -4 },
			H = { -18, 0, 0 },
			RA = { 14, 0, 12 },
			LA = { 14, 0, -12 },
		}),
		K(0.88, { T = { -4, 0, 0 }, H = { -8, 0, 18 } }, "Recovery"),
		K(1.2, nil),
	}, false, ACTION)

	local KNEEL: Spec = {
		py = -1.1,
		hip = { -14, 0, 0 },
		R = { 0.8, 0, 8 },
		L = { -0.7, 0, 8 },
		T = { -34, 0, 0 },
		H = { -16, 0, 0 },
		RA = { 62, 0, 10 },
		LA = { 54, 0, -10 },
	}
	clips.GetUp = clip(1.2, {
		K(0, KNEEL),
		K(0.35, X(KNEEL, { H = { 22, 0, 10 } })),
		K(0.8, { py = -0.3, T = { -10, 0, 0 }, H = { -4, 0, 14 } }, "Recovery"),
		K(1.2, nil, "End"),
	})

	-- ───────────────────────── TYPE IN CHAT! (the one that gets physical) ─────────────────────────
	local ANGRY: Spec = {
		py = -0.22,
		R = { 0.55, 0, 8 },
		L = { -0.45, 0, 8 },
		T = { -12, 0, 0 },
		H = { 8, 0, 0 },
		RA = { 24, 0, 18 },
		RAL = { 96, 0, 0 },
		LA = { 24, 0, -18 },
		LAL = { 96, 0, 0 },
	}
	local POINT: Spec = X(ANGRY, {
		T = { -13, 20, 0 },
		H = { 10, -17, 0 },
		RA = { 92, 0, -4 },
		RAL = { 3, 0, 0 },
		LA = { -20, 0, -24 },
		LAL = { 62, 0, 0 },
	})
	-- "Windup" (0.4 s): snaps a finger at them, jabs it twice.
	clips.ChatPoint = clip(0.42, {
		K(0, nil, "Windup"),
		K(0.08, { T = { 6, -10, 0 }, H = { 8, 6, 0 }, RA = { 40, 0, 20 }, RAL = { 112, 0, 0 } }),
		K(0.18, POINT, "Impact"),
		K(0.26, X(POINT, { RA = { 84, 0, -4 }, RAL = { 22, 0, 0 } })),
		K(0.34, X(POINT, { pF = 0.12, T = { -17, 22, 0 } })),
		K(0.42, ANGRY, "End"),
	})
	-- "Punch"(i): hit resolves Gap/2 = 0.13 s later.
	local function chatPunch(wind: Spec, strike: Spec)
		return clip(0.3, {
			K(0, ANGRY, "Windup"),
			K(0.06, X(ANGRY, wind)),
			K(0.13, X(ANGRY, strike), "Impact"),
			K(0.2, X(ANGRY, strike, { pF = 0.4 })),
			K(0.3, ANGRY, "End"),
		})
	end
	clips.ChatPunch1 = chatPunch(
		{ T = { -8, -18, 0 }, RA = { 4, 0, 18 }, RAL = { 120, 0, 0 } },
		{ pF = 0.35, T = { -14, 32, 0 }, H = { 8, -28, 0 }, RA = { 92, 0, -4 }, RAL = { 2, 0, 0 } }
	)
	clips.ChatPunch2 = chatPunch(
		{ T = { -8, 22, 0 }, LA = { 56, 0, -62 }, LAL = { 88, 0, 0 } },
		{ pF = 0.35, T = { -14, -36, 0 }, H = { 8, 30, 0 }, LA = { 90, 0, 22 }, LAL = { 72, 0, 0 } }
	)
	clips.ChatPunch3 = chatPunch(
		{ py = -0.4, T = { -18, -24, 0 }, RA = { -24, 0, 22 }, RAL = { 92, 0, 0 } },
		{
			pF = 0.4,
			py = -0.42,
			T = { -24, 30, 0 },
			H = { 14, -24, 0 },
			RA = { 58, 0, -6 },
			RAL = { 44, 0, 0 },
		}
	)
	clips.ChatPunch4 = chatPunch(
		{ pF = -0.2, T = { 4, 24, 0 }, LA = { -8, 0, -16 }, LAL = { 122, 0, 0 } },
		{ pF = 0.6, T = { -18, -30, 0 }, H = { 10, 26, 0 }, LA = { 94, 0, 4 }, LAL = { 2, 0, 0 } }
	)
	-- "Pause" (0.35 s): huge wind-up; the swing is already leaving as the server resolves it at 0.35.
	local COCKED: Spec = X(ANGRY, {
		pF = -0.35,
		hip = { 0, -24, 0 },
		T = { 6, -42, 0 },
		H = { 4, 58, 0 },
		RA = { -52, 0, 34 },
		RAL = { 108, 0, 0 },
		LA = { 86, 0, -8 },
		LAL = { 20, 0, 0 },
	})
	local SMASH: Spec = X(ANGRY, {
		pF = 0.8,
		py = -0.4,
		R = { 1.5, 0, 8 },
		hip = { -6, 28, 0 },
		T = { -22, 36, 0 },
		H = { 16, -56, 0 },
		RA = { 94, 0, -6 },
		RAL = { 0, 0, 0 },
		LA = { -36, 0, -26 },
		LAL = { 70, 0, 0 },
	})
	clips.ChatPullback = clip(0.35, {
		K(0, ANGRY, "Windup"),
		K(0.15, COCKED),
		K(0.28, X(COCKED, { T = { 9, -48, 0 }, RA = { -60, 0, 38 } })),
		K(
			0.35,
			X(SMASH, {
				pF = 0.4,
				T = { -10, 8, 0 },
				H = { 8, -8, 0 },
				RA = { 50, 0, 20 },
				RAL = { 56, 0, 0 },
			})
		),
	})
	-- "Final"
	clips.ChatFinal = clip(0.45, {
		K(0, X(SMASH, { T = { -14, 20, 0 }, RA = { 76, 0, 6 }, RAL = { 24, 0, 0 } })),
		K(0.05, SMASH, "Impact"),
		K(
			0.18,
			X(SMASH, { pF = 0.9, T = { -27, 46, 0 }, H = { 18, -66, 0 }, RA = { 84, 0, -32 } })
		),
		K(0.45, ANGRY, "End"),
	})
	-- "Calm" (0.6 s): breathes out, shakes the hand once, and is instantly placid again.
	clips.Calm = clip(0.6, {
		K(0, ANGRY),
		K(0.18, {
			T = { 4, 0, 0 },
			H = { 12, 0, 0 },
			RA = { 24, 0, 14 },
			RAL = { 58, 0, 0 },
			RH = { 0, 0, 28 },
		}),
		K(0.27, { RA = { 22, 0, 14 }, RAL = { 56, 0, 0 }, RH = { 0, 0, -22 } }),
		K(0.45, { H = { 0, 0, 12 } }),
		K(0.6, nil, "End"),
	})

	-- ───────────────────────── HELLO?! ─────────────────────────
	-- "Confusion" (0.55 s): head tilts far over, a hand lifts a little as if asking.
	local HUH: Spec = {
		T = { -5, 0, -5 },
		H = { -2, 8, 30 },
		RA = { 34, 0, 20 },
		RAL = { 62, 0, 0 },
		RH = { 0, 80, 0 },
	}
	clips.HelloTilt = clip(0.57, {
		K(0, nil, "Windup"),
		K(0.08, { H = { 0, -3, -6 } }),
		K(0.26, HUH, "Impact"),
		K(0.46, X(HUH, { H = { -3, 9, 35 } })),
		K(0.57, HUH, "End"),
	})
	-- "Sink" (0.35 s): drops straight into the shadow, upright and unconcerned.
	local SUNK: Spec = {
		py = -1.55,
		R = { 0.5, 0, 6 },
		L = { -0.4, 0, 6 },
		T = { -8, 0, 0 },
		H = { -22, 0, 6 },
		RA = { 4, 0, 4 },
		LA = { 4, 0, -4 },
	}
	clips.ShadowSink = clip(0.5, {
		K(0, HUH, "Windup"),
		K(0.08, { py = 0.05, H = { 4, 0, 4 } }),
		K(0.35, SUNK, "Impact"),
		K(0.5, X(SUNK, { py = -1.6 }), "End"),
	})
	-- "Appear" (0.45 s telegraph): rises head-down, then draws the hand back; the strike lands at 0.45.
	local READY: Spec = {
		T = { 2, -22, 0 },
		H = { -4, 20, 10 },
		RA = { 56, 0, 44 },
		RAL = { 74, 0, 0 },
		RH = { -30, 0, 0 },
	}
	local TAP: Spec = {
		pF = 0.4,
		py = -0.2,
		R = { 0.85, 0, 5 },
		T = { -12, 28, 0 },
		H = { 4, -24, 8 },
		RA = { 92, 0, -6 },
		RAL = { 4, 0, 0 },
		RH = { 55, 0, 0 },
	}
	clips.ShadowRise = clip(0.5, {
		K(0, SUNK, "Windup"),
		K(0.18, { py = -0.35, T = { -6, 0, 0 }, H = { -24, 0, 0 } }),
		K(0.3, { H = { 2, 0, 20 } }),
		K(0.45, READY),
		K(0.5, READY, "End"),
	})
	-- "Strike"
	clips.HelloStrike = clip(0.55, {
		K(0, READY),
		K(0.04, TAP, "Impact"),
		K(0.18, X(TAP, { T = { -14, 33, 0 }, RA = { 90, 0, -18 }, RH = { 65, 0, 0 } })),
		K(0.55, nil, "End"),
	})

	-- ───────────────────────── THE SMILE (counter) ─────────────────────────
	-- "Stance": arms behind him, chin down, waiting (0.12 + 1.2 s window).
	local SMILE: Spec = {
		T = { 1, 0, 0 },
		H = { -16, 0, 12 },
		RA = { -22, 0, -2 },
		RAL = { 20, 0, 0 },
		LA = { -22, 0, 2 },
		LAL = { 20, 0, 0 },
	}
	clips.SmileStance = clip(1.4, {
		K(0, nil, "Windup"),
		K(0.12, SMILE, "Impact"),
		K(0.8, X(SMILE, { H = { -14, 0, 17 } })),
		K(1.4, X(SMILE, { H = { -17, 0, 19 } }), "End"),
	})
	-- "Trigger" (0.65 s): turns the head first, lifts a hand to grip, gathers.
	local GRIP: Spec = {
		T = { -3, -8, 0 },
		H = { -8, 8, 14 },
		LA = { 88, 0, 6 },
		LAL = { 12, 0, 0 },
		LH = { 40, 0, 0 },
	}
	local GATHER: Spec = X(GRIP, {
		pF = -0.2,
		T = { 3, -34, 0 },
		H = { -12, 32, 6 },
		RA = { -34, 0, 24 },
		RAL = { 96, 0, 0 },
	})
	clips.SmileTrigger = clip(0.68, {
		K(0, SMILE, "Windup"),
		K(0.14, X(SMILE, { H = { 0, 0, -8 } })),
		K(0.3, GRIP, "Grab"),
		K(0.6, GATHER),
		K(0.68, X(GATHER, { T = { 4, -37, 0 } }), "End"),
	})
	local BLOW: Spec = {
		pF = 0.65,
		py = -0.3,
		R = { 1.3, 0, 6 },
		T = { -17, 32, 0 },
		H = { 4, -28, 10 },
		RA = { 94, 0, -6 },
		RAL = { 2, 0, 0 },
		LA = { -18, 0, -16 },
	}
	-- "Punch"
	clips.SmilePunch = clip(0.6, {
		K(0, GATHER),
		K(0.04, BLOW, "Impact"),
		K(0.26, X(BLOW, { T = { -18, 36, 0 }, H = { 3, -32, 16 } })),
		K(0.6, nil, "End"),
	})

	-- ───────────────────────── THE KEYS! ─────────────────────────
	-- "Summon" (0.55 + 0.3 s): palm turns up and lifts a little.
	local OFFER: Spec = {
		T = { 0, 6, 0 },
		H = { -4, -6, 8 },
		RA = { 32, 0, 22 },
		RAL = { 72, 0, 0 },
		RH = { 0, 90, 0 },
	}
	clips.KeysSummon = clip(0.85, {
		K(0, nil, "Windup"),
		K(0.15, { RA = { -6, 0, 10 }, RH = { 0, 40, 0 } }),
		K(0.42, OFFER, "Impact"),
		K(0.85, X(OFFER, { RA = { 36, 0, 23 }, H = { -3, -6, 11 } }), "End"),
	})
	-- "Orient" (0.3 s) then five launches 0.12 s apart: one lazy forward point.
	local SEND: Spec = {
		T = { -3, 16, 0 },
		H = { 0, -14, 6 },
		RA = { 86, 0, -2 },
		RAL = { 6, 0, 0 },
		RH = { 12, 0, 0 },
	}
	clips.KeysCommand = clip(1.0, {
		K(0, OFFER, "Windup"),
		K(0.18, X(OFFER, { RA = { 58, 0, 34 }, RAL = { 92, 0, 0 } })),
		K(0.3, SEND, "Impact"),
		K(0.42, X(SEND, { RH = { -14, 0, 0 } })),
		K(0.66, X(SEND, { RH = { 16, 0, 0 } })),
		K(1.0, SEND, "End"),
	})
	clips.KeysLower = clip(0.45, {
		K(0, SEND),
		K(0.18, { RA = { 36, 0, 8 }, RAL = { 22, 0, 0 }, RH = { 30, 0, 0 } }),
		K(0.45, nil, "End"),
	})

	-- ───────────────────────── I HAVE THE KEYS! ─────────────────────────
	-- "Portals" (0.8 s) + "Suspend" (0.7 s): both hands float out and up.
	local OPEN: Spec = {
		T = { 5, 0, 0 },
		H = { 6, 0, 8 },
		RA = { 38, 0, 62 },
		RAL = { 28, 0, 0 },
		RH = { 0, 90, 0 },
		LA = { 38, 0, -62 },
		LAL = { 28, 0, 0 },
		LH = { 0, -90, 0 },
	}
	clips.Portals = clip(1.6, {
		K(0, nil, "Windup"),
		K(0.25, { H = { -12, 0, 0 }, RA = { 4, 0, 14 }, LA = { 4, 0, -14 } }),
		K(0.8, OPEN, "Impact"),
		K(1.6, X(OPEN, { RA = { 42, 0, 66 }, LA = { 42, 0, -66 }, H = { 8, 0, 11 } }), "End"),
	})
	-- "Command" (0.5 s), then 1.4 s of volley: a single finger comes forward and stays.
	local AIM: Spec = {
		T = { -3, 14, 0 },
		H = { 0, -12, 7 },
		RA = { 90, 0, -2 },
		RAL = { 2, 0, 0 },
		LA = { 6, 0, -16 },
	}
	clips.Command = clip(1.95, {
		K(0, OPEN, "Windup"),
		K(0.3, { H = { -6, 0, 0 }, RA = { 118, 0, 18 }, RAL = { 66, 0, 0 }, LA = { 20, 0, -36 } }),
		K(0.5, AIM, "Impact"),
		K(1.2, X(AIM, { H = { -2, -12, 12 } })),
		K(1.95, AIM, "End"),
	})
	-- "FinalHold" (0.6 s): the open hand closes; the giant key leaves at 0.6, then recovery.
	local FIST: Spec = X(AIM, { RAL = { 38, 0, 0 }, RH = { -50, 0, 0 } })
	clips.Close = clip(1.3, {
		K(0, AIM, "Windup"),
		K(0.22, X(AIM, { RH = { 45, 0, 0 } })),
		K(0.46, FIST, "Grab"),
		K(0.6, X(FIST, { T = { -9, 24, 0 }, RA = { 92, 0, -4 }, RAL = { 4, 0, 0 } }), "Impact"),
		K(0.82, { T = { -6, 18, 0 }, H = { -4, -16, 10 }, RA = { 66, 0, 6 }, RAL = { 22, 0, 0 } }),
		K(1.3, nil, "End"),
	})

	-- ───────────────────────── FALSE REALITY ─────────────────────────
	-- "Snap" (0.5 s distort + 1.1 s apparitions).
	local SNAPUP: Spec =
		{ H = { -2, -8, 13 }, RA = { 46, 0, 20 }, RAL = { 98, 0, 0 }, RH = { 0, 60, 0 } }
	clips.Snap = clip(0.9, {
		K(0, nil, "Windup"),
		K(0.18, SNAPUP),
		K(0.28, X(SNAPUP, { RH = { -35, 60, 0 } }), "Impact"),
		K(0.34, X(SNAPUP, { RH = { 30, 60, 0 }, RAL = { 90, 0, 0 } })),
		K(0.62, X(SNAPUP, { H = { 0, -8, 17 } })),
		K(0.9, nil, "End"),
	})
	-- "Appear" (0.5 s telegraph): one finger rises to their forehead; the burst fires at 0.5.
	local FINGER: Spec = {
		pF = 0.2,
		T = { -7, 14, 0 },
		H = { -2, -12, 14 },
		RA = { 104, 0, -6 },
		RAL = { 8, 0, 0 },
		R = { 0.5, 0, 5 },
	}
	clips.TouchForehead = clip(1.2, {
		K(0, nil, "Windup"),
		K(0.3, { T = { 0, -4, 0 }, H = { -8, 3, 8 }, RA = { 62, 0, 14 }, RAL = { 64, 0, 0 } }),
		K(0.5, FINGER, "Impact"),
		K(0.78, X(FINGER, { RH = { -18, 0, 0 } })),
		K(1.2, nil, "End"),
	})

	-- ───────────────────────── THE FORBIDDEN DOOR ─────────────────────────
	-- "Summon" (0.8 s): palm presses down, then draws the door up out of the ground.
	local RAISED: Spec = {
		T = { 3, 0, 0 },
		H = { 4, 0, 6 },
		RA = { 76, 0, 14 },
		RAL = { 24, 0, 0 },
		RH = { 0, 90, 0 },
	}
	clips.DoorSummon = clip(0.8, {
		K(0, nil, "Windup"),
		K(0.24, {
			T = { -8, 0, 0 },
			H = { -16, 0, 0 },
			RA = { 30, 0, 8 },
			RAL = { 8, 0, 0 },
			RH = { 45, 0, 0 },
		}),
		K(0.62, RAISED, "Impact"),
		K(0.8, X(RAISED, { RA = { 80, 0, 14 } }), "End"),
	})
	-- "Unlock" (0.8 s) + "Open" (2.2 s pull): turns an invisible key, then holds the door open.
	local HOLDKEY: Spec =
		{ T = { -3, 10, 0 }, H = { -2, -9, 9 }, RA = { 86, 0, -2 }, RAL = { 10, 0, 0 } }
	local TURNED: Spec = X(HOLDKEY, { RH = { 0, -85, 0 } })
	clips.DoorUnlock = clip(3.0, {
		K(0, RAISED, "Windup"),
		K(0.4, X(HOLDKEY, { RH = { 0, 25, 0 } })),
		K(0.65, TURNED, "Impact"),
		K(1.2, X(TURNED, { H = { -10, -9, 4 } })),
		K(2.2, X(TURNED, { H = { -14, -9, 15 } })),
		K(3.0, X(TURNED, { H = { -14, -9, 15 } }), "End"),
	})
	-- "Close" (0.4 s): a small dismissive swing of the hand.
	local SHUT: Spec =
		{ T = { -4, -12, 0 }, H = { -8, 10, 6 }, RA = { 80, 0, -34 }, RAL = { 30, 0, 0 } }
	clips.DoorClose = clip(0.42, {
		K(0, TURNED, "Windup"),
		K(0.16, { T = { 0, 18, 0 }, H = { -4, -16, 9 }, RA = { 82, 0, 40 }, RAL = { 18, 0, 0 } }),
		K(0.4, SHUT, "Impact"),
		K(0.42, SHUT, "End"),
	})
	-- "Lock": key turns at 0.2, waits out Door.Locked (1.8 s, "Release"), then recovery (0.6 s).
	local LOCKED: Spec =
		{ H = { -14, 0, 10 }, RA = { 66, 0, 0 }, RAL = { 30, 0, 0 }, RH = { 0, 80, 0 } }
	clips.DoorLock = clip(2.4, {
		K(0, SHUT, "Windup"),
		K(0.1, X(LOCKED, { RH = { 0, -30, 0 } })),
		K(0.2, LOCKED, "Impact"),
		K(0.55, SMILE),
		K(1.62, X(SMILE, { H = { -16, 0, 16 } })),
		K(1.8, {
			T = { 6, 0, 0 },
			H = { 8, 0, 0 },
			RA = { 30, 0, 48 },
			RAL = { 20, 0, 0 },
			LA = { 30, 0, -48 },
			LAL = { 20, 0, 0 },
		}, "Release"),
		K(2.4, nil, "End"),
	})

	-- ───────────────────────── THE 2011 CONFESSION ─────────────────────────
	-- "Windup" (0.45 s): key drawn to the shoulder, then offered into their chest.
	local HELD: Spec = {
		pF = 0.3,
		py = -0.14,
		R = { 0.7, 0, 5 },
		T = { -7, 22, 0 },
		H = { -4, -19, 10 },
		RA = { 88, 0, -4 },
		RAL = { 8, 0, 0 },
	}
	clips.GrabKey = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.28, { T = { 2, -18, 0 }, H = { -8, 16, 4 }, RA = { 30, 0, 18 }, RAL = { 112, 0, 0 } }),
		K(0.45, HELD, "Grab"),
		K(0.5, HELD, "End"),
	})
	-- "Miss" (1.2 s): looks at the empty hand, puzzled.
	clips.GrabMiss = clip(1.2, {
		K(0, HELD),
		K(0.12, X(HELD, { pF = 0.55, T = { -13, 28, 0 } }), "Impact"),
		K(0.48, { H = { -18, -8, 20 }, RA = { 38, 0, 6 }, RAL = { 84, 0, 0 }, RH = { 0, 80, 0 } }),
		K(
			0.85,
			{ H = { -14, -8, 26 }, RA = { 38, 0, 6 }, RAL = { 86, 0, 0 }, RH = { 0, 40, 0 } },
			"Recovery"
		),
		K(1.2, nil, "End"),
	})
	-- "Begin": frozen in place with the key turned, barely breathing.
	clips.ConfessionHold = clip(
		3.0,
		loop(3.0, 18, function(p)
			local br = sin(TAU * p)
			return X(HELD, {
				T = { -7 + br, 22, 0 },
				H = { -6, -19, 12 + 4 * bump(p, 0.4, 0.8) },
				RH = { 0, -70, 0 },
			})
		end),
		true
	)

	-- ───────────────────────── awakening (Phases 2.0 / 3.0 / 5.0 / 7.0 / 8.5, pop 7.9) ─────────────────────────
	local STARE: Spec = X(AWAKE, { H = { -22, 0, 0 } })
	local GRIN: Spec = X(AWAKE, { H = { 0, 0, 16 } })
	local KEYUP: Spec =
		{ H = { -18, 0, 8 }, RA = { 44, 0, 0 }, RAL = { 88, 0, 0 }, RH = { 0, 80, 0 } }
	-- 0 .. 2.0: head down, then it lifts slowly into the smile.
	clips.AwakenSmile = clip(2.0, {
		K(0, KEYUP, "Windup"),
		K(0.7, X(KEYUP, { H = { -26, 0, 0 } })),
		K(1.5, X(KEYUP, { H = { 2, 0, 18 } }), "Impact"),
		K(2.0, X(KEYUP, { H = { 0, 0, 16 } }), "End"),
	})
	-- 2.0 .. 3.0: the hand opens and the key falls.
	clips.AwakenDropKey = clip(1.0, {
		K(0, X(KEYUP, { H = { 0, 0, 16 } }), "Windup"),
		K(0.3, X(KEYUP, { H = { -10, 0, 8 }, RA = { 52, 0, 6 }, RH = { 0, 0, 0 } })),
		K(
			0.45,
			X(KEYUP, { H = { -20, 0, 6 }, RA = { 52, 0, 12 }, RH = { 55, -60, 0 } }),
			"Release"
		),
		K(1.0, STARE, "End"),
	})
	-- 3.0 .. 5.0: both hands rise from the sides as everything lifts.
	local ASCEND: Spec = {
		py = 0.05,
		T = { 10, 0, 0 },
		H = { 16, 0, 0 },
		RA = { 20, 0, 102 },
		RAL = { 18, 0, 0 },
		RH = { 0, 90, 0 },
		LA = { 20, 0, -102 },
		LAL = { 18, 0, 0 },
		LH = { 0, -90, 0 },
	}
	clips.AwakenRaise = clip(2.0, {
		K(0, STARE, "Windup"),
		K(0.4, X(STARE, { py = -0.14, H = { -26, 0, 0 } })),
		K(1.55, ASCEND, "Impact"),
		K(2.0, X(ASCEND, { RA = { 22, 0, 108 }, LA = { 22, 0, -108 }, H = { 18, 0, 6 } }), "End"),
	})
	-- 5.0 .. 7.0: hands fall to one invisible key, which turns.
	local KEYED: Spec = {
		T = { -4, 8, 0 },
		H = { -10, -7, 10 },
		RA = { 84, 0, -8 },
		RAL = { 14, 0, 0 },
		LA = { 10, 0, -14 },
	}
	clips.AwakenLock = clip(2.0, {
		K(0, ASCEND, "Windup"),
		K(0.7, X(KEYED, { RH = { 0, 40, 0 } })),
		K(1.15, X(KEYED, { RH = { 0, -90, 0 } }), "Impact"),
		K(1.6, X(KEYED, { RH = { 0, -90, 0 }, H = { -18, -7, 4 } })),
		K(2.0, STARE, "End"),
	})
	-- 7.0 .. 8.5: a slow reach toward the viewer / exit; the blast is at 0.9.
	local REACH: Spec = {
		pF = 0.35,
		py = -0.2,
		R = { 0.9, 0, 6 },
		T = { -14, 20, 0 },
		H = { 6, -17, 14 },
		RA = { 96, 0, -4 },
		RAL = { 2, 0, 0 },
		RH = { 40, 0, 0 },
	}
	clips.ReachExit = clip(1.5, {
		K(0, STARE, "Windup"),
		K(0.6, REACH),
		K(0.9, X(REACH, { pF = 0.5, T = { -18, 24, 0 }, RH = { -40, 0, 0 } }), "Impact"),
		K(1.15, X(REACH, { H = { 0, -17, 18 } })),
		K(1.5, GRIN, "End"),
	})

	-- landing: a deep crouch that unfolds slowly into a straight, unbothered stance
	local CROUCH: Spec = {
		py = -0.9,
		pF = 0.3,
		T = { -28, 0, 0 },
		H = { -14, 0, 0 },
		RA = { 30, 0, 36 },
		LA = { 30, 0, -36 },
	}
	clips.SovereignLand = clip(1.1, {
		K(0, CROUCH, "Impact"),
		K(0.35, X(CROUCH, { py = -0.75, H = { 4, 0, 0 } })),
		K(1.1, STARE, "End"),
	})
	-- down on one knee on the summit: head bowed, then slowly raised
	local ONEKNEE: Spec = {
		py = -1.15,
		R = { 0.85, 0, 8 },
		L = { -1.0, 0, 7 },
		T = { -10, 0, 0 },
		H = { -4, 0, 4 },
		RA = { 44, 0, 8 },
		RAL = { 46, 0, 0 },
		LA = { 4, 0, -14 },
	}
	local BOWED: Spec = X(ONEKNEE, { T = { -20, 0, 0 }, H = { -32, 0, 0 } })
	clips.SovereignKneel = clip(8.0, {
		K(0, BOWED, "Windup"),
		K(1.4, BOWED),
		K(2.4, ONEKNEE, "Impact"),
		K(8.0, ONEKNEE, "End"),
	})
	-- one hand drifts up to his mouth and stays there while he looks at you
	local MOUTH: Spec = X(ONEKNEE, {
		T = { 0, -6, 0 },
		H = { -8, -34, 14 },
		RA = { 80, 44, -22 },
		RAL = { 134, 0, 0 },
	})
	clips.SovereignHand = clip(3.5, {
		K(0, ONEKNEE, "Windup"),
		K(0.9, MOUTH, "Impact"),
		K(2.2, X(MOUTH, { H = { -10, -38, 17 } })),
		K(3.5, X(MOUTH, { H = { -10, -38, 15 } }), "End"),
	})

	-- ───────────────────────── the clash ─────────────────────────
	local DOMINATE: Spec = {
		pF = 0.15,
		T = { -4, 18, 0 },
		H = { -8, -16, 12 },
		R = { 0.6, 0, 7 },
		L = { -0.5, 0, 7 },
		RA = { 90, 0, -4 },
		RAL = { 8, 0, 0 },
		RH = { 55, 0, 0 },
	}
	clips.ClashCommand = clip(1.0, {
		K(0, nil, "Windup"),
		K(0.35, { T = { 4, -12, 0 }, H = { -18, 10, 0 }, RA = { 24, 0, 30 }, RAL = { 100, 0, 0 } }),
		K(0.6, DOMINATE, "Impact"),
		K(1.0, X(DOMINATE, { H = { -8, -16, 16 } }), "End"),
	})
	-- Struggle: still one-handed, but now the arm shakes and he has to lean into it.
	clips.ClashStruggle = clip(
		1.2,
		loop(1.2, 36, function(p)
			local push = sin(TAU * p)
			local shake = sin(TAU * p * 9)
			return X(DOMINATE, {
				pF = 0.2 + 0.18 * push,
				py = -0.24,
				T = { -9 - 4 * push, 18 + 1.5 * shake, 0 },
				H = { -10 + 2 * push, -16, 9 },
				RA = { 90 + 2 * shake, 0, -4 + 1.5 * shake },
				RAL = { 14 - 8 * push, 0, 0 },
				LA = { -12, 0, -24 - 2 * shake },
			})
		end),
		true
	)
	clips.ClashVictory = clip(3.0, {
		K(0, DOMINATE, "Windup"),
		K(0.4, X(DOMINATE, { pF = -0.1, T = { 3, -18, 0 }, RAL = { 90, 0, 0 } })),
		K(
			0.6,
			X(DOMINATE, { pF = 0.55, py = -0.22, T = { -14, 30, 0 }, H = { 0, -27, 6 } }),
			"Impact"
		),
		K(1.2, X(DOMINATE, { pF = 0.4, T = { -10, 26, 0 } })),
		K(1.9, { H = { -20, 0, 0 } }),
		K(2.5, X(GRIN, { H = { 4, 0, 20 } })),
		K(3.0, GRIN, "End"),
	})

	-- Rare idle: lifts a key to eye level, turns it over, tilts his head at it.
	local STUDY: Spec =
		{ T = { -3, 4, 0 }, H = { -8, -8, 10 }, RA = { 58, 0, -10 }, RAL = { 88, 0, 0 } }
	clips.KeyExamine = clip(4.0, {
		K(0, nil),
		K(0.8, X(STUDY, { RH = { 0, 60, 0 } })),
		K(1.7, X(STUDY, { RH = { 0, -50, 0 }, H = { -6, -8, 24 } })),
		K(2.7, X(STUDY, { RH = { 0, 30, 0 }, H = { -10, -8, -9 } })),
		K(3.3, X(STUDY, { RA = { 30, 0, 4 }, RAL = { 40, 0, 0 } })),
		K(4.0, nil, "End"),
	}, false, MOVEMENT)

	return clips
end
