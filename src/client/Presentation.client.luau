--!strict
-- Client presentation: plays animations and effects in response to server events. Never decides damage.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local devState = { Markers = false }

-- ───────────── animation playback ─────────────
local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

local function getTrack(model: Model, name: string): AnimationTrack?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local perModel = cache[model]
	if not perModel then
		perModel = {}
		cache[model] = perModel
	end
	local track = perModel[name]
	if track then
		return track
	end
	local id = Clips.GetId(name)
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
	track = animator:LoadAnimation(anim)
	local def = Clips.Defs[name]
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	perModel[name] = track
	if devState.Markers then
		track:GetMarkerReachedSignal("Impact"):Connect(function()
			print(`[marker] {model.Name} {name} Impact @ {os.clock()}`)
		end)
	end
	return track
end

local function play(model: Model, name: string, speed: number?)
	local t = getTrack(model, name)
	if t then
		t:Play(0.04, 1, speed or 1)
	end
	return t
end

local function stop(model: Model, name: string)
	local perModel = cache[model]
	local t = perModel and perModel[name]
	if t then
		t:Stop(0.1)
	end
end

local function stopAllActions(model: Model)
	local perModel = cache[model]
	if perModel then
		for name, t in perModel do
			if name ~= "Block" then
				t:Stop(0.05)
			end
		end
	end
end

-- Visual hit-stop: briefly slows the clips on the given models (never gates server timing).
local function hitstop(models: { Model }, seconds: number)
	for _, m in models do
		local perModel = cache[m]
		if perModel then
			for _, t in perModel do
				if t.IsPlaying then
					t:AdjustSpeed(0.05)
					task.delay(seconds, function()
						t:AdjustSpeed(1)
					end)
				end
			end
		end
	end
end

-- ───────────── effects (cheap, self-cleaning) ─────────────
local function burst(pos: Vector3, strength: number, color: Color3)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.one * 1
	p.Position = pos
	p.Transparency = 0.2
	p.Parent = Workspace
	local info = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(p, info, { Size = Vector3.one * (3 + 4 * strength), Transparency = 1 })
		:Play()
	Debris:AddItem(p, 0.25)
end

local function dust(pos: Vector3, scale: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(200, 200, 205)
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * 1.5
	p.Position = pos
	p.Transparency = 0.5
	p.Parent = Workspace
	TweenService
		:Create(p, TweenInfo.new(0.35), { Size = Vector3.one * (4 * scale), Transparency = 1 })
		:Play()
	Debris:AddItem(p, 0.4)
end

local function sound(id: string, parent: Instance, volume: number?, pitch: number?)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = pitch or 1
	s.RollOffMaxDistance = 120
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 2)
end
-- Temporary built-in placeholders until licensed sounds are chosen (lihfolk-sfx).
local SFX = {
	Swing = "rbxasset://sounds/swordslash.wav",
	Hit = "rbxasset://sounds/kerplunk.wav",
	Heavy = "rbxasset://sounds/bass.wav",
	Block = "rbxasset://sounds/clickfast.wav",
	Dash = "rbxasset://sounds/swordlunge.wav",
}

-- Camera feedback: bounded, only for events involving the local player.
local shakeMag = 0
RunService.RenderStepped:Connect(function(dt)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		if shakeMag > 0.01 then
			hum.CameraOffset =
				Vector3.new((math.random() - 0.5) * shakeMag, (math.random() - 0.5) * shakeMag, 0)
			shakeMag = math.max(0, shakeMag - dt * 6)
		elseif hum.CameraOffset ~= Vector3.zero then
			hum.CameraOffset = Vector3.zero
		end
	end
end)

local function involvesMe(...: Model?): boolean
	local c = player.Character
	for _, m in { ... } do
		if m == c then
			return true
		end
	end
	return false
end

-- ───────────── Fx events ─────────────
local hitboxFolder = Instance.new("Folder")
hitboxFolder.Name = "HitboxViz"
hitboxFolder.Parent = Workspace

local handlers: { [string]: (...any) -> () } = {}

handlers.M1 = function(model: Model, idx: number, variant: string)
	stopAllActions(model)
	local clip = "M1_" .. idx
	if idx == 4 and variant ~= "Normal" then
		clip = variant
	end
	play(model, clip)
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		sound(SFX.Swing, root, 0.5, 0.9 + idx * 0.05)
	end
end

handlers.Hit = function(
	victim: Model,
	kind: string,
	pos: Vector3,
	_dir: Vector3,
	strength: number,
	attacker: Model?
)
	local heavy = strength >= 1
	burst(
		pos + Vector3.new(0, 1, 0),
		strength,
		if heavy then Color3.fromRGB(255, 190, 60) else Color3.fromRGB(255, 255, 255)
	)
	local root = victim:FindFirstChild("HumanoidRootPart")
	if root then
		sound(if heavy then SFX.Heavy else SFX.Hit, root, 0.7, if heavy then 1 else 1.2)
	end
	stop(victim, "Block")
	play(victim, if heavy then "Stagger" else "Flinch")
	local list: { Model } = { victim }
	if attacker then
		table.insert(list, attacker)
	end
	hitstop(list, 0.05 + 0.04 * strength)
	if involvesMe(victim, attacker) then
		shakeMag = math.max(shakeMag, 0.25 + 0.4 * strength)
	end
	if kind == "Downslam" and root then
		dust(root.Position - Vector3.new(0, 2.5, 0), 1.5)
	end
end

handlers.Block = function(model: Model, pos: Vector3, strength: number)
	burst(pos + Vector3.new(0, 1.5, 0), 0.3, Color3.fromRGB(120, 180, 255))
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		sound(SFX.Block, root, 0.7, 0.8)
	end
	if involvesMe(model) then
		shakeMag = math.max(shakeMag, 0.1 * (1 + strength))
	end
end

handlers.GuardBreak = function(model: Model, pos: Vector3)
	burst(pos + Vector3.new(0, 1.5, 0), 1.5, Color3.fromRGB(255, 120, 80))
	stop(model, "Block")
	play(model, "Stagger")
end

handlers.Dash = function(model: Model, dirKey: string)
	stopAllActions(model)
	play(model, "Dash" .. dirKey)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		dust(root.Position - Vector3.new(0, 2.6, 0), 0.9)
		sound(SFX.Dash, root, 0.4, 1.4)
	end
end

handlers.Recover = function(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		dust(root.Position - Vector3.new(0, 2.6, 0), 1.1)
	end
end

handlers.Hitbox = function(cf: CFrame, size: Vector3)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 0.7
	p.Color = Color3.fromRGB(255, 60, 60)
	p.Material = Enum.Material.Neon
	p.Size = size
	p.CFrame = cf
	p.Parent = hitboxFolder
	Debris:AddItem(p, 0.2)
end

-- Awakening placeholder presentation (full cinematic comes with the awakening pass).
local function setAura(model: Model, on: boolean)
	local existing = model:FindFirstChild("AwakenAura")
	if existing then
		existing:Destroy()
	end
	if on then
		local h = Instance.new("Highlight")
		h.Name = "AwakenAura"
		h.FillColor = Color3.fromRGB(255, 190, 60)
		h.OutlineColor = Color3.fromRGB(255, 60, 40)
		h.FillTransparency = 0.7
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
	end
end
handlers.Awaken = function(model: Model)
	setAura(model, true)
	if involvesMe(model) then
		shakeMag = 0.8
	end
end
handlers.AwakenEnd = function(model: Model)
	setAura(model, false)
end

handlers.DevState = function(s: { Markers: boolean })
	devState.Markers = s.Markers
	player:SetAttribute("DevHitboxes", false)
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	local h = type(kind) == "string" and handlers[kind]
	if h then
		h(...)
	end
end)

-- ───────────── Crashout presentation: red outline grows as health drops (cosmetic only) ─────────────
local function crashoutLevel(frac: number): number
	if frac <= 0 then
		return 0
	elseif frac <= 0.10 then
		return 4
	elseif frac <= 0.25 then
		return 3
	elseif frac <= 0.50 then
		return 2
	elseif frac <= 0.75 then
		return 1
	end
	return 0
end

local OUTLINE_T = { [0] = 1, 0.75, 0.55, 0.3, 0 }
local function updateCrashout(model: Model)
	if model:GetAttribute("StreamerId") ~= "ishow_speed" or model:GetAttribute("IsDummy") then
		return
	end
	local lvl = crashoutLevel(model:GetAttribute("HealthFrac") or 1)
	local h = model:FindFirstChild("CrashoutGlow") :: Highlight?
	if lvl == 0 then
		if h then
			h:Destroy()
		end
		return
	end
	if not h then
		h = Instance.new("Highlight")
		h.Name = "CrashoutGlow"
		h.FillTransparency = 1
		h.OutlineColor = Color3.fromRGB(255, 40, 40)
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
	end
	(h :: Highlight).OutlineTransparency = OUTLINE_T[lvl]
	if lvl == 4 then
		(h :: Highlight).FillColor = Color3.fromRGB(255, 40, 40);
		(h :: Highlight).FillTransparency = 0.82
	else
		(h :: Highlight).FillTransparency = 1
	end
end

local function watch(model: Instance)
	if model:IsA("Model") then
		model:GetAttributeChangedSignal("HealthFrac"):Connect(function()
			updateCrashout(model)
		end)
		model:GetAttributeChangedSignal("Alive"):Connect(function()
			if model:GetAttribute("Alive") == false then
				local h = model:FindFirstChild("CrashoutGlow")
				if h then
					h:Destroy()
				end
				setAura(model, false)
			end
		end)
		updateCrashout(model)
	end
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, m in CollectionService:GetTagged("CombatEntity") do
	watch(m)
end
