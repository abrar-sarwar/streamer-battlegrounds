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
