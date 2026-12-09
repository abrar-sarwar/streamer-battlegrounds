--!strict
-- Cuffem's procedural R15 clips (his own animation identity). Registered by Clips.luau as "cuffem_<Name>".
-- Temporary authoring format: Studio/local KeyframeSequences like Speed, CaseOh and Kai. NONE are published Roblox
-- animations: see docs/CUFFEM.md for the publication + marker steps. "<Name>_Monster" variants are picked
-- automatically by Locomotion/Presentation while the model attribute CuffemForm == "Monster".
--
-- Identity (normal): a confrontational street brawler. Chest out, chin forward, shoulders that jab and shrug, one hand
-- always gesturing like he is mid-argument, a heavy stomping walk that leans into people. Nothing balletic.
-- Identity (monster): hunched, long swinging arms, head that shakes, heavy foot placement, an animal gait.
-- Conventions (same as Clips.luau): joints named by Part1; degrees; +rx swings a limb forward; torso +ry turns the
-- RIGHT side forward; right arm +rz = out, left arm -rz = out. Markers sit on contact frames:
-- Windup, Gangsta1/2/3, FinalPunch, SoundboardReveal, ButtonPress, SonicPulse, CounterStart/End, Grab, Headbutt, Kick,
-- LookAtHands, MonsterStart, ShellReveal, TransformationComplete, Dive, Emerge, ToxinRelease, GlassesRemove,
-- SmileReveal, FearPulse, NormalForm, MonsterForm, FinalImpact, Recovery, End.
return function(h: { [string]: any }): { [string]: any }
	local F = h.F
	local mk = h.mk
	local gait = h.gait
	local LIN = h.LIN
	local TAU: number = h.TAU
	local A4 = h.A4

	local MOVEMENT = Enum.AnimationPriority.Movement
	local sin, pi, abs = math.sin, math.pi, math.abs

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
	local clips: { [string]: any } = {}
	local function gaitClip(len: number, spec: { [string]: any }): any
		spec.len = len
		return clip(len, gait(spec), true, MOVEMENT)
	end

	-- ───────────────────────── locomotion (normal) ─────────────────────────
	-- Idle: weight on the front foot, chin forward, shoulders alternately jabbing, a pointing hand, a head tilt.
	clips.FightStance = clip(
		2.4,
		loop(2.4, 32, function(p)
			local ph = TAU * p
			local sw = sin(ph)
			local sw2 = sin(ph * 2)
			local tilt = if p > 0.55 and p < 0.8 then sin(pi * (p - 0.55) / 0.25) else 0
			local point = if p > 0.12 and p < 0.32 then sin(pi * (p - 0.12) / 0.2) else 0
			return {
				py = BASE.py - 0.02 + 0.03 * sw2,
				hip = { 0, 6, 1.5 * sw },
				R = { 0.7, 0, 9 },
				L = { -0.55, 0, 9 },
				T = { -6 + 1.2 * sw2, 6 + 2 * sw, -3 * sw },
				Hp = 8 + 3 * tilt,
				Hr = 6 * tilt + 1.5 * sw,
				RA = { 38 + 4 * sw + 40 * point, 0, 16 + 2 * sw2 - 6 * point },
				RAL = { 100 - 50 * point, 0, 0 },
				LA = { 52 - 4 * sw, 0, -12 - 3 * sw2 },
				LAL = { 96 + 4 * sw, 0, 0 },
			}
		end),
		true,
		MOVEMENT
	)
	clips.Walk = gaitClip(0.6, {
		n = 16,
		amp = 36,
		mid = 3,
		kStance = 10,
		kSwing = 66,
		kLoad = 18,
		lean = 7,
		legOut = 8,
		sink = 0.09,
		bob = 0.11,
		hipYaw = 10,
		hipRoll = 8,
		sway = 0.2,
		torsoYaw = 18,
		blade = 8,
		shoulderRoll = 16,
		chestPop = 6,
		shrug = 0.14,
		armMid = 26,
		armSwing = 26,
		armOut = 18,
		armFlare = 8,
		elbowMid = 92,
		elbowAmp = 12,
		headPitch = 8,
		nod = 4,
		headTilt = 6,
		headLook = 0.8,
	})
	clips.Run = gaitClip(0.44, {
		n = 12,
		amp = 46,
		mid = 9,
		lift = 14,
		kStance = 18,
		kSwing = 98,
		kLoad = 26,
		lean = 16,
		legOut = 6,
		sink = 0.07,
		bob = 0.15,
		hipYaw = 11,
		hipRoll = 8,
		sway = 0.14,
		torsoYaw = 22,
		torsoLean = 12,
		shoulderRoll = 16,
		chestPop = 7,
		shrug = 0.14,
		armMid = 12,
		armSwing = 70,
		armOut = 12,
		elbowMid = 88,
		elbowAmp = 16,
		headPitch = 16,
		nod = 4,
		headTilt = 4,
		headLook = 0.9,
	})

	-- ───────────────────────── locomotion (monster) ─────────────────────────
	clips.FightStance_Monster = clip(
		2.2,
		loop(2.2, 30, function(p)
			local ph = TAU * p
			local br = sin(ph * 2) -- heavy breathing
			local shake = if p > 0.7 and p < 0.82 then sin((p - 0.7) * 120) else 0
			return {
				py = -0.42 + 0.03 * br,
				hip = { 6, 4, 1 },
				R = { 0.9, 0, 14 },
				L = { -0.7, 0, 14 },
				T = { -26 + 2 * br, 4 + 2 * sin(ph), 0 },
				Hp = 20 + 2 * br,
				Hy = 28 * shake,
				RA = { 14 + 6 * br, 0, 24 },
				RAL = { 40, 0, 0 },
				LA = { 18 - 6 * br, 0, -24 },
				LAL = { 44, 0, 0 },
			}
		end),
		true,
		MOVEMENT
	)
	clips.Walk_Monster = gaitClip(0.78, {
		n = 16,
		amp = 30,
		mid = 6,
		kStance = 16,
		kSwing = 60,
		kLoad = 24,
		lean = 22,
		legOut = 12,
		sink = 0.2,
		bob = 0.14,
		hipYaw = 8,
		hipRoll = 12,
		sway = 0.3,
		torsoYaw = 14,
		blade = 8,
		shoulderRoll = 22,
		chestPop = 4,
		shrug = 0.1,
		armMid = 8,
		armSwing = 40,
		armOut = 26,
		armFlare = 14,
		elbowMid = 40,
		elbowAmp = 10,
		headPitch = 22,
		nod = 6,
		headTilt = 10,
		headLook = 0.6,
	})
	clips.Run_Monster = gaitClip(0.5, {
		n = 12,
		amp = 40,
		mid = 12,
		lift = 10,
		kStance = 24,
		kSwing = 90,
		kLoad = 34,
		lean = 30,
		legOut = 12,
		sink = 0.18,
		bob = 0.18,
		hipYaw = 12,
		hipRoll = 12,
		sway = 0.24,
		torsoYaw = 18,
		torsoLean = 18,
		shoulderRoll = 24,
		chestPop = 5,
		shrug = 0.1,
		armMid = 6,
		armSwing = 80,
		armOut = 20,
		elbowMid = 50,
		elbowAmp = 14,
		headPitch = 26,
		nod = 8,
		headTilt = 12,
		headLook = 0.7,
	})

	-- ───────────────────────── M1 (normal): straight, hook, body, big swing ─────────────────────────
	clips.M1_1 = clip(0.34, {
		K(0, nil, "Windup"),
		K(0.05, {
			pF = -0.1,
			hip = { 0, -8, 0 },
			T = { -4, -10, 0 },
			RA = { 10, 0, 14 },
			RAL = { 118, 0, 0 },
		}),
		K(0.11, {
			pF = 0.4,
			py = -0.36,
			hip = { -2, 28, 0 },
			T = { -8, 30, 0 },
			Hp = 10,
			RA = { 86, 0, -2 },
			RAL = { 4, 0, 0 },
		}, "Impact"),
		K(0.2, {
			pF = 0.36,
			hip = { -2, 26, 0 },
			T = { -8, 28, 0 },
			RA = { 80, 0, -2 },
			RAL = { 8, 0, 0 },
		}),
		K(0.34, nil, "End"),
	})
	clips.M1_2 = clip(0.36, {
		K(0, nil, "Windup"),
		K(0.06, {
			pF = -0.1,
			hip = { 0, 24, 0 },
			T = { -3, 26, 0 },
			LA = { 20, 0, -40 },
			LAL = { 110, 0, 0 },
		}),
		K(0.12, {
			pF = 0.34,
			py = -0.38,
			hip = { -2, -28, 0 },
			T = { -6, -34, 4 },
			Hp = 10,
			LA = { 70, 0, 20 },
			LAL = { 70, 0, 0 },
		}, "Impact"),
		K(0.22, {
			pF = 0.3,
			hip = { -2, -26, 0 },
			T = { -6, -30, 4 },
			LA = { 66, 0, 18 },
			LAL = { 72, 0, 0 },
		}),
		K(0.36, nil, "End"),
	})
	clips.M1_3 = clip(0.44, {
		K(0, nil, "Windup"),
		K(0.08, {
			py = -0.55,
			pF = -0.15,
			hip = { 4, 20, 0 },
			T = { -10, 24, 0 },
			RA = { 30, 0, 30 },
			RAL = { 110, 0, 0 },
		}),
		K(0.15, {
			py = -0.5,
			pF = 0.4,
			hip = { 2, -18, 0 },
			T = { 6, -30, 0 },
			Hp = 14,
			RA = { 55, 0, -10 },
			RAL = { 30, 0, 0 },
		}, "Impact"),
		K(0.26, {
			py = -0.46,
			pF = 0.34,
			hip = { 2, -16, 0 },
			T = { 6, -28, 0 },
			RA = { 50, 0, -8 },
			RAL = { 36, 0, 0 },
		}),
		K(0.44, nil, "End"),
	})
	clips.M1_4 = clip(0.9, {
		K(0, nil, "Windup"),
		K(0.18, {
			py = -0.4,
			pF = -0.3,
			hip = { 0, -34, 0 },
			T = { -6, -48, 0 },
			Hp = 6,
			RA = { -30, 0, 30 },
			RAL = { 90, 0, 0 },
		}),
		K(0.3, {
			py = -0.46,
			pF = -0.34,
			hip = { 0, -40, 0 },
			T = { -8, -54, 0 },
			RA = { -40, 0, 36 },
			RAL = { 80, 0, 0 },
		}),
		K(0.4, {
			py = -0.38,
			pF = 0.62,
			hip = { -4, 40, 0 },
			T = { -10, 52, 0 },
			Hp = 14,
			RA = { 96, 0, -4 },
			RAL = { 2, 0, 0 },
		}, "Impact"),
		K(0.55, {
			pF = 0.55,
			hip = { -4, 38, 0 },
			T = { -10, 50, 0 },
			RA = { 90, 0, -4 },
			RAL = { 6, 0, 0 },
		}),
		K(0.9, nil, "End"),
	})
	clips.Uppercut = clip(0.8, {
		K(0, nil, "Windup"),
		K(0.12, {
			py = -0.92,
			hip = { -6, -8, 0 },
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
		K(0.22, {
			py = -0.7,
			hip = { -10, 0, 0 },
			T = { -30, 0, 0 },
			Hp = 20,
			RA = { 40, 0, 8 },
			LA = { 40, 0, -8 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}, "Impact"),
		K(0.5, { py = -0.6, T = { -26, 0, 0 }, RA = { 36, 0, 8 }, LA = { 36, 0, -8 } }),
		K(0.8, nil, "End"),
	})

	-- ───────────────────────── M1 (monster): claw, wide swing, double strike, headbutt ─────────────────────────
	local MB = {
		py = -0.5,
		hip = { 8, 4, 0 },
		R = { 0.9, 0, 14 },
		L = { -0.7, 0, 14 },
		T = { -26, 4, 0 },
		Hp = 22,
	}
	local function MK(t: number, over: { [string]: any }?, marker: string?)
		return F(t, C(X(MB, over or {})), marker)
	end
	clips.M1_1_Monster = clip(0.46, {
		MK(0, nil, "Windup"),
		MK(
			0.12,
			{ hip = { 8, -26, 0 }, T = { -22, -40, 0 }, RA = { 20, 0, 70 }, RAL = { 20, 0, 0 } }
		),
		MK(
			0.22,
			{ hip = { 6, 34, 0 }, T = { -28, 46, 0 }, RA = { 100, 0, -20 }, RAL = { 6, 0, 0 } },
			"Impact"
		),
		MK(0.46, nil, "End"),
	})
	clips.M1_2_Monster = clip(0.5, {
		MK(0, nil, "Windup"),
		MK(
			0.14,
			{ hip = { 8, 40, 0 }, T = { -20, 54, 0 }, LA = { 30, 0, -80 }, LAL = { 20, 0, 0 } }
		),
		MK(
			0.26,
			{ hip = { 6, -40, 0 }, T = { -26, -58, 6 }, LA = { 90, 0, 40 }, LAL = { 10, 0, 0 } },
			"Impact"
		),
		MK(0.5, nil, "End"),
	})
	clips.M1_3_Monster = clip(0.56, {
		MK(0, nil, "Windup"),
		MK(0.16, {
			py = -0.7,
			T = { -34, 0, 0 },
			RA = { -10, 0, 40 },
			LA = { -10, 0, -40 },
			RAL = { 70, 0, 0 },
			LAL = { 70, 0, 0 },
		}),
		MK(0.28, {
			py = -0.4,
			pF = 0.4,
			T = { -14, 0, 0 },
			RA = { 100, 0, 10 },
			LA = { 100, 0, -10 },
			RAL = { 6, 0, 0 },
			LAL = { 6, 0, 0 },
		}, "Impact"),
		MK(0.56, nil, "End"),
	})
	clips.M1_4_Monster = clip(1.0, {
		MK(0, nil, "Windup"),
		MK(
			0.24,
			{ py = -0.8, T = { -40, 0, 0 }, Hp = 34, RA = { 10, 0, 50 }, LA = { 10, 0, -50 } }
		),
		MK(0.4, {
			py = -0.2,
			pF = 0.7,
			T = { 6, 0, 0 },
			Hp = -4,
			RA = { 120, 0, 20 },
			LA = { 120, 0, -20 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}, "Impact"),
		MK(0.6, { py = -0.4, pF = 0.5, T = { -10, 0, 0 }, Hp = 10 }),
		MK(1.0, nil, "End"),
	})

	-- ───────────────────────── Gangsta Gangsta Gangsta! ─────────────────────────
	clips.GangstaP1 = clips.M1_1
	clips.GangstaP2 = clips.M1_2
	clips.GangstaP3 = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.08, {
			py = -0.6,
			pF = -0.2,
			hip = { 6, 22, 0 },
			T = { -14, 28, 0 },
			RA = { 24, 0, 34 },
			RAL = { 112, 0, 0 },
		}),
		K(0.16, {
			py = -0.52,
			pF = 0.5,
			hip = { 2, -22, 0 },
			T = { 8, -34, 0 },
			Hp = 16,
			RA = { 50, 0, -14 },
			RAL = { 28, 0, 0 },
		}, "Impact"),
		K(0.3, { py = -0.46, pF = 0.3, T = { 8, -30, 0 }, RA = { 46, 0, -10 } }),
		K(0.5, nil, "End"),
	})
	clips.GangstaWind = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.25, {
			py = -0.46,
			pF = -0.34,
			hip = { 0, -42, 0 },
			T = { -8, -58, 0 },
			Hp = 6,
			RA = { -44, 0, 40 },
			RAL = { 80, 0, 0 },
		}),
		K(0.5, {
			py = -0.5,
			pF = -0.38,
			hip = { 0, -46, 0 },
			T = { -10, -62, 0 },
			RA = { -50, 0, 44 },
			RAL = { 76, 0, 0 },
		}),
	})
	clips.GangstaFinal = clip(0.7, {
		K(0, {
			py = -0.5,
			pF = -0.38,
			hip = { 0, -46, 0 },
			T = { -10, -62, 0 },
			RA = { -50, 0, 44 },
			RAL = { 76, 0, 0 },
		}, "Windup"),
		K(0.1, {
			py = -0.4,
			pF = 0.7,
			hip = { -4, 44, 0 },
			T = { -12, 58, 0 },
			Hp = 16,
			RA = { 98, 0, -4 },
			RAL = { 2, 0, 0 },
		}, "FinalPunch"),
		K(0.3, {
			pF = 0.6,
			hip = { -4, 42, 0 },
			T = { -12, 56, 0 },
			RA = { 92, 0, -4 },
			RAL = { 6, 0, 0 },
		}),
		K(0.7, nil, "End"),
	})

	-- ───────────────────────── Soundboard ─────────────────────────
	-- Left hand holds the board at the belly; right hand presses.
	local SB = {
		py = -0.34,
		hip = { 0, 4, 0 },
		T = { -10, 4, 0 },
		Hp = 18,
		LA = { 72, 0, -14 },
		LAL = { 100, 0, 0 },
		RA = { 62, 0, 12 },
		RAL = { 96, 0, 0 },
	}
	clips.SbReveal = clip(0.55, {
		K(0, { RA = { 10, 0, 28 }, RAL = { 30, 0, 0 } }, "SoundboardReveal"),
		K(0.25, {
			py = -0.3,
			T = { -12, 6, 0 },
			RA = { -10, 0, 40 },
			RAL = { 60, 0, 0 },
			LA = { 40, 0, -20 },
		}),
		K(0.55, SB),
	})
	clips.SbPress = clip(0.3, {
		K(0, SB, "ButtonPress"),
		K(0.08, X(SB, { RA = { 70, 0, 6 }, RAL = { 70, 0, 0 }, Hp = 24 }), "SonicPulse"),
		K(0.3, SB),
	})
	clips.SbSpam = clip(
		0.3,
		loop(0.3, 8, function(p)
			local s = sin(TAU * p * 2)
			return X(SB, {
				RA = { 60 + 14 * s, 0, 8 },
				LA = { 66 - 10 * s, 0, -10 },
				T = { -10 + 3 * s, 4 + 6 * s, 0 },
				Hp = 20 + 4 * abs(s),
			})
		end),
		true,
		A4
	)
	clips.SbFinal = clip(0.8, {
		K(0, SB, "Windup"),
		K(
			0.25,
			X(SB, { py = -0.2, RA = { 175, 0, 14 }, RAL = { 20, 0, 0 }, T = { 6, 4, 0 }, Hp = -8 })
		),
		K(
			0.4,
			X(SB, { py = -0.62, RA = { 30, 0, 6 }, RAL = { 10, 0, 0 }, T = { -30, 0, 0 }, Hp = 28 }),
			"FinalImpact"
		),
		K(0.8, nil, "End"),
	})
	clips.SbLaugh = clip(
		0.8,
		loop(0.8, 16, function(p)
			local s = sin(TAU * p * 4)
			return X(SB, { T = { -16 + 4 * s, 0, 0 }, Hp = 24 + 6 * s, py = -0.3 + 0.05 * s })
		end),
		false,
		A4
	)

	-- ───────────────────────── Deal With The Consequences ─────────────────────────
	local CS = {
		py = -0.12,
		hip = { 0, 0, 0 },
		T = { 4, 0, 0 },
		Hp = 24,
		Hy = 0,
		RA = { 20, 0, 70 },
		RAL = { 20, 0, 0 },
		LA = { 20, 0, -70 },
		LAL = { 20, 0, 0 },
	}
	clips.CsStance = clip(1.0, {
		K(0, nil, "CounterStart"),
		K(0.3, CS),
		K(1.0, X(CS, { T = { 6, 0, 0 }, Hp = 28 })),
	}, false, A4)
	clips.CsHit = clip(0.5, { -- head snaps back from the incoming punch
		K(0, CS),
		K(0.08, X(CS, { T = { -14, 0, 0 }, Hp = -38, py = -0.06 })),
		K(0.5, X(CS, { T = { -6, 0, 0 }, Hp = -12 })),
	}, false, A4)
	clips.CsPause = clip(0.5, {
		K(0, X(CS, { T = { -6, 0, 0 }, Hp = -12 }), "CounterEnd"),
		K(0.5, X(CS, { T = { 10, 0, 0 }, Hp = 30, RA = { 30, 0, 36 }, LA = { 30, 0, -36 } })),
	}, false, A4)
	clips.CsHook = clip(0.4, {
		K(0, nil, "Windup"),
		K(0.08, { hip = { 0, 30, 0 }, T = { -4, 36, 0 }, RA = { 20, 0, 60 }, RAL = { 100, 0, 0 } }),
		K(0.16, {
			pF = 0.4,
			hip = { -2, -34, 0 },
			T = { -6, -42, 0 },
			Hp = 14,
			RA = { 80, 0, -30 },
			RAL = { 20, 0, 0 },
		}, "Impact"),
		K(0.4, nil, "End"),
	})
	clips.CsBody = clips.M1_3
	clips.CsUpper = clips.Uppercut
	clips.CsFail = clip(0.9, {
		K(0, CS),
		K(
			0.25,
			X(CS, { Hp = 26, Hr = -14, T = { 4, -12, 0 }, RA = { 90, 0, 20 }, RAL = { 100, 0, 0 } })
		), -- confused: hand to head
		K(
			0.6,
			X(CS, { Hp = 18, Hr = 10, T = { 2, 12, 0 }, RA = { 70, 0, 30 }, RAL = { 80, 0, 0 } })
		),
		K(0.9, nil, "End"),
	}, false, A4)

	-- ───────────────────────── Gangsta, I'm Talking! ─────────────────────────
	clips.TkPoint = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.15, {
			hip = { 0, -10, 0 },
			T = { -6, -12, 0 },
			Hp = 20,
			Hr = 8,
			RA = { 92, 0, 6 },
			RAL = { 4, 0, 0 },
		}),
		K(0.5, {
			hip = { 0, -10, 0 },
			T = { -6, -12, 0 },
			Hp = 22,
			Hr = 10,
			RA = { 96, 0, 6 },
			RAL = { 4, 0, 0 },
		}),
	}, false, A4)
	clips.TkDash = clip(0.35, {
		K(0, {
			py = -0.4,
			pF = 0.3,
			T = { -22, 0, 0 },
			Hp = 14,
			RA = { 80, 0, 20 },
			LA = { 80, 0, -20 },
			RAL = { 20, 0, 0 },
			LAL = { 20, 0, 0 },
		}),
		K(0.35, {
			py = -0.42,
			pF = 0.5,
			T = { -26, 0, 0 },
			Hp = 16,
			RA = { 100, 0, 14 },
			LA = { 100, 0, -14 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}),
	}, false, A4)
	clips.TkMiss = clip(0.9, {
		K(0, {
			py = -0.42,
			pF = 0.5,
			T = { -26, 0, 0 },
			RA = { 100, 0, 14 },
			LA = { 100, 0, -14 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}, "Recovery"),
		K(0.5, { py = -0.3, T = { -14, 0, 0 }, Hp = 12, RA = { 50, 0, 40 }, LA = { 50, 0, -40 } }),
		K(0.9, nil, "End"),
	}, false, A4)
	local HOLD = {
		py = -0.2,
		hip = { 0, 0, 0 },
		T = { -8, 0, 0 },
		Hp = 14,
		RA = { 95, 0, 14 },
		LA = { 95, 0, -14 },
		RAL = { 10, 0, 0 },
		LAL = { 10, 0, 0 },
	}
	clips.TkGrab = clip(
		0.7,
		loop(0.7, 14, function(p)
			local s = sin(TAU * p * 3)
			return X(
				HOLD,
				{ T = { -8 + 4 * s, 6 * s, 0 }, Hp = 14 + 8 * abs(s), Hr = 6 * s, Hy = 10 * s }
			)
		end),
		true,
		A4
	)
	clips.TkHeadbutt = clip(0.5, {
		K(0, HOLD, "Windup"),
		K(0.15, X(HOLD, { T = { 14, 0, 0 }, Hp = -22 })),
		K(0.26, X(HOLD, { T = { -34, 0, 0 }, Hp = 38 }), "Headbutt"),
		K(0.5, nil, "End"),
	}, false, A4)
	clips.TkKick = clip(0.6, {
		K(0, nil, "Windup"),
		K(0.12, {
			py = -0.3,
			hip = { -4, 0, 0 },
			R = { -30, 0, 9 },
			T = { 8, 0, 0 },
			RA = { 20, 0, 40 },
			LA = { 20, 0, -40 },
		}),
		K(0.22, {
			py = -0.2,
			hip = { 6, 0, 0 },
			R = { 96, 0, 9 },
			T = { -14, 0, 0 },
			RA = { 60, 0, 40 },
			LA = { 60, 0, -40 },
		}, "Kick"),
		K(0.6, nil, "End"),
	}, false, A4)

	-- ───────────────────────── passive: Running My Mouth (four taunts) ─────────────────────────
	local function provoke(a: number): any
		return clip(
			1.1,
			loop(1.1, 22, function(p)
				local s = sin(TAU * p * 3)
				local ramp = math.min(1, p * 5, (1 - p) * 5)
				local pose: { [string]: any } = {}
				if a == 1 then -- pointing and talking
					pose = {
						RA = { 95, 0, 6 },
						RAL = { 4 + 8 * s, 0, 0 },
						Hp = 22,
						Hr = 8,
						T = { -6, -14, 0 },
					}
				elseif a == 2 then -- arms open
					pose = { RA = { 24, 0, 78 }, LA = { 24, 0, -78 }, Hp = 26, T = { 6, 0, 0 } }
				elseif a == 3 then -- adjusts glasses
					pose = {
						RA = { 150, 0, 20 },
						RAL = { 120 + 6 * s, 0, 0 },
						Hp = 14,
						T = { 0, 6, 0 },
					}
				else -- head shake
					pose = {
						Hy = 26 * s,
						Hp = 18,
						RA = { 40, 0, 40 },
						LA = { 40, 0, -40 },
						T = { -2, 0, 0 },
					}
				end
				pose.py = -0.1
				for k, v in pose do
					if type(v) == "table" and BASE[k] then
						local b = BASE[k]
						pose[k] = {
							b[1] + (v[1] - b[1]) * ramp,
							b[2] + (v[2] - b[2]) * ramp,
							b[3] + (v[3] - b[3]) * ramp,
						}
					end
				end
				return pose
			end),
			false,
			A4
		)
	end
	for i = 1, 4 do
		clips["Provoke" .. i] = provoke(i)
	end

	-- ───────────────────────── awakening: I WANNA BE A MONSTER! (8.0 s) ─────────────────────────
	-- 0-1.5 look at hands | 1.5-3 the line, shaking | 3-5 transformation (shell at ~4.2) | 5-6.5 "I'M A MONSTER" ground
	-- punches | 6.5-8 rise + roar. Poses are authored by phase; presentation (tint, scale, shell) is the client script.
	clips.Awaken = clip(8.0, {
		K(0, nil, "LookAtHands"),
		K(0.5, {
			py = -0.2,
			T = { 10, 0, 0 },
			Hp = 40,
			RA = { 70, 0, 6 },
			LA = { 70, 0, -6 },
			RAL = { 100, 0, 0 },
			LAL = { 100, 0, 0 },
		}),
		K(1.0, {
			py = -0.2,
			T = { 12, 0, 0 },
			Hp = 44,
			RA = { 78, 0, 14 },
			LA = { 66, 0, -14 },
			RAL = { 120, 0, 0 },
			LAL = { 120, 0, 0 },
		}),
		K(1.5, {
			py = -0.18,
			T = { 4, 0, 0 },
			Hp = 24,
			RA = { 40, 0, 30 },
			LA = { 40, 0, -30 },
			RAL = { 40, 0, 0 },
			LAL = { 40, 0, 0 },
		}, "MonsterStart"),
		K(2.2, {
			py = -0.2,
			T = { 6, 6, 4 },
			Hp = 32,
			Hy = 24,
			RA = { 30, 0, 40 },
			LA = { 30, 0, -40 },
		}),
		K(3.0, {
			py = -0.26,
			T = { -6, -6, -4 },
			Hp = 30,
			Hy = -24,
			RA = { 20, 0, 50 },
			LA = { 20, 0, -50 },
		}),
		K(3.6, {
			py = -0.4,
			hip = { 6, 0, 0 },
			T = { -18, 0, 0 },
			Hp = 30,
			RA = { 0, 0, 56 },
			LA = { 0, 0, -56 },
			RAL = { 20, 0, 0 },
			LAL = { 20, 0, 0 },
		}),
		K(4.2, {
			py = -0.52,
			hip = { 8, 0, 0 },
			T = { -28, 0, 0 },
			Hp = 26,
			RA = { -10, 0, 62 },
			LA = { -10, 0, -62 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}, "ShellReveal"),
		K(5.0, {
			py = -0.62,
			hip = { 8, 0, 0 },
			T = { -34, 0, 0 },
			Hp = 30,
			RA = { 6, 0, 36 },
			LA = { 6, 0, -36 },
		}, "TransformationComplete"),
		K(5.4, {
			py = -1.0,
			hip = { 18, 0, 0 },
			T = { -50, 0, 0 },
			Hp = 30,
			RA = { 150, 0, 10 },
			LA = { 20, 0, -10 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}),
		K(5.65, { py = -1.1, T = { -54, 0, 0 }, RA = { 20, 0, 10 }, LA = { 150, 0, -10 } }),
		K(5.9, { py = -1.0, T = { -50, 0, 0 }, RA = { 150, 0, 10 }, LA = { 20, 0, -10 } }),
		K(6.15, { py = -1.1, T = { -54, 0, 0 }, RA = { 20, 0, 10 }, LA = { 150, 0, -10 } }),
		K(6.5, {
			py = -0.5,
			hip = { 4, 0, 0 },
			T = { -22, 0, 0 },
			Hp = 8,
			RA = { 20, 0, 40 },
			LA = { 20, 0, -40 },
		}),
		K(6.9, {
			py = 0.0,
			hip = { -6, 0, 0 },
			T = { 18, 0, 0 },
			Hp = -24,
			RA = { 30, 0, 110 },
			LA = { 30, 0, -110 },
			RAL = { 0, 0, 0 },
			LAL = { 0, 0, 0 },
		}, "FinalImpact"),
		K(
			7.5,
			{ py = -0.1, T = { 14, 0, 0 }, Hp = -20, RA = { 30, 0, 100 }, LA = { 30, 0, -100 } }
		),
		K(8.0, nil, "End"),
	}, false, A4)

	-- ───────────────────────── RIVER MONSTER ─────────────────────────
	clips.RvPuddle = clip(0.5, {
		K(0, nil, "Windup"),
		K(0.25, {
			py = -1.1,
			hip = { 14, 0, 0 },
			T = { -40, 0, 0 },
			Hp = 30,
			RA = { 70, 0, 14 },
			LA = { 70, 0, -14 },
		}),
		K(0.5, { py = -1.2, T = { -44, 0, 0 }, RA = { 76, 0, 14 }, LA = { 76, 0, -14 } }),
	}, false, A4)
	clips.RvDive = clip(0.3, {
		K(0, { py = -1.2, T = { -44, 0, 0 } }, "Dive"),
		K(0.3, {
			py = -0.2,
			hip = { 30, 0, 0 },
			T = { 40, 0, 0 },
			Hp = -10,
			RA = { 170, 0, 8 },
			LA = { 170, 0, -8 },
		}),
	}, false, A4)
	clips.RvSwim = clip(
		0.7,
		loop(0.7, 14, function(p)
			local s = sin(TAU * p)
			return {
				py = -0.6,
				hip = { 40, 0, 0 },
				T = { 30, 6 * s, 0 },
				Hp = -10,
				RA = { 150 + 20 * s, 0, 30 },
				LA = { 150 - 20 * s, 0, -30 },
			}
		end),
		true,
		A4
	)
	clips.RvEmerge = clip(0.5, {
		K(0, { py = -1.0, T = { -30, 0, 0 }, RA = { -20, 0, 20 } }, "Windup"),
		K(0.18, {
			py = 0.1,
			pF = 0.3,
			hip = { -4, 20, 0 },
			T = { 8, 24, 0 },
			Hp = -14,
			RA = { 175, 0, 8 },
			RAL = { 10, 0, 0 },
		}, "Emerge"),
		K(0.5, { py = -0.1, T = { 4, 16, 0 }, RA = { 150, 0, 10 } }),
	}, false, A4)
	clips.RvLeap = clip(0.5, {
		K(0, { py = 0.2, T = { 10, 0, 0 }, RA = { 150, 0, 20 }, LA = { 150, 0, -20 } }),
		K(0.5, {
			py = 0.3,
			hip = { 10, 0, 0 },
			T = { -6, 0, 0 },
			RA = { 170, 0, 10 },
			LA = { 170, 0, -10 },
		}),
	}, false, A4)
	clips.RvSlam = clip(0.6, {
		K(0, { py = 0.3, T = { 0, 0, 0 }, RA = { 170, 0, 10 }, LA = { 170, 0, -10 } }, "Windup"),
		K(0.15, {
			py = -0.8,
			hip = { -14, 0, 0 },
			T = { -40, 0, 0 },
			Hp = 30,
			RA = { 30, 0, 10 },
			LA = { 30, 0, -10 },
		}, "Impact"),
		K(0.6, nil, "End"),
	}, false, A4)

	-- ───────────────────────── TOXIC FART ─────────────────────────
	clips.TxRumble = clip(
		0.55,
		loop(0.55, 12, function(p)
			local s = sin(TAU * p * 5)
			return {
				py = -0.35,
				hip = { 8, 0, 0 },
				T = { -22 + 2 * s, 0, 0 },
				Hp = 24,
				RA = { 80, 0, -10 },
				LA = { 80, 0, 10 },
				RAL = { 110, 0, 0 },
				LAL = { 110, 0, 0 },
			}
		end),
		false,
		A4
	)
	clips.TxBuild = clip(
		1.0,
		loop(1.0, 20, function(p)
			local s = sin(TAU * p * 9) * p
			return {
				py = -0.6,
				hip = { 12, 0, 3 * s },
				R = { 0.9, 0, 18 },
				L = { -0.7, 0, 18 },
				T = { -34 + 3 * s, 0, 4 * s },
				Hp = 30,
				RA = { 84, 0, -6 },
				LA = { 84, 0, 6 },
				RAL = { 115, 0, 0 },
				LAL = { 115, 0, 0 },
			}
		end),
		false,
		A4
	)
	clips.TxRelease = clip(0.6, {
		K(0, { py = -0.6, T = { -34, 0, 0 } }, "ToxinRelease"),
		K(0.12, {
			py = -0.1,
			hip = { -10, 0, 0 },
			T = { 22, 0, 0 },
			Hp = -20,
			RA = { 40, 0, 90 },
			LA = { 40, 0, -90 },
			RAL = { 10, 0, 0 },
			LAL = { 10, 0, 0 },
		}),
		K(0.6, { py = -0.2, T = { 12, 0, 0 }, Hp = -8, RA = { 40, 0, 70 }, LA = { 40, 0, -70 } }),
	}, false, A4)
	clips.TxLaugh = clip(
		0.7,
		loop(0.7, 14, function(p)
			local s = sin(TAU * p * 5)
			return {
				py = -0.3 + 0.04 * s,
				T = { -14 + 5 * s, 0, 0 },
				Hp = 20 + 8 * s,
				RA = { 60, 0, 30 },
				LA = { 60, 0, -30 },
			}
		end),
		false,
		A4
	)

	-- ───────────────────────── SMILE IF YOU THINK PAPA HANDSOME ─────────────────────────
	clips.PpApproach = clip(0.7, {
		K(0, nil, "Windup"),
		K(0.3, { py = -0.05, T = { 6, 0, 0 }, Hp = 8, RA = { 150, 0, 22 }, RAL = { 120, 0, 0 } }), -- adjusts glasses
		K(0.7, {
			py = -0.1,
			T = { 8, 4, 0 },
			Hp = 10,
			Hr = 8,
			RA = { 146, 0, 22 },
			RAL = { 124, 0, 0 },
		}),
	}, false, A4)
	clips.PpGlassesOff = clip(0.9, {
		K(0, { RA = { 146, 0, 22 }, RAL = { 124, 0, 0 } }),
		K(0.4, {
			py = -0.1,
			T = { 10, 0, 0 },
			Hp = 20,
			Hr = 14,
			RA = { 150, 0, 14 },
			RAL = { 118, 0, 0 },
		}, "GlassesRemove"),
		K(0.9, {
			py = -0.12,
			T = { 12, 0, 0 },
			Hp = 30,
			Hr = 20,
			RA = { 70, 0, 50 },
			RAL = { 70, 0, 0 },
		}),
	}, false, A4)
	clips.PpReveal = clip(0.6, {
		K(0, {
			py = -0.12,
			T = { 12, 0, 0 },
			Hp = 30,
			Hr = 20,
			RA = { 70, 0, 50 },
			RAL = { 70, 0, 0 },
		}, "SmileReveal"),
		K(0.15, {
			py = -0.2,
			hip = { 10, 0, 0 },
			T = { -24, 0, 0 },
			Hp = 40,
			Hr = 0,
			RA = { 30, 0, 70 },
			LA = { 30, 0, -70 },
		}, "FearPulse"),
		K(0.6, { py = -0.24, T = { -26, 0, 0 }, Hp = 44, RA = { 30, 0, 72 }, LA = { 30, 0, -72 } }),
	}, false, A4)
	clips.PpStrike = clip(0.7, {
		K(0, nil, "Windup"),
		K(0.18, {
			py = -0.4,
			hip = { 0, 0, 0 },
			T = { -14, 0, 0 },
			RA = { -40, 0, 30 },
			LA = { -40, 0, -30 },
			RAL = { 60, 0, 0 },
			LAL = { 60, 0, 0 },
		}),
		K(0.3, {
			py = -0.34,
			pF = 0.6,
			T = { -2, 0, 0 },
			Hp = 14,
			RA = { 100, 0, 6 },
			LA = { 100, 0, -6 },
			RAL = { 4, 0, 0 },
			LAL = { 4, 0, 0 },
		}, "FinalImpact"),
		K(0.7, nil, "End"),
	}, false, A4)
	clips.PpGlassesOn = clip(0.9, {
		K(0, { RA = { 90, 0, 30 } }),
		K(0.4, { T = { 4, 0, 0 }, Hp = 14, RA = { 150, 0, 16 }, RAL = { 118, 0, 0 } }),
		K(0.9, nil, "End"),
	}, false, A4)

	-- ───────────────────────── GANGSTA OR MONSTA?! ─────────────────────────
	clips.MoLunge = clip(0.5, {
		K(0, {
			py = -0.8,
			hip = { 14, 0, 0 },
			T = { -36, 0, 0 },
			Hp = 30,
			RA = { 60, 0, 30 },
			LA = { 60, 0, -30 },
		}, "Windup"),
		K(0.2, {
			py = -0.5,
			pF = 0.8,
			hip = { 12, 0, 0 },
			T = { -24, 0, 0 },
			Hp = 20,
			RA = { 110, 0, 20 },
			LA = { 110, 0, -20 },
			RAL = { 6, 0, 0 },
			LAL = { 6, 0, 0 },
		}),
		K(0.5, { py = -0.46, T = { -22, 0, 0 }, RA = { 100, 0, 20 }, LA = { 100, 0, -20 } }),
	}, false, A4)
	clips.MoRevert = clip(
		0.9,
		loop(0.9, 18, function(p)
			local s = sin(TAU * p * 6) * (1 - p)
			return {
				py = -0.3 + 0.2 * p,
				T = { -20 + 24 * p, 4 * s, 0 },
				Hp = 24 - 14 * p,
				Hy = 14 * s,
				RA = { 40 + 30 * p, 0, 40 - 20 * p },
				LA = { 40 + 30 * p, 0, -40 + 20 * p },
			}
		end),
		false,
		A4
	)
	clips.MoTransform = clip(
		1.4,
		loop(1.4, 28, function(p)
			local s = sin(TAU * p * 10) * p
			return {
				py = -0.2 - 0.4 * p,
				hip = { 12 * p, 0, 0 },
				T = { 4 - 34 * p + 2 * s, 8 * s, 0 },
				Hp = 12 + 20 * p,
				Hy = 20 * s,
				RA = { 70 - 60 * p, 0, 10 + 50 * p },
				LA = { 70 - 60 * p, 0, -10 - 50 * p },
			}
		end),
		false,
		A4
	)
	clips.MoRampage = clip(0.5, {
		MK(0, nil, "Windup"),
		MK(0.12, {
			hip = { 10, -40, 0 },
			T = { -30, -60, 0 },
			Hy = 30,
			RA = { -10, 0, 70 },
			LA = { 20, 0, -30 },
		}),
		MK(0.26, {
			hip = { 6, 40, 0 },
			T = { -24, 60, 0 },
			Hy = -30,
			RA = { 100, 0, -20 },
			LA = { 60, 0, -50 },
		}, "Impact"),
		MK(0.5, nil, "End"),
	}, false, A4)
	clips.MoFinalWind = clip(
		0.9,
		loop(0.9, 18, function(p)
			local s = sin(TAU * p * 12)
			return {
				py = -0.5,
				pF = -0.3,
				hip = { 8, -40, 0 },
				T = { -28 + s, -60, 0 },
				Hp = 20,
				Hy = 10 * s,
				RA = { -50, 0, 50 },
				RAL = { 80, 0, 0 },
				LA = { 40, 0, -40 },
			}
		end),
		false,
		A4
	)
	clips.MoFinal = clip(0.8, {
		MK(
			0,
			{ hip = { 8, -40, 0 }, T = { -28, -60, 0 }, RA = { -50, 0, 50 }, RAL = { 80, 0, 0 } },
			"Windup"
		),
		MK(0.1, {
			pF = 0.9,
			py = -0.35,
			hip = { 0, 50, 0 },
			T = { -14, 66, 0 },
			Hp = 8,
			RA = { 100, 0, -6 },
			RAL = { 2, 0, 0 },
		}, "FinalImpact"),
		MK(0.4, { pF = 0.8, hip = { 0, 48, 0 }, T = { -14, 62, 0 }, RA = { 96, 0, -6 } }),
		MK(0.8, nil, "End"),
	}, false, A4)
	clips.MoEnd = clip(
		1.2,
		loop(1.2, 20, function(p)
			local s = sin(TAU * p * 3)
			local tw = if p > 0.6 and p < 0.75 then sin((p - 0.6) * 80) else 0
			return {
				py = -0.46 + 0.03 * s,
				hip = { 8, 4, 0 },
				T = { -26 + 2 * s, 4, 0 },
				Hp = 22,
				Hy = 20 * tw,
				RA = { 14, 0, 26 },
				LA = { 18, 0, -26 },
			}
		end),
		false,
		A4
	)

	return clips
end
