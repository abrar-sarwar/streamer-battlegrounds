--!strict
-- Procedural R15 animation clips, built into KeyframeSequences at runtime and registered locally with
-- KeyframeSequenceProvider. Registered ids are Studio/local-only (Roblox docs): they are for development
-- preview. Production clips must be authored in Blender / the Animation Editor, uploaded, and their asset ids
-- recorded in src/shared/Cosmetics/AssetIds.luau. Keep this data as the editable source until then.
--
-- Pose names follow the joint's Part1 (e.g. "RightUpperArm" animates the RightShoulder Motor6D).
-- Angles are degrees: { rx, ry, rz, px?, py?, pz? }.  +rx swings a hanging limb forward (-Z).
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")

local Clips = {}

export type PoseSpec = { number }
export type Frame = {
	T: number,
	Pose: { [string]: PoseSpec },
	Ease: Enum.PoseEasingStyle?,
	Dir: Enum.PoseEasingDirection?,
	Marker: string?,
}
export type Clip = {
	Length: number,
	Looped: boolean?,
	Priority: Enum.AnimationPriority?,
	Frames: { Frame },
}

local PARENT: { [string]: string } = {
	LowerTorso = "HumanoidRootPart",
	UpperTorso = "LowerTorso",
	Head = "UpperTorso",
	RightUpperArm = "UpperTorso",
	RightLowerArm = "RightUpperArm",
	RightHand = "RightLowerArm",
	LeftUpperArm = "UpperTorso",
	LeftLowerArm = "LeftUpperArm",
	LeftHand = "LeftLowerArm",
	RightUpperLeg = "LowerTorso",
	RightLowerLeg = "RightUpperLeg",
	RightFoot = "RightLowerLeg",
	LeftUpperLeg = "LowerTorso",
	LeftLowerLeg = "LeftUpperLeg",
	LeftFoot = "LeftLowerLeg",
}

local OUT = Enum.PoseEasingDirection.Out
local CUBIC = Enum.PoseEasingStyle.Cubic

local function cf(s: PoseSpec): CFrame
	return CFrame.new(s[4] or 0, s[5] or 0, s[6] or 0)
		* CFrame.Angles(math.rad(s[1]), math.rad(s[2]), math.rad(s[3]))
end

-- Shorthand used by the clip table below.
local function F(t: number, pose: { [string]: PoseSpec }, marker: string?): Frame
	return { T = t, Pose = pose, Marker = marker }
end

local I = { 0, 0, 0 } -- identity

-- ───────────────────────── clip data ─────────────────────────
local DEFS: { [string]: Clip } = {
	M1_1 = {
		Length = 0.4,
		Frames = {
			F(0, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
			}),
			F(0.07, {
				UpperTorso = { 0, -22, 0 },
				RightUpperArm = { -35, 0, 5 },
				RightLowerArm = { 95, 0, 0 },
				LeftUpperArm = { 55, 0, 15 },
				LeftLowerArm = { 105, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, 0.15 },
			}),
			F(0.12, {
				UpperTorso = { 0, 32, 0 },
				RightUpperArm = { 92, 0, -6 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { 55, 0, 15 },
				LeftLowerArm = { 105, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.7 },
			}, "Impact"),
			F(0.2, {
				UpperTorso = { 0, 28, 0 },
				RightUpperArm = { 88, 0, -6 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { 55, 0, 15 },
				LeftLowerArm = { 105, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.6 },
			}),
			F(0.4, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
			}),
		},
	},
	M1_2 = {
		Length = 0.4,
		Frames = {
			F(0, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
			}),
			F(0.07, {
				UpperTorso = { 0, 24, 0 },
				LeftUpperArm = { -35, 0, -5 },
				LeftLowerArm = { 95, 0, 0 },
				RightUpperArm = { 55, 0, -15 },
				RightLowerArm = { 105, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, 0.15 },
			}),
			F(0.12, {
				UpperTorso = { 0, -34, 0 },
				LeftUpperArm = { 92, 0, 6 },
				LeftLowerArm = { 0, 0, 0 },
				RightUpperArm = { 55, 0, -15 },
				RightLowerArm = { 105, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.7 },
			}, "Impact"),
			F(0.2, {
				UpperTorso = { 0, -30, 0 },
				LeftUpperArm = { 88, 0, 6 },
				LeftLowerArm = { 0, 0, 0 },
				RightUpperArm = { 55, 0, -15 },
				RightLowerArm = { 105, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.6 },
			}),
			F(0.4, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
			}),
		},
	},
	M1_3 = {
		Length = 0.45,
		Frames = {
			F(0, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LowerTorso = I,
				RightUpperLeg = I,
				LeftUpperLeg = I,
			}),
			F(0.08, {
				UpperTorso = { -8, -35, 0 },
				RightUpperArm = { -50, 0, 8 },
				RightLowerArm = { 100, 0, 0 },
				LeftUpperArm = { 40, 0, 20 },
				LowerTorso = { 0, 12, 0, 0, -0.3, 0.2 },
				RightUpperLeg = { 15, 0, 0 },
				LeftUpperLeg = { -15, 0, 0 },
			}),
			F(0.14, {
				UpperTorso = { -14, 48, 0 },
				RightUpperArm = { 98, 0, -4 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { -30, 0, 25 },
				LowerTorso = { 0, -18, 0, 0, -0.4, -1.3 },
				RightUpperLeg = { -25, 0, 0 },
				LeftUpperLeg = { 40, 0, 0 },
			}, "Impact"),
			F(0.24, {
				UpperTorso = { -12, 42, 0 },
				RightUpperArm = { 92, 0, -4 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { -30, 0, 25 },
				LowerTorso = { 0, -15, 0, 0, -0.4, -1.2 },
				RightUpperLeg = { -25, 0, 0 },
				LeftUpperLeg = { 40, 0, 0 },
			}),
			F(0.45, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LowerTorso = I,
				RightUpperLeg = I,
				LeftUpperLeg = I,
			}),
		},
	},
	M1_4 = { -- heavy overhand finisher
		Length = 0.9,
		Frames = {
			F(0, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
				Head = I,
			}),
			F(0.12, {
				UpperTorso = { 14, -50, 0 },
				RightUpperArm = { 165, 0, 10 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { 80, 0, 30 },
				LeftLowerArm = { 40, 0, 0 },
				LowerTorso = { 0, 25, 0, 0, -0.4, 0.5 },
				Head = { -10, 0, 0 },
			}),
			F(0.2, {
				UpperTorso = { -34, 62, 0 },
				RightUpperArm = { 55, 0, -8 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { -40, 0, 30 },
				LeftLowerArm = { 30, 0, 0 },
				LowerTorso = { 0, -30, 0, 0, -0.7, -1.8 },
				Head = { 18, 0, 0 },
			}, "Impact"),
			F(0.4, {
				UpperTorso = { -30, 55, 0 },
				RightUpperArm = { 50, 0, -8 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { -40, 0, 30 },
				LeftLowerArm = { 30, 0, 0 },
				LowerTorso = { 0, -28, 0, 0, -0.7, -1.7 },
				Head = { 18, 0, 0 },
			}),
			F(0.9, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
				Head = I,
			}),
		},
	},
	Uppercut = {
		Length = 0.85,
		Frames = {
			F(0, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LowerTorso = I,
				RightUpperLeg = I,
				LeftUpperLeg = I,
				RightLowerLeg = I,
				LeftLowerLeg = I,
			}),
			F(0.14, {
				UpperTorso = { -20, -20, 0 },
				RightUpperArm = { 15, 0, 5 },
				RightLowerArm = { 60, 0, 0 },
				LeftUpperArm = { 50, 0, 25 },
				LowerTorso = { 0, 0, 0, 0, -1.2, 0.2 },
				RightUpperLeg = { 60, 0, 0 },
				LeftUpperLeg = { 50, 0, 0 },
				RightLowerLeg = { -85, 0, 0 },
				LeftLowerLeg = { -75, 0, 0 },
			}),
			F(0.22, {
				UpperTorso = { 18, 15, 0 },
				RightUpperArm = { 165, 0, -5 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { 50, 0, 25 },
				LowerTorso = { 0, 0, 0, 0, 0.5, -0.6 },
				RightUpperLeg = { -10, 0, 0 },
				LeftUpperLeg = { 5, 0, 0 },
				RightLowerLeg = { 0, 0, 0 },
				LeftLowerLeg = { 0, 0, 0 },
			}, "Impact"),
			F(0.4, {
				UpperTorso = { 14, 12, 0 },
				RightUpperArm = { 160, 0, -5 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { 50, 0, 25 },
				LowerTorso = { 0, 0, 0, 0, 0.4, -0.5 },
			}),
			F(0.85, {
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				LowerTorso = I,
				RightUpperLeg = I,
				LeftUpperLeg = I,
				RightLowerLeg = I,
				LeftLowerLeg = I,
			}),
		},
	},
	Downslam = {
		Length = 0.85,
		Frames = {
			F(0, {
				UpperTorso = I,
				RightUpperArm = I,
				LeftUpperArm = I,
				RightLowerArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
			}),
			F(0.14, {
				UpperTorso = { 10, 0, 0 },
				RightUpperArm = { 175, 0, 15 },
				LeftUpperArm = { 175, 0, -15 },
				RightLowerArm = { 10, 0, 0 },
				LeftLowerArm = { 10, 0, 0 },
				LowerTorso = { 12, 0, 0 },
			}),
			F(0.22, {
				UpperTorso = { -40, 0, 0 },
				RightUpperArm = { 40, 0, 5 },
				LeftUpperArm = { 40, 0, -5 },
				RightLowerArm = { 0, 0, 0 },
				LeftLowerArm = { 0, 0, 0 },
				LowerTorso = { -30, 0, 0, 0, 0, -0.5 },
			}, "Impact"),
			F(0.45, {
				UpperTorso = { -34, 0, 0 },
				RightUpperArm = { 40, 0, 5 },
				LeftUpperArm = { 40, 0, -5 },
				LowerTorso = { -25, 0, 0 },
			}),
			F(0.85, {
				UpperTorso = I,
				RightUpperArm = I,
				LeftUpperArm = I,
				RightLowerArm = I,
				LeftLowerArm = I,
				LowerTorso = I,
			}),
		},
	},
	BlitzWindup = {
		Length = 0.3,
		Frames = {
			F(0, {
				LowerTorso = I,
				UpperTorso = I,
				RightUpperArm = I,
				RightLowerArm = I,
				LeftUpperArm = I,
				RightUpperLeg = I,
				RightLowerLeg = I,
				LeftUpperLeg = I,
				LeftLowerLeg = I,
			}),
			F(0.2, {
				LowerTorso = { -35, 0, 0, 0, -1.0, 0.2 },
				UpperTorso = { -15, 0, 0 },
				RightUpperArm = { -70, 0, 8 },
				RightLowerArm = { 30, 0, 0 },
				LeftUpperArm = { 60, 0, 25 },
				RightUpperLeg = { 55, 0, 0 },
				RightLowerLeg = { -80, 0, 0 },
				LeftUpperLeg = { -30, 0, 0 },
				LeftLowerLeg = { -40, 0, 0 },
			}),
			F(0.3, {
				LowerTorso = { -38, 0, 0, 0, -1.05, 0.25 },
				UpperTorso = { -18, 0, 0 },
				RightUpperArm = { -75, 0, 8 },
				RightLowerArm = { 30, 0, 0 },
				LeftUpperArm = { 60, 0, 25 },
				RightUpperLeg = { 58, 0, 0 },
				RightLowerLeg = { -85, 0, 0 },
				LeftUpperLeg = { -32, 0, 0 },
				LeftLowerLeg = { -42, 0, 0 },
			}),
		},
	},
	BlitzRun = {
		Length = 0.3,
		Looped = true,
		Frames = {
			F(0, {
				LowerTorso = { -40, 0, 0, 0, -0.4, -0.2 },
				UpperTorso = { -12, 0, 0 },
				RightUpperArm = { -80, 0, 8 },
				LeftUpperArm = { -80, 0, -8 },
				RightUpperLeg = { 55, 0, 0 },
				RightLowerLeg = { -70, 0, 0 },
				LeftUpperLeg = { -45, 0, 0 },
				LeftLowerLeg = { -20, 0, 0 },
				Head = { 28, 0, 0 },
			}),
			F(0.15, {
				LowerTorso = { -40, 0, 0, 0, -0.4, -0.2 },
				UpperTorso = { -12, 0, 0 },
				RightUpperArm = { -80, 0, 8 },
				LeftUpperArm = { -80, 0, -8 },
				RightUpperLeg = { -45, 0, 0 },
				RightLowerLeg = { -20, 0, 0 },
				LeftUpperLeg = { 55, 0, 0 },
				LeftLowerLeg = { -70, 0, 0 },
				Head = { 28, 0, 0 },
			}),
			F(0.3, {
				LowerTorso = { -40, 0, 0, 0, -0.4, -0.2 },
				UpperTorso = { -12, 0, 0 },
				RightUpperArm = { -80, 0, 8 },
				LeftUpperArm = { -80, 0, -8 },
				RightUpperLeg = { 55, 0, 0 },
				RightLowerLeg = { -70, 0, 0 },
				LeftUpperLeg = { -45, 0, 0 },
				LeftLowerLeg = { -20, 0, 0 },
				Head = { 28, 0, 0 },
			}),
		},
	},
	BlitzPunchA = {
		Length = 0.2,
		Frames = {
			F(0, {
				UpperTorso = { 0, -15, 0 },
				RightUpperArm = { 20, 0, 5 },
				RightLowerArm = { 90, 0, 0 },
				LowerTorso = I,
			}),
			F(0.06, {
				UpperTorso = { 0, 34, 0 },
				RightUpperArm = { 92, 0, -6 },
				RightLowerArm = { 0, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.5 },
			}, "Impact"),
			F(0.2, {
				UpperTorso = { 0, 20, 0 },
				RightUpperArm = { 80, 0, -6 },
				RightLowerArm = { 10, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.4 },
			}),
		},
	},
	BlitzPunchB = {
		Length = 0.2,
		Frames = {
			F(0, {
				UpperTorso = { 0, 15, 0 },
				LeftUpperArm = { 20, 0, -5 },
				LeftLowerArm = { 90, 0, 0 },
				LowerTorso = I,
			}),
			F(0.06, {
				UpperTorso = { 0, -34, 0 },
				LeftUpperArm = { 92, 0, 6 },
				LeftLowerArm = { 0, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.5 },
			}, "Impact"),
			F(0.2, {
				UpperTorso = { 0, -20, 0 },
				LeftUpperArm = { 80, 0, 6 },
				LeftLowerArm = { 10, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0, -0.4 },
			}),
		},
	},
	BlitzKick = {
		Length = 0.55,
		Frames = {
			F(0, {
				LowerTorso = I,
				UpperTorso = I,
				RightUpperLeg = I,
				RightLowerLeg = I,
				LeftUpperArm = I,
				RightUpperArm = I,
			}),
			F(0.08, {
				LowerTorso = { 0, 0, 0, 0, -0.5, 0 },
				UpperTorso = { -10, 0, 0 },
				RightUpperLeg = { 70, 0, 0 },
				RightLowerLeg = { -110, 0, 0 },
				LeftUpperArm = { 20, 0, -70 },
				RightUpperArm = { 20, 0, 70 },
			}),
			F(0.16, {
				LowerTorso = { 0, 120, 0, 0, 0.2, 0 },
				UpperTorso = { 5, 0, 0 },
				RightUpperLeg = { 85, 0, 0 },
				RightLowerLeg = { -20, 0, 0 },
				LeftUpperArm = { 20, 0, -70 },
				RightUpperArm = { 20, 0, 70 },
			}),
			F(0.24, {
				LowerTorso = { 0, 240, 0, 0, 0.3, 0 },
				UpperTorso = { 5, 0, 0 },
				RightUpperLeg = { 90, 0, 0 },
				RightLowerLeg = { 0, 0, 0 },
				LeftUpperArm = { 20, 0, -70 },
				RightUpperArm = { 20, 0, 70 },
			}),
			F(0.32, {
				LowerTorso = { 0, 360, 0, 0, 0.1, 0 },
				UpperTorso = { 5, 0, 0 },
				RightUpperLeg = { 92, 0, 0 },
				RightLowerLeg = { 0, 0, 0 },
				LeftUpperArm = { 20, 0, -70 },
				RightUpperArm = { 20, 0, 70 },
			}, "Impact"),
			F(0.55, {
				LowerTorso = I,
				UpperTorso = I,
				RightUpperLeg = I,
				RightLowerLeg = I,
				LeftUpperArm = I,
				RightUpperArm = I,
			}),
		},
	},
	BarkLean = {
		Length = 0.3,
		Frames = {
			F(0, { UpperTorso = I, Head = I, RightUpperArm = I, LeftUpperArm = I, LowerTorso = I }),
			F(0.2, {
				UpperTorso = { 18, 0, 0 },
				Head = { 20, 0, 0 },
				RightUpperArm = { -25, 0, 30 },
				LeftUpperArm = { -25, 0, -30 },
				LowerTorso = { 0, 0, 0, 0, -0.2, 0.2 },
			}),
			F(0.3, {
				UpperTorso = { 20, 0, 0 },
				Head = { 22, 0, 0 },
				RightUpperArm = { -28, 0, 32 },
				LeftUpperArm = { -28, 0, -32 },
				LowerTorso = { 0, 0, 0, 0, -0.2, 0.25 },
			}),
		},
	},
	BarkShout = {
		Length = 0.4,
		Frames = {
			F(0, {
				UpperTorso = { 18, 0, 0 },
				Head = { 20, 0, 0 },
				RightUpperArm = { -25, 0, 30 },
				LeftUpperArm = { -25, 0, -30 },
				LowerTorso = { 0, 0, 0, 0, -0.2, 0.2 },
			}),
			F(0.08, {
				UpperTorso = { -22, 0, 0 },
				Head = { -28, 0, 0 },
				RightUpperArm = { 35, 0, 45 },
				LeftUpperArm = { 35, 0, -45 },
				LowerTorso = { 0, 0, 0, 0, -0.2, -0.3 },
			}, "Impact"),
			F(
				0.4,
				{ UpperTorso = I, Head = I, RightUpperArm = I, LeftUpperArm = I, LowerTorso = I }
			),
		},
	},
	BarkFinal = {
		Length = 0.75,
		Frames = {
			F(0, {
				UpperTorso = { 18, 0, 0 },
				Head = { 20, 0, 0 },
				RightUpperArm = { -25, 0, 30 },
				LeftUpperArm = { -25, 0, -30 },
				LowerTorso = { 0, 0, 0, 0, -0.2, 0.2 },
			}),
			F(0.1, {
				UpperTorso = { 38, 0, 0 },
				Head = { 32, 0, 0 },
				RightUpperArm = { -45, 0, 40 },
				LeftUpperArm = { -45, 0, -40 },
				LowerTorso = { 8, 0, 0, 0, -0.3, 0.4 },
			}),
			F(0.2, {
				UpperTorso = { -38, 0, 0 },
				Head = { -38, 0, 0 },
				RightUpperArm = { 65, 0, 55 },
				LeftUpperArm = { 65, 0, -55 },
				LowerTorso = { -10, 0, 0, 0, -0.4, -0.9 },
			}, "Impact"),
			F(0.4, {
				UpperTorso = { -30, 0, 0 },
				Head = { -30, 0, 0 },
				RightUpperArm = { 60, 0, 50 },
				LeftUpperArm = { 60, 0, -50 },
				LowerTorso = { -8, 0, 0, 0, -0.4, -0.8 },
			}),
			F(
				0.75,
				{ UpperTorso = I, Head = I, RightUpperArm = I, LeftUpperArm = I, LowerTorso = I }
			),
		},
	},
	Block = {
		Length = 0.2,
		Looped = true,
		Priority = Enum.AnimationPriority.Action,
		Frames = {
			F(0, {
				UpperTorso = { -8, 0, 0 },
				RightUpperArm = { 60, 0, -18 },
				RightLowerArm = { 115, 0, 0 },
				LeftUpperArm = { 60, 0, 18 },
				LeftLowerArm = { 115, 0, 0 },
				Head = { 8, 0, 0 },
			}),
			F(0.2, {
				UpperTorso = { -8, 0, 0 },
				RightUpperArm = { 60, 0, -18 },
				RightLowerArm = { 115, 0, 0 },
				LeftUpperArm = { 60, 0, 18 },
				LeftLowerArm = { 115, 0, 0 },
				Head = { 8, 0, 0 },
			}),
		},
	},
	DashF = {
		Length = 0.35,
		Frames = {
			F(0, { LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I, Head = I }),
			F(0.06, {
				LowerTorso = { -32, 0, 0, 0, -0.3, -0.4 },
				UpperTorso = { -10, 0, 0 },
				RightUpperArm = { -60, 0, 10 },
				LeftUpperArm = { -60, 0, -10 },
				Head = { 25, 0, 0 },
			}),
			F(0.22, {
				LowerTorso = { -30, 0, 0, 0, -0.3, -0.4 },
				UpperTorso = { -10, 0, 0 },
				RightUpperArm = { -60, 0, 10 },
				LeftUpperArm = { -60, 0, -10 },
				Head = { 25, 0, 0 },
			}),
			F(
				0.35,
				{ LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I, Head = I }
			),
		},
	},
	DashB = {
		Length = 0.35,
		Frames = {
			F(0, { LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I, Head = I }),
			F(0.06, {
				LowerTorso = { 24, 0, 0, 0, -0.2, 0.3 },
				UpperTorso = { 8, 0, 0 },
				RightUpperArm = { 40, 0, 25 },
				LeftUpperArm = { 40, 0, -25 },
				Head = { -12, 0, 0 },
			}),
			F(0.22, {
				LowerTorso = { 22, 0, 0, 0, -0.2, 0.3 },
				UpperTorso = { 8, 0, 0 },
				RightUpperArm = { 40, 0, 25 },
				LeftUpperArm = { 40, 0, -25 },
				Head = { -12, 0, 0 },
			}),
			F(
				0.35,
				{ LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I, Head = I }
			),
		},
	},
	DashL = {
		Length = 0.35,
		Frames = {
			F(0, { LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I }),
			F(0.06, {
				LowerTorso = { 0, 0, 22, -0.3, -0.2, 0 },
				UpperTorso = { 0, 0, -8 },
				RightUpperArm = { 20, 0, 40 },
				LeftUpperArm = { 20, 0, -30 },
			}),
			F(0.22, {
				LowerTorso = { 0, 0, 20, -0.3, -0.2, 0 },
				UpperTorso = { 0, 0, -8 },
				RightUpperArm = { 20, 0, 40 },
				LeftUpperArm = { 20, 0, -30 },
			}),
			F(0.35, { LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I }),
		},
	},
	DashR = {
		Length = 0.35,
		Frames = {
			F(0, { LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I }),
			F(0.06, {
				LowerTorso = { 0, 0, -22, 0.3, -0.2, 0 },
				UpperTorso = { 0, 0, 8 },
				RightUpperArm = { 20, 0, 30 },
				LeftUpperArm = { 20, 0, -40 },
			}),
			F(0.22, {
				LowerTorso = { 0, 0, -20, 0.3, -0.2, 0 },
				UpperTorso = { 0, 0, 8 },
				RightUpperArm = { 20, 0, 30 },
				LeftUpperArm = { 20, 0, -40 },
			}),
			F(0.35, { LowerTorso = I, UpperTorso = I, RightUpperArm = I, LeftUpperArm = I }),
		},
	},
	Flinch = {
		Length = 0.4,
		Frames = {
			F(0, { UpperTorso = I, Head = I, RightUpperArm = I, LeftUpperArm = I, LowerTorso = I }),
			F(0.06, {
				UpperTorso = { 22, 0, 0 },
				Head = { 18, 0, 0 },
				RightUpperArm = { 25, 0, 35 },
				LeftUpperArm = { 25, 0, -35 },
				LowerTorso = { 8, 0, 0, 0, 0, 0.35 },
			}),
			F(
				0.4,
				{ UpperTorso = I, Head = I, RightUpperArm = I, LeftUpperArm = I, LowerTorso = I }
			),
		},
	},
	Stagger = { -- guard break / heavy reaction
		Length = 1.2,
		Frames = {
			F(0, { UpperTorso = I, Head = I, RightUpperArm = I, LeftUpperArm = I, LowerTorso = I }),
			F(0.1, {
				UpperTorso = { 30, 0, 12 },
				Head = { 25, 0, 0 },
				RightUpperArm = { 60, 0, 50 },
				LeftUpperArm = { 60, 0, -50 },
				LowerTorso = { 14, 0, 0, 0, -0.3, 0.5 },
			}),
			F(
				1.2,
				{ UpperTorso = I, Head = I, RightUpperArm = I, LeftUpperArm = I, LowerTorso = I }
			),
		},
	},
}

-- ───────────────── awakening cinematic clips (Action4 so they override everything) ─────────────────
local A4 = Enum.AnimationPriority.Action4
local CROUCH_LEGS = {
	LowerTorso = { 0, 0, 0, 0, -0.65, 0 },
	RightUpperLeg = { 50, 0, 0 },
	RightLowerLeg = { -100, 0, 0 },
	RightFoot = { 50, 0, 0 },
	LeftUpperLeg = { 50, 0, 0 },
	LeftLowerLeg = { -100, 0, 0 },
	LeftFoot = { 50, 0, 0 },
}
local function merge(a: { [string]: PoseSpec }, b: { [string]: PoseSpec }): { [string]: PoseSpec }
	local out: { [string]: PoseSpec } = table.clone(a)
	for k, v in b do
		out[k] = v
	end
	return out
end
local STAND = {
	LowerTorso = I,
	UpperTorso = I,
	Head = I,
	RightUpperArm = I,
	RightLowerArm = I,
	LeftUpperArm = I,
	LeftLowerArm = I,
	RightUpperLeg = I,
	RightLowerLeg = I,
	RightFoot = I,
	LeftUpperLeg = I,
	LeftLowerLeg = I,
	LeftFoot = I,
}

-- Always-on upper-body stance (Movement priority: arms/torso only, legs stay on the default run cycle).
DEFS.FightStance = {
	Length = 1.6,
	Looped = true,
	Priority = Enum.AnimationPriority.Movement,
	Frames = {
		F(0, {
			UpperTorso = { -6, 22, 0 },
			Head = { 4, -22, 0 },
			RightUpperArm = { 28, 0, 14 },
			RightLowerArm = { 112, 0, 0 },
			LeftUpperArm = { 48, 0, -8 },
			LeftLowerArm = { 108, 0, 0 },
		}),
		F(0.8, {
			UpperTorso = { -9, 24, 0 },
			Head = { 6, -24, 0 },
			RightUpperArm = { 33, 0, 16 },
			RightLowerArm = { 108, 0, 0 },
			LeftUpperArm = { 53, 0, -10 },
			LeftLowerArm = { 104, 0, 0 },
		}),
		F(1.6, {
			UpperTorso = { -6, 22, 0 },
			Head = { 4, -22, 0 },
			RightUpperArm = { 28, 0, 14 },
			RightLowerArm = { 112, 0, 0 },
			LeftUpperArm = { 48, 0, -8 },
			LeftLowerArm = { 108, 0, 0 },
		}),
	},
}

-- Sprint: forward lean, arms swept back.
DEFS.SprintPose = {
	Length = 0.6,
	Looped = true,
	Priority = Enum.AnimationPriority.Movement,
	Frames = {
		F(0, {
			UpperTorso = { -26, 0, 0 },
			Head = { 20, 0, 0 },
			RightUpperArm = { -75, 0, 10 },
			RightLowerArm = { 25, 0, 0 },
			LeftUpperArm = { -75, 0, -10 },
			LeftLowerArm = { 25, 0, 0 },
		}),
		F(0.3, {
			UpperTorso = { -30, 0, 0 },
			Head = { 24, 0, 0 },
			RightUpperArm = { -82, 0, 12 },
			RightLowerArm = { 30, 0, 0 },
			LeftUpperArm = { -82, 0, -12 },
			LeftLowerArm = { 30, 0, 0 },
		}),
		F(0.6, {
			UpperTorso = { -26, 0, 0 },
			Head = { 20, 0, 0 },
			RightUpperArm = { -75, 0, 10 },
			RightLowerArm = { 25, 0, 0 },
			LeftUpperArm = { -75, 0, -10 },
			LeftLowerArm = { 25, 0, 0 },
		}),
	},
}

-- ───────────────── locomotion + combat polish (leg-aware poses) ─────────────────
-- Poses here are built with mk(): the legs are solved with a 2-bone IK so planted feet stay on the ground
-- while the pelvis lunges, crouches and hops. Forward is +; angles in degrees.
local LEG_UP, LEG_LOW, HIP_Y, ANKLE_Y = 0.95, 0.75, 2.0, 0.3
local LIN = Enum.PoseEasingStyle.Linear
local TAU = math.pi * 2

local function legSolve(footF: number, lift: number, hipF: number, hipY: number): (number, number)
	local dx = footF - hipF
	local dy = hipY - (ANKLE_Y + lift)
	local dist = math.clamp(math.sqrt(dx * dx + dy * dy), 0.25, (LEG_UP + LEG_LOW) * 0.999)
	local theta = math.atan2(dx, dy)
	local alpha = math.acos(
		math.clamp((LEG_UP * LEG_UP + dist * dist - LEG_LOW * LEG_LOW) / (2 * LEG_UP * dist), -1, 1)
	)
	local gamma = math.acos(
		math.clamp(
			(LEG_UP * LEG_UP + LEG_LOW * LEG_LOW - dist * dist) / (2 * LEG_UP * LEG_LOW),
			-1,
			1
		)
	)
	return math.deg(theta + alpha), -math.deg(math.pi - gamma)
end

-- Spec fields: pF/py/px pelvis forward/down/side, hip {rx,ry,rz}, R/L = {footForward, lift, spread, toe},
-- Rr/Lr = raw {thigh, knee, spread, foot} (skips IK), T torso, H head, RA/RAL/LA/LAL arms.
local function mk(s: { [string]: any }): { [string]: PoseSpec }
	local out: { [string]: PoseSpec } = {}
	local pF: number = s.pF or 0
	local py: number = s.py or 0
	local hip: { number } = s.hip or { 0, 0, 0 }
	out.LowerTorso = { hip[1], hip[2], hip[3], s.px or 0, py, -pF }
	for _, side in { "Right", "Left" } do
		local key = if side == "Right" then "R" else "L"
		local sign = if side == "Right" then 1 else -1
		local raw: { number }? = s[key .. "r"]
		local a, k, w, foot
		if raw then
			a, k, w = raw[1], raw[2], raw[3] or 0
			foot = raw[4] or -(a + k)
		else
			local f: { number } = s[key] or { 0 }
			a, k = legSolve(f[1] or 0, f[2] or 0, pF, HIP_Y + py)
			w = f[3] or 0
			foot = -(a + k) + (f[4] or 0)
		end
		out[side .. "UpperLeg"] = { a - hip[1], 0, sign * w }
		out[side .. "LowerLeg"] = { k, 0, 0 }
		out[side .. "Foot"] = { foot, 0, -sign * w }
	end
	out.UpperTorso = s.T or I
	out.Head = s.H or I
	out.RightUpperArm = s.RA or I
	out.RightLowerArm = s.RAL or I
	out.LeftUpperArm = s.LA or I
	out.LeftLowerArm = s.LAL or I
	return out
end

-- Neutral bladed fight stance (right side leads). Everything below is expressed as overrides of this.
local BASE: { [string]: any } = {
	py = -0.22,
	hip = { 0, 12, 0 },
	R = { 0.6, 0, 7 },
	L = { -0.5, 0, 7 },
	T = { -6, 12, 0 },
	H = { 4, -24, 0 },
	RA = { 28, 0, 14 },
	RAL = { 112, 0, 0 },
	LA = { 48, 0, -8 },
	LAL = { 108, 0, 0 },
}
local function S(over: { [string]: any }?): { [string]: PoseSpec }
	local spec: { [string]: any } = table.clone(BASE)
	if over then
		for k, v in over do
			spec[k] = v
		end
	end
	return mk(spec)
end

-- Looping gait generator (walk, run, backpedal): thigh swing, knee flex, pelvis bob/sway/roll, counter-rotating
-- shoulders, opposite arm swing. dir = -1 plays the cycle backwards for backpedalling.
local function gait(g: { [string]: number }): { Frame }
	local frames: { Frame } = {}
	local n = g.n
	local function v(k: string, d: number): number
		return g[k] or d
	end
	for i = 0, n do
		local p = (i / n) * v("dir", 1)
		local c1, s1 = math.cos(TAU * p), math.sin(TAU * p)
		local c2 = math.cos(2 * TAU * p)
		local lean = v("lean", 0)
		local legs: { { number } } = {}
		local maxReach = 0
		for idx = 1, 2 do
			local pp = (p + (idx - 1) * 0.5) % 1
			local sw = math.max(0, -math.sin(TAU * pp))
			local ld = math.max(0, math.sin(TAU * pp))
			local a = v("mid", 0) + g.amp * math.cos(TAU * pp) + v("lift", 0) * sw
			local k = -(v("kStance", 8) + v("kSwing", 50) * sw + v("kLoad", 0) * ld)
			local reach = LEG_UP * math.cos(math.rad(a)) + LEG_LOW * math.cos(math.rad(a + k))
			maxReach = math.max(maxReach, reach)
			legs[idx] = { a, k }
		end
		local pose: { [string]: PoseSpec } = {}
		local py = -(LEG_UP + LEG_LOW - maxReach) + v("bob", 0) * -c2 - v("sink", 0)
		pose.LowerTorso =
			{ -lean, v("hipYaw", 0) * c1, v("hipRoll", 0) * s1, v("sway", 0) * s1, py, 0 }
		for idx, side in { "Right", "Left" } do
			local a, k = legs[idx][1], legs[idx][2]
			local sign = if idx == 1 then 1 else -1
			pose[side .. "UpperLeg"] = { a + lean, 0, sign * v("legOut", 0) }
			pose[side .. "LowerLeg"] = { k, 0, 0 }
			pose[side .. "Foot"] = { -(a + k) * 0.9, 0, -sign * v("legOut", 0) }
			-- arms swing opposite to the same-side leg
			local armPhase = if idx == 1 then -c1 else c1
			pose[side .. "UpperArm"] = {
				v("armMid", 0) + v("armSwing", 0) * armPhase,
				0,
				sign * (v("armOut", 8) + v("armFlare", 0) * math.max(0, armPhase)),
			}
			pose[side .. "LowerArm"] = {
				v("elbowMid", 20) + v("elbowAmp", 0) * math.max(0, armPhase) * 2 - v("elbowAmp", 0),
				0,
				0,
			}
		end
		local tyaw = -v("torsoYaw", 0) * c1 + v("blade", 0)
		pose.UpperTorso = {
			-v("torsoLean", 0) + v("chestPop", 0) * c2,
			tyaw,
			-v("shoulderRoll", 0) * s1,
			0,
			v("shrug", 0) * -c2,
			0,
		}
		pose.Head = {
			v("headPitch", 0) + v("nod", 0) * c2,
			-(tyaw + v("hipYaw", 0) * c1) * v("headLook", 0.9),
			-(pose.UpperTorso[3] + pose.LowerTorso[3]) * 0.6 + v("headTilt", 0) * s1,
		}
		table.insert(frames, { T = g.len * i / n, Pose = pose, Ease = LIN })
	end
	return frames
end

local function strafeGait(g: { [string]: number }, side: number): { Frame }
	local frames: { Frame } = {}
	local n = g.n
	for i = 0, n do
		local p = i / n
		local c1, s1 = math.cos(TAU * p), math.sin(TAU * p)
		local c2 = math.cos(2 * TAU * p)
		local maxReach = 0
		local legs: { { number } } = {}
		for idx = 1, 2 do
			local pp = (p + (idx - 1) * 0.5) % 1
			local sw = math.max(0, -math.sin(TAU * pp))
			local lam = g.mid + g.amp * math.cos(TAU * pp)
			local a = g.fore + g.foreAmp * math.cos(TAU * pp + 1)
			local k = -(g.kStance + g.kSwing * sw)
			local reach = (LEG_UP * math.cos(math.rad(a)) + LEG_LOW * math.cos(math.rad(a + k)))
				* math.cos(math.rad(lam))
			maxReach = math.max(maxReach, reach)
			legs[idx] = { a, k, lam }
		end
		local pose: { [string]: PoseSpec } = {}
		local py = -(LEG_UP + LEG_LOW - maxReach) + g.bob * -c2
		pose.LowerTorso =
			{ -g.lean, 12 + g.hipYaw * c1, -side * g.sideLean + g.hipRoll * s1, g.sway * s1, py, 0 }
		for idx, name in { "Right", "Left" } do
			local a, k, lam = legs[idx][1], legs[idx][2], legs[idx][3]
			pose[name .. "UpperLeg"] = { a + g.lean, 0, side * lam }
			pose[name .. "LowerLeg"] = { k, 0, 0 }
			pose[name .. "Foot"] = { -(a + k) * 0.9, 0, -side * lam }
			local armBob = (if idx == 1 then s1 else -s1) * g.armBob
			local base = if idx == 1 then BASE.RA else BASE.LA
			pose[name .. "UpperArm"] = { base[1] + armBob, 0, base[3] }
			pose[name .. "LowerArm"] =
				{ (if idx == 1 then BASE.RAL[1] else BASE.LAL[1]) - armBob * 0.5, 0, 0 }
		end
		pose.UpperTorso = { -6 + g.chestPop * c2, 12 - g.hipYaw * c1, g.shoulderRoll * s1 }
		pose.Head = { 4 + g.nod * c2, -24, -side * g.sideLean * 0.6 }
		table.insert(frames, { T = g.len * i / n, Pose = pose, Ease = LIN })
	end
	return frames
end

-- Walk: bouncy swagger. Designed speed ~11 studs/s per cycle (Locomotion scales playback by real speed).
DEFS.Walk = {
	Length = 0.64,
	Looped = true,
	Priority = Enum.AnimationPriority.Movement,
	Frames = gait({
		len = 0.64,
		n = 16,
		amp = 38,
		mid = 2,
		kStance = 9,
		kSwing = 62,
		kLoad = 10,
		lean = 5,
		legOut = 4,
		bob = 0.09,
		hipYaw = 10,
		hipRoll = 7,
		sway = 0.2,
		torsoYaw = 16,
		blade = 4,
		shoulderRoll = 9,
		chestPop = 3,
		shrug = 0.06,
		armMid = 6,
		armSwing = 34,
		armOut = 13,
		armFlare = 6,
		elbowMid = 28,
		elbowAmp = 20,
		headPitch = 2,
		nod = 4,
		headTilt = 5,
	}),
}

DEFS.Run = {
	Length = 0.46,
	Looped = true,
	Priority = Enum.AnimationPriority.Movement,
	Frames = gait({
		len = 0.46,
		n = 12,
		amp = 46,
		mid = 6,
		lift = 22,
		kStance = 18,
		kSwing = 100,
		kLoad = 26,
		lean = 22,
		legOut = 2,
		bob = -0.2,
		hipYaw = 8,
		hipRoll = 4,
		sway = 0.1,
		torsoYaw = 14,
		torsoLean = 8,
		shoulderRoll = 5,
		chestPop = 2,
		armMid = 6,
		armSwing = 78,
		armOut = 4,
		elbowMid = 88,
		elbowAmp = 16,
		headPitch = 28,
		nod = 3,
		headLook = 0.5,
	}),
}

DEFS.WalkBack = {
	Length = 0.7,
	Looped = true,
	Priority = Enum.AnimationPriority.Movement,
	Frames = gait({
		len = 0.7,
		n = 14,
		dir = -1,
		amp = 28,
		mid = -2,
		kStance = 14,
		kSwing = 52,
		kLoad = 8,
		lean = -5,
		legOut = 6,
		bob = 0.07,
		hipYaw = 6,
		hipRoll = 5,
		sway = 0.14,
		blade = 12,
		torsoYaw = 8,
		torsoLean = -4,
		shoulderRoll = 5,
		armMid = 36,
		armSwing = 12,
		armOut = 12,
		elbowMid = 100,
		elbowAmp = 8,
		headPitch = 4,
		nod = 2,
		headLook = 1.0,
	}),
}

local STRAFE = {
	len = 0.6,
	n = 12,
	mid = 4,
	amp = 20,
	fore = 6,
	foreAmp = 10,
	kStance = 20,
	kSwing = 55,
	bob = 0.07,
	lean = 4,
	sideLean = 7,
	hipYaw = 5,
	hipRoll = 4,
	sway = 0.1,
	chestPop = 2,
	shoulderRoll = 3,
	nod = 3,
	armBob = 6,
}
DEFS.StrafeL = {
	Length = 0.6,
	Looped = true,
	Priority = Enum.AnimationPriority.Movement,
	Frames = strafeGait(STRAFE, -1),
}
DEFS.StrafeR = {
	Length = 0.6,
	Looped = true,
	Priority = Enum.AnimationPriority.Movement,
	Frames = strafeGait(STRAFE, 1),
}

-- Idle: bladed stance, weight on the balls of the feet, breathing and a little bounce.
do
	local frames: { Frame } = {}
	local n = 8
	for i = 0, n do
		local b = i / n
		local ph = TAU * b
		local bounce = (1 - math.cos(2 * ph)) * 0.5
		local breath = math.sin(ph)
		table.insert(frames, {
			T = 1.6 * b,
			Ease = LIN,
			Pose = S({
				py = -0.2 - 0.06 * bounce,
				px = 0.05 * breath,
				hip = { 0, 12, 1.5 * breath },
				R = { 0.6, 0, 7, 8 },
				L = { -0.5, 0.03 * bounce, 7, 18 },
				T = { -6 - 2.5 * breath - 1 * bounce, 12, -1.5 * breath },
				H = { 4 + 1.5 * breath, -24, 1.5 * breath },
				RA = { 28 + 3 * breath, 0, 14 + 2 * bounce },
				RAL = { 112 - 3 * breath, 0, 0 },
				LA = { 48 - 2 * breath, 0, -8 - 2 * bounce },
				LAL = { 108 + 2 * breath, 0, 0 },
			}),
		})
	end
	DEFS.FightStance = {
		Length = 1.6,
		Looped = true,
		Priority = Enum.AnimationPriority.Movement,
		Frames = frames,
	}
end

-- ───────────── combat clips: same lengths and Impact markers as before, now with real leg work ─────────────
DEFS.M1_1 = {
	Length = 0.4,
	Frames = {
		F(0, S()),
		F(
			0.07,
			S({ -- wind-up: sink and coil back, fist cocked
				pF = -0.25,
				py = -0.38,
				hip = { 0, -10, 0 },
				R = { 0.45, 0, 8 },
				L = { -0.65, 0, 8 },
				T = { -4, -28, 0 },
				H = { 3, 36, 0 },
				RA = { -45, 0, 8 },
				RAL = { 100, 0, 0 },
				LA = { 58, 0, 15 },
				LAL = { 105, 0, 0 },
			})
		),
		F(
			0.12,
			S({ -- lunge step into the jab
				pF = 0.55,
				py = -0.42,
				hip = { 0, 24, 0 },
				R = { 1.3, 0, 8 },
				L = { -0.45, 0.1, 8, 25 },
				T = { -10, 22, 0 },
				H = { 6, -44, 0 },
				RA = { 95, 0, -6 },
				RAL = { 0, 0, 0 },
				LA = { 58, 0, 15 },
				LAL = { 105, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.16,
			S({ -- hold + overshoot
				pF = 0.62,
				py = -0.44,
				hip = { 0, 27, 0 },
				R = { 1.34, 0, 8 },
				L = { -0.45, 0.1, 8, 25 },
				T = { -11, 25, 0 },
				H = { 6, -48, 0 },
				RA = { 99, 0, -6 },
				RAL = { 0, 0, 0 },
				LA = { 58, 0, 15 },
				LAL = { 105, 0, 0 },
			})
		),
		F(
			0.22,
			S({
				pF = 0.5,
				py = -0.4,
				hip = { 0, 24, 0 },
				R = { 1.3, 0, 8 },
				L = { -0.45, 0.1, 8, 25 },
				T = { -10, 22, 0 },
				H = { 6, -44, 0 },
				RA = { 88, 0, -6 },
				RAL = { 6, 0, 0 },
				LA = { 58, 0, 15 },
				LAL = { 105, 0, 0 },
			})
		),
		F(0.4, S()),
	},
}
DEFS.M1_2 = {
	Length = 0.4,
	Frames = {
		F(0, S()),
		F(
			0.07,
			S({ -- coil the other way for the cross
				pF = -0.15,
				py = -0.36,
				hip = { 0, 34, 0 },
				R = { 0.6, 0, 8 },
				L = { -0.55, 0, 8 },
				T = { -4, 28, 0 },
				H = { 3, -62, 0 },
				LA = { -45, 0, -8 },
				LAL = { 100, 0, 0 },
				RA = { 50, 0, -15 },
				RAL = { 105, 0, 0 },
			})
		),
		F(
			0.12,
			S({ -- rear-foot pivot: hips snap through, heel lifts
				pF = 0.4,
				py = -0.4,
				hip = { 0, -26, 0 },
				R = { 1.0, 0, 8 },
				L = { -0.2, 0.12, 8, 35 },
				T = { -10, -22, 0 },
				H = { 6, 42, 0 },
				LA = { 95, 0, 6 },
				LAL = { 0, 0, 0 },
				RA = { 50, 0, -15 },
				RAL = { 105, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.16,
			S({
				pF = 0.46,
				py = -0.42,
				hip = { 0, -29, 0 },
				R = { 1.02, 0, 8 },
				L = { -0.2, 0.12, 8, 35 },
				T = { -11, -25, 0 },
				H = { 6, 46, 0 },
				LA = { 99, 0, 6 },
				LAL = { 0, 0, 0 },
				RA = { 50, 0, -15 },
				RAL = { 105, 0, 0 },
			})
		),
		F(
			0.22,
			S({
				pF = 0.4,
				py = -0.4,
				hip = { 0, -26, 0 },
				R = { 1.0, 0, 8 },
				L = { -0.2, 0.12, 8, 35 },
				T = { -10, -22, 0 },
				H = { 6, 42, 0 },
				LA = { 88, 0, 6 },
				LAL = { 6, 0, 0 },
				RA = { 50, 0, -15 },
				RAL = { 105, 0, 0 },
			})
		),
		F(0.4, S()),
	},
}
DEFS.M1_3 = {
	Length = 0.45,
	Frames = {
		F(0, S()),
		F(
			0.08,
			S({ -- deep coil, weight on the back leg
				pF = -0.3,
				py = -0.5,
				hip = { 0, -16, 0 },
				R = { 0.4, 0.06, 8 },
				L = { -0.7, 0, 9 },
				T = { -8, -38, 0 },
				H = { 4, 50, 0 },
				RA = { -52, 0, 8 },
				RAL = { 100, 0, 0 },
				LA = { 42, 0, 20 },
				LAL = { 100, 0, 0 },
			})
		),
		F(
			0.14,
			S({ -- big lunge through the target
				pF = 0.95,
				py = -0.58,
				hip = { 0, 26, 0 },
				R = { 1.6, 0, 9 },
				L = { -0.3, 0.2, 9, 30 },
				T = { -18, 36, 0 },
				H = { 8, -58, 0 },
				RA = { 100, 0, -4 },
				RAL = { 0, 0, 0 },
				LA = { -30, 0, 25 },
				LAL = { 60, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.19,
			S({
				pF = 1.05,
				py = -0.6,
				hip = { 0, 29, 0 },
				R = { 1.66, 0, 9 },
				L = { -0.3, 0.2, 9, 30 },
				T = { -20, 40, 0 },
				H = { 8, -62, 0 },
				RA = { 104, 0, -4 },
				RAL = { 0, 0, 0 },
				LA = { -32, 0, 25 },
				LAL = { 60, 0, 0 },
			})
		),
		F(
			0.26,
			S({
				pF = 0.95,
				py = -0.56,
				hip = { 0, 26, 0 },
				R = { 1.6, 0, 9 },
				L = { -0.3, 0.2, 9, 30 },
				T = { -16, 34, 0 },
				H = { 8, -56, 0 },
				RA = { 92, 0, -4 },
				RAL = { 4, 0, 0 },
				LA = { -30, 0, 25 },
				LAL = { 60, 0, 0 },
			})
		),
		F(0.45, S()),
	},
}
DEFS.M1_4 = { -- heavy overhand finisher
	Length = 0.9,
	Frames = {
		F(0, S()),
		F(
			0.05,
			S({ -- load: drop into the legs
				pF = -0.1,
				py = -0.55,
				hip = { 4, 4, 0 },
				R = { 0.5, 0, 10 },
				L = { -0.65, 0, 10 },
				T = { 4, -20, 0 },
				H = { 4, 20, 0 },
				RA = { 90, 0, 14 },
				RAL = { 60, 0, 0 },
				LA = { 60, 0, 22 },
				LAL = { 70, 0, 0 },
			})
		),
		F(
			0.12,
			S({ -- fist raised high, body coiled and rising
				pF = -0.35,
				py = -0.25,
				hip = { 8, -24, 0 },
				R = { 0.45, 0.05, 9 },
				L = { -0.75, 0.05, 10, 20 },
				T = { 16, -52, 0 },
				H = { -8, 74, 0 },
				RA = { 165, 0, 10 },
				RAL = { 20, 0, 0 },
				LA = { 80, 0, 30 },
				LAL = { 40, 0, 0 },
			})
		),
		F(
			0.2,
			S({ -- overhand crash with a stomping lunge
				pF = 1.2,
				py = -0.7,
				hip = { -10, 30, 0 },
				R = { 1.95, 0, 10 },
				L = { -0.2, 0.22, 10, 30 },
				T = { -36, 64, 0 },
				H = { 18, -90, 0 },
				RA = { 55, 0, -8 },
				RAL = { 0, 0, 0 },
				LA = { -40, 0, 30 },
				LAL = { 30, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.27,
			S({
				pF = 1.3,
				py = -0.76,
				hip = { -12, 32, 0 },
				R = { 2.0, 0, 10 },
				L = { -0.2, 0.22, 10, 30 },
				T = { -40, 68, 0 },
				H = { 18, -95, 0 },
				RA = { 50, 0, -8 },
				RAL = { 0, 0, 0 },
				LA = { -42, 0, 30 },
				LAL = { 30, 0, 0 },
			})
		),
		F(
			0.45,
			S({
				pF = 1.2,
				py = -0.7,
				hip = { -10, 30, 0 },
				R = { 1.95, 0, 10 },
				L = { -0.2, 0.22, 10, 30 },
				T = { -32, 58, 0 },
				H = { 18, -88, 0 },
				RA = { 50, 0, -8 },
				RAL = { 0, 0, 0 },
				LA = { -40, 0, 30 },
				LAL = { 30, 0, 0 },
			})
		),
		F(
			0.68,
			S({ pF = 0.5, py = -0.4, hip = { -3, 20, 0 }, R = { 1.1, 0, 8 }, L = { -0.4, 0.05, 8 } })
		),
		F(0.9, S()),
	},
}
DEFS.Uppercut = {
	Length = 0.85,
	Frames = {
		F(0, S()),
		F(
			0.14,
			S({ -- crouch deep, fist dropped
				pF = 0.1,
				py = -1.0,
				hip = { 6, 0, 0 },
				R = { 0.7, 0, 14 },
				L = { -0.6, 0, 14 },
				T = { -20, -22, 0 },
				H = { 22, 20, 0 },
				RA = { 15, 0, 5 },
				RAL = { 60, 0, 0 },
				LA = { 50, 0, 25 },
				LAL = { 90, 0, 0 },
			})
		),
		F(
			0.22,
			S({ -- explode upward off the ground
				pF = 0.45,
				py = 0.35,
				hip = { 4, 10, 0 },
				R = { 0.9, 0.55, 8 },
				L = { -0.2, 0.4, 8 },
				T = { 20, 16, 0 },
				H = { -18, -14, 0 },
				RA = { 168, 0, -5 },
				RAL = { 0, 0, 0 },
				LA = { 55, 0, 25 },
				LAL = { 100, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.27,
			S({
				pF = 0.5,
				py = 0.5,
				hip = { 4, 10, 0 },
				R = { 1.0, 0.7, 8 },
				L = { -0.1, 0.55, 8 },
				T = { 24, 16, 0 },
				H = { -22, -14, 0 },
				RA = { 172, 0, -5 },
				RAL = { 0, 0, 0 },
				LA = { 55, 0, 25 },
				LAL = { 100, 0, 0 },
			})
		),
		F(
			0.45,
			S({
				pF = 0.4,
				py = 0.2,
				hip = { 2, 8, 0 },
				R = { 0.8, 0.4, 8 },
				L = { -0.2, 0.3, 8 },
				T = { 14, 12, 0 },
				H = { -8, -10, 0 },
				RA = { 160, 0, -5 },
				RAL = { 0, 0, 0 },
				LA = { 50, 0, 25 },
				LAL = { 100, 0, 0 },
			})
		),
		F(
			0.62,
			S({ pF = 0.2, py = -0.55, hip = { 4, 10, 0 }, R = { 0.75, 0, 10 }, L = { -0.5, 0, 10 } })
		),
		F(0.85, S()),
	},
}
DEFS.Downslam = {
	Length = 0.85,
	Frames = {
		F(0, S()),
		F(
			0.14,
			S({ -- leap, arms overhead, back arched, legs tucked
				pF = 0.1,
				py = 0.45,
				hip = { 12, 0, 0 },
				R = { 0.55, 0.7, 12 },
				L = { -0.2, 0.55, 12 },
				T = { 10, 0, 0 },
				H = { -14, 0, 0 },
				RA = { 175, 0, 15 },
				RAL = { 10, 0, 0 },
				LA = { 175, 0, -15 },
				LAL = { 10, 0, 0 },
			})
		),
		F(
			0.22,
			S({ -- crash down into a wide low crouch, both fists driving down
				pF = 0.3,
				py = -0.85,
				hip = { -30, 0, 0 },
				R = { 0.95, 0, 16 },
				L = { -0.7, 0, 16 },
				T = { -40, 0, 0 },
				H = { 28, 0, 0 },
				RA = { 40, 0, 5 },
				RAL = { 0, 0, 0 },
				LA = { 40, 0, -5 },
				LAL = { 0, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.3,
			S({
				pF = 0.35,
				py = -0.92,
				hip = { -32, 0, 0 },
				R = { 1.0, 0, 17 },
				L = { -0.75, 0, 17 },
				T = { -42, 0, 0 },
				H = { 30, 0, 0 },
				RA = { 36, 0, 5 },
				RAL = { 0, 0, 0 },
				LA = { 36, 0, -5 },
				LAL = { 0, 0, 0 },
			})
		),
		F(
			0.52,
			S({
				pF = 0.3,
				py = -0.85,
				hip = { -25, 0, 0 },
				R = { 0.95, 0, 16 },
				L = { -0.7, 0, 16 },
				T = { -34, 0, 0 },
				H = { 24, 0, 0 },
				RA = { 40, 0, 5 },
				RAL = { 0, 0, 0 },
				LA = { 40, 0, -5 },
				LAL = { 0, 0, 0 },
			})
		),
		F(0.85, S()),
	},
}

-- Speed Blitz clips
-- SPEED BLITZ clips. Sequence: Set (sprinter's set, rock back) -> Run (loop) -> Trip (leg hook while running) ->
-- Turn (skid, spin 180; the server turns the root 180 at the end) -> Run -> PunchHeavy (lunge, knockdown punch).
-- SPRINT is the shared mid-stride pose they all start/end near, so the blends between them do not pop.
do
	local SPRINT = S({
		pF = 0.3,
		py = -0.78,
		hip = { -28, 8, 0 },
		R = { 1.1, 0, 8 },
		L = { -0.9, 0.25, 8, 15 },
		T = { -14, 0, 0 },
		H = { 20, 0, 0 },
		RA = { -40, 0, 8 },
		RAL = { 85, 0, 0 },
		LA = { 70, 0, 20 },
		LAL = { 85, 0, 0 },
	})
	local function setPose(over: { [string]: any }): { [string]: PoseSpec }
		local spec: { [string]: any } = {
			pF = 0.45,
			py = -0.6,
			hip = { -24, 0, 0 },
			R = { 0.9, 0, 9 },
			L = { -1.6, 0, 9 },
			T = { -50, 0, 0 },
			H = { 38, 0, 0 },
			RA = { 92, 0, 8 },
			RAL = { 0, 0, 0 },
			LA = { 35, 0, -16 },
			LAL = { 15, 0, 0 },
		}
		for k, v in over do
			spec[k] = v
		end
		return S(spec)
	end
	local SET = setPose({})
	DEFS.BlitzSet = {
		Length = 0.55,
		Priority = A4,
		Frames = {
			F(0, S()),
			F(
				0.14,
				S({ -- start to drop: knees bend, torso tips forward, a hand reaches down
					pF = 0.3,
					py = -0.62,
					hip = { -14, 4, 0 },
					R = { 0.8, 0, 9 },
					L = { -0.9, 0, 9 },
					T = { -30, 4, 0 },
					H = { 22, -8, 0 },
					RA = { 55, 0, 12 },
					RAL = { 40, 0, 0 },
					LA = { 40, 0, -10 },
					LAL = { 50, 0, 0 },
				})
			),
			F(0.3, setPose({ py = -0.66 })), -- settled in the blocks
			F(0.36, SET),
			F(
				0.43,
				setPose({ -- rock back: hips up and back, weight on the back leg
					pF = 0.1,
					py = -0.42,
					hip = { -30, 0, 0 },
					R = { 0.5, 0, 9 },
					L = { -1.5, 0, 9 },
					T = { -56, 0, 0 },
				})
			),
			F(
				0.55,
				setPose({
					pF = 0.0,
					py = -0.38,
					hip = { -32, 0, 0 },
					R = { 0.4, 0, 9 },
					L = { -1.5, 0, 9 },
					T = { -58, 0, 0 },
				})
			),
		},
	}
	DEFS.BlitzTrip = {
		Length = 0.32,
		Priority = A4,
		Frames = {
			F(0, SPRINT),
			F(
				0.07,
				S({ -- drop low and hook the lead leg out sideways across the victim's shins
					pF = 0.3,
					py = -1.15,
					hip = { -20, 28, 0 },
					Rr = { 78, -8, 48, 20 },
					L = { -0.9, 0, 12 },
					T = { -30, 20, 0 },
					H = { 20, -30, 0 },
					RA = { 25, 0, 20 },
					RAL = { 50, 0, 0 },
					LA = { 95, 0, -22 },
					LAL = { 0, 0, 0 },
				}),
				"Impact"
			),
			F(
				0.16,
				S({
					pF = 0.3,
					py = -1.0,
					hip = { -24, 16, 0 },
					Rr = { 40, -40, 20, 30 },
					L = { -1.0, 0.1, 10 },
					T = { -22, 10, 0 },
					H = { 20, -16, 0 },
					RA = { 10, 0, 18 },
					RAL = { 70, 0, 0 },
					LA = { 70, 0, -22 },
					LAL = { 40, 0, 0 },
				})
			),
			F(0.32, SPRINT),
		},
	}
	-- Brake and turn (0.28 s brake + 0.3 s turn, matching SpeedBlitz.luau): he jams the lead leg out straight and
	-- slides on it, snaps his head round to find the victim, then the SERVER yaws the root while the body catches up.
	local BRAKE = {
		pF = -0.35,
		py = -0.55,
		hip = { 20, 18, 0 },
		R = { 1.9, 0, 6 },
		L = { -0.5, 0, 16 },
		T = { 16, 22, 0 },
		RA = { 20, 0, 55 },
		RAL = { 35, 0, 0 },
		LA = { 55, 0, -40 },
		LAL = { 50, 0, 0 },
	}
	local function brake(over: { [string]: any }): { [string]: PoseSpec }
		local spec: { [string]: any } = table.clone(BRAKE)
		for k, v in over do
			spec[k] = v
		end
		return S(spec)
	end
	DEFS.BlitzTurn = {
		Length = 0.58,
		Priority = A4,
		Frames = {
			F(0, SPRINT),
			F(0.08, brake({ H = { 0, 20, 0 } })), -- heel jams in
			F(0.18, brake({ py = -0.68, H = { 4, 78, 0 }, T = { 12, 34, 0 } })), -- face turned back at them
			F(0.28, brake({ py = -0.7, H = { 6, 82, 0 }, T = { 8, 40, 0 } })), -- held beat
			F(0.42, brake({ py = -0.72, R = { 0.9, 0, 12 }, T = { -4, 20, 0 }, H = { 8, 34, 0 } })),
			F(0.58, SPRINT),
		},
	}
	local function lunge(over: { [string]: any }): { [string]: PoseSpec }
		local spec: { [string]: any } = {
			pF = 0.5,
			py = -0.7,
			hip = { -16, 0, 0 },
			R = { 1.6, 0, 10 },
			L = { -1.1, 0.1, 10 },
			T = { -14, 0, 0 },
			H = { 14, 0, 0 },
			RA = { -70, 0, 14 },
			RAL = { 95, 0, 0 },
			LA = { 65, 0, -12 },
			LAL = { 70, 0, 0 },
		}
		for k, v in over do
			spec[k] = v
		end
		return S(spec)
	end
	DEFS.BlitzPunchHeavy = {
		Length = 0.55,
		Priority = A4,
		Frames = {
			F(0, SPRINT),
			F(
				0.07,
				lunge({ -- plant and cock the right fist way back, torso wound
					hip = { -18, -30, 0 },
					T = { -14, -48, 0 },
					H = { 14, 48, 0 },
					RA = { -85, 0, 22 },
					RAL = { 100, 0, 0 },
				})
			),
			F(
				0.14,
				lunge({ -- last loaded instant
					pF = 0.42,
					py = -0.78,
					hip = { -18, -38, 0 },
					T = { -14, -55, 0 },
					H = { 14, 56, 0 },
					RA = { -95, 0, 24 },
					RAL = { 105, 0, 0 },
				})
			),
			F(
				0.2,
				lunge({ -- huge lunge: hips drive through, fist lands
					pF = 1.0,
					py = -0.62,
					hip = { -12, 36, 0 },
					R = { 2.0, 0, 10 },
					L = { -0.9, 0.1, 10 },
					T = { -16, 40, 0 },
					H = { 8, -48, 0 },
					RA = { 98, 0, -4 },
					RAL = { 0, 0, 0 },
				}),
				"Impact"
			),
			F(
				0.27,
				lunge({
					pF = 1.08,
					py = -0.6,
					hip = { -12, 42, 0 },
					R = { 2.05, 0, 10 },
					L = { -0.85, 0.1, 10 },
					T = { -16, 46, 0 },
					H = { 8, -52, 0 },
					RA = { 106, 0, -4 },
					RAL = { 0, 0, 0 },
				})
			),
			F(
				0.38,
				lunge({
					pF = 0.9,
					py = -0.55,
					hip = { -10, 30, 0 },
					R = { 1.9, 0, 10 },
					T = { -12, 30, 0 },
					H = { 8, -40, 0 },
					RA = { 84, 0, 0 },
					RAL = { 14, 0, 0 },
				})
			),
			F(0.55, S()),
		},
	}

	-- Air slam: tuck and rise with both fists locked overhead, then hammer them straight down.
	local RISE = {
		py = 0,
		hip = { 8, 0, 0 },
		R = { 0.7, 1.1, 8 },
		L = { -0.5, 0.9, 8 },
		T = { 20, 0, 0 },
		H = { -18, 0, 0 },
		RA = { 172, 0, -8 },
		RAL = { 35, 0, 0 },
		LA = { 172, 0, 8 },
		LAL = { 35, 0, 0 },
	}
	DEFS.BlitzLeap = {
		Length = 0.32,
		Priority = A4,
		Frames = {
			F(0, S({ py = -0.8, T = { -22, 0, 0 }, RA = { -45, 0, 20 }, LA = { -45, 0, -20 } })),
			F(
				0.12,
				S({
					py = 0,
					T = { 4, 0, 0 },
					R = { 0.2, 0.4, 6 },
					L = { -0.4, 0.2, 6 },
					RA = { 120, 0, 0 },
					LA = { 120, 0, 0 },
				})
			),
			F(0.32, S(RISE)),
		},
	}
	local HAMMER = S({
		py = -0.1,
		hip = { -26, 0, 0 },
		R = { 0.9, 0.7, 10 },
		L = { -0.8, 0.5, 10 },
		T = { -38, 0, 0 },
		H = { 26, 0, 0 },
		RA = { 38, 0, -10 },
		RAL = { 4, 0, 0 },
		LA = { 38, 0, 10 },
		LAL = { 4, 0, 0 },
	})
	DEFS.BlitzSpike = {
		Length = 0.55,
		Priority = A4,
		Frames = {
			F(0, S(RISE)),
			F(0.08, S(RISE)),
			F(0.14, HAMMER, "Impact"),
			F(0.34, HAMMER),
			F(0.55, S({ py = -0.7, T = { -18, 0, 0 } })),
		},
	}

	-- WHIFF CELEBRATION ("SIUUU"): skid, crouch, jump with a full 360 spin, land facing forward with arms spread wide
	-- and chest out, hold, recover. Takeoff at 0.28 s and landing at ~0.82 s match SpeedBlitz.luau's jump arc.
	local SUI_SPREAD = S({
		pF = 0,
		py = -0.12,
		hip = { -4, 372, 0 },
		R = { 0.6, 0, 14 },
		L = { -0.6, 0, 14 },
		T = { -24, 12, 0 },
		H = { -22, -24, 0 },
		RA = { 30, 0, 80 },
		RAL = { 5, 0, 0 },
		LA = { 30, 0, -80 },
		LAL = { 5, 0, 0 },
	})
	DEFS.BlitzSui = {
		Length = 1.6,
		Priority = A4,
		Frames = {
			F(0, SPRINT),
			F(
				0.12,
				S({ -- skid: sit back on planted feet, arms out
					pF = -0.1,
					py = -0.6,
					hip = { 12, 10, 0 },
					R = { 1.3, 0, 14 },
					L = { 0.2, 0, 14 },
					T = { 10, 6, 0 },
					H = { 0, -6, 0 },
					RA = { 40, 0, 60 },
					RAL = { 40, 0, 0 },
					LA = { 40, 0, -60 },
					LAL = { 40, 0, 0 },
				})
			),
			F(
				0.24,
				S({ -- load the jump: deep crouch, arms swung back
					pF = 0.05,
					py = -0.92,
					hip = { -6, 14, 0 },
					R = { 0.5, 0, 10 },
					L = { -0.4, 0, 10 },
					T = { -6, 12, 0 },
					H = { 6, -24, 0 },
					RA = { -50, 0, 24 },
					RAL = { 30, 0, 0 },
					LA = { -50, 0, -24 },
					LAL = { 30, 0, 0 },
				})
			),
			F(
				0.32,
				S({ -- takeoff: stretch up, arms thrown overhead, spin starts
					pF = 0.0,
					py = 0.12,
					hip = { 0, 70, 0 },
					R = { 0.2, 0.5, 8 },
					L = { -0.2, 0.5, 8 },
					T = { -10, 12, 0 },
					H = { -6, -24, 0 },
					RA = { 150, 0, 25 },
					RAL = { 10, 0, 0 },
					LA = { 150, 0, -25 },
					LAL = { 10, 0, 0 },
				})
			),
			F(
				0.46,
				S({ -- peak: tucked, spinning
					pF = 0.0,
					py = 0.2,
					hip = { 0, 200, 0 },
					Rr = { 50, -75, 6 },
					Lr = { 40, -65, 6 },
					T = { 4, 12, 0 },
					H = { 4, -24, 0 },
					RA = { 70, 0, 22 },
					RAL = { 80, 0, 0 },
					LA = { 70, 0, -22 },
					LAL = { 80, 0, 0 },
				})
			),
			F(
				0.64,
				S({ -- legs reach for the ground, arms opening
					pF = 0.0,
					py = 0.12,
					hip = { 0, 320, 0 },
					Rr = { 22, -28, 8 },
					Lr = { 16, -22, 8 },
					T = { -10, 12, 0 },
					H = { -4, -24, 0 },
					RA = { 60, 0, 66 },
					RAL = { 20, 0, 0 },
					LA = { 60, 0, -66 },
					LAL = { 20, 0, 0 },
				})
			),
			F(
				0.84,
				S({ -- touchdown: absorb, chest already coming out
					pF = 0.05,
					py = -0.6,
					hip = { -2, 372, 0 },
					R = { 0.8, 0, 12 },
					L = { -0.7, 0, 12 },
					T = { -14, 12, 0 },
					H = { -10, -24, 0 },
					RA = { 40, 0, 68 },
					RAL = { 20, 0, 0 },
					LA = { 40, 0, -68 },
					LAL = { 20, 0, 0 },
				})
			),
			F(0.98, SUI_SPREAD),
			F(
				1.24,
				S({ -- hold with a slight chest breathe
					pF = 0,
					py = -0.14,
					hip = { -4, 372, 0 },
					R = { 0.6, 0, 14 },
					L = { -0.6, 0, 14 },
					T = { -27, 12, 0 },
					H = { -24, -24, 0 },
					RA = { 32, 0, 84 },
					RAL = { 5, 0, 0 },
					LA = { 32, 0, -84 },
					LAL = { 5, 0, 0 },
				})
			),
			F(1.6, S({ hip = { 0, 372, 0 } })),
		},
	}
end

local blitzGait = gait({
	len = 0.34,
	n = 8,
	amp = 62, -- long strides
	mid = 6,
	lift = 34, -- high knee drive
	kStance = 22,
	kSwing = 120, -- heel kicks up behind
	kLoad = 18,
	lean = 36, -- strong forward lean
	bob = -0.24, -- feet barely touching: a small hover bounce each step
	sway = 0.1,
	hipYaw = 5,
	hipRoll = 3,
	torsoLean = 6,
	torsoYaw = 10, -- shoulders counter-rotate against the hips
	shoulderRoll = 4,
	chestPop = 1.5,
	armMid = -18,
	armSwing = 80, -- big pumping arm drive
	armOut = 10,
	elbowMid = 90,
	headPitch = 30,
	headLook = 0,
})
-- Start the cycle a quarter stride in so the arms are mid-swing when it blends in from the
-- BlitzSet rock-back pose (first frame == last frame, so the loop stays seamless).
do
	local frames: { Frame } = {}
	local n = #blitzGait - 1
	for i = 0, n do
		frames[i + 1] =
			{ T = blitzGait[i + 1].T, Pose = blitzGait[((i + n // 4) % n) + 1].Pose, Ease = LIN }
	end
	DEFS.BlitzRun = { Length = 0.34, Looped = true, Frames = frames }
end
-- Primal Bark clips
-- Primal Bark: LEAN (hunched, wide) is the loaded pose. Lean -> Shout -> Shout -> Final all pass through it.
do
	local LEAN = S({
		pF = 0.12,
		py = -0.6,
		hip = { 0, 0, 0 },
		R = { 0.78, 0, 15 },
		L = { -0.78, 0, 15 },
		T = { 20, 0, 0 },
		H = { 22, 0, 0 },
		RA = { -28, 0, 32 },
		RAL = { 20, 0, 0 },
		LA = { -28, 0, -32 },
		LAL = { 20, 0, 0 },
	})
	DEFS.BarkLean = {
		Length = 0.3,
		Frames = {
			F(0, S()),
			F(
				0.09,
				S({ -- step the feet wide, arms sweep down and back
					pF = 0.02,
					py = -0.36,
					hip = { 0, 4, 0 },
					R = { 0.7, 0, 12 },
					L = { -0.7, 0, 12 },
					T = { 6, 4, 0 },
					H = { 10, -8, 0 },
					RA = { -5, 0, 24 },
					RAL = { 40, 0, 0 },
					LA = { -5, 0, -24 },
					LAL = { 40, 0, 0 },
				})
			),
			F(
				0.22,
				S({ -- sink past the loaded pose
					pF = 0.14,
					py = -0.67,
					hip = { 0, 0, 0 },
					R = { 0.8, 0, 16 },
					L = { -0.8, 0, 16 },
					T = { 24, 0, 0 },
					H = { 25, 0, 0 },
					RA = { -32, 0, 34 },
					RAL = { 22, 0, 0 },
					LA = { -32, 0, -34 },
					LAL = { 22, 0, 0 },
				})
			),
			F(0.3, LEAN),
		},
	}
	local ROAR = S({
		pF = 0,
		py = -0.1,
		hip = { -6, 0, 0 },
		R = { 0.5, 0, 12 },
		L = { -0.5, 0, 12 },
		T = { -24, 0, 0 },
		H = { -34, 0, 0 },
		RA = { 38, 0, 52 },
		RAL = { 10, 0, 0 },
		LA = { 38, 0, -52 },
		LAL = { 10, 0, 0 },
	})
	DEFS.BarkShout = {
		Length = 0.42,
		Frames = {
			F(0, LEAN),
			F(
				0.05,
				S({ -- gulp: hunch a touch deeper
					pF = 0.16,
					py = -0.74,
					hip = { 4, 0, 0 },
					R = { 0.8, 0, 16 },
					L = { -0.8, 0, 16 },
					T = { 28, 0, 0 },
					H = { 26, 0, 0 },
					RA = { -42, 0, 36 },
					RAL = { 26, 0, 0 },
					LA = { -42, 0, -36 },
					LAL = { 26, 0, 0 },
				})
			),
			F(0.12, ROAR, "Impact"),
			F(
				0.17,
				S({ -- the roar shakes the chest
					pF = 0,
					py = -0.15,
					hip = { -5, 0, 0 },
					R = { 0.5, 0, 12 },
					L = { -0.5, 0, 12 },
					T = { -19, 0, 0 },
					H = { -29, 0, 0 },
					RA = { 34, 0, 55 },
					RAL = { 12, 0, 0 },
					LA = { 34, 0, -55 },
					LAL = { 12, 0, 0 },
				})
			),
			F(0.22, ROAR),
			F(
				0.31,
				S({
					pF = 0.08,
					py = -0.4,
					hip = { 0, 0, 0 },
					R = { 0.7, 0, 14 },
					L = { -0.7, 0, 14 },
					T = { 8, 0, 0 },
					H = { 8, 0, 0 },
					RA = { 0, 0, 38 },
					RAL = { 20, 0, 0 },
					LA = { 0, 0, -38 },
					LAL = { 20, 0, 0 },
				})
			),
			F(0.42, LEAN),
		},
	}
	DEFS.BarkFinal = {
		Length = 0.75,
		Frames = {
			F(0, LEAN),
			F(
				0.1,
				S({ -- hunch hard
					pF = 0.2,
					py = -0.95,
					hip = { 8, 0, 0 },
					R = { 0.9, 0, 18 },
					L = { -0.9, 0, 18 },
					T = { 38, 0, 0 },
					H = { 32, 0, 0 },
					RA = { -45, 0, 42 },
					RAL = { 30, 0, 0 },
					LA = { -45, 0, -42 },
					LAL = { 30, 0, 0 },
				})
			),
			F(
				0.2,
				S({ -- erupt: arch back, rise onto the toes
					pF = -0.15,
					py = 0.08,
					hip = { -10, 0, 0 },
					R = { 0.4, 0.05, 12, 25 },
					L = { -0.4, 0.05, 12, 25 },
					T = { -40, 0, 0 },
					H = { -40, 0, 0 },
					RA = { 65, 0, 58 },
					RAL = { 10, 0, 0 },
					LA = { 65, 0, -58 },
					LAL = { 10, 0, 0 },
				}),
				"Impact"
			),
			F(
				0.28,
				S({
					pF = -0.18,
					py = 0.13,
					hip = { -12, 0, 0 },
					R = { 0.4, 0.06, 12, 28 },
					L = { -0.4, 0.06, 12, 28 },
					T = { -46, 0, 0 },
					H = { -46, 0, 0 },
					RA = { 74, 0, 62 },
					RAL = { 8, 0, 0 },
					LA = { 74, 0, -62 },
					LAL = { 8, 0, 0 },
				})
			),
			F(
				0.42,
				S({
					pF = -0.1,
					py = 0,
					hip = { -8, 0, 0 },
					R = { 0.4, 0.04, 12, 22 },
					L = { -0.4, 0.04, 12, 22 },
					T = { -32, 0, 0 },
					H = { -32, 0, 0 },
					RA = { 60, 0, 52 },
					RAL = { 10, 0, 0 },
					LA = { 60, 0, -52 },
					LAL = { 10, 0, 0 },
				})
			),
			F(
				0.56,
				S({
					pF = 0,
					py = -0.14,
					hip = { -3, 6, 0 },
					R = { 0.55, 0, 9 },
					L = { -0.5, 0, 9 },
					T = { -12, 8, 0 },
					H = { -8, -10, 0 },
					RA = { 40, 0, 28 },
					RAL = { 60, 0, 0 },
					LA = { 44, 0, 8 },
					LAL = { 70, 0, 0 },
				})
			),
			F(0.75, S()),
		},
	}
end

DEFS.Block = { -- guard: tense hold with a slow breathing sway so it never looks frozen
	Length = 0.8,
	Looped = true,
	Priority = Enum.AnimationPriority.Action,
	Frames = (function(): { Frame }
		local frames: { Frame } = {}
		for i = 0, 4 do
			local ph = i / 4
			local b = math.sin(ph * math.pi * 2)
			frames[#frames + 1] = {
				T = 0.8 * ph,
				Ease = LIN,
				Pose = S({
					py = -0.5 - 0.03 * (1 - math.cos(ph * math.pi * 4)) * 0.5,
					pF = 0.05,
					hip = { 0, 6, 0.8 * b },
					R = { 0.55, 0, 10 },
					L = { -0.45, 0, 10 },
					T = { -10 - 1.2 * b, 6, 0.8 * b },
					H = { 10 + 1 * b, -12, 0 },
					RA = { 60 + 2 * b, 0, -18 },
					RAL = { 115 - 3 * b, 0, 0 },
					LA = { 60 - 2 * b, 0, 18 },
					LAL = { 115 + 3 * b, 0, 0 },
				}),
			}
		end
		return frames
	end)(),
}

-- Dashes: hop with the legs stretched, land absorbing the impact
DEFS.DashF = {
	Length = 0.35,
	Frames = {
		F(0, S()),
		F(
			0.06,
			S({ -- push off: lean in, legs stretched fore and aft
				pF = 0.35,
				py = 0.0,
				hip = { -30, 0, 0 },
				R = { 1.5, 0.45, 6 },
				L = { -1.4, 0.55, 6 },
				T = { -10, 0, 0 },
				H = { 25, -12, 0 },
				RA = { -60, 0, 10 },
				RAL = { 30, 0, 0 },
				LA = { -60, 0, -10 },
				LAL = { 30, 0, 0 },
			})
		),
		F(
			0.22,
			S({
				pF = 0.35,
				py = 0.0,
				hip = { -28, 0, 0 },
				R = { 1.6, 0.35, 6 },
				L = { -1.3, 0.5, 6 },
				T = { -10, 0, 0 },
				H = { 25, -12, 0 },
				RA = { -60, 0, 10 },
				RAL = { 30, 0, 0 },
				LA = { -60, 0, -10 },
				LAL = { 30, 0, 0 },
			})
		),
		F(
			0.29,
			S({ py = -0.5, pF = 0.3, hip = { -12, 6, 0 }, R = { 1.0, 0, 8 }, L = { -0.5, 0, 8 } })
		),
		F(0.35, S()),
	},
}
DEFS.DashB = {
	Length = 0.35,
	Frames = {
		F(0, S()),
		F(
			0.06,
			S({ -- hop backwards, lean away, legs reaching back
				pF = -0.35,
				py = 0.0,
				hip = { 24, 0, 0 },
				R = { 0.0, 0.5, 6 },
				L = { -1.5, 0.45, 6 },
				T = { 8, 0, 0 },
				H = { -12, -12, 0 },
				RA = { 40, 0, 25 },
				RAL = { 90, 0, 0 },
				LA = { 40, 0, -25 },
				LAL = { 90, 0, 0 },
			})
		),
		F(
			0.22,
			S({
				pF = -0.35,
				py = 0.0,
				hip = { 22, 0, 0 },
				R = { 0.1, 0.4, 6 },
				L = { -1.6, 0.35, 6 },
				T = { 8, 0, 0 },
				H = { -12, -12, 0 },
				RA = { 40, 0, 25 },
				RAL = { 90, 0, 0 },
				LA = { 40, 0, -25 },
				LAL = { 90, 0, 0 },
			})
		),
		F(
			0.29,
			S({ py = -0.5, pF = -0.15, hip = { 10, 6, 0 }, R = { 0.4, 0, 8 }, L = { -1.1, 0, 8 } })
		),
		F(0.35, S()),
	},
}
DEFS.DashL = {
	Length = 0.35,
	Frames = {
		F(0, S()),
		F(
			0.06,
			S({ -- sidestep left: lead leg out, trail leg crossing, body leaning into it
				px = -0.35,
				py = -0.05,
				hip = { 0, 0, 22 },
				R = { 0.2, 0.4, -10 },
				L = { 0.1, 0.25, 26 },
				T = { -6, 0, -8 },
				H = { 4, -12, 0 },
				RA = { 20, 0, 40 },
				RAL = { 40, 0, 0 },
				LA = { 20, 0, -30 },
				LAL = { 40, 0, 0 },
			})
		),
		F(
			0.22,
			S({
				px = -0.35,
				py = -0.05,
				hip = { 0, 0, 20 },
				R = { 0.2, 0.3, -8 },
				L = { 0.1, 0.2, 24 },
				T = { -6, 0, -8 },
				H = { 4, -12, 0 },
				RA = { 20, 0, 40 },
				RAL = { 40, 0, 0 },
				LA = { 20, 0, -30 },
				LAL = { 40, 0, 0 },
			})
		),
		F(0.29, S({ py = -0.45, hip = { 0, 8, 6 } })),
		F(0.35, S()),
	},
}
DEFS.DashR = {
	Length = 0.35,
	Frames = {
		F(0, S()),
		F(
			0.06,
			S({
				px = 0.35,
				py = -0.05,
				hip = { 0, 0, -22 },
				R = { 0.2, 0.25, 26 },
				L = { 0.1, 0.4, -10 },
				T = { -6, 0, 8 },
				H = { 4, -12, 0 },
				RA = { 20, 0, 30 },
				RAL = { 40, 0, 0 },
				LA = { 20, 0, -40 },
				LAL = { 40, 0, 0 },
			})
		),
		F(
			0.22,
			S({
				px = 0.35,
				py = -0.05,
				hip = { 0, 0, -20 },
				R = { 0.2, 0.2, 24 },
				L = { 0.1, 0.3, -8 },
				T = { -6, 0, 8 },
				H = { 4, -12, 0 },
				RA = { 20, 0, 30 },
				RAL = { 40, 0, 0 },
				LA = { 20, 0, -40 },
				LAL = { 40, 0, 0 },
			})
		),
		F(0.29, S({ py = -0.45, hip = { 0, 8, -6 } })),
		F(0.35, S()),
	},
}

-- Reactions: knock-back lean with a stumbling step
DEFS.Flinch = {
	Length = 0.4,
	Frames = {
		F(0, S()),
		F(
			0.06,
			S({ -- struck: torso whips back, front foot slides back
				pF = -0.35,
				py = -0.35,
				hip = { 10, 0, 0 },
				R = { 0.1, 0.1, 8 },
				L = { -0.95, 0.08, 8 },
				T = { 22, 4, 0 },
				H = { 20, -6, 0 },
				RA = { 25, 0, 40 },
				RAL = { 60, 0, 0 },
				LA = { 25, 0, -40 },
				LAL = { 60, 0, 0 },
			})
		),
		F(
			0.17,
			S({
				pF = -0.25,
				py = -0.32,
				hip = { 8, 0, 0 },
				R = { 0.15, 0.06, 8 },
				L = { -0.9, 0.05, 8 },
				T = { 16, 4, 0 },
				H = { 14, -8, 0 },
				RA = { 30, 0, 32 },
				RAL = { 70, 0, 0 },
				LA = { 30, 0, -32 },
				LAL = { 70, 0, 0 },
			})
		),
		F(0.4, S()),
	},
}
DEFS.Stagger = { -- guard break / heavy reaction
	Length = 1.2,
	Frames = {
		F(0, S()),
		F(
			0.1,
			S({ -- violent recoil, knees buckle
				pF = -0.5,
				py = -0.55,
				hip = { 14, 0, 6 },
				R = { 0.0, 0.12, 8 },
				L = { -1.1, 0.1, 8 },
				T = { 30, 0, 12 },
				H = { 25, 0, 0 },
				RA = { 60, 0, 50 },
				RAL = { 40, 0, 0 },
				LA = { 60, 0, -50 },
				LAL = { 40, 0, 0 },
			})
		),
		F(
			0.35,
			S({ -- stumbling step back
				pF = -0.7,
				py = -0.5,
				hip = { 10, 0, -5 },
				R = { -0.7, 0.2, 9 },
				L = { -1.2, 0, 9 },
				T = { 22, 0, -10 },
				H = { 20, 0, 0 },
				RA = { 50, 0, 48 },
				RAL = { 40, 0, 0 },
				LA = { 50, 0, -48 },
				LAL = { 40, 0, 0 },
			})
		),
		F(
			0.7,
			S({ -- hunched, catching balance
				pF = -0.1,
				py = -0.6,
				hip = { -8, 0, 0 },
				R = { 0.5, 0, 10 },
				L = { -0.6, 0, 10 },
				T = { -18, 0, 0 },
				H = { 12, 0, 0 },
				RA = { 30, 0, 24 },
				RAL = { 60, 0, 0 },
				LA = { 30, 0, -24 },
				LAL = { 60, 0, 0 },
			})
		),
		F(1.0, S({ py = -0.35, T = { -10, 8, 0 } })),
		F(1.2, S()),
	},
}

-- SprintPose: kept as an alias so older callers still resolve; Run is the real sprint now.
DEFS.SprintPose = DEFS.Run

-- [[CLIPS:LOCOMOTION_AND_COMBAT_POLISH]]
-- THE FINAL GOAL: drop the ball (wind-up), then a full bicycle kick (leap, body horizontal, kick snaps, land).
-- THE FINAL GOAL (Blue Lock style volley): the ball rolls in while he coils (Drop, 0.56 s): weight onto the left
-- leg, torso wound back, right leg cocked back and up, arms spread wide (left forward, right flung back), eyes on
-- the ball. Kick (0.95 s) starts on exactly that loaded pose: the leg whips through to the "Impact" marker at
-- 0.09 s, hangs high and extended with a slight tremble until ~0.5 s, then lowers slowly into FightStance.
do
	local LOADED = S({
		pF = 0.2,
		py = -0.38,
		hip = { 10, -34, 0 },
		L = { 0.9, 0, 8 },
		Rr = { -45, -112, 8, 28 },
		T = { 14, -22, 0 },
		H = { -22, 38, 0 },
		RA = { -55, 0, 62 },
		RAL = { 25, 0, 0 },
		LA = { 75, 0, -58 },
		LAL = { 20, 0, 0 },
	})
	DEFS.FinalGoalDrop = {
		Length = 0.56,
		Frames = {
			F(0, S()),
			F(
				0.14,
				S({ -- small anticipation crouch, arms start to open
					pF = 0.15,
					py = -0.5,
					hip = { 2, 6, 0 },
					R = { 0.5, 0, 10 },
					L = { -0.4, 0, 10 },
					T = { 4, 8, 0 },
					H = { -8, -10, 0 },
					RA = { 40, 0, 35 },
					RAL = { 60, 0, 0 },
					LA = { 40, 0, -35 },
					LAL = { 60, 0, 0 },
				})
			),
			F(
				0.32,
				S({ -- weight onto the left leg, torso winds back, right leg leaves the ground
					pF = 0.2,
					py = -0.4,
					hip = { 6, -18, 0 },
					L = { 0.9, 0, 8 },
					Rr = { -12, -70, 8, 18 },
					T = { 9, -12, 0 },
					H = { -15, 22, 0 },
					RA = { -25, 0, 48 },
					RAL = { 30, 0, 0 },
					LA = { 50, 0, -46 },
					LAL = { 30, 0, 0 },
				})
			),
			F(
				0.5,
				S({ -- nearly loaded: slows into the pose
					pF = 0.2,
					py = -0.38,
					hip = { 9, -31, 0 },
					L = { 0.9, 0, 8 },
					Rr = { -40, -108, 8, 27 },
					T = { 13, -20, 0 },
					H = { -21, 35, 0 },
					RA = { -50, 0, 60 },
					RAL = { 25, 0, 0 },
					LA = { 72, 0, -57 },
					LAL = { 20, 0, 0 },
				})
			),
			F(0.56, LOADED),
		},
	}
	DEFS.FinalGoalKick = {
		Length = 0.95,
		Frames = {
			F(0, LOADED),
			F(
				0.03,
				S({ -- one last tick of coil
					pF = 0.18,
					py = -0.42,
					hip = { 10, -40, 0 },
					L = { 0.9, 0, 8 },
					Rr = { -54, -118, 8, 28 },
					T = { 14, -28, 0 },
					H = { -22, 44, 0 },
					RA = { -60, 0, 64 },
					RAL = { 25, 0, 0 },
					LA = { 78, 0, -60 },
					LAL = { 20, 0, 0 },
				})
			),
			F(
				0.09,
				S({ -- contact: hip drove through, shin snapped straight, torso unwound, arms swapped
					pF = 0.5,
					py = -0.34,
					hip = { 14, 22, 0 },
					L = { 1.0, 0, 8 },
					Rr = { 58, -14, 8, 40 },
					T = { 16, 16, 0 },
					H = { -18, -20, 0 },
					RA = { 72, 0, 55 },
					RAL = { 20, 0, 0 },
					LA = { -55, 0, -62 },
					LAL = { 20, 0, 0 },
				}),
				"Impact"
			),
			F(
				0.2,
				S({ -- hop: the leg keeps rising, body leans back off the planted foot
					pF = 0.6,
					py = 0.1,
					hip = { 20, 26, 0 },
					L = { 0.8, 0.55, 8 },
					Rr = { 100, -6, 8, 35 },
					T = { 20, 18, 0 },
					H = { -12, -24, 0 },
					RA = { 64, 0, 68 },
					RAL = { 25, 0, 0 },
					LA = { -45, 0, -70 },
					LAL = { 25, 0, 0 },
				})
			),
			F(
				0.3,
				S({ -- hang time
					pF = 0.62,
					py = 0.14,
					hip = { 22, 26, 0 },
					L = { 0.8, 0.6, 8 },
					Rr = { 104, -4, 8, 36 },
					T = { 22, 19, 0 },
					H = { -12, -24, 0 },
					RA = { 66, 0, 72 },
					RAL = { 28, 0, 0 },
					LA = { -48, 0, -72 },
					LAL = { 28, 0, 0 },
				})
			),
			F(
				0.4,
				S({
					pF = 0.62,
					py = 0.1,
					hip = { 21, 26, 0 },
					L = { 0.8, 0.55, 8 },
					Rr = { 98, -8, 8, 34 },
					T = { 21, 18, 0 },
					H = { -12, -24, 0 },
					RA = { 62, 0, 68 },
					RAL = { 24, 0, 0 },
					LA = { -44, 0, -68 },
					LAL = { 24, 0, 0 },
				})
			),
			F(
				0.5,
				S({
					pF = 0.62,
					py = 0.12,
					hip = { 22, 26, 0 },
					L = { 0.8, 0.58, 8 },
					Rr = { 101, -5, 8, 35 },
					T = { 22, 19, 0 },
					H = { -12, -24, 0 },
					RA = { 64, 0, 70 },
					RAL = { 26, 0, 0 },
					LA = { -46, 0, -70 },
					LAL = { 26, 0, 0 },
				})
			),
			F(
				0.66,
				S({ -- slow descent: leg lowers, torso recovers, arms come in
					pF = 0.45,
					py = -0.1,
					hip = { 12, 20, 0 },
					L = { 0.8, 0.1, 8 },
					Rr = { 62, -30, 8, 25 },
					T = { 10, 14, 0 },
					H = { -8, -22, 0 },
					RA = { 48, 0, 52 },
					RAL = { 40, 0, 0 },
					LA = { -5, 0, -52 },
					LAL = { 40, 0, 0 },
				})
			),
			F(
				0.82,
				S({ -- foot comes down and absorbs
					pF = 0.3,
					py = -0.4,
					hip = { 3, 14, 0 },
					R = { 1.0, 0.05, 8 },
					L = { 0.2, 0, 8 },
					T = { -2, 12, 0 },
					H = { 2, -22, 0 },
					RA = { 38, 0, 28 },
					RAL = { 85, 0, 0 },
					LA = { 46, 0, -14 },
					LAL = { 95, 0, 0 },
				})
			),
			F(0.95, S()),
		},
	}
end

-- [[CLIPS:FINAL_GOAL]]
-- BACKFLIP BREAKER: coiled counter stance (looped hold), then a full backflip with the legs leading into a kick.
-- BACKFLIP BREAKER: Counter stance (coiled guard) -> Kick (full backflip, leading leg strikes at 0.2 s, tuck,
-- land, rise to FightStance). Fail = whiffed counter, sluggish recovery. The flip's LowerTorso rx runs 0 -> 360
-- continuously; landing frames reuse S() poses with the root pitch set to 360 (identical to 0).
do
	local function flipped(p: { [string]: PoseSpec }): { [string]: PoseSpec }
		local lt = table.clone(p.LowerTorso)
		lt[1] = 360
		local out = table.clone(p)
		out.LowerTorso = lt
		return out
	end
	local COIL = S({
		pF = 0.05,
		py = -0.82,
		hip = { 0, 8, 0 },
		R = { 0.7, 0, 14 },
		L = { -0.7, 0, 14 },
		T = { 14, 6, 0 },
		H = { 8, -12, 0 },
		RA = { 55, 0, 25 },
		RAL = { 95, 0, 0 },
		LA = { 55, 0, -25 },
		LAL = { 95, 0, 0 },
	})
	DEFS.BackflipCounterStance = {
		Length = 0.55,
		Priority = A4,
		Frames = {
			F(0, S()),
			F(
				0.12,
				S({
					pF = 0.03,
					py = -0.86,
					hip = { 0, 8, 0 },
					R = { 0.72, 0, 15 },
					L = { -0.72, 0, 15 },
					T = { 16, 6, 0 },
					H = { 9, -12, 0 },
					RA = { 58, 0, 27 },
					RAL = { 98, 0, 0 },
					LA = { 58, 0, -27 },
					LAL = { 98, 0, 0 },
				})
			),
			F(0.34, COIL),
			F(0.55, COIL),
		},
	}
	DEFS.BackflipFail = {
		Length = 0.8,
		Priority = A4,
		Frames = {
			F(0, COIL),
			F(
				0.14,
				S({ -- caught out: slump forward
					pF = 0.15,
					py = -1.0,
					hip = { 4, 8, 0 },
					R = { 0.8, 0, 14 },
					L = { -0.6, 0, 14 },
					T = { 24, 6, 0 },
					H = { 26, -6, 0 },
					RA = { 15, 0, 20 },
					RAL = { 60, 0, 0 },
					LA = { 15, 0, -20 },
					LAL = { 60, 0, 0 },
				})
			),
			F(
				0.42,
				S({
					pF = 0.1,
					py = -0.85,
					hip = { 2, 10, 0 },
					T = { 18, 8, 0 },
					H = { 20, -10, 0 },
					RA = { 20, 0, 18 },
					RAL = { 70, 0, 0 },
					LA = { 25, 0, -14 },
					LAL = { 70, 0, 0 },
				})
			),
			F(0.8, S()),
		},
	}
	-- Trigger -> takeoff 0.15 s (crouch), airborne 0.15-0.79 s (physics jump ~10 studs, ~16 studs back), one full
	-- backflip (LowerTorso rx 0 -> 360), kick "Impact" at 0.26 s (rx ~105: legs lead forward), tuck, open up, land.
	-- Heel drop finisher: tucked front flip into a straight-leg axe kick. `spin` is the pelvis pitch; the legs are given
	-- relative to the body (mk subtracts the pelvis pitch from the thigh, so it is added back here).
	local function drop(
		spin: number,
		thigh: number,
		knee: number,
		arms: number
	): { [string]: PoseSpec }
		return S({
			py = 0,
			hip = { spin, 0, 0 },
			Rr = { thigh + spin, knee, 4 },
			Lr = { 40 + spin, -95, 4 },
			T = { -12, 0, 0 },
			H = { 10, 0, 0 },
			RA = { arms, 0, 45 },
			RAL = { 30, 0, 0 },
			LA = { arms, 0, -45 },
			LAL = { 30, 0, 0 },
		})
	end
	DEFS.BreakerDrop = {
		Length = 0.6,
		Priority = Enum.AnimationPriority.Action4,
		Frames = {
			F(0, drop(0, 50, -90, 40)),
			F(0.06, drop(-115, 90, -100, 20)),
			F(0.12, drop(-235, 150, -10, 90)), -- leg cocked high
			F(0.18, drop(-350, 55, 0, 20), "Impact"), -- heel chops down
			F(0.36, drop(-362, 40, -5, 10)),
			F(0.6, S({ py = -0.7, hip = { -360, 0, 0 }, T = { -18, 0, 0 } })),
		},
	}

	DEFS.BackflipKick = {
		Length = 1.25,
		Priority = A4,
		Frames = {
			F(0, COIL),
			F(
				0.08,
				S({ -- anticipation: sink fast, arms sweep back
					pF = 0.0,
					py = -1.08,
					hip = { 0, 4, 0 },
					R = { 0.7, 0, 14 },
					L = { -0.7, 0, 14 },
					T = { 20, 0, 0 },
					H = { 10, 0, 0 },
					RA = { -45, 0, 25 },
					RAL = { 30, 0, 0 },
					LA = { -45, 0, -25 },
					LAL = { 30, 0, 0 },
				})
			),
			F(0.15, {
				LowerTorso = { 8, 0, 0, 0, 0.3, 0 },
				UpperTorso = { -8, 0, 0 },
				Head = { -8, 0, 0 },
				RightUpperArm = { 165, 0, 20 },
				RightLowerArm = { 5, 0, 0 },
				LeftUpperArm = { 165, 0, -20 },
				LeftLowerArm = { 5, 0, 0 },
				RightUpperLeg = { -4, 0, 0 },
				RightLowerLeg = { -4, 0, 0 },
				RightFoot = { 35, 0, 0 },
				LeftUpperLeg = { -4, 0, 0 },
				LeftLowerLeg = { -4, 0, 0 },
				LeftFoot = { 35, 0, 0 },
			}),
			F(0.2, {
				LowerTorso = { 50, 0, 0, 0, 0.35, 0 },
				UpperTorso = { -6, 0, 0 },
				Head = { -10, 0, 0 },
				RightUpperArm = { 160, 0, 25 },
				RightLowerArm = { 10, 0, 0 },
				LeftUpperArm = { 160, 0, -25 },
				LeftLowerArm = { 10, 0, 0 },
				RightUpperLeg = { 15, 0, 0 },
				RightLowerLeg = { -30, 0, 0 },
				LeftUpperLeg = { 10, 0, 0 },
				LeftLowerLeg = { -50, 0, 0 },
			}),
			F(0.26, {
				LowerTorso = { 105, 0, 0, 0, 0.4, 0 },
				UpperTorso = { -6, 0, 0 },
				Head = { -12, 0, 0 },
				RightUpperArm = { 150, 0, 35 },
				RightLowerArm = { 15, 0, 0 },
				LeftUpperArm = { 150, 0, -35 },
				LeftLowerArm = { 15, 0, 0 },
				RightUpperLeg = { 25, 0, 0 },
				RightLowerLeg = { 0, 0, 0 },
				RightFoot = { 40, 0, 0 },
				LeftUpperLeg = { 5, 0, 0 },
				LeftLowerLeg = { -45, 0, 0 },
				LeftFoot = { 20, 0, 0 },
			}, "Impact"),
			F(0.34, {
				LowerTorso = { 165, 0, 0, 0, 0.45, 0 },
				UpperTorso = { 4, 0, 0 },
				Head = { 0, 0, 0 },
				RightUpperArm = { 120, 0, 40 },
				RightLowerArm = { 40, 0, 0 },
				LeftUpperArm = { 120, 0, -40 },
				LeftLowerArm = { 40, 0, 0 },
				RightUpperLeg = { 45, 0, 0 },
				RightLowerLeg = { -60, 0, 0 },
				LeftUpperLeg = { 45, 0, 0 },
				LeftLowerLeg = { -70, 0, 0 },
			}),
			F(0.44, {
				LowerTorso = { 225, 0, 0, 0, 0.5, 0 },
				UpperTorso = { 10, 0, 0 },
				Head = { 8, 0, 0 },
				RightUpperArm = { 85, 0, 25 },
				RightLowerArm = { 90, 0, 0 },
				LeftUpperArm = { 85, 0, -25 },
				LeftLowerArm = { 90, 0, 0 },
				RightUpperLeg = { 82, 0, 0 },
				RightLowerLeg = { -120, 0, 0 },
				LeftUpperLeg = { 82, 0, 0 },
				LeftLowerLeg = { -120, 0, 0 },
			}),
			F(0.54, {
				LowerTorso = { 280, 0, 0, 0, 0.5, 0 },
				UpperTorso = { 12, 0, 0 },
				Head = { 10, 0, 0 },
				RightUpperArm = { 75, 0, 18 },
				RightLowerArm = { 105, 0, 0 },
				LeftUpperArm = { 75, 0, -18 },
				LeftLowerArm = { 105, 0, 0 },
				RightUpperLeg = { 90, 0, 0 },
				RightLowerLeg = { -130, 0, 0 },
				LeftUpperLeg = { 90, 0, 0 },
				LeftLowerLeg = { -130, 0, 0 },
			}),
			F(0.64, {
				LowerTorso = { 325, 0, 0, 0, 0.4, 0 },
				UpperTorso = { 4, 0, 0 },
				Head = { 0, 0, 0 },
				RightUpperArm = { 50, 0, 50 },
				RightLowerArm = { 40, 0, 0 },
				LeftUpperArm = { 50, 0, -50 },
				LeftLowerArm = { 40, 0, 0 },
				RightUpperLeg = { 55, 0, 0 },
				RightLowerLeg = { -80, 0, 0 },
				LeftUpperLeg = { 45, 0, 0 },
				LeftLowerLeg = { -65, 0, 0 },
			}),
			F(0.72, {
				LowerTorso = { 350, 0, 0, 0, 0.3, 0 },
				UpperTorso = { 0, 0, 0 },
				Head = { 0, 0, 0 },
				RightUpperArm = { 35, 0, 60 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { 35, 0, -60 },
				LeftLowerArm = { 20, 0, 0 },
				RightUpperLeg = { 28, 0, 0 },
				RightLowerLeg = { -40, 0, 0 },
				LeftUpperLeg = { 22, 0, 0 },
				LeftLowerLeg = { -32, 0, 0 },
			}),
			F(
				0.82,
				flipped(S({ -- touchdown: deep absorbing crouch, arms out for balance
					pF = 0.1,
					py = -0.95,
					hip = { 0, 8, 0 },
					R = { 0.7, 0, 14 },
					L = { -0.7, 0, 14 },
					T = { 16, 0, 0 },
					H = { 8, -8, 0 },
					RA = { 30, 0, 52 },
					RAL = { 40, 0, 0 },
					LA = { 30, 0, -52 },
					LAL = { 40, 0, 0 },
				}))
			),
			F(
				0.98,
				flipped(S({
					pF = 0.05,
					py = -0.7,
					hip = { 0, 10, 0 },
					T = { 8, 8, 0 },
					H = { 4, -16, 0 },
					RA = { 40, 0, 24 },
					RAL = { 80, 0, 0 },
					LA = { 46, 0, -12 },
					LAL = { 90, 0, 0 },
				}))
			),
			F(1.25, flipped(S())),
		},
	}
end

-- Full 360 backflip; marker "Impact" when the leading leg snaps through the attacker.

-- [[CLIPS:BACKFLIP_BREAKER]]
-- Awakening ("Limitless Freedom") cinematic clips. All are sampled at 30-60 fps from smooth keyed curves
-- (Hermite through the keys, Linear easing between the dense frames) so there are no stop-and-go pops.
-- Timeline (design seconds of the 18 s cinematic): Apple 0-1.6, Eat 1.6-5.0, Laugh 5-8, Charge 8-12.5,
-- Bounce 12.5-16, Reveal 16-16.9, Pose 16.9-18.
do
	local AW_LIN = Enum.PoseEasingStyle.Linear
	local JOINTS = {
		"LowerTorso",
		"UpperTorso",
		"Head",
		"RightUpperArm",
		"RightLowerArm",
		"RightHand",
		"LeftUpperArm",
		"LeftLowerArm",
		"LeftHand",
		"RightUpperLeg",
		"RightLowerLeg",
		"RightFoot",
		"LeftUpperLeg",
		"LeftLowerLeg",
		"LeftFoot",
	}
	type Key = { T: number, Pose: { [string]: PoseSpec } }

	local function full(over: { [string]: PoseSpec }): { [string]: PoseSpec }
		local out: { [string]: PoseSpec } = {}
		for _, j in JOINTS do
			local s = over[j]
			out[j] = {
				s and s[1] or 0,
				s and s[2] or 0,
				s and s[3] or 0,
				s and s[4] or 0,
				s and s[5] or 0,
				s and s[6] or 0,
			}
		end
		return out
	end

	-- crouch depth k (1 = deep wide crouch, 0 = standing); also drops the pelvis so the feet stay planted
	local function legs(k: number, splay: number?): { [string]: PoseSpec }
		local sp = (splay or 12) * math.min(k, 1)
		return {
			LowerTorso = { 0, 0, 0, 0, -0.85 * k, 0 },
			RightUpperLeg = { 58 * k, 0, sp },
			RightLowerLeg = { -112 * k, 0, 0 },
			RightFoot = { 54 * k, 0, 0 },
			LeftUpperLeg = { 58 * k, 0, -sp },
			LeftLowerLeg = { -112 * k, 0, 0 },
			LeftFoot = { 54 * k, 0, 0 },
		}
	end
	local function pose(...: { [string]: PoseSpec }): { [string]: PoseSpec }
		local out: { [string]: PoseSpec } = {}
		for _, part in { ... } do
			for k, v in part do
				out[k] = v
			end
		end
		return out
	end

	local function hermite(
		p0: number,
		p1: number,
		m0: number,
		m1: number,
		u: number,
		dt: number
	): number
		local u2 = u * u
		local u3 = u2 * u
		return (2 * u3 - 3 * u2 + 1) * p0
			+ (u3 - 2 * u2 + u) * dt * m0
			+ (-2 * u3 + 3 * u2) * p1
			+ (u3 - u2) * dt * m1
	end

	-- Hermite spline through the keys (cardinal tangents). Looped clips wrap so the seam is C1-smooth.
	local function spline(
		len: number,
		looped: boolean,
		keys: { Key }
	): (number) -> { [string]: PoseSpec }
		local ext: { Key } = {}
		local n = #keys
		if looped then
			-- keys[1] and keys[n] are the same pose (T=0 and T=len); wrap through the neighbours
			local prev = keys[n - 1]
			local nxt = keys[2]
			table.insert(ext, { T = prev.T - len, Pose = full(prev.Pose) })
			for _, k in keys do
				table.insert(ext, { T = k.T, Pose = full(k.Pose) })
			end
			table.insert(ext, { T = nxt.T + len, Pose = full(nxt.Pose) })
		else
			for _, k in keys do
				table.insert(ext, { T = k.T, Pose = full(k.Pose) })
			end
		end
		local m = #ext
		local function tangent(i: number, joint: string, c: number): number
			if (i == 1 or i == m) and not looped then
				return 0
			end
			local a = ext[math.max(i - 1, 1)]
			local b = ext[math.min(i + 1, m)]
			return (b.Pose[joint][c] - a.Pose[joint][c]) / math.max(b.T - a.T, 1e-4)
		end
		return function(t: number)
			local i = 1
			for j = 1, m - 1 do
				if t >= ext[j].T then
					i = j
				end
			end
			local a, b = ext[i], ext[math.min(i + 1, m)]
			local dt = math.max(b.T - a.T, 1e-4)
			local u = math.clamp((t - a.T) / dt, 0, 1)
			local out: { [string]: PoseSpec } = {}
			for _, joint in JOINTS do
				local v: { number } = {}
				for c = 1, 6 do
					v[c] = hermite(
						a.Pose[joint][c],
						b.Pose[joint][c],
						tangent(i, joint, c),
						tangent(math.min(i + 1, m), joint, c),
						u,
						dt
					)
				end
				out[joint] = v
			end
			return out
		end
	end

	-- Samples fn(t) at fps (plus extra frames at the marker times) into linear-eased frames.
	local function bake(
		len: number,
		fps: number,
		fn: (number) -> { [string]: PoseSpec },
		markers: { [number]: string }?
	): { Frame }
		local times: { number } = {}
		local n = math.floor(len * fps + 0.5)
		for i = 0, n do
			table.insert(times, len * i / n)
		end
		local markAt: { [number]: string } = {}
		if markers then
			for mt, name in markers do
				table.insert(times, mt)
				markAt[mt] = name
			end
		end
		table.sort(times)
		local frames: { Frame } = {}
		local last = -1
		for _, t in times do
			if t - last > 1e-4 then
				local fr: Frame = { T = t, Pose = fn(t), Ease = AW_LIN }
				fr.Marker = markAt[t]
				table.insert(frames, fr)
				last = t
			elseif markAt[t] and #frames > 0 then
				frames[#frames].Marker = markAt[t]
			end
		end
		return frames
	end

	local TAU2 = math.pi * 2
	local function add(p: { [string]: PoseSpec }, joint: string, c: number, v: number)
		p[joint][c] += v
	end
	local function smooth01(x: number): number
		x = math.clamp(x, 0, 1)
		return x * x * (3 - 2 * x)
	end

	-- Follow-through / overlapping action: head, forearms and hands trail the torso and upper arms by a few
	-- frames, hands flop with the forearm's lag. `len`/`looped` decide how t - lag wraps.
	local function lagged(
		len: number,
		looped: boolean,
		fn: (number) -> { [string]: PoseSpec }
	): (number) -> { [string]: PoseSpec }
		local function at(t: number): { [string]: PoseSpec }
			if looped then
				t = t % len
			else
				t = math.clamp(t, 0, len)
			end
			return fn(t)
		end
		return function(t: number): { [string]: PoseSpec }
			local p = fn(t)
			local h = at(t - 0.075)
			local f = at(t - 0.05)
			for c = 1, 3 do
				p.Head[c] = p.Head[c] * 0.3 + h.Head[c] * 0.7
				for _, side in { "Right", "Left" } do
					local lo = side .. "LowerArm"
					p[lo][c] = p[lo][c] * 0.45 + f[lo][c] * 0.55
				end
			end
			for _, side in { "Right", "Left" } do
				local lo = side .. "LowerArm"
				local drag = f[lo][1] - p[lo][1]
				p[side .. "Hand"][1] += math.clamp(drag * 0.9, -30, 30)
			end
			return p
		end
	end

	local HAND_ON_HIP = { LeftUpperArm = { -8, 0, -32 }, LeftLowerArm = { 85, 0, 0 } }

	-- ───────── v4: ONE continuous chain. Every clip is a "raw" pose function; raw_n(t) joins its own motion to
	-- raw_{n+1}(t - len) with a smoothstep window, so the tail of each clip (0.6 s past its length) IS the start of the
	-- next clip. The client starts the next clip at the boundary with a 0.4-0.5 s crossfade while the old one keeps
	-- playing its tail: both tracks output the same pose, so there is no pop at any boundary. ─────────
	type PoseFn = (number) -> { [string]: PoseSpec }
	local TAIL = 0.6

	local function mixPose(
		a: { [string]: PoseSpec },
		b: { [string]: PoseSpec },
		w: number
	): { [string]: PoseSpec }
		local out: { [string]: PoseSpec } = {}
		for _, j in JOINTS do
			local va, vb = a[j], b[j]
			local v: { number } = {}
			for c = 1, 6 do
				v[c] = va[c] + (vb[c] - va[c]) * w
			end
			out[j] = v
		end
		return out
	end

	local function join(own: PoseFn, nxt: PoseFn, len: number, j: number): PoseFn
		return function(t: number): { [string]: PoseSpec }
			local w = smooth01((t - (len - j)) / j) -- window ends exactly at the boundary
			if w <= 0 then
				return own(t)
			elseif w >= 1 then
				return nxt(t - len)
			end
			return mixPose(own(t), nxt(math.max(t - len, 0)), w)
		end
	end

	-- never frozen: slow breathing, hip sway with torso/head counter-rotation (td = design time, so it is continuous)
	local function alive(p: { [string]: PoseSpec }, td: number, amp: number)
		local a = math.sin(td * TAU2 / 3.7)
		local b = math.sin(td * TAU2 / 2.6)
		local c = math.sin(td * TAU2 / 3.1 + 1)
		add(p, "LowerTorso", 2, 2.2 * a * amp)
		add(p, "UpperTorso", 2, -1.6 * a * amp)
		add(p, "Head", 2, -0.8 * a * amp)
		add(p, "LowerTorso", 3, 1.2 * c * amp)
		add(p, "UpperTorso", 3, -0.9 * c * amp)
		add(p, "UpperTorso", 1, 1.3 * b * amp)
		add(p, "Head", 1, -0.9 * b * amp)
		add(p, "RightUpperArm", 1, 0.8 * b * amp)
		add(p, "LeftUpperArm", 1, 0.8 * b * amp)
	end

	local HERO = pose(legs(0.2, 12), {
		UpperTorso = { 16, 0, 0 },
		Head = { 30, 0, 0 },
		RightUpperArm = { 0, 0, 104 },
		RightLowerArm = { 8, 0, 0 },
		LeftUpperArm = { 0, 0, -112 },
		LeftLowerArm = { 8, 0, 0 },
	})

	-- ── bounce (own, len 3.0 = six rubber hops; each hop starts at the deepest crouch; hops get higher) ──
	local BOUNCE_LEN = 3.0
	local BELLY_R = { 10, 50, -30 } -- right hand on the belly, elbow out; the left arm mirrors ry/rz
	local BELLY_L = { 10, -50, 30 }
	local FOREHEAD_L = { 110, -65, 40 } -- LEFT hand flat on the forehead with the head tilted DOWN (forearm flex 70); mirror of the FK-solved right arm
	-- hands locked in place for the whole pre-pop animation: LEFT hand on the head, RIGHT hand on the stomach (FK-solved)
	local function handsOn(p: { [string]: PoseSpec }, w: number)
		local tgt = {
			RightUpperArm = BELLY_R,
			RightLowerArm = { 70, 0, 0 },
			LeftUpperArm = FOREHEAD_L,
			LeftLowerArm = { 70, 0, 0 },
		}
		for j, v in tgt do
			local a = p[j]
			for c = 1, 3 do
				a[c] = a[c] + (v[c] - a[c]) * w
			end
		end
	end
	-- soft rhythmic bounce (3 Hz): knee-bend / hip bob of ~0.4 stud, shoulders rocking, head nodding down
	local function bobOn(p: { [string]: PoseSpec }, t: number, amp: number)
		local s = math.sin(t * TAU2 * 3)
		local d = (1 - s) * 0.5
		p.LowerTorso[5] -= 0.4 * d * amp
		for _, side in { "Right", "Left" } do
			p[side .. "UpperLeg"][1] += 10 * d * amp
			p[side .. "LowerLeg"][1] -= 20 * d * amp
			p[side .. "Foot"][1] += 10 * d * amp
		end
		p.UpperTorso[3] += 3 * math.sin(t * TAU2 * 1.5) * amp
		p.UpperTorso[1] -= 3 * d * amp
		p.Head[1] -= 6 * d * amp
	end
	-- flat on his back (LowerTorso pitched back ~80, root dropped to the floor), shaking with laughter, one hand on his
	-- head, one on his stomach, legs kicking one after the other
	local function onBack(t: number): { [string]: PoseSpec }
		local ph = t * TAU2 * 2.4
		local lf = 0.5 - 0.5 * math.cos(ph * 2)
		local sw = math.sin(ph)
		return full(pose(legs(0), {
			LowerTorso = { 80 + 6 * lf, 0, 7 * math.sin(t * TAU2), 0, -2.2 + 0.25 * lf, 0 },
			UpperTorso = { -8 + 6 * lf + 3 * math.sin(t * TAU2 * 9), 0, 0 },
			Head = {
				-26 + 8 * lf + 4 * math.sin(t * TAU2 * 9 + 1),
				8 * math.sin(t * TAU2 * 1.3),
				0,
			},
			RightUpperArm = BELLY_R,
			RightLowerArm = { 70, 0, 0 },
			LeftUpperArm = BELLY_L,
			LeftLowerArm = { 70, 0, 0 },
			RightUpperLeg = { 58 + 38 * sw, 0, 10 },
			RightLowerLeg = { -70 - 30 * math.max(0, -sw), 0, 0 },
			LeftUpperLeg = { 58 - 38 * sw, 0, -10 },
			LeftLowerLeg = { -70 - 30 * math.max(0, sw), 0, 0 },
			RightFoot = { 20, 0, 0 },
			LeftFoot = { 20, 0, 0 },
		}))
	end
	local function bounceOwn(t: number): { [string]: PoseSpec }
		local D = 0.8
		local H = 1.0 + 0.55 * math.clamp(t / BOUNCE_LEN, 0, 1.2)
		local phi = (t % 0.5) / 0.5
		local lift = (0.5 - 0.5 * math.cos(phi * TAU2)) ^ 0.85
		local py = -D + (H + D) * lift
		local kc = math.clamp(-py / D, 0, 1)
		local air = math.clamp(py / H, 0, 1)
		local pyn = (py + D) / (H + D)
		local p = full(pose(legs(kc * 0.95, 10)))
		p.LowerTorso[5] = py
		p.LowerTorso[3] = 3 * math.sin(phi * TAU2)
		p.LowerTorso[2] = 3 * math.sin(t * TAU2 / 1.0)
		for _, side in { "Right", "Left" } do
			local sg = if side == "Right" then 1 else -1
			p[side .. "UpperLeg"][1] += 34 * air
			p[side .. "LowerLeg"][1] -= 66 * air
			p[side .. "Foot"][1] += 26 * air
			p[side .. "UpperLeg"][3] += sg * 12 * air
		end
		handsOn(p, 1)
		p.UpperTorso = {
			-14 * (1 - pyn) + 12 * pyn,
			-2 * math.sin(t * TAU2 / 1.0),
			0,
			0,
			-0.2 + 0.46 * pyn,
			0,
		}
		p.Head = { -5 + 26 * pyn + 4 * math.sin(phi * TAU2 * 2), 0, 0, 0, 0.12 * pyn, 0 }
		local w = 1 - smooth01((t - 2.2) / 0.8) -- already on his back from the charge; gets up near the end
		if w > 0 then
			p = mixPose(p, onBack(t), w)
		end
		return p
	end

	-- ── hero pose (own, loop 1.2 s) ──
	local function poseOwn(t: number): { [string]: PoseSpec }
		local p = full(HERO)
		local ph = t / 0.6 * TAU2
		local s = math.sin(ph)
		local slow = math.sin(t / 1.2 * TAU2)
		add(p, "UpperTorso", 1, 4 * s)
		add(p, "Head", 1, -3 * s)
		add(p, "RightUpperArm", 3, 4 * s)
		add(p, "LeftUpperArm", 3, -4 * s)
		add(p, "LowerTorso", 5, 0.05 * s)
		add(p, "LowerTorso", 3, 3 * slow)
		add(p, "LowerTorso", 2, 3 * slow)
		add(p, "UpperTorso", 2, -2 * slow)
		add(p, "Head", 2, -1.5 * slow)
		return p
	end

	-- ── reveal (own, len 1.5): deeper coil with a growing tremor, explosive launch at 0.5-0.72, overshoot, settle ──
	local REVEAL_LEN = 1.5
	local revealSpline = spline(REVEAL_LEN, false, {
		{ T = 0, Pose = bounceOwn(0) },
		{
			T = 0.28,
			Pose = pose(legs(1.0, 14), {
				UpperTorso = { -22, 0, 0 },
				Head = { -6, 0, 0 },
				RightUpperArm = { -40, 0, 20 },
				RightLowerArm = { 40, 0, 0 },
				LeftUpperArm = { -40, 0, -20 },
				LeftLowerArm = { 40, 0, 0 },
			}),
		},
		{
			T = 0.5,
			Pose = pose(legs(1.0, 17), {
				UpperTorso = { -27, 0, 0 },
				Head = { -9, 0, 0 },
				RightUpperArm = { -52, 0, 14 },
				RightLowerArm = { 48, 0, 0 },
				LeftUpperArm = { -52, 0, -14 },
				LeftLowerArm = { 48, 0, 0 },
			}),
		},
		{
			T = 0.72,
			Pose = pose(legs(0), {
				LowerTorso = { 0, 0, 0, 0, 0.9, 0 },
				UpperTorso = { 22, 0, 0, 0, 0.4, 0 },
				Head = { 36, 0, 0 },
				RightUpperArm = { 6, 0, 140 },
				RightLowerArm = { 4, 0, 0 },
				LeftUpperArm = { 6, 0, -140 },
				LeftLowerArm = { 4, 0, 0 },
				RightUpperLeg = { -6, 0, 12 },
				LeftUpperLeg = { -6, 0, -12 },
				RightFoot = { 30, 0, 0 },
				LeftFoot = { 30, 0, 0 },
			}),
		},
		{
			T = 1.0,
			Pose = pose(legs(0.3, 12), {
				UpperTorso = { 18, 0, 0, 0, 0.1, 0 },
				Head = { 28, 0, 0 },
				RightUpperArm = { 0, 0, 96 },
				RightLowerArm = { 8, 0, 0 },
				LeftUpperArm = { 0, 0, -102 },
				LeftLowerArm = { 8, 0, 0 },
			}),
		},
		{ T = 1.5, Pose = HERO },
	})
	local function revealOwn(t: number): { [string]: PoseSpec }
		local p = revealSpline(t)
		local tr = math.sin(t * TAU2 * 12) * smooth01(t / 0.45) * (1 - smooth01((t - 0.5) / 0.08))
		add(p, "UpperTorso", 1, 1.8 * tr)
		add(p, "LowerTorso", 3, 1.5 * tr)
		add(p, "RightUpperArm", 3, 2.5 * tr)
		add(p, "LeftUpperArm", 3, -2.5 * tr)
		return p
	end
	local revealRaw = join(revealOwn, poseOwn, REVEAL_LEN, 0.3)
	local bounceRaw = join(bounceOwn, revealRaw, BOUNCE_LEN, 0.25)

	-- ── charge (own, len 4.5): deep crouch, flexed arms; pumping and vibration build in speed and size ──
	local CHARGE_LEN = 7.5 -- long: the bolt hits and his hair turns white while he is still down
	local function chargeOwn(t: number): { [string]: PoseSpec }
		return onBack(t) -- still down, laughing, while the power pours out of him
	end
	local chargeRaw = join(chargeOwn, bounceRaw, CHARGE_LEN, 0.6)

	-- ── laugh (own, len 4.0): A 0-0.6 chewing ends, shoulders start shaking; B 0.6-1.8 "my stomach hurts": folds forward,
	-- hips back, head DOWN, both hands clutching the belly, fast tremor; C 1.8-3.0 still bent over and shaking, the right
	-- hand goes flat onto his eyes/forehead while the left keeps holding the stomach (head stays tilted down); D 3.0-4.0
	-- he bounces backward off the ground in two hops (knees bent, hips drifting back, hands unchanged), landing in the
	-- charge crouch. Hand targets solved with FK on the real R15 joints. ──
	local LAUGH_LEN = 4.0
	local laughKeys: { Key } = {
		{
			T = 0,
			Pose = pose(legs(0.08), HAND_ON_HIP, {
				RightUpperArm = { 38, 0, -14 },
				RightLowerArm = { 66, 0, 0 },
				Head = { 18, 0, 0 },
				UpperTorso = { 2, 0, 0 },
			}),
		},
		{
			T = 0.6,
			Pose = pose(legs(0.15, 10), {
				UpperTorso = { -8, 0, 0 },
				Head = { 14, 0, 0 },
				RightUpperArm = { 22, 30, -18 },
				RightLowerArm = { 80, 0, 0 },
				LeftUpperArm = { 0, -20, 10 },
				LeftLowerArm = { 80, 0, 0 },
			}),
		},
		{
			T = 1.1,
			Pose = pose(legs(0.45, 14), {
				LowerTorso = { 0, 0, 0, 0, -0.38, 0.5 },
				UpperTorso = { -40, 0, 0 },
				Head = { -30, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 70, 0, 0 },
				LeftUpperArm = BELLY_L,
				LeftLowerArm = { 70, 0, 0 },
			}),
		},
		{
			T = 1.75,
			Pose = pose(legs(0.5, 14), {
				LowerTorso = { 0, 0, 0, 0, -0.42, 0.56 },
				UpperTorso = { -44, 0, 0 },
				Head = { -34, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 72, 0, 0 },
				LeftUpperArm = BELLY_L,
				LeftLowerArm = { 72, 0, 0 },
			}),
		},
		{
			T = 2.2,
			Pose = pose(legs(0.5, 14), {
				LowerTorso = { 0, 0, 0, 0, -0.42, 0.56 },
				UpperTorso = { -43, 0, 0 },
				Head = { -32, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 75, 0, 0 },
				LeftUpperArm = { 60, -40, 30 },
				LeftLowerArm = { 75, 0, 0 },
			}),
		},
		{
			T = 2.9,
			Pose = pose(legs(0.5, 14), {
				LowerTorso = { 0, 0, 0, 0, -0.42, 0.6 },
				UpperTorso = { -42, 0, 0 },
				Head = { -30, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 70, 0, 0 },
				LeftUpperArm = FOREHEAD_L,
				LeftLowerArm = { 70, 0, 0 },
			}),
		},
		{
			T = 3.25,
			Pose = pose(legs(0.1, 14), {
				LowerTorso = { 0, 0, 0, 0, 0.2, 0.95 },
				UpperTorso = { -36, 0, 0 },
				Head = { -28, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 70, 0, 0 },
				LeftUpperArm = FOREHEAD_L,
				LeftLowerArm = { 70, 0, 0 },
				RightUpperLeg = { 40, 0, 12 },
				RightLowerLeg = { -70, 0, 0 },
				LeftUpperLeg = { 40, 0, -12 },
				LeftLowerLeg = { -70, 0, 0 },
				RightFoot = { 25, 0, 0 },
				LeftFoot = { 25, 0, 0 },
			}),
		},
		{
			T = 3.5,
			Pose = pose(legs(0.6, 14), {
				LowerTorso = { 0, 0, 0, 0, -0.51, 1.0 },
				UpperTorso = { -40, 0, 0 },
				Head = { -30, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 70, 0, 0 },
				LeftUpperArm = FOREHEAD_L,
				LeftLowerArm = { 70, 0, 0 },
			}),
		},
		{
			T = 3.75,
			Pose = pose(legs(0.1, 14), {
				LowerTorso = { 0, 0, 0, 0, 0.2, 1.3 },
				UpperTorso = { -34, 0, 0 },
				Head = { -26, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 70, 0, 0 },
				LeftUpperArm = FOREHEAD_L,
				LeftLowerArm = { 70, 0, 0 },
				RightUpperLeg = { 40, 0, 12 },
				RightLowerLeg = { -70, 0, 0 },
				LeftUpperLeg = { 40, 0, -12 },
				LeftLowerLeg = { -70, 0, 0 },
				RightFoot = { 25, 0, 0 },
				LeftFoot = { 25, 0, 0 },
			}),
		},
		{
			T = 4.0,
			Pose = pose(legs(0.7, 14), {
				LowerTorso = { 0, 0, 0, 0, -0.6, 1.3 },
				UpperTorso = { -36, 0, 0 },
				Head = { -28, 0, 0 },
				RightUpperArm = BELLY_R,
				RightLowerArm = { 70, 0, 0 },
				LeftUpperArm = FOREHEAD_L,
				LeftLowerArm = { 70, 0, 0 },
			}),
		},
	}
	local laughSpline = spline(LAUGH_LEN, false, laughKeys)
	local function laughOwn(t: number): { [string]: PoseSpec }
		local p = laughSpline(t)
		handsOn(p, smooth01(t / 0.4))
		bobOn(p, t, smooth01(t / 0.5))
		-- laughing tremor: fast (9 Hz) belly pulses and a slower shoulder shake, growing in over the first second
		local env = 0.5 * smooth01(t / 0.6) + 0.5 * smooth01((t - 0.6) / 0.5)
		local f9 = math.sin(t * TAU2 * 9)
		local f45 = math.sin(t * TAU2 * 4.5 + 0.4)
		add(p, "UpperTorso", 1, 3 * env * f9)
		add(p, "UpperTorso", 3, 4 * env * f45)
		add(p, "Head", 1, 3.5 * env * math.sin(t * TAU2 * 9 + 1.2))
		add(p, "Head", 3, 3 * env * math.sin(t * TAU2 * 4.5))
		add(p, "LeftUpperArm", 1, 2 * env * f9)
		add(p, "LowerTorso", 5, 0.035 * env * math.abs(f9))
		alive(p, 5 + t, 1 - env)
		-- tickled: his legs keep kicking up one after the other
		local kick = smooth01(t / 0.5) * (1 - smooth01((t - (LAUGH_LEN - 0.4)) / 0.4))
		local ph = t * TAU2 * 2.6
		for side, name in { "Right", "Left" } do
			local up = math.max(0, math.sin(ph + (side - 1) * math.pi)) * kick
			add(p, name .. "UpperLeg", 1, 38 * up)
			add(p, name .. "UpperLeg", 3, (if side == 1 then 10 else -10) * up)
			add(p, name .. "LowerLeg", 1, -55 * up)
			add(p, name .. "Foot", 1, 25 * up * math.sin(ph * 2))
		end
		-- the big laugh first, head thrown back and shaking so the camera sees his face
		local roar = smooth01((t - 0.25) / 0.35) * (1 - smooth01((t - 1.8) / 0.4))
		local head, torso = p.Head :: { number }, p.UpperTorso :: { number }
		add(p, "Head", 1, (30 + 9 * math.sin(t * TAU2 * 5) - head[1]) * roar)
		add(p, "UpperTorso", 1, (6 + 5 * math.sin(t * TAU2 * 5 + 0.6) - torso[1]) * roar)
		-- arms held low on his stomach, out of the way of his face
		for name, want in
			{
				RightUpperArm = { 8, 20, -16 },
				LeftUpperArm = { 8, -20, 16 },
				RightLowerArm = { 48, 0, 0 },
				LeftLowerArm = { 48, 0, 0 },
			}
		do
			local now = p[name] :: { number }
			for axis = 1, 3 do
				add(p, name, axis, (want[axis] - (now[axis] or 0)) * roar)
			end
		end
		-- laughs himself down: drops to his knees, then rolls over onto his back and stays there
		local knees = smooth01((t - 1.8) / 0.55)
		if knees > 0 then
			p = mixPose(
				p,
				full(pose(legs(0), {
					LowerTorso = { 0, 0, 0, 0, -1.8, 0 },
					UpperTorso = { -42 + 3 * math.sin(t * TAU2 * 9), 0, 0 },
					Head = { -22, 0, 0 },
					RightUpperArm = BELLY_R,
					RightLowerArm = { 72, 0, 0 },
					LeftUpperArm = BELLY_L,
					LeftLowerArm = { 72, 0, 0 },
					RightUpperLeg = { 18, 0, 8 },
					RightLowerLeg = { -108, 0, 0 },
					LeftUpperLeg = { 18, 0, -8 },
					LeftLowerLeg = { -108, 0, 0 },
					RightFoot = { 30, 0, 0 },
					LeftFoot = { 30, 0, 0 },
				})),
				knees
			)
		end
		local back = smooth01((t - 2.7) / 0.7)
		if back > 0 then
			p = mixPose(p, onBack(t), back)
		end
		return p
	end
	local laughRaw = join(laughOwn, chargeRaw, LAUGH_LEN, 0.4)

	-- ── eat (own, len 3.4): hand brings the apple to the MOUTH (elbow tucked, forearm ~vertical), 4 bites ──
	local EAT_LEN = 3.4
	local BITES = { 0.75, 1.35, 1.95, 2.55 }
	-- solved with forward kinematics on the real R15 joints (C0/C1 read from the rig): the hand stays within ~0.2 studs of
	-- the apple for every head tilt and apple size while the ELBOW FLARES OUT (x ~1.2 from the chest, was 0.5)
	local MOUTH_ARM = { 20, 75, 30 }
	local function eatPose(
		flex: number,
		head: number,
		torso: number,
		k: number
	): { [string]: PoseSpec }
		return pose(legs(k), HAND_ON_HIP, {
			RightUpperArm = MOUTH_ARM,
			RightLowerArm = { flex, 0, 0 },
			Head = { head, 0, 0 },
			UpperTorso = { torso, 0, 0 },
		})
	end
	local eatKeys: { Key } = {
		{
			T = 0,
			Pose = pose(legs(0.03), HAND_ON_HIP, {
				Head = { -8, 0, 0 },
				RightUpperArm = { 60, 6, -30 },
				RightLowerArm = { 70, 0, 0 },
			}),
		},
		{ T = 0.32, Pose = eatPose(104, -7, -1, 0.04) },
		{ T = 0.58, Pose = eatPose(110, -4, 0, 0.06) },
	}
	for _, b in BITES do
		table.insert(eatKeys, { T = b - 0.14, Pose = eatPose(103, 12, 7, 0.04) }) -- draw back, mouth wide
		table.insert(eatKeys, { T = b, Pose = eatPose(120, -24, -14, 0.18) }) -- chomp: head and chest lunge in
		table.insert(eatKeys, { T = b + 0.16, Pose = eatPose(112, 4, 2, 0.05) }) -- savour
	end
	table.insert(eatKeys, {
		T = 3.0,
		Pose = pose(legs(0.05), HAND_ON_HIP, {
			RightUpperArm = { 38, 0, -14 },
			RightLowerArm = { 66, 0, 0 },
			Head = { 22, 0, 0 },
			UpperTorso = { 3, 0, 0 },
		}),
	}) -- gulp, arm lowers
	table.insert(eatKeys, { T = EAT_LEN, Pose = laughOwn(0) })
	local eatSpline = spline(EAT_LEN, false, eatKeys)
	local function eatOwn(t: number): { [string]: PoseSpec }
		local p = eatSpline(t)
		for _, b in BITES do
			local dtc = t - b
			if dtc > 0.05 and dtc < 0.65 then
				local env = math.sin(math.pi * math.clamp((dtc - 0.05) / 0.6, 0, 1))
				local ph = (dtc - 0.05) * TAU2 * 3.3
				add(p, "Head", 1, 6 * env * math.sin(ph))
				add(p, "Head", 3, 3 * env * math.sin(ph * 0.5))
				add(p, "UpperTorso", 1, 2 * env * math.sin(ph + 0.6))
				add(p, "LowerTorso", 5, 0.04 * env * math.abs(math.sin(ph * 0.5)))
			end
		end
		local g = math.exp(-((t - 3.0) / 0.12) ^ 2)
		add(p, "Head", 1, -6 * g)
		add(p, "UpperTorso", 5, 0.05 * g)
		local lt = smooth01((t - 3.0) / 0.4) * (1 - smooth01((t - 3.2) / 0.2))
		add(p, "UpperTorso", 3, 2.5 * lt * math.sin(t * TAU2 * 5))
		alive(p, 1.6 + t, 1 - smooth01((t - 2.9) / 0.5))
		return p
	end
	local eatRaw = join(eatOwn, laughRaw, EAT_LEN, 0.4)

	-- ── apple (own, len 1.6): starts from the fight stance, excited crouch, reach, catch the apple ──
	local APPLE_LEN = 1.6
	local appleSpline = spline(APPLE_LEN, false, {
		{
			T = 0,
			Pose = {
				Head = { 4, -24, 0, 0, 0, 0 },
				LowerTorso = { 0, 12, 0, 0, -0.2, 0 },
				UpperTorso = { -6, 12, 0, 0, 0, 0 },
				RightUpperArm = { 28, 0, 14, 0, 0, 0 },
				RightLowerArm = { 112, 0, 0, 0, 0, 0 },
				LeftUpperArm = { 48, 0, -8, 0, 0, 0 },
				LeftLowerArm = { 108, 0, 0, 0, 0, 0 },
				RightUpperLeg = { 37.8, 0, 7, 0, 0, 0 },
				RightLowerLeg = { -36.5, 0, 0, 0, 0, 0 },
				RightFoot = { 6.7, 0, -7, 0, 0, 0 },
				LeftUpperLeg = { 0.6, 0, -7, 0, 0, 0 },
				LeftLowerLeg = { -43.4, 0, 0, 0, 0, 0 },
				LeftFoot = { 60.8, 0, 7, 0, 0, 0 },
			},
		},
		{
			T = 0.38,
			Pose = pose(legs(0.3), {
				UpperTorso = { -10, 0, 0 },
				Head = { -12, 0, 0 },
				RightUpperArm = { -32, 0, 16 },
				RightLowerArm = { 10, 0, 0 },
				LeftUpperArm = { -22, 0, -18 },
				LeftLowerArm = { 10, 0, 0 },
			}),
		},
		{
			T = 0.75,
			Pose = pose(legs(0.06), {
				UpperTorso = { 2, 0, 0 },
				Head = { -6, 0, 0 },
				RightUpperArm = { 78, 0, -6 },
				RightLowerArm = { 18, 0, 0 },
				LeftUpperArm = { 8, 0, -16 },
				LeftLowerArm = { 30, 0, 0 },
			}),
		},
		{
			T = 1.25,
			Pose = pose(legs(0.06), {
				UpperTorso = { 3, 0, 0 },
				Head = { -10, 0, 0 },
				RightUpperArm = { 82, 0, -6 },
				RightLowerArm = { 14, 0, 0 },
				LeftUpperArm = { 8, 0, -16 },
				LeftLowerArm = { 30, 0, 0 },
			}),
		},
		{
			T = 1.45,
			Pose = pose(legs(0.06), {
				UpperTorso = { 0, 0, 0 },
				Head = { -8, 0, 0 },
				RightUpperArm = { 68, 0, -6 },
				RightLowerArm = { 52, 0, 0 },
				LeftUpperArm = { 8, 0, -16 },
				LeftLowerArm = { 30, 0, 0 },
			}),
		},
		{ T = APPLE_LEN, Pose = eatSpline(0) },
	})
	local function appleOwn(t: number): { [string]: PoseSpec }
		local p = appleSpline(t)
		alive(p, t, smooth01(t / 0.4))
		return p
	end
	local appleRaw = join(appleOwn, eatRaw, APPLE_LEN, 0.3)

	local function clip(len: number, fn: PoseFn, fps: number, markers: { [number]: string }?)
		return {
			Length = len + TAIL,
			Priority = A4,
			Frames = bake(len + TAIL, fps, lagged(len + TAIL, false, fn), markers),
		}
	end
	DEFS.AwakenApple = clip(APPLE_LEN, appleRaw, 50)
	local eatMarks: { [number]: string } = {}
	for _, b in BITES do
		eatMarks[b] = "Bite"
	end
	DEFS.AwakenEat = clip(EAT_LEN, eatRaw, 50, eatMarks)
	DEFS.AwakenLaugh = clip(LAUGH_LEN, laughRaw, 60)
	DEFS.AwakenCharge = clip(CHARGE_LEN, chargeRaw, 60)
	local landMarks: { [number]: string } = {}
	for k = 0, 5 do
		landMarks[0.03 + 0.5 * k] = "Land"
	end
	DEFS.AwakenBounce = clip(BOUNCE_LEN, bounceRaw, 50, landMarks)
	DEFS.AwakenReveal = clip(REVEAL_LEN, revealRaw, 50)
	DEFS.AwakenPose = {
		Length = 1.2,
		Looped = true,
		Priority = A4,
		Frames = bake(1.2, 60, lagged(1.2, true, poseOwn)),
	}
end
-- [[CLIPS:AWAKENING]]
-- Around the World / Reality Breaker (awakened, Action4)
do -- AROUND THE WORLD v2 clips (smooth: Quad InOut by default, Cubic Out for strikes, legs always moving)
	local QIO = Enum.PoseEasingStyle.Cubic
	local INOUT = Enum.PoseEasingDirection.InOut
	local function P(over: { [string]: PoseSpec }): { [string]: PoseSpec }
		return merge(STAND, over)
	end
	-- smooth keyframe (ease into this key); strike keys pass snap=true for a fast Cubic Out
	local function K(
		t: number,
		pose: { [string]: PoseSpec },
		marker: string?,
		snap: boolean?
	): Frame
		local f = F(t, pose, marker)
		if snap then
			f.Ease = Enum.PoseEasingStyle.Cubic
			f.Dir = OUT
		else
			f.Ease = QIO
			f.Dir = INOUT
		end
		return f
	end
	local function lin(t: number, pose: { [string]: PoseSpec }, marker: string?): Frame
		local f = F(t, pose, marker)
		f.Ease = LIN
		f.Dir = OUT
		return f
	end

	DEFS.AtwWindup = {
		Length = 0.4,
		Priority = A4,
		Frames = {
			K(0, STAND),
			K(
				0.1,
				P({
					UpperTorso = { 10, 0, 0 },
					Head = { -8, 0, 0 },
					RightUpperArm = { 30, 0, 45 },
					LeftUpperArm = { 30, 0, -45 },
					RightUpperLeg = { 10, 0, 0 },
					LeftUpperLeg = { 10, 0, 0 },
				})
			),
			K(
				0.4,
				merge(P(CROUCH_LEGS), {
					LowerTorso = { 0, -30, 0, 0, -0.7, 0.1 },
					UpperTorso = { -18, -25, 0 },
					Head = { 12, 25, 0 },
					RightUpperArm = { -45, 0, 75 },
					RightLowerArm = { 15, 0, 0 },
					LeftUpperArm = { 35, 0, -65 },
					LeftLowerArm = { 15, 0, 0 },
				})
			),
		},
	}

	local ORB_UP = {
		UpperTorso = { -28, 0, 12 },
		Head = { 12, 0, 0 },
		RightUpperArm = { 15, 0, 105 },
		RightLowerArm = { 12, 0, 0 },
		LeftUpperArm = { 150, 0, -35 },
		LeftLowerArm = { 8, 0, 0 },
	}
	local function orbitKey(
		t: number,
		legs: { [string]: PoseSpec },
		py: number,
		arms: { [string]: PoseSpec }?
	): Frame
		return lin(
			t,
			merge(P(merge(ORB_UP, arms or {})), merge(legs, { LowerTorso = { 0, 0, 6, 0, py, 0 } }))
		)
	end
	DEFS.AtwOrbit = {
		Length = 0.4,
		Looped = true,
		Priority = A4,
		Frames = {
			orbitKey(0, {
				RightUpperLeg = { 62, 0, 0 },
				RightLowerLeg = { -20, 0, 0 },
				LeftUpperLeg = { -42, 0, 0 },
				LeftLowerLeg = { -65, 0, 0 },
			}, -0.25),
			orbitKey(
				0.1,
				{
					RightUpperLeg = { 15, 0, 0 },
					RightLowerLeg = { -70, 0, 0 },
					LeftUpperLeg = { 15, 0, 0 },
					LeftLowerLeg = { -70, 0, 0 },
				},
				0.15,
				{
					RightUpperArm = { 35, 0, 100 },
					LeftUpperArm = { 130, 0, -40 },
				}
			),
			orbitKey(0.2, {
				RightUpperLeg = { -42, 0, 0 },
				RightLowerLeg = { -65, 0, 0 },
				LeftUpperLeg = { 62, 0, 0 },
				LeftLowerLeg = { -20, 0, 0 },
			}, -0.25),
			orbitKey(
				0.3,
				{
					RightUpperLeg = { 15, 0, 0 },
					RightLowerLeg = { -70, 0, 0 },
					LeftUpperLeg = { 15, 0, 0 },
					LeftLowerLeg = { -70, 0, 0 },
				},
				0.15,
				{
					RightUpperArm = { 35, 0, 100 },
					LeftUpperArm = { 130, 0, -40 },
				}
			),
			orbitKey(0.4, {
				RightUpperLeg = { 62, 0, 0 },
				RightLowerLeg = { -20, 0, 0 },
				LeftUpperLeg = { -42, 0, 0 },
				LeftLowerLeg = { -65, 0, 0 },
			}, -0.25),
		},
	}

	local STR_LUNGE = {
		LowerTorso = { 0, -25, 0, 0, -0.55, -0.45 },
		UpperTorso = { -14, 38, 0 },
		RightUpperLeg = { 75, 0, 0 },
		RightLowerLeg = { -38, 0, 0 },
		LeftUpperLeg = { -38, 0, 0 },
		LeftLowerLeg = { -48, 0, 0 },
		RightUpperArm = { 92, 0, 8 },
		LeftUpperArm = { 20, 0, -55 },
		Head = { 6, 0, 0 },
	}
	DEFS.AtwStrike = {
		Length = 0.5,
		Priority = A4,
		Frames = {
			K(
				0,
				P(merge(ORB_UP, {
					RightUpperLeg = { 62, 0, 0 },
					LeftUpperLeg = { -42, 0, 0 },
					LeftLowerLeg = { -65, 0, 0 },
				}))
			),
			K(
				0.07,
				P({
					LowerTorso = { 0, 20, 0, 0, -0.4, 0.15 },
					UpperTorso = { -8, -50, 0 },
					RightUpperArm = { -35, 0, 40 },
					LeftUpperArm = { 50, 0, -30 },
					RightUpperLeg = { -20, 0, 0 },
					RightLowerLeg = { -50, 0, 0 },
					LeftUpperLeg = { 30, 0, 0 },
					LeftLowerLeg = { -40, 0, 0 },
				})
			),
			K(0.15, P(STR_LUNGE), "Impact", true),
			K(
				0.3,
				merge(P(STR_LUNGE), { UpperTorso = { -10, 28, 0 }, RightUpperArm = { 85, 0, 14 } })
			),
			K(0.5, STAND),
		},
	}

	DEFS.AtwSlam = {
		Length = 1.1,
		Priority = A4,
		Frames = {
			K(0, STAND),
			K(
				0.12,
				P({
					LowerTorso = { 0, 0, 0, 0, -0.35, 0.2 },
					UpperTorso = { 10, 0, 0 },
					RightUpperLeg = { -25, 0, 10 },
					RightLowerLeg = { -50, 0, 0 },
					LeftUpperLeg = { 38, 0, -10 },
					LeftLowerLeg = { -45, 0, 0 },
					RightUpperArm = { -25, 0, 45 },
					LeftUpperArm = { 105, 0, -8 },
					Head = { -6, 0, 0 },
				})
			),
			K(
				0.3,
				P({
					LowerTorso = { 0, 0, 0, 0, -0.55, 0.55 },
					UpperTorso = { 22, 0, 0 },
					RightUpperLeg = { -30, 0, 14 },
					RightLowerLeg = { -75, 0, 0 },
					LeftUpperLeg = { 48, 0, -14 },
					LeftLowerLeg = { -60, 0, 0 },
					RightUpperArm = { 110, 0, 12 },
					LeftUpperArm = { 115, 0, -12 },
					Head = { -10, 0, 0 },
				})
			),
			K(
				0.42,
				P({
					LowerTorso = { -22, 0, 0, 0, 0.1, -1.4 },
					UpperTorso = { -38, 0, 0 },
					RightUpperLeg = { -45, 0, 6 },
					RightLowerLeg = { -45, 0, 0 },
					LeftUpperLeg = { -32, 0, -6 },
					LeftLowerLeg = { -55, 0, 0 },
					RightUpperArm = { 175, 0, 14 },
					LeftUpperArm = { 172, 0, -14 },
					Head = { 12, 0, 0 },
				}),
				nil,
				true
			),
			K(
				0.55,
				P({
					LowerTorso = { -15, 0, 0, 0, -0.85, -1.0 },
					UpperTorso = { -50, 0, 0 },
					RightUpperLeg = { 68, 0, 22 },
					RightLowerLeg = { -95, 0, 0 },
					LeftUpperLeg = { 68, 0, -22 },
					LeftLowerLeg = { -95, 0, 0 },
					RightUpperArm = { 30, 0, 12 },
					LeftUpperArm = { 35, 0, -12 },
					Head = { 22, 0, 0 },
				}),
				"Impact",
				true
			),
			K(
				0.8,
				P({
					LowerTorso = { 0, 0, 0, 0, -0.8, -0.9 },
					UpperTorso = { -42, 0, 0 },
					RightUpperLeg = { 64, 0, 22 },
					RightLowerLeg = { -90, 0, 0 },
					LeftUpperLeg = { 64, 0, -22 },
					LeftLowerLeg = { -90, 0, 0 },
					RightUpperArm = { 25, 0, 12 },
					LeftUpperArm = { 30, 0, -12 },
				})
			),
			K(1.1, STAND),
		},
	}

	local SPIN_ARMS = {
		UpperTorso = { 0, 0, 0 },
		RightUpperArm = { 0, 0, 95 },
		LeftUpperArm = { 0, 0, -95 },
		RightUpperLeg = { 18, 0, 14 },
		RightLowerLeg = { -30, 0, 0 },
		LeftUpperLeg = { -12, 0, -14 },
		LeftLowerLeg = { -40, 0, 0 },
	}
	local function spinKey(t: number, ry: number, py: number): Frame
		return lin(t, P(merge(SPIN_ARMS, { LowerTorso = { 0, ry, 0, 0, py, 0 } })))
	end
	DEFS.AtwLaunch = {
		Length = 1.2,
		Priority = A4,
		Frames = {
			K(0, STAND),
			K(
				0.14,
				merge(P(CROUCH_LEGS), {
					UpperTorso = { -14, 25, 0 },
					RightUpperArm = { -30, 0, 70 },
					LeftUpperArm = { -30, 0, -70 },
				})
			),
			spinKey(0.25, 0, 0.2),
			spinKey(0.33, 100, 0.45),
			spinKey(0.41, 200, 0.65),
			spinKey(0.49, 300, 0.8),
			spinKey(0.57, 400, 0.9),
			spinKey(0.65, 500, 0.9),
			K(
				0.7,
				P({
					LowerTorso = { 0, 600, 0, 0, 1.0, 0 },
					UpperTorso = { 14, 0, 0 },
					RightUpperArm = { 172, 0, 22 },
					LeftUpperArm = { 165, 0, -25 },
					RightUpperLeg = { 55, 0, 8 },
					RightLowerLeg = { -70, 0, 0 },
					LeftUpperLeg = { 25, 0, -8 },
					LeftLowerLeg = { -50, 0, 0 },
					Head = { 22, 0, 0 },
				}),
				"Impact",
				true
			),
			K(
				0.95,
				P({
					LowerTorso = { 0, 720, 0, 0, 0.45, 0 },
					UpperTorso = { 6, 0, 0 },
					RightUpperArm = { 120, 0, 50 },
					LeftUpperArm = { 120, 0, -50 },
					RightUpperLeg = { 40, 0, 0 },
					RightLowerLeg = { -60, 0, 0 },
					LeftUpperLeg = { 20, 0, 0 },
					LeftLowerLeg = { -45, 0, 0 },
				})
			),
			K(1.2, STAND),
		},
	}
end
-- [[CLIPS:AROUND_THE_WORLD]]
-- REALITY BREAKER clips: RbPunch (coil + stretch punch), RbRun (looped sprint), RbGatling (looped), RbGiantFist
do
	local function pose(
		base: { [string]: PoseSpec },
		o: { [string]: PoseSpec }
	): { [string]: PoseSpec }
		return merge(merge(STAND, base), o)
	end
	-- coil stance: weight back, right fist cocked behind the hip
	local PUNCH_COIL = {
		LowerTorso = { 0, -10, 0, 0, -0.55, 0.35 },
		UpperTorso = { 8, 60, 0 },
		Head = { 0, -35, 0 },
		RightUpperLeg = { -20, 0, 8 },
		RightLowerLeg = { -50, 0, 0 },
		LeftUpperLeg = { 38, 0, -8 },
		LeftLowerLeg = { -75, 0, 0 },
		RightUpperArm = { -75, 0, 28 },
		RightLowerArm = { 115, 0, 0 },
		LeftUpperArm = { 70, 0, -35 },
		LeftLowerArm = { 80, 0, 0 },
	}
	local PUNCH_THROW = {
		LowerTorso = { 0, 20, 0, 0, -0.65, -1.3 },
		UpperTorso = { -18, -42, 0 },
		Head = { 4, 25, 0 },
		RightUpperLeg = { -32, 0, 6 },
		RightLowerLeg = { -20, 0, 0 },
		LeftUpperLeg = { 78, 0, -10 },
		LeftLowerLeg = { -55, 0, 0 },
		RightUpperArm = { 98, 0, -8 },
		RightLowerArm = { 0, 0, 0 },
		LeftUpperArm = { -35, 0, -40 },
		LeftLowerArm = { 70, 0, 0 },
	}
	DEFS.RbPunch = {
		Length = 1.05,
		Priority = A4,
		Frames = {
			F(0, STAND),
			F(
				0.08,
				pose(PUNCH_COIL, {
					LowerTorso = { 0, -4, 0, 0, -0.2, 0.12 },
					UpperTorso = { 3, 22, 0 },
					RightUpperArm = { -25, 0, 14 },
					RightLowerArm = { 70, 0, 0 },
				})
			),
			F(
				0.2,
				pose(PUNCH_COIL, {
					LowerTorso = { 0, -8, 0, 0, -0.45, 0.28 },
					UpperTorso = { 6, 48, 0 },
					RightUpperArm = { -60, 0, 24 },
					RightLowerArm = { 105, 0, 0 },
				})
			),
			F(
				0.31,
				pose(PUNCH_COIL, {
					LowerTorso = { 0, -12, 0, 0, -0.62, 0.4 },
					UpperTorso = { 10, 68, 0 },
					RightUpperArm = { -92, 0, 32 },
					RightLowerArm = { 125, 0, 0 },
				})
			),
			F(
				0.35,
				pose(PUNCH_COIL, {
					LowerTorso = { 0, -12, 0, 0, -0.66, 0.42 },
					UpperTorso = { 11, 72, 0 },
					RightUpperArm = { -100, 0, 34 },
					RightLowerArm = { 128, 0, 0 },
				})
			),
			F(
				0.4,
				pose(PUNCH_THROW, {
					LowerTorso = { 0, 10, 0, 0, -0.55, -0.5 },
					UpperTorso = { -8, 10, 0 },
					RightUpperArm = { 60, 0, 10 },
					RightLowerArm = { 40, 0, 0 },
					LeftUpperLeg = { 55, 0, -9 },
				})
			),
			F(
				0.46,
				pose(PUNCH_THROW, {
					LowerTorso = { 0, 24, 0, 0, -0.7, -1.45 },
					UpperTorso = { -20, -48, 0 },
					RightUpperArm = { 104, 0, -10 },
				})
			),
			F(0.5, PUNCH_THROW, "Impact"),
			F(
				0.7,
				pose(
					PUNCH_THROW,
					{ LowerTorso = { 0, 18, 0, 0, -0.6, -1.25 }, RightUpperArm = { 96, 0, -6 } }
				)
			),
			F(
				0.82,
				pose(PUNCH_THROW, {
					LowerTorso = { 0, 12, 0, 0, -0.45, -0.9 },
					UpperTorso = { -10, -22, 0 },
					RightUpperArm = { 70, 0, 4 },
					RightLowerArm = { 25, 0, 0 },
					RightUpperLeg = { -18, 0, 5 },
					LeftUpperLeg = { 50, 0, -8 },
					LeftLowerLeg = { -45, 0, 0 },
				})
			),
			F(
				0.94,
				pose({}, {
					LowerTorso = { 0, 4, 0, 0, -0.18, -0.3 },
					UpperTorso = { -3, -6, 0 },
					RightUpperArm = { 25, 0, 6 },
					RightLowerArm = { 10, 0, 0 },
					LeftUpperLeg = { 15, 0, -3 },
					LeftLowerLeg = { -15, 0, 0 },
				})
			),
			F(1.05, STAND),
		},
	}

	-- sprint with both fists cocked back, torso lean
	local RUN_ARMS = {
		UpperTorso = { -32, 0, 0 },
		Head = { 18, 0, 0 },
		RightUpperArm = { -75, 0, 18 },
		RightLowerArm = { 80, 0, 0 },
		LeftUpperArm = { -75, 0, -18 },
		LeftLowerArm = { 80, 0, 0 },
	}
	local function runPose(
		rl: number,
		rk: number,
		ll: number,
		lk: number,
		bob: number,
		twist: number
	)
		return pose(RUN_ARMS, {
			LowerTorso = { 0, twist, 0, 0, bob, -0.15 },
			RightUpperLeg = { rl, 0, 4 },
			RightLowerLeg = { rk, 0, 0 },
			LeftUpperLeg = { ll, 0, -4 },
			LeftLowerLeg = { lk, 0, 0 },
		})
	end
	DEFS.RbRun = {
		Length = 0.32,
		Looped = true,
		Priority = A4,
		Frames = {
			F(0, runPose(70, -35, -45, -70, -0.1, 6)),
			F(0.04, runPose(50, -30, -30, -95, 0.05, 3)),
			F(0.08, runPose(15, -50, 5, -110, 0.12, 0)),
			F(0.12, runPose(-20, -70, 40, -75, 0.05, -3)),
			F(0.16, runPose(-45, -70, 70, -35, -0.1, -6)),
			F(0.2, runPose(-30, -95, 50, -30, 0.05, -3)),
			F(0.24, runPose(5, -110, 15, -50, 0.12, 0)),
			F(0.28, runPose(40, -75, -20, -70, 0.05, 3)),
			F(0.32, runPose(70, -35, -45, -70, -0.1, 6)),
		},
	}

	-- gatling: planted wide, deep crouch, torso twists as each fist alternately snaps out (cycle = 2 punches)
	local GAT = {
		Head = { 6, 0, 0 },
		RightUpperLeg = { 38, 0, 22 },
		RightLowerLeg = { -80, 0, 0 },
		LeftUpperLeg = { 38, 0, -22 },
		LeftLowerLeg = { -80, 0, 0 },
	}
	local function gat(
		tw: number,
		rA: number,
		rE: number,
		lA: number,
		lE: number,
		bob: number,
		lean: number
	)
		return pose(GAT, {
			LowerTorso = { 0, tw * 0.5, 0, 0, bob, 0 },
			UpperTorso = { lean, tw, 0 },
			Head = { 6, -tw * 0.6, 0 },
			RightUpperArm = { rA, 0, if rA > 40 then -6 else 25 },
			RightLowerArm = { rE, 0, 0 },
			LeftUpperArm = { lA, 0, if lA > 40 then 6 else -25 },
			LeftLowerArm = { lE, 0, 0 },
		})
	end
	DEFS.RbGatling = {
		Length = 0.267,
		Looped = true,
		Priority = A4,
		Frames = {
			F(0, gat(-30, 95, 0, -45, 110, -0.75, -10), "Punch"),
			F(0.033, gat(-14, 70, 25, -25, 100, -0.8, -12)),
			F(0.067, gat(0, 20, 80, 20, 80, -0.85, -14)),
			F(0.1, gat(14, -25, 100, 70, 25, -0.8, -12)),
			F(0.133, gat(30, -45, 110, 95, 0, -0.75, -10), "Punch"),
			F(0.167, gat(14, -25, 100, 70, 25, -0.8, -12)),
			F(0.2, gat(0, 20, 80, 20, 80, -0.85, -14)),
			F(0.233, gat(-14, 70, 25, -25, 100, -0.8, -12)),
			F(0.267, gat(-30, 95, 0, -45, 110, -0.75, -10)),
		},
	}

	-- giant fist: crouch, big jump with the right arm thrown skyward, hang, then a hammering slam down
	local AIR_LEGS = {
		RightUpperLeg = { 55, 0, 10 },
		RightLowerLeg = { -95, 0, 0 },
		LeftUpperLeg = { 30, 0, -10 },
		LeftLowerLeg = { -75, 0, 0 },
	}
	DEFS.RbGiantFist = {
		Length = 1.35,
		Priority = A4,
		Frames = {
			F(0, STAND),
			F(
				0.07,
				pose(CROUCH_LEGS, {
					UpperTorso = { -12, 0, 0 },
					RightUpperArm = { -25, 0, 14 },
					LeftUpperArm = { -25, 0, -14 },
					RightLowerArm = { 20, 0, 0 },
					LeftLowerArm = { 20, 0, 0 },
				})
			),
			F(
				0.15,
				pose(CROUCH_LEGS, {
					LowerTorso = { 0, 0, 0, 0, -0.9, 0.1 },
					UpperTorso = { -20, 0, 0 },
					RightUpperArm = { -40, 0, 18 },
					LeftUpperArm = { -40, 0, -18 },
					RightLowerArm = { 25, 0, 0 },
					LeftLowerArm = { 25, 0, 0 },
				})
			),
			F(
				0.22,
				pose(AIR_LEGS, {
					LowerTorso = { 0, 0, 0, 0, 0.35, 0 },
					UpperTorso = { 6, 0, 0 },
					RightUpperArm = { 120, 0, 16 },
					LeftUpperArm = { 50, 0, -45 },
					LeftLowerArm = { 30, 0, 0 },
				})
			),
			F(
				0.32,
				pose(AIR_LEGS, {
					LowerTorso = { 0, 0, 0, 0, 0.85, 0 },
					UpperTorso = { 14, 0, 0 },
					Head = { 20, 0, 0 },
					RightUpperArm = { 172, 0, 14 },
					LeftUpperArm = { 95, 0, -50 },
					LeftLowerArm = { 25, 0, 0 },
				})
			),
			F(
				0.45,
				pose(AIR_LEGS, {
					LowerTorso = { 0, 0, 0, 0, 0.9, 0 },
					UpperTorso = { 18, 0, 0 },
					Head = { 24, 0, 0 },
					RightUpperArm = { 178, 0, 18 },
					LeftUpperArm = { 100, 0, -55 },
					LeftLowerArm = { 25, 0, 0 },
					RightUpperLeg = { 60, 0, 12 },
					LeftUpperLeg = { 35, 0, -12 },
				})
			),
			F(
				0.55,
				pose(AIR_LEGS, {
					LowerTorso = { 0, 0, 0, 0, 0.8, 0 },
					UpperTorso = { 28, 0, 0 },
					Head = { 28, 0, 0 },
					RightUpperArm = { 195, 0, 22 },
					RightLowerArm = { -30, 0, 0 },
					LeftUpperArm = { 70, 0, -60 },
				})
			),
			F(
				0.6,
				pose(AIR_LEGS, {
					LowerTorso = { 0, 0, 0, 0, 0.45, -0.3 },
					UpperTorso = { -10, 0, 0 },
					Head = { 5, 0, 0 },
					RightUpperArm = { 130, 0, 8 },
					RightLowerArm = { 0, 0, 0 },
					LeftUpperArm = { 20, 0, -50 },
					LeftLowerArm = { 40, 0, 0 },
				})
			),
			F(
				0.65,
				pose({}, {
					LowerTorso = { 0, 0, 0, 0, -0.65, -0.9 },
					UpperTorso = { -42, 0, 0 },
					Head = { -10, 0, 0 },
					RightUpperArm = { 60, 0, 4 },
					RightLowerArm = { 0, 0, 0 },
					LeftUpperArm = { -30, 0, -40 },
					LeftLowerArm = { 70, 0, 0 },
					RightUpperLeg = { 70, 0, 8 },
					RightLowerLeg = { -85, 0, 0 },
					LeftUpperLeg = { -28, 0, -8 },
					LeftLowerLeg = { -30, 0, 0 },
				}),
				"Impact"
			),
			F(
				0.8,
				pose({}, {
					LowerTorso = { 0, 0, 0, 0, -0.6, -0.8 },
					UpperTorso = { -38, 0, 0 },
					RightUpperArm = { 55, 0, 4 },
					LeftUpperArm = { -25, 0, -40 },
					LeftLowerArm = { 70, 0, 0 },
					RightUpperLeg = { 68, 0, 8 },
					RightLowerLeg = { -85, 0, 0 },
					LeftUpperLeg = { -26, 0, -8 },
					LeftLowerLeg = { -30, 0, 0 },
				})
			),
			F(
				1.05,
				pose({}, {
					LowerTorso = { 0, 0, 0, 0, -0.3, -0.4 },
					UpperTorso = { -16, 0, 0 },
					RightUpperArm = { 30, 0, 6 },
					LeftUpperArm = { 5, 0, -15 },
					RightUpperLeg = { 30, 0, 4 },
					RightLowerLeg = { -45, 0, 0 },
					LeftUpperLeg = { -10, 0, -4 },
					LeftLowerLeg = { -15, 0, 0 },
				})
			),
			F(1.35, STAND),
		},
	}
end
-- [[CLIPS:REALITY_BREAKER]]
-- WORLD CUP: telegraph (stretched back leg), then the overhead scissor kick.
do -- WORLD CUP v2 clips: stretched back leg windup, then an overhead scissor/bicycle kick
	local QIO = Enum.PoseEasingStyle.Cubic
	local INOUT = Enum.PoseEasingDirection.InOut
	local function P(over: { [string]: PoseSpec }): { [string]: PoseSpec }
		return merge(STAND, over)
	end
	local function K(
		t: number,
		pose: { [string]: PoseSpec },
		marker: string?,
		snap: boolean?
	): Frame
		local f = F(t, pose, marker)
		if snap then
			f.Ease = Enum.PoseEasingStyle.Cubic
			f.Dir = OUT
		else
			f.Ease = QIO
			f.Dir = INOUT
		end
		return f
	end
	local WC_CHARGE = {
		LowerTorso = { 0, 0, 0, 0, -0.45, -0.25 },
		UpperTorso = { -20, 0, 0 },
		Head = { 10, 0, 0 },
		RightUpperArm = { 25, 0, 62 },
		RightLowerArm = { 15, 0, 0 },
		LeftUpperArm = { 25, 0, -62 },
		LeftLowerArm = { 15, 0, 0 },
		RightUpperLeg = { -82, 0, 0 },
		RightLowerLeg = { -10, 0, 0 },
		RightFoot = { -30, 0, 0 },
		LeftUpperLeg = { 24, 0, 0 },
		LeftLowerLeg = { -42, 0, 0 },
		LeftFoot = { 20, 0, 0 },
	}
	DEFS.WorldCupWindup = {
		Length = 0.9,
		Priority = A4,
		Frames = {
			K(0, STAND),
			K(
				0.22,
				P({
					LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
					UpperTorso = { -8, 0, 0 },
					RightUpperLeg = { -35, 0, 0 },
					RightLowerLeg = { -60, 0, 0 },
					LeftUpperLeg = { 15, 0, 0 },
					LeftLowerLeg = { -30, 0, 0 },
					RightUpperArm = { 15, 0, 35 },
					LeftUpperArm = { 15, 0, -35 },
				})
			),
			K(0.55, P(WC_CHARGE)),
			K(
				0.9,
				merge(P(WC_CHARGE), {
					UpperTorso = { -27, 0, 0 },
					RightUpperLeg = { -92, 0, 0 },
					LowerTorso = { 0, 0, 0, 0, -0.6, -0.3 },
					Head = { 16, 0, 0 },
				})
			),
		},
	}

	local KICK_START = merge(P(WC_CHARGE), {
		UpperTorso = { -27, 0, 0 },
		RightUpperLeg = { -92, 0, 0 },
		LowerTorso = { 0, 0, 0, 0, -0.6, -0.3 },
		Head = { 16, 0, 0 },
	})
	DEFS.WorldCupKick = {
		Length = 1.3,
		Priority = A4,
		Frames = {
			K(0, KICK_START),
			K(
				0.1,
				P({
					LowerTorso = { -8, 0, 0, 0, -0.75, -0.2 },
					UpperTorso = { -12, 0, 0 },
					RightUpperArm = { 40, 0, 50 },
					LeftUpperArm = { 40, 0, -50 },
					RightUpperLeg = { -40, 0, 0 },
					RightLowerLeg = { -85, 0, 0 },
					LeftUpperLeg = { 55, 0, 0 },
					LeftLowerLeg = { -100, 0, 0 },
					LeftFoot = { 40, 0, 0 },
				})
			),
			K(
				0.22,
				P({
					LowerTorso = { 28, 0, 0, 0, 0.9, 0.1 },
					UpperTorso = { 6, 0, 0 },
					RightUpperArm = { -20, 0, 65 },
					LeftUpperArm = { -20, 0, -65 },
					RightUpperLeg = { -50, 0, 0 },
					RightLowerLeg = { -40, 0, 0 },
					LeftUpperLeg = { 35, 0, 0 },
					LeftLowerLeg = { -80, 0, 0 },
					Head = { 8, 0, 0 },
				}),
				nil,
				true
			),
			K(
				0.3,
				P({
					LowerTorso = { 62, 0, 0, 0, 1.55, 0.5 },
					UpperTorso = { 10, 0, 0 },
					RightUpperArm = { -30, 0, 75 },
					LeftUpperArm = { -30, 0, -75 },
					RightUpperLeg = { 108, 0, 0 },
					RightLowerLeg = { -4, 0, 0 },
					RightFoot = { -30, 0, 0 },
					LeftUpperLeg = { -28, 0, 0 },
					LeftLowerLeg = { -55, 0, 0 },
					Head = { -5, 0, 0 },
				}),
				"Impact",
				true
			),
			K(
				0.5,
				P({
					LowerTorso = { 78, 0, 0, 0, 1.75, 0.6 },
					UpperTorso = { 12, 0, 0 },
					RightUpperArm = { -35, 0, 80 },
					LeftUpperArm = { -35, 0, -80 },
					RightUpperLeg = { 122, 0, 0 },
					RightLowerLeg = { -2, 0, 0 },
					RightFoot = { -35, 0, 0 },
					LeftUpperLeg = { -35, 0, 0 },
					LeftLowerLeg = { -45, 0, 0 },
				})
			),
			K(
				0.85,
				P({
					LowerTorso = { 28, 0, 0, 0, 0.7, 0.3 },
					UpperTorso = { -6, 0, 0 },
					RightUpperArm = { 30, 0, 55 },
					LeftUpperArm = { 30, 0, -55 },
					RightUpperLeg = { 40, 0, 0 },
					RightLowerLeg = { -50, 0, 0 },
					LeftUpperLeg = { 18, 0, 0 },
					LeftLowerLeg = { -60, 0, 0 },
				})
			),
			K(1.0, merge(P(CROUCH_LEGS), { UpperTorso = { -10, 0, 0 } })),
			K(1.3, STAND),
		},
	}
end

-- [[CLIPS:WORLD_CUP]]
-- BEYOND THE LIMIT: three stages. BtlSling (rubber slingshot grab + yank), BtlBarrage (drum gatling,
-- wide stance with a torso twist per punch), BtlColossal (deep crouch -> sky-launching uppercut).
do
	local INOUT = Enum.PoseEasingDirection.InOut
	local SINE = Enum.PoseEasingStyle.Cubic
	-- eased frame: soft in/out for coils and recoveries (default is a fast cubic-out for strikes)
	local function E(t: number, pose: { [string]: PoseSpec }, marker: string?): Frame
		local fr = F(t, pose, marker)
		fr.Ease = SINE
		fr.Dir = INOUT
		return fr
	end
	local function P(over: { [string]: PoseSpec }): { [string]: PoseSpec }
		return merge(STAND, over)
	end

	-- wide ready stance shared by the end of the sling and the start of the barrage
	local READY = P({
		LowerTorso = { 0, 0, 0, 0, -0.55, 0 },
		UpperTorso = { -14, 0, 0 },
		Head = { 12, 0, 0 },
		RightUpperArm = { 55, 0, -32 },
		RightLowerArm = { 105, 0, 0 },
		LeftUpperArm = { 55, 0, 32 },
		LeftLowerArm = { 105, 0, 0 },
		RightUpperLeg = { 45, 0, 14 },
		RightLowerLeg = { -85, 0, 0 },
		RightFoot = { 40, 0, 0 },
		LeftUpperLeg = { 30, 0, -14 },
		LeftLowerLeg = { -70, 0, 0 },
		LeftFoot = { 38, 0, 0 },
	})

	DEFS.BtlSling = {
		Length = 1.05,
		Priority = A4,
		Frames = {
			F(0, STAND),
			E( -- anticipation: weight back on the left leg, throwing arm cocked behind, torso wound up
				0.16,
				P({
					LowerTorso = { 0, 12, 0, 0.1, -0.5, 0.35 },
					UpperTorso = { -6, 34, 0 },
					Head = { 8, -20, 0 },
					RightUpperArm = { -75, 0, -35 },
					RightLowerArm = { 35, 0, 0 },
					LeftUpperArm = { 70, 0, 38 },
					LeftLowerArm = { 80, 0, 0 },
					RightUpperLeg = { -30, 0, 8 },
					RightLowerLeg = { -25, 0, 0 },
					LeftUpperLeg = { 40, 0, -6 },
					LeftLowerLeg = { -85, 0, 0 },
					LeftFoot = { 38, 0, 0 },
				})
			),
			E( -- deepest wind-up, coiled like a sling
				0.3,
				P({
					LowerTorso = { 0, 18, 0, 0.1, -0.7, 0.5 },
					UpperTorso = { 6, 44, 0 },
					Head = { 10, -34, 0 },
					RightUpperArm = { -100, 0, -40 },
					RightLowerArm = { 20, 0, 0 },
					LeftUpperArm = { 85, 0, 32 },
					LeftLowerArm = { 60, 0, 0 },
					RightUpperLeg = { -40, 0, 8 },
					RightLowerLeg = { -20, 0, 0 },
					LeftUpperLeg = { 55, 0, -6 },
					LeftLowerLeg = { -105, 0, 0 },
					LeftFoot = { 45, 0, 0 },
				})
			),
			F( -- THROW: torso whips round, arm fully forward, front step
				0.38,
				P({
					LowerTorso = { 0, -16, 0, 0, -0.45, -0.7 },
					UpperTorso = { -20, -40, 0 },
					Head = { 8, 25, 0 },
					RightUpperArm = { 105, 0, -6 },
					RightLowerArm = { 0, 0, 0 },
					LeftUpperArm = { -40, 0, 48 },
					LeftLowerArm = { 30, 0, 0 },
					RightUpperLeg = { 62, 0, 6 },
					RightLowerLeg = { -75, 0, 0 },
					RightFoot = { 25, 0, 0 },
					LeftUpperLeg = { -48, 0, -6 },
					LeftLowerLeg = { -20, 0, 0 },
					LeftFoot = { 30, 0, 0 },
				}),
				"Impact"
			),
			E( -- yanked in: leaning way forward, feet trailing, arm still taut
				0.5,
				P({
					LowerTorso = { -22, -10, 0, 0, -0.1, -0.2 },
					UpperTorso = { -34, -22, 0 },
					Head = { 30, 12, 0 },
					RightUpperArm = { 118, 0, -8 },
					RightLowerArm = { 0, 0, 0 },
					LeftUpperArm = { -55, 0, 40 },
					LeftLowerArm = { 25, 0, 0 },
					RightUpperLeg = { -35, 0, 6 },
					RightLowerLeg = { -50, 0, 0 },
					RightFoot = { 20, 0, 0 },
					LeftUpperLeg = { -55, 0, -6 },
					LeftLowerLeg = { -35, 0, 0 },
					LeftFoot = { 30, 0, 0 },
				})
			),
			E( -- arrive: plant the lead foot, brace
				0.72,
				P({
					LowerTorso = { 0, -6, 0, 0, -0.65, -0.3 },
					UpperTorso = { -22, -16, 0 },
					Head = { 14, 6, 0 },
					RightUpperArm = { 70, 0, -30 },
					RightLowerArm = { 80, 0, 0 },
					LeftUpperArm = { 20, 0, 34 },
					LeftLowerArm = { 70, 0, 0 },
					RightUpperLeg = { 70, 0, 8 },
					RightLowerLeg = { -95, 0, 0 },
					RightFoot = { 28, 0, 0 },
					LeftUpperLeg = { -30, 0, -8 },
					LeftLowerLeg = { -55, 0, 0 },
					LeftFoot = { 30, 0, 0 },
				})
			),
			E(1.05, READY),
		},
	}

	-- Barrage: one frame per punch (0.125s apart), alternating twist, hips bobbing, weight shifting.
	local function punchPose(right: boolean, hard: boolean): { [string]: PoseSpec }
		local s = if right then 1 else -1
		local reach = if hard then 8 else 0
		return P({
			LowerTorso = { 0, 12 * s, 0, 0.12 * -s, -0.62 - (if hard then 0.12 else 0), -0.15 },
			UpperTorso = { -18 - reach, -30 * s, 0 },
			Head = { 12, 14 * s, 0 },
			RightUpperArm = if right then { 98, 0, -8 } else { 52, 0, -32 },
			RightLowerArm = if right then { 0, 0, 0 } else { 120, 0, 0 },
			LeftUpperArm = if right then { 52, 0, 32 } else { 98, 0, 8 },
			LeftLowerArm = if right then { 120, 0, 0 } else { 0, 0, 0 },
			RightUpperLeg = { if right then 58 else 36, 0, 14 },
			RightLowerLeg = { if right then -92 else -72, 0, 0 },
			RightFoot = { 36, 0, 0 },
			LeftUpperLeg = { if right then 28 else 52, 0, -14 },
			LeftLowerLeg = { if right then -66 else -88, 0, 0 },
			LeftFoot = { 36, 0, 0 },
		})
	end
	local barrage: { Frame } = { F(0, READY) }
	for i = 0, 11 do
		local fr = F(0.1 + i * 0.125, punchPose(i % 2 == 0, i % 4 == 3), "Impact")
		table.insert(barrage, fr)
	end
	-- final all-out double fist, then settle into the ready stance
	table.insert(
		barrage,
		F(
			1.62,
			P({
				LowerTorso = { 0, 0, 0, 0, -0.85, -0.3 },
				UpperTorso = { -30, 0, 0 },
				Head = { 18, 0, 0 },
				RightUpperArm = { 100, 0, -10 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { 100, 0, 10 },
				LeftLowerArm = { 0, 0, 0 },
				RightUpperLeg = { 62, 0, 14 },
				RightLowerLeg = { -100, 0, 0 },
				RightFoot = { 36, 0, 0 },
				LeftUpperLeg = { 50, 0, -14 },
				LeftLowerLeg = { -95, 0, 0 },
				LeftFoot = { 36, 0, 0 },
			}),
			"Impact"
		)
	)
	table.insert(barrage, E(1.85, READY))
	DEFS.BtlBarrage = { Length = 1.85, Priority = A4, Frames = barrage }

	DEFS.BtlColossal = {
		Length = 1.7,
		Priority = A4,
		Frames = {
			F(0, READY),
			E( -- gather: sink, fist drops behind the hip, free arm up as a guard
				0.25,
				P({
					LowerTorso = { 0, 10, 0, 0, -0.9, 0.2 },
					UpperTorso = { -4, 26, 0 },
					Head = { 8, -12, 0 },
					RightUpperArm = { -35, 0, -18 },
					RightLowerArm = { 25, 0, 0 },
					LeftUpperArm = { 80, 0, 35 },
					LeftLowerArm = { 95, 0, 0 },
					RightUpperLeg = { 65, 0, 14 },
					RightLowerLeg = { -115, 0, 0 },
					RightFoot = { 50, 0, 0 },
					LeftUpperLeg = { 55, 0, -14 },
					LeftLowerLeg = { -112, 0, 0 },
					LeftFoot = { 50, 0, 0 },
				})
			),
			E( -- maximum coil: crouch as deep as the rig allows, whole body trembling-tight
				0.5,
				P({
					LowerTorso = { 0, 16, 0, 0, -1.25, 0.3 },
					UpperTorso = { 4, 36, 0 },
					Head = { 14, -20, 0 },
					RightUpperArm = { -55, 0, -22 },
					RightLowerArm = { 15, 0, 0 },
					LeftUpperArm = { 95, 0, 38 },
					LeftLowerArm = { 80, 0, 0 },
					RightUpperLeg = { 80, 0, 14 },
					RightLowerLeg = { -132, 0, 0 },
					RightFoot = { 58, 0, 0 },
					LeftUpperLeg = { 72, 0, -14 },
					LeftLowerLeg = { -130, 0, 0 },
					LeftFoot = { 58, 0, 0 },
				})
			),
			F( -- EXPLODE up: legs snap straight, torso uncoils, fist drives overhead
				0.62,
				P({
					LowerTorso = { 8, -12, 0, 0, 0.55, -0.3 },
					UpperTorso = { 18, -40, 0 },
					Head = { -30, 10, 0 },
					RightUpperArm = { 172, 0, -12 },
					RightLowerArm = { 0, 0, 0 },
					LeftUpperArm = { 20, 0, 50 },
					LeftLowerArm = { 60, 0, 0 },
					RightUpperLeg = { -8, 0, 10 },
					RightLowerLeg = { -10, 0, 0 },
					RightFoot = { 55, 0, 0 },
					LeftUpperLeg = { -14, 0, -10 },
					LeftLowerLeg = { -20, 0, 0 },
					LeftFoot = { 55, 0, 0 },
				}),
				"Impact"
			),
			E( -- apex: trailing leg tucks, fist still stretched to the sky
				0.9,
				P({
					LowerTorso = { 6, -8, 0, 0, 0.35, -0.2 },
					UpperTorso = { 14, -30, 0 },
					Head = { -26, 8, 0 },
					RightUpperArm = { 178, 0, -14 },
					RightLowerArm = { 0, 0, 0 },
					LeftUpperArm = { 30, 0, 60 },
					LeftLowerArm = { 70, 0, 0 },
					RightUpperLeg = { 40, 0, 10 },
					RightLowerLeg = { -85, 0, 0 },
					RightFoot = { 30, 0, 0 },
					LeftUpperLeg = { -22, 0, -10 },
					LeftLowerLeg = { -45, 0, 0 },
					LeftFoot = { 40, 0, 0 },
				})
			),
			E( -- descent: arms flare, legs reach for the ground
				1.2,
				P({
					LowerTorso = { 0, 0, 0, 0, 0.1, 0 },
					UpperTorso = { 8, -10, 0 },
					Head = { -10, 0, 0 },
					RightUpperArm = { 120, 0, -40 },
					RightLowerArm = { 30, 0, 0 },
					LeftUpperArm = { 60, 0, 55 },
					LeftLowerArm = { 30, 0, 0 },
					RightUpperLeg = { 22, 0, 12 },
					RightLowerLeg = { -45, 0, 0 },
					LeftUpperLeg = { -8, 0, -12 },
					LeftLowerLeg = { -30, 0, 0 },
				})
			),
			E( -- landing crouch
				1.4,
				P({
					LowerTorso = { 0, 0, 0, 0, -0.7, 0 },
					UpperTorso = { -20, 0, 0 },
					Head = { 14, 0, 0 },
					RightUpperArm = { 40, 0, -30 },
					RightLowerArm = { 70, 0, 0 },
					LeftUpperArm = { 40, 0, 30 },
					LeftLowerArm = { 70, 0, 0 },
					RightUpperLeg = { 60, 0, 10 },
					RightLowerLeg = { -105, 0, 0 },
					RightFoot = { 45, 0, 0 },
					LeftUpperLeg = { 60, 0, -10 },
					LeftLowerLeg = { -105, 0, 0 },
					LeftFoot = { 45, 0, 0 },
				})
			),
			E(1.7, STAND),
		},
	}
end

-- [[CLIPS:BEYOND_THE_LIMIT]]

-- ───────────── motion polish pass (owner: SMOOTHNESS) ─────────────
-- Re-times the base combat / reaction / dash / ability clips for flow without changing Length, marker names or
-- marker times. Per frame, Ease/Dir describe the curve from that keyframe to the NEXT one (CubicV2 per the docs;
-- the legacy Cubic style has a direction-reversal bug). Strikes accelerate into "Impact" (In), decelerate out of it
-- into an inserted overshoot frame (Out), settle with InOut, then recover with arms lagging the body (follow-through).
do
	local V2: Enum.PoseEasingStyle = (Enum.PoseEasingStyle :: any).CubicV2
		or Enum.PoseEasingStyle.Cubic
	local polishList = {
		"M1_1",
		"M1_2",
		"M1_3",
		"M1_4",
		"Uppercut",
		"Downslam",
		"DashF",
		"DashB",
		"DashL",
		"DashR",
		"Flinch",
		"Stagger",
	}
	local ARM =
		{ RightUpperArm = true, RightLowerArm = true, LeftUpperArm = true, LeftLowerArm = true }
	local function mix(a: PoseSpec, b: PoseSpec, t: number): PoseSpec
		local o: PoseSpec = {}
		for i = 1, 6 do
			local x, y = a[i] or 0, b[i] or 0
			o[i] = x + (y - x) * t
		end
		return o
	end
	local function blendPose(
		a: { [string]: PoseSpec },
		b: { [string]: PoseSpec },
		body: number,
		arm: number,
		head: number
	)
		local out: { [string]: PoseSpec } = {}
		for k, pa in a do
			local pb = b[k]
			if pb then
				local w = if ARM[k] then arm elseif k == "Head" then head else body
				out[k] = mix(pa, pb, w)
			else
				out[k] = pa
			end
		end
		return out
	end
	local function isRest(f: Frame): boolean
		local ut, ra = f.Pose.UpperTorso, f.Pose.RightUpperArm
		return ut ~= nil
			and ra ~= nil
			and math.abs((ut[1] or 0) + 6) < 3
			and math.abs((ra[1] or 0) - 28) < 6
	end
	for _, name in polishList do
		local def = DEFS[name]
		if def and not def.Looped and #def.Frames >= 3 then
			local src = def.Frames
			local out: { Frame } = {}
			local impactIdx = 0
			for i, f in src do
				if f.Marker == "Impact" and impactIdx == 0 then
					impactIdx = i
				end
			end
			for i, f in src do
				table.insert(out, f)
				local nxt = src[i + 1]
				if not nxt then
					break
				end
				local style = V2
				if impactIdx > 0 and i + 1 == impactIdx then
					f.Ease, f.Dir = style, Enum.PoseEasingDirection.In
				elseif i == impactIdx then
					f.Ease, f.Dir = style, Enum.PoseEasingDirection.Out
					-- overshoot: push slightly past the impact pose along the strike direction
					if nxt.T - f.T > 0.055 and i > 1 then
						local prev = src[i - 1]
						local os: { [string]: PoseSpec } = {}
						for k, p in f.Pose do
							local q = prev.Pose[k]
							if q then
								local o: PoseSpec = {}
								for j = 1, 6 do
									o[j] = (p[j] or 0) + 0.09 * ((p[j] or 0) - (q[j] or 0))
								end
								os[k] = o
							else
								os[k] = p
							end
						end
						table.insert(out, {
							T = f.T + math.min(0.045, (nxt.T - f.T) * 0.35),
							Pose = os,
							Ease = style,
							Dir = Enum.PoseEasingDirection.InOut,
						})
					end
				elseif i == 1 and impactIdx == 0 then
					f.Ease, f.Dir = style, Enum.PoseEasingDirection.Out
				else
					f.Ease, f.Dir = style, Enum.PoseEasingDirection.InOut
				end
				-- follow-through on the final recovery into the stance
				if i + 1 == #src and isRest(nxt) and nxt.T - f.T > 0.14 and i ~= impactIdx then
					f.Dir = Enum.PoseEasingDirection.Out
					table.insert(out, {
						T = f.T + (nxt.T - f.T) * 0.5,
						Pose = blendPose(f.Pose, nxt.Pose, 0.72, 0.4, 0.3),
						Ease = style,
						Dir = Enum.PoseEasingDirection.InOut,
					})
				elseif i + 1 == #src and isRest(nxt) and nxt.T - f.T > 0.14 then
					local last = out[#out]
					last.Dir = Enum.PoseEasingDirection.Out
					table.insert(out, {
						T = last.T + (nxt.T - last.T) * 0.5,
						Pose = blendPose(last.Pose, nxt.Pose, 0.72, 0.4, 0.3),
						Ease = style,
						Dir = Enum.PoseEasingDirection.InOut,
					})
				end
			end
			local lastF = out[#out]
			lastF.Ease, lastF.Dir = V2, Enum.PoseEasingDirection.InOut
			def.Frames = out
		end
	end
end

-- Per-streamer clip sets live in their own modules and are registered under "<streamerId>_<ClipName>".
-- The module receives this file's authoring helpers (it cannot see our locals) and returns { [ClipName]: Clip }.
local STREAMER_SETS: { [string]: any } = {
	caseoh = require("./CaseohClips"),
	joe = require("./JoeClips"),
}
for streamerId, build in STREAMER_SETS do
	for name, def in build({
		F = F,
		I = I,
		mk = mk,
		S = S,
		gait = gait,
		STAND = STAND,
		legSolve = legSolve,
		LIN = LIN,
		TAU = TAU,
		CUBIC = CUBIC,
		OUT = OUT,
		A4 = A4,
	}) do
		DEFS[streamerId .. "_" .. name] = def
	end
end

local KaiClips = require("./KaiClips")
for name, def in KaiClips({
	F = F,
	I = I,
	mk = mk,
	S = S,
	gait = gait,
	STAND = STAND,
	legSolve = legSolve,
	LIN = LIN,
	TAU = TAU,
	CUBIC = CUBIC,
	OUT = OUT,
	A4 = A4,
}) do
	DEFS["kai_cenat_" .. name] = def
end

local CuffemClips = require("./CuffemClips")
for name, def in CuffemClips({
	F = F,
	I = I,
	mk = mk,
	S = S,
	gait = gait,
	STAND = STAND,
	legSolve = legSolve,
	LIN = LIN,
	TAU = TAU,
	CUBIC = CUBIC,
	OUT = OUT,
	A4 = A4,
}) do
	DEFS["cuffem_" .. name] = def
end

Clips.Defs = DEFS

-- Resolves a generic clip name to the streamer's own version when one exists ("caseoh_M1_1"), else the shared one.
function Clips.ForStreamer(streamerId: unknown, name: string): string
	if type(streamerId) == "string" and streamerId ~= "" then
		local own = streamerId .. "_" .. name
		if DEFS[own] then
			return own
		end
	end
	return name
end

-- Smoothing pass ("Moon Animator style" curves): hand-keyed clips have few keyframes, so Roblox's per-pose
-- easing produces stop-and-go motion. Resample every sparse clip through monotone cubic (Fritsch-Carlson)
-- curves per channel at a dense frame rate: smooth, no overshoot ringing, holds stay held, keys and markers
-- are hit exactly. Clips that are already baked (dense) are left alone.
local function monotoneTangents(ts: { number }, vs: { number }): { number }
	local n = #ts
	local m: { number } = table.create(n, 0)
	if n < 2 then
		return m
	end
	local d: { number } = {}
	for i = 1, n - 1 do
		d[i] = (vs[i + 1] - vs[i]) / math.max(ts[i + 1] - ts[i], 1e-6)
	end
	m[1] = d[1]
	m[n] = d[n - 1]
	for i = 2, n - 1 do
		if d[i - 1] * d[i] <= 0 then
			m[i] = 0
		else
			m[i] = (d[i - 1] + d[i]) / 2
		end
	end
	for i = 1, n - 1 do
		if d[i] == 0 then
			m[i], m[i + 1] = 0, 0
		else
			local a, b = m[i] / d[i], m[i + 1] / d[i]
			local h = math.sqrt(a * a + b * b)
			if h > 3 then
				local k = 3 / h
				m[i], m[i + 1] = k * a * d[i], k * b * d[i]
			end
		end
	end
	return m
end

local function resample(def: Clip): Clip
	local frames = def.Frames
	if #frames < 2 or #frames >= 40 then
		return def
	end
	local ts: { number } = {}
	local partsSeen: { [string]: boolean } = {}
	for i, f in frames do
		ts[i] = f.T
		for part in f.Pose do
			partsSeen[part] = true
		end
	end
	-- per part/channel tangents
	local chan: { [string]: { vs: { { number } }, ms: { { number } } } } = {}
	for part in partsSeen do
		local vs: { { number } } = {}
		local ms: { { number } } = {}
		for c = 1, 6 do
			local col: { number } = {}
			for i, f in frames do
				local spec = f.Pose[part]
				col[i] = if spec then (spec[c] or 0) else 0
			end
			vs[c] = col
			ms[c] = monotoneTangents(ts, col)
		end
		chan[part] = { vs = vs, ms = ms }
	end
	local last = ts[#ts]
	local rate = if last <= 1.6 then 60 else 40
	local times: { number } = {}
	local seen: { [number]: boolean } = {}
	local function add(t: number)
		local k = math.floor(t * 1e4 + 0.5)
		if not seen[k] then
			seen[k] = true
			table.insert(times, k / 1e4)
		end
	end
	for _, t in ts do
		add(t)
	end
	for i = 0, math.floor(last * rate) do
		add(i / rate)
	end
	table.sort(times)
	local markers: { [number]: string } = {}
	for _, f in frames do
		if f.Marker then
			markers[math.floor(f.T * 1e4 + 0.5)] = f.Marker
		end
	end
	local out: { Frame } = {}
	local seg = 1
	for _, t in times do
		while seg < #ts - 1 and t > ts[seg + 1] do
			seg += 1
		end
		local t0, t1 = ts[seg], ts[seg + 1]
		local h = math.max(t1 - t0, 1e-6)
		local u = math.clamp((t - t0) / h, 0, 1)
		local u2, u3 = u * u, u * u * u
		local h00, h10, h01, h11 = 2 * u3 - 3 * u2 + 1, u3 - 2 * u2 + u, -2 * u3 + 3 * u2, u3 - u2
		local pose: { [string]: PoseSpec } = {}
		for part, ch in chan do
			local spec: PoseSpec = table.create(6, 0)
			for c = 1, 6 do
				local v0, v1 = ch.vs[c][seg], ch.vs[c][seg + 1]
				spec[c] = h00 * v0
					+ h10 * h * ch.ms[c][seg]
					+ h01 * v1
					+ h11 * h * ch.ms[c][seg + 1]
			end
			pose[part] = spec
		end
		table.insert(out, {
			T = t,
			Pose = pose,
			Ease = Enum.PoseEasingStyle.Linear,
			Dir = Enum.PoseEasingDirection.Out,
			Marker = markers[math.floor(t * 1e4 + 0.5)],
		})
	end
	return { Length = def.Length, Looped = def.Looped, Priority = def.Priority, Frames = out }
end
Clips.Resample = resample

local function buildSequence(name: string, def: Clip): KeyframeSequence
	local ks = Instance.new("KeyframeSequence")
	ks.Name = name
	ks.Loop = def.Looped == true
	ks.Priority = def.Priority or Enum.AnimationPriority.Action
	for _, frame in def.Frames do
		local kf = Instance.new("Keyframe")
		kf.Time = frame.T
		-- Build the nested pose tree: ancestors that are not animated get weight 0.
		local made: { [string]: Pose } = {}
		local function ensure(partName: string): Pose
			local existing = made[partName]
			if existing then
				return existing
			end
			local p = Instance.new("Pose")
			p.Name = partName
			local spec = frame.Pose[partName]
			if spec then
				p.CFrame = cf(spec)
				p.Weight = 1
				p.EasingStyle = frame.Ease or CUBIC
				p.EasingDirection = frame.Dir or OUT
			else
				p.Weight = 0
			end
			made[partName] = p
			local parentName = PARENT[partName]
			if parentName then
				p.Parent = ensure(parentName)
			else
				p.Parent = kf
			end
			return p
		end
		for partName in frame.Pose do
			ensure(partName)
		end
		if frame.Marker then
			local m = Instance.new("KeyframeMarker")
			m.Name = frame.Marker
			m.Parent = kf
		end
		kf.Parent = ks
	end
	return ks
end

local ids: { [string]: string } = {}

-- Returns an asset-style id usable in Animation.AnimationId on THIS client. Studio/local only.
function Clips.GetId(name: string): string?
	local cached = ids[name]
	if cached then
		return cached
	end
	local def = DEFS[name]
	if not def then
		return nil
	end
	local ks = buildSequence(name, resample(def))
	local ok, id = pcall(function()
		return KeyframeSequenceProvider:RegisterKeyframeSequence(ks)
	end)
	ks:Destroy()
	if not ok then
		warn("Clips.GetId failed for", name, id)
		return nil
	end
	ids[name] = id :: string
	return id :: string
end

return Clips
