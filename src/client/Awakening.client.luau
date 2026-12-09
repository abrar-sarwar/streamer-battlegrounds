--!strict
-- AWAKENING ULTIMATE "LIMITLESS FREEDOM" presentation (client only; the server owns invulnerability/freeze).
-- Driven by Fx events "Awaken"(model, duration) and "AwakenEnd"(model). One Run object per awakening holds a
-- cleanup list; everything (parts, emitters, GUI, lighting, camera, hair/clothing recolor) is undone through it.
-- World effects play for every client watching the model; camera / GUI / lighting only for the local player.
-- All sounds are placeholder built-ins (rbxasset://sounds/*).
--
-- Timeline in DESIGN seconds (the cinematic is 22 s; real time = design * duration / 22):
--   0.0-1.6   green apple pops into his hand            (clip AwakenApple)
--   1.6-5.0   eats it: 4 bites, chewing, close-up        (clip AwakenEat)
--   5.0-9.0   laughing (fold, stomach hurts, lean back), world dims, rumble (clip AwakenLaugh)
--   9.0-16.5  on his back; at 12.6 the bolt hits and his hair turns white (clip AwakenCharge)
--   16.5-19.5 rubber bouncing, haki turns white          (clip AwakenBounce)
--   19.5-21.0 coil, 20.0-20.2 launch + arena pop         (clip AwakenReveal; pop = flashMoment at T_FLASH)
--   17.0-     hero pose                                  (clip AwakenPose)
-- Clips are one continuous chain (each clip carries 0.6 s of the next one as its tail); crossfades are 0.3-0.5 s.
--   16.4-18   title, camera orbit, smooth camera release
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript
) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local ImpactFrame = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("ImpactFrame") :: ModuleScript
) :: any
ImpactFrame = ImpactFrame.For("ishow_speed")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local TexFx = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("TexFx") :: ModuleScript
)
local AwakenStorm = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("AwakenStorm") :: ModuleScript
) :: any

local player = Players.LocalPlayer
local rng = Random.new()

local SOUND_BASS = "rbxasset://sounds/bass.wav"
local SOUND_WHOOSH = "rbxasset://sounds/swordlunge.wav"
local SOUND_BITE = "rbxasset://sounds/kerplunk.wav"
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"

-- design-time beats
local CINEMATIC = 22
local T_STRIKE = 12.6 -- still on his back: the giant bolt, his hair turning white, then the long zoom out
local T_HAIR = 13.7 -- the camera is on his head from here
local T_STORM = 7.4 -- the lightning holds off until his laugh has been seen up close
local T_EAT, T_LAUGH, T_HAKI, T_BOUNCE, T_FLASH = 1.6, 5.0, 9.0, 16.5, 20.0
local T_REVEAL = 19.5 -- the coil/launch clip starts here (the pop lands at T_FLASH, mid-launch)
local T_POSE = 21.0
local HOP = 0.5 -- bounce clip loop length (design seconds); "Land" marker sits at 0.03
local BITE_TIMES = { 2.35, 2.95, 3.55, 4.15 } -- fallbacks for the "Bite" markers (clip bites at 0.75+0.6k from T_EAT)

local WHITE = Color3.new(1, 1, 1)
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
type Puff = {
	Part: Part,
	Bone: string,
	Off: CFrame,
	Size: number,
	Phase: number,
	Kind: number, -- 1 hair, 2 halo, 3 shoulder/foot cluster, 4 mist pool
	Em: ParticleEmitter?, -- the cloud emitter this anchor hosts; Size = its full rate
	A: number,
	R: number,
	Squash: number,
}
type RingCloud = {
	Anchor: Part,
	Em: ParticleEmitter,
	A: number,
	R: number,
	Phase: number,
}
type StreamCloud = {
	Anchor: Part,
	Em: ParticleEmitter,
	Side: number,
	Row: number,
	Phase: number,
}
type Fly = { Part: Part, Pos: Vector3, Vel: Vector3, Spin: Vector3, Born: number, Landed: number }
type HatPart = { Part: Part, Off: CFrame, Size: Vector3 }
type AuraEm = { E: ParticleEmitter, Base: number }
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
	Lines: number,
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
	Persist: boolean, -- true while the persistent look is being built (parts go to Folder instead of Cin)
	Cin: Folder, -- everything cinematic-only lives here and is destroyed when the cinematic ends
	CinStuff: { Instance },
	CinFading: boolean,
	CinOver: boolean,
	AuraEms: { AuraEm },
	AuraMode: number,
	DustEm: ParticleEmitter?,
	Hat: { HatPart },
	StartP: { number },
	CamName: string,
	CamBound: boolean,
	Rumble: Sound?,
	-- transformed look
	LookAt: number?,
	Clouds: { Puff },
	Ring: { RingCloud },
	LaughGui: SurfaceGui?,
	LaughMouth: Frame?,
	LaughTears: { Frame },
	Streams: { StreamCloud },
	RingDir: Vector3?,
	LastRing: number,
	LastLook: number,
	RingAt: number?,
	Mist: { Puff },
	MistAt: number?,
	MistPlate: Part?,
	Flying: { Fly },
	PoseOut: boolean,
	Flesh: Part?,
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
local camOwner: Run? = nil -- the run currently controlling the local camera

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
	SoundKit.Apply(s, "speed", id, volume)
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
	p.Parent = if run.Persist then run.Folder else run.Cin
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
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	p.CFrame = CFrame.new(run.Root.Position.X, run.GroundY + 0.15, run.Root.Position.Z)
		* CFrame.Angles(0, 0, math.pi / 2)
	p.Transparency = 0.6
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(thickness * 0.4, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, life + 0.1)
end

-- ───────────── haki gone wild: red and black jagged lines ─────────────
-- Thin neon red and thick black lines crackle across the arena floor, wrap his body and shoot up as tall bolts. Each line
-- is a few anchored parts that fade out on their own; at most LINE_CAP parts are alive at once.
local LINE_RED = Color3.fromRGB(225, 18, 28)
local LINE_CAP = 0 -- the old chunky floor lines are off: AwakenStorm carries this phase now

local function lineSeg(run: Run, a: Vector3, b: Vector3, red: boolean, life: number)
	local len = math.max((b - a).Magnitude, 0.05)
	local width = if red then 0.14 else 0.3
	local part = mkPart(
		run,
		Vector3.new(width, width, len),
		if red then LINE_RED else BLACK,
		if red then Enum.Material.Neon else Enum.Material.SmoothPlastic
	)
	part.CFrame = CFrame.lookAt(a:Lerp(b, 0.5), b)
	part.Transparency = rng:NextNumber(0, 0.35)
	TweenService:Create(part, TweenInfo.new(life, Enum.EasingStyle.Linear), { Transparency = 1 })
		:Play()
	Debris:AddItem(part, life + 0.05)
	run.Lines += 1
	task.delay(life + 0.05, function()
		run.Lines -= 1
	end)
end

-- a jagged polyline from `a` to `b`; `sway` is the sideways wobble per joint in studs
local function jaggedLine(
	run: Run,
	a: Vector3,
	b: Vector3,
	segs: number,
	sway: number,
	flat: boolean
)
	if run.Lines + segs > LINE_CAP then
		return
	end
	local red = rng:NextNumber() < 0.55
	local life = rng:NextNumber(0.5, 1.2)
	local prev = a
	for i = 1, segs do
		local p = a:Lerp(b, i / segs)
		if i < segs then
			p += Vector3.new(
				rng:NextNumber(-1, 1) * sway,
				if flat then 0 else rng:NextNumber(-1, 1) * sway * 0.4,
				rng:NextNumber(-1, 1) * sway
			)
		end
		lineSeg(run, prev, p, red, life)
		prev = p
	end
end

local WRAP_PARTS = {
	"UpperTorso",
	"LowerTorso",
	"RightUpperArm",
	"LeftUpperArm",
	"RightLowerArm",
	"LeftLowerArm",
	"RightUpperLeg",
	"LeftUpperLeg",
	"RightLowerLeg",
	"LeftLowerLeg",
}

-- k = 0..1 intensity, ramps up toward the pop
local function spawnWildLine(run: Run, k: number)
	local root = run.Root.Position
	local r = rng:NextNumber()
	if r < 0.45 then
		-- crackling along the arena floor, radiating from him outward 10-40 studs
		local ang = rng:NextNumber(0, math.pi * 2)
		local len = rng:NextNumber(lerp(10, 16, k), lerp(20, 40, k))
		local r0 = rng:NextNumber(1.5, 6)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local y = run.GroundY + 0.12
		local a = Vector3.new(root.X, y, root.Z) + dir * r0
		jaggedLine(run, a, a + dir * len, math.clamp(math.floor(len / 5), 3, 8), len * 0.045, true)
	elseif r < 0.82 then
		-- an arc wrapping a limb or the torso
		local part = bodyPart(run.Model, WRAP_PARTS[rng:NextInteger(1, #WRAP_PARTS)])
		if not part then
			return
		end
		local segs = 5
		local rad = rng:NextNumber(0.75, 1.15)
		local a0 = rng:NextNumber(0, math.pi * 2)
		local sweep = rng:NextNumber(2.4, 4.2) * (if rng:NextNumber() < 0.5 then 1 else -1)
		local y0 = rng:NextNumber(-0.7, 0.2)
		local rise = rng:NextNumber(0.3, 1.1)
		local pts = {}
		for i = 0, segs do
			local u = i / segs
			local ang = a0 + sweep * u
			pts[i] = part.CFrame:PointToWorldSpace(
				Vector3.new(math.cos(ang) * rad, y0 + rise * u, math.sin(ang) * rad)
			)
		end
		if run.Lines + segs > LINE_CAP then
			return
		end
		local red = rng:NextNumber() < 0.55
		local life = rng:NextNumber(0.5, 1.0)
		for i = 1, segs do
			local jit = Vector3.new(
				rng:NextNumber(-1, 1),
				rng:NextNumber(-1, 1),
				rng:NextNumber(-1, 1)
			) * 0.12
			lineSeg(run, pts[i - 1], pts[i] + jit, red, life)
		end
	else
		-- tall bolt lines shooting up from the arena floor
		local ang = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(5, lerp(12, 24, k))
		local base = Vector3.new(
			root.X + math.cos(ang) * dist,
			run.GroundY + 0.1,
			root.Z + math.sin(ang) * dist
		)
		jaggedLine(
			run,
			base,
			base + Vector3.new(0, rng:NextNumber(7, lerp(10, 17, k)), 0),
			5,
			1.1,
			false
		)
	end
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
	if #run.Rocks >= 5 then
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
local APPLE_SIZES = { 0.9, 0.7, 0.52, 0.34, 0.12 } -- diameter after 0..4 bites (radius 0.45 at the start)
local FLESH_SPOTS = { { 0.22, 0.18 }, { -0.24, 0.1 }, { 0.1, -0.22 }, { -0.05, 0.02 } }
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
	local flesh = mkPart(
		run,
		Vector3.one * 0.05,
		Color3.fromRGB(250, 242, 190),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	flesh.Transparency = 1
	run.Flesh = flesh
	owned(run, flesh)
	run.Apple, run.Stem, run.Leaf = ball, stem, leaf
	run.AppleBorn = os.clock()
	run.AppleSize = 0.05
	-- slight glow: a green point light and sparkles
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(150, 255, 90)
	light.Brightness = 0.5
	light.Range = 6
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
		run.Crumbs:Emit(40)
	end
	sound(run.Root, SOUND_BITE, 0.8, 1.35 + n * 0.08)
	run.Pulse = math.max(run.Pulse, 0.9) -- camera punches in on the chomp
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
		if run.Flesh then
			run.Flesh.Transparency = 1
		end
		Debris:AddItem(apple, 1)
	end
end

-- the mouth target is computed from the Head every frame: just in front of the lips, slightly tilted
local function mouthCF(head: BasePart, s: number): CFrame
	local hs = head.Size
	return head.CFrame
		* CFrame.new(0, -hs.Y * 0.2, -(hs.Z * 0.5 + s * 0.36))
		* CFrame.Angles(math.rad(-14), 0, math.rad(10))
end

local function updateApple(run: Run, t: number, _now: number)
	local ball, stem, leaf = run.Apple, run.Stem, run.Leaf
	local hand = bodyPart(run.Model, "RightHand")
	local head = bodyPart(run.Model, "Head")
	if not ball or not stem or not leaf or not hand then
		return
	end
	local s = run.AppleSize
	local held = hand.CFrame * APPLE_HOLD
	local cf = held
	if head and t >= 1.7 then
		-- hand brings it to the mouth along a small arc, then it is welded to the face for the whole meal
		local mouth = mouthCF(head, s)
		local u = smooth(seg(t, 1.7, 2.3))
		if u >= 1 then
			cf = mouth
		else
			local mix = held:Lerp(mouth, u)
			cf = CFrame.new(mix.Position + Vector3.new(0, math.sin(math.pi * u) * 0.5, 0))
				* (mix - mix.Position)
		end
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
	-- visible bitten chunk: a pale flesh patch on the camera-facing side that moves round with every bite
	local flesh = run.Flesh
	if flesh then
		if run.BitesDone >= 1 then
			local spot = FLESH_SPOTS[math.min(run.BitesDone, #FLESH_SPOTS)]
			flesh.Size = Vector3.new(s * 0.7, s * 0.7, s * 0.3)
			flesh.CFrame = cf * CFrame.new(spot[1] * s, spot[2] * s, -s * 0.36)
			flesh.Transparency = if run.BitesDone >= 4 then 1 else 0
		else
			flesh.Transparency = 1
		end
	end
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

local STRAW = Color3.fromRGB(232, 200, 120)
local STRAW_DARK = Color3.fromRGB(176, 138, 70)
local HAT_BAND = Color3.fromRGB(184, 30, 38)

-- attachment whose emitters belong to the cinematic only (faded and destroyed when it ends)
local function cinAtt(run: Run, part: BasePart, offset: Vector3): Attachment
	local a = attachmentOn(run, part, offset)
	table.insert(run.CinStuff, a)
	return a
end

-- A billowy cloud layer: big soft smoke sprites (no solid parts) that overlap into one irregular mass. `size` is the
-- sprite size in studs; the long life, slow drift and random rotation give wispy, shifting edges.
local function softCloud(
	parent: Instance,
	rate: number,
	size: number,
	life: number,
	speed: number,
	accel: Vector3?
): ParticleEmitter
	local e = newEmitter(parent, {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(WHITE),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.65),
			NumberSequenceKeypoint.new(0.5, size),
			NumberSequenceKeypoint.new(1, size * 1.25),
		}),
		Life = NumberRange.new(life * 0.6, life),
		Rate = rate,
		Speed = NumberRange.new(speed * 0.3, speed),
		Spread = 180,
		Trans = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.28),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Accel = accel or Vector3.new(0, 0.3, 0),
		Light = 0.15,
		RotSpeed = NumberRange.new(-30, 30),
	})
	e.LightInfluence = 0.5
	e.ZOffset = 0.5
	e.Orientation = Enum.ParticleOrientation.FacingCamera
	return e
end

-- an invisible anchor part (moved every frame by updateLook) hosting one cloud emitter that emits from a sphere
-- around it; `rate` is the full rate (scaled up while the look grows in)
local function addCloud(
	run: Run,
	list: { Puff },
	bone: string,
	off: Vector3,
	extent: Vector3,
	kind: number,
	rate: number,
	size: number,
	life: number,
	speed: number,
	seed: Random,
	accel: Vector3?,
	a: number?,
	r: number?
): ParticleEmitter
	local anchor = mkPart(run, extent, WHITE, Enum.Material.SmoothPlastic)
	anchor.Transparency = 1
	local em = softCloud(anchor, 0, size, life, speed, accel)
	em.Shape = Enum.ParticleEmitterShape.Sphere
	em.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	table.insert(list, {
		Part = anchor,
		Bone = bone,
		Off = CFrame.new(off),
		Size = rate,
		Phase = seed:NextNumber(0, 6),
		Kind = kind,
		A = a or 0,
		R = r or 0,
		Squash = 1,
		Em = em,
	})
	return em
end

-- the ring of little clouds is a VERTICAL halo standing behind his back (axis = his facing direction), plus three
-- S-curve cloud streams flowing round the shoulders; persistent, starts growing in during the bounce phase
local function ringForward(root: BasePart): Vector3
	local look = root.CFrame.LookVector
	local f = Vector3.new(look.X, 0, look.Z)
	return if f.Magnitude > 0.01 then f.Unit else -Vector3.zAxis
end

-- soft smoke (pale grey-white sprites, no solid shapes) for the back ring and the shoulder streams
local function smokeEmitter(anchor: Part, rate: number, size: number): ParticleEmitter
	local e = softCloud(anchor, 0, size, 2.0, 0.8, Vector3.zero)
	e.Color = ColorSequence.new(WHITE, Color3.fromRGB(190, 192, 200))
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.55),
		NumberSequenceKeypoint.new(1, size * 1.1),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0.7),
		NumberSequenceKeypoint.new(0.6, 0.82),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(1.4, 2.0)
	e.LightEmission = 0.1
	e.LightInfluence = 0.6
	e.ZOffset = 0
	e.Shape = Enum.ParticleEmitterShape.Sphere
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e:SetAttribute("FullRate", rate)
	return e
end

local function startRing(run: Run, instant: boolean)
	if #run.Ring > 0 or run.Dead then
		return
	end
	local was = run.Persist
	run.Persist = true
	run.RingAt = os.clock() - (if instant then 10 else 0)
	local rnd = Random.new(55)
	local function anchorPart(extent: number): Part
		local anchor = mkPart(run, Vector3.one * extent, WHITE, Enum.Material.SmoothPlastic)
		anchor.Transparency = 1
		return anchor
	end
	-- vertical ring of smoke behind his back: 12 emitters evenly spaced on a circle
	for i = 0, 7 do
		local anchor = anchorPart(0.8)
		table.insert(run.Ring, {
			Anchor = anchor,
			Em = smokeEmitter(anchor, 3.5, rnd:NextNumber(1.0, 1.6)),
			A = i / 8 * math.pi * 2,
			R = rnd:NextNumber(4.1, 4.3),
			Phase = rnd:NextNumber(0, 6),
		})
	end
	-- 3 trailing streams curling off the shoulders: one emitter each, travelling along an S path
	for _, def in { { 1, 1.6 }, { -1, 1.6 } } do
		local anchor = anchorPart(0.8)
		table.insert(run.Streams, {
			Anchor = anchor,
			Em = smokeEmitter(anchor, 4, 1.2),
			Side = def[1],
			Row = def[2],
			Phase = rnd:NextNumber(0, 6) + def[2],
		})
	end
	run.Persist = was
end

local function updateRing(run: Run, now: number)
	local at = run.RingAt
	if not at then
		return
	end
	local grow = smooth((now - at) / 1.2)
	local dt = math.clamp(now - run.LastRing, 0, 0.1)
	run.LastRing = now
	local fwd = ringForward(run.Root)
	local dir = (run.RingDir or fwd):Lerp(fwd, 1 - math.exp(-5 * dt)) -- follows his turning with a lag
	dir = if dir.Magnitude > 0.05 then dir.Unit else fwd
	run.RingDir = dir
	local right = dir:Cross(Vector3.yAxis)
	local rp = run.Root.Position
	local center = rp + Vector3.new(0, 1.4, 0) - dir * 1.6
	local tilt = math.rad(12) -- the ring leans back so, from behind, it frames him as an ellipse
	local upv = Vector3.yAxis * math.cos(tilt) - dir * math.sin(tilt)
	for _, c in run.Ring do
		local a = c.A + now * 0.2
		local nz = math.noise(now * 0.4 + c.Phase, c.A)
		local r = c.R * (1 + 0.05 * math.sin(now * 0.5 + c.Phase) + 0.05 * nz) * (0.4 + 0.6 * grow)
		local pos = center
			+ right * (math.cos(a) * r)
			+ upv * (math.sin(a) * r)
			- dir * (0.35 * math.sin(2 * a + now * 0.7) + 0.3 * nz)
		c.Anchor.CFrame = CFrame.new(pos)
		-- drift the smoke round the ring: tangential acceleration in the ring plane
		local tangent = right * -math.sin(a) + upv * math.cos(a)
		c.Em.Acceleration = tangent * 2.5 + Vector3.new(0, 0.2, 0)
		local rate = c.Em:GetAttribute("FullRate") :: number
		c.Em.Rate = rate * grow
		c.Em.Enabled = grow > 0.02
	end
	for _, c in run.Streams do
		local u = 0.5 + 0.5 * math.sin(now * 0.6 + c.Phase) -- travels back and forth along the S path
		local pos = rp
			+ Vector3.new(0, c.Row, 0)
			+ right * (c.Side * (0.9 + 1.4 * u + 0.5 * math.sin(u * 4 + now * 0.7 + c.Phase)))
			- dir * (0.9 + u * 2.6)
			+ Vector3.yAxis * (0.9 * math.sin(u * 5 + now * 0.9 + c.Phase))
		c.Anchor.CFrame = CFrame.new(pos)
		local rate = c.Em:GetAttribute("FullRate") :: number
		c.Em.Rate = rate * grow
		c.Em.Enabled = grow > 0.02
	end
end

-- his hair turns white on camera: a white copy of the hair surges in over the real one, slipping back twice before it
-- takes, with sparks coming off it. At the end the real hair is left plain white and the copy goes.
local HAIR_TURN = { { 0.55, 0.3 }, { 0.85, 0.2 }, { 0.3, 0.35 }, { 0.65, 0.2 }, { 0, 0.55 } } -- transparency, seconds
local function turnHairWhite(run: Run)
	for _, acc in run.Model:GetChildren() do
		if not (acc:IsA("Accessory") and acc.AccessoryType == Enum.AccessoryType.Hair) then
			continue
		end
		local handle = acc:FindFirstChild("Handle")
		if not (handle and handle:IsA("BasePart")) then
			continue
		end
		local copy = handle:Clone()
		for _, child in copy:GetChildren() do
			if child:IsA("SpecialMesh") then
				child.TextureId = ""
				child.Scale *= 1.02
			else
				child:Destroy() -- welds, attachments and surface maps
			end
		end
		if copy:IsA("MeshPart") then
			copy.TextureID = ""
			copy.Size *= 1.02
		end
		copy.Color = WHITE
		copy.Material = Enum.Material.Neon
		copy.Transparency = 1
		copy.Anchored = false
		copy.CanCollide = false
		copy.CanQuery = false
		copy.CanTouch = false
		copy.Massless = true
		copy.CFrame = handle.CFrame
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = copy
		weld.Parent = copy
		copy.Parent = run.Folder
		addCleanup(run, function()
			copy:Destroy()
		end)
		task.spawn(function()
			for _, step in HAIR_TURN do
				if run.Dead then
					return
				end
				TweenService
					:Create(copy, TweenInfo.new(step[2] * run.S), { Transparency = step[1] })
					:Play()
				TexFx.Glint(handle.Position + rng:NextUnitVector() * 1.5, 3, WHITE, 0.3)
				task.wait(step[2] * run.S)
			end
			if not run.Dead then
				run.Persist = true
				whiten(run, handle, WHITE)
				run.Persist = false
				task.wait(0.45)
				copy:Destroy()
			end
		end)
	end
end

local function applyLook(run: Run, instant: boolean)
	if run.LookAt then
		return
	end
	run.LookAt = os.clock() - (if instant then 10 else 0)
	run.Persist = true -- parts made below belong to the persistent look, not the cinematic
	local model = run.Model
	local head = bodyPart(model, "Head")
	local lower = bodyPart(model, "LowerTorso")

	-- hair accessories + jacket/shorts parts -> white (restored on cleanup). In the cinematic the hair waits for the
	-- finale strike (turnHairWhite); late joiners get it at once.
	for _, acc in if instant then model:GetChildren() else {} do
		if acc:IsA("Accessory") and acc.AccessoryType == Enum.AccessoryType.Hair then
			local handle = acc:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				whiten(run, handle, WHITE) -- plain solid white hair (no clouds, no smoke on the head)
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

	-- no Highlight and no PointLight on purpose: the look must not glow
	local cseed = Random.new(21)
	local old = model:FindFirstChild("AwakenAura")
	if old then
		old:Destroy()
	end

	if head then
		local hs = head.Size
		-- straw hat measured from the Head (real head ~1.2 studs): wide thin brim (1.9x head width) with an upturned
		-- rim, rounded dome crown rising out of the brim centre, red band wrapping its base, darker underside
		local W = hs.X
		local base = CFrame.new(0, hs.Y * 0.5 + 0.02, 0) * CFrame.Angles(math.rad(6), 0, 0)
		local flat = CFrame.Angles(0, 0, math.pi / 2)
		local brimR = W * 0.95
		local function hatPart(
			size: Vector3,
			color: Color3,
			material: Enum.Material,
			shape: Enum.PartType,
			off: CFrame
		)
			local hp = mkPart(run, size, color, material, shape)
			table.insert(run.Hat, { Part = hp, Off = off, Size = size })
		end
		hatPart(
			Vector3.new(0.07, brimR * 1.6, brimR * 1.6),
			STRAW,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder,
			base * flat
		)
		hatPart(
			Vector3.new(0.05, brimR * 2 * 0.97, brimR * 2 * 0.97),
			STRAW_DARK,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder,
			base * CFrame.new(0, -0.05, 0) * flat
		)
		-- upturned rim: 10 short tilted planks closing the outer ring
		local segR = brimR - 0.12
		for i = 0, 9 do
			local a = i / 10 * math.pi * 2
			hatPart(
				Vector3.new(0.3, 0.06, 2 * segR * math.sin(math.pi / 10) * 1.15),
				STRAW,
				Enum.Material.Fabric,
				Enum.PartType.Block,
				base
					* CFrame.new(math.cos(a) * segR, 0.03, math.sin(a) * segR)
					* CFrame.Angles(0, -a, math.rad(14))
			)
		end
		local crownD = W * 0.95
		hatPart(
			Vector3.new(crownD, 1.0, crownD),
			STRAW,
			Enum.Material.Fabric,
			Enum.PartType.Ball,
			base * CFrame.new(0, 0.0, 0)
		)
		hatPart(
			Vector3.new(0.16, crownD * 1.04, crownD * 1.04),
			HAT_BAND,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder,
			base * CFrame.new(0, 0.1, 0) * flat
		)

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

	startRing(run, instant)
	-- small merged clouds on the shoulders and round the feet
	for _, side in { "Right", "Left" } do
		addCloud(
			run,
			run.Clouds,
			side .. "UpperArm",
			Vector3.new(0, 0.4, 0),
			Vector3.new(0.9, 0.9, 0.9),
			3,
			2,
			2.6,
			1.8,
			0.7,
			cseed
		)
		addCloud(
			run,
			run.Clouds,
			side .. "Foot",
			Vector3.new(0, 0, 0),
			Vector3.new(1.3, 0.4, 1.4),
			3,
			2,
			2,
			1.5,
			0.8,
			cseed
		)
	end

	-- purple sash around the waist (12 blocks on an ellipse) with two trailing tails
	if lower then
		for i = 0, 9 do
			local a = i / 10 * math.pi * 2
			local blk =
				mkPart(run, Vector3.new(0.75, 0.3, 0.3), PURPLE, Enum.Material.SmoothPlastic)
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

	-- cloud wisps: small low-rate puffs at the torso, shoulders, elbows, hands, knees and feet
	local wisps: { { string | number } } = {
		{ "UpperTorso", 2, 3.0, 1.8, 0.6 },
		{ "RightHand", 2, 1.6, 1.4, 0.5 },
		{ "LeftHand", 2, 1.6, 1.4, 0.5 },
	}
	for _, w in wisps do
		local part = bodyPart(model, w[1] :: string)
		if part then
			owned(
				run,
				softCloud(part, w[2] :: number, w[3] :: number, w[4] :: number, w[5] :: number)
			)
		end
	end
	run.Persist = false
end

local CLOUD_BONES =
	{ "Head", "UpperTorso", "RightUpperArm", "LeftUpperArm", "RightFoot", "LeftFoot" }

local function groundHeight(run: Run): number
	local hum = run.Model:FindFirstChildOfClass("Humanoid")
	local drop = if hum then hum.HipHeight + run.Root.Size.Y * 0.5 else 3
	return run.Root.Position.Y - drop
end

-- lasting area effect after the cinematic: a ground mist pool (fog emitters + a ring of merged flat puffs) that follows him
local function startMist(run: Run)
	if run.MistAt or run.Dead then
		return
	end
	run.MistAt = os.clock()
	local was = run.Persist
	run.Persist = true
	local seed = Random.new(33)
	for i = 0, 2 do
		local anchor = mkPart(run, Vector3.new(4.5, 0.5, 4.5), WHITE, Enum.Material.SmoothPlastic)
		anchor.Transparency = 1
		local em = softCloud(anchor, 0, 3, 2.2, 0.5, Vector3.new(0, 0.2, 0))
		em.Shape = Enum.ParticleEmitterShape.Sphere
		em.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		table.insert(run.Mist, {
			Part = anchor,
			Bone = "",
			Off = CFrame.identity,
			Size = 2,
			Phase = seed:NextNumber(0, 6),
			Kind = 4,
			A = i / 3 * math.pi * 2,
			R = seed:NextNumber(4.5, 6),
			Squash = 0.2,
			Em = em,
		})
	end
	local plate = mkPart(run, Vector3.new(16, 0.2, 16), WHITE, Enum.Material.SmoothPlastic)
	plate.Transparency = 1
	plate.CFrame = CFrame.new(run.Root.Position.X, groundHeight(run) + 0.3, run.Root.Position.Z)
	run.MistPlate = plate
	newEmitter(plate, {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(246, 246, 250)),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 3.5),
			NumberSequenceKeypoint.new(1, 7),
		}),
		Life = NumberRange.new(3, 4.5),
		Rate = 1.5,
		Speed = NumberRange.new(0.3, 1.2),
		Spread = 25,
		Trans = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.72),
			NumberSequenceKeypoint.new(0.7, 0.82),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Accel = Vector3.new(0, 0.15, 0),
		Light = 0.02,
		RotSpeed = NumberRange.new(-8, 8),
	})
	-- a few slow drifting wisps rising off the pool
	newEmitter(plate, {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(WHITE),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.4),
			NumberSequenceKeypoint.new(1, 2.6),
		}),
		Life = NumberRange.new(3.5, 5),
		Rate = 0.8,
		Speed = NumberRange.new(1, 2.2),
		Spread = 70,
		Trans = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Accel = Vector3.new(0.3, 0.45, 0),
		Light = 0.02,
		RotSpeed = NumberRange.new(-20, 20),
	})
	run.Persist = was
end

local function updateLook(run: Run, now: number)
	local look = run.LookAt
	if not look then
		return
	end
	local grow = smooth((now - look) / 0.7)
	local sc = grow * (1 + 0.1 * math.sin(math.pi * grow))
	local head = bodyPart(run.Model, "Head")
	local lower = bodyPart(run.Model, "LowerTorso")
	local bones: { [string]: BasePart } = {}
	for _, n in CLOUD_BONES do
		local b = bodyPart(run.Model, n)
		if b then
			bones[n] = b
		end
	end
	-- every puff shares the same slow breath and spatially-coherent noise, so each cluster moves as one body
	local breath = 1 + 0.035 * math.sin(now * 1.5)
	for _, p in run.Clouds do
		local bone = bones[p.Bone]
		local em = p.Em
		if not bone or not em then
			continue
		end
		local o = p.Off.Position
		local ph = p.Phase * 0.05
		local nx = math.noise(o.X * 0.7 + now * 0.5, o.Y * 0.7 + ph, 1.7)
		local ny = math.noise(o.Y * 0.7 + now * 0.42, o.Z * 0.7 + ph, 4.3)
		local nz = math.noise(o.Z * 0.7 + now * 0.38, o.X * 0.7 + ph, 8.1)
		local pos = o * sc + Vector3.new(nx, ny, nz) * 0.25
		p.Part.CFrame = bone.CFrame * CFrame.new(pos)
		local rate = p.Size * clamp01(grow) * breath
		em.Rate = rate
		em.Enabled = rate > 0.5
	end
	if head then
		local hb = head.CFrame
		local sway = CFrame.Angles(
			math.sin(now * 2.3) * 0.02 + run.Pulse * 0.04,
			0,
			math.sin(now * 1.7 + 1) * 0.025
		)
		local alive = 0
		for _, h in run.Hat do
			h.Part.Size = h.Size * math.max(sc, 0.001)
			h.Part.CFrame = hb * sway * h.Off
			if h.Part.Parent then
				alive += 1
			end
		end
		run.Model:SetAttribute("AwakenHatParts", alive)
		if run.Model == player.Character then
			player:SetAttribute("AwakenHatParts", alive)
		end
		local grin = run.Grin
		if grin then
			grin.Scale = 1 + 0.08 * math.sin(now * 14) * math.max(0, math.sin(now * 2))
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
	run.LastLook = now
	local mistAt = run.MistAt
	if mistAt then
		local mg = smooth((now - mistAt) / 1.6)
		local rp = run.Root.Position
		local gy = groundHeight(run)
		for _, p in run.Mist do
			local a = p.A + now * 0.12
			local nn = math.noise(now * 0.35 + p.Phase, p.A)
			local r = p.R * (1 + 0.1 * math.sin(now * 0.6 + p.Phase))
			p.Part.CFrame =
				CFrame.new(rp.X + math.cos(a) * r, gy + 0.5 + 0.12 * nn, rp.Z + math.sin(a) * r)
			if p.Em then
				p.Em.Rate = p.Size * mg
				p.Em.Enabled = mg > 0.05
			end
		end
		local plate = run.MistPlate
		if plate then
			plate.CFrame = CFrame.new(rp.X, gy + 0.3, rp.Z)
		end
	end
end

-- ───────────── local-only: camera, GUI, lighting ─────────────
-- The camera is a list of SHOTS (cuts or short smooth blends). Each shot is a few Hermite-eased keys of
-- { angle (deg around the character, 0 = in front, 180 = behind), distance, camera height, look-at height,
--   roll (deg), fov, hand focus (0 = body centre, 1 = right hand) } in design seconds.
type CamKey = { T: number, V: { number } }
type Shot = { T: number, Blend: number, Keys: { CamKey } }

local function K(
	t: number,
	a: number,
	d: number,
	h: number,
	l: number,
	r: number,
	f: number,
	hand: number?
): CamKey
	return { T = t, V = { a, d, h, l, r, f, hand or 0 } }
end

local EXIT0 = 21.65 -- the eased return to the player's own camera starts here and ends at CINEMATIC
local SHOTS: { Shot } = {
	-- (a)+(b) the camera follows the apple as it pops in and drops into his hand
	{
		T = 0,
		Blend = 0.55,
		Keys = {
			K(0, -20, 8, 0.5, 0, -3, 50, 1),
			K(0.8, -24, 7.5, 0.4, 0, -3, 46, 1),
			K(1.7, -30, 9, 0.3, 0, 0, 46, 1),
			K(2.1, -40, 10, 0.4, 0.2, 2, 44, 0.85),
		},
	},
	-- first chomp from his free side so the apple arm does not cover the face
	{
		T = 2.1,
		Blend = 0,
		Keys = { K(2.1, -58, 10, 1.0, 0.2, -6, 40, 0.75), K(2.75, -48, 9, 0.8, 0.2, -5, 38, 0.75) },
	},
	-- low dutch angle for the rest of the eating, moving back as he finishes
	{
		T = 2.75,
		Blend = 0.2,
		Keys = {
			K(2.75, -35, 11, -1.0, 0.4, 7, 44, 0.6),
			K(3.8, -15, 12, -0.8, 0.6, 5, 44, 0.5),
			K(5.0, 25, 15, 0, 1.0, -3, 50, 0),
		},
	},
	-- (c) laugh: in his face so you can see him cracking up, then back off as he goes down
	{
		T = 5.0,
		Blend = 0.45,
		Keys = {
			K(5.0, 16, 10, 0.5, 0, -3, 40, 1),
			K(6.9, -10, 9, 0.2, 0, 3, 38, 1),
			K(8.0, 25, 14, 4, -0.5, -3, 50, 0.7),
		},
	},
	-- (d) on his back while it pours out of him: one long unbroken pull back and up, swinging round him
	{
		T = 8.0,
		Blend = 0.2,
		Keys = {
			K(8.0, 25, 14, 4, -0.5, -3, 50, 0.7),
			K(10.0, 45, 18, 8, -1.5, 3, 58),
			K(12.5, 5, 25, 11, -1.0, -3, 62),
			-- back off for the bolt, come in on his head while the hair turns, then far out to show the size of it
			K(13.1, 60, 27, 12, 1, 3, 66),
			K(13.8, 150, 12, 8, 0, 0, 44, 1),
			K(15.6, 185, 10, 7, 0, 0, 40, 1),
			K(16.3, 140, 32, 36, -1, 0, 70),
			K(17.6, 70, 32, 24, -0.5, 3, 66),
			K(20.0, 0, 24, 6, 1.2, 0, 62),
		},
	},
	-- (f) reveal: stays FAR through the pop so the shockwave rings, dust wave, debris and mist pool all fit in frame
	{
		T = 20.0,
		Blend = 0,
		Keys = {
			K(20.0, 0, 16, 3.2, 1.5, 0, 60),
			K(20.3, 0, 24, 7, 1.8, 0, 64),
			K(20.8, -10, 36, 12, 1.5, 0, 68),
		},
	},
	-- (g) LIMITLESS FREEDOM: keeps drifting out while the title is up, so the whole scene is behind it
	{
		T = 20.8,
		Blend = 0,
		Keys = {
			K(20.8, -10, 36, 12, 1.5, 0, 68),
			K(22.0, 6, 46, 16, 1, 0, 70),
		},
	},
}

local function keyTangent(keys: { CamKey }, i: number, c: number): number
	local n = #keys
	local a, b
	if i == 1 then
		a, b = keys[1], keys[2]
	elseif i == n then
		a, b = keys[n - 1], keys[n]
	else
		a, b = keys[i - 1], keys[i + 1]
	end
	return (b.V[c] - a.V[c]) / math.max(b.T - a.T, 1e-4)
end

local function evalShot(shot: Shot, t: number): { number }
	local keys = shot.Keys
	local n = #keys
	local out: { number } = {}
	if t <= keys[1].T then
		for c = 1, 7 do
			out[c] = keys[1].V[c]
		end
		return out
	elseif t >= keys[n].T then
		for c = 1, 7 do
			out[c] = keys[n].V[c]
		end
		return out
	end
	local i = 1
	for j = 1, n - 1 do
		if t >= keys[j].T then
			i = j
		end
	end
	local a, b = keys[i], keys[i + 1]
	local dt = math.max(b.T - a.T, 1e-4)
	local u = clamp01((t - a.T) / dt)
	local u2, u3 = u * u, u * u * u
	for c = 1, 7 do
		out[c] = (2 * u3 - 3 * u2 + 1) * a.V[c]
			+ (u3 - 2 * u2 + u) * dt * keyTangent(keys, i, c)
			+ (-2 * u3 + 3 * u2) * b.V[c]
			+ (u3 - u2) * dt * keyTangent(keys, i + 1, c)
	end
	return out
end

local function mixP(a: { number }, b: { number }, u: number): { number }
	local out: { number } = {}
	for c = 1, 7 do
		if c == 1 then
			local d = ((b[1] - a[1] + 180) % 360) - 180 -- shortest way round the character
			out[1] = a[1] + d * u
		else
			out[c] = lerp(a[c], b[c], u)
		end
	end
	return out
end

local function flatForward(root: BasePart): Vector3
	local look = root.CFrame.LookVector
	local f = Vector3.new(look.X, 0, look.Z)
	return if f.Magnitude > 0.01 then f.Unit else -Vector3.zAxis
end

-- the player's own behind-the-shoulder pose, in the same parameter space
local function exitParams(run: Run): { number }
	return { 180, 14, 3, 0, 0, run.SavedFov, 0 }
end

-- the camera expressed as shot parameters, so the blend in from the player's camera never cuts through the body
local function paramsFromCamera(root: BasePart, cam: Camera): { number }
	local forward = flatForward(root)
	local right = forward:Cross(Vector3.yAxis)
	local rel = cam.CFrame.Position - root.Position
	local flat = Vector3.new(rel.X, 0, rel.Z)
	local dist = math.clamp(flat.Magnitude, 3, 30)
	local ang = math.deg(math.atan2(rel:Dot(right), rel:Dot(forward)))
	return { ang, dist, math.clamp(rel.Y, -3, 8), 1.5, 0, cam.FieldOfView, 0 }
end

local function camParams(run: Run, t: number): { number }
	local si = 1
	for i = 1, #SHOTS do
		if t >= SHOTS[i].T then
			si = i
		end
	end
	local shot = SHOTS[si]
	local p = evalShot(shot, t)
	if shot.Blend > 0 and t - shot.T < shot.Blend then
		local prev = if si == 1 then run.StartP else evalShot(SHOTS[si - 1], shot.T)
		p = mixP(prev, p, smooth((t - shot.T) / shot.Blend))
	end
	local outA = smooth(seg(t, EXIT0, CINEMATIC))
	if outA > 0 then
		p = mixP(p, exitParams(run), outA)
	end
	return p
end

local function shakeAmp(t: number): number
	if t < T_LAUGH then
		return 0.006 + 0.01 * seg(t, 0, T_LAUGH)
	elseif t < T_HAKI then
		return 0.03 + 0.42 * seg(t, T_STORM - 0.6, T_HAKI) -- steady while the camera is on his face
	elseif t >= T_STRIKE and t < T_BOUNCE then
		-- the bolt hits hard, then it settles so the hair can be seen
		return 0.15 + 1.9 * math.exp(-(t - T_STRIKE) * 2.4) + 0.6 * seg(t, 15.3, T_BOUNCE)
	elseif t < T_BOUNCE then
		return 0.45 + 0.65 * seg(t, T_HAKI, T_BOUNCE)
	elseif t < T_FLASH then
		return 0.8 + 0.5 * seg(t, T_BOUNCE, T_FLASH)
	end
	return 0.05 + 1.6 * math.exp(-(t - T_FLASH) * 5)
end

local function camSample(run: Run, t: number, now: number): (CFrame, number)
	local p = camParams(run, t)
	local root = run.Root
	local forward = flatForward(root)
	local right = forward:Cross(Vector3.yAxis)
	local focus = root.Position
	-- after the apple, a focus weight means his head (the hair close-up)
	local target: BasePart? = if t >= T_LAUGH
		then bodyPart(run.Model, "Head")
		else run.Apple or bodyPart(run.Model, "RightHand")
	if target and p[7] > 0.001 then
		focus = focus:Lerp(target.Position, clamp01(p[7]))
	end
	local a = math.rad(p[1])
	local dir = forward * math.cos(a) + right * math.sin(a)
	local pos = focus + dir * p[2] + Vector3.yAxis * p[3]
	local cf = CFrame.lookAt(pos, focus + Vector3.yAxis * p[4])
		* CFrame.Angles(0, 0, math.rad(p[5]))
	-- handheld sway (more in close shots) plus the beat/impact shake, fading out with the return
	local outA = smooth(seg(t, EXIT0, CINEMATIC))
	local hh = lerp(0.1, 0.03, seg(p[2], 2.5, 8)) * (1 - outA)
	local amp = (shakeAmp(t) + run.Pulse * 0.5) * (1 - outA)
	amp *= (player:GetAttribute("ShakeScale") :: number?) or 1
	local sx = math.noise(now * 31, 0.3) * amp + math.noise(now * 0.8, 1.3) * hh
	local sy = math.noise(now * 29, 7.1) * amp + math.noise(now * 0.7, 5.2) * hh
	local roll = math.rad(math.noise(now * 23, 3.7) * amp * 2 + math.noise(now * 0.6, 9.1) * hh * 3)
	cf = cf * CFrame.new(sx, sy, 0) * CFrame.Angles(0, 0, roll)
	return cf, math.clamp(p[6] - run.Pulse * 5, 20, 100)
end

-- Releases the camera back to the player on EVERY exit path (normal end, cancel, death, respawn, character
-- removed, AwakenEnd, error). Always: BindToRenderStep removed, CameraType Custom, CameraSubject = Humanoid, FOV restored,
-- cam.CFrame put at a sane behind-the-shoulder pose for the frame of the switch, CinematicCamera attribute cleared.
local function restoreCamera(run: Run)
	run.CamActive = false
	if run.CamBound then
		run.CamBound = false
		pcall(function()
			RunService:UnbindFromRenderStep(run.CamName)
		end)
	end
	pcall(function()
		local cam = Workspace.CurrentCamera
		if cam then
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local from = (root.CFrame * CFrame.new(0, 3, 14)).Position
				cam.CFrame = CFrame.lookAt(from, root.Position)
			end
			cam.FieldOfView = run.SavedFov
			if hum then
				cam.CameraSubject = hum
			end
			cam.CameraType = Enum.CameraType.Custom
		end
	end)
	pcall(function()
		player:SetAttribute("CinematicCamera", false)
	end)
end

-- per-frame camera, bound after the default camera so it wins; any error releases the camera instead of leaving
-- it Scriptable
local function camStep(run: Run)
	if run.Dead or not run.CamActive then
		return
	end
	local ok = pcall(function()
		local cam = Workspace.CurrentCamera
		if not cam then
			error("no camera")
		end
		local now = os.clock()
		local t = (now - run.T0) / run.S
		if
			t >= CINEMATIC
			or not run.Model:IsDescendantOf(Workspace)
			or not run.Root:IsDescendantOf(Workspace)
		then
			restoreCamera(run)
			return
		end
		if cam.CameraType ~= Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Scriptable
		end
		local cf, fov = camSample(run, t, now)
		cam.CFrame = cf
		cam.FieldOfView = fov
	end)
	if not ok then
		restoreCamera(run)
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
	bloom.Size = 14
	bloom.Threshold = 1.1
	bloom.Parent = Lighting
	local blur = Instance.new("BlurEffect")
	blur.Name = "AwakenBlur"
	blur.Size = 0
	blur.Parent = Lighting
	run.CC, run.Bloom, run.Blur = owned(run, cc), owned(run, bloom), owned(run, blur)
end

local function updateLocal(run: Run, t: number, dt: number, now: number)
	run.Pulse = math.max(0, run.Pulse - dt * 4.5)

	-- effect strengths
	local haki = seg(t, T_HAKI, T_BOUNCE)
	local dim = smooth(seg(t, 5.0, 6.8)) * (1 - smooth(seg(t, T_BOUNCE, T_BOUNCE + 0.9)))
	local flashDecay = if t >= T_FLASH then math.exp(-(t - T_FLASH) * 6) else 0
	local out = seg(t, 21.6, CINEMATIC)
	local keep = 1 - out

	local top, bottom = run.Top, run.Bottom
	if top and bottom then
		local barIn = smooth((now - run.T0) / 0.6)
		local h = 0.11 * barIn * (1 - smooth(seg(t, 21.3, CINEMATIC)))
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
			:Lerp(Color3.fromRGB(255, 245, 220), seg(t, T_FLASH - 0.1, T_FLASH)) -- stays dark red until the pop
		for _, f in run.VigFrames do
			f.BackgroundColor3 = c
		end
		run.Vignette.GroupTransparency = 1 - clamp01(v * 0.35)
	end
	if run.FlashFrame then
		local a = 0.25 * seg(t, T_FLASH - 0.4, T_FLASH)
		if t >= T_FLASH then
			a = if t < T_FLASH + 0.16
				then 0.3
				else 0.3 * clamp01(1 - (t - T_FLASH - 0.16) / 0.5) ^ 2
		end
		run.FlashFrame.BackgroundTransparency = 1 - a
	end
	if run.Title and run.TitleScale then
		local appear = smooth(seg(t, T_FLASH + 0.35, T_FLASH + 0.7))
		local fadeOut = 1 - seg(t, 21.5, 21.95)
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
		run.CC.Saturation = (-0.3 * dim + 0.05 * flashDecay) * keep
		run.CC.Contrast = (0.2 * dim + 0.2 * haki * (1 - seg(t, T_BOUNCE, T_BOUNCE + 0.5))) * keep
		run.CC.Brightness = (-0.06 * dim + bright + 0.06 * flashDecay) * keep
	end
	if run.Bloom then
		run.Bloom.Intensity = (
			0.05
			+ 0.15 * haki
			+ 0.1 * seg(t, T_BOUNCE, T_FLASH)
			+ 0.2 * flashDecay
			+ 0.1 * run.Pulse
		) * keep
	end
	if run.Blur then
		run.Blur.Size = (run.Pulse * 6 + haki * 2 + 4 * flashDecay) * keep
	end
end

-- ───────────── run lifecycle ─────────────
local function cleanup(run: Run)
	if run.Dead then
		return
	end
	run.Dead = true
	run.Model:SetAttribute("AwakenHatParts", nil)
	if run.Model == player.Character then
		player:SetAttribute("AwakenHatParts", 0)
	end
	if runs[run.Model] == run then
		runs[run.Model] = nil
	end
	if camOwner == run then
		camOwner = nil
	end
	if run.CamActive or run.CamBound then
		restoreCamera(run) -- never leave the camera Scriptable
	end
	for i = #run.Cleanups, 1, -1 do
		local fn = run.Cleanups[i]
		pcall(fn)
	end
	table.clear(run.Cleanups)
end

-- ───────────── transformation aura (layered smoke shells around the whole body) ─────────────
local AURA_PARTS: { { string | number } } = {
	{ "UpperTorso", 16 },
	{ "LowerTorso", 10 },
	{ "Head", 6 },
	{ "RightUpperArm", 7 },
	{ "LeftUpperArm", 7 },
	{ "RightLowerArm", 6 },
	{ "LeftLowerArm", 6 },
	{ "RightUpperLeg", 7 },
	{ "LeftUpperLeg", 7 },
	{ "RightLowerLeg", 6 },
	{ "LeftLowerLeg", 6 },
}

local function kp(t: number, v: number): NumberSequenceKeypoint
	return NumberSequenceKeypoint.new(t, v)
end

local function auraColors(mode: number): (ColorSequence, NumberSequence)
	if mode == 1 then -- haki: dark red fading to black smoke
		return ColorSequence.new(Color3.fromRGB(105, 14, 18), Color3.fromRGB(10, 8, 10)),
			NumberSequence.new({ kp(0, 0.35), kp(0.6, 0.6), kp(1, 1) })
	elseif mode == 2 then -- bounce: white clouds
		return ColorSequence.new(WHITE), NumberSequence.new({ kp(0, 0.3), kp(0.6, 0.6), kp(1, 1) })
	end
	return ColorSequence.new(Color3.fromRGB(215, 225, 215)),
		NumberSequence.new({ kp(0, 0.7), kp(1, 1) })
end

local function setAuraMode(run: Run, mode: number)
	run.AuraMode = mode
	local col, tr = auraColors(mode)
	for _, a in run.AuraEms do
		a.E.Color = col
		a.E.Transparency = tr
	end
	local d = run.DustEm
	if d then
		d.Color = col
		d.Transparency = tr
	end
end

local function startAura(run: Run)
	local col, tr = auraColors(0)
	for _, def in AURA_PARTS do
		local part = bodyPart(run.Model, def[1] :: string)
		if part then
			local e = newEmitter(part, {
				Texture = TEX_SMOKE,
				Color = col,
				Size = NumberSequence.new(1, 2),
				Life = NumberRange.new(0.9, 1.5),
				Rate = 0,
				Speed = NumberRange.new(1, 3),
				Spread = 25,
				Trans = tr,
				Accel = Vector3.new(0, 1.2, 0),
				Light = 0,
			})
			-- ellipsoid shell around the limb, particles drift outward
			e.Shape = Enum.ParticleEmitterShape.Sphere
			e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
			e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
			table.insert(run.CinStuff, e)
			addCleanup(run, function()
				e:Destroy()
			end)
			table.insert(run.AuraEms, { E = e, Base = def[2] :: number })
		end
	end
	-- ground dust: a flat invisible plate under him that kicks up dust
	local plate = mkPart(run, Vector3.new(13, 0.2, 13), WHITE, Enum.Material.SmoothPlastic)
	plate.Transparency = 1
	plate.CFrame = CFrame.new(run.Root.Position.X, run.GroundY + 0.25, run.Root.Position.Z)
	run.DustEm = newEmitter(plate, {
		Texture = TEX_SMOKE,
		Color = col,
		Size = NumberSequence.new({ kp(0, 1), kp(1, 3.2) }),
		Life = NumberRange.new(1, 1.8),
		Rate = 0,
		Speed = NumberRange.new(1.5, 4.5),
		Spread = 20,
		Trans = tr,
		Accel = Vector3.new(0, 1, 0),
		Light = 0,
	})
	run.AuraMode = 0
end

local function auraLevel(t: number): number
	if t < T_STORM then
		return 0 -- nothing round him while he takes out and eats the apple
	elseif t < T_HAKI then
		return 0.22 + 0.25 * seg(t, T_LAUGH, T_HAKI)
	elseif t < T_BOUNCE then
		return 0.5 + 0.5 * seg(t, T_HAKI, T_BOUNCE) ^ 1.2
	elseif t < T_FLASH then
		return 0.85
	end
	return 0
end

local function updateAura(run: Run, t: number)
	if run.CinFading then
		return
	end
	local level = auraLevel(t)
	local sz = (0.7 + 1.5 * level) * (if run.AuraMode == 2 then 1.5 else 1) -- bigger, softer white sprites in the bounce phase
	local size = NumberSequence.new({ kp(0, sz * 0.6), kp(1, sz * 1.6) })
	local speed = NumberRange.new(1 + level * 3, 2 + level * 6)
	local mul = if run.AuraMode == 2 then 0.35 else 1
	for _, a in run.AuraEms do
		a.E.Rate = a.Base * level * mul
		a.E.Size = size
		a.E.Speed = speed
	end
	if run.DustEm then
		run.DustEm.Rate = 22 * level
	end
end

-- debris chunks thrown up by the pop; they arc, land, and fade out (all in run.Cin)
local function throwDebris(run: Run, now: number)
	local root = run.Root.Position
	for _ = 1, 14 do
		local sz = rng:NextNumber(0.35, 1.1)
		local part = mkPart(
			run,
			Vector3.new(sz, sz * rng:NextNumber(0.6, 1), sz * rng:NextNumber(0.7, 1.2)),
			Color3.fromRGB(
				rng:NextInteger(95, 130),
				rng:NextInteger(88, 118),
				rng:NextInteger(80, 108)
			),
			Enum.Material.Slate
		)
		local ang = rng:NextNumber(0, math.pi * 2)
		local rad = rng:NextNumber(2.5, 12)
		local out = rng:NextNumber(5, 20)
		table.insert(run.Flying, {
			Part = part,
			Pos = Vector3.new(
				root.X + math.cos(ang) * rad,
				run.GroundY + 0.3,
				root.Z + math.sin(ang) * rad
			),
			Vel = Vector3.new(math.cos(ang) * out, rng:NextNumber(20, 36), math.sin(ang) * out),
			Spin = Vector3.new(rng:NextNumber(-5, 5), rng:NextNumber(-5, 5), rng:NextNumber(-5, 5)),
			Born = now,
			Landed = 0,
		})
	end
end

-- 16 horizontal emitters fire a ring of dust racing out to ~110 studs
local function dustWave(run: Run)
	local plate = mkPart(run, Vector3.new(2, 0.2, 2), WHITE, Enum.Material.SmoothPlastic)
	plate.Transparency = 1
	plate.CFrame = CFrame.new(run.Root.Position.X, run.GroundY + 0.5, run.Root.Position.Z)
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local att = Instance.new("Attachment")
		att.CFrame = CFrame.fromMatrix(Vector3.zero, out:Cross(Vector3.yAxis), out)
		att.Parent = plate
		local e = newEmitter(att, {
			Texture = TEX_SMOKE,
			Color = ColorSequence.new(Color3.fromRGB(232, 228, 220)),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 4),
				NumberSequenceKeypoint.new(1, 12),
			}),
			Life = NumberRange.new(1.2, 1.7),
			Rate = 0,
			Speed = NumberRange.new(60, 90),
			Spread = 10,
			Trans = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(0.5, 0.72),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Light = 0.02,
			RotSpeed = NumberRange.new(-20, 20),
		})
		e:Emit(7)
	end
	Debris:AddItem(plate, 3)
end

local function flashMoment(run: Run)
	local root = run.Root
	sound(root, SOUND_BASS, 2.0, 0.3)
	sound(root, SOUND_WHOOSH, 1.0, 0.45)
	applyLook(run, false)
	run.Mode = 2
	local rumble = run.Rumble
	if rumble then
		rumble:Stop()
	end
	local now = os.clock()
	-- short, soft pop sphere (no neon)
	local sphere =
		mkPart(run, Vector3.one * 2, WHITE, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	sphere.Position = root.Position
	sphere.Transparency = 0.6
	TweenService:Create(
		sphere,
		TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * 70, Transparency = 1 }
	):Play()
	Debris:AddItem(sphere, 0.6)
	-- three pale ground shockwave rings racing out to the edge of the arena
	local PALE = Color3.fromRGB(246, 246, 252)
	groundRing(run, 120, PALE, 1.5, 0.3, 2)
	task.delay(0.14, function()
		if not run.Dead then
			groundRing(run, 105, PALE, 1.2, 0.25, 2)
		end
	end)
	task.delay(0.3, function()
		if not run.Dead then
			groundRing(run, 85, WHITE, 1.0, 0.2, 2)
		end
	end)
	dustWave(run)
	throwDebris(run, now)
	-- brief, soft impact frame + shake for everyone near the arena centre (the local cinematic has its own camera shake)
	local lp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if lp and lp:IsA("BasePart") and (lp.Position - root.Position).Magnitude < 160 then
		ImpactFrame.Flash(0.3, Color3.fromRGB(255, 248, 235))
		ImpactFrame.Shake(3.5)
		ImpactFrame.FovPunch(10, 0.4)
	end
	setAuraMode(run, 2)
	for _, a in run.AuraEms do
		a.E:Emit(5)
	end
	if run.DustEm then
		run.DustEm:Emit(40)
	end
	if run.FootPuff then
		run.FootPuff:Emit(50)
	end
	for _ = 1, 4 do
		spawnCrack(run, true, LINE_RED)
	end
	for _, rock in run.Rocks do
		local d = rock.Part.Position - root.Position
		d = Vector3.new(d.X, math.abs(d.Y) * 0.3 + 3, d.Z)
		rock.Blast = (if d.Magnitude > 0.1 then d.Unit else Vector3.yAxis) * rng:NextNumber(18, 34)
		rock.BlastAt = os.clock()
	end
	run.Pulse = 1.6
end

-- one rubber hop touched down: white cloud puff + soft shockwave ring + drum
local function land(run: Run, t: number)
	if t - run.LastLand < 0.3 or run.Dead then
		return
	end
	run.LastLand = t
	if run.FootPuff then
		run.FootPuff:Emit(18)
	end
	if run.DustEm then
		run.DustEm:Emit(14)
	end
	groundRing(run, 9 + 5 * seg(t, T_BOUNCE, T_FLASH), WHITE, 0.45, 0.35, 1.5)
	sound(run.Root, SOUND_BASS, 1.0, 0.85)
	run.Pulse = math.max(run.Pulse, 0.6)
end

local function startHaki(run: Run)
	setAuraMode(run, 1)
end

local function startBounce(run: Run)
	startRing(run, false) -- the ring of little clouds grows in during the bounce phase
	run.Mode = 2
	-- haki turns into white cloud: the smoke shells, dust and a big foot puff all go white
	setAuraMode(run, 2)
	local att = cinAtt(run, run.Root, Vector3.new(0, -2.8, 0))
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
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Light = 0.05,
		Direction = Enum.NormalId.Top,
	})
	newEmitter(cinAtt(run, run.Root, Vector3.new(0, -1, 0)), {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(WHITE),
		Size = NumberSequence.new({ kp(0, 1.4), kp(1, 3) }),
		Life = NumberRange.new(0.9, 1.5),
		Rate = 5,
		Speed = NumberRange.new(3, 7),
		Spread = 180,
		Trans = NumberSequence.new({ kp(0, 0.55), kp(1, 1) }),
		Light = 0.04,
	})
end

-- cinematic leftovers (ground cracks, rocks, bolts, rings, apple bits, aura emitters) fade and are destroyed so
-- only the persistent look remains
local function fadeCinematic(run: Run)
	if run.CinFading then
		return
	end
	run.CinFading = true
	for _, inst in run.CinStuff do
		if inst:IsA("ParticleEmitter") then
			inst.Enabled = false
			inst.Rate = 0
		elseif inst:IsA("Attachment") then
			for _, c in inst:GetChildren() do
				if c:IsA("ParticleEmitter") then
					c.Enabled = false
					c.Rate = 0
				end
			end
		end
	end
	if run.DustEm then
		run.DustEm.Enabled = false
		run.DustEm.Rate = 0
	end
	for _, inst in run.Cin:GetChildren() do
		if inst:IsA("BasePart") and inst.Transparency < 1 then
			TweenService:Create(inst, TweenInfo.new(0.7), { Transparency = 1 }):Play()
		end
	end
end

local function endCinematic(run: Run)
	if run.CinOver then
		return
	end
	run.CinOver = true
	fadeCinematic(run)
	startMist(run)
	table.clear(run.Rocks)
	table.clear(run.AuraEms)
	run.FootPuff = nil
	run.Aura = nil
	run.DustEm = nil
	local cin = run.Cin
	task.delay(0.8, function()
		cin:Destroy()
	end)
	for _, inst in run.CinStuff do
		Debris:AddItem(inst, 2.5)
	end
	table.clear(run.CinStuff)
end

-- ───────────── the laugh: face swap ─────────────
-- an open laughing face painted over the head front for the whole laugh: skin patch hiding the normal face, closed
-- arched "^ ^" eyes, tears, and a big open mouth (teeth + tongue) that opens and closes with the laugh tremor
local function makeLaughFace(run: Run)
	local head = bodyPart(run.Model, "Head")
	if not head or run.LaughGui then
		return
	end
	local sg = Instance.new("SurfaceGui")
	sg.Name = "AwakenLaughFace"
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(200, 200)
	sg.LightInfluence = 0
	sg.Parent = head
	run.LaughGui = owned(run, sg)
	local function frame(
		parent: Instance,
		color: Color3,
		pos: UDim2,
		size: UDim2,
		anchor: Vector2,
		round: number
	)
		local f = Instance.new("Frame")
		f.AnchorPoint = anchor
		f.Position = pos
		f.Size = size
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		if round > 0 then
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(round, 0)
			c.Parent = f
		end
		f.Parent = parent
		return f
	end
	frame(sg, head.Color, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Vector2.zero, 0)
	for _, ex in { 0.3, 0.7 } do
		local eye = Instance.new("TextLabel")
		eye.AnchorPoint = Vector2.new(0.5, 0.5)
		eye.Position = UDim2.fromScale(ex, 0.38)
		eye.Size = UDim2.fromScale(0.3, 0.3)
		eye.BackgroundTransparency = 1
		eye.Text = "^"
		eye.Font = Enum.Font.GothamBlack
		eye.TextScaled = true
		eye.TextColor3 = Color3.fromRGB(25, 15, 15)
		eye.Parent = sg
	end
	local mouth = frame(
		sg,
		Color3.fromRGB(70, 8, 18),
		UDim2.fromScale(0.5, 0.68),
		UDim2.fromScale(0.62, 0.2),
		Vector2.new(0.5, 0.5),
		0.5
	)
	frame(
		mouth,
		WHITE,
		UDim2.fromScale(0.5, 0.03),
		UDim2.fromScale(0.86, 0.34),
		Vector2.new(0.5, 0),
		0.3
	)
	frame(
		mouth,
		Color3.fromRGB(240, 100, 125),
		UDim2.fromScale(0.5, 0.98),
		UDim2.fromScale(0.5, 0.42),
		Vector2.new(0.5, 1),
		0.5
	)
	run.LaughMouth = mouth
	for _, tx in { 0.22, 0.78 } do
		table.insert(
			run.LaughTears,
			frame(
				sg,
				Color3.fromRGB(140, 205, 255),
				UDim2.fromScale(tx, 0.5),
				UDim2.fromScale(0.07, 0.11),
				Vector2.new(0.5, 0.5),
				0.5
			)
		)
	end
end

local function endLaughFace(run: Run)
	if run.LaughGui then
		run.LaughGui:Destroy()
		run.LaughGui = nil
		run.LaughMouth = nil
		table.clear(run.LaughTears)
	end
end

local function updateLaughFace(run: Run, t: number, now: number)
	local mouth = run.LaughMouth
	if not mouth then
		return
	end
	local env = smooth(seg(t, 5.2, 6.2))
	local open = 0.18 + 0.3 * env + 0.12 * env * math.sin(now * math.pi * 16) -- 8 Hz chatter
	mouth.Size =
		UDim2.fromScale(0.62 + 0.04 * env * math.sin(now * math.pi * 16), math.max(open, 0.12))
	for i, tear in run.LaughTears do
		local u = (now * 0.9 + i * 0.47) % 1
		tear.Position = UDim2.fromScale(if i == 1 then 0.22 else 0.78, 0.5 + 0.22 * u)
		tear.BackgroundTransparency = if t < 6.0 then 1 else u * u
	end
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
			local ok, err = pcall(e.Fn) -- one failing effect must not take the rest of the cinematic down
			if not ok then
				warn("[Awakening] event at", e.T, "failed:", err)
				player:SetAttribute("AwakeningErr", string.format("%.2f: %s", e.T, tostring(err)))
			end
			if run.Dead then
				return
			end
		end
	end

	if not run.LookOnly and t < CINEMATIC + 0.5 then
		updateApple(run, t, now)
		updateLaughFace(run, t, now)
		-- rumble swells while the world dims
		local rumble = run.Rumble
		if rumble and rumble.IsPlaying then
			rumble.Volume = 0.2 + 1.4 * seg(t, T_LAUGH, T_BOUNCE) ^ 1.3
			rumble.PlaybackSpeed = 0.28 + 0.2 * seg(t, T_LAUGH, T_BOUNCE)
		end
		-- debris from the pop: arc, land, fade
		for i = #run.Flying, 1, -1 do
			local f = run.Flying[i]
			local age = now - f.Born
			if f.Landed > 0 then
				f.Part.Transparency = clamp01((now - f.Landed - 0.4) / 0.9)
				if now - f.Landed > 1.4 then
					f.Part:Destroy()
					table.remove(run.Flying, i)
				end
				continue
			end
			local pos = f.Pos + f.Vel * age - Vector3.new(0, 45 * age * age, 0)
			local floorY = run.GroundY + 0.3
			local rot = CFrame.Angles(f.Spin.X * age, f.Spin.Y * age, f.Spin.Z * age)
			if pos.Y <= floorY and age > 0.1 then
				f.Landed = now
				pos = Vector3.new(pos.X, floorY, pos.Z)
			end
			f.Part.CFrame = CFrame.new(pos) * rot
		end
		if run.CinStuff[1] then
			updateAura(run, t)
		end
		-- haki gone wild: red and black lines on the arena floor and around him, ramping up toward the pop
		if t >= T_HAKI and t < T_FLASH + 0.1 then
			local k = clamp01((t - T_HAKI) / (T_FLASH + 0.1 - T_HAKI)) ^ 1.2
			if now - run.LastBolt >= lerp(0.16, 0.05, k) then
				run.LastBolt = now
				spawnWildLine(run, k)
				if k > 0.5 then
					spawnWildLine(run, k)
				end
			end
		end
		-- floating rocks
		if t >= 9.3 and t < T_FLASH - 0.5 and now - run.LastRock >= 0.28 * run.S then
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

	-- hand back to the normal fight stance: keep the hero pose until the server leaves "Awakening", then fade it out
	-- slowly while the locomotion FightStance fades in underneath (our own stance track holds the base meanwhile)
	if
		not run.LookOnly
		and not run.PoseOut
		and t >= CINEMATIC
		and (state ~= "Awakening" or t >= CINEMATIC + 1)
	then
		run.PoseOut = true
		stopClip(run, "AwakenPose", 0.6)
		task.delay(0.6, function()
			stopClip(run, "FightStance", 0.5)
		end)
	end
	if t >= EXIT0 then
		fadeCinematic(run)
	end
	if t >= CINEMATIC + 0.2 then
		endCinematic(run)
	end
	updateRing(run, now)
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
	local cin = Instance.new("Folder")
	cin.Name = "Cinematic"
	cin.Parent = folder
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
		Lines = 0,
		LastRock = 0,
		LastLand = -10,
		Mode = 1,
		BitesDone = 0,
		Tracks = {},
		AppleBorn = 0,
		AppleSize = 0.05,
		Clouds = {},
		Ring = {},
		LaughTears = {},
		Streams = {},
		LastRing = 0,
		LastLook = 0,
		Mist = {},
		Flying = {},
		PoseOut = false,
		Sash = {},
		VigFrames = {},
		Persist = false,
		Cin = cin,
		CinStuff = {},
		CinFading = false,
		CinOver = false,
		AuraEms = {},
		AuraMode = 0,
		Hat = {},
		StartP = { 180, 12, 3, 1.5, 0, 70, 0 },
		CamName = "AwakeningCam" .. tostring(os.clock()),
		CamBound = false,
		SavedType = if cam then cam.CameraType else Enum.CameraType.Custom,
		SavedFov = if cam
				and cam.FieldOfView >= 50
				and cam.FieldOfView <= 90
			then cam.FieldOfView
			else 70,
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
		run.PoseOut = true
		startMist(run)
		return
	end

	if isLocal and cam then
		makeGui(run)
		makeLighting(run)
		if camOwner and camOwner ~= run then
			cleanup(camOwner)
		end
		camOwner = run
		run.StartP = paramsFromCamera(root, cam)
		player:SetAttribute("CinematicCamera", true) -- before Scriptable so the Locomotion watchdog stays quiet
		cam.CameraType = Enum.CameraType.Scriptable
		run.CamActive = true
		run.CamBound = true
		RunService:BindToRenderStep(run.CamName, Enum.RenderPriority.Camera.Value + 1, function()
			camStep(run)
		end)
	end

	-- ── soundtrack: laugh when he starts laughing, music from the apple to its own end, haki over the storm ──
	if run.IsLocal then -- only the player whose ultimate it is hears the soundtrack
		local ids = require(Shared.Cosmetics.AssetIds).SpeedUlt
		local function track(at: number, id: string, volume: number, fadeAt: number, endAt: number)
			if id == "" then
				return
			end
			local playing: Sound? = nil
			schedule(run, at, function()
				local made = Instance.new("Sound")
				made.SoundId = id
				made.Volume = volume
				made.Parent = game:GetService("SoundService") -- not in the world: the camera distance cannot quieten it
				made:Play()
				playing = owned(run, made)
			end)
			schedule(run, fadeAt, function()
				if playing then
					TweenService:Create(
						playing,
						TweenInfo.new(
							(endAt - fadeAt) * run.S,
							Enum.EasingStyle.Sine,
							Enum.EasingDirection.In
						),
						{ Volume = 0 }
					):Play()
				end
			end)
		end
		track(T_LAUGH + 0.25, ids.AfterApple, 1.6, 17.2, 18)
		track(4.4, ids.Music, 1.4, 19.1, 20.9) -- full until the last couple of seconds, then eases out
		track(8.0, ids.Scene, 1.1, 12.3, 12.6)
		track(T_HAIR, ids.Scene, 1.15, 19, 20.1) -- the haki hits again as the hair turns
	end

	-- ── timeline (design seconds) ──
	if not lookOnly then
		schedule(run, T_STORM, function()
			local seconds = (T_FLASH - T_STORM) * run.S
			addCleanup(
				run,
				AwakenStorm.Start(run.Root, run.GroundY, seconds, run.IsLocal, function(k: number)
					run.Pulse = math.max(run.Pulse, 0.35 + 0.5 * k) -- the camera thumps with his heart
				end)
			)
		end)
	end
	-- every transition: the next clip starts at the boundary with a 0.3-0.5 s fade-in while the previous clip keeps
	-- playing its tail (which already contains the next clip's opening pose) and fades out over the same time
	schedule(run, 0, function()
		playClip(run, "FightStance", 0.1) -- holds the base stance under the cinematic (locomotion stops its own)
		playClip(run, "AwakenApple", 0.4)
	end)
	schedule(run, 0.3, function()
		startAura(run)
	end)
	schedule(run, 0.15, function()
		makeApple(run)
	end)
	schedule(run, T_EAT, function()
		stopClip(run, "AwakenApple", 0.35)
		local eat = playClip(run, "AwakenEat", 0.35)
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
	schedule(run, 4.4, function()
		dropApple(run)
	end)
	schedule(run, T_LAUGH, function()
		stopClip(run, "AwakenEat", 0.4)
		playClip(run, "AwakenLaugh", 0.4)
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
	schedule(run, 5.2, function()
		makeLaughFace(run)
	end)
	schedule(run, T_HAKI, function()
		endLaughFace(run)
		stopClip(run, "AwakenLaugh", 0.5)
		playClip(run, "AwakenCharge", 0.5)
		startHaki(run)
		sound(root, SOUND_BASS, 1.4, 0.4)
	end)
	for _, ct in { 9.3, 9.9, 10.5, 11.1, 11.7, 12.2 } do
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
		stopClip(run, "AwakenCharge", 0.5)
		local b = playClip(run, "AwakenBounce", 0.5)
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
	schedule(run, T_REVEAL, function()
		stopClip(run, "AwakenBounce", 0.3)
		playClip(run, "AwakenReveal", 0.3)
	end)
	schedule(run, T_FLASH + 0.1, function()
		flashMoment(run) -- the pop: lands on the launch of the Reveal clip (coil peaks at 16.0, apex ~16.22)
	end)
	schedule(run, T_STRIKE, function()
		sound(root, SOUND_BASS, 2.4, 0.26)
		sound(root, SOUND_WHOOSH, 1.2, 0.3)
		run.Pulse = 1.4
		addCleanup(
			run,
			AwakenStorm.Finale(run.Root, run.GroundY, (T_BOUNCE - T_STRIKE) * run.S, run.Model)
		)
	end)
	schedule(run, T_HAIR, function()
		turnHairWhite(run)
	end)
	schedule(run, T_POSE, function()
		stopClip(run, "AwakenReveal", 0.4)
		playClip(run, "AwakenPose", 0.4)
	end)
end

-- ───────────── events ─────────────
Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Awaken" then
		local model, duration = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and model:GetAttribute("StreamerId") == "ishow_speed" -- other streamers own their cinematic
		then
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

-- the character was removed or respawned: hand the camera back immediately
local function releaseCameraOwner()
	local owner = camOwner
	if owner then
		cleanup(owner)
	end
end
player.CharacterRemoving:Connect(releaseCameraOwner)
player.CharacterAdded:Connect(releaseCameraOwner)

-- Late joiners: models that are already awakened get the persistent look (no cinematic).
local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function check()
		if
			model:GetAttribute("Awakened") == true
			and model:GetAttribute("StreamerId") == "ishow_speed" -- the straw hat is his alone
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
