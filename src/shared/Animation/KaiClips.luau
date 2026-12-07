--!strict
-- Kai Cenat's procedural R15 clips (his own animation identity). Registered by Clips.luau as "kai_cenat_<Name>".
-- Temporary authoring format: Studio/local KeyframeSequences, exactly like Speed and CaseOh until the Blender pipeline
-- lands. NONE of these are published Roblox animations: see docs/KAI_CENAT.md for the publication + marker steps.
--
-- Identity: light, springy, never still. Knees always soft, a constant 2-beat bounce in the idle, shoulders that roll,
-- quick footwork, hands that stay high and loose. Dances are parametric loops on a 4-beat bar (128 BPM = 1.875 s) so
-- every dancer (Kai, Speed, CaseOh, anyone) that plays the same bar at the same server time stays in sync.
-- Conventions (same as Clips.luau): joints are named by Part1; angles in degrees; +rx swings a limb forward; torso +ry
-- turns the RIGHT side forward; right arm +rz = out, left arm -rz = out. Markers sit on contact frames:
-- Windup, Hit/Impact, Jump, Land, Grab, Slam, CounterStart/End, ProjectileRelease, DanceStart/End, BeatDrop,
-- ClipStart/Capture/Release, Recovery, End.
return function(h: { [string]: any }): { [string]: any }
	local F = h.F
	local mk = h.mk
	local gait = h.gait
	local LIN = h.LIN
	local TAU: number = h.TAU
	local A4 = h.A4

	local MOVEMENT = Enum.AnimationPriority.Movement
	local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs

	local BASE: { [string]: any } = {
		py = -0.28,
		hip = { 0, 8, 0 },
		R = { 0.6, 0, 9 },
		L = { -0.5, 0, 9 },
		T = { -4, 8, 0 },
		RA = { 38, 0, 16 },
		RAL = { 100, 0, 0 },
		LA = { 52, 0, -12 },
		LAL = { 96, 0, 0 },
	}
	local function X(...: { [string]: any }): { [string]: any }
		local out: { [string]: any } = {}
		for _, t in { ... } do
			for k, v in t do
				out[k] = v
			end
		end
		return out
	end
	-- Head keeps eyes down-range: yaw counters the pelvis + chest twist. Hp pitch, Hr roll, Hy extra yaw.
	local function C(over: { [string]: any }?): { [string]: any }
		local spec = X(BASE, over or {})
		if not spec.H then
			local tw: number = spec.T[2] + spec.hip[2]
			spec.H = { spec.Hp or 4, -tw * 0.9 + (spec.Hy or 0), spec.Hr or 0 }
		end
		return mk(spec)
	end
	local function K(t: number, over: { [string]: any }?, marker: string?)
		return F(t, C(over), marker)
	end
	local function clip(len: number, frames: { any }, looped: boolean?, priority: any?)
		return { Length = len, Looped = looped, Priority = priority or A4, Frames = frames }
	end
	local function loop(len: number, n: number, f: (number) -> { [string]: any }): { any }
		local frames = {}
		for i = 0, n do
			local p = i / n
			table.insert(frames, { T = len * p, Pose = C(f(p)), Ease = LIN })
		end
		return frames
	end
	-- Upper-body-only loop (overlay): only these joints are keyed, so the locomotion legs underneath keep playing.
	local function overlay(len: number, n: number, f: (number) -> { [string]: any }): { any }
		local frames = {}
		for i = 0, n do
			local p = i / n
			local full = C(f(p))
			local pose: { [string]: any } = {}
			for _, j in
				{
					"UpperTorso",
					"Head",
					"RightUpperArm",
					"RightLowerArm",
					"LeftUpperArm",
					"LeftLowerArm",
				}
			do
				pose[j] = full[j]
			end
			table.insert(frames, { T = len * p, Pose = pose, Ease = LIN })
		end
		return frames
	end

	local clips: { [string]: any } = {}
	local BAR = 1.875 -- one 4-beat bar at 128 BPM
	local BEAT = BAR / 4

	-- ───────────────────────── locomotion ─────────────────────────
	-- Idle: soft knees, a bounce on every beat-pair, shoulders alternating, a quick head nod, occasional foot tap.
	clips.FightStance = clip(
		1.875,
		loop(1.875, 30, function(p)
			local ph = TAU * p
			local bn = abs(sin(ph * 2)) -- bounce (2 per loop)
			local sw = sin(ph) -- shoulder alternation
			local sw2 = sin(ph * 2)
			local tap = if p > 0.6 and p < 0.8 then sin(pi * (p - 0.6) / 0.2) else 0
			return {
				py = BASE.py + 0.07 * (bn - 0.5),
				px = 0.05 * sw,
				hip = { 0, 8, 2 * sw },
				R = { 0.6 + 0.35 * tap, 0, 9 },
				L = { -0.5, 0, 9 },
				T = { -4 + 1.5 * sw2, 8 + 2 * sw, -2.5 * sw },
				Hp = 4 + 2.5 * bn,
				Hr = 1.5 * sw,
				RA = { 38 + 5 * sw, 0, 16 + 3 * sw2 },
				RAL = { 100 - 4 * sw, 0, 0 },
				LA = { 52 - 5 * sw, 0, -12 - 3 * sw2 },
				LAL = { 96 + 4 * sw, 0, 0 },
			}
		end),
		true,
		MOVEMENT
	)
	-- Awakened stance: the same bounce, but bigger and on the beat, chain-swing arms, wider grin-tilt of the head.
	clips.FightStanceAwakened = clip(
		BAR,
		loop(BAR, 30, function(p)
			local ph = TAU * p
			local b = abs(sin(ph * 2))
			local sw = sin(ph * 2)
			local sw1 = sin(ph)
			return {
				py = BASE.py - 0.03 + 0.1 * (b - 0.5),
				px = 0.08 * sw1,
				hip = { 0, 10, 4 * sw1 },
				R = { 0.65, 0, 11 },
				L = { -0.55, 0, 11 },
				T = { -6 + 3 * b, 10 + 4 * sw, -4 * sw1 },
				Hp = 2 + 4 * b,
				Hr = 4 * sw1,
				RA = { 46 + 14 * sw, 0, 22 + 6 * b },
				RAL = { 92 - 12 * sw, 0, 0 },
				LA = { 46 - 14 * sw, 0, -22 - 6 * b },
				LAL = { 92 + 12 * sw, 0, 0 },
			}
		end),
		true,
		MOVEMENT
	)
	clips.Walk = clip(
		0.62,
		gait({
			len = 0.62,
			n = 16,
			amp = 34,
			mid = 2,
			kStance = 12,
			kSwing = 64,
			kLoad = 16,
			lean = 4,
			legOut = 6,
			sink = 0.07,
			bob = 0.1,
			hipYaw = 9,
			hipRoll = 6,
			sway = 0.16,
			torsoYaw = 14,
			blade = 6,
			shoulderRoll = 12,
			chestPop = 5,
			shrug = 0.12,
			armMid = 30,
			armSwing = 20,
			armOut = 14,
			armFlare = 5,
			elbowMid = 96,
			elbowAmp = 10,
			headPitch = 5,
			nod = 3,
			headTilt = 5,
			headLook = 0.8,
		}),
		true,
		MOVEMENT
	)
	clips.WalkBack = clip(
		0.7,
		gait({
			len = 0.7,
			n = 14,
			dir = -1,
			amp = 26,
			mid = -2,
			kStance = 14,
			kSwing = 52,
			kLoad = 12,
			lean = -3,
			legOut = 8,
			sink = 0.08,
			bob = 0.09,
			hipYaw = 6,
			hipRoll = 6,
			sway = 0.14,
			blade = 8,
			torsoYaw = 8,
			shoulderRoll = 8,
			armMid = 40,
			armSwing = 10,
			armOut = 14,
			elbowMid = 100,
			elbowAmp = 6,
			headPitch = 5,
			nod = 2,
			headLook = 1.0,
		}),
		true,
		MOVEMENT
	)
	-- Strafes are dance footwork: crossover-tap steps with a shoulder shimmy.
	local function strafe(side: number): { any }
		return loop(0.6, 14, function(p)
			local ph = TAU * p
			local c1, s1 = cos(ph), sin(ph)
			local b = abs(sin(ph))
			return {
				py = BASE.py + 0.05 - 0.1 * b,
				px = side * 0.1 * s1,
				hip = { 0, 8 + 6 * c1, -side * 6 + 6 * s1 },
				R = { 0.45 + 0.5 * math.max(0, s1), 0, 9 + side * 6 * (1 + c1) },
				L = { -0.5 + 0.5 * math.max(0, -s1), 0, 9 + side * 6 * (1 - c1) },
				T = { -5 + 2 * b, 8 - 5 * c1, side * 4 * s1 },
				Hp = 5,
				Hr = -side * 3,
				RA = { 38 + 14 * s1, 0, 18 },
				RAL = { 96 - 8 * s1, 0, 0 },
				LA = { 52 - 14 * s1, 0, -14 },
				LAL = { 94 + 8 * s1, 0, 0 },
			}
		end)
	end
	clips.StrafeL = clip(0.6, strafe(-1), true, MOVEMENT)
	clips.StrafeR = clip(0.6, strafe(1), true, MOVEMENT)
	clips.Run = clip(
		0.46,
		gait({
			len = 0.46,
			n = 12,
			amp = 44,
			mid = 8,
			lift = 14,
			kStance = 18,
			kSwing = 96,
			kLoad = 26,
			lean = 14,
			legOut = 5,
			sink = 0.06,
			bob = 0.14,
			hipYaw = 10,
			hipRoll = 7,
			sway = 0.12,
			torsoYaw = 20,
			torsoLean = 10,
			shoulderRoll = 14,
			chestPop = 6,
			shrug = 0.12,
			armMid = 10,
			armSwing = 66,
			armOut = 10,
			elbowMid = 86,
			elbowAmp = 16,
			headPitch = 14,
			nod = 4,
			headTilt = 6,
			headLook = 0.9,
		}),
		true,
		MOVEMENT
	)
	clips.Land = clip(0.3, {
		K(0, { py = 0.06, RA = { 30, 0, 36 }, LA = { 30, 0, -36 } }),
		K(0.06, {
			py = -0.7,
			pF = 0.05,
			T = { -18, 4, 0 },
			Hp = 12,
			R = { 0.7, 0, 13 },
			L = { -0.6, 0, 13 },
			RA = { 36, 0, 44 },
			LA = { 36, 0, -44 },
		}, "Impact"),
		K(0.16, { py = -0.5, T = { -10, 6, 0 } }),
		K(0.3, nil),
	}, false, A4)

	-- ───────────────────────── M1 chain ─────────────────────────
	-- 1: quick right jab. 2: fast left cross. 3: rotating body punch with a skip-step. 4: spinning kick finisher.
	clips.M1_1 = clip(0.34, {
		K(0, nil, "Windup"),
		K(0.05, {
			pF = -0.1,
			hip = { 0, -6, 0 },
			T = { -3, -8, 0 },
			RA = { 8, 0, 14 },
			RAL = { 120, 0, 0 },
		}),
		K(0.11, {
			pF = 0.36,
			py = -0.34,
			hip = { -2, 26, 0 },
			R = { 1.0, 0, 9 },
			T = { -8, 28, 0 },
			Hp = 8,
			RA = { 84, 0, -2 },
			RAL = { 4, 0, 0 },
		}, "Impact"),
		K(0.19, {
			pF = 0.34,
			hip = { -2, 26, 0 },
			T = { -8, 28, 0 },
			RA = { 80, 0, -2 },
			RAL = { 6, 0, 0 },
		}),
		K(0.34, nil, "End"),
	})
	clips.M1_2 = clip(0.34, {
		K(0, nil, "Windup"),
		K(0.05, {
			pF = -0.1,
			hip = { 0, 22, 0 },
			T = { -3, 22, 0 },
			LA = { 12, 0, -10 },
			LAL = { 122, 0, 0 },
		}),
		K(0.11, {
			pF = 0.4,
			py = -0.36,
			hip = { -2, -26, 0 },
			L = { 0.2, 0, 9 },
			R = { 0.2, 0, 9 },
			T = { -8, -30, 0 },
			Hp = 8,
			LA = { 86, 0, 2 },
			LAL = { 4, 0, 0 },
			RA = { 50, 0, 18 },
		}, "Impact"),
		K(0.19, {
			pF = 0.36,
			hip = { -2, -26, 0 },
			T = { -8, -30, 0 },
			LA = { 82, 0, 2 },
			LAL = { 6, 0, 0 },
		}),
		K(0.34, nil, "End"),
	})
	clips.M1_3 = clip(0.42, {
		K(0, nil, "Windup"),
		K(0.07, {
			pF = -0.22,
			py = -0.5,
			hip = { 4, -22, 0 },
			R = { 0.3, 0, 10 },
			L = { -0.9, 0, 10 },
			T = { 4, -26, 0 },
			RA = { 10, 0, 22 },
			RAL = { 110, 0, 0 },
		}),
		K(0.15, {
			pF = 0.5,
			py = -0.58,
			hip = { -8, 42, 0 },
			R = { 1.3, 0, 12 },
			L = { -0.4, 0, 12 },
			T = { -18, 46, 0 },
			Hp = 14,
			RA = { 52, 0, -6 },
			RAL = { 18, 0, 0 },
			LA = { 30, 0, -22 },
		}, "Impact"),
		K(0.26, {
			pF = 0.4,
			hip = { -6, 36, 0 },
			T = { -14, 40, 0 },
			RA = { 48, 0, -4 },
			RAL = { 22, 0, 0 },
		}),
		K(0.42, nil, "End"),
	})
	clips.M1_4 = clip(0.95, {
		K(0, nil, "Windup"),
		K(0.1, {
			pF = -0.1,
			py = -0.62,
			hip = { 0, -34, 0 },
			R = { 0.2, 0, 12 },
			L = { -0.7, 0, 12 },
			T = { 0, -40, 0 },
			RA = { 30, 0, 36 },
			LA = { 30, 0, -36 },
		}),
		K(0.2, {
			py = -0.2,
			pF = 0.1,
			hip = { 0, 150, 0 },
			R = { 1.5, 0, 14, 10 },
			L = { -0.1, 0, 10 },
			T = { -6, 160, 0 },
			Hp = 6,
			RA = { 40, 0, 62 },
			LA = { 40, 0, -62 },
		}),
		K(0.3, {
			py = -0.12,
			pF = 0.5,
			hip = { -6, 300, 0 },
			R = { 1.9, 0, 6, 28 },
			L = { -0.15, 0, 9 },
			T = { -10, 320, 0 },
			Hp = 8,
			RA = { 30, 0, 70 },
			LA = { 30, 0, -70 },
		}, "Impact"),
		K(0.46, {
			py = -0.4,
			pF = 0.3,
			hip = { 0, 352, 0 },
			T = { -8, 354, 0 },
			RA = { 36, 0, 44 },
			LA = { 36, 0, -44 },
		}),
		K(0.7, { py = -0.46, hip = { 0, 366, 0 }, T = { -8, 368, 0 } }, "Recovery"),
		K(0.95, nil, "End"),
	})
	clips.Uppercut = clip(0.8, {
		K(0, nil, "Windup"),
		K(0.12, {
			py = -0.92,
			hip = { -6, -8, 0 },
			R = { 0.8, 0, 12 },
			T = { -14, -12, 0 },
			Hp = 12,
			RA = { -20, 0, 10 },
			RAL = { 100, 0, 0 },
		}),
		K(0.22, {
			py = -0.05,
			pF = 0.3,
			hip = { -4, 24, 0 },
			T = { 8, 26, 0 },
			Hp = -10,
			RA = { 170, 0, 6 },
			RAL = { 20, 0, 0 },
		}, "Impact"),
		K(0.4, { py = -0.2, T = { 4, 20, 0 }, RA = { 150, 0, 8 }, RAL = { 40, 0, 0 } }),
		K(0.8, nil, "End"),
	})
	clips.Downslam = clip(0.8, {
		K(0, nil, "Windup"),
		K(0.1, {
			py = 0.1,
			hip = { 8, 0, 0 },
			T = { 10, 0, 0 },
			Hp = -8,
			RA = { 160, 0, 8 },
			LA = { 160, 0, -8 },
			RAL = { 40, 0, 0 },
			LAL = { 40, 0, 0 },
		}),
		K(0.2, {
			py = -0.8,
			pF = 0.5,
			hip = { -16, 0, 0 },
			T = { -40, 0, 0 },
			Hp = 20,
			RA = { 40, 0, 6 },
			LA = { 40, 0, -6 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}, "Impact"),
		K(0.5, { py = -0.6, T = { -22, 0, 0 } }),
		K(0.8, nil, "End"),
	})
	clips.Block = clip(
		0.9,
		loop(0.9, 6, function(p)
			local b = sin(TAU * p)
			return {
				py = -0.45,
				hip = { 0, 4, 0 },
				T = { -12 - b, 4, 0 },
				Hp = 12,
				RA = { 78 + 2 * b, 0, -10 },
				RAL = { 118, 0, 0 },
				LA = { 78 - 2 * b, 0, 10 },
				LAL = { 118, 0, 0 },
			}
		end),
		true,
		A4
	)

	-- ───────────────────────── dashes ─────────────────────────
	clips.DashF = clip(0.7, {
		K(0, nil, "Windup"),
		K(0.05, {
			pF = 0.6,
			py = -0.52,
			hip = { -22, 0, 0 },
			R = { 1.5, 0.3, 8 },
			L = { -1.4, 0.2, 8 },
			T = { -16, 0, 0 },
			Hp = 16,
			RA = { -40, 0, 20 },
			LA = { -40, 0, -20 },
			RAL = { 40, 0, 0 },
			LAL = { 40, 0, 0 },
		}),
		K(0.3, {
			pF = 0.5,
			py = -0.45,
			hip = { -18, 0, 0 },
			T = { -14, 0, 0 },
			RA = { -30, 0, 24 },
			LA = { -30, 0, -24 },
		}),
		K(0.7, nil, "End"),
	})
	clips.DashB = clip(0.5, { -- a quick hop back
		K(0, nil, "Windup"),
		K(
			0.08,
			{ py = -0.7, pF = -0.15, T = { -4, 0, 0 }, RA = { 70, 0, 14 }, LA = { 70, 0, -14 } }
		),
		K(0.2, {
			py = 0.12,
			pF = -0.25,
			R = { -0.2, 0, 8 },
			L = { -0.2, 0, 8 },
			T = { 6, 0, 0 },
			Hp = -4,
			RA = { 90, 0, 22 },
			LA = { 90, 0, -22 },
		}),
		K(0.36, { py = -0.55, T = { -6, 0, 0 } }),
		K(0.5, nil, "End"),
	})
	local function sideDash(side: number)
		return clip(0.55, {
			K(0, nil, "Windup"),
			K(0.08, {
				py = -0.5,
				hip = { 0, 8, -side * 8 },
				R = { 0.3, 0, 12 + side * 12 },
				L = { -0.3, 0, 12 - side * 12 },
				T = { -6, 8, side * 10 },
				RA = { 40, 0, 40 },
				LA = { 50, 0, -40 },
			}),
			K(0.2, {
				py = -0.38,
				hip = { 0, 12, side * 6 },
				R = { 0.5, 0, 9 },
				L = { -0.4, 0, 9 },
				T = { -5, 10, -side * 8 },
				RA = { 58, 0, 24 },
				LA = { 38, 0, -24 },
			}),
			K(0.38, { py = -0.3, RA = { 44, 0, 18 }, LA = { 54, 0, -14 } }),
			K(0.55, nil, "End"),
		})
	end
	clips.DashL = sideDash(-1)
	clips.DashR = sideDash(1)

	-- ───────────────────────── hit reactions / ragdoll recovery ─────────────────────────
	clips.Flinch = clip(0.4, {
		K(0, nil),
		K(
			0.05,
			{ py = -0.4, T = { 10, -10, 4 }, Hp = -10, RA = { 20, 0, 30 }, LA = { 30, 0, -34 } }
		),
		K(0.4, nil),
	})
	clips.Stagger = clip(1.0, {
		K(0, nil),
		K(0.08, {
			py = -0.5,
			pF = -0.2,
			T = { 18, -14, 6 },
			Hp = -16,
			RA = { 10, 0, 40 },
			LA = { 20, 0, -40 },
		}),
		K(0.5, { py = -0.45, pF = -0.1, T = { 8, 0, 0 }, Hp = -4 }),
		K(1.0, nil),
	})
	clips.GetUp = clip(1.0, {
		K(0, { py = -1.2, hip = { 40, 0, 0 }, T = { 30, 0, 0 }, Hp = 10 }),
		K(0.4, { py = -0.8, hip = { 20, 0, 0 }, T = { 12, 0, 0 } }),
		K(0.7, { py = -0.35 }),
		K(1.0, nil, "End"),
	})

	-- ───────────────────────── passive dances ─────────────────────────
	-- A forced dance recovery loops one of these (server picks the variant; level sets speed and gestures).
	-- Dance1: shoulder shimmy. Dance2: side-step arm swing. Dance3: spinning arm pump. Dance4: full hype with a jump.
	clips.Dance1 = clip(
		BAR / 2,
		loop(BAR / 2, 16, function(p)
			local ph = TAU * p
			local s, b = sin(ph * 2), abs(sin(ph * 2))
			return {
				py = BASE.py - 0.08 * b,
				hip = { 0, 8, 3 * s },
				T = { -6 + 3 * b, 8 + 6 * s, 5 * s },
				Hp = 6 + 4 * b,
				Hr = 6 * s,
				RA = { 48, 0, 20 + 8 * s },
				RAL = { 88, 0, 0 },
				LA = { 48, 0, -20 + 8 * s },
				LAL = { 88, 0, 0 },
			}
		end),
		true,
		A4
	)
	clips.Dance2 = clip(
		BAR / 2,
		loop(BAR / 2, 16, function(p)
			local ph = TAU * p
			local s, c, b = sin(ph), cos(ph), abs(sin(ph * 2))
			return {
				py = BASE.py - 0.1 * b,
				px = 0.25 * s,
				hip = { 0, 10, 6 * s },
				R = { 0.4 + 0.5 * math.max(0, s), 0, 10 + 8 * (1 + c) },
				L = { -0.4 + 0.5 * math.max(0, -s), 0, 10 + 8 * (1 - c) },
				T = { -6, 10 + 14 * s, 8 * s },
				Hp = 6,
				Hr = 8 * s,
				RA = { 70 + 50 * s, 0, 30 },
				RAL = { 70, 0, 0 },
				LA = { 70 - 50 * s, 0, -30 },
				LAL = { 70, 0, 0 },
			}
		end),
		true,
		A4
	)
	clips.Dance3 = clip(
		BAR / 2,
		loop(BAR / 2, 18, function(p)
			local ph = TAU * p
			local s, b = sin(ph), abs(sin(ph * 2))
			local pump = sin(ph * 2)
			return {
				py = BASE.py - 0.12 * b,
				hip = { 0, 8 + 30 * s, 0 },
				R = { 0.7 * (1 + s) * 0.5, 0, 12 },
				L = { -0.4, 0, 12 },
				T = { -8, 20 * s, 4 * s },
				Hp = 8,
				Hy = -10 * s,
				RA = { 100 + 60 * pump, 0, 24 },
				RAL = { 60, 0, 0 },
				LA = { 100 - 60 * pump, 0, -24 },
				LAL = { 60, 0, 0 },
			}
		end),
		true,
		A4
	)
	clips.Dance4 = clip(
		BAR,
		loop(BAR, 30, function(p)
			local ph = TAU * p
			local s, b = sin(ph * 2), abs(sin(ph * 2))
			local hop = math.max(0, sin(ph * 4)) -- a hop on every beat
			local cheer = if p > 0.7 then sin(pi * (p - 0.7) / 0.3) else 0 -- celebratory arms-up gesture
			return {
				py = BASE.py + 0.2 * hop - 0.1 * b,
				hip = { 0, 8 + 12 * s, 6 * s },
				R = { 0.5 + 0.6 * hop, 0, 11 },
				L = { -0.5 + 0.4 * hop, 0, 11 },
				T = { -6 - 6 * cheer, 10 + 16 * s, 6 * s },
				Hp = 4 - 24 * cheer,
				Hr = 8 * s,
				RA = { 70 + 90 * cheer + 40 * s, 0, 40 },
				RAL = { 70 - 40 * cheer, 0, 0 },
				LA = { 70 + 90 * cheer - 40 * s, 0, -40 },
				LAL = { 70 - 40 * cheer, 0, 0 },
			}
		end),
		true,
		A4
	)
	-- Upper-body overlays played over locomotion at Hype levels 1-4 ("his idle gets more dance-oriented").
	for lvl = 1, 4 do
		local a = lvl * 0.35
		clips["HypeBob" .. lvl] = clip(
			BAR,
			overlay(BAR, 30, function(p)
				local ph = TAU * p
				local s, b = sin(ph * 2), abs(sin(ph * 4))
				return {
					T = { -4 + 3 * a * b, 8 + 5 * a * s, 3 * a * s },
					Hp = 4 + 4 * a * b,
					Hr = 3 * a * s,
					RA = { 38 + 14 * a * s, 0, 16 + 8 * a * b },
					RAL = { 100 - 10 * a * s, 0, 0 },
					LA = { 52 - 14 * a * s, 0, -12 - 8 * a * b },
					LAL = { 96 + 10 * a * s, 0, 0 },
				}
			end),
			true,
			A4
		)
	end

	-- Awakened idle overlay (upper body only): chain-swing arms and a bigger beat bounce over the locomotion legs.
	clips.AwakenedBob = clip(
		BAR,
		overlay(BAR, 30, function(p)
			local ph = TAU * p
			local sw, b = sin(ph * 2), abs(sin(ph * 2))
			return {
				T = { -6 + 4 * b, 10 + 6 * sw, 4 * sw },
				Hp = 2 + 5 * b,
				Hr = 5 * sw,
				RA = { 50 + 16 * sw, 0, 24 + 8 * b },
				RAL = { 90 - 14 * sw, 0, 0 },
				LA = { 50 - 16 * sw, 0, -24 - 8 * b },
				LAL = { 90 + 14 * sw, 0, 0 },
			}
		end),
		true,
		A4
	)

	-- ───────────────────────── Dance Domain: one shared bar for every character ─────────────────────────
	-- Same bar, same server clock => every dancer is in sync. Per-character bodies below; fallback = universal.
	local function domainDance(style: string): { any }
		return loop(BAR, 30, function(p)
			local ph = TAU * p
			local b4 = abs(sin(ph * 2)) -- beat bounce
			local s2, s1 = sin(ph * 2), sin(ph)
			if style == "ishow_speed" then -- fast, chaotic footwork, flapping arms
				local j = sin(ph * 6)
				return {
					py = BASE.py - 0.12 * b4,
					px = 0.12 * sin(ph * 4),
					hip = { 0, 10 + 16 * sin(ph * 4), 8 * j },
					R = { 0.4 + 0.8 * math.max(0, sin(ph * 4)), 0, 12 },
					L = { -0.4 + 0.8 * math.max(0, -sin(ph * 4)), 0, 12 },
					T = { -8, 14 * s2, 8 * j },
					Hp = 6,
					Hr = 8 * j,
					RA = { 90 + 70 * sin(ph * 4), 0, 40 + 20 * j },
					RAL = { 60, 0, 0 },
					LA = { 90 - 70 * sin(ph * 4), 0, -40 + 20 * j },
					LAL = { 60, 0, 0 },
				}
			elseif style == "caseoh" then -- heavy rhythmic movement, big shoulder bounce, slow steps
				return {
					py = BASE.py - 0.22 * b4,
					px = 0.2 * s1,
					hip = { 0, 8, 7 * s1 },
					R = { 0.5, 0, 14 },
					L = { -0.45, 0, 14 },
					T = { -4 + 6 * b4, 6 * s1, 6 * s1 },
					Hp = 6 + 6 * b4,
					Hr = 5 * s1,
					RA = { 46 + 24 * s2, 0, 28 },
					RAL = { 90, 0, 0 },
					LA = { 46 - 24 * s2, 0, -28 },
					LAL = { 90, 0, 0 },
				}
			elseif style == "kai_cenat" then -- confident full choreography: step-touch, swinging arms, head nods
				local cheer = if p > 0.75 then sin(pi * (p - 0.75) / 0.25) else 0
				return {
					py = BASE.py - 0.1 * b4,
					px = 0.2 * s1,
					hip = { 0, 8 + 14 * s1, 6 * s1 },
					R = { 0.4 + 0.6 * math.max(0, s1), 0, 12 + 8 * (1 + cos(ph)) },
					L = { -0.4 + 0.6 * math.max(0, -s1), 0, 12 + 8 * (1 - cos(ph)) },
					T = { -6 - 8 * cheer, 10 + 16 * s1, 6 * s2 },
					Hp = 6 - 20 * cheer,
					Hr = 7 * s1,
					RA = { 70 + 60 * s2 + 90 * cheer, 0, 36 },
					RAL = { 70 - 30 * cheer, 0, 0 },
					LA = { 70 - 60 * s2 + 90 * cheer, 0, -36 },
					LAL = { 70 - 30 * cheer, 0, 0 },
				}
			end
			-- universal fallback: two-step with a clap-height arm bounce
			return {
				py = BASE.py - 0.12 * b4,
				hip = { 0, 8, 5 * s1 },
				T = { -6, 8 * s1, 4 * s1 },
				Hp = 6,
				RA = { 80 + 30 * s2, 0, 30 },
				RAL = { 80, 0, 0 },
				LA = { 80 - 30 * s2, 0, -30 },
				LAL = { 80, 0, 0 },
			}
		end)
	end
	for _, style in { "ishow_speed", "caseoh", "kai_cenat", "universal" } do
		clips["DomainDance_" .. style] = clip(BAR, domainDance(style), true, A4)
	end
	-- Final-beat pose every dancer snaps to (arms thrown wide, head back).
	clips.DomainFinal = clip(0.5, {
		K(0, { py = -0.3 }),
		K(0.12, { py = -0.7, T = { -10, 0, 0 }, Hp = 10, RA = { 60, 0, 40 }, LA = { 60, 0, -40 } }),
		K(0.28, {
			py = 0.1,
			T = { 12, 0, 0 },
			Hp = -18,
			RA = { 120, 0, 100 },
			RAL = { 10, 0, 0 },
			LA = { 120, 0, -100 },
			LAL = { 10, 0, 0 },
		}, "BeatDrop"),
		K(
			0.5,
			{ py = 0.05, T = { 10, 0, 0 }, Hp = -14, RA = { 110, 0, 96 }, LA = { 110, 0, -96 } }
		),
	}, false, A4)

	-- ───────────────────────── normal moveset ─────────────────────────
	-- JUST GIMME MY MONEY!
	clips.MoneyWind = clip(0.3, {
		K(0, nil, "Windup"),
		K(0.1, {
			pF = 0.3,
			py = -0.5,
			hip = { -4, 14, 0 },
			T = { -14, 16, 0 },
			Hp = 14,
			RA = { 60, 0, 6 },
			RAL = { 120, 0, 0 },
			LA = { 60, 0, -6 },
			LAL = { 120, 0, 0 },
		}),
		K(0.3, { pF = 0.4, py = -0.5, T = { -14, 10, 0 } }),
	}, false, A4)
	local function punchFlurry(
		len: number
	): { any } -- alternating jabs, accelerating via the server's punch events
		return {
			K(0, {
				pF = 0.3,
				py = -0.46,
				T = { -12, 18, 0 },
				RA = { 40, 0, 4 },
				RAL = { 110, 0, 0 },
				LA = { 40, 0, -4 },
				LAL = { 110, 0, 0 },
			}),
			K(len * 0.5, {
				pF = 0.42,
				py = -0.5,
				hip = { -2, 28, 0 },
				T = { -12, 30, 0 },
				RA = { 86, 0, -2 },
				RAL = { 4, 0, 0 },
				LA = { 40, 0, -4 },
				LAL = { 110, 0, 0 },
			}, "Impact"),
			K(
				len,
				{ pF = 0.3, py = -0.46, T = { -12, 18, 0 }, RA = { 40, 0, 4 }, RAL = { 110, 0, 0 } }
			),
		}
	end
	clips.MoneyPunchR = clip(0.22, punchFlurry(0.22), false, A4)
	clips.MoneyPunchL = clip(0.22, {
		K(0, {
			pF = 0.3,
			py = -0.46,
			T = { -12, -18, 0 },
			hip = { 0, -14, 0 },
			RA = { 40, 0, 4 },
			RAL = { 110, 0, 0 },
			LA = { 40, 0, -4 },
			LAL = { 110, 0, 0 },
		}),
		K(0.11, {
			pF = 0.42,
			py = -0.5,
			hip = { -2, -28, 0 },
			T = { -12, -30, 0 },
			LA = { 86, 0, 2 },
			LAL = { 4, 0, 0 },
			RA = { 40, 0, 4 },
			RAL = { 110, 0, 0 },
		}, "Impact"),
		K(0.22, { pF = 0.3, py = -0.46, T = { -12, -18, 0 }, hip = { 0, -14, 0 } }),
	}, false, A4)
	clips.MoneyCrouch = clip(0.28, {
		K(0, nil),
		K(0.22, {
			py = -1.0,
			hip = { -10, 0, 0 },
			R = { 0.9, 0, 12 },
			L = { -0.5, 0, 12 },
			T = { -22, 0, 0 },
			Hp = 18,
			RA = { -10, 0, 20 },
			LA = { -10, 0, -20 },
		}),
		K(
			0.28,
			{ py = -1.0, T = { -22, 0, 0 }, RA = { -10, 0, 20 }, LA = { -10, 0, -20 } },
			"Jump"
		),
	}, false, A4)
	clips.MoneyAir = clip(0.5, {
		K(0, {
			py = 0.4,
			R = { 0.2, 0, 10 },
			L = { -0.2, 0, 10 },
			T = { 6, 0, 0 },
			Hp = -8,
			RA = { 150, 0, 20 },
			LA = { 150, 0, -20 },
			RAL = { 40, 0, 0 },
			LAL = { 40, 0, 0 },
		}),
		K(0.25, {
			py = 0.5,
			hip = { 0, 40, 0 },
			T = { 8, 50, 0 },
			RA = { 170, 0, 24 },
			LA = { 170, 0, -24 },
		}),
		K(0.5, {
			py = 0.4,
			hip = { 10, 0, 0 },
			T = { -4, 0, 0 },
			RA = { 100, 0, 30 },
			LA = { 100, 0, -30 },
		}),
	}, false, A4)
	clips.MoneyLand = clip(0.7, {
		K(0, { py = 0.3 }),
		K(0.07, {
			py = -1.0,
			pF = 0.3,
			hip = { -14, 0, 0 },
			R = { 1.2, 0, 12 },
			L = { -0.4, 0, 12 },
			T = { -30, 0, 0 },
			Hp = 22,
			RA = { 30, 0, 36 },
			LA = { 30, 0, -36 },
		}, "Land"),
		K(0.3, { py = -0.8, T = { -20, 0, 0 } }),
		K(0.7, nil, "End"),
	}, false, A4)
	-- WHERE'S YOUR PROOF?!
	clips.ProofLunge = clip(0.3, {
		K(0, nil, "Windup"),
		K(0.1, {
			pF = 0.5,
			py = -0.6,
			T = { -26, 0, 0 },
			Hp = 22,
			RA = { 110, 0, 20 },
			RAL = { 20, 0, 0 },
			LA = { 110, 0, -20 },
			LAL = { 20, 0, 0 },
		}, "Grab"),
		K(
			0.3,
			{ pF = 0.5, py = -0.6, T = { -26, 0, 0 }, RA = { 106, 0, 10 }, LA = { 106, 0, -10 } }
		),
	}, false, A4)
	clips.ProofMiss = clip(0.9, {
		K(0, { pF = 0.5, py = -0.6, T = { -26, 0, 0 }, RA = { 106, 0, 10 }, LA = { 106, 0, -10 } }),
		K(0.3, {
			pF = 0.6,
			py = -0.8,
			T = { -34, 0, 0 },
			Hp = 24,
			RA = { 60, 0, 20 },
			LA = { 60, 0, -20 },
		}),
		K(0.9, nil, "End"),
	}, false, A4)
	clips.ProofHold = clip(
		0.8,
		loop(0.8, 8, function(p)
			local sh = sin(TAU * p * 3) -- frustrated shaking
			return {
				py = -0.45,
				pF = 0.2,
				T = { -18, 0, 0 },
				Hp = 16 + 3 * sh,
				RA = { 84, 0, 18 },
				RAL = { 30 + 4 * sh, 0, 0 },
				LA = { 84, 0, -18 },
				LAL = { 30 - 4 * sh, 0, 0 },
			}
		end),
		true,
		A4
	)
	clips.ProofSlam = clip(0.5, {
		K(0, {
			py = -0.4,
			T = { -18, 0, 0 },
			RA = { 90, 0, 16 },
			LA = { 90, 0, -16 },
			RAL = { 30, 0, 0 },
			LAL = { 30, 0, 0 },
		}),
		K(0.16, {
			py = -0.1,
			T = { 10, 0, 0 },
			Hp = -8,
			RA = { 165, 0, 12 },
			LA = { 165, 0, -12 },
			RAL = { 20, 0, 0 },
			LAL = { 20, 0, 0 },
		}),
		K(0.3, {
			py = -0.8,
			pF = 0.3,
			hip = { -10, 0, 0 },
			T = { -34, 0, 0 },
			Hp = 18,
			RA = { 60, 0, 14 },
			LA = { 60, 0, -14 },
			RAL = { 14, 0, 0 },
			LAL = { 14, 0, 0 },
		}, "Slam"),
		K(0.5, { py = -0.45, T = { -18, 0, 0 }, RA = { 84, 0, 16 }, LA = { 84, 0, -16 } }),
	}, false, A4)
	clips.ProofBigSlam = clip(0.8, {
		K(0, { py = -0.45, T = { -18, 0, 0 }, RA = { 84, 0, 16 }, LA = { 84, 0, -16 } }),
		K(0.35, {
			py = 0.2,
			hip = { 8, 0, 0 },
			T = { 16, 0, 0 },
			Hp = -14,
			RA = { 178, 0, 10 },
			LA = { 178, 0, -10 },
			RAL = { 14, 0, 0 },
			LAL = { 14, 0, 0 },
		}),
		K(0.5, {
			py = -1.0,
			pF = 0.5,
			hip = { -18, 0, 0 },
			R = { 1.5, 0, 12 },
			T = { -46, 0, 0 },
			Hp = 24,
			RA = { 40, 0, 10 },
			LA = { 40, 0, -10 },
			RAL = { 8, 0, 0 },
			LAL = { 8, 0, 0 },
		}, "Slam"),
		K(0.8, { py = -0.7, T = { -26, 0, 0 } }, "End"),
	}, false, A4)
	-- THAT'S LAPIS!
	clips.LapisInspect = clip( -- relaxed, distracted, block held up to his face
		2.4,
		loop(2.4, 24, function(p)
			local ph = TAU * p
			local sw = sin(ph)
			return {
				py = -0.2,
				hip = { 0, 4, 2 * sw },
				T = { 2, 6 + 3 * sw, 1 },
				Hp = 8 + 3 * sw,
				Hr = 6 * sw,
				RA = { 100 + 3 * sw, 0, 6 },
				RAL = { 90, 0, 0 },
				LA = { 96 - 3 * sw, 0, -6 },
				LAL = { 96, 0, 0 },
			}
		end),
		true,
		A4
	)
	clips.LapisTurn = clip(0.3, {
		K(0, {
			py = -0.2,
			T = { 2, 6, 1 },
			Hp = 8,
			RA = { 100, 0, 6 },
			RAL = { 90, 0, 0 },
			LA = { 96, 0, -6 },
			LAL = { 96, 0, 0 },
		}, "CounterStart"),
		K(0.1, {
			py = -0.35,
			pF = 0.15,
			hip = { 0, 30, 0 },
			T = { -4, 36, 0 },
			Hp = -4,
			Hy = 20,
			RA = { 130, 0, 10 },
			RAL = { 70, 0, 0 },
		}),
		K(0.3, {
			py = -0.4,
			hip = { 0, 30, 0 },
			T = { -4, 36, 0 },
			RA = { 160, 0, 8 },
			RAL = { 50, 0, 0 },
		}),
	}, false, A4)
	clips.LapisSmash = clip(0.45, {
		K(0, {
			py = -0.4,
			hip = { 0, 30, 0 },
			T = { -4, 36, 0 },
			RA = { 160, 0, 8 },
			RAL = { 50, 0, 0 },
		}),
		K(0.12, {
			pF = 0.5,
			py = -0.7,
			hip = { -6, 40, 0 },
			R = { 1.4, 0, 12 },
			T = { -22, 44, 0 },
			Hp = 18,
			RA = { 70, 0, -4 },
			RAL = { 6, 0, 0 },
		}, "Impact"),
		K(
			0.45,
			{ pF = 0.4, py = -0.6, T = { -16, 40, 0 }, RA = { 66, 0, -4 }, RAL = { 10, 0, 0 } },
			"CounterEnd"
		),
	}, false, A4)
	clips.LapisDropkick = clip(0.7, {
		K(0, { py = -0.8, T = { -14, 0, 0 }, RA = { 30, 0, 30 }, LA = { 30, 0, -30 } }),
		K(0.14, {
			py = 0.5,
			hip = { -80, 0, 0 },
			R = { 1.8, 0, 6, 70 },
			L = { 0.6, 0, 6 },
			T = { 30, 0, 0 },
			Hp = -20,
			RA = { 20, 0, 70 },
			LA = { 20, 0, -70 },
		}, "Impact"),
		K(0.4, { py = 0.1, hip = { -50, 0, 0 }, T = { 20, 0, 0 } }),
		K(0.7, nil, "End"),
	}, false, A4)
	clips.LapisFail = clip(1.0, {
		K(0, {
			py = -0.2,
			T = { 2, 6, 1 },
			Hp = 8,
			RA = { 100, 0, 6 },
			RAL = { 90, 0, 0 },
			LA = { 96, 0, -6 },
			LAL = { 96, 0, 0 },
		}),
		K(0.3, {
			py = -0.2,
			Hp = 14,
			Hr = 14,
			T = { 4, 10, 4 },
			RA = { 90, 0, 16 },
			RAL = { 100, 0, 0 },
			LA = { 80, 0, -16 },
		}), -- confused head tilt
		K(0.65, { py = -0.35, T = { -6, 0, 0 }, RA = { 30, 0, 26 }, LA = { 30, 0, -26 }, Hp = 6 }),
		K(1.0, nil, "End"),
	}, false, A4)
	-- BROKEN CHAIR
	clips.ChairReveal = clip(0.35, {
		K(0, nil),
		K(0.2, {
			py = -0.4,
			hip = { 0, -34, 0 },
			T = { -6, -40, 0 },
			Hp = 10,
			Hy = 24,
			RA = { 20, 0, 40 },
			LA = { 30, 0, -40 },
		}),
		K(0.35, {
			py = -0.4,
			hip = { 0, -34, 0 },
			T = { -6, -40, 0 },
			Hp = 12,
			RA = { 10, 0, 36 },
			LA = { 20, 0, -36 },
		}),
	}, false, A4)
	clips.ChairPickup = clip(0.55, {
		K(0, {
			py = -0.4,
			hip = { 0, -34, 0 },
			T = { -6, -40, 0 },
			Hp = 12,
			RA = { 10, 0, 36 },
			LA = { 20, 0, -36 },
		}),
		K(0.18, {
			py = -1.05,
			pF = 0.15,
			hip = { -20, -20, 0 },
			T = { -50, -26, 0 },
			Hp = 22,
			RA = { 70, 0, 14 },
			RAL = { 40, 0, 0 },
			LA = { 70, 0, -14 },
			LAL = { 40, 0, 0 },
		}, "Grab"),
		K(0.38, {
			py = -0.2,
			hip = { 6, -10, 0 },
			T = { 10, -14, 0 },
			Hp = -6,
			RA = { 150, 0, 20 },
			RAL = { 70, 0, 0 },
			LA = { 150, 0, -20 },
			LAL = { 70, 0, 0 },
		}),
		K(0.55, {
			py = -0.35,
			hip = { 12, -26, 0 },
			T = { 20, -34, 0 },
			Hp = -10,
			RA = { 168, 0, 24 },
			RAL = { 100, 0, 0 },
			LA = { 168, 0, -24 },
			LAL = { 100, 0, 0 },
		}, "Windup"),
	}, false, A4)
	clips.ChairThrow = clip(0.6, {
		K(0, {
			py = -0.35,
			hip = { 12, -26, 0 },
			T = { 20, -34, 0 },
			RA = { 168, 0, 24 },
			RAL = { 100, 0, 0 },
			LA = { 168, 0, -24 },
			LAL = { 100, 0, 0 },
		}),
		K(0.14, {
			pF = 0.55,
			py = -0.6,
			hip = { -8, 26, 0 },
			R = { 1.5, 0, 12 },
			T = { -22, 34, 0 },
			Hp = 14,
			RA = { 90, 0, 6 },
			RAL = { 10, 0, 0 },
			LA = { 90, 0, -6 },
			LAL = { 10, 0, 0 },
		}, "ProjectileRelease"),
		K(0.34, { pF = 0.5, py = -0.5, T = { -16, 28, 0 }, RA = { 80, 0, 8 }, LA = { 80, 0, -8 } }),
		K(0.6, nil, "End"),
	}, false, A4)

	-- ───────────────────────── awakening: Bustdown Avalanche ─────────────────────────
	-- 7.5 s, dense bake at 30 fps. Phases (Config.Kai.Awakening.Phases): 0-1.5 head down + shoulder bounce, 1.5-3 head up
	-- and starting to dance, 3-5.5 full music-video choreography, 5.5-7.5 final build -> BeatDrop at 6.4 -> hero pose.
	do
		local len = 7.5
		local n = 225
		local frames = {}
		for i = 0, n do
			local t = len * i / n
			local ph = TAU * t / BEAT -- beat phase (one cycle per beat)
			local bt, hb = abs(sin(ph / 2)), sin(ph / 2)
			local over: { [string]: any }
			if t < 1.5 then
				local u = t / 1.5
				over = {
					py = BASE.py - 0.1 * u * bt,
					T = { 8 + 4 * u * bt, 6, 3 * u * hb },
					Hp = 26 - 4 * u, -- head lowered
					Hr = 3 * u * hb,
					RA = { 30 + 10 * u * hb, 0, 10 },
					RAL = { 80, 0, 0 },
					LA = { 30 - 10 * u * hb, 0, -10 },
					LAL = { 80, 0, 0 },
				}
			elseif t < 3.0 then
				local u = (t - 1.5) / 1.5
				over = {
					py = BASE.py - 0.14 * bt,
					px = 0.1 * u * hb,
					hip = { 0, 8 + 10 * u * hb, 4 * hb },
					T = { 8 - 14 * u, 8 + 12 * u * hb, 5 * hb },
					Hp = 26 - 22 * u - 6 * u * bt,
					RA = { 60 + 40 * u * hb, 0, 24 + 12 * u },
					RAL = { 80, 0, 0 },
					LA = { 60 - 40 * u * hb, 0, -24 - 12 * u },
					LAL = { 80, 0, 0 },
				}
			elseif t < 5.5 then
				local u = (t - 3.0) / 2.5
				local sec = math.floor(u * 5) -- five choreography sections
				local pose = sec % 5
				local sw = sin(ph / 2 + pose)
				local twist = 40 * sin(TAU * u * 1.4)
				over = {
					py = BASE.py
						- 0.16 * bt
						+ (if pose == 3 then 0.2 * math.max(0, sin(ph)) else 0),
					px = 0.25 * sin(TAU * u * 2),
					hip = { 0, 10 + 30 * sin(TAU * u * 2), 8 * sw },
					R = { 0.5 + 0.7 * math.max(0, sin(ph / 2)), 0, 14 },
					L = { -0.5 + 0.7 * math.max(0, -sin(ph / 2)), 0, 14 },
					T = { -8, twist, 7 * sw },
					Hp = 4 - 6 * bt,
					Hr = 8 * sw,
					RA = { 80 + 70 * sin(ph / 2 + pose), 0, 34 + 12 * (pose % 3) },
					RAL = { 70 - 20 * bt, 0, 0 },
					LA = { 80 - 70 * sin(ph / 2 + pose), 0, -34 - 12 * (pose % 3) },
					LAL = { 70 - 20 * bt, 0, 0 },
				}
			else
				if t < 6.4 then -- build: crouch low and coil, arms drawing in
					local b = (t - 5.5) / 0.9
					over = {
						py = BASE.py - 0.45 * b + 0.04 * sin(ph),
						pF = 0.15 * b,
						hip = { -6 * b, 14 * sin(TAU * b * 2), 0 },
						R = { 0.7 * b, 0, 14 },
						L = { -0.5 * b, 0, 14 },
						T = { -20 * b, 20 * sin(TAU * b * 2) * (1 - b), 0 },
						Hp = 14 * b,
						RA = { 80 + 30 * b, 0, 30 - 20 * b },
						RAL = { 70 + 30 * b, 0, 0 },
						LA = { 80 + 30 * b, 0, -30 + 20 * b },
						LAL = { 70 + 30 * b, 0, 0 },
					}
				else -- drop: spring up, arms thrown wide, chest out, then settle into the awakened stance
					local r = (t - 6.4) / 0.25
					local settle = math.clamp((t - 6.65) / 0.85, 0, 1)
					local k = math.min(r, 1)
					over = {
						py = BASE.py + (0.25 * k) * (1 - settle) - 0.03 * settle,
						pF = 0,
						hip = { 0, 0, 0 },
						R = { 0.4, 0, 14 },
						L = { -0.4, 0, 14 },
						T = { 10 * k * (1 - settle), 0, 0 },
						Hp = -16 * k * (1 - settle) + 4 * settle,
						RA = {
							110 * (1 - settle) + 46 * settle,
							0,
							110 * (1 - settle) + 22 * settle,
						},
						RAL = { 8 * (1 - settle) + 92 * settle, 0, 0 },
						LA = {
							110 * (1 - settle) + 46 * settle,
							0,
							-110 * (1 - settle) - 22 * settle,
						},
						LAL = { 8 * (1 - settle) + 92 * settle, 0, 0 },
					}
				end
				over.Hr = over.Hr or 0
			end
			local marker: string? = nil
			if i == 0 then
				marker = "Windup"
			elseif math.abs(t - 3.0) < len / n / 2 then
				marker = "DanceStart"
			elseif math.abs(t - 6.4) < len / n / 2 then
				marker = "BeatDrop"
			elseif i == n then
				marker = "End"
			end
			table.insert(frames, { T = t, Pose = C(over), Ease = LIN, Marker = marker })
		end
		clips.Awaken = clip(len, frames, false, A4)
	end

	-- ───────────────────────── awakened moveset ─────────────────────────
	-- FIREWORK FRENZY
	clips.FireworkNotice = clip(0.6, {
		K(0, nil),
		K(0.15, {
			py = -0.2,
			pF = -0.2,
			hip = { 4, -20, 0 },
			T = { 6, -28, 0 },
			Hp = -6,
			Hy = 24,
			RA = { 120, 0, 30 },
			RAL = { 30, 0, 0 },
			LA = { 120, 0, -30 },
			LAL = { 30, 0, 0 },
		}),
		K(0.6, {
			py = -0.25,
			pF = -0.25,
			T = { 8, -30, 0 },
			Hp = -8,
			RA = { 150, 0, 36 },
			RAL = { 20, 0, 0 },
			LA = { 150, 0, -36 },
			LAL = { 20, 0, 0 },
		}),
	}, false, A4)
	clips.FireworkPanic = clip(
		0.4,
		gait({
			len = 0.4,
			n = 10,
			dir = -1,
			amp = 46,
			mid = 0,
			kStance = 16,
			kSwing = 90,
			kLoad = 20,
			lean = -6,
			legOut = 6,
			sink = 0.04,
			bob = 0.16,
			hipYaw = 8,
			hipRoll = 8,
			sway = 0.1,
			torsoYaw = 10,
			shoulderRoll = 10,
			armMid = 150,
			armSwing = 40,
			armOut = 34,
			elbowMid = 60,
			elbowAmp = 20,
			headPitch = -6,
			nod = 6,
			headTilt = 8,
			headLook = 0.5,
		}),
		true,
		A4
	)
	clips.FireworkCelebrate = clip(0.9, {
		K(0, { py = -0.35, RA = { 60, 0, 30 }, LA = { 60, 0, -30 } }),
		K(0.25, {
			py = 0.15,
			T = { 8, 0, 0 },
			Hp = -16,
			RA = { 160, 0, 34 },
			RAL = { 20, 0, 0 },
			LA = { 160, 0, -34 },
			LAL = { 20, 0, 0 },
		}),
		K(0.55, { py = -0.2, T = { 2, 0, 0 }, RA = { 150, 0, 40 }, LA = { 150, 0, -40 } }),
		K(0.9, nil, "End"),
	}, false, A4)
	-- 100-HOUR MARATHON
	clips.MarathonArmor = clip(0.7, {
		K(0, nil),
		K(0.25, {
			py = -0.4,
			T = { -8, 0, 0 },
			Hp = 8,
			RA = { 30, 0, 50 },
			RAL = { 40, 0, 0 },
			LA = { 30, 0, -50 },
			LAL = { 40, 0, 0 },
		}),
		K(0.7, {
			py = -0.55,
			T = { -10, 0, 0 },
			Hp = 4,
			RA = { 80, 0, 26 },
			RAL = { 90, 0, 0 },
			LA = { 100, 0, -20 },
			LAL = { 100, 0, 0 },
		}),
	}, false, A4)
	clips.MarathonSwing1 = clip(0.55, {
		K(0, {
			py = -0.55,
			T = { -10, 0, 0 },
			RA = { 80, 0, 26 },
			RAL = { 90, 0, 0 },
			LA = { 100, 0, -20 },
			LAL = { 100, 0, 0 },
		}, "Windup"),
		K(0.18, {
			py = -0.7,
			pF = -0.1,
			hip = { 0, -50, 0 },
			T = { -10, -70, 0 },
			Hp = 8,
			RA = { 60, 60, 60 },
			RAL = { 60, 0, 0 },
			LA = { 60, 0, -30 },
			LAL = { 60, 0, 0 },
		}),
		K(0.3, {
			py = -0.75,
			pF = 0.5,
			hip = { -4, 60, 0 },
			R = { 1.2, 0, 14 },
			T = { -14, 80, 0 },
			Hp = 12,
			RA = { 70, -40, 70 },
			RAL = { 20, 0, 0 },
			LA = { 60, 0, -20 },
			LAL = { 40, 0, 0 },
		}, "Hit"),
		K(0.55, { py = -0.6, T = { -12, 60, 0 }, RA = { 60, 0, 40 } }),
	}, false, A4)
	clips.MarathonSwing2 = clip(0.6, {
		K(0, { py = -0.6, T = { -12, 60, 0 }, RA = { 60, 0, 40 } }),
		K(0.2, {
			py = -0.78,
			hip = { 0, 70, 0 },
			T = { -8, 90, 0 },
			Hp = 8,
			RA = { 150, 20, 40 },
			RAL = { 70, 0, 0 },
		}),
		K(0.34, {
			py = -0.8,
			pF = 0.6,
			hip = { -6, -60, 0 },
			R = { 1.4, 0, 14 },
			T = { -18, -90, 0 },
			Hp = 14,
			RA = { 60, 30, 20 },
			RAL = { 14, 0, 0 },
			LA = { 60, 0, -20 },
		}, "Hit"),
		K(0.6, { py = -0.6, T = { -12, -60, 0 } }),
	}, false, A4)
	clips.MarathonRoll = clip(0.5, {
		K(0, { py = -0.6, T = { -12, 0, 0 } }),
		K(0.12, {
			py = -1.1,
			pF = 0.3,
			hip = { -50, 0, 0 },
			T = { -50, 0, 0 },
			Hp = 30,
			RA = { 50, 0, 30 },
			LA = { 50, 0, -30 },
			R = { 1.6, 0, 8 },
			L = { 1.6, 0, 8 },
		}),
		K(0.26, { py = -1.3, hip = { -120, 0, 0 }, T = { -80, 0, 0 }, Hp = 40 }),
		K(0.4, { py = -0.8, hip = { -30, 0, 0 }, T = { -20, 0, 0 } }),
		K(0.5, nil, "End"),
	}, false, A4)
	clips.MarathonSlamUp = clip(0.35, {
		K(0, { py = -0.8, T = { -20, 0, 0 } }),
		K(0.2, {
			py = 0.4,
			hip = { 8, 0, 0 },
			T = { 14, 0, 0 },
			Hp = -14,
			RA = { 178, 0, 12 },
			RAL = { 60, 0, 0 },
			LA = { 178, 0, -12 },
			LAL = { 60, 0, 0 },
		}, "Jump"),
		K(0.35, { py = 0.35, T = { 18, 0, 0 }, RA = { 178, 0, 12 }, LA = { 178, 0, -12 } }),
	}, false, A4)
	clips.MarathonSlamDown = clip(0.6, {
		K(0, { py = 0.35, T = { 18, 0, 0 }, RA = { 178, 0, 12 }, LA = { 178, 0, -12 } }),
		K(0.18, {
			py = -1.0,
			pF = 0.5,
			hip = { -16, 0, 0 },
			R = { 1.5, 0, 12 },
			T = { -50, 0, 0 },
			Hp = 26,
			RA = { 50, 0, 8 },
			RAL = { 8, 0, 0 },
			LA = { 50, 0, -8 },
			LAL = { 8, 0, 0 },
		}, "Hit"),
		K(0.6, { py = -0.7, T = { -26, 0, 0 } }, "End"),
	}, false, A4)
	-- DANCE DOMAIN (Kai side)
	clips.DomainPrep = clip(
		BAR / 2,
		loop(BAR / 2, 16, function(p)
			local ph = TAU * p
			local b, s = abs(sin(ph * 2)), sin(ph * 2)
			return {
				py = -0.45 - 0.1 * b,
				pF = 0.1,
				T = { -8 + 4 * b, 8 * s, 4 * s },
				Hp = 8,
				Hr = 6 * s,
				RA = { 100 + 20 * s, 0, 20 },
				RAL = { 40 + 20 * b, 0, 0 },
				LA = { 150, 0, -24 }, -- one hand raised: the signature "come on" gesture
				LAL = { 30 + 40 * b, 0, 0 },
			}
		end),
		true,
		A4
	)
	-- CHAT, CLIP THAT!
	clips.ClipLunge = clip(0.4, {
		K(0, nil, "Windup"),
		K(0.12, {
			pF = 0.6,
			py = -0.7,
			hip = { -10, 10, 0 },
			T = { -30, 12, 0 },
			Hp = 24,
			RA = { 70, 0, 6 },
			RAL = { 8, 0, 0 },
			LA = { 40, 0, -20 },
		}, "Hit"),
		K(0.4, { pF = 0.5, py = -0.6, T = { -26, 8, 0 }, RA = { 66, 0, 6 } }),
	}, false, A4)
	clips.ClipJab = clip(0.2, {
		K(0, {
			pF = 0.3,
			py = -0.48,
			T = { -12, 20, 0 },
			RA = { 50, 0, 4 },
			RAL = { 100, 0, 0 },
			LA = { 50, 0, -4 },
			LAL = { 100, 0, 0 },
		}),
		K(0.07, {
			pF = 0.42,
			py = -0.52,
			hip = { -2, 28, 0 },
			T = { -12, 30, 0 },
			RA = { 88, 0, 0 },
			RAL = { 4, 0, 0 },
		}, "Hit"),
		K(0.1, {
			pF = 0.42,
			hip = { -2, -28, 0 },
			T = { -12, -30, 0 },
			LA = { 88, 0, 0 },
			LAL = { 4, 0, 0 },
			RA = { 50, 0, 4 },
			RAL = { 100, 0, 0 },
		}, "Hit"),
		K(0.2, { pF = 0.3, py = -0.48, T = { -12, 20, 0 } }),
	}, true, A4)
	clips.ClipSpin = clip(0.45, {
		K(0, { pF = 0.3, py = -0.5, T = { -12, 20, 0 } }),
		K(0.14, {
			py = -0.35,
			hip = { 0, 180, 0 },
			T = { -6, 200, 0 },
			RA = { 40, 0, 70 },
			LA = { 40, 0, -70 },
		}),
		K(0.26, {
			py = -0.3,
			pF = 0.4,
			hip = { 0, 330, 0 },
			R = { 1.7, 0, 6, 20 },
			T = { -8, 340, 0 },
			RA = { 30, 0, 80 },
			LA = { 30, 0, -80 },
		}, "Hit"),
		K(0.45, { py = -0.45, hip = { 0, 368, 0 }, T = { -8, 370, 0 } }),
	}, false, A4)
	clips.ClipKick = clip(0.55, {
		K(0, { py = -0.5, T = { -10, 0, 0 }, RA = { 50, 0, 30 }, LA = { 50, 0, -30 } }),
		K(0.15, {
			py = 0.5,
			hip = { -20, 0, 0 },
			T = { 6, 0, 0 },
			Hp = -8,
			R = { 0.5, 0, 8 },
			L = { -0.6, 0, 8 },
			RA = { 60, 0, 60 },
			LA = { 60, 0, -60 },
		}, "Jump"),
		K(0.28, {
			py = 0.3,
			hip = { -70, 0, 0 },
			R = { 2.0, 0, 6, 80 },
			T = { 22, 0, 0 },
			Hp = -14,
			RA = { 30, 0, 74 },
			LA = { 30, 0, -74 },
		}, "Hit"),
		K(0.55, { py = -0.6, T = { -16, 0, 0 } }, "Land"),
	}, false, A4)
	clips.ClipFinal = clip(0.9, { -- big wind-up and one huge punch
		K(0, { py = -0.4, T = { -8, 0, 0 } }),
		K(0.45, {
			py = -0.7,
			pF = -0.25,
			hip = { 8, -40, 0 },
			T = { 8, -60, 0 },
			Hp = 8,
			RA = { -50, 0, 30 },
			RAL = { 120, 0, 0 },
			LA = { 60, 0, -30 },
		}, "Windup"),
		K(0.62, {
			pF = 0.7,
			py = -0.9,
			hip = { -10, 60, 0 },
			R = { 1.6, 0, 12 },
			T = { -24, 80, 0 },
			Hp = 20,
			RA = { 92, 0, -2 },
			RAL = { 2, 0, 0 },
		}, "Hit"),
		K(0.9, { pF = 0.6, py = -0.8, T = { -20, 70, 0 }, RA = { 86, 0, -2 } }, "End"),
	}, false, A4)
	clips.ClipSwipe = clip(0.8, { -- grabs the floating clip and whips it away
		K(0, { py = -0.4, T = { -6, 0, 0 }, RA = { 90, 0, 20 }, LA = { 60, 0, -20 } }),
		K(
			0.2,
			{ py = -0.5, T = { -10, 10, 0 }, Hp = 8, RA = { 110, 0, 8 }, RAL = { 20, 0, 0 } },
			"ClipCapture"
		),
		K(
			0.45,
			{ py = -0.45, T = { 6, -50, 0 }, RA = { 100, -60, 70 }, RAL = { 40, 0, 0 } },
			"ClipRelease"
		),
		K(0.8, nil, "End"),
	}, false, A4)
	clips.ClipVictim =
		clip( -- the clipped target's pose inside the frame: stunned, floating, limp arms
			0.8,
			loop(0.8, 8, function(p)
				local s = sin(TAU * p)
				return {
					py = 0.2,
					T = { -6, 0, 0 },
					Hp = -10 + 2 * s,
					RA = { 20, 0, 30 + 4 * s },
					LA = { 20, 0, -30 - 4 * s },
					R = { 0.2, 0, 8 },
					L = { -0.2, 0, 8 },
				}
			end),
			true,
			A4
		)
	clips.Celebrate = clip(1.0, {
		K(0, nil),
		K(0.25, {
			py = 0.1,
			T = { 8, 0, 0 },
			Hp = -14,
			RA = { 160, 0, 40 },
			LA = { 160, 0, -40 },
			RAL = { 20, 0, 0 },
			LAL = { 20, 0, 0 },
		}),
		K(0.6, {
			py = -0.3,
			hip = { 0, 20, 0 },
			T = { 0, 24, 0 },
			RA = { 100, 0, 50 },
			LA = { 100, 0, -50 },
		}),
		K(1.0, nil, "End"),
	}, false, A4)

	return clips
end
