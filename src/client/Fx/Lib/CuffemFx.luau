--!strict
-- Shared client helpers for Cuffem's presentation: animation tracks, accessibility options, distance-aware shake and
-- audio, and cheap self-cleaning effects. Everything here is cosmetic and bounded (hard caps on live objects).
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit = require(script.Parent:WaitForChild("SoundKit") :: ModuleScript) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared:WaitForChild("Animation"):WaitForChild("Clips") :: ModuleScript) :: any
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Audio =
	require(Shared:WaitForChild("Cosmetics"):WaitForChild("CuffemAudio") :: ModuleScript) :: any
local ImpactFrame = require(script.Parent:WaitForChild("ImpactFrame") :: ModuleScript) :: any

local player = Players.LocalPlayer
local CuffemFx = {}

CuffemFx.GREEN = Color3.fromRGB(110, 200, 70)
CuffemFx.DARK = Color3.fromRGB(30, 80, 40)
CuffemFx.YELLOW = Color3.fromRGB(215, 195, 90)
CuffemFx.TEAL = Color3.fromRGB(70, 190, 170)
CuffemFx.BASS = Color3.fromRGB(255, 120, 60)
CuffemFx.FAR = 90

local fxFolder = Workspace:FindFirstChild("CuffemFx") or Instance.new("Folder")
fxFolder.Name = "CuffemFx"
fxFolder.Parent = Workspace
CuffemFx.Folder = fxFolder

-- ───────────── accessibility ─────────────
function CuffemFx.ReducedShake(): boolean
	return Config.Cuffem.Accessibility.ReducedShake == true
		or player:GetAttribute("ReducedShake") == true
end
function CuffemFx.ReducedFlash(): boolean
	return Config.Cuffem.Accessibility.ReducedFlashing == true
		or player:GetAttribute("ReducedFlashing") == true
end
function CuffemFx.ReducedMotion(): boolean
	return Config.Cuffem.Accessibility.ReducedMotion == true
		or player:GetAttribute("ReducedMotion") == true
end

-- ───────────── distance ─────────────
function CuffemFx.Dist(pos: Vector3): number
	local cam = Workspace.CurrentCamera
	return if cam then (cam.CFrame.Position - pos).Magnitude else math.huge
end

function CuffemFx.Shake(pos: Vector3, mag: number, maxDist: number?)
	local far = maxDist or CuffemFx.FAR
	local d = CuffemFx.Dist(pos)
	if d >= far then
		return
	end
	local m = mag * (1 - d / far)
	if CuffemFx.ReducedShake() then
		m *= 0.25
	end
	if m > 0.05 then
		ImpactFrame.Shake(m)
	end
end

-- A coloured full-screen flash (purple/blue/gold, never white-out), skipped with either reduced option.
function CuffemFx.Flash(color: Color3, strength: number, seconds: number)
	if CuffemFx.ReducedFlash() or CuffemFx.ReducedShake() then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "CuffemFlash"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 30
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1 - math.clamp(strength, 0, 0.5)
	f.BorderSizePixel = 0
	f.Parent = gui
	TweenService
		:Create(f, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
		:Play()
	Debris:AddItem(gui, seconds + 0.2)
end

-- ───────────── animation ─────────────
local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

function CuffemFx.Track(model: Model, clipName: string): AnimationTrack?
	local full = if Clips.Defs[clipName] then clipName else "cuffem_" .. clipName
	if not Clips.Defs[full] then
		return nil
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local per = cache[model]
	if not per then
		per = {}
		cache[model] = per
		-- Safety net: looping clips never end by themselves, so drop them as soon as the cast is over or broken.
		local tracks = per
		model:GetAttributeChangedSignal("State"):Connect(function()
			local state = model:GetAttribute("State")
			if state ~= "Casting" and state ~= "Attacking" and state ~= "Cinematic" then
				for _, track in tracks do
					if track.Looped and track.IsPlaying then
						track:Stop(0.15)
					end
				end
			end
		end)
	end
	local t = per[full]
	if t then
		return t
	end
	local id = Clips.GetId(full)
	if not id then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	t = (animator :: Animator):LoadAnimation(anim)
	local def = Clips.Defs[full]
	t.Priority = def.Priority or Enum.AnimationPriority.Action
	t.Looped = def.Looped == true
	per[full] = t
	return t
end

function CuffemFx.Play(
	model: Model,
	clipName: string,
	speed: number?,
	fade: number?
): AnimationTrack?
	local t = CuffemFx.Track(model, clipName)
	if t then
		-- one Cuffem clip at a time: the new one cross-fades the previous one out
		for _, other in cache[model] do
			if other ~= t and other.IsPlaying then
				other:Stop(fade or 0.1)
			end
		end
		t:Play(fade or 0.06, 1, speed or 1)
	end
	return t
end

function CuffemFx.Stop(model: Model, clipName: string, fade: number?)
	local full = if Clips.Defs[clipName] then clipName else "cuffem_" .. clipName
	local per = cache[model]
	local t = per and per[full]
	if t and t.IsPlaying then
		t:Stop(fade or 0.12)
	end
end

-- ───────────── audio (registry only; empty Id = silent) ─────────────
function CuffemFx.Sound(
	name: string,
	where: Vector3 | Instance,
	volMul: number?,
	pitchMul: number?,
	life: number?
): Sound?
	local entry = Audio[name]
	if type(entry) ~= "table" or entry.Id == "" then
		return nil
	end
	local parent: Instance
	local holder: Attachment? = nil
	if typeof(where) == "Vector3" then
		holder = Instance.new("Attachment")
		holder.WorldPosition = where
		holder.Parent = Workspace.Terrain
		parent = holder :: Attachment
	else
		parent = where
	end
	local s = Instance.new("Sound")
	s.SoundId = entry.Id
	s.Volume = entry.Volume * (volMul or 1)
	s.PlaybackSpeed = entry.Pitch * (pitchMul or 1)
	s.RollOffMinDistance = 20
	s.RollOffMaxDistance = 150
	s.Parent = parent
	SoundKit.Apply(s, "cuffem", SoundKit.KeyOf("cuffem", entry), volMul)
	s:Play()
	Debris:AddItem(s, life or 4)
	if holder then
		Debris:AddItem(holder, life or 4)
	end
	return s
end

-- ───────────── cheap effects ─────────────
local liveBursts = 0
local MAX_BURSTS = 20

-- One-shot particle burst on an invisible anchored part. Capped; cleaned by Debris.
function CuffemFx.Burst(
	pos: Vector3,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	life: number?,
	texture: string?
)
	if liveBursts >= MAX_BURSTS or CuffemFx.Dist(pos) > 160 then
		return
	end
	liveBursts += 1
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.5
	p.Position = pos
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture or "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color, CuffemFx.YELLOW)
	e.Lifetime = NumberRange.new((life or 0.7) * 0.6, life or 0.7)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.LightEmission = 1
	e.Rate = 0
	e.Parent = p
	p.Parent = fxFolder
	e:Emit(count)
	Debris:AddItem(p, (life or 0.7) + 0.3)
	task.delay((life or 0.7) + 0.3, function()
		liveBursts = math.max(0, liveBursts - 1)
	end)
end

-- Flat expanding ring on the ground (shockwave / telegraph). Tweened, self-removing.
function CuffemFx.Ring(
	pos: Vector3,
	radius: number,
	color: Color3,
	seconds: number,
	startFrac: number?,
	thickness: number?
)
	if CuffemFx.Dist(pos) > 220 then
		return
	end
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.35
	local th = thickness or 0.35
	p.Size = Vector3.new(th, radius * 2 * (startFrac or 0.1), radius * 2 * (startFrac or 0.1))
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = fxFolder
	TweenService
		:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(th, radius * 2, radius * 2),
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(p, seconds + 0.1)
end

-- Ground telegraph that stays for `seconds` (a thin neon ring + faint disc), fades at the end.
function CuffemFx.Telegraph(pos: Vector3, radius: number, color: Color3, seconds: number): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.7
	p.Size = Vector3.new(0.2, radius * 2, radius * 2)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = fxFolder
	TweenService:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Transparency = 0.95 })
		:Play()
	Debris:AddItem(p, seconds + 0.05)
	return p
end

-- Pooled-free cosmetic fragments: a handful of anchored CFrame-tweened parts (no physics, no collisions).
function CuffemFx.Fragments(
	pos: Vector3,
	color: Color3,
	count: number,
	spread: number,
	size: number,
	material: Enum.Material?
)
	if CuffemFx.Dist(pos) > 140 then
		return
	end
	local rng = Random.new()
	for _ = 1, math.min(count, 12) do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
			true, false, false, false, false
		p.Material = material or Enum.Material.SmoothPlastic
		p.Color = color
		p.Size = Vector3.new(
			size * rng:NextNumber(0.5, 1.2),
			size * rng:NextNumber(0.3, 0.8),
			size * rng:NextNumber(0.5, 1)
		)
		p.CFrame = CFrame.new(pos) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		p.Parent = fxFolder
		local dir =
			Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.4, 1.4), rng:NextNumber(-1, 1)).Unit
		local land = pos
			+ Vector3.new(dir.X, 0, dir.Z) * spread * rng:NextNumber(0.4, 1)
			- Vector3.new(0, 1.2, 0)
		local up = pos + dir * spread * 0.5
		local t0 = os.clock()
		local dur = rng:NextNumber(0.6, 1.0)
		local spin =
			CFrame.Angles(rng:NextNumber(-3, 3), rng:NextNumber(-3, 3), rng:NextNumber(-3, 3))
		task.spawn(function()
			while p.Parent and os.clock() - t0 < dur do
				local u = (os.clock() - t0) / dur
				local a = pos:Lerp(up, math.min(u * 2, 1))
				local pt = a:Lerp(land, math.max(0, u * 2 - 1))
				p.CFrame = CFrame.new(pt)
					* (CFrame.new() :: CFrame):Lerp(spin, u)
					* CFrame.Angles(u * 4, u * 3, 0)
				task.wait()
			end
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(0.4), { Transparency = 1 }):Play()
				Debris:AddItem(p, 0.45)
			end
		end)
	end
end

-- ───────────── scopes: everything one cast creates, destroyed together ─────────────
type Scope = {
	Items: { Instance },
	Conns: { RBXScriptConnection },
	Undo: { () -> () },
	Dead: boolean,
}
local scopes: { [Instance]: Scope } = setmetatable({}, { __mode = "k" }) :: any

function CuffemFx.Scope(key: Instance): Scope
	local s = scopes[key]
	if not s then
		s = { Items = {}, Conns = {}, Undo = {}, Dead = false }
		scopes[key] = s
		key.Destroying:Once(function()
			CuffemFx.Cleanup(key)
		end)
	end
	return s
end

function CuffemFx.Own(key: Instance, i: Instance): Instance
	table.insert(CuffemFx.Scope(key).Items, i)
	return i
end

function CuffemFx.OnCleanup(key: Instance, fn: () -> ())
	table.insert(CuffemFx.Scope(key).Undo, fn)
end

function CuffemFx.Cleanup(key: Instance)
	local s = scopes[key]
	if not s then
		return
	end
	scopes[key] = nil
	s.Dead = true
	for _, c in s.Conns do
		c:Disconnect()
	end
	for i = #s.Undo, 1, -1 do
		pcall(s.Undo[i])
	end
	for _, i in s.Items do
		if i.Parent then
			i:Destroy()
		end
	end
end

function CuffemFx.IsCuffem(model: Instance?): boolean
	return model ~= nil and model:IsA("Model") and model:GetAttribute("StreamerId") == "cuffem"
end

function CuffemFx.Root(model: Model): BasePart?
	local r = model:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

-- Server time of an Fx event is "now" on arrival; clients derive beat phase from Workspace:GetServerTimeNow().
function CuffemFx.BeatPhase(bpm: number): number
	local beat = 60 / bpm
	return (Workspace:GetServerTimeNow() % beat) / beat
end

return CuffemFx
