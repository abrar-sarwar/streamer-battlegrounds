--!strict
-- AWAKENING ULTIMATE "LIMITLESS FREEDOM" presentation (client only; the server owns invulnerability/freeze).
-- Driven by Fx events "Awaken"(model, duration) and "AwakenEnd"(model). One Run object per awakening holds a
-- cleanup list; everything (parts, emitters, GUI, lighting, camera, hair recolor) is undone through it.
-- World effects play for every client watching the model; camera / GUI / lighting only for the local player.
-- All sounds are placeholder built-ins (rbxasset://sounds/*).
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

local CINEMATIC = 10 -- design seconds; real time is scaled by duration / CINEMATIC
local FLASH_T = 8.2
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 80)
local RED = Color3.fromRGB(255, 30, 30)
local BLACK = Color3.fromRGB(10, 10, 14)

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
	LastT: number,
	LastBolt: number,
	LastRock: number,
	BitesDone: number,
	Tracks: { [string]: AnimationTrack },
	-- apple
	Apple: Part?,
	Leaf: Part?,
	Stem: Part?,
	Crumbs: ParticleEmitter?,
	-- emitters
	Aura: ParticleEmitter?,
	Ground: ParticleEmitter?,
	Highlight: Highlight?,
	-- transformed look
	LookAt: number?,
	Halo: { Part },
	HaloDisc: Part?,
	HaloRing: Part?,
	-- local-only
	Camera: Camera?,
	SavedType: Enum.CameraType,
	SavedFov: number,
	StartCF: CFrame,
	CamActive: boolean,
	LastCF: CFrame,
	Gui: ScreenGui?,
	Top: Frame?,
	Bottom: Frame?,
	Vignette: CanvasGroup?,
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

local function playClip(run: Run, name: string, speed: number)
	local t = loadTrack(run, name)
	if t then
		t:Play(0.12, 1, speed)
	end
end

local function stopClip(run: Run, name: string, fade: number)
	local t = run.Tracks[name]
	if t and t.IsPlaying then
		t:Stop(fade)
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

local function boltSegments(run: Run, a: Vector3, b: Vector3, red: boolean)
	local dir = b - a
	local segs = 4
	local prev = a
	for i = 1, segs do
		local p = a + dir * (i / segs)
		if i < segs then
			p += Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * (dir.Magnitude * 0.13)
		end
		local len = math.max((p - prev).Magnitude, 0.05)
		local width = if red then 0.1 else 0.2
		local part = mkPart(
			run,
			Vector3.new(width, width, len),
			if red then RED else BLACK,
			if red then Enum.Material.Neon else Enum.Material.SmoothPlastic
		)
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
	"UpperTorso",
	"Head",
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
	local armHug = src.Name ~= "UpperTorso" and src.Name ~= "Head" and rng:NextNumber() < 0.6
	local d = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 1), rng:NextNumber(-1, 1))
	d = if d.Magnitude < 0.01 then Vector3.yAxis else d.Unit
	local len = if armHug then rng:NextNumber(1.2, 2.6) else rng:NextNumber(4, 8)
	boltSegments(run, origin, origin + d * len, rng:NextNumber() < 0.55)
end

local function spawnCrack(run: Run, longer: boolean)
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
	local glow = mkPart(run, Vector3.new(0.18, 0.06, 0.1), RED, Enum.Material.Neon)
	local cf = CFrame.lookAt(center, center + Vector3.new(math.cos(ang), 0, math.sin(ang)))
	dark.CFrame = cf
	glow.CFrame = cf * CFrame.new(0, 0.01, 0)
	local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(dark, info, { Size = Vector3.new(0.5, 0.05, len) }):Play()
	TweenService:Create(glow, info, { Size = Vector3.new(0.18, 0.06, len) }):Play()
	-- fade the glow once the crack has settled; keep the dark scar for the cinematic
	task.delay(2.5, function()
		if glow.Parent then
			TweenService:Create(glow, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(glow, 4.5)
	Debris:AddItem(dark, 12)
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

-- ───────────── apple ─────────────
local APPLE_SIZES = { 0.95, 0.68, 0.42, 0.2 }
local function makeApple(run: Run)
	local hand = bodyPart(run.Model, "RightHand")
	if not hand then
		return
	end
	local function appleBit(
		size: Vector3,
		color: Color3,
		shape: Enum.PartType,
		offset: CFrame
	): Part
		local p = Instance.new("Part")
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Massless = true
		p.Size = size
		p.Color = color
		p.Shape = shape
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = hand.CFrame * offset
		return p
	end
	local ball = appleBit(
		Vector3.one * 0.05,
		Color3.fromRGB(210, 25, 30),
		Enum.PartType.Ball,
		CFrame.new(0, -0.45, 0)
	)
	ball.Name = "AwakenApple"
	local stem = appleBit(
		Vector3.new(0.07, 0.3, 0.07),
		Color3.fromRGB(110, 70, 35),
		Enum.PartType.Block,
		CFrame.new(0, -0.45 + 0.5, 0)
	)
	local leaf = appleBit(
		Vector3.new(0.3, 0.05, 0.16),
		Color3.fromRGB(70, 170, 60),
		Enum.PartType.Block,
		CFrame.new(0.17, -0.45 + 0.55, 0) * CFrame.Angles(0, 0, math.rad(25))
	)
	stem.Transparency = 1
	leaf.Transparency = 1
	for _, pair in { { ball, hand }, { stem, ball }, { leaf, ball } } :: { { BasePart } } do
		local w = Instance.new("WeldConstraint")
		w.Part0 = pair[1]
		w.Part1 = pair[2]
		w.Parent = pair[1]
	end
	ball.Parent = run.Model
	stem.Parent = run.Model
	leaf.Parent = run.Model
	owned(run, ball)
	owned(run, stem)
	owned(run, leaf)
	run.Apple, run.Stem, run.Leaf = ball, stem, leaf
	local att = Instance.new("Attachment")
	att.Parent = ball
	run.Crumbs = newEmitter(att, {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(Color3.fromRGB(230, 40, 40), Color3.fromRGB(255, 240, 200)),
		Size = NumberSequence.new(0.22, 0),
		Life = NumberRange.new(0.4, 0.7),
		Rate = 0,
		Speed = NumberRange.new(5, 10),
		Spread = 180,
		Trans = NumberSequence.new(0, 1),
		Accel = Vector3.new(0, -30, 0),
	})
	-- pop out of the pocket
	TweenService:Create(
		ball,
		TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = Vector3.one * APPLE_SIZES[1] }
	):Play()
	TweenService:Create(stem, TweenInfo.new(0.3), { Transparency = 0 }):Play()
	TweenService:Create(leaf, TweenInfo.new(0.3), { Transparency = 0 }):Play()
	sound(run.Root, SOUND_WHOOSH, 0.4, 1.6)
end

local function bite(run: Run, n: number)
	if run.BitesDone >= n then
		return
	end
	run.BitesDone = n
	local apple = run.Apple
	if apple and apple.Parent then
		TweenService:Create(apple, TweenInfo.new(0.12), { Size = Vector3.one * APPLE_SIZES[n + 1] })
			:Play()
		if n == 1 and run.Leaf then
			run.Leaf.Transparency = 1
		elseif n == 2 and run.Stem then
			run.Stem.Transparency = 1
		end
	end
	if run.Crumbs then
		run.Crumbs:Emit(10)
	end
	sound(run.Root, SOUND_BITE, 0.7, 1.5 + n * 0.1)
	run.Pulse = math.max(run.Pulse, 0.3)
end

-- ───────────── transformed look ─────────────
local function applyLook(run: Run)
	if run.LookAt then
		return
	end
	run.LookAt = os.clock()
	local model = run.Model
	local root = run.Root

	-- hair -> white (restored on cleanup)
	for _, acc in model:GetChildren() do
		if acc:IsA("Accessory") and acc.AccessoryType == Enum.AccessoryType.Hair then
			local handle = acc:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				local origColor = handle.Color
				local origTexture: string? = nil
				if handle:IsA("MeshPart") then
					origTexture = handle.TextureID
					handle.TextureID = ""
				end
				local sm = handle:FindFirstChildOfClass("SpecialMesh")
				local origSm: string? = if sm then sm.TextureId else nil
				if sm then
					sm.TextureId = ""
				end
				local sa = handle:FindFirstChildOfClass("SurfaceAppearance")
				local origMap: string? = if sa then sa.ColorMap else nil
				if sa then
					sa.ColorMap = ""
				end
				TweenService:Create(handle, TweenInfo.new(0.4), { Color = WHITE }):Play()
				addCleanup(run, function()
					handle.Color = origColor
					if handle:IsA("MeshPart") and origTexture then
						handle.TextureID = origTexture
					end
					if sm and origSm then
						sm.TextureId = origSm
					end
					if sa and origMap then
						sa.ColorMap = origMap
					end
				end)
			end
		end
	end

	-- aura highlight
	local old = model:FindFirstChild("AwakenAura")
	if old then
		old:Destroy()
	end
	local h = Instance.new("Highlight")
	h.Name = "AwakenAura"
	h.FillColor = Color3.fromRGB(255, 248, 215)
	h.OutlineColor = GOLD
	h.FillTransparency = 0.72
	h.OutlineTransparency = 0.1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	run.Highlight = owned(run, h)

	-- light
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 245, 220)
	light.Brightness = 3
	light.Range = 18
	light.Parent = root
	owned(run, light)

	-- white cloud puffs above the head (also the fallback when hair cannot be recolored) and trailing clouds
	local puffOpts = function(rate: number, size: number, life: number): EmitterOpts
		return {
			Texture = TEX_SMOKE,
			Color = ColorSequence.new(WHITE),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, size * 0.5),
				NumberSequenceKeypoint.new(0.4, size),
				NumberSequenceKeypoint.new(1, size * 0.2),
			}),
			Life = NumberRange.new(life * 0.7, life),
			Rate = rate,
			Speed = NumberRange.new(0.5, 1.5),
			Spread = 40,
			Trans = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.55),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Light = 0.3,
		}
	end
	local head = bodyPart(model, "Head")
	if head then
		newEmitter(attachmentOn(run, head, Vector3.new(0, 0.8, 0)), puffOpts(10, 1.4, 1.2))
	end
	for _, name in { "RightHand", "LeftHand", "RightFoot", "LeftFoot" } do
		local part = bodyPart(model, name)
		if part then
			newEmitter(attachmentOn(run, part, Vector3.zero), puffOpts(12, 1.5, 1.0))
		end
	end
	newEmitter(attachmentOn(run, root, Vector3.new(0, -1, 0)), puffOpts(8, 2.4, 1.6))
	-- rising golden motes
	newEmitter(attachmentOn(run, root, Vector3.new(0, -2.5, 0)), {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(Color3.fromRGB(255, 240, 190), GOLD),
		Size = NumberSequence.new(0.5, 0),
		Life = NumberRange.new(1, 1.8),
		Rate = 22,
		Speed = NumberRange.new(4, 8),
		Spread = 25,
		Trans = NumberSequence.new(0, 1),
		Light = 1,
	})

	-- sun-disc halo behind the back
	local disc = mkPart(
		run,
		Vector3.new(0.12, 0.1, 0.1),
		Color3.fromRGB(255, 250, 225),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	disc.Transparency = 0.35
	local ringPart =
		mkPart(run, Vector3.new(0.2, 0.1, 0.1), GOLD, Enum.Material.Neon, Enum.PartType.Cylinder)
	run.HaloDisc, run.HaloRing = disc, ringPart
	for _ = 1, 8 do
		local ray = mkPart(
			run,
			Vector3.new(0.12, 0.1, 0.1),
			Color3.fromRGB(255, 225, 140),
			Enum.Material.Neon
		)
		table.insert(run.Halo, ray)
	end
end

local function updateHalo(run: Run, t: number)
	local disc, ring = run.HaloDisc, run.HaloRing
	local look = run.LookAt
	if not disc or not ring or not look then
		return
	end
	local scale = smooth((os.clock() - look) / 0.6)
	local torso = bodyPart(run.Model, "UpperTorso") or run.Root
	local center = torso.CFrame * CFrame.new(0, 0.55, 1.6) * CFrame.Angles(0, math.pi / 2, 0)
	local spin = t * 1.4
	disc.Size = Vector3.new(0.12, 5.2 * scale, 5.2 * scale)
	disc.CFrame = center * CFrame.Angles(spin * 0.5, 0, 0)
	ring.Size = Vector3.new(0.2, 6.4 * scale, 6.4 * scale)
	ring.CFrame = center * CFrame.Angles(-spin * 0.35, 0, 0)
	for i, ray in run.Halo do
		ray.Size = Vector3.new(0.14, 2.0 * scale, 0.45 * scale)
		ray.CFrame = center
			* CFrame.Angles(spin + (i - 1) * (math.pi / 4), 0, 0)
			* CFrame.new(0, 4.4 * scale, 0)
	end
	local hl = run.Highlight
	if hl then
		hl.FillTransparency = 0.72 + math.sin(t * 5) * 0.06
	end
end

-- ───────────── local-only: camera, GUI, lighting ─────────────
local function orbitCF(
	focus: Vector3,
	forward: Vector3,
	angleDeg: number,
	dist: number,
	up: number,
	lookUp: number,
	rollDeg: number
): CFrame
	local right = forward:Cross(Vector3.yAxis)
	local a = math.rad(angleDeg)
	local dir = forward * math.cos(a) + right * math.sin(a)
	local pos = focus + dir * dist + Vector3.yAxis * up
	return CFrame.lookAt(pos, focus + Vector3.yAxis * lookUp)
		* CFrame.Angles(0, 0, math.rad(rollDeg))
end

local function camFor(run: Run, t: number, forward: Vector3): (CFrame, number)
	local focus = run.Root.Position + Vector3.new(0, 0.6, 0)
	if t < 3.4 then
		local u = seg(t, 0.8, 3.4)
		return orbitCF(focus, forward, lerp(18, 8, u), lerp(8, 4.4, smooth(u)), 1.2, 1.3, 0),
			lerp(62, 46, smooth(u))
	elseif t < 7 then
		local u = seg(t, 3.4, 7)
		local uu = u ^ 1.5
		return orbitCF(
			focus,
			forward,
			lerp(8, -22, u),
			lerp(6.5, 4.2, uu),
			lerp(-0.2, -1.3, uu),
			0.4,
			6 * uu
		),
			lerp(56, 84, u ^ 2)
	elseif t < FLASH_T then
		local u = smooth(seg(t, 7, FLASH_T))
		return orbitCF(
			focus,
			forward,
			lerp(-22, 70, u),
			lerp(4.2, 11, u),
			lerp(-1.3, 2.5, u),
			0.6 + 1.2 * u,
			lerp(6, 0, u)
		),
			lerp(84, 68, u)
	elseif t < 8.55 then
		local u = seg(t, FLASH_T, 8.55)
		return orbitCF(focus, forward, 0, lerp(3.1, 4.0, u), 1.0, 1.5, 0), lerp(36, 46, u)
	elseif t < 9.5 then
		local u = smooth(seg(t, 8.55, 9.5))
		return orbitCF(focus, forward, lerp(0, 140, u), lerp(4.0, 8, u), lerp(1.0, 1.4, u), 0.9, 0),
			lerp(46, 62, u)
	end
	local u = smooth(seg(t, 9.5, CINEMATIC))
	return orbitCF(focus, forward, lerp(140, 180, u), lerp(8, 12, u), lerp(1.4, 3, u), 1, 0),
		lerp(62, run.SavedFov, u)
end

local function shakeAmp(t: number): number
	if t < 3.4 then
		return 0.01 + 0.015 * seg(t, 0.8, 3.4)
	elseif t < 7 then
		return 0.04 + 0.4 * seg(t, 3.4, 7) ^ 2
	elseif t < FLASH_T then
		return 0.45 + 0.3 * seg(t, 7, FLASH_T)
	end
	return 0.06 + 2.2 * math.exp(-(t - FLASH_T) * 5)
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
	title.Position = UDim2.fromScale(0.5, 0.78)
	title.Size = UDim2.fromScale(0.9, 0.14)
	title.BackgroundTransparency = 1
	title.Text = "LIMITLESS FREEDOM"
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(255, 252, 240)
	title.TextTransparency = 1
	title.ZIndex = 10
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(200, 25, 25)
	stroke.Thickness = 3
	stroke.Parent = title
	local tscale = Instance.new("UIScale")
	tscale.Scale = 1.6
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
			if t < 0.8 then
				local a = smooth(t / 0.8)
				local target = camFor(run, 0.8, forward)
				cf = run.StartCF:Lerp(target, a)
				fov = lerp(run.SavedFov, fov, a)
			end
			local amp = shakeAmp(t) + run.Pulse * 0.5
			local sx = math.noise(now * 31, 0.3) * amp
			local sy = math.noise(now * 29, 7.1) * amp
			cf = cf
				* CFrame.new(sx, sy, 0)
				* CFrame.Angles(0, 0, math.rad(math.noise(now * 23, 3.7) * amp * 2))
			cam.CFrame = cf
			cam.FieldOfView = fov - run.Pulse * 5
			run.LastCF = cf
		end
	end
	run.Pulse = math.max(0, run.Pulse - dt * 4.5)

	-- effect strengths
	local charge = seg(t, 3.4, 7)
	local flashDecay = if t >= FLASH_T then math.exp(-(t - FLASH_T) * 3.5) else 0
	local out = seg(t, 9.8, 10.6) -- everything fades out here
	local keep = 1 - out

	local top, bottom = run.Top, run.Bottom
	if top and bottom then
		local barIn = smooth((now - run.T0) / 0.5)
		local barOut = smooth((t - 9.9) / (0.5 / run.S))
		local h = 0.11 * barIn * (1 - barOut)
		top.Size = UDim2.fromScale(1, h)
		bottom.Size = UDim2.fromScale(1, h)
	end
	if run.Vignette then
		local v = 0.2 * seg(t, 2, 3.4) + 0.55 * charge + 0.2 * run.Pulse
		v *= 1 - seg(t, FLASH_T, 9.0)
		run.Vignette.GroupTransparency = 1 - clamp01(v)
	end
	if run.FlashFrame then
		local a = 0.35 * seg(t, 7.5, FLASH_T)
		if t >= FLASH_T then
			a = if t < FLASH_T + 0.12 then 1 else clamp01(1 - (t - FLASH_T - 0.12) / 0.8) ^ 2
		end
		run.FlashFrame.BackgroundTransparency = 1 - a
	end
	if run.Title and run.TitleScale then
		local appear = smooth(seg(t, 8.7, 9.0))
		local fade = 1 - seg(t, 9.9, 10.3)
		run.Title.TextTransparency = 1 - appear * fade
		local stroke = run.Title:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = 1 - appear * fade
		end
		run.TitleScale.Scale = lerp(1.6, 1, appear)
	end
	if run.CC then
		run.CC.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 205, 205), charge * keep)
		run.CC.Saturation = (0.3 * charge + 0.1 * flashDecay) * keep
		run.CC.Contrast = (0.25 * charge) * keep
		run.CC.Brightness = (0.55 * flashDecay) * keep
	end
	if run.Bloom then
		run.Bloom.Intensity = (0.3 + 0.9 * charge + 3 * flashDecay + 0.3 * run.Pulse) * keep
	end
	if run.Blur then
		run.Blur.Size = (run.Pulse * 7 + charge * 2 + 26 * flashDecay) * keep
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
	sound(root, SOUND_BASS, 2, 0.35)
	sound(root, SOUND_WHOOSH, 1.2, 0.5)
	applyLook(run)
	-- shockwave: expanding sphere + rings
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
	groundRing(run, 24, RED, 0.5, 0.6)
	if run.Aura then
		run.Aura.Color = ColorSequence.new(WHITE, GOLD)
		run.Aura:Emit(40)
	end
	if run.Ground then
		run.Ground.Rate = 20
		run.Ground:Emit(50)
	end
	for _ = 1, 10 do
		spawnCrack(run, true)
	end
	for _, rock in run.Rocks do
		local d = rock.Part.Position - root.Position
		d = Vector3.new(d.X, math.abs(d.Y) * 0.3 + 3, d.Z)
		rock.Blast = (if d.Magnitude > 0.1 then d.Unit else Vector3.yAxis) * rng:NextNumber(18, 34)
		rock.BlastAt = os.clock()
	end
	run.Pulse = 1.5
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
		if t < 9.4 and state ~= "Awakening" and (run.SawAwakening or realElapsed > 1.0) then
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
		local charge = seg(t, 3.4, 7)
		-- charge clip accelerates
		local charging = run.Tracks.AwakenCharge
		if charging and charging.IsPlaying then
			charging:AdjustSpeed((1 + charge * 1.3) / run.S)
		end
		-- emitters ramp
		if run.Aura and t < FLASH_T then
			run.Aura.Rate = 6 + 70 * charge
		elseif run.Aura then
			run.Aura.Rate = 25
		end
		if run.Ground and t < FLASH_T then
			run.Ground.Rate = 3 + 22 * seg(t, 4, 7.5)
		end
		-- haki lightning
		if t >= 4 and t < FLASH_T and now - run.LastBolt >= 0.06 then
			run.LastBolt = now
			local n = 1 + math.floor(seg(t, 4, 7.5) * 2.99)
			for _ = 1, n do
				spawnBolt(run)
			end
		end
		-- floating rocks
		if t >= 4.5 and t < 8 and now - run.LastRock >= 0.25 * run.S then
			run.LastRock = now
			spawnRock(run, now)
		end
		-- ground cracks as the charge builds (sparse)
		-- (scheduled in events)
		-- rocks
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

	updateHalo(run, now)

	if run.IsLocal and not run.LookOnly then
		updateLocal(run, t, dt, now)
		if t > CINEMATIC + 1 and run.Gui then
			-- cinematic presentation is over: drop the local-only pieces early
			run.Gui:Destroy()
			run.Gui = nil
			run.Top, run.Bottom, run.Vignette, run.FlashFrame, run.Title, run.TitleScale =
				nil, nil, nil, nil, nil, nil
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

local function beatTimes(): { number }
	local out: { number } = {}
	local t = 3.0
	while t < 8.0 do
		table.insert(out, t)
		local k = seg(t, 3, 8)
		t += lerp(0.95, 0.2, k ^ 1.1)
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
		LastT = 0,
		LastBolt = 0,
		LastRock = 0,
		BitesDone = 0,
		Tracks = {},
		Halo = {},
		SavedType = if cam then cam.CameraType else Enum.CameraType.Custom,
		SavedFov = if cam then cam.FieldOfView else 70,
		StartCF = if cam then cam.CFrame else CFrame.new(),
		CamActive = false,
		LastCF = CFrame.new(),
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

	-- cleanup of animation / apple handled via the cleanup list
	addCleanup(run, function()
		for _, track in run.Tracks do
			if track.IsPlaying then
				track:Stop(0.15)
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
		applyLook(run)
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
	schedule(run, 0.2, function()
		makeApple(run)
	end)
	schedule(run, 0.8, function()
		playClip(run, "AwakenEat", 1 / run.S)
		local eat = run.Tracks.AwakenEat
		if eat then
			local c = eat:GetMarkerReachedSignal("Bite"):Connect(function()
				bite(run, run.BitesDone + 1)
			end)
			addCleanup(run, function()
				c:Disconnect()
			end)
		end
	end)
	-- time-based fallback in case the markers do not fire
	for i, bt in { 1.75, 2.3, 2.85 } do
		schedule(run, bt, function()
			bite(run, i)
		end)
	end
	schedule(run, 3.35, function()
		if run.Apple then
			run.Apple:Destroy()
		end
		if run.Stem then
			run.Stem:Destroy()
		end
		if run.Leaf then
			run.Leaf:Destroy()
		end
	end)
	schedule(run, 3.4, function()
		stopClip(run, "AwakenEat", 0.15)
		playClip(run, "AwakenCharge", 1 / run.S)
		-- rising aura (red) and white smoke clouds at the feet
		local att = attachmentOn(run, root, Vector3.new(0, -2.5, 0))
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
		run.Ground = newEmitter(att, {
			Texture = TEX_SMOKE,
			Color = ColorSequence.new(WHITE),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 2),
				NumberSequenceKeypoint.new(1, 7),
			}),
			Life = NumberRange.new(1.4, 2.2),
			Rate = 3,
			Speed = NumberRange.new(4, 9),
			Spread = 85,
			Trans = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Light = 0.2,
			Direction = Enum.NormalId.Right,
		})
		-- the highlight starts dark red and turns white-gold at the flash
		local h = Instance.new("Highlight")
		h.Name = "AwakenAura"
		h.FillColor = Color3.fromRGB(40, 0, 0)
		h.OutlineColor = RED
		h.FillTransparency = 0.8
		h.OutlineTransparency = 0.3
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
		run.Highlight = owned(run, h)
	end)
	for _, bt in { 4.0, 5.0, 6.0, 7.0 } do
		schedule(run, bt, function()
			for _ = 1, 3 do
				spawnCrack(run, false)
			end
		end)
	end
	for _, bt in beatTimes() do
		schedule(run, bt, function()
			local k = seg(bt, 3, 8)
			sound(root, SOUND_BASS, 0.7 + k * 0.6, 0.45 + k * 0.2)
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
	schedule(run, 7.0, function()
		stopClip(run, "AwakenCharge", 0.1)
		playClip(run, "AwakenRise", 1 / run.S)
		sound(root, SOUND_WHOOSH, 1, 0.4)
	end)
	schedule(run, FLASH_T, function()
		flashMoment(run)
	end)
	schedule(run, 8.4, function()
		stopClip(run, "AwakenRise", 0.15)
		playClip(run, "AwakenLaugh", 1)
	end)
	schedule(run, CINEMATIC, function()
		stopClip(run, "AwakenLaugh", 0.25)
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
