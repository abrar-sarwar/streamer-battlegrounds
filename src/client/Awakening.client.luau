--!strict
-- AWAKENING ULTIMATE "LIMITLESS FREEDOM" presentation (client only; the server owns invulnerability/freeze).
-- Driven by Fx events "Awaken"(model, duration) and "AwakenEnd"(model). One Run object per awakening holds a
-- cleanup list; everything (parts, emitters, GUI, lighting, camera, hair/clothing recolor) is undone through it.
-- World effects play for every client watching the model; camera / GUI / lighting only for the local player.
-- All sounds are placeholder built-ins (rbxasset://sounds/*).
--
-- Timeline in DESIGN seconds (the cinematic is 18 s; real time = design * duration / 18):
--   0.0-1.6   green apple pops into his hand            (clip AwakenApple)
--   1.6-5.0   eats it: 4 bites, chewing, close-up        (clip AwakenEat)
--   5.0-8.0   laughing, world dims, low rumble           (clip AwakenLaugh)
--   8.0-12.5  haki goes crazy (black/red lightning)      (clip AwakenCharge)
--   12.5-16.0 rubber bouncing, haki turns white          (clip AwakenBounce)
--   16.0      flash + boom, reveal of the white-cloud form (clip AwakenReveal -> AwakenPose)
--   16.4-18   title, camera orbit, smooth camera release
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local rng = Random.new()

local SOUND_BASS = "rbxasset://sounds/bass.wav"
local SOUND_WHOOSH = "rbxasset://sounds/swordlunge.wav"
local SOUND_BITE = "rbxasset://sounds/kerplunk.wav"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"

-- design-time beats
local CINEMATIC = 18
local T_EAT, T_LAUGH, T_HAKI, T_BOUNCE, T_FLASH = 1.6, 5.0, 8.0, 12.5, 16.0
local T_POSE = 16.9
local HOP = 0.5 -- bounce clip loop length (design seconds); "Land" marker sits at 0.03
local BITE_TIMES = { 2.2, 2.85, 3.5, 4.15 } -- fallbacks for the "Bite" markers (clip bites at 0.55+0.65k from T_EAT)

local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 80)
local RED = Color3.fromRGB(255, 30, 30)
local BLACK = Color3.fromRGB(10, 10, 14)
local PURPLE = Color3.fromRGB(122, 52, 190)
local APPLE_GREEN = Color3.fromRGB(140, 214, 60)

type Event = { T: number, Fn: () -> (), Done: boolean }
type Rock = {
	Part: Part,
	Radius: number,
	Angle: number,
	Height: number,
	Born: number,
	Spin: Vector3,
	Phase: number,
	Blast: Vector3?,
	BlastAt: number,
}
type Puff = { Part: Part, Off: CFrame, Size: number, Phase: number }
type Run = {
	Model: Model,
	Root: BasePart,
	S: number,
	T0: number,
	Duration: number,
	IsLocal: boolean,
	LookOnly: boolean,
	Dead: boolean,
	Cleanups: { () -> () },
	Events: { Event },
	Folder: Folder,
	Rocks: { Rock },
	GroundY: number,
	SawAwakening: boolean,
	SawAwakened: boolean,
	Pulse: number,
	LastBolt: number,
	LastRock: number,
	LastLand: number,
	Mode: number, -- bolt palette: 1 = black/red haki, 2 = white/gold
	BitesDone: number,
	Tracks: { [string]: AnimationTrack },
	-- apple (parts are anchored and positioned every frame)
	Apple: Part?,
	Leaf: Part?,
	Stem: Part?,
	AppleBorn: number,
	AppleSizeValue: NumberValue?,
	AppleSize: number,
	Crumbs: ParticleEmitter?,
	-- emitters
	Aura: ParticleEmitter?,
	Ground: ParticleEmitter?,
	FootPuff: ParticleEmitter?,
	Highlight: Highlight?,
	Rumble: Sound?,
	-- transformed look
	LookAt: number?,
	Hair: { Puff },
	Ring: { Puff },
	Sash: { Puff },
	Grin: UIScale?,
	-- local-only
	Camera: Camera?,
	SavedType: Enum.CameraType,
	SavedFov: number,
	StartCF: CFrame,
	CamActive: boolean,
	Gui: ScreenGui?,
	Top: Frame?,
	Bottom: Frame?,
	Vignette: CanvasGroup?,
	VigFrames: { Frame },
	FlashFrame: Frame?,
	Title: TextLabel?,
	TitleScale: UIScale?,
	CC: ColorCorrectionEffect?,
	Bloom: BloomEffect?,
	Blur: BlurEffect?,
}

local runs: { [Model]: Run } = {}

-- ───────────── small helpers ─────────────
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

local function addCleanup(run: Run, fn: () -> ())
	table.insert(run.Cleanups, fn)
end

local function owned<T>(run: Run, inst: T): T
	addCleanup(run, function()
		(inst :: any):Destroy()
	end)
	return inst
end

local function schedule(run: Run, t: number, fn: () -> ())
	table.insert(run.Events, { T = t, Fn = fn, Done = false })
end

local function sound(parent: Instance, id: string, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.RollOffMaxDistance = 160
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 4)
end

local function mkPart(
	run: Run,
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
	p.Parent = run.Folder
	return p
end

type EmitterOpts = {
	Texture: string,
	Color: ColorSequence,
	Size: NumberSequence,
	Life: NumberRange,
	Rate: number,
	Speed: NumberRange,
	Spread: number,
	Trans: NumberSequence,
	Accel: Vector3?,
	Light: number?,
	Rot: NumberRange?,
	RotSpeed: NumberRange?,
	Direction: Enum.NormalId?,
}
local function newEmitter(parent: Instance, o: EmitterOpts): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = o.Texture
	e.Color = o.Color
	e.Size = o.Size
	e.Lifetime = o.Life
	e.Rate = o.Rate
	e.Speed = o.Speed
	e.SpreadAngle = Vector2.new(o.Spread, o.Spread)
	e.Transparency = o.Trans
	e.Acceleration = o.Accel or Vector3.zero
	e.LightEmission = o.Light or 0
	e.Rotation = o.Rot or NumberRange.new(0, 360)
	e.RotSpeed = o.RotSpeed or NumberRange.new(-40, 40)
	e.EmissionDirection = o.Direction or Enum.NormalId.Top
	e.Parent = parent
	return e
end

local function attachmentOn(run: Run, part: BasePart, offset: Vector3): Attachment
	local a = Instance.new("Attachment")
	a.Position = offset
	a.Parent = part
	return owned(run, a)
end

local function bodyPart(model: Model, name: string): BasePart?
	local p = model:FindFirstChild(name)
	if p and p:IsA("BasePart") then
		return p
	end
	return nil
end

-- ───────────── animation ─────────────
local function loadTrack(run: Run, name: string): AnimationTrack?
	local existing = run.Tracks[name]
	if existing then
		return existing
	end
	local hum = run.Model:FindFirstChildOfClass("Humanoid")
	local id = Clips.GetId(name)
	if not hum or not id then
		return nil
	end
	local animator: Animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	if not animator.Parent then
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local track = animator:LoadAnimation(anim)
	local def = Clips.Defs[name]
	track.Priority = def.Priority or Enum.AnimationPriority.Action4
	track.Looped = def.Looped == true
	run.Tracks[name] = track
	return track
end

local function playClip(run: Run, name: string, fadeIn: number): AnimationTrack?
	local t = loadTrack(run, name)
	if t then
		t:Play(fadeIn, 1, 1 / run.S)
	end
	return t
end

local function stopClip(run: Run, name: string, fadeOut: number)
	local t = run.Tracks[name]
	if t and t.IsPlaying then
		t:Stop(fadeOut)
	end
end

-- ───────────── world effects ─────────────
local function groundRing(
	run: Run,
	radius: number,
	color: Color3,
	life: number,
	thickness: number,
	startR: number?
)
	local p = mkPart(
		run,
		Vector3.new(thickness, (startR or 1) * 2, (startR or 1) * 2),
		color,
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	p.CFrame = CFrame.new(run.Root.Position.X, run.GroundY + 0.15, run.Root.Position.Z)
		* CFrame.Angles(0, 0, math.pi / 2)
	p.Transparency = 0.15
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thickness * 0.4, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, life + 0.1)
end

local function boltSegments(run: Run, a: Vector3, b: Vector3, mode: number)
	local dir = b - a
	local segs = 4
	local prev = a
	local thin = rng:NextNumber() < 0.55
	local color, material, width
	if mode == 1 then
		color = if thin then RED else BLACK
		material = if thin then Enum.Material.Neon else Enum.Material.SmoothPlastic
		width = if thin then 0.1 else 0.2
	else
		color = if thin then GOLD else WHITE
		material = Enum.Material.Neon
		width = if thin then 0.1 else 0.18
	end
	for i = 1, segs do
		local p = a + dir * (i / segs)
		if i < segs then
			p += Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * (dir.Magnitude * 0.13)
		end
		local len = math.max((p - prev).Magnitude, 0.05)
		local part = mkPart(run, Vector3.new(width, width, len), color, material)
		part.CFrame = CFrame.lookAt(prev:Lerp(p, 0.5), p)
		Debris:AddItem(part, 0.13)
		prev = p
	end
end

local BOLT_SOURCES = {
	"RightHand",
	"LeftHand",
	"RightLowerArm",
	"LeftLowerArm",
	"RightUpperArm",
	"LeftUpperArm",
	"RightHand",
	"LeftHand",
	"UpperTorso",
	"LowerTorso",
	"Head",
	"RightLowerLeg",
	"LeftLowerLeg",
}
local function spawnBolt(run: Run)
	local src = bodyPart(run.Model, BOLT_SOURCES[rng:NextInteger(1, #BOLT_SOURCES)])
	if not src then
		return
	end
	local origin = src.Position
		+ Vector3.new(
			rng:NextNumber(-0.4, 0.4),
			rng:NextNumber(-0.4, 0.4),
			rng:NextNumber(-0.4, 0.4)
		)
	local limb = string.find(src.Name, "Arm") ~= nil or string.find(src.Name, "Hand") ~= nil
	local armHug = limb and rng:NextNumber() < 0.65
	local d = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 1), rng:NextNumber(-1, 1))
	d = if d.Magnitude < 0.01 then Vector3.yAxis else d.Unit
	local len = if armHug then rng:NextNumber(1.2, 2.8) else rng:NextNumber(3.5, 8)
	boltSegments(run, origin, origin + d * len, run.Mode)
end

local function spawnCrack(run: Run, longer: boolean, glowColor: Color3)
	local rootPos = run.Root.Position
	local ang = rng:NextNumber(0, math.pi * 2)
	local len = if longer then rng:NextNumber(10, 22) else rng:NextNumber(5, 12)
	local start = rng:NextNumber(1.5, 3)
	local center = Vector3.new(
		rootPos.X + math.cos(ang) * (start + len / 2),
		run.GroundY + 0.06,
		rootPos.Z + math.sin(ang) * (start + len / 2)
	)
	local dark = mkPart(run, Vector3.new(0.5, 0.05, 0.1), BLACK, Enum.Material.SmoothPlastic)
	local glow = mkPart(run, Vector3.new(0.18, 0.06, 0.1), glowColor, Enum.Material.Neon)
	local cf = CFrame.lookAt(center, center + Vector3.new(math.cos(ang), 0, math.sin(ang)))
	dark.CFrame = cf
	glow.CFrame = cf * CFrame.new(0, 0.01, 0)
	local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(dark, info, { Size = Vector3.new(0.5, 0.05, len) }):Play()
	TweenService:Create(glow, info, { Size = Vector3.new(0.18, 0.06, len) }):Play()
	task.delay(2.5, function()
		if glow.Parent then
			TweenService:Create(glow, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(glow, 4.5)
	Debris:AddItem(dark, 14)
end

local function spawnRock(run: Run, now: number)
	if #run.Rocks >= 16 then
		return
	end
	local s = rng:NextNumber(0.7, 2.0)
	local rock = mkPart(
		run,
		Vector3.new(s, s * rng:NextNumber(0.6, 1.1), s * rng:NextNumber(0.7, 1.2)),
		Color3.fromRGB(rng:NextInteger(55, 85), rng:NextInteger(50, 75), rng:NextInteger(50, 70)),
		Enum.Material.Slate
	)
	table.insert(run.Rocks, {
		Part = rock,
		Radius = rng:NextNumber(3.5, 9),
		Angle = rng:NextNumber(0, math.pi * 2),
		Height = rng:NextNumber(2.5, 8),
		Born = now,
		Spin = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)),
		Phase = rng:NextNumber(0, 6),
		Blast = nil,
		BlastAt = 0,
	})
end

-- ───────────── green apple ─────────────
local APPLE_SIZES = { 1.0, 0.8, 0.6, 0.42, 0.26 }
local APPLE_HOLD = CFrame.new(0, -0.4, -0.3)

local function makeApple(run: Run)
	local hand = bodyPart(run.Model, "RightHand")
	if not hand then
		return
	end
	local ball = mkPart(
		run,
		Vector3.one * 0.05,
		APPLE_GREEN,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	ball.Name = "AwakenApple"
	local stem =
		mkPart(run, Vector3.new(0.07, 0.3, 0.07), Color3.fromRGB(110, 70, 35), Enum.Material.Wood)
	local leaf = mkPart(
		run,
		Vector3.new(0.3, 0.05, 0.16),
		Color3.fromRGB(70, 190, 70),
		Enum.Material.SmoothPlastic
	)
	run.Apple, run.Stem, run.Leaf = ball, stem, leaf
	run.AppleBorn = os.clock()
	run.AppleSize = 0.05
	-- slight glow: a green point light and sparkles
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(150, 255, 90)
	light.Brightness = 1.6
	light.Range = 9
	light.Parent = ball
	local att = Instance.new("Attachment")
	att.Parent = ball
	newEmitter(att, {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(Color3.fromRGB(190, 255, 120), WHITE),
		Size = NumberSequence.new(0.28, 0),
		Life = NumberRange.new(0.5, 0.9),
		Rate = 14,
		Speed = NumberRange.new(0.5, 2),
		Spread = 180,
		Trans = NumberSequence.new(0, 1),
		Light = 1,
	})
	run.Crumbs = newEmitter(att, {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(Color3.fromRGB(170, 235, 90), Color3.fromRGB(255, 255, 220)),
		Size = NumberSequence.new(0.25, 0),
		Life = NumberRange.new(0.4, 0.8),
		Rate = 0,
		Speed = NumberRange.new(5, 11),
		Spread = 180,
		Trans = NumberSequence.new(0, 1),
		Accel = Vector3.new(0, -32, 0),
	})
	-- pop: sparkle burst + expanding ring, then it grows with a bounce
	local burst = newEmitter(att, {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(Color3.fromRGB(200, 255, 130), WHITE),
		Size = NumberSequence.new(0.5, 0),
		Life = NumberRange.new(0.4, 0.9),
		Rate = 0,
		Speed = NumberRange.new(6, 14),
		Spread = 180,
		Trans = NumberSequence.new(0, 1),
		Light = 1,
	})
	burst:Emit(36)
	owned(run, ball)
	owned(run, stem)
	owned(run, leaf)
	local halo = mkPart(
		run,
		Vector3.one * 0.5,
		Color3.fromRGB(190, 255, 120),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	halo.Transparency = 0.3
	halo.Position = ball.Position
	TweenService:Create(
		halo,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * 4, Transparency = 1 }
	):Play()
	Debris:AddItem(halo, 0.5)
	local sizeValue = Instance.new("NumberValue")
	sizeValue.Value = 0.05
	local conn = sizeValue.Changed:Connect(function(v)
		run.AppleSize = v
	end)
	addCleanup(run, function()
		conn:Disconnect()
		sizeValue:Destroy()
	end)
	TweenService:Create(
		sizeValue,
		TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Value = APPLE_SIZES[1] }
	):Play()
	run.AppleSizeValue = sizeValue
	sound(run.Root, SOUND_WHOOSH, 0.4, 1.8)
end

local function bite(run: Run, n: number)
	if run.BitesDone >= n then
		return
	end
	run.BitesDone = n
	local sv = run.AppleSizeValue
	if sv then
		TweenService
			:Create(sv, TweenInfo.new(0.12), { Value = APPLE_SIZES[math.min(n + 1, #APPLE_SIZES)] })
			:Play()
	end
	if run.Crumbs then
		run.Crumbs:Emit(14)
	end
	sound(run.Root, SOUND_BITE, 0.8, 1.35 + n * 0.08)
	run.Pulse = math.max(run.Pulse, 0.3)
end

local function dropApple(run: Run)
	local apple = run.Apple
	if apple then
		if run.Crumbs then
			run.Crumbs:Emit(10)
		end
		run.Apple = nil
		apple.Transparency = 1
		if run.Stem then
			run.Stem.Transparency = 1
		end
		if run.Leaf then
			run.Leaf.Transparency = 1
		end
		Debris:AddItem(apple, 1)
	end
end

local function updateApple(run: Run, t: number, now: number)
	local ball, stem, leaf = run.Apple, run.Stem, run.Leaf
	local hand = bodyPart(run.Model, "RightHand")
	if not ball or not stem or not leaf or not hand then
		return
	end
	local s = run.AppleSize
	local held = hand.CFrame * APPLE_HOLD
	local cf = held
	if t < 1.3 then
		-- float above the hand spinning, then settle into it
		local land = smooth(seg(t, 0.75, 1.3))
		local hover = hand.Position + Vector3.new(0, 2.8 + math.sin(now * 5) * 0.15, 0)
		local pos = hover:Lerp(held.Position, land)
		local spin = (now - run.AppleBorn) * 9 * (1 - land)
		cf = CFrame.new(pos) * CFrame.Angles(0.35 * (1 - land), spin, 0) * (held - held.Position)
	end
	ball.Size = Vector3.one * s
	ball.CFrame = cf
	local k = s / APPLE_SIZES[1]
	stem.Size = Vector3.new(0.07, 0.3, 0.07) * k
	stem.CFrame = cf * CFrame.new(0, s * 0.5, 0)
	leaf.Size = Vector3.new(0.3, 0.05, 0.16) * k
	leaf.CFrame = cf * CFrame.new(0.17 * k, s * 0.55, 0) * CFrame.Angles(0, 0, math.rad(25))
	local gone = run.BitesDone >= 1
	stem.Transparency = if run.BitesDone >= 3 then 1 else 0
	leaf.Transparency = if gone then 1 else 0
end

-- ───────────── transformed look ─────────────
-- Recolors a body part / accessory handle toward `tint`; the originals are restored by the cleanup list.
local function whiten(run: Run, part: BasePart, tint: Color3)
	local origColor = part.Color
	local origTexture: string? = nil
	if part:IsA("MeshPart") then
		origTexture = part.TextureID
		part.TextureID = ""
	end
	local sm = part:FindFirstChildOfClass("SpecialMesh")
	local origSm: string? = if sm then sm.TextureId else nil
	if sm then
		sm.TextureId = ""
	end
	local sa = part:FindFirstChildOfClass("SurfaceAppearance")
	local origMap: string? = if sa then sa.ColorMap else nil
	if sa then
		sa.ColorMap = ""
	end
	TweenService:Create(part, TweenInfo.new(0.4), { Color = tint }):Play()
	addCleanup(run, function()
		part.Color = origColor
		if part:IsA("MeshPart") and origTexture then
			part.TextureID = origTexture
		end
		if sm and origSm then
			sm.TextureId = origSm
		end
		if sa and origMap then
			sa.ColorMap = origMap
		end
	end)
end

local function cloudBall(run: Run, size: number, glow: boolean): Part
	return mkPart(
		run,
		Vector3.one * size,
		if glow then Color3.fromRGB(255, 250, 235) else WHITE,
		if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
end

local function puffEmitter(
	parent: Instance,
	rate: number,
	size: number,
	life: number,
	speed: number
): ParticleEmitter
	return newEmitter(parent, {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(WHITE),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.5),
			NumberSequenceKeypoint.new(0.4, size),
			NumberSequenceKeypoint.new(1, size * 0.2),
		}),
		Life = NumberRange.new(life * 0.7, life),
		Rate = rate,
		Speed = NumberRange.new(speed * 0.5, speed),
		Spread = 40,
		Trans = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Light = 0.3,
	})
end

local function applyLook(run: Run, instant: boolean)
	if run.LookAt then
		return
	end
	run.LookAt = os.clock() - (if instant then 10 else 0)
	local model = run.Model
	local root = run.Root
	local head = bodyPart(model, "Head")
	local upper = bodyPart(model, "UpperTorso")
	local lower = bodyPart(model, "LowerTorso")

	-- hair accessories + jacket/shorts parts -> white (restored on cleanup)
	for _, acc in model:GetChildren() do
		if acc:IsA("Accessory") and acc.AccessoryType == Enum.AccessoryType.Hair then
			local handle = acc:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				whiten(run, handle, WHITE)
			end
		end
	end
	for _, name in { "UpperTorso", "LowerTorso", "RightUpperLeg", "LeftUpperLeg" } do
		local part = bodyPart(model, name)
		if part then
			whiten(run, part, WHITE)
		end
	end
	local shirt = model:FindFirstChildOfClass("Shirt")
	if shirt then
		local orig = shirt.ShirtTemplate
		shirt.ShirtTemplate = ""
		addCleanup(run, function()
			shirt.ShirtTemplate = orig
		end)
	end
	local pants = model:FindFirstChildOfClass("Pants")
	if pants then
		local orig = pants.PantsTemplate
		pants.PantsTemplate = ""
		addCleanup(run, function()
			pants.PantsTemplate = orig
		end)
	end

	-- white-gold aura + light
	local old = model:FindFirstChild("AwakenAura")
	if old then
		old:Destroy()
	end
	local h = Instance.new("Highlight")
	h.Name = "AwakenAura"
	h.FillColor = Color3.fromRGB(255, 248, 225)
	h.OutlineColor = GOLD
	h.FillTransparency = 0.78
	h.OutlineTransparency = 0.2
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	run.Highlight = owned(run, h)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 245, 220)
	light.Brightness = 2.5
	light.Range = 16
	light.Parent = root
	owned(run, light)

	-- fluffy swirled flame-cloud hair: a crown cluster plus 8 swept-back spiky tufts of 3 overlapping balls
	if head then
		local seed = Random.new(7)
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			local ball = cloudBall(run, 1, i % 2 == 0)
			table.insert(run.Hair, {
				Part = ball,
				Off = CFrame.new(math.cos(a) * 0.4, 0.62, math.sin(a) * 0.4),
				Size = 1.15,
				Phase = seed:NextNumber(0, 6),
			})
		end
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			local reach = seed:NextNumber(0.75, 1.35)
			for j = 1, 3 do
				local r = 0.4 + 0.5 * j * reach
				local y = 0.62 + 0.55 * j * reach
				local ball = cloudBall(run, 1, j == 2 and i % 2 == 0)
				table.insert(run.Hair, {
					Part = ball,
					Off = CFrame.new(math.cos(a) * r, y, math.sin(a) * r + 0.22 * j),
					Size = if j == 1 then 1.0 elseif j == 2 then 0.78 else 0.5,
					Phase = seed:NextNumber(0, 6),
				})
			end
		end
		local ha = attachmentOn(run, head, Vector3.new(0, 1.0, 0.1))
		puffEmitter(ha, 9, 1.6, 1.3, 1.5)
		-- big toothy grin painted on the face front
		local sg = Instance.new("SurfaceGui")
		sg.Name = "AwakenGrin"
		sg.Face = Enum.NormalId.Front
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(200, 200)
		sg.LightInfluence = 0
		sg.Parent = head
		owned(run, sg)
		local mouth = Instance.new("Frame")
		mouth.AnchorPoint = Vector2.new(0.5, 0.5)
		mouth.Position = UDim2.fromScale(0.5, 0.7)
		mouth.Size = UDim2.fromScale(0.72, 0.36)
		mouth.BackgroundColor3 = Color3.fromRGB(70, 8, 18)
		mouth.BorderSizePixel = 0
		local mc = Instance.new("UICorner")
		mc.CornerRadius = UDim.new(0.5, 0)
		mc.Parent = mouth
		local teeth = Instance.new("Frame")
		teeth.AnchorPoint = Vector2.new(0.5, 0)
		teeth.Position = UDim2.fromScale(0.5, 0.06)
		teeth.Size = UDim2.fromScale(0.9, 0.42)
		teeth.BackgroundColor3 = WHITE
		teeth.BorderSizePixel = 0
		local tc = Instance.new("UICorner")
		tc.CornerRadius = UDim.new(0.3, 0)
		tc.Parent = teeth
		teeth.Parent = mouth
		local gs = Instance.new("UIScale")
		gs.Parent = mouth
		run.Grin = gs
		mouth.Parent = sg
	end

	-- big halo of white flame-cloud behind the back: 16 overlapping balls with a few swirl emitters
	if upper then
		for i = 0, 15 do
			local glow = i % 2 == 1
			local ball = cloudBall(run, 1, glow)
			table.insert(
				run.Ring,
				{ Part = ball, Off = CFrame.identity, Size = if glow then 1.35 else 1.9, Phase = i }
			)
			if i % 4 == 0 then
				local att = Instance.new("Attachment")
				att.Parent = ball
				addCleanup(run, function()
					att:Destroy()
				end)
				puffEmitter(att, 5, 1.1, 1.1, 1.2).RotSpeed = NumberRange.new(-120, 120)
			end
		end
	end

	-- purple sash around the waist (12 blocks on an ellipse) with two trailing tails
	if lower then
		for i = 0, 11 do
			local a = i / 12 * math.pi * 2
			local blk = mkPart(run, Vector3.new(0.6, 0.3, 0.3), PURPLE, Enum.Material.SmoothPlastic)
			table.insert(run.Sash, {
				Part = blk,
				Off = CFrame.new(math.cos(a) * 1.06, 0.12, math.sin(a) * 0.58)
					* CFrame.Angles(0, -a, 0),
				Size = 1,
				Phase = a,
			})
		end
		for i = 1, 2 do
			local tail =
				mkPart(run, Vector3.new(0.28, 0.9, 0.1), PURPLE, Enum.Material.SmoothPlastic)
			table.insert(run.Sash, {
				Part = tail,
				Off = CFrame.new(0.5 * i - 0.1, -0.45, 0.62) * CFrame.Angles(0.15, 0, 0),
				Size = 0,
				Phase = i * 2,
			})
		end
	end

	-- clouds around hands and feet, golden motes rising from the ground
	for _, name in { "RightFoot", "LeftFoot" } do
		local part = bodyPart(model, name)
		if part then
			puffEmitter(attachmentOn(run, part, Vector3.new(0, -0.1, 0)), 8, 1.7, 1.1, 1.0)
		end
	end
	for _, name in { "RightHand", "LeftHand" } do
		local part = bodyPart(model, name)
		if part then
			puffEmitter(attachmentOn(run, part, Vector3.zero), 4, 1.1, 0.8, 0.8)
		end
	end
	newEmitter(attachmentOn(run, root, Vector3.new(0, -2.5, 0)), {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 190), GOLD),
		Size = NumberSequence.new(0.5, 0),
		Life = NumberRange.new(1, 1.8),
		Rate = 16,
		Speed = NumberRange.new(4, 8),
		Spread = 25,
		Trans = NumberSequence.new(0, 1),
		Light = 1,
	})
end

local function updateLook(run: Run, now: number)
	local look = run.LookAt
	if not look then
		return
	end
	local grow = smooth((now - look) / 0.5)
	local sc = grow * (1 + 0.15 * math.sin(math.pi * grow))
	local head = bodyPart(run.Model, "Head")
	local upper = bodyPart(run.Model, "UpperTorso")
	local lower = bodyPart(run.Model, "LowerTorso")
	if head then
		local base = head.CFrame
		for _, p in run.Hair do
			local w = Vector3.new(
				math.sin(now * 3.1 + p.Phase) * 0.06,
				math.sin(now * 4.3 + p.Phase * 1.7) * 0.08,
				math.cos(now * 2.7 + p.Phase) * 0.06
			)
			p.Part.Size = Vector3.one * p.Size * sc * (1 + 0.07 * math.sin(now * 5 + p.Phase))
			p.Part.CFrame = base * p.Off * CFrame.new(w)
		end
		local grin = run.Grin
		if grin then
			grin.Scale = 1 + 0.08 * math.sin(now * 14) * math.max(0, math.sin(now * 2))
		end
	end
	if upper then
		local center = upper.CFrame * CFrame.new(0, 1.15, 1.15)
		local spin = now * 0.45
		local radius = 3.3 * sc
		for i, p in run.Ring do
			local a = (i - 1) / #run.Ring * math.pi * 2 + spin
			p.Part.Size = Vector3.one * p.Size * sc * (1 + 0.1 * math.sin(now * 3 + p.Phase))
			p.Part.CFrame = center * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, 0)
		end
	end
	if lower then
		local base = lower.CFrame
		for _, p in run.Sash do
			local sway = if p.Size == 0
				then CFrame.Angles(math.sin(now * 3 + p.Phase) * 0.25 + 0.2, 0, 0)
				else CFrame.identity
			p.Part.CFrame = base * p.Off * sway
			p.Part.Transparency = 1 - sc
		end
	end
	local hl = run.Highlight
	if hl then
		hl.FillTransparency = 0.78 + math.sin(now * 5) * 0.05
	end
end

-- ───────────── local-only: camera, GUI, lighting ─────────────
-- Path keys: angle (deg around the character, 0 = in front), distance, camera height, look-at height, roll, fov.
type CamKey = { T: number, V: { number } }
local CAM: { CamKey } = {
	{ T = 0, V = { 22, 9, 1.5, 1.0, 0, 62 } },
	{ T = 1.6, V = { 10, 6.8, 1.0, 1.5, 0, 55 } },
	{ T = 2.5, V = { 4, 4.3, 0.4, 1.7, 0, 42 } }, -- close on the face while he eats
	{ T = 4.9, V = { -6, 3.6, 0.2, 1.7, 1, 38 } },
	{ T = 5.7, V = { -22, 5.6, -1.9, 2.0, 3, 56 } }, -- pulls to a low angle for the laugh
	{ T = 7.9, V = { -34, 7.6, -2.7, 2.4, 6, 68 } },
	{ T = 10.0, V = { -4, 8.2, -1.2, 1.5, -5, 74 } }, -- haki: sweeping, tilting
	{ T = 12.4, V = { 38, 9.6, 1.2, 1.4, 4, 80 } },
	{ T = 14.0, V = { 18, 9.0, 0.8, 1.0, 0, 64 } }, -- bounce: medium wide
	{ T = 15.9, V = { 5, 7.0, 0.6, 1.2, 0, 44 } },
	{ T = 16.06, V = { 0, 5.4, 0.4, 1.7, 0, 36 } }, -- punch-in at the flash
	{ T = 16.9, V = { -28, 7.0, 0.8, 1.6, -3, 52 } },
	{ T = 17.6, V = { -75, 9.5, 2.0, 1.6, 0, 62 } },
}
local CAM_M: { { number } } = {}
for i in CAM do
	local m: { number } = {}
	local a = CAM[math.max(i - 1, 1)]
	local b = CAM[math.min(i + 1, #CAM)]
	for c = 1, 6 do
		m[c] = if i == 1 or i == #CAM then 0 else (b.V[c] - a.V[c]) / (b.T - a.T)
	end
	CAM_M[i] = m
end

local function camParams(t: number): { number }
	local i = 1
	for j = 1, #CAM - 1 do
		if t >= CAM[j].T then
			i = j
		end
	end
	local a, b = CAM[i], CAM[math.min(i + 1, #CAM)]
	local dt = math.max(b.T - a.T, 1e-4)
	local u = clamp01((t - a.T) / dt)
	local u2, u3 = u * u, u * u * u
	local out: { number } = {}
	for c = 1, 6 do
		out[c] = (2 * u3 - 3 * u2 + 1) * a.V[c]
			+ (u3 - 2 * u2 + u) * dt * CAM_M[i][c]
			+ (-2 * u3 + 3 * u2) * b.V[c]
			+ (u3 - u2) * dt * CAM_M[math.min(i + 1, #CAM)][c]
	end
	return out
end

local function camFor(run: Run, t: number, forward: Vector3): (CFrame, number)
	local p = camParams(t)
	local focus = run.Root.Position
	local right = forward:Cross(Vector3.yAxis)
	local a = math.rad(p[1])
	local dir = forward * math.cos(a) + right * math.sin(a)
	local pos = focus + dir * p[2] + Vector3.yAxis * p[3]
	local cf = CFrame.lookAt(pos, focus + Vector3.yAxis * p[4])
		* CFrame.Angles(0, 0, math.rad(p[5]))
	return cf, p[6]
end

local function shakeAmp(t: number): number
	if t < T_LAUGH then
		return 0.008 + 0.012 * seg(t, 0, T_LAUGH)
	elseif t < T_HAKI then
		return 0.03 + 0.1 * seg(t, T_LAUGH, T_HAKI)
	elseif t < T_BOUNCE then
		return 0.12 + 0.85 * seg(t, T_HAKI, T_BOUNCE) ^ 1.6
	elseif t < T_FLASH then
		return 0.2 + 0.2 * seg(t, T_BOUNCE, T_FLASH)
	end
	return 0.05 + 2.4 * math.exp(-(t - T_FLASH) * 4)
end

local function restoreCamera(run: Run)
	if run.CamActive and run.Camera then
		run.CamActive = false
		run.Camera.FieldOfView = run.SavedFov
		run.Camera.CameraType = if run.SavedType == Enum.CameraType.Scriptable
			then Enum.CameraType.Custom
			else run.SavedType
	end
end

local function makeGui(run: Run)
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "AwakeningCinematic"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90
	gui.Parent = pg
	run.Gui = owned(run, gui)

	local function bar(anchorY: number): Frame
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0, anchorY)
		f.Position = UDim2.fromScale(0, anchorY)
		f.Size = UDim2.fromScale(1, 0)
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BorderSizePixel = 0
		f.ZIndex = 5
		f.Parent = gui
		return f
	end
	run.Top = bar(0)
	run.Bottom = bar(1)

	local vig = Instance.new("CanvasGroup")
	vig.Size = UDim2.fromScale(1, 1)
	vig.BackgroundTransparency = 1
	vig.GroupTransparency = 1
	vig.ZIndex = 2
	vig.Parent = gui
	local edges: { { number } } =
		{ { 0, 0, 0.3, 1, 0 }, { 1, 0, 0.3, 1, 180 }, { 0, 0, 1, 0.3, 90 }, { 0, 1, 1, 0.3, 270 } }
	for i, e in edges do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(110, 0, 8)
		if i <= 2 then
			f.AnchorPoint = Vector2.new(e[1], 0)
			f.Position = UDim2.fromScale(e[1], 0)
			f.Size = UDim2.fromScale(0.3, 1)
		else
			f.AnchorPoint = Vector2.new(0, e[2])
			f.Position = UDim2.fromScale(0, e[2])
			f.Size = UDim2.fromScale(1, 0.3)
		end
		local g = Instance.new("UIGradient")
		g.Rotation = e[5]
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = f
		f.Parent = vig
		table.insert(run.VigFrames, f)
	end
	run.Vignette = vig

	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = WHITE
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 20
	flash.Parent = gui
	run.FlashFrame = flash

	local title = Instance.new("TextLabel")
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.8)
	title.Size = UDim2.fromScale(0.9, 0.14)
	title.BackgroundTransparency = 1
	title.Text = "LIMITLESS FREEDOM"
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 252, 240)
	title.TextTransparency = 1
	title.ZIndex = 10
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(150, 60, 220)
	stroke.Thickness = 3
	stroke.Parent = title
	local tscale = Instance.new("UIScale")
	tscale.Scale = 1.8
	tscale.Parent = title
	title.Parent = gui
	run.Title, run.TitleScale = title, tscale
end

local function makeLighting(run: Run)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "AwakenCC"
	cc.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Name = "AwakenBloom"
	bloom.Intensity = 0
	bloom.Size = 24
	bloom.Threshold = 0.9
	bloom.Parent = Lighting
	local blur = Instance.new("BlurEffect")
	blur.Name = "AwakenBlur"
	blur.Size = 0
	blur.Parent = Lighting
	run.CC, run.Bloom, run.Blur = owned(run, cc), owned(run, bloom), owned(run, blur)
end

local function updateLocal(run: Run, t: number, dt: number, now: number)
	-- camera
	local cam = run.Camera
	if cam and run.CamActive then
		if t >= CINEMATIC then
			restoreCamera(run)
		else
			local forward =
				Vector3.new(run.Root.CFrame.LookVector.X, 0, run.Root.CFrame.LookVector.Z)
			forward = if forward.Magnitude > 0.01 then forward.Unit else -Vector3.zAxis
			local cf, fov = camFor(run, t, forward)
			-- ease in from wherever the camera was
			local inA = smooth(t / 0.9)
			cf = run.StartCF:Lerp(cf, inA)
			fov = lerp(run.SavedFov, fov, inA)
			-- ease out back to the player's own camera
			local outA = smooth(seg(t, CINEMATIC - 0.9, CINEMATIC))
			cf = cf:Lerp(run.StartCF, outA)
			fov = lerp(fov, run.SavedFov, outA)
			local amp = (shakeAmp(t) + run.Pulse * 0.5) * (1 - outA)
			local sx = math.noise(now * 31, 0.3) * amp
			local sy = math.noise(now * 29, 7.1) * amp
			cf = cf
				* CFrame.new(sx, sy, 0)
				* CFrame.Angles(0, 0, math.rad(math.noise(now * 23, 3.7) * amp * 2))
			cam.CFrame = cf
			cam.FieldOfView = fov - run.Pulse * 5
		end
	end
	run.Pulse = math.max(0, run.Pulse - dt * 4.5)

	-- effect strengths
	local haki = seg(t, T_HAKI, T_BOUNCE)
	local dim = smooth(seg(t, 5.0, 6.8)) * (1 - smooth(seg(t, T_BOUNCE, T_BOUNCE + 0.9)))
	local flashDecay = if t >= T_FLASH then math.exp(-(t - T_FLASH) * 3.2) else 0
	local out = seg(t, 17.6, 18.0)
	local keep = 1 - out

	local top, bottom = run.Top, run.Bottom
	if top and bottom then
		local barIn = smooth((now - run.T0) / 0.6)
		local h = 0.11 * barIn * (1 - smooth(seg(t, 17.3, 18)))
		top.Size = UDim2.fromScale(1, h)
		bottom.Size = UDim2.fromScale(1, h)
	end
	if run.Vignette then
		local beat = 0.5 + 0.5 * math.sin(now * lerp(5, 18, haki))
		local v = 0.12 * seg(t, T_LAUGH, T_HAKI)
			+ (0.35 + 0.35 * haki) * haki * (0.6 + 0.4 * beat) * 1.2
		v += 0.25 * run.Pulse
		if t >= T_BOUNCE then
			v = 0.28 * (1 - seg(t, T_BOUNCE, T_FLASH - 0.4)) * (0.5 + run.Pulse)
				+ 0.35 * seg(t, T_FLASH - 0.6, T_FLASH)
		end
		v *= 1 - seg(t, T_FLASH, T_FLASH + 0.8)
		local c = Color3.fromRGB(110, 0, 8)
			:Lerp(Color3.fromRGB(255, 245, 220), seg(t, T_BOUNCE, T_BOUNCE + 0.6))
		for _, f in run.VigFrames do
			f.BackgroundColor3 = c
		end
		run.Vignette.GroupTransparency = 1 - clamp01(v)
	end
	if run.FlashFrame then
		local a = 0.45 * seg(t, T_FLASH - 0.5, T_FLASH)
		if t >= T_FLASH then
			a = if t < T_FLASH + 0.15 then 1 else clamp01(1 - (t - T_FLASH - 0.15) / 0.9) ^ 2
		end
		run.FlashFrame.BackgroundTransparency = 1 - a
	end
	if run.Title and run.TitleScale then
		local appear = smooth(seg(t, 16.35, 16.7))
		local fadeOut = 1 - seg(t, 17.5, 17.95)
		run.Title.TextTransparency = 1 - appear * fadeOut
		local stroke = run.Title:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = 1 - appear * fadeOut
		end
		run.TitleScale.Scale = lerp(1.8, 1, appear)
	end
	if run.CC then
		local bright = seg(t, T_BOUNCE + 0.5, T_FLASH) * 0.08
		run.CC.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(205, 195, 225), dim * keep)
		run.CC.Saturation = (-0.3 * dim + 0.15 * flashDecay) * keep
		run.CC.Contrast = (0.2 * dim + 0.2 * haki * (1 - seg(t, T_BOUNCE, T_BOUNCE + 0.5))) * keep
		run.CC.Brightness = (-0.22 * dim + bright + 0.5 * flashDecay) * keep
	end
	if run.Bloom then
		run.Bloom.Intensity = (
			0.3
			+ 0.7 * haki
			+ 0.5 * seg(t, T_BOUNCE, T_FLASH)
			+ 3 * flashDecay
			+ 0.3 * run.Pulse
		) * keep
	end
	if run.Blur then
		run.Blur.Size = (run.Pulse * 6 + haki * 2 + 26 * flashDecay) * keep
	end
end

-- ───────────── run lifecycle ─────────────
local function cleanup(run: Run)
	if run.Dead then
		return
	end
	run.Dead = true
	if runs[run.Model] == run then
		runs[run.Model] = nil
	end
	for i = #run.Cleanups, 1, -1 do
		local fn = run.Cleanups[i]
		pcall(fn)
	end
	table.clear(run.Cleanups)
end

local function flashMoment(run: Run)
	local root = run.Root
	sound(root, SOUND_BASS, 2.4, 0.3)
	sound(root, SOUND_WHOOSH, 1.2, 0.45)
	applyLook(run, false)
	run.Mode = 2
	local rumble = run.Rumble
	if rumble then
		rumble:Stop()
	end
	local sphere = mkPart(run, Vector3.one * 2, WHITE, Enum.Material.Neon, Enum.PartType.Ball)
	sphere.Position = root.Position
	sphere.Transparency = 0.1
	TweenService:Create(
		sphere,
		TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * 90, Transparency = 1 }
	):Play()
	Debris:AddItem(sphere, 0.8)
	groundRing(run, 55, WHITE, 0.8, 1.2)
	groundRing(run, 38, GOLD, 0.6, 0.8)
	groundRing(run, 24, WHITE, 0.5, 0.6)
	if run.Aura then
		run.Aura.Color = ColorSequence.new(WHITE, GOLD)
		run.Aura:Emit(40)
	end
	if run.FootPuff then
		run.FootPuff:Emit(60)
	end
	for _ = 1, 8 do
		spawnCrack(run, true, GOLD)
	end
	for _, rock in run.Rocks do
		local d = rock.Part.Position - root.Position
		d = Vector3.new(d.X, math.abs(d.Y) * 0.3 + 3, d.Z)
		rock.Blast = (if d.Magnitude > 0.1 then d.Unit else Vector3.yAxis) * rng:NextNumber(18, 34)
		rock.BlastAt = os.clock()
	end
	run.Pulse = 1.6
end

-- one rubber hop touched down: white cloud puff + shockwave ring + drum
local function land(run: Run, t: number)
	if t - run.LastLand < 0.3 or run.Dead then
		return
	end
	run.LastLand = t
	if run.FootPuff then
		run.FootPuff:Emit(20)
	end
	groundRing(run, 9 + 5 * seg(t, T_BOUNCE, T_FLASH), WHITE, 0.45, 0.35, 1.5)
	groundRing(run, 6, GOLD, 0.3, 0.2, 1.2)
	sound(run.Root, SOUND_BASS, 1.1, 0.85)
	run.Pulse = math.max(run.Pulse, 0.65)
end

local function startHaki(run: Run)
	local att = attachmentOn(run, run.Root, Vector3.new(0, -2.5, 0))
	run.Aura = newEmitter(att, {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(RED, BLACK),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.7),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Life = NumberRange.new(1, 1.8),
		Rate = 6,
		Speed = NumberRange.new(5, 11),
		Spread = 30,
		Trans = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Light = 0.6,
	})
	local h = Instance.new("Highlight")
	h.Name = "AwakenAura"
	h.FillColor = Color3.fromRGB(40, 0, 0)
	h.OutlineColor = RED
	h.FillTransparency = 0.8
	h.OutlineTransparency = 0.3
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = run.Model
	run.Highlight = owned(run, h)
end

local function startBounce(run: Run)
	run.Mode = 2
	-- haki turns white: aura and highlight recolor, white cloud puffs + gold motes start
	if run.Aura then
		run.Aura.Color = ColorSequence.new(WHITE, GOLD)
		run.Aura.Rate = 30
	end
	if run.Highlight then
		TweenService:Create(run.Highlight, TweenInfo.new(0.6), {
			FillColor = Color3.fromRGB(255, 250, 235),
			OutlineColor = GOLD,
			FillTransparency = 0.82,
		}):Play()
	end
	local att = attachmentOn(run, run.Root, Vector3.new(0, -2.8, 0))
	run.FootPuff = newEmitter(att, {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(WHITE),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 2),
			NumberSequenceKeypoint.new(1, 6),
		}),
		Life = NumberRange.new(0.8, 1.4),
		Rate = 0,
		Speed = NumberRange.new(8, 15),
		Spread = 85,
		Trans = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Light = 0.3,
		Direction = Enum.NormalId.Top,
	})
	newEmitter(attachmentOn(run, run.Root, Vector3.new(0, -1, 0)), {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(WHITE, GOLD),
		Size = NumberSequence.new(0.45, 0),
		Life = NumberRange.new(0.8, 1.5),
		Rate = 26,
		Speed = NumberRange.new(4, 9),
		Spread = 60,
		Trans = NumberSequence.new(0, 1),
		Light = 1,
	})
end

local function step(run: Run, dt: number)
	if run.Dead then
		return
	end
	local model = run.Model
	local now = os.clock()
	local t = (now - run.T0) / run.S
	local realElapsed = now - run.T0

	-- cancellation
	if not model:IsDescendantOf(Workspace) or model:GetAttribute("Alive") == false then
		cleanup(run)
		return
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then
		cleanup(run)
		return
	end
	local state = model:GetAttribute("State")
	if not run.LookOnly then
		if state == "Awakening" then
			run.SawAwakening = true
		end
		-- the State attribute may replicate after the Fx event: only cancel after seeing "Awakening" once or after 1 s
		if
			t < CINEMATIC - 0.6
			and state ~= "Awakening"
			and (run.SawAwakening or realElapsed > 1.0)
		then
			cleanup(run) -- interrupted before the transformation finished
			return
		end
		if model:GetAttribute("Awakened") == true then
			run.SawAwakened = true
		end
		if t > CINEMATIC then
			local awakened = model:GetAttribute("Awakened") == true
			if
				(run.SawAwakened and not awakened) or (t > CINEMATIC + 2.5 and not run.SawAwakened)
			then
				cleanup(run)
				return
			end
		end
	else
		if model:GetAttribute("Awakened") ~= true then
			cleanup(run)
			return
		end
	end
	if realElapsed > run.S * CINEMATIC + 70 then
		cleanup(run) -- failsafe if AwakenEnd was missed
		return
	end

	-- scheduled events
	for _, e in run.Events do
		if not e.Done and t >= e.T then
			e.Done = true
			e.Fn()
			if run.Dead then
				return
			end
		end
	end

	if not run.LookOnly and t < CINEMATIC + 0.5 then
		updateApple(run, t, now)
		-- rumble swells while the world dims
		local rumble = run.Rumble
		if rumble and rumble.IsPlaying then
			rumble.Volume = 0.2 + 1.4 * seg(t, T_LAUGH, T_BOUNCE) ^ 1.3
			rumble.PlaybackSpeed = 0.28 + 0.2 * seg(t, T_LAUGH, T_BOUNCE)
		end
		local haki = seg(t, T_HAKI, T_BOUNCE)
		-- the haki clip accelerates
		local charging = run.Tracks.AwakenCharge
		if charging and charging.IsPlaying then
			charging:AdjustSpeed((1 + 0.9 * haki) / run.S)
		end
		if run.Aura and t < T_BOUNCE then
			run.Aura.Rate = 6 + 70 * haki
		end
		-- lightning crackling around the whole body (black/red, then white/gold)
		local boltEvery = if t < T_BOUNCE then lerp(0.09, 0.045, haki) else 0.11
		if t >= T_HAKI and t < T_FLASH and now - run.LastBolt >= boltEvery then
			run.LastBolt = now
			local n = if t < T_BOUNCE then 1 + math.floor(haki * 2.99) else 1
			for _ = 1, n do
				spawnBolt(run)
			end
		end
		-- floating rocks
		if t >= 8.3 and t < T_FLASH - 0.5 and now - run.LastRock >= 0.28 * run.S then
			run.LastRock = now
			spawnRock(run, now)
		end
		for i = #run.Rocks, 1, -1 do
			local rock = run.Rocks[i]
			local age = now - rock.Born
			local lift = 1 - (1 - clamp01(age / 1.6)) ^ 2
			local base = Vector3.new(
				run.Root.Position.X + math.cos(rock.Angle) * rock.Radius,
				run.GroundY + 0.5 + rock.Height * lift + math.sin(now * 2 + rock.Phase) * 0.2,
				run.Root.Position.Z + math.sin(rock.Angle) * rock.Radius
			)
			if rock.Blast then
				local bt = now - rock.BlastAt
				base += rock.Blast * bt - Vector3.new(0, 12 * bt * bt, 0)
				rock.Part.Transparency = clamp01((bt - 0.6) / 0.6)
				if bt > 1.3 then
					rock.Part:Destroy()
					table.remove(run.Rocks, i)
					continue
				end
			end
			rock.Part.CFrame = CFrame.new(base)
				* CFrame.Angles(rock.Spin.X * age, rock.Spin.Y * age, rock.Spin.Z * age)
		end
	end

	updateLook(run, now)

	if run.IsLocal and not run.LookOnly then
		updateLocal(run, t, dt, now)
		if t > CINEMATIC + 1 and run.Gui then
			-- cinematic presentation is over: drop the local-only pieces early
			run.Gui:Destroy()
			run.Gui = nil
			run.Top, run.Bottom, run.Vignette, run.FlashFrame, run.Title, run.TitleScale =
				nil, nil, nil, nil, nil, nil
			table.clear(run.VigFrames)
			if run.CC then
				run.CC:Destroy()
			end
			if run.Bloom then
				run.Bloom:Destroy()
			end
			if run.Blur then
				run.Blur:Destroy()
			end
			run.CC, run.Bloom, run.Blur = nil, nil, nil
		end
	end
end

-- accelerating heartbeat / drum while the haki goes crazy
local function beatTimes(): { number }
	local out: { number } = {}
	local t = T_HAKI
	while t < T_BOUNCE do
		table.insert(out, t)
		local k = seg(t, T_HAKI, T_BOUNCE)
		t += lerp(0.9, 0.22, k ^ 1.1)
	end
	return out
end

local function startRun(model: Model, duration: number, lookOnly: boolean)
	local old = runs[model]
	if old then
		cleanup(old)
	end
	local root = bodyPart(model, "HumanoidRootPart")
	if not root then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "AwakeningFx"
	folder.Parent = Workspace
	local isLocal = model == player.Character and not lookOnly
	local s = math.max(duration, 1) / CINEMATIC
	local cam = Workspace.CurrentCamera
	local run: Run = {
		Model = model,
		Root = root,
		S = s,
		T0 = os.clock() - (if lookOnly then 30 * s else 0),
		Duration = duration,
		IsLocal = isLocal,
		LookOnly = lookOnly,
		Dead = false,
		Cleanups = {},
		Events = {},
		Folder = folder,
		Rocks = {},
		GroundY = root.Position.Y - 3,
		SawAwakening = false,
		SawAwakened = false,
		Pulse = 0,
		LastBolt = 0,
		LastRock = 0,
		LastLand = -10,
		Mode = 1,
		BitesDone = 0,
		Tracks = {},
		AppleBorn = 0,
		AppleSize = 0.05,
		Hair = {},
		Ring = {},
		Sash = {},
		VigFrames = {},
		SavedType = if cam then cam.CameraType else Enum.CameraType.Custom,
		SavedFov = if cam then cam.FieldOfView else 70,
		StartCF = if cam then cam.CFrame else CFrame.new(),
		CamActive = false,
	}
	runs[model] = run
	addCleanup(run, function()
		folder:Destroy()
	end)

	-- ground height (frozen character: sample once)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model, folder }
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -10, 0), params)
	if hit then
		run.GroundY = hit.Position.Y
	end

	addCleanup(run, function()
		for _, track in run.Tracks do
			if track.IsPlaying then
				track:Stop(0.25)
			end
		end
	end)

	local conn = RunService.RenderStepped:Connect(function(dt)
		step(run, dt)
	end)
	addCleanup(run, function()
		conn:Disconnect()
	end)

	if lookOnly then
		applyLook(run, true)
		run.Mode = 2
		return
	end

	if isLocal and cam then
		makeGui(run)
		makeLighting(run)
		cam.CameraType = Enum.CameraType.Scriptable
		run.CamActive = true
		addCleanup(run, function()
			restoreCamera(run)
		end)
	end

	-- ── timeline (design seconds) ──
	schedule(run, 0, function()
		playClip(run, "AwakenApple", 0.2)
	end)
	schedule(run, 0.15, function()
		makeApple(run)
	end)
	schedule(run, T_EAT, function()
		stopClip(run, "AwakenApple", 0.15)
		local eat = playClip(run, "AwakenEat", 0.15)
		if eat then
			local c = eat:GetMarkerReachedSignal("Bite"):Connect(function()
				bite(run, run.BitesDone + 1)
			end)
			addCleanup(run, function()
				c:Disconnect()
			end)
		end
	end)
	-- time-based fallback in case the markers do not fire (bite() is idempotent per index)
	for i, bt in BITE_TIMES do
		schedule(run, bt, function()
			bite(run, i)
		end)
	end
	schedule(run, 4.55, function()
		dropApple(run)
	end)
	schedule(run, T_LAUGH, function()
		stopClip(run, "AwakenEat", 0.3)
		playClip(run, "AwakenLaugh", 0.3)
		-- low rumble starts and swells
		local r = Instance.new("Sound")
		r.SoundId = SOUND_BASS
		r.Looped = true
		r.Volume = 0.2
		r.PlaybackSpeed = 0.28
		r.RollOffMaxDistance = 160
		r.Parent = root
		r:Play()
		run.Rumble = owned(run, r)
		sound(root, SOUND_WHOOSH, 0.6, 0.4)
	end)
	schedule(run, T_HAKI, function()
		stopClip(run, "AwakenLaugh", 0.25)
		playClip(run, "AwakenCharge", 0.25)
		startHaki(run)
		sound(root, SOUND_BASS, 1.4, 0.4)
	end)
	for _, ct in { 8.4, 9.2, 10.0, 10.8, 11.6, 12.2 } do
		schedule(run, ct, function()
			for _ = 1, 3 do
				spawnCrack(run, ct > 10, RED)
			end
		end)
	end
	for _, bt in beatTimes() do
		schedule(run, bt, function()
			local k = seg(bt, T_HAKI, T_BOUNCE)
			sound(root, SOUND_BASS, 0.8 + k * 0.7, 0.42 + k * 0.22)
			run.Pulse = math.max(run.Pulse, 0.5 + k * 0.5)
			groundRing(
				run,
				5 + k * 6,
				if k > 0.5 then RED else Color3.fromRGB(255, 120, 90),
				0.4,
				0.3,
				1.5
			)
		end)
	end
	schedule(run, T_BOUNCE, function()
		stopClip(run, "AwakenCharge", 0.15)
		local b = playClip(run, "AwakenBounce", 0.15)
		startBounce(run)
		if run.Rumble then
			run.Rumble:Stop()
		end
		sound(root, SOUND_WHOOSH, 1, 0.7)
		if b then
			local c = b:GetMarkerReachedSignal("Land"):Connect(function()
				land(run, (os.clock() - run.T0) / run.S)
			end)
			addCleanup(run, function()
				c:Disconnect()
			end)
		end
	end)
	-- time-based landings in case markers do not fire (debounced against the marker)
	for k = 0, 6 do
		schedule(run, T_BOUNCE + 0.05 + k * HOP, function()
			land(run, T_BOUNCE + 0.05 + k * HOP)
		end)
	end
	schedule(run, T_FLASH, function()
		flashMoment(run)
		stopClip(run, "AwakenBounce", 0.08)
		playClip(run, "AwakenReveal", 0.08)
	end)
	schedule(run, T_POSE, function()
		stopClip(run, "AwakenReveal", 0.2)
		playClip(run, "AwakenPose", 0.2)
	end)
	schedule(run, CINEMATIC, function()
		stopClip(run, "AwakenPose", 0.35)
	end)
end

-- ───────────── events ─────────────
Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Awaken" then
		local model, duration = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			startRun(model, if type(duration) == "number" then duration else CINEMATIC, false)
		end
	elseif kind == "AwakenEnd" then
		local model = ...
		if typeof(model) == "Instance" then
			local run = runs[model :: Model]
			if run then
				cleanup(run)
			end
		end
	end
end)

-- Late joiners: models that are already awakened get the persistent look (no cinematic).
local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function check()
		if
			model:GetAttribute("Awakened") == true
			and not runs[model]
			and model:GetAttribute("State") ~= "Awakening"
		then
			startRun(model, CINEMATIC, true)
		end
	end
	model:GetAttributeChangedSignal("Awakened"):Connect(function()
		task.defer(check)
	end)
	check()
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, m in CollectionService:GetTagged("CombatEntity") do
	watch(m)
end
