--!strict
-- CaseOh awakening: "THE 2011 JUPITER INCIDENT" (7.5 s). Client presentation only; the server owns invulnerability,
-- freeze and the shockwave damage. Driven by Fx "Awaken"(model, duration) / "AwakenEnd"(model) for models whose
-- StreamerId == "caseoh". Fictional meme lore, never presented as a real mission.
--
--   all clients within 150 studs: body clips, emergency light + sparks, ghost Jupiter/ship frames around him,
--       shockwave / dust / debris / ground cracks at PopTime, distance-based audio
--   all clients within 120 studs: the astronaut outfit materializes (scan + assemble) and stays until AwakenEnd,
--       with a subtle pulsing red emergency light
--   the activating player only: the full vision (Lib/CaseohVision: camera, overlay, muffle, corridor, title)
--
-- Every awakening is one Run (keyed by model), so two simultaneous awakenings never share state; only the LOCAL
-- player's own run can take the camera. The outfit is a separate Look (also keyed by model) that outlives the run.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared:WaitForChild("Animation"):WaitForChild("Clips") :: ModuleScript) :: any
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Audio =
	require(Shared:WaitForChild("Cosmetics"):WaitForChild("CaseohAudio") :: ModuleScript) :: any
local ImpactFrame =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("caseoh")
local Vision =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("CaseohVision") :: ModuleScript) :: any
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local rng = Random.new()

local STREAMER = "caseoh"
local CFG = Config.CaseOh.Awakening
local PH: { number } = CFG.Phases -- {1.0, 2.5, 4.5, 6.0, 7.5}
local POP: number = CFG.PopTime
local BLAST_R: number = CFG.BlastRadius
local NEAR = 150 -- beyond this nothing is built
local OUTFIT_DIST = 120
local DEFAULT_DURATION: number = CFG.TransformTime

local RGB = Color3.fromRGB
local V3 = Vector3.new
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"

type Event = { T: number, Fn: () -> (), Done: boolean }
type Rock = { Part: Part, Vel: Vector3, Born: number }
type Run = {
	Model: Model,
	Root: BasePart,
	Hum: Humanoid,
	IsLocal: boolean,
	T0: number,
	Duration: number,
	Dead: boolean,
	Cleanups: { () -> () },
	Events: { Event },
	Folder: Folder,
	GroundY: number,
	Tracks: { [string]: AnimationTrack },
	Snd: { [string]: { Sound: Sound, Base: number } },
	V: any?,
	CamName: string,
	CamBound: boolean,
	Light: PointLight?,
	Sparks: ParticleEmitter?,
	Ghosts: { Part },
	Rocks: { Rock },
	Reduced: boolean,
}
type PieceOpts = { Shape: Enum.PartType?, Tr: number?, Retract: boolean?, GlassOut: boolean? }
type Piece = {
	Part: Part,
	Start: number,
	Final: Color3,
	Mat: Enum.Material,
	Tr: number,
	Retract: boolean,
	GlassOut: boolean,
	Settled: boolean,
	Gui: SurfaceGui?,
}
type Look = {
	Model: Model,
	Root: BasePart,
	Folder: Folder,
	Pieces: { Piece },
	Born: number,
	Dead: boolean,
	Cleanups: { () -> () },
	Retract: number?,
	Light: PointLight?,
	Beacon: Part?,
	Scan: Part?,
	Sparks: ParticleEmitter?,
	SawAwakened: boolean,
	Reduced: boolean,
}

local runs: { [Model]: Run } = {}
local looks: { [Model]: Look } = {}
local camOwner: Run? = nil
local serial = 0

-- ───────────── helpers ─────────────
local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end
local function seg(t: number, a: number, b: number): number
	return clamp01((t - a) / (b - a))
end
local function smooth(x: number): number
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end
local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function reducedFlashing(): boolean
	return Config.CaseOh.ReducedFlashing == true or player:GetAttribute("ReducedFlashing") == true
end
local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end

local function logFail(where: string, err: unknown)
	warn("[CaseohAwakening]", where, err)
	player:SetAttribute("AwakeningErr", string.format("caseoh %s: %s", where, tostring(err)))
end

local function bodyPart(model: Model, name: string): BasePart?
	local p = model:FindFirstChild(name)
	if p and p:IsA("BasePart") then
		return p
	end
	return nil
end

local function viewerDistance(pos: Vector3): number
	local char = player.Character
	local r = char and char:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return (pos - r.Position).Magnitude
	end
	local cam = Workspace.CurrentCamera
	if cam then
		return (pos - cam.CFrame.Position).Magnitude
	end
	return 0
end

local function groundBelow(model: Model, root: BasePart): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -14, 0), params)
	if hit then
		return hit.Position.Y
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local drop = if hum then hum.HipHeight + root.Size.Y * 0.5 else 3
	return root.Position.Y - drop
end

local function newPart(
	parent: Instance,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function addCleanup(run: Run, fn: () -> ())
	table.insert(run.Cleanups, fn)
end

local function schedule(run: Run, t: number, fn: () -> ())
	table.insert(run.Events, { T = t, Fn = fn, Done = false })
end

-- ───────────── sound (registry only) ─────────────
local function makeSound(
	parent: Instance,
	name: string,
	volMul: number,
	pitchMul: number,
	looped: boolean
): (Sound?, number)
	local e = Audio[name]
	if not e or e.Id == "" then
		return nil, 0
	end
	local s = Instance.new("Sound")
	s.SoundId = e.Id
	s.Volume = e.Volume * volMul
	s.PlaybackSpeed = e.Pitch * pitchMul
	s.Looped = looped
	s.RollOffMode = Enum.RollOffMode.LinearSquare
	s.RollOffMinDistance = 14
	s.RollOffMaxDistance = NEAR
	s.Parent = parent
	SoundKit.Apply(s, "caseoh", name, volMul)
	s:Play()
	return s, e.Volume
end

local function soundParent(run: Run): Instance
	return if run.IsLocal then SoundService else run.Root
end

local function stopAllSounds(run: Run)
	for k, entry in run.Snd do
		pcall(function()
			entry.Sound:Destroy()
		end)
		run.Snd[k] = nil
	end
end

local function startLoop(run: Run, name: string)
	local s, base = makeSound(soundParent(run), name, 0, 1, true)
	if s then
		run.Snd[name] = { Sound = s, Base = base }
	end
end

local function oneShot(run: Run, name: string, volMul: number, pitchMul: number)
	local s = makeSound(soundParent(run), name, volMul, pitchMul, false)
	if s then
		Debris:AddItem(s, 6)
	end
end

local function updateSounds(run: Run, t: number)
	local local_ = run.IsLocal
	local on = t < POP
	local rumble = if on then seg(t, 0, 1.0) else 0
	local static = 0
	if on and t >= PH[1] then
		static = if t < PH[2]
			then 0.5
			elseif t < PH[3] then 0.25
			else lerp(0.5, 1.2, seg(t, PH[3], PH[4]))
	end
	local alarm = 0
	if on and t >= 1.2 then
		alarm = if t < PH[2] then 1 elseif t < PH[3] then 0.4 else 0.5
		local beep = math.sin(t * 9) > 0
		alarm *= if beep then 1 else (if run.Reduced then 0.6 else 0.2)
	end
	local breath = 0
	if t >= PH[2] and t < PH[3] + 0.1 then
		breath = 1 - seg(t, PH[3], PH[3] + 0.1)
	end
	local f: { [string]: number } = {
		AwakenRumble = rumble * (if local_ then 1 else 0.8),
		RadioStatic = static * (if local_ then 1 else 0.45),
		Alarm = alarm * (if local_ then 1 else 0.5),
		Breathing = breath * (if local_ then 1 else 0),
	}
	for name, entry in run.Snd do
		local mult = f[name]
		if mult then
			entry.Sound.Volume = entry.Base * mult
		end
	end
end

-- ───────────── animation ─────────────
local function getTrack(run: Run, base: string): AnimationTrack?
	local name = Clips.ForStreamer(STREAMER, base)
	if name ~= STREAMER .. "_" .. base then
		return nil -- his own clip is missing (still being authored): tolerate it
	end
	local existing = run.Tracks[name]
	if existing then
		return existing
	end
	local id = Clips.GetId(name)
	if not id then
		return nil
	end
	local animator: Animator = run.Hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	if not animator.Parent then
		animator.Parent = run.Hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local track = animator:LoadAnimation(anim)
	anim:Destroy()
	local def = Clips.Defs[name]
	track.Priority = (def and def.Priority) or Enum.AnimationPriority.Action4
	track.Looped = def ~= nil and def.Looped == true
	run.Tracks[name] = track
	return track
end

local function playClip(run: Run, base: string, fade: number)
	local ok, err = pcall(function()
		local tr = getTrack(run, base)
		if tr then
			tr:Play(fade)
		end
	end)
	if not ok then
		logFail("clip " .. base, err)
	end
end

local function stopClip(run: Run, base: string, fade: number)
	local tr = run.Tracks[STREAMER .. "_" .. base]
	if tr and tr.IsPlaying then
		tr:Stop(fade)
	end
end

-- ───────────── astronaut outfit (Look) ─────────────
local SCAN_COLOR = RGB(120, 230, 255)
local SUIT = RGB(226, 229, 233)
local SUIT_SHADE = RGB(170, 174, 182)
local GLOVE = RGB(52, 54, 62)
local ORANGE = RGB(240, 120, 30)
local NAVY = RGB(30, 60, 110)

local function destroyLook(look: Look?)
	if not look or look.Dead then
		return
	end
	look.Dead = true
	if looks[look.Model] == look then
		looks[look.Model] = nil
	end
	for i = #look.Cleanups, 1, -1 do
		pcall(look.Cleanups[i])
	end
	table.clear(look.Cleanups)
	pcall(function()
		look.Folder:Destroy()
	end)
end

local function addPiece(
	look: Look,
	bodyName: string,
	size: Vector3,
	off: CFrame,
	color: Color3,
	material: Enum.Material,
	start: number,
	opts: {
		Shape: Enum.PartType?,
		Tr: number?,
		Retract: boolean?,
		GlassOut: boolean?,
	}?
): Part?
	local bp = bodyPart(look.Model, bodyName)
	if not bp then
		return nil
	end
	local o: PieceOpts = opts or {}
	local p = newPart(look.Folder, size, SCAN_COLOR, Enum.Material.Neon, o.Shape)
	p.Anchored = false
	p.Transparency = 1
	p.CFrame = bp.CFrame * off
	local w = Instance.new("WeldConstraint")
	w.Part0 = bp
	w.Part1 = p
	w.Parent = p
	table.insert(look.Pieces, {
		Part = p,
		Start = start,
		Final = color,
		Mat = material,
		Tr = o.Tr or 0,
		Retract = o.Retract == true,
		GlassOut = o.GlassOut == true,
		Settled = false,
		Gui = nil,
	})
	return p
end

local function cyl(rotAxisZ: boolean): CFrame
	-- cylinders extend along X; this turns the axis to Y (false) or Z (true)
	return if rotAxisZ then CFrame.Angles(0, math.pi / 2, 0) else CFrame.Angles(0, 0, math.pi / 2)
end

local function buildLook(model: Model, root: BasePart)
	destroyLook(looks[model])
	local folder = Instance.new("Folder")
	folder.Name = "CaseohAstronaut"
	local look: Look = {
		Model = model,
		Root = root,
		Folder = folder,
		Pieces = {},
		Born = os.clock(),
		Dead = false,
		Cleanups = {},
		Retract = nil,
		Light = nil,
		Beacon = nil,
		Scan = nil,
		Sparks = nil,
		SawAwakened = false,
		Reduced = reducedFlashing(),
	}
	looks[model] = look
	folder.Parent = model

	-- boots (0.00) -> legs (0.25) -> torso (0.55) -> arms and gloves (0.9) -> helmet (1.15)
	for _, side in { "Right", "Left" } do
		local foot = bodyPart(model, side .. "Foot")
		if foot then
			local fs = foot.Size
			addPiece(
				look,
				side .. "Foot",
				fs * V3(1.2, 1.5, 1.25),
				CFrame.identity,
				GLOVE,
				Enum.Material.Metal,
				0
			)
			addPiece(
				look,
				side .. "Foot",
				V3(fs.X * 1.28, 0.3, fs.Z * 1.3),
				CFrame.new(0, -fs.Y * 0.62, 0),
				RGB(18, 18, 22),
				Enum.Material.SmoothPlastic,
				0.05
			)
		end
		local ll = bodyPart(model, side .. "LowerLeg")
		if ll then
			local s = ll.Size
			addPiece(
				look,
				side .. "LowerLeg",
				s * V3(1.12, 1.0, 1.12),
				CFrame.identity,
				SUIT,
				Enum.Material.Fabric,
				0.25
			)
			addPiece(
				look,
				side .. "LowerLeg",
				V3(s.X * 1.25, 0.55, s.Z * 1.3),
				CFrame.new(0, s.Y * 0.42, -s.Z * 0.08),
				GLOVE,
				Enum.Material.Metal,
				0.3
			)
		end
		addPiece(
			look,
			side .. "UpperLeg",
			(bodyPart(model, side .. "UpperLeg") or root).Size * V3(1.12, 1.0, 1.12),
			CFrame.identity,
			SUIT,
			Enum.Material.Fabric,
			0.3
		)
		local ua = bodyPart(model, side .. "UpperArm")
		if ua then
			local s = ua.Size
			addPiece(
				look,
				side .. "UpperArm",
				s * V3(1.15, 1.0, 1.15),
				CFrame.identity,
				SUIT,
				Enum.Material.Fabric,
				0.9
			)
			addPiece(
				look,
				side .. "UpperArm",
				V3(s.X * 1.4, 0.32, s.Z * 1.4),
				CFrame.new(0, s.Y * 0.44, 0),
				ORANGE,
				Enum.Material.SmoothPlastic,
				0.95
			)
		end
		local la = bodyPart(model, side .. "LowerArm")
		if la then
			local s = la.Size
			addPiece(
				look,
				side .. "LowerArm",
				s * V3(1.12, 1.0, 1.12),
				CFrame.identity,
				SUIT,
				Enum.Material.Fabric,
				0.95
			)
			addPiece(
				look,
				side .. "LowerArm",
				V3(s.X * 1.3, 0.25, s.Z * 1.3),
				CFrame.new(0, -s.Y * 0.42, 0),
				RGB(205, 208, 214),
				Enum.Material.SmoothPlastic,
				1.0
			)
		end
		local hand = bodyPart(model, side .. "Hand")
		if hand then
			addPiece(
				look,
				side .. "Hand",
				hand.Size * V3(1.25, 1.2, 1.25),
				CFrame.identity,
				GLOVE,
				Enum.Material.Fabric,
				1.0
			)
		end
	end

	local lt = bodyPart(model, "LowerTorso")
	if lt then
		local s = lt.Size
		addPiece(
			look,
			"LowerTorso",
			s * V3(1.1, 1.0, 1.15),
			CFrame.identity,
			SUIT_SHADE,
			Enum.Material.Fabric,
			0.55
		)
		addPiece(
			look,
			"LowerTorso",
			V3(s.X * 1.2, 0.28, s.Z * 1.25),
			CFrame.new(0, s.Y * 0.2, 0),
			GLOVE,
			Enum.Material.Metal,
			0.6
		)
	end
	local ut = bodyPart(model, "UpperTorso")
	local shellForSparks: Part? = nil
	if ut then
		local s = ut.Size
		shellForSparks = addPiece(
			look,
			"UpperTorso",
			s * V3(1.1, 1.0, 1.2),
			CFrame.identity,
			SUIT,
			Enum.Material.Fabric,
			0.65
		)
		addPiece(
			look,
			"UpperTorso",
			V3(s.X * 1.14, 0.28, s.Z * 1.24),
			CFrame.new(0, -s.Y * 0.08, 0),
			ORANGE,
			Enum.Material.SmoothPlastic,
			0.7
		)
		-- chest control panel with two indicator lights (fictional markings only)
		local zf = -(s.Z * 0.6 + 0.06)
		addPiece(
			look,
			"UpperTorso",
			V3(s.X * 0.5, s.Y * 0.28, 0.16),
			CFrame.new(0, s.Y * 0.14, zf),
			GLOVE,
			Enum.Material.Metal,
			0.75
		)
		addPiece(
			look,
			"UpperTorso",
			V3(0.2, 0.2, 0.1),
			CFrame.new(-s.X * 0.14, s.Y * 0.14, zf - 0.1),
			RGB(60, 255, 120),
			Enum.Material.Neon,
			0.8
		)
		addPiece(
			look,
			"UpperTorso",
			V3(0.2, 0.2, 0.1),
			CFrame.new(s.X * 0.14, s.Y * 0.14, zf - 0.1),
			RGB(255, 60, 40),
			Enum.Material.Neon,
			0.8
		)
		-- round navy patch (left chest) and a small "2011" tag (right chest)
		addPiece(
			look,
			"UpperTorso",
			V3(0.12, 1.0, 1.0),
			CFrame.new(s.X * 0.3, s.Y * 0.2, zf) * cyl(true),
			NAVY,
			Enum.Material.SmoothPlastic,
			0.8
		)
		local tag = addPiece(
			look,
			"UpperTorso",
			V3(1.0, 0.4, 0.1),
			CFrame.new(-s.X * 0.3, s.Y * 0.2, zf),
			RGB(24, 24, 28),
			Enum.Material.SmoothPlastic,
			0.8
		)
		if tag then
			local sg = Instance.new("SurfaceGui")
			sg.Face = Enum.NormalId.Front
			sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			sg.CanvasSize = Vector2.new(100, 40)
			sg.LightInfluence = 0
			sg.Enabled = false
			sg.Parent = tag
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.Code
			lbl.Text = "2011"
			lbl.TextColor3 = RGB(255, 200, 80)
			lbl.TextScaled = true
			lbl.Parent = sg
			look.Pieces[#look.Pieces].Gui = sg
		end
		-- life-support pack with two tanks and a beacon
		local zb = s.Z * 0.5 + 0.55
		addPiece(
			look,
			"UpperTorso",
			V3(s.X * 0.8, s.Y * 0.85, 0.9),
			CFrame.new(0, 0.05, zb),
			SUIT_SHADE,
			Enum.Material.Metal,
			0.85
		)
		addPiece(
			look,
			"UpperTorso",
			V3(s.Y * 0.7, 0.55, 0.55),
			CFrame.new(-s.X * 0.22, 0, zb + 0.65) * cyl(false),
			RGB(150, 154, 162),
			Enum.Material.Metal,
			0.9,
			{ Shape = Enum.PartType.Cylinder }
		)
		addPiece(
			look,
			"UpperTorso",
			V3(s.Y * 0.7, 0.55, 0.55),
			CFrame.new(s.X * 0.22, 0, zb + 0.65) * cyl(false),
			RGB(150, 154, 162),
			Enum.Material.Metal,
			0.9,
			{ Shape = Enum.PartType.Cylinder }
		)
		look.Beacon = addPiece(
			look,
			"UpperTorso",
			V3(0.34, 0.34, 0.34),
			CFrame.new(0, s.Y * 0.5 + 0.1, zb),
			RGB(255, 40, 30),
			Enum.Material.Neon,
			0.9,
			{ Shape = Enum.PartType.Ball }
		)
	end

	-- helmet: glass bubble while it forms, then the visor retracts (collar, rear shell, cheeks stay)
	local head = bodyPart(model, "Head")
	if head then
		local H = head.Size
		addPiece(
			look,
			"Head",
			V3(1, 1, 1) * H.X * 1.6,
			CFrame.identity,
			RGB(90, 135, 175),
			Enum.Material.Glass,
			1.15,
			{ Shape = Enum.PartType.Ball, Tr = 0.6, GlassOut = true }
		)
		addPiece(
			look,
			"Head",
			V3(0.35, H.X * 1.5, H.Z * 1.5),
			CFrame.new(0, -H.Y * 0.56, 0) * cyl(false),
			SUIT,
			Enum.Material.SmoothPlastic,
			1.15,
			{ Shape = Enum.PartType.Cylinder }
		)
		addPiece(
			look,
			"Head",
			V3(H.X * 1.35, H.Y * 1.25, H.Z * 0.5),
			CFrame.new(0, 0.05, H.Z * 0.62),
			SUIT,
			Enum.Material.SmoothPlastic,
			1.2
		)
		addPiece(
			look,
			"Head",
			V3(H.X * 1.3, 0.3, H.Z * 1.25),
			CFrame.new(0, H.Y * 0.62, H.Z * 0.08),
			SUIT,
			Enum.Material.SmoothPlastic,
			1.2
		)
		for _, sx in { -1, 1 } do
			addPiece(
				look,
				"Head",
				V3(0.25, H.Y * 0.8, H.Z * 0.6),
				CFrame.new(sx * H.X * 0.64, -H.Y * 0.05, H.Z * 0.1),
				SUIT,
				Enum.Material.SmoothPlastic,
				1.2
			)
		end
		addPiece(
			look,
			"Head",
			V3(0.3, 0.3, 0.2),
			CFrame.new(0, H.Y * 0.66, -H.Z * 0.56),
			RGB(255, 245, 200),
			Enum.Material.Neon,
			1.3,
			{ Shape = Enum.PartType.Ball }
		)
		addPiece(
			look,
			"Head",
			V3(H.X * 1.2, 0.18, H.Z * 1.2),
			CFrame.new(0, H.Y * 0.8, -H.Z * 0.12) * CFrame.Angles(-0.35, 0, 0),
			RGB(30, 52, 84),
			Enum.Material.Glass,
			0,
			{ Tr = 0.25, Retract = true }
		)
	end

	-- scan ring: sweeps from the feet to the head while the suit assembles
	local scan =
		newPart(folder, V3(0.15, 4.5, 4.5), SCAN_COLOR, Enum.Material.Neon, Enum.PartType.Cylinder)
	scan.Transparency = 0.3
	look.Scan = scan
	-- electric motes while building
	local sparkHost = shellForSparks or bodyPart(model, "UpperTorso")
	if sparkHost then
		local em = Instance.new("ParticleEmitter")
		em.Texture = TEX_SPARK
		em.Color = ColorSequence.new(SCAN_COLOR, RGB(255, 255, 255))
		em.Size = NumberSequence.new(0.3, 0)
		em.Lifetime = NumberRange.new(0.5, 1.0)
		em.Rate = if look.Reduced then 8 else 26
		em.Speed = NumberRange.new(1, 5)
		em.SpreadAngle = Vector2.new(180, 180)
		em.Transparency = NumberSequence.new(0, 1)
		em.LightEmission = 1
		em.Parent = sparkHost
		look.Sparks = em
		table.insert(look.Cleanups, function()
			em:Destroy()
		end)
	end

	-- subtle red emergency accent after the release
	if look.Beacon then
		local l = Instance.new("PointLight")
		l.Color = RGB(255, 40, 30)
		l.Range = 9
		l.Brightness = 0
		l.Shadows = false
		l.Enabled = false
		l.Parent = look.Beacon
		look.Light = l
	end

	-- lifecycle: removed / died / StreamerId changed -> original look restored
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		local c = hum.Died:Connect(function()
			destroyLook(look)
		end)
		table.insert(look.Cleanups, function()
			c:Disconnect()
		end)
	end
	local c1 = model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			destroyLook(look)
		end
	end)
	table.insert(look.Cleanups, function()
		c1:Disconnect()
	end)
	local c2 = model:GetAttributeChangedSignal("StreamerId"):Connect(function()
		if model:GetAttribute("StreamerId") ~= STREAMER then
			destroyLook(look)
		end
	end)
	table.insert(look.Cleanups, function()
		c2:Disconnect()
	end)
end

local function updateLook(look: Look, now: number)
	local model = look.Model
	local hum = model:FindFirstChildOfClass("Humanoid")
	if
		not model:IsDescendantOf(Workspace)
		or not hum
		or hum.Health <= 0
		or model:GetAttribute("StreamerId") ~= STREAMER
		or now - look.Born > 120
	then
		destroyLook(look)
		return
	end
	if model:GetAttribute("Awakened") == true then
		look.SawAwakened = true
	elseif look.SawAwakened then
		destroyLook(look) -- the awakened state ended without an AwakenEnd reaching us
		return
	end
	local age = now - look.Born
	local rt = look.Retract
	for _, pc in look.Pieces do
		if pc.Settled then
			continue
		end
		local part = pc.Part
		if not part.Parent then
			pc.Settled = true
			continue
		end
		local a: number
		if pc.Retract then
			a = if rt then smooth((now - rt) / 0.3) else 0
		else
			a = smooth((age - pc.Start) / 0.4)
			if pc.GlassOut and rt then
				a *= 1 - smooth((now - rt) / 0.25)
			end
		end
		part.Transparency = lerp(1, pc.Tr, a)
		if a >= 0.999 then
			if part.Material ~= pc.Mat then
				part.Material = pc.Mat
			end
			part.Color = pc.Final
			if pc.Gui then
				pc.Gui.Enabled = true
			end
			-- glass pieces fade out later and the retracted visor settles only at the end, so keep those live
			if not pc.GlassOut then
				pc.Settled = true
			end
		elseif a > 0 then
			part.Material = Enum.Material.Neon
			part.Color = SCAN_COLOR:Lerp(pc.Final, a)
		elseif pc.GlassOut and rt then
			pc.Settled = true
		end
	end
	-- scan ring
	local scan = look.Scan
	if scan then
		if age > 1.55 then
			scan:Destroy()
			look.Scan = nil
		else
			local hip = if hum then hum.HipHeight + look.Root.Size.Y * 0.5 else 3
			local y0 = look.Root.Position.Y - hip
			local head = bodyPart(model, "Head")
			local y1 = if head then head.Position.Y + head.Size.Y * 0.6 else y0 + 6
			local u = smooth(age / 1.5)
			scan.CFrame = CFrame.new(look.Root.Position.X, lerp(y0, y1, u), look.Root.Position.Z)
				* CFrame.Angles(0, 0, math.pi / 2)
			scan.Transparency = lerp(0.3, 1, seg(age, 1.2, 1.55))
		end
	end
	local sp = look.Sparks
	if sp and age > 1.6 then
		sp.Enabled = false
	end
	-- red emergency pulse after the release
	local light = look.Light
	if light and rt then
		local k = smooth((now - rt) / 0.6)
		local rate = if look.Reduced then 0.7 else 1.4
		local pulse = 0.5 + 0.5 * math.sin(now * math.pi * 2 * rate)
		light.Enabled = true
		light.Brightness = k * (0.3 + 0.9 * pulse)
		local beacon = look.Beacon
		if beacon and beacon.Parent then
			beacon.Transparency = 0.5 * (1 - pulse) * k
		end
	end
end

-- ───────────── shockwave / dust / debris / cracks (PopTime) ─────────────
local function shockwave(run: Run)
	local root = run.Root
	local gy = run.GroundY
	local cx, cz = root.Position.X, root.Position.Z
	local folder = run.Folder
	-- two expanding rings and a translucent dome
	local function ring(color: Color3, r: number, life: number, delay: number, thick: number)
		task.delay(delay, function()
			if run.Dead then
				return
			end
			local p =
				newPart(folder, V3(thick, 2, 2), color, Enum.Material.Neon, Enum.PartType.Cylinder)
			p.CFrame = CFrame.new(cx, gy + 0.25, cz) * CFrame.Angles(0, 0, math.pi / 2)
			p.Transparency = 0.25
			TweenService
				:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Size = V3(thick * 0.5, r * 2, r * 2),
					Transparency = 1,
				})
				:Play()
			Debris:AddItem(p, life + 0.1)
		end)
	end
	ring(RGB(235, 250, 255), BLAST_R, 0.5, 0, 0.5)
	ring(RGB(255, 150, 70), BLAST_R * 0.8, 0.65, 0.08, 0.35)
	local dome =
		newPart(folder, V3(2, 2, 2), RGB(255, 190, 150), Enum.Material.Neon, Enum.PartType.Ball)
	dome.Position = V3(cx, gy, cz)
	dome.Transparency = 0.6
	TweenService
		:Create(dome, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = V3(BLAST_R * 1.6, BLAST_R * 1.6, BLAST_R * 1.6),
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(dome, 0.6)

	-- dust pushed outward
	local dustPart = newPart(folder, V3(1, 1, 1), RGB(120, 110, 100), Enum.Material.SmoothPlastic)
	dustPart.Transparency = 1
	dustPart.Position = V3(cx, gy + 0.6, cz)
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = TEX_SMOKE
	dust.Color = ColorSequence.new(RGB(150, 138, 124), RGB(90, 84, 78))
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 3),
		NumberSequenceKeypoint.new(1, 9),
	})
	dust.Lifetime = NumberRange.new(1.2, 2.2)
	dust.Rate = 0
	dust.Speed = NumberRange.new(24, 44)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Drag = 2.5
	dust.Acceleration = V3(0, 3, 0)
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Parent = dustPart
	dust:Emit(if reducedFlashing() then 24 else 44)

	-- debris flung outward (bounded: 12 rocks, integrated in worldStep)
	for _ = 1, 12 do
		local s = rng:NextNumber(0.6, 1.8)
		local rock = newPart(
			folder,
			V3(s, s * rng:NextNumber(0.6, 1.1), s * rng:NextNumber(0.7, 1.2)),
			RGB(rng:NextInteger(70, 105), rng:NextInteger(62, 90), rng:NextInteger(55, 80)),
			Enum.Material.Slate
		)
		local ang = rng:NextNumber(0, math.pi * 2)
		local sp = rng:NextNumber(20, 46)
		rock.CFrame = CFrame.new(cx + math.cos(ang) * 2, gy + 0.8, cz + math.sin(ang) * 2)
			* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		table.insert(run.Rocks, {
			Part = rock,
			Vel = V3(math.cos(ang) * sp, rng:NextNumber(20, 38), math.sin(ang) * sp),
			Born = os.clock(),
		})
	end

	-- temporary ground cracks: 8 dark seams with a faint hot core, gone in ~3 s (the run folder is destroyed too)
	for i = 1, 8 do
		local ang = (i / 8) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local len = rng:NextNumber(9, 20)
		local start = rng:NextNumber(2.5, 4)
		local c = V3(
			cx + math.cos(ang) * (start + len / 2),
			gy + 0.07,
			cz + math.sin(ang) * (start + len / 2)
		)
		local dir = V3(math.cos(ang), 0, math.sin(ang))
		local dark =
			newPart(folder, V3(0.5, 0.05, 0.1), RGB(14, 12, 12), Enum.Material.SmoothPlastic)
		local glow = newPart(folder, V3(0.16, 0.06, 0.1), RGB(255, 80, 40), Enum.Material.Neon)
		local cf = CFrame.lookAt(c, c + dir)
		dark.CFrame = cf
		glow.CFrame = cf * CFrame.new(0, 0.01, 0)
		local info = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(dark, info, { Size = V3(0.5, 0.05, len) }):Play()
		TweenService:Create(glow, info, { Size = V3(0.16, 0.06, len) }):Play()
		task.delay(1.6, function()
			if glow.Parent then
				TweenService:Create(glow, TweenInfo.new(1.0), { Transparency = 1 }):Play()
			end
			if dark.Parent then
				TweenService:Create(dark, TweenInfo.new(1.0), { Transparency = 1 }):Play()
			end
		end)
		Debris:AddItem(glow, 3)
		Debris:AddItem(dark, 3)
	end

	-- booms (distance based through Sound roll-off) and shake
	oneShot(run, "AwakenBoom", 1, 1)
	oneShot(run, "Slam", 0.7, 1)
	oneShot(run, "Debris", 0.6, 1)
	if not run.IsLocal and not reducedShake() then
		local d = viewerDistance(root.Position)
		if d < 70 then
			ImpactFrame.Shake(3 * (1 - d / 70))
		end
	end
end

-- ghost Jupiter / spacecraft frames flickering around him (phase 4)
local function buildGhosts(run: Run)
	local bands = {
		RGB(236, 220, 190),
		RGB(205, 160, 110),
		RGB(172, 108, 70),
		RGB(214, 170, 120),
		RGB(140, 92, 62),
		RGB(232, 205, 165),
	}
	for i = 1, 6 do
		local p = newPart(run.Folder, V3(5, 3.4, 0.15), RGB(255, 190, 150), Enum.Material.Neon)
		p.Transparency = 1
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(250, 170)
		sg.LightInfluence = 0
		sg.Parent = p
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.Parent = sg
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		if i <= 3 then
			-- Jupiter-like bands
			local keys: { ColorSequenceKeypoint } = {}
			for k = 0, 7 do
				table.insert(keys, ColorSequenceKeypoint.new(k / 7, bands[(k + i) % #bands + 1]))
			end
			g.Color = ColorSequence.new(keys)
		else
			-- spacecraft corridor: red emergency lights on dark metal
			g.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, RGB(20, 22, 28)),
				ColorSequenceKeypoint.new(0.45, RGB(190, 25, 25)),
				ColorSequenceKeypoint.new(0.55, RGB(30, 32, 40)),
				ColorSequenceKeypoint.new(1, RGB(10, 10, 14)),
			})
		end
		g.Parent = f
		table.insert(run.Ghosts, p)
	end
end

local function updateGhosts(run: Run, t: number)
	if #run.Ghosts == 0 then
		return
	end
	local rate = if run.Reduced then 3 else 12
	local rp = run.Root.Position
	for i, p in run.Ghosts do
		local ang = i / 6 * math.pi * 2 + t * 0.6
		local r = 5.5 + 1.2 * math.sin(t * 2 + i)
		local pos =
			V3(rp.X + math.cos(ang) * r, rp.Y + 0.4 + (i % 3) * 1.3, rp.Z + math.sin(ang) * r)
		p.CFrame = CFrame.lookAt(pos, rp + V3(0, 1, 0))
		p.Transparency = if math.noise(i * 5.3, t * rate) > 0.05 then 0.62 else 1
	end
end

-- ───────────── run lifecycle ─────────────
local function releaseCamOwner(run: Run)
	if camOwner == run then
		camOwner = nil
	end
	if run.CamBound then
		run.CamBound = false
		pcall(function()
			RunService:UnbindFromRenderStep(run.CamName)
		end)
	end
	local v = run.V
	if v then
		pcall(Vision.Destroy, v) -- restores camera, deletes gui / env / lighting / audio effects
		run.V = nil
	end
end

local function cleanupRun(run: Run)
	if run.Dead then
		return
	end
	run.Dead = true
	if runs[run.Model] == run then
		runs[run.Model] = nil
	end
	releaseCamOwner(run)
	stopAllSounds(run)
	for i = #run.Cleanups, 1, -1 do
		pcall(run.Cleanups[i])
	end
	table.clear(run.Cleanups)
	for _, tr in run.Tracks do
		pcall(function()
			if tr.IsPlaying then
				tr:Stop(0.25)
			end
		end)
	end
	pcall(function()
		run.Folder:Destroy()
	end)
	table.clear(run.Ghosts)
	table.clear(run.Rocks)
end

local function failRun(run: Run, where: string, err: unknown)
	logFail(where, err)
	cleanupRun(run)
end

local function worldStep(run: Run, dt: number)
	local t = os.clock() - run.T0
	for _, e in run.Events do
		if not e.Done and t >= e.T then
			e.Done = true
			local ok, err = pcall(e.Fn)
			if not ok then
				logFail(string.format("event %.2f", e.T), err)
			end
			if run.Dead then
				return
			end
		end
	end
	if not run.Root.Parent then
		cleanupRun(run)
		return
	end
	updateSounds(run, t)

	-- emergency light and sparks around him (1.0 -> pop)
	local active = t >= PH[1] and t < POP
	local light = run.Light
	if light then
		light.Enabled = active
		if active then
			local rate = if run.Reduced then 2 else 10
			local flick = math.noise(t * rate, 3.3) > -0.1
			local k = 0.4 + 0.6 * seg(t, PH[1], PH[4])
			light.Brightness = if flick then 2.4 * k else 0.3
			light.Range = lerp(14, 24, seg(t, PH[1], PH[4]))
		end
	end
	local sparks = run.Sparks
	if sparks then
		sparks.Enabled = active and t >= PH[2]
		sparks.Rate = (if run.Reduced then 5 else 14) * seg(t, PH[2], PH[4])
	end
	if t >= PH[3] and t < POP then
		updateGhosts(run, t)
	end

	-- flung debris
	local now = os.clock()
	for i = #run.Rocks, 1, -1 do
		local r = run.Rocks[i]
		local life = now - r.Born
		if life > 2.2 or not r.Part.Parent then
			r.Part:Destroy()
			table.remove(run.Rocks, i)
		else
			local vel = r.Vel + V3(0, -Workspace.Gravity * 0.6 * dt, 0)
			local pos = r.Part.Position + vel * dt
			if pos.Y < run.GroundY + 0.4 then
				pos = V3(pos.X, run.GroundY + 0.4, pos.Z)
				vel = V3(vel.X * 0.35, math.max(-vel.Y * 0.2, 0), vel.Z * 0.35)
			end
			r.Vel = vel
			r.Part.CFrame = CFrame.new(pos)
				* (r.Part.CFrame - r.Part.Position)
				* CFrame.Angles(dt * 3, dt * 2, 0)
			if life > 1.6 then
				r.Part.Transparency = seg(life, 1.6, 2.2)
			end
		end
	end
end

local function startVision(run: Run)
	local ok, v = pcall(Vision.new, run.Model, run.Root, run.Duration)
	if not ok then
		logFail("vision build", v)
		return
	end
	run.V = v
	local ok2, err = pcall(Vision.Start, v)
	if not ok2 then
		failRun(run, "vision start", err)
		return
	end
	if camOwner and camOwner ~= run then
		cleanupRun(camOwner)
	end
	camOwner = run
	run.CamBound = true
	RunService:BindToRenderStep(
		run.CamName,
		Enum.RenderPriority.Camera.Value + 1,
		function(dt: number)
			if run.Dead or not run.V then
				return
			end
			local t = os.clock() - run.T0
			local okStep, errStep = xpcall(Vision.Step, debug.traceback, run.V, t, dt)
			if not okStep then
				failRun(run, "vision step", errStep)
			end
		end
	)
end

local function startRun(model: Model, durationArg: unknown)
	local root = model:FindFirstChild("HumanoidRootPart")
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
		return
	end
	local isLocal = model == player.Character
	if not isLocal and viewerDistance(root.Position) > NEAR then
		return -- far away: nothing to show
	end
	local old = runs[model]
	if old then
		cleanupRun(old)
	end
	destroyLook(looks[model])

	serial += 1
	local duration = if type(durationArg) == "number" and durationArg > 1
		then durationArg
		else DEFAULT_DURATION
	local folder = Instance.new("Folder")
	folder.Name = "CaseohAwaken" .. serial
	folder.Parent = Workspace
	local run: Run = {
		Model = model,
		Root = root,
		Hum = hum,
		IsLocal = isLocal,
		T0 = os.clock(),
		Duration = duration,
		Dead = false,
		Cleanups = {},
		Events = {},
		Folder = folder,
		GroundY = groundBelow(model, root),
		Tracks = {},
		Snd = {},
		V = nil,
		CamName = "CaseohAwakeningCam" .. serial,
		CamBound = false,
		Light = nil,
		Sparks = nil,
		Ghosts = {},
		Rocks = {},
		Reduced = reducedFlashing(),
	}
	runs[model] = run

	-- lifecycle guards: death, removal, StreamerId change
	local function guard(conn: RBXScriptConnection)
		addCleanup(run, function()
			conn:Disconnect()
		end)
	end
	guard(hum.Died:Connect(function()
		cleanupRun(run)
		destroyLook(looks[model])
	end))
	guard(model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) then
			cleanupRun(run)
			destroyLook(looks[model])
		end
	end))
	guard(model:GetAttributeChangedSignal("StreamerId"):Connect(function()
		if model:GetAttribute("StreamerId") ~= STREAMER then
			cleanupRun(run)
			destroyLook(looks[model])
		end
	end))

	-- local effects on the root (everyone near him sees these)
	local l = Instance.new("PointLight")
	l.Color = RGB(255, 40, 30)
	l.Range = 14
	l.Brightness = 0
	l.Shadows = false
	l.Enabled = false
	l.Parent = root
	run.Light = l
	addCleanup(run, function()
		l:Destroy()
	end)
	local em = Instance.new("ParticleEmitter")
	em.Texture = TEX_SPARK
	em.Color = ColorSequence.new(RGB(255, 170, 90), RGB(255, 255, 255))
	em.Size = NumberSequence.new(0.3, 0)
	em.Lifetime = NumberRange.new(0.3, 0.7)
	em.Rate = 0
	em.Enabled = false
	em.Speed = NumberRange.new(3, 9)
	em.SpreadAngle = Vector2.new(180, 180)
	em.Transparency = NumberSequence.new(0, 1)
	em.LightEmission = 1
	em.Parent = root
	run.Sparks = em
	addCleanup(run, function()
		em:Destroy()
	end)

	-- the activating player gets the full vision
	if isLocal then
		startVision(run)
		if run.Dead then
			return
		end
	end

	-- timeline
	schedule(run, 0, function()
		playClip(run, "AwakenStill", 0.2)
		startLoop(run, "AwakenRumble")
	end)
	schedule(run, PH[1], function()
		startLoop(run, "RadioStatic")
	end)
	schedule(run, 1.2, function()
		startLoop(run, "Alarm")
	end)
	schedule(run, PH[2], function()
		startLoop(run, "Breathing")
	end)
	schedule(run, PH[3], function()
		-- physical transformation: visible to everyone close enough
		if run.IsLocal or viewerDistance(root.Position) <= OUTFIT_DIST then
			local ok, err = pcall(buildLook, model, root)
			if not ok then
				logFail("outfit", err)
				destroyLook(looks[model])
			end
		end
		buildGhosts(run)
	end)
	schedule(run, PH[4], function()
		stopClip(run, "AwakenStill", 0.15)
		playClip(run, "AwakenRelease", 0.15)
	end)
	schedule(run, POP, function()
		stopAllSounds(run)
		for _, g in run.Ghosts do
			g:Destroy()
		end
		table.clear(run.Ghosts)
		local look = looks[model]
		if look then
			look.Retract = os.clock()
		end
		shockwave(run)
	end)
	schedule(run, duration, function()
		local v = run.V
		if v then
			pcall(Vision.ReleaseCamera, v) -- control returns
		end
	end)
	schedule(run, duration + 0.7, function()
		releaseCamOwner(run) -- overlay fades out, then every vision object goes
	end)
	schedule(run, math.max(duration + 0.8, POP + 3.2), function()
		cleanupRun(run)
	end)
end

-- Suit without an awakening run. retractAfter = open the visor after that many seconds (nil keeps the helmet shut).
local function wearSuit(model: Model, retractAfter: number?)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	if not looks[model] then
		local ok, err = pcall(buildLook, model, root)
		if not ok then
			logFail("outfit", err)
			destroyLook(looks[model])
			return
		end
	end
	local look = looks[model]
	if look and retractAfter then
		look.Retract = look.Retract or os.clock() + retractAfter
	end
end

-- ───────────── events / global loop ─────────────
Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Awaken" then
		local model, duration = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and model:GetAttribute("StreamerId") == STREAMER
		then
			local ok, err = pcall(startRun, model, duration)
			if not ok then
				logFail("start", err)
				local r = runs[model]
				if r then
					cleanupRun(r)
				end
			end
		end
	elseif kind == "AwakenEnd" then
		local model = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			local run = runs[model]
			if run then
				cleanupRun(run)
			end
			destroyLook(looks[model])
		end
	elseif kind == "AwakenLook" then
		-- clash winner: awakened without a transformation; keep the suit if he is already wearing it
		local model = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and model:GetAttribute("StreamerId") == STREAMER
		then
			wearSuit(model, 1.6)
		end
	elseif kind == "Incident" then
		-- the suit for the confrontation; an aborted event takes it off again
		local stage, model, _, _, aborted = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			if stage == "Confrontation" then
				wearSuit(model, nil)
			elseif stage == "End" and aborted == true then
				destroyLook(looks[model])
			end
		end
	end
end)

RunService.RenderStepped:Connect(function(dt: number)
	for _, run in runs do
		local ok, err = pcall(worldStep, run, dt)
		if not ok then
			failRun(run, "step", err)
		end
	end
	local now = os.clock()
	for _, look in looks do
		local ok, err = pcall(updateLook, look, now)
		if not ok then
			logFail("look", err)
			destroyLook(look)
		end
	end
end)

-- the local character was removed or respawned: hand the camera back immediately
local function onCharacterChange()
	for _, run in runs do
		if run.IsLocal then
			cleanupRun(run)
		end
	end
	local owner = camOwner
	if owner then
		cleanupRun(owner)
	end
end
player.CharacterRemoving:Connect(onCharacterChange)
player.CharacterAdded:Connect(onCharacterChange)
