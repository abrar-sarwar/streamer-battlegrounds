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
	local out: { [string]: PoseSpec } = {}
	for k, v in a do
		out[k] = v
	end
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

-- Raise the apple to the mouth, three bites (markers "Bite"), then a head-back chew and a deep breath.
local EAT_HAND_ON_HIP = { LeftUpperArm = { -8, 0, -32 }, LeftLowerArm = { 85, 0, 0 } }
local function eatPose(arm: number, head: number, torso: number, sway: number?)
	return merge(merge(STAND, EAT_HAND_ON_HIP), {
		RightUpperArm = { 62, 0, -10 },
		RightLowerArm = { arm, 0, 0 },
		Head = { head, 0, 0 },
		UpperTorso = { torso, 0, 0 },
		LowerTorso = { 0, sway or 0, 0 },
		RightUpperLeg = { -4, 0, 4 },
		LeftUpperLeg = { 6, 0, -4 },
	})
end
DEFS.AwakenEat = {
	Length = 2.6,
	Priority = A4,
	Frames = {
		F(0, STAND),
		F(0.35, eatPose(95, -6, -2)),
		F(0.8, eatPose(112, -24, -7, 4), "Bite"),
		F(1.05, eatPose(100, 6, 2, 0)), -- chew
		F(1.35, eatPose(114, -26, -8, -4), "Bite"),
		F(1.6, eatPose(100, 8, 3, 0)),
		F(1.9, eatPose(116, -28, -10, 4), "Bite"),
		F(2.15, eatPose(70, 14, 4, 0)),
		F(
			2.4,
			merge(STAND, {
				Head = { 24, 0, 0 },
				UpperTorso = { -10, 0, 0 },
				RightUpperArm = { -6, 0, 22 },
				LeftUpperArm = { -6, 0, -22 },
				RightLowerArm = { 25, 0, 0 },
				LeftLowerArm = { 25, 0, 0 },
			})
		),
		F(2.6, merge(STAND, { Head = { 12, 0, 0 }, UpperTorso = { -4, 0, 0 } })),
	},
}

-- Wide-legged crouch, fists clenched at the hips, whole body trembling harder every beat.
local CHARGE_LEGS = {
	LowerTorso = { 0, 0, 0, 0, -0.85, 0 },
	RightUpperLeg = { 58, 0, 14 },
	RightLowerLeg = { -112, 0, 0 },
	RightFoot = { 54, 0, 0 },
	LeftUpperLeg = { 58, 0, -14 },
	LeftLowerLeg = { -112, 0, 0 },
	LeftFoot = { 54, 0, 0 },
}
local function chargePose(torsoX: number, torsoY: number, shake: number, arm: number)
	return merge(CHARGE_LEGS, {
		LowerTorso = { 0, torsoY * 0.5, 0, shake * 0.05, -0.85 + shake * 0.04, 0 },
		UpperTorso = { torsoX, torsoY, shake * 0.6 },
		Head = { 6 - torsoX * 0.3, -torsoY, 0 },
		RightUpperArm = { -28, 0, 20 + arm },
		RightLowerArm = { 110, 0, 0 },
		LeftUpperArm = { -28, 0, -20 - arm },
		LeftLowerArm = { 110, 0, 0 },
	})
end
DEFS.AwakenCharge = {
	Length = 0.4,
	Looped = true,
	Priority = A4,
	Frames = {
		F(0, chargePose(20, 4, 3, 0)),
		F(0.07, chargePose(26, -5, -4, 8)),
		F(0.14, chargePose(18, 6, 4, -2)),
		F(0.21, chargePose(28, -6, -3, 10)),
		F(0.28, chargePose(19, 5, 3, 0)),
		F(0.34, chargePose(27, -4, -4, 8)),
		F(0.4, chargePose(20, 4, 3, 0)),
	},
}

-- Coil lower, then explode upward into a wide, chest-out stance with both arms flung open.
DEFS.AwakenRise = {
	Length = 1.2,
	Priority = A4,
	Frames = {
		F(0, chargePose(22, 0, 0, 0)),
		F(
			0.22,
			merge(CHARGE_LEGS, {
				LowerTorso = { 0, 0, 0, 0, -1.0, 0 },
				UpperTorso = { 32, 0, 0 },
				Head = { 0, 0, 0 },
				RightUpperArm = { -40, 0, 14 },
				RightLowerArm = { 120, 0, 0 },
				LeftUpperArm = { -40, 0, -14 },
				LeftLowerArm = { 120, 0, 0 },
			})
		),
		F(
			0.5,
			merge(STAND, {
				UpperTorso = { -22, 0, 0 },
				Head = { 26, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, 0.12, 0 },
				RightUpperArm = { 4, 0, 112 },
				LeftUpperArm = { 4, 0, -112 },
				RightLowerArm = { 6, 0, 0 },
				LeftLowerArm = { 6, 0, 0 },
				RightUpperLeg = { -6, 0, 10 },
				LeftUpperLeg = { -6, 0, -10 },
				RightFoot = { 20, 0, 0 },
				LeftFoot = { 20, 0, 0 },
			})
		),
		F(
			1.2,
			merge(STAND, {
				UpperTorso = { -16, 0, 0 },
				Head = { 22, 0, 0 },
				RightUpperArm = { 0, 0, 98 },
				LeftUpperArm = { 0, 0, -98 },
				RightLowerArm = { 8, 0, 0 },
				LeftLowerArm = { 8, 0, 0 },
				RightUpperLeg = { 0, 0, 8 },
				LeftUpperLeg = { 0, 0, -8 },
			})
		),
	},
}

-- Big open-armed laugh: head thrown back, chest heaving, knees bouncing.
local function laughPose(bob: number, torso: number, head: number, arm: number)
	return merge(STAND, {
		LowerTorso = { 0, 0, 0, 0, -0.05 - bob, 0 },
		UpperTorso = { torso, 0, 0 },
		Head = { head, 0, 0 },
		RightUpperArm = { 6, 0, 94 + arm },
		LeftUpperArm = { 6, 0, -94 - arm },
		RightLowerArm = { 18, 0, 0 },
		LeftLowerArm = { 18, 0, 0 },
		RightUpperLeg = { 12 + bob * 60, 0, 12 },
		RightLowerLeg = { -bob * 120, 0, 0 },
		RightFoot = { bob * 60, 0, 0 },
		LeftUpperLeg = { 12 + bob * 60, 0, -12 },
		LeftLowerLeg = { -bob * 120, 0, 0 },
		LeftFoot = { bob * 60, 0, 0 },
	})
end
DEFS.AwakenLaugh = {
	Length = 0.5,
	Looped = true,
	Priority = A4,
	Frames = {
		F(0, laughPose(0, -20, 30, 0)),
		F(0.125, laughPose(0.12, -10, 20, 8)),
		F(0.25, laughPose(0, -20, 30, 0)),
		F(0.375, laughPose(0.12, -10, 20, 8)),
		F(0.5, laughPose(0, -20, 30, 0)),
	},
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
DEFS.BlitzWindup = {
	Length = 0.3,
	Frames = {
		F(0, S()),
		F(
			0.2,
			S({ -- coil low like a sprinter in the blocks
				pF = 0.3,
				py = -0.95,
				hip = { -32, 0, 0 },
				R = { 0.95, 0, 10 },
				L = { -0.85, 0.04, 10, 15 },
				T = { -15, 0, 0 },
				H = { 26, 0, 0 },
				RA = { -70, 0, 8 },
				RAL = { 30, 0, 0 },
				LA = { 60, 0, 25 },
				LAL = { 40, 0, 0 },
			})
		),
		F(
			0.3,
			S({
				pF = 0.36,
				py = -1.02,
				hip = { -36, 0, 0 },
				R = { 1.0, 0, 10 },
				L = { -0.9, 0.04, 10, 15 },
				T = { -18, 0, 0 },
				H = { 28, 0, 0 },
				RA = { -75, 0, 8 },
				RAL = { 30, 0, 0 },
				LA = { 60, 0, 25 },
				LAL = { 40, 0, 0 },
			})
		),
	},
}
DEFS.BlitzRun = {
	Length = 0.3,
	Looped = true,
	Frames = gait({
		len = 0.3,
		n = 6,
		amp = 52,
		mid = 4,
		lift = 24,
		kStance = 20,
		kSwing = 105,
		kLoad = 22,
		lean = 36,
		bob = -0.15,
		hipYaw = 4,
		torsoLean = 6,
		armMid = -80,
		armSwing = 6,
		armOut = 8,
		elbowMid = 25,
		headPitch = 38,
		headLook = 0,
	}),
}
DEFS.BlitzPunchA = {
	Length = 0.2,
	Frames = {
		F(
			0,
			S({
				pF = 0.1,
				py = -0.5,
				hip = { -20, -8, 0 },
				R = { 0.9, 0.1, 8 },
				L = { -0.6, 0.12, 8 },
				T = { -12, -15, 0 },
				H = { 8, 30, 0 },
				RA = { 20, 0, 5 },
				RAL = { 90, 0, 0 },
				LA = { 50, 0, 15 },
				LAL = { 105, 0, 0 },
			})
		),
		F(
			0.06,
			S({ -- stepping punch
				pF = 0.7,
				py = -0.5,
				hip = { -14, 26, 0 },
				R = { 1.45, 0, 8 },
				L = { -0.4, 0.15, 8, 25 },
				T = { -14, 24, 0 },
				H = { 8, -48, 0 },
				RA = { 96, 0, -6 },
				RAL = { 0, 0, 0 },
				LA = { 50, 0, 15 },
				LAL = { 105, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.2,
			S({
				pF = 0.6,
				py = -0.46,
				hip = { -12, 20, 0 },
				R = { 1.4, 0, 8 },
				L = { -0.4, 0.15, 8, 25 },
				T = { -12, 18, 0 },
				H = { 8, -36, 0 },
				RA = { 80, 0, -6 },
				RAL = { 10, 0, 0 },
				LA = { 50, 0, 15 },
				LAL = { 105, 0, 0 },
			})
		),
	},
}
DEFS.BlitzPunchB = {
	Length = 0.2,
	Frames = {
		F(
			0,
			S({
				pF = 0.1,
				py = -0.5,
				hip = { -20, 8, 0 },
				R = { 0.6, 0.12, 8 },
				L = { -0.9, 0.1, 8 },
				T = { -12, 15, 0 },
				H = { 8, -30, 0 },
				LA = { 20, 0, -5 },
				LAL = { 90, 0, 0 },
				RA = { 50, 0, -15 },
				RAL = { 105, 0, 0 },
			})
		),
		F(
			0.06,
			S({
				pF = 0.7,
				py = -0.5,
				hip = { -14, -26, 0 },
				R = { -0.4, 0.15, 8, 25 },
				L = { 1.45, 0, 8 },
				T = { -14, -24, 0 },
				H = { 8, 48, 0 },
				LA = { 96, 0, 6 },
				LAL = { 0, 0, 0 },
				RA = { 50, 0, -15 },
				RAL = { 105, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.2,
			S({
				pF = 0.6,
				py = -0.46,
				hip = { -12, -20, 0 },
				R = { -0.4, 0.15, 8, 25 },
				L = { 1.4, 0, 8 },
				T = { -12, -18, 0 },
				H = { 8, 36, 0 },
				LA = { 80, 0, 6 },
				LAL = { 10, 0, 0 },
				RA = { 50, 0, -15 },
				RAL = { 105, 0, 0 },
			})
		),
	},
}
DEFS.BlitzKick = {
	Length = 0.55,
	Frames = {
		F(0, S()),
		F(
			0.08,
			S({ -- chamber: knee up, arms flared for the spin
				py = -0.5,
				hip = { 0, 0, 0 },
				L = { 0, 0, 8 },
				Rr = { 75, -115, 6 },
				T = { -10, 0, 0 },
				H = { 0, 0, 0 },
				RA = { 20, 0, 70 },
				RAL = { 0, 0, 0 },
				LA = { 20, 0, -70 },
				LAL = { 0, 0, 0 },
			})
		),
		F(
			0.16,
			S({
				py = -0.3,
				hip = { 0, 120, 0 },
				L = { 0, 0, 8 },
				Rr = { 86, -25, 6 },
				T = { 5, 0, 0 },
				H = { 0, 0, 0 },
				RA = { 20, 0, 70 },
				RAL = { 0, 0, 0 },
				LA = { 20, 0, -70 },
				LAL = { 0, 0, 0 },
			})
		),
		F(
			0.24,
			S({
				py = -0.25,
				hip = { 0, 240, 0 },
				L = { 0, 0, 8 },
				Rr = { 90, 0, 6 },
				T = { 5, 0, 0 },
				H = { 0, 0, 0 },
				RA = { 20, 0, 70 },
				RAL = { 0, 0, 0 },
				LA = { 20, 0, -70 },
				LAL = { 0, 0, 0 },
			})
		),
		F(
			0.32,
			S({
				py = -0.25,
				hip = { 0, 360, 0 },
				L = { 0, 0, 8 },
				Rr = { 94, 0, 6 },
				T = { 5, 0, 0 },
				H = { 0, 0, 0 },
				RA = { 20, 0, 70 },
				RAL = { 0, 0, 0 },
				LA = { 20, 0, -70 },
				LAL = { 0, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.4,
			S({
				py = -0.4,
				hip = { 0, 372, 0 },
				L = { 0, 0, 8 },
				Rr = { 60, -70, 6 },
				T = { 0, 0, 0 },
				RA = { 30, 0, 50 },
				LA = { 30, 0, -50 },
			})
		),
		F(0.55, S()),
	},
}

-- Primal Bark clips
DEFS.BarkLean = {
	Length = 0.3,
	Frames = {
		F(0, S()),
		F(
			0.2,
			S({ -- plant wide, hunch forward, arms flared back
				pF = 0.1,
				py = -0.55,
				hip = { 0, 0, 0 },
				R = { 0.75, 0, 14 },
				L = { -0.75, 0, 14 },
				T = { 18, 0, 0 },
				H = { 20, 0, 0 },
				RA = { -25, 0, 30 },
				RAL = { 20, 0, 0 },
				LA = { -25, 0, -30 },
				LAL = { 20, 0, 0 },
			})
		),
		F(
			0.3,
			S({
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
		),
	},
}
DEFS.BarkShout = {
	Length = 0.4,
	Frames = {
		F(
			0,
			S({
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
		),
		F(
			0.08,
			S({ -- chest out, rise on stomp, head thrown back
				pF = 0,
				py = -0.1,
				hip = { -6, 0, 0 },
				R = { 0.5, 0, 12 },
				L = { -0.5, 0, 12 },
				T = { -24, 0, 0 },
				H = { -30, 0, 0 },
				RA = { 35, 0, 48 },
				RAL = { 10, 0, 0 },
				LA = { 35, 0, -48 },
				LAL = { 10, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.2,
			S({
				py = -0.14,
				hip = { -5, 0, 0 },
				R = { 0.5, 0, 12 },
				L = { -0.5, 0, 12 },
				T = { -20, 0, 0 },
				H = { -26, 0, 0 },
				RA = { 32, 0, 50 },
				RAL = { 10, 0, 0 },
				LA = { 32, 0, -50 },
				LAL = { 10, 0, 0 },
			})
		),
		F(0.4, S()),
	},
}
DEFS.BarkFinal = {
	Length = 0.75,
	Frames = {
		F(
			0,
			S({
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
		),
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
			0.4,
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
		F(0.75, S()),
	},
}

DEFS.Block = {
	Length = 0.2,
	Looped = true,
	Priority = Enum.AnimationPriority.Action,
	Frames = {
		F(
			0,
			S({
				py = -0.5,
				pF = 0.05,
				hip = { 0, 6, 0 },
				R = { 0.55, 0, 10 },
				L = { -0.45, 0, 10 },
				T = { -10, 6, 0 },
				H = { 10, -12, 0 },
				RA = { 60, 0, -18 },
				RAL = { 115, 0, 0 },
				LA = { 60, 0, 18 },
				LAL = { 115, 0, 0 },
			})
		),
		F(
			0.2,
			S({
				py = -0.5,
				pF = 0.05,
				hip = { 0, 6, 0 },
				R = { 0.55, 0, 10 },
				L = { -0.45, 0, 10 },
				T = { -10, 6, 0 },
				H = { 10, -12, 0 },
				RA = { 60, 0, -18 },
				RAL = { 115, 0, 0 },
				LA = { 60, 0, 18 },
				LAL = { 115, 0, 0 },
			})
		),
	},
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
DEFS.FinalGoalDrop = {
	Length = 0.45,
	Priority = A4,
	Frames = {
		F(
			0,
			merge(STAND, {
				UpperTorso = { -8, 0, 0 },
				RightUpperArm = { 80, 0, 18 },
				RightLowerArm = { 30, 0, 0 },
				LeftUpperArm = { 80, 0, -18 },
				LeftLowerArm = { 30, 0, 0 },
				RightUpperLeg = { 8, 0, 0 },
				LeftUpperLeg = { -8, 0, 0 },
			})
		),
		F(
			0.2,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.35, 0 },
				UpperTorso = { -20, 0, 0 },
				Head = { 25, 0, 0 },
				RightUpperArm = { 25, 0, 14 },
				RightLowerArm = { 10, 0, 0 },
				LeftUpperArm = { 25, 0, -14 },
				LeftLowerArm = { 10, 0, 0 },
				RightUpperLeg = { 30, 0, 0 },
				RightLowerLeg = { -55, 0, 0 },
				LeftUpperLeg = { -20, 0, 0 },
				LeftLowerLeg = { -25, 0, 0 },
			})
		),
		F(
			0.45,
			merge(CROUCH_LEGS, {
				LowerTorso = { 0, 0, 0, 0, -0.75, 0 },
				UpperTorso = { -15, 0, 0 },
				Head = { 15, 0, 0 },
				RightUpperArm = { -35, 0, 35 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { -35, 0, -35 },
				LeftLowerArm = { 20, 0, 0 },
			})
		),
	},
}

-- Bicycle kick: body lies back to horizontal in the air, kicking leg snaps overhead. Marker "Impact" at the kick.
DEFS.FinalGoalKick = {
	Length = 0.85,
	Priority = A4,
	Frames = {
		F(
			0,
			merge(CROUCH_LEGS, {
				LowerTorso = { 0, 0, 0, 0, -0.75, 0 },
				RightUpperArm = { -35, 0, 35 },
				LeftUpperArm = { -35, 0, -35 },
			})
		),
		F(0.1, {
			LowerTorso = { 35, 0, 0, 0, 1.4, 0 },
			UpperTorso = { 10, 0, 0 },
			RightUpperArm = { 30, 0, 70 },
			LeftUpperArm = { 30, 0, -70 },
			RightUpperLeg = { 40, 0, 0 },
			RightLowerLeg = { -90, 0, 0 },
			LeftUpperLeg = { 15, 0, 0 },
			LeftLowerLeg = { -30, 0, 0 },
		}),
		F(0.2, {
			LowerTorso = { 78, 0, 0, 0, 2.6, 0 },
			UpperTorso = { 12, 0, 0 },
			Head = { 20, 0, 0 },
			RightUpperArm = { 15, 0, 85 },
			LeftUpperArm = { 15, 0, -85 },
			RightUpperLeg = { 80, 0, 0 },
			RightLowerLeg = { -130, 0, 0 },
			LeftUpperLeg = { 15, 0, 0 },
			LeftLowerLeg = { -40, 0, 0 },
		}, "Impact"),
		F(0.27, {
			LowerTorso = { 92, 0, 0, 0, 2.9, 0 },
			UpperTorso = { 12, 0, 0 },
			Head = { 20, 0, 0 },
			RightUpperArm = { 15, 0, 85 },
			LeftUpperArm = { 15, 0, -85 },
			RightUpperLeg = { 85, 0, 0 },
			RightLowerLeg = { 0, 0, 0 },
			RightFoot = { 20, 0, 0 },
			LeftUpperLeg = { -25, 0, 0 },
			LeftLowerLeg = { -55, 0, 0 },
		}),
		F(0.5, {
			LowerTorso = { 40, 0, 0, 0, 1.6, 0 },
			UpperTorso = { 6, 0, 0 },
			RightUpperArm = { 35, 0, 50 },
			LeftUpperArm = { 35, 0, -50 },
			RightUpperLeg = { 45, 0, 0 },
			RightLowerLeg = { -40, 0, 0 },
			LeftUpperLeg = { 10, 0, 0 },
			LeftLowerLeg = { -30, 0, 0 },
		}),
		F(
			0.64,
			merge(CROUCH_LEGS, {
				UpperTorso = { -12, 0, 0 },
				RightUpperArm = { 20, 0, 35 },
				LeftUpperArm = { 20, 0, -35 },
			})
		),
		F(0.85, STAND),
	},
}

-- [[CLIPS:FINAL_GOAL]]
-- BACKFLIP BREAKER: coiled counter stance (looped hold), then a full backflip with the legs leading into a kick.
DEFS.BackflipCounterStance = {
	Length = 0.5,
	Looped = true,
	Priority = A4,
	Frames = {
		F(
			0,
			merge(CROUCH_LEGS, {
				LowerTorso = { 0, 0, 0, 0, -0.8, 0 },
				UpperTorso = { -14, 0, 0 },
				Head = { 12, 0, 0 },
				RightUpperArm = { 55, 0, 25 },
				RightLowerArm = { 95, 0, 0 },
				LeftUpperArm = { 55, 0, -25 },
				LeftLowerArm = { 95, 0, 0 },
			})
		),
		F(
			0.25,
			merge(CROUCH_LEGS, {
				LowerTorso = { 0, 0, 0, 0, -0.9, 0 },
				UpperTorso = { -18, 0, 0 },
				Head = { 14, 0, 0 },
				RightUpperArm = { 60, 0, 28 },
				RightLowerArm = { 100, 0, 0 },
				LeftUpperArm = { 60, 0, -28 },
				LeftLowerArm = { 100, 0, 0 },
			})
		),
		F(
			0.5,
			merge(CROUCH_LEGS, {
				LowerTorso = { 0, 0, 0, 0, -0.8, 0 },
				UpperTorso = { -14, 0, 0 },
				Head = { 12, 0, 0 },
				RightUpperArm = { 55, 0, 25 },
				RightLowerArm = { 95, 0, 0 },
				LeftUpperArm = { 55, 0, -25 },
				LeftLowerArm = { 95, 0, 0 },
			})
		),
	},
}

-- Full 360 backflip; marker "Impact" when the leading leg snaps through the attacker.
DEFS.BackflipKick = {
	Length = 0.85,
	Priority = A4,
	Frames = {
		F(
			0,
			merge(CROUCH_LEGS, {
				LowerTorso = { 0, 0, 0, 0, -0.9, 0 },
				RightUpperArm = { 55, 0, 25 },
				LeftUpperArm = { 55, 0, -25 },
			})
		),
		F(0.1, {
			LowerTorso = { 40, 0, 0, 0, 1.6, 0 },
			RightUpperArm = { 150, 0, 15 },
			LeftUpperArm = { 150, 0, -15 },
			RightUpperLeg = { 10, 0, 0 },
			LeftUpperLeg = { 10, 0, 0 },
		}),
		F(0.2, {
			LowerTorso = { 105, 0, 0, 0, 3.4, 0 },
			UpperTorso = { 8, 0, 0 },
			RightUpperArm = { 160, 0, 20 },
			LeftUpperArm = { 160, 0, -20 },
			RightUpperLeg = { 20, 0, 0 },
			RightLowerLeg = { -20, 0, 0 },
			LeftUpperLeg = { 15, 0, 0 },
			LeftLowerLeg = { -30, 0, 0 },
		}, "Impact"),
		F(0.3, {
			LowerTorso = { 190, 0, 0, 0, 3.8, 0 },
			RightUpperArm = { 120, 0, 40 },
			LeftUpperArm = { 120, 0, -40 },
			RightUpperLeg = { 40, 0, 0 },
			RightLowerLeg = { -95, 0, 0 },
			LeftUpperLeg = { 60, 0, 0 },
			LeftLowerLeg = { -120, 0, 0 },
		}),
		F(0.42, {
			LowerTorso = { 275, 0, 0, 0, 3.0, 0 },
			RightUpperArm = { 90, 0, 45 },
			LeftUpperArm = { 90, 0, -45 },
			RightUpperLeg = { 70, 0, 0 },
			RightLowerLeg = { -110, 0, 0 },
			LeftUpperLeg = { 70, 0, 0 },
			LeftLowerLeg = { -110, 0, 0 },
		}),
		F(0.54, {
			LowerTorso = { 345, 0, 0, 0, 1.2, 0 },
			RightUpperArm = { 30, 0, 40 },
			LeftUpperArm = { 30, 0, -40 },
			RightUpperLeg = { 50, 0, 0 },
			RightLowerLeg = { -90, 0, 0 },
			LeftUpperLeg = { 50, 0, 0 },
			LeftLowerLeg = { -90, 0, 0 },
		}),
		F(
			0.66,
			merge(CROUCH_LEGS, {
				LowerTorso = { 360, 0, 0, 0, -0.8, 0 },
				RightUpperArm = { 20, 0, 40 },
				LeftUpperArm = { 20, 0, -40 },
			})
		),
		F(0.85, merge(STAND, { LowerTorso = { 360, 0, 0 } })),
	},
}

-- [[CLIPS:BACKFLIP_BREAKER]]
-- [[CLIPS:AWAKENING]]
-- Around the World / Reality Breaker (awakened, Action4)
local STRIDE_A = {
	LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
	RightUpperLeg = { 60, 0, 0 },
	RightLowerLeg = { -20, 0, 0 },
	LeftUpperLeg = { -40, 0, 0 },
	LeftLowerLeg = { -60, 0, 0 },
}
local STRIDE_B = {
	LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
	RightUpperLeg = { -40, 0, 0 },
	RightLowerLeg = { -60, 0, 0 },
	LeftUpperLeg = { 60, 0, 0 },
	LeftLowerLeg = { -20, 0, 0 },
}
local ORBIT_UPPER = {
	UpperTorso = { -25, 0, 12 },
	Head = { 15, 0, 0 },
	RightUpperArm = { 20, 0, 100 },
	RightLowerArm = { 10, 0, 0 },
	LeftUpperArm = { 160, 0, -30 },
	LeftLowerArm = { 5, 0, 0 },
}
DEFS.AtwWindup = {
	Length = 0.3,
	Priority = A4,
	Frames = {
		F(0, STAND),
		F(
			0.28,
			merge(CROUCH_LEGS, {
				UpperTorso = { -20, -25, 0 },
				RightUpperArm = { 40, 0, 40 },
				LeftUpperArm = { 40, 0, -40 },
				Head = { 12, 0, 0 },
			})
		),
	},
}
DEFS.AtwOrbit = {
	Length = 0.36,
	Looped = true,
	Priority = A4,
	Frames = {
		F(0, merge(ORBIT_UPPER, STRIDE_A)),
		F(0.18, merge(ORBIT_UPPER, STRIDE_B)),
		F(0.36, merge(ORBIT_UPPER, STRIDE_A)),
	},
}
DEFS.AtwStrike = {
	Length = 0.4,
	Priority = A4,
	Frames = {
		F(0, merge(STAND, STRIDE_A)),
		F(0.08, {
			LowerTorso = { 0, -25, 0, 0, -0.5, -0.4 },
			UpperTorso = { -15, 35, 0 },
			RightUpperLeg = { 75, 0, 0 },
			RightLowerLeg = { -35, 0, 0 },
			LeftUpperLeg = { -35, 0, 0 },
			LeftLowerLeg = { -45, 0, 0 },
			RightUpperArm = { 90, 0, 8 },
			RightLowerArm = { 0, 0, 0 },
			LeftUpperArm = { 20, 0, -50 },
		}, "Impact"),
		F(0.2, {
			LowerTorso = { 0, -25, 0, 0, -0.5, -0.4 },
			UpperTorso = { -15, 35, 0 },
			RightUpperLeg = { 75, 0, 0 },
			RightLowerLeg = { -35, 0, 0 },
			LeftUpperLeg = { -35, 0, 0 },
			LeftLowerLeg = { -45, 0, 0 },
			RightUpperArm = { 90, 0, 8 },
			LeftUpperArm = { 20, 0, -50 },
		}),
		F(0.4, STAND),
	},
}
DEFS.AtwSlam = {
	Length = 0.6,
	Priority = A4,
	Frames = {
		F(0, STAND),
		F(0.14, {
			LowerTorso = { 0, 0, 0, 0, -0.4, 0 },
			UpperTorso = { 25, 0, 0 },
			RightUpperLeg = { 30, 0, 22 },
			RightLowerLeg = { -50, 0, 0 },
			LeftUpperLeg = { 30, 0, -22 },
			LeftLowerLeg = { -50, 0, 0 },
			RightUpperArm = { 175, 0, 20 },
			RightLowerArm = { 0, 0, 0 },
			LeftUpperArm = { 40, 0, -45 },
			Head = { 10, 0, 0 },
		}),
		F(0.26, {
			LowerTorso = { 0, 0, 0, 0, -0.8, -0.3 },
			UpperTorso = { -45, 0, 0 },
			RightUpperLeg = { 70, 0, 22 },
			RightLowerLeg = { -90, 0, 0 },
			LeftUpperLeg = { 70, 0, -22 },
			LeftLowerLeg = { -90, 0, 0 },
			RightUpperArm = { 20, 0, 10 },
			RightLowerArm = { 0, 0, 0 },
			LeftUpperArm = { 40, 0, -45 },
			Head = { 20, 0, 0 },
		}, "Impact"),
		F(0.45, {
			LowerTorso = { 0, 0, 0, 0, -0.8, -0.3 },
			UpperTorso = { -45, 0, 0 },
			RightUpperLeg = { 70, 0, 22 },
			RightLowerLeg = { -90, 0, 0 },
			LeftUpperLeg = { 70, 0, -22 },
			LeftLowerLeg = { -90, 0, 0 },
			RightUpperArm = { 20, 0, 10 },
			LeftUpperArm = { 40, 0, -45 },
		}),
		F(0.6, STAND),
	},
}
DEFS.AtwLaunch = {
	Length = 0.65,
	Priority = A4,
	Frames = {
		F(0, STAND),
		F(
			0.12,
			merge(CROUCH_LEGS, {
				UpperTorso = { -20, 0, 0 },
				RightUpperArm = { 10, 0, 30 },
				LeftUpperArm = { 10, 0, -30 },
			})
		),
		F(0.24, {
			LowerTorso = { 0, 0, 0, 0, 0.9, 0 },
			UpperTorso = { 15, 0, 0 },
			RightUpperLeg = { 5, 0, 8 },
			RightLowerLeg = { -10, 0, 0 },
			LeftUpperLeg = { 5, 0, -8 },
			LeftLowerLeg = { -10, 0, 0 },
			RightUpperArm = { 170, 0, 10 },
			LeftUpperArm = { 150, 0, -30 },
			Head = { 25, 0, 0 },
		}, "Impact"),
		F(0.45, {
			LowerTorso = { 0, 0, 0, 0, 0.5, 0 },
			UpperTorso = { 10, 0, 0 },
			RightUpperLeg = { 70, 0, 0 },
			RightLowerLeg = { -80, 0, 0 },
			LeftUpperLeg = { 50, 0, 0 },
			LeftLowerLeg = { -70, 0, 0 },
			RightUpperArm = { 120, 0, 60 },
			LeftUpperArm = { 120, 0, -60 },
		}),
		F(0.65, STAND),
	},
}
-- [[CLIPS:AROUND_THE_WORLD]]
DEFS.RbCharge = {
	Length = 0.55,
	Priority = A4,
	Frames = {
		F(0, STAND),
		F(0.18, {
			LowerTorso = { 0, 0, 0, 0, -0.7, 0 },
			UpperTorso = { -10, 40, 0 },
			RightUpperLeg = { 35, 0, 35 },
			RightLowerLeg = { -75, 0, 0 },
			LeftUpperLeg = { 35, 0, -35 },
			LeftLowerLeg = { -75, 0, 0 },
			RightUpperArm = { -70, 0, 50 },
			RightLowerArm = { 100, 0, 0 },
			LeftUpperArm = { 80, 0, -20 },
			LeftLowerArm = { 40, 0, 0 },
			Head = { 10, -25, 0 },
		}),
		F(0.55, {
			LowerTorso = { 0, 0, 0, 0, -0.9, 0.2 },
			UpperTorso = { 5, 70, 0 },
			RightUpperLeg = { 30, 0, 38 },
			RightLowerLeg = { -80, 0, 0 },
			LeftUpperLeg = { 30, 0, -38 },
			LeftLowerLeg = { -80, 0, 0 },
			RightUpperArm = { -100, 0, 40 },
			RightLowerArm = { 90, 0, 0 },
			LeftUpperArm = { 90, 0, -10 },
			LeftLowerArm = { 20, 0, 0 },
			Head = { 8, -50, 0 },
		}),
	},
}
DEFS.RbBreak = {
	Length = 0.65,
	Priority = A4,
	Frames = {
		F(0, {
			LowerTorso = { 0, 0, 0, 0, -0.9, 0.2 },
			UpperTorso = { 5, 70, 0 },
			RightUpperLeg = { 30, 0, 38 },
			RightLowerLeg = { -80, 0, 0 },
			LeftUpperLeg = { 30, 0, -38 },
			LeftLowerLeg = { -80, 0, 0 },
			RightUpperArm = { -100, 0, 40 },
			RightLowerArm = { 90, 0, 0 },
			LeftUpperArm = { 90, 0, -10 },
		}),
		F(0.08, {
			LowerTorso = { 0, -20, 0, 0, -0.6, -1.2 },
			UpperTorso = { -20, -30, 0 },
			RightUpperLeg = { 80, 0, 10 },
			RightLowerLeg = { -30, 0, 0 },
			LeftUpperLeg = { -35, 0, -12 },
			LeftLowerLeg = { -30, 0, 0 },
			RightUpperArm = { 95, 0, 5 },
			RightLowerArm = { 0, 0, 0 },
			LeftUpperArm = { -20, 0, -60 },
			Head = { 10, 20, 0 },
		}, "Impact"),
		F(0.35, {
			LowerTorso = { 0, -20, 0, 0, -0.6, -1.2 },
			UpperTorso = { -20, -30, 0 },
			RightUpperLeg = { 80, 0, 10 },
			RightLowerLeg = { -30, 0, 0 },
			LeftUpperLeg = { -35, 0, -12 },
			LeftLowerLeg = { -30, 0, 0 },
			RightUpperArm = { 95, 0, 5 },
			LeftUpperArm = { -20, 0, -60 },
		}),
		F(0.65, STAND),
	},
}
-- [[CLIPS:REALITY_BREAKER]]
-- WORLD CUP: telegraph (hold 0.6s, cocked back kick), then the kick.
local WC_COCK = merge(STAND, {
	LowerTorso = { 0, 0, 0, 0, -0.5, 0.2 },
	UpperTorso = { 10, 0, 0 },
	Head = { -8, 0, 0 },
	RightUpperArm = { 25, 0, -40 },
	RightLowerArm = { 20, 0, 0 },
	LeftUpperArm = { 25, 0, 40 },
	LeftLowerArm = { 20, 0, 0 },
	RightUpperLeg = { -45, 0, 0 },
	RightLowerLeg = { -105, 0, 0 },
	RightFoot = { 40, 0, 0 },
	LeftUpperLeg = { 35, 0, 0 },
	LeftLowerLeg = { -70, 0, 0 },
	LeftFoot = { 35, 0, 0 },
})
DEFS.WorldCupWindup = {
	Length = 0.6,
	Priority = A4,
	Frames = {
		F(0, STAND),
		F(0.25, WC_COCK),
		F(
			0.45,
			merge(WC_COCK, {
				UpperTorso = { 16, 0, 0 },
				RightUpperLeg = { -62, 0, 0 },
				RightLowerLeg = { -115, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, -0.55, 0.3 },
			})
		),
		F(
			0.6,
			merge(WC_COCK, {
				UpperTorso = { 18, 0, 0 },
				RightUpperLeg = { -66, 0, 0 },
				RightLowerLeg = { -118, 0, 0 },
				LowerTorso = { 0, 0, 0, 0, -0.55, 0.3 },
			})
		),
	},
}
DEFS.WorldCupKick = {
	Length = 0.75,
	Priority = A4,
	Frames = {
		F(
			0,
			merge(WC_COCK, {
				UpperTorso = { 18, 0, 0 },
				RightUpperLeg = { -66, 0, 0 },
				RightLowerLeg = { -118, 0, 0 },
			})
		),
		F(
			0.1,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.35, -0.5 },
				UpperTorso = { -6, -15, 0 },
				RightUpperArm = { -30, 0, -55 },
				RightLowerArm = { 15, 0, 0 },
				LeftUpperArm = { 40, 0, 30 },
				LeftLowerArm = { 20, 0, 0 },
				RightUpperLeg = { 105, 0, 0 },
				RightLowerLeg = { -8, 0, 0 },
				RightFoot = { -25, 0, 0 },
				LeftUpperLeg = { 20, 0, 0 },
				LeftLowerLeg = { -45, 0, 0 },
				LeftFoot = { 25, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.3,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.3, -0.55 },
				UpperTorso = { 8, -10, 0 },
				RightUpperArm = { -25, 0, -60 },
				RightUpperLeg = { 118, 0, 0 },
				RightLowerLeg = { -5, 0, 0 },
				RightFoot = { -30, 0, 0 },
				LeftUpperLeg = { 15, 0, 0 },
				LeftLowerLeg = { -40, 0, 0 },
				LeftFoot = { 25, 0, 0 },
				LeftUpperArm = { 40, 0, 30 },
			})
		),
		F(
			0.55,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.2, -0.2 },
				RightUpperLeg = { 50, 0, 0 },
				RightLowerLeg = { -40, 0, 0 },
				LeftUpperLeg = { 20, 0, 0 },
				LeftLowerLeg = { -40, 0, 0 },
			})
		),
		F(0.75, STAND),
	},
}

-- [[CLIPS:WORLD_CUP]]
-- BEYOND THE LIMIT: freedom stance windup, dash, grab, jab flurry, rising uppercut.
local BTL_STANCE = merge(STAND, {
	LowerTorso = { 0, 0, 0, 0, -0.6, 0.3 },
	UpperTorso = { -12, 0, 0 },
	RightUpperArm = { 40, 0, -35 },
	RightLowerArm = { 100, 0, 0 },
	LeftUpperArm = { 40, 0, 35 },
	LeftLowerArm = { 100, 0, 0 },
	RightUpperLeg = { 40, 0, 0 },
	RightLowerLeg = { -80, 0, 0 },
	RightFoot = { 40, 0, 0 },
	LeftUpperLeg = { -20, 0, 0 },
	LeftLowerLeg = { -55, 0, 0 },
	LeftFoot = { 20, 0, 0 },
})
DEFS.BtlWindup = {
	Length = 0.3,
	Priority = A4,
	Frames = {
		F(0, STAND),
		F(0.2, BTL_STANCE),
		F(
			0.3,
			merge(
				BTL_STANCE,
				{ LowerTorso = { 0, 0, 0, 0, -0.75, 0.4 }, UpperTorso = { -20, 0, 0 } }
			)
		),
	},
}
DEFS.BtlDash = {
	Length = 0.3,
	Looped = true,
	Priority = A4,
	Frames = {
		F(
			0,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
				UpperTorso = { -38, 0, 0 },
				Head = { 25, 0, 0 },
				RightUpperArm = { -50, 0, -10 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { -50, 0, 10 },
				LeftLowerArm = { 20, 0, 0 },
				RightUpperLeg = { 70, 0, 0 },
				RightLowerLeg = { -45, 0, 0 },
				LeftUpperLeg = { -50, 0, 0 },
				LeftLowerLeg = { -80, 0, 0 },
				LeftFoot = { 20, 0, 0 },
			})
		),
		F(
			0.15,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
				UpperTorso = { -38, 0, 0 },
				Head = { 25, 0, 0 },
				RightUpperArm = { -50, 0, -10 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { -50, 0, 10 },
				LeftLowerArm = { 20, 0, 0 },
				RightUpperLeg = { -50, 0, 0 },
				RightLowerLeg = { -80, 0, 0 },
				RightFoot = { 20, 0, 0 },
				LeftUpperLeg = { 70, 0, 0 },
				LeftLowerLeg = { -45, 0, 0 },
			})
		),
		F(
			0.3,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
				UpperTorso = { -38, 0, 0 },
				Head = { 25, 0, 0 },
				RightUpperArm = { -50, 0, -10 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { -50, 0, 10 },
				LeftLowerArm = { 20, 0, 0 },
				RightUpperLeg = { 70, 0, 0 },
				RightLowerLeg = { -45, 0, 0 },
				LeftUpperLeg = { -50, 0, 0 },
				LeftLowerLeg = { -80, 0, 0 },
				LeftFoot = { 20, 0, 0 },
			})
		),
	},
}
DEFS.BtlGrab = {
	Length = 0.4,
	Priority = A4,
	Frames = {
		F(
			0,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
				UpperTorso = { -30, 0, 0 },
				RightUpperLeg = { 60, 0, 0 },
				RightLowerLeg = { -40, 0, 0 },
				LeftUpperLeg = { -40, 0, 0 },
				LeftLowerLeg = { -70, 0, 0 },
			})
		),
		F(
			0.1,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.5, -0.5 },
				UpperTorso = { -22, 15, 0 },
				Head = { 15, 0, 0 },
				RightUpperArm = { 95, 0, -20 },
				RightLowerArm = { 5, 0, 0 },
				LeftUpperArm = { 95, 0, 20 },
				LeftLowerArm = { 5, 0, 0 },
				RightUpperLeg = { 45, 0, 0 },
				RightLowerLeg = { -70, 0, 0 },
				RightFoot = { 30, 0, 0 },
				LeftUpperLeg = { -30, 0, 0 },
				LeftLowerLeg = { -30, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.4,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.5, -0.5 },
				UpperTorso = { -22, 15, 0 },
				RightUpperArm = { 85, 0, -15 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { 85, 0, 15 },
				LeftLowerArm = { 20, 0, 0 },
				RightUpperLeg = { 45, 0, 0 },
				RightLowerLeg = { -70, 0, 0 },
				RightFoot = { 30, 0, 0 },
				LeftUpperLeg = { -30, 0, 0 },
				LeftLowerLeg = { -30, 0, 0 },
			})
		),
	},
}
-- Flurry: wide planted stance, six alternating jabs (right/left) 0.075s apart, torso twisting each time.
local function btlJab(right: boolean): { [string]: PoseSpec }
	local s = if right then 1 else -1
	return merge(STAND, {
		LowerTorso = { 0, 0, 0, 0, -0.55, -0.35 },
		UpperTorso = { -18, -22 * s, 0 },
		Head = { 14, 0, 0 },
		RightUpperArm = if right then { 92, 0, -8 } else { 50, 0, -30 },
		RightLowerArm = if right then { 0, 0, 0 } else { 115, 0, 0 },
		LeftUpperArm = if right then { 50, 0, 30 } else { 92, 0, 8 },
		LeftLowerArm = if right then { 115, 0, 0 } else { 0, 0, 0 },
		RightUpperLeg = { 55, 0, 6 },
		RightLowerLeg = { -85, 0, 0 },
		RightFoot = { 30, 0, 0 },
		LeftUpperLeg = { -25, 0, -6 },
		LeftLowerLeg = { -60, 0, 0 },
		LeftFoot = { 20, 0, 0 },
	})
end
DEFS.BtlFlurry = {
	Length = 0.62,
	Priority = A4,
	Frames = {
		F(0, btlJab(false)),
		F(0.04, btlJab(true), "Impact"),
		F(0.115, btlJab(false), "Impact"),
		F(0.19, btlJab(true), "Impact"),
		F(0.265, btlJab(false), "Impact"),
		F(0.34, btlJab(true), "Impact"),
		F(0.415, btlJab(false), "Impact"),
		F(0.62, btlJab(false)),
	},
}
DEFS.BtlUppercut = {
	Length = 0.75,
	Priority = A4,
	Frames = {
		F(0, btlJab(false)),
		F(
			0.3,
			merge(STAND, { -- deep coil, fist dropped low
				LowerTorso = { 0, 0, 0, 0, -1.0, 0.2 },
				UpperTorso = { -10, 28, 0 },
				Head = { 5, 0, 0 },
				RightUpperArm = { -30, 0, -15 },
				RightLowerArm = { 20, 0, 0 },
				LeftUpperArm = { 50, 0, 30 },
				LeftLowerArm = { 100, 0, 0 },
				RightUpperLeg = { 70, 0, 0 },
				RightLowerLeg = { -125, 0, 0 },
				RightFoot = { 55, 0, 0 },
				LeftUpperLeg = { 40, 0, 0 },
				LeftLowerLeg = { -110, 0, 0 },
				LeftFoot = { 55, 0, 0 },
			})
		),
		F(
			0.42,
			merge(STAND, { -- launch: body stretched up, uppercut high, legs tucked
				LowerTorso = { 0, 0, 0, 0, 0.8, -0.3 },
				UpperTorso = { 12, -30, 0 },
				Head = { -25, 0, 0 },
				RightUpperArm = { 175, 0, -10 },
				RightLowerArm = { 0, 0, 0 },
				LeftUpperArm = { 40, 0, 40 },
				LeftLowerArm = { 70, 0, 0 },
				RightUpperLeg = { 35, 0, 0 },
				RightLowerLeg = { -90, 0, 0 },
				RightFoot = { 20, 0, 0 },
				LeftUpperLeg = { -15, 0, 0 },
				LeftLowerLeg = { -30, 0, 0 },
			}),
			"Impact"
		),
		F(
			0.58,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, 0.6, -0.2 },
				UpperTorso = { 10, -25, 0 },
				Head = { -20, 0, 0 },
				RightUpperArm = { 170, 0, -15 },
				LeftUpperArm = { 40, 0, 45 },
				LeftLowerArm = { 60, 0, 0 },
				RightUpperLeg = { 30, 0, 0 },
				RightLowerLeg = { -70, 0, 0 },
				LeftUpperLeg = { -10, 0, 0 },
				LeftLowerLeg = { -25, 0, 0 },
			})
		),
		F(
			0.75,
			merge(STAND, {
				LowerTorso = { 0, 0, 0, 0, -0.3, 0 },
				RightUpperLeg = { 30, 0, 0 },
				RightLowerLeg = { -50, 0, 0 },
			})
		),
	},
}

-- [[CLIPS:BEYOND_THE_LIMIT]]

Clips.Defs = DEFS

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
	local ks = buildSequence(name, def)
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
