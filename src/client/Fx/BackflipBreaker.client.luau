--!strict
-- BACKFLIP BREAKER client presentation: counter stance glow, backflip/kick clips and impact effects.
-- Nothing here decides damage or whether the counter triggered (the server does). Every effect self-cleans.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local ID = "backflip_breaker"
local player = Players.LocalPlayer

-- ───────────── animation playback (same pattern as Presentation) ─────────────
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
	local animId = Clips.GetId(name)
	if not animId then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = animId
	track = animator:LoadAnimation(anim)
	local def = Clips.Defs[name]
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	perModel[name] = track
	return track
end

local function play(model: Model, name: string)
	local t = getTrack(model, name)
	if t then
		t:Play(0.04, 1, 1)
	end
end

local function stop(model: Model, name: string)
	local perModel = cache[model]
	local t = perModel and perModel[name]
	if t then
		t:Stop(0.1)
	end
end

-- ───────────── effects ─────────────
local function sound(soundId: string, parent: Instance, volume: number, pitch: number)
	local s = Instance.new("Sound") -- placeholder built-in sounds until licensed audio is chosen
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.RollOffMaxDistance = 120
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 2)
end

local function neonPart(pos: Vector3, size: Vector3, color: Color3, shape: Enum.PartType): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.Position = pos
	p.Parent = Workspace
	return p
end

local function burst(pos: Vector3, size: number, color: Color3)
	local p = neonPart(pos, Vector3.one, color, Enum.PartType.Ball)
	p.Transparency = 0.15
	TweenService:Create(
		p,
		TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * size, Transparency = 1 }
	):Play()
	Debris:AddItem(p, 0.3)
end

-- Expanding ring lying on the surface with the given normal.
local function ring(pos: Vector3, normal: Vector3, radius: number, color: Color3)
	local p = neonPart(pos, Vector3.new(0.2, 2, 2), color, Enum.PartType.Cylinder)
	-- a Cylinder's axis is its X axis: point X along the normal
	local base = CFrame.lookAt(pos, pos + normal) * CFrame.Angles(0, math.pi / 2, 0)
	p.CFrame = base
	p.Transparency = 0.2
	TweenService:Create(
		p,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.15, radius * 2, radius * 2), Transparency = 1 }
	):Play()
	Debris:AddItem(p, 0.4)
end

local function dust(pos: Vector3, scale: number)
	local p = neonPart(pos, Vector3.one * 1.5, Color3.fromRGB(200, 200, 205), Enum.PartType.Ball)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 0.5
	TweenService
		:Create(p, TweenInfo.new(0.35), { Size = Vector3.one * (4 * scale), Transparency = 1 })
		:Play()
	Debris:AddItem(p, 0.4)
end

-- Camera shake: bounded offset applied after the camera has updated (does not touch Humanoid.CameraOffset).
local shake = 0
RunService:BindToRenderStep("BackflipShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if shake <= 0.01 then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam then
		local m = math.min(shake, 0.6)
		cam.CFrame = cam.CFrame
			* CFrame.new((math.random() - 0.5) * m, (math.random() - 0.5) * m, 0)
	end
	shake = math.max(0, shake - dt * 5)
end)

local function nearMe(pos: Vector3, range: number): boolean
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return r ~= nil and (r.Position - pos).Magnitude <= range
end

-- ───────────── stages ─────────────
local glows: { [Model]: Highlight } = setmetatable({}, { __mode = "k" }) :: any

local function clearGlow(model: Model)
	local h = glows[model]
	if h then
		glows[model] = nil
		h:Destroy()
	end
end

local function setGlow(model: Model)
	clearGlow(model)
	local h = Instance.new("Highlight")
	h.Name = "CounterGlow"
	h.FillColor = Color3.fromRGB(80, 200, 255)
	h.OutlineColor = Color3.fromRGB(255, 255, 255)
	h.FillTransparency = 0.55
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	glows[model] = h
	Debris:AddItem(h, 2) -- safety net if the End event is lost
end

local stages: { [string]: (model: Model, root: BasePart, a: any, b: any) -> () } = {}

stages.Stance = function(model, root)
	play(model, "BackflipCounterStance")
	setGlow(model)
	sound("rbxasset://sounds/clickfast.wav", root, 0.5, 0.6)
	dust(root.Position - Vector3.new(0, 2.8, 0), 0.7)
end

stages.Fail = function(model, root)
	stop(model, "BackflipCounterStance")
	clearGlow(model)
	dust(root.Position - Vector3.new(0, 2.8, 0), 1.1)
	sound("rbxasset://sounds/kerplunk.wav", root, 0.3, 1.4)
end

stages.Counter = function(model, root, attackerModel)
	stop(model, "BackflipCounterStance")
	clearGlow(model)
	play(model, "BackflipKick")
	local p = root.Position
	burst(p, 7, Color3.fromRGB(120, 220, 255))
	ring(p, Vector3.yAxis, 10, Color3.fromRGB(255, 255, 255))
	dust(p - Vector3.new(0, 2.8, 0), 1.5)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.8, 1.3)
	if model == player.Character or attackerModel == player.Character then
		shake = math.max(shake, 0.3)
	end
end

stages.Kick = function(_model, root, pos)
	local p = pos :: Vector3
	burst(p + Vector3.new(0, 1, 0), 6, Color3.fromRGB(255, 220, 120))
	ring(p, Vector3.yAxis, 8, Color3.fromRGB(255, 160, 60))
	sound("rbxasset://sounds/bass.wav", root, 0.9, 1.0)
	if nearMe(p, 40) then
		shake = math.max(shake, 0.55)
	end
end

stages.End = function(model)
	stop(model, "BackflipCounterStance")
	stop(model, "BackflipKick")
	clearGlow(model)
end

Fx.OnClientEvent:Connect(
	function(
		kind: unknown,
		model: unknown,
		id: unknown,
		stage: unknown,
		_n: unknown,
		a: any,
		b: any
	)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or type(stage) ~= "string"
		then
			return
		end
		if not model:IsA("Model") then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		local handler = stages[stage]
		if handler and root and root:IsA("BasePart") then
			handler(model, root, a, b)
		elseif stage == "End" then
			stages.End(model, model :: any, nil, nil)
		end
	end
)
