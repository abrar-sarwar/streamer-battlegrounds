--!strict
-- Client presentation for REALITY BREAKER (awakened key 2): visible charge (glow + ground cracks),
-- then a giant-fist crack shockwave. All effects self-clean; camera shake only for nearby local player.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Clips = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Animation"):WaitForChild("Clips")
)
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent
local player = Players.LocalPlayer

local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(255, 215, 90)
local CYAN = Color3.fromRGB(150, 230, 255)
local ID = "reality_breaker"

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
	track.Priority = def.Priority or Enum.AnimationPriority.Action4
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

local function stopAll(model: Model)
	local perModel = cache[model]
	if perModel then
		for _, t in perModel do
			t:Stop(0.1)
		end
	end
end

local function part(size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Transparency = 0.2
	p.Parent = Workspace
	return p
end

local function ringAt(pos: Vector3, radius: number, color: Color3, vertical: CFrame?)
	local base = vertical or (CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2))
	local p = part(Vector3.new(0.4, 2, 2), base, color, Enum.PartType.Cylinder)
	TweenService:Create(p, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, 0.45)
end

local function sound(id: string, parent: Instance, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = id -- placeholder built-in
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 2)
end

local shakeLeft = 0
local shakeMag = 0
RunService.RenderStepped:Connect(function(dt)
	if shakeLeft <= 0 then
		return
	end
	shakeLeft -= dt
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local m = shakeMag * math.max(shakeLeft, 0) / 0.5
		hum.CameraOffset += Vector3.new((math.random() - 0.5) * m, (math.random() - 0.5) * m, 0)
	end
end)

local function involvesMe(model: Model): boolean
	local c = player.Character
	if not c then
		return false
	end
	if model == c then
		return true
	end
	local a = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local b = c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return a ~= nil and b ~= nil and (a.Position - b.Position).Magnitude < 30
end

-- Thin ground-crack bars radiating forward from the caster, growing in during the charge.
local function crackLines(root: BasePart, life: number)
	local origin = root.Position - Vector3.new(0, 2.9, 0)
	local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit
	for i = -3, 3 do
		local dir = (CFrame.lookAt(Vector3.zero, flat) * CFrame.Angles(0, math.rad(i * 9), 0)).LookVector
		local len = 15 - math.abs(i) * 2
		local p = part(Vector3.new(0.18, 0.1, 0.5), CFrame.lookAt(origin, origin + dir), CYAN)
		TweenService
			:Create(p, TweenInfo.new(life * 0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.18, 0.1, len),
				CFrame = CFrame.lookAt(origin, origin + dir) * CFrame.new(0, 0, -len / 2),
			})
			:Play()
		TweenService:Create(
			p,
			TweenInfo.new(0.3, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, life),
			{
				Transparency = 1,
			}
		):Play()
		Debris:AddItem(p, life + 0.4)
	end
end

local function chargeGlow(model: Model, life: number)
	local h = Instance.new("Highlight")
	h.FillColor = GOLD
	h.OutlineColor = WHITE
	h.FillTransparency = 0.9
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	TweenService:Create(h, TweenInfo.new(life), { FillTransparency = 0.25 }):Play()
	Debris:AddItem(h, life + 0.05)
end

local function giantFist(root: BasePart)
	local cf = root.CFrame * CFrame.new(0, 0.5, -5)
	local fist = part(Vector3.new(3, 3, 3), cf, WHITE)
	fist.Shape = Enum.PartType.Ball
	fist.Transparency = 0.15
	local grow = TweenService:Create(
		fist,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.one * 11,
			CFrame = root.CFrame * CFrame.new(0, 0.5, -11),
			Transparency = 1,
		}
	)
	grow:Play()
	Debris:AddItem(fist, 0.4)
end

-- Cracked-screen look: a few gold flash bars in front of the camera plane (world-space, short life).
local function crackShockwave(root: BasePart)
	local origin = root.CFrame
	for i = 1, 3 do
		local c = origin * CFrame.new(0, 0, -4 - i * 4) * CFrame.Angles(0, math.rad(90), 0)
		ringAt(Vector3.zero, 5 + i * 3, if i % 2 == 0 then WHITE else GOLD, c)
	end
	for i = 1, 6 do
		local ang = math.rad(-50 + i * 18)
		local d = (origin * CFrame.Angles(0, ang, math.rad(math.random(-20, 20)))).LookVector
		local start = origin.Position + Vector3.new(0, 1, 0) + d * 3
		local l = part(Vector3.new(0.25, 0.25, 4), CFrame.lookAt(start, start + d), WHITE)
		TweenService:Create(l, TweenInfo.new(0.35), {
			Transparency = 1,
			Size = Vector3.new(0.05, 0.05, 14),
			CFrame = CFrame.lookAt(start, start + d) * CFrame.new(0, 0, -7),
		}):Play()
		Debris:AddItem(l, 0.4)
	end
end

Fx.OnClientEvent:Connect(function(kind: unknown, model: unknown, id: unknown, stage: unknown)
	if kind ~= "Ability" or id ~= ID or typeof(model) ~= "Instance" or not model:IsA("Model") then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	if stage == "Charge" then
		play(model, "RbCharge")
		chargeGlow(model, 0.55)
		crackLines(root, 0.55)
		ringAt(root.Position - Vector3.new(0, 2.8, 0), 6, GOLD)
		sound("rbxasset://sounds/bass.wav", root, 0.6, 0.5)
	elseif stage == "Break" then
		play(model, "RbBreak")
		giantFist(root)
		crackShockwave(root)
		sound("rbxasset://sounds/bass.wav", root, 1, 0.7)
		sound("rbxasset://sounds/kerplunk.wav", root, 1, 0.6)
		if involvesMe(model) then
			shakeMag = 1.4
			shakeLeft = 0.5
		end
	elseif stage == "End" then
		stopAll(model)
	end
end)
