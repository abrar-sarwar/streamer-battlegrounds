--!strict
-- BACKFLIP BREAKER client presentation: counter stance glow, backflip/kick clips and impact effects.
-- Nothing here decides damage or whether the counter triggered (the server does). Every effect self-cleans.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("ishow_speed")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local TexFx = require(script.Parent.Lib.TexFx)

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

local function hitstop(model: Model, name: string, seconds: number)
	local perModel = cache[model]
	local t = perModel and perModel[name]
	if t and t.IsPlaying then
		t:AdjustSpeed(0.05)
		task.delay(seconds, function()
			if t.IsPlaying then
				t:AdjustSpeed(1)
			end
		end)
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
	SoundKit.Apply(s, "speed", soundId, volume)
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
	play(model, "BackflipFail")
	clearGlow(model)
	dust(root.Position - Vector3.new(0, 2.8, 0), 1.1)
	sound("rbxasset://sounds/kerplunk.wav", root, 0.3, 1.4)
end

-- Short-lived pale silhouette of the current pose (afterimage); parts are capped by the caller.
local GHOST_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"RightUpperArm",
	"LeftLowerArm",
	"RightLowerArm",
	"LeftUpperLeg",
	"RightUpperLeg",
	"LeftLowerLeg",
	"RightLowerLeg",
}
local function ghost(model: Model)
	local folder = Instance.new("Folder")
	folder.Name = "Afterimage"
	for _, n in GHOST_PARTS do
		local src = model:FindFirstChild(n)
		if src and src:IsA("BasePart") then
			local g = Instance.new("Part")
			g.Anchored = true
			g.CanCollide = false
			g.CanQuery = false
			g.CanTouch = false
			g.CastShadow = false
			g.Material = Enum.Material.Neon
			g.Color = Color3.fromRGB(205, 230, 255)
			g.Transparency = 0.55
			g.Size = src.Size
			g.CFrame = src.CFrame
			g.Parent = folder
			TweenService:Create(g, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		end
	end
	folder.Parent = Workspace
	Debris:AddItem(folder, 0.4)
end

stages.Jump = function(model, root, origin, back)
	local o = origin :: Vector3
	dust(o - Vector3.new(0, 2.8, 0), 2.0)
	ring(o - Vector3.new(0, 2.7, 0), Vector3.yAxis, 7, Color3.fromRGB(240, 240, 245))
	sound("rbxasset://sounds/swordlunge.wav", root, 0.8, 0.8)
	-- air ring that trails the flip and a handful of afterimages (bounded: 8)
	task.spawn(function()
		for i = 1, 8 do
			if not root.Parent then
				return
			end
			ghost(model)
			if i % 3 == 1 then
				ring(root.Position, back :: Vector3, 5, Color3.fromRGB(235, 245, 255))
			end
			task.wait(0.07)
		end
	end)
end

stages.Land = function(model, root, pos)
	local p = pos :: Vector3
	ring(p + Vector3.new(0, 0.2, 0), Vector3.yAxis, 11, Color3.fromRGB(245, 245, 250))
	dust(p, 2.4)
	sound("rbxasset://sounds/kerplunk.wav", root, 0.8, 0.9)
	if model == player.Character or nearMe(p, 40) then
		ImpactFrame.Shake(2.0)
	end
end

stages.Counter = function(model, root, attackerModel)
	stop(model, "BackflipCounterStance")
	clearGlow(model)
	play(model, "BackflipKick")
	local p = root.Position
	ring(p - Vector3.new(0, 2.6, 0), Vector3.yAxis, 8, Color3.fromRGB(255, 255, 255))
	dust(p - Vector3.new(0, 2.8, 0), 1.5)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.8, 1.3)
	if model == player.Character or attackerModel == player.Character then
		ImpactFrame.Shake(1.2)
		ImpactFrame.FovPunch(5, 0.2)
	end
end

-- Foot connects with the attacker: impact frame, hit-stop, shockwave ring and dust.
stages.Kick = function(model, root, pos)
	local p = pos :: Vector3
	ring(p, Vector3.yAxis, 8, Color3.fromRGB(255, 255, 255))
	dust(p - Vector3.new(0, 1.8, 0), 1.6)
	sound("rbxasset://sounds/bass.wav", root, 0.9, 1.0)
	hitstop(model, "BackflipKick", 0.06)
	if model == player.Character or nearMe(p, 30) then
		ImpactFrame.Flash(0.22)
		ImpactFrame.Shake(2.6)
		ImpactFrame.FovPunch(8, 0.25)
	end
end

stages.Leap = function(model, root, from)
	stop(model, "BackflipKick")
	play(model, "BlitzLeap")
	local p = (from :: Vector3) - Vector3.new(0, 2.7, 0)
	ring(p, Vector3.yAxis, 10, Color3.fromRGB(255, 255, 255))
	dust(p, 2.2)
	TexFx.Shockwave(p, 20, Color3.fromRGB(180, 225, 255), 0.45)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.9, 1.0)
	task.spawn(function()
		for _ = 1, 5 do
			ghost(model)
			task.wait(0.06)
		end
	end)
end

stages.Drop = function(model, root)
	stop(model, "BlitzLeap")
	play(model, "BreakerDrop")
	TexFx.Glint(root.Position, 16, Color3.fromRGB(200, 235, 255), 0.3)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.9, 0.7)
	task.spawn(function()
		for _ = 1, 4 do
			ghost(model)
			task.wait(0.045)
		end
	end)
end

stages.Slam = function(model, root, pos)
	local p = pos :: Vector3
	local floor = p + Vector3.new(0, 0.2, 0)
	TexFx.Burst(p + Vector3.new(0, 3, 0), 22, Color3.fromRGB(110, 185, 255), 0.45)
	TexFx.Shockwave(floor, 46, Color3.fromRGB(160, 215, 255), 0.65)
	TexFx.Smoke(floor, 7, Color3.fromRGB(150, 165, 190), 12)
	ring(floor, Vector3.yAxis, 16, Color3.fromRGB(255, 255, 255))
	sound("rbxasset://sounds/bass.wav", root, 1, 0.8)
	hitstop(model, "BreakerDrop", 0.09)
	if model == player.Character or nearMe(p, 40) then
		TexFx.SpeedLines(Color3.fromRGB(200, 230, 255), 0.4)
		ImpactFrame.Flash(0.3)
		ImpactFrame.Shake(3.2)
		ImpactFrame.FovPunch(12, 0.35)
	end
end

stages.End = function(model)
	stop(model, "BlitzLeap")
	stop(model, "BreakerDrop")
	stop(model, "BackflipCounterStance")
	stop(model, "BackflipKick")
	stop(model, "BackflipFail")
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
