--!strict
-- Client presentation for BEYOND THE LIMIT (ability id "beyond_the_limit"): stance/dash/grab/flurry/uppercut
-- clips plus golden aura, jab impacts and the screen-filling burst. Purely cosmetic (server owns hits/damage).
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Fx = (ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx")) :: RemoteEvent

local ID = "beyond_the_limit"
local GOLD = Color3.fromRGB(255, 205, 70)
local WHITE = Color3.fromRGB(250, 250, 245)
local player = Players.LocalPlayer

-- ───────────── animation (same getTrack pattern as Presentation) ─────────────
local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any
local function getTrack(model: Model, name: string): AnimationTrack?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local per = cache[model]
	if not per then
		per = {}
		cache[model] = per
	end
	local track = per[name]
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
	per[name] = track
	return track
end
local function play(model: Model, name: string)
	local t = getTrack(model, name)
	if t then
		t:Play(0.05, 1, 1)
	end
end
local function stop(model: Model, name: string)
	local per = cache[model]
	local t = per and per[name]
	if t then
		t:Stop(0.1)
	end
end

-- ───────────── effects ─────────────
local function sound(id: string, parent: Instance, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = id -- placeholder built-in
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.RollOffMaxDistance = 140
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 2.5)
end

local function newPart(
	shape: Enum.PartType,
	color: Color3,
	size: Vector3,
	transparency: number
): Part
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
	p.Transparency = transparency
	return p
end

-- Ground ring (flat cylinder) that expands and fades.
local function groundRing(pos: Vector3, radius: number, color: Color3, life: number)
	local p = newPart(Enum.PartType.Cylinder, color, Vector3.new(0.4, 2, 2), 0.2)
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = Workspace
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, life + 0.1)
end

local function burst(pos: Vector3, size: number, color: Color3, life: number)
	local p = newPart(Enum.PartType.Ball, color, Vector3.one * 2, 0.15)
	p.Position = pos
	p.Parent = Workspace
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * size,
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, life + 0.1)
end

local function cloud(pos: Vector3, size: number)
	local p = newPart(Enum.PartType.Ball, WHITE, Vector3.one * size * 0.5, 0.35)
	p.Material = Enum.Material.SmoothPlastic
	p.Position = pos
	p.Parent = Workspace
	TweenService:Create(p, TweenInfo.new(0.6), {
		Size = Vector3.one * size,
		Transparency = 1,
		Position = pos + Vector3.new(0, 2.5, 0),
	}):Play()
	Debris:AddItem(p, 0.7)
end

-- Camera shake (additive after the camera script, bounded, only when near/involving the local player).
local shake = 0
RunService:BindToRenderStep("BeyondLimitShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if shake > 0.01 then
		local cam = Workspace.CurrentCamera
		if cam then
			cam.CFrame *= CFrame.new(
				(math.random() - 0.5) * shake,
				(math.random() - 0.5) * shake,
				0
			)
		end
		shake = math.max(0, shake - dt * 5)
	end
end)
local function addShake(model: Model?, pos: Vector3, mag: number)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and ((model ~= nil and model == char) or (root.Position - pos).Magnitude < 45) then
		shake = math.min(1.4, math.max(shake, mag))
	end
end

-- ───────────── per-cast state ─────────────
local auras: { [Model]: { Instance } } = {}

local function clearAura(model: Model)
	local list = auras[model]
	if list then
		for _, i in list do
			i:Destroy()
		end
		auras[model] = nil
	end
end

-- white/gold "limitless" aura: glow ball + sparkle emitter that follows the root; self-removes.
local function aura(model: Model, root: BasePart, seconds: number)
	clearAura(model)
	local glow = newPart(Enum.PartType.Ball, GOLD, Vector3.one * 7, 0.75)
	glow.Parent = Workspace
	local att = Instance.new("Attachment")
	att.Parent = glow
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(WHITE, GOLD)
	pe.LightEmission = 1
	pe.Rate = 40
	pe.Lifetime = NumberRange.new(0.4, 0.7)
	pe.Speed = NumberRange.new(4, 8)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new(0.1, 1)
	pe.Parent = att
	auras[model] = { glow }
	local started = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		if glow.Parent == nil or not root.Parent or os.clock() - started > seconds then
			conn:Disconnect()
			if auras[model] and (auras[model] :: { Instance })[1] == glow then
				auras[model] = nil
			end
			glow:Destroy()
			return
		end
		glow.Position = root.Position
		glow.Transparency = 0.7 + 0.1 * math.sin((os.clock() - started) * 18)
	end)
end

local function speedLines(root: BasePart, dir: Vector3)
	for _ = 1, 6 do
		local side = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5) * 6
		local start = root.Position + side - dir * 2
		local l = newPart(
			Enum.PartType.Block,
			if math.random() > 0.5 then GOLD else WHITE,
			Vector3.new(0.15, 0.15, 8),
			0.2
		)
		l.CFrame = CFrame.lookAt(start, start + dir)
		l.Parent = Workspace
		TweenService
			:Create(
				l,
				TweenInfo.new(0.25),
				{ Transparency = 1, Size = Vector3.new(0.05, 0.05, 14) }
			)
			:Play()
		Debris:AddItem(l, 0.3)
	end
end

local function trailOn(root: BasePart, seconds: number)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 2, 0), Vector3.new(0, -2, 0)
	a0.Parent, a1.Parent = root, root
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = a0, a1
	t.Lifetime = 0.3
	t.LightEmission = 1
	t.Color = ColorSequence.new(WHITE, GOLD)
	t.Transparency = NumberSequence.new(0.1, 1)
	t.Parent = root
	task.delay(seconds, function()
		t.Enabled = false
		Debris:AddItem(t, 0.4)
		Debris:AddItem(a0, 0.4)
		Debris:AddItem(a1, 0.4)
	end)
end

local CLIPS = { "BtlWindup", "BtlDash", "BtlGrab", "BtlFlurry", "BtlUppercut" }
local function stopClips(model: Model)
	for _, c in CLIPS do
		stop(model, c)
	end
end
local function playOnly(model: Model, name: string)
	stopClips(model)
	play(model, name)
end

-- One quick jab flash in front of the caster (alternating sides), count capped by the server (6).
local function jabFlash(root: BasePart, i: number)
	local look = root.CFrame.LookVector
	local right = root.CFrame.RightVector
	local pos = root.Position
		+ look * 4.2
		+ right * (if i % 2 == 0 then 0.9 else -0.9)
		+ Vector3.new(0, 0.8 + (i % 3) * 0.4, 0)
	burst(pos, 3.5, if i % 2 == 0 then GOLD else WHITE, 0.14)
	local l = newPart(Enum.PartType.Block, GOLD, Vector3.new(0.3, 0.3, 5), 0.2)
	l.CFrame = CFrame.lookAt(pos - look * 1.5, pos + look)
	l.Parent = Workspace
	TweenService
		:Create(l, TweenInfo.new(0.12), { Transparency = 1, Size = Vector3.new(0.1, 0.1, 8) })
		:Play()
	Debris:AddItem(l, 0.15)
	addShake(nil, pos, 0.18)
end

local handlers: { [string]: (model: Model, root: BasePart, n: number?, a: any) -> () } = {}
handlers.Windup = function(model, root)
	playOnly(model, "BtlWindup")
	aura(model, root, 4)
	groundRing(root.Position - Vector3.new(0, 2.8, 0), 8, GOLD, 0.45)
	cloud(root.Position - Vector3.new(0, 2.4, 0), 6)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.6, 0.6)
end
handlers.Dash = function(model, root)
	playOnly(model, "BtlDash")
	trailOn(root, 0.5)
	speedLines(root, root.CFrame.LookVector)
	cloud(root.Position - Vector3.new(0, 2.4, 0), 6)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.8, 1.2)
end
handlers.Grab = function(model, root)
	playOnly(model, "BtlGrab")
	burst(root.Position + root.CFrame.LookVector * 4, 7, WHITE, 0.2)
	sound("rbxasset://sounds/kerplunk.wav", root, 0.7, 1.0)
	addShake(model, root.Position, 0.3)
end
handlers.Flurry = function(model, root, n)
	playOnly(model, "BtlFlurry")
	local count = math.clamp(n or 6, 1, 8)
	for i = 1, count do
		task.delay(0.04 + (i - 1) * 0.075, function()
			if root.Parent then
				jabFlash(root, i)
				sound("rbxasset://sounds/swordslash.wav", root, 0.35, 1.3 + i * 0.04)
			end
		end)
	end
end
handlers.Uppercut = function(model, root)
	playOnly(model, "BtlUppercut")
	groundRing(root.Position - Vector3.new(0, 2.8, 0), 10, GOLD, 0.4)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.7, 0.5)
end
handlers.Burst = function(model, root, _n, pos)
	local p = if typeof(pos) == "Vector3" then pos else root.Position + root.CFrame.LookVector * 4
	-- screen-filling golden burst: big nested spheres, rings and rising clouds
	burst(p, 34, GOLD, 0.45)
	burst(p, 20, WHITE, 0.3)
	groundRing(p - Vector3.new(0, 3, 0), 26, GOLD, 0.5)
	task.delay(0.07, function()
		groundRing(p - Vector3.new(0, 3, 0), 38, WHITE, 0.55)
	end)
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		local ray = newPart(
			Enum.PartType.Block,
			if i % 2 == 0 then GOLD else WHITE,
			Vector3.new(0.6, 0.6, 3),
			0.15
		)
		local d = Vector3.new(math.cos(a), 0.6, math.sin(a)).Unit
		ray.CFrame = CFrame.lookAt(p + d * 3, p + d * 6)
		ray.Parent = Workspace
		TweenService
			:Create(ray, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.2, 0.2, 22),
				CFrame = CFrame.lookAt(p + d * 14, p + d * 20),
				Transparency = 1,
			})
			:Play()
		Debris:AddItem(ray, 0.45)
		cloud(p + Vector3.new(math.cos(a) * 7, -2, math.sin(a) * 7), 8)
	end
	sound("rbxasset://sounds/bass.wav", root, 1, 0.8)
	addShake(model, p, 1.2)
	-- full-screen golden flash for the local player when they are involved or close
	local char = player.Character
	local myRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if myRoot and (myRoot.Position - p).Magnitude < 40 then
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if pg then
			local gui = Instance.new("ScreenGui")
			gui.Name = "BeyondLimitFlash"
			gui.IgnoreGuiInset = true
			gui.ResetOnSpawn = false
			local f = Instance.new("Frame")
			f.Size = UDim2.fromScale(1, 1)
			f.BackgroundColor3 = GOLD
			f.BackgroundTransparency = 0.45
			f.BorderSizePixel = 0
			f.Parent = gui
			gui.Parent = pg
			TweenService:Create(f, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
			Debris:AddItem(gui, 0.6)
		end
	end
end
handlers.Whiff = function(model, root)
	stopClips(model)
	clearAura(model)
	cloud(root.Position - Vector3.new(0, 2.4, 0), 5)
end
handlers.Blocked = function(model, root)
	stopClips(model)
	burst(root.Position + root.CFrame.LookVector * 3.5, 5, WHITE, 0.15)
end
handlers.End = function(model)
	stopClips(model)
	clearAura(model)
end

Fx.OnClientEvent:Connect(
	function(kind: unknown, model: unknown, id: unknown, stage: unknown, n: unknown, a: unknown)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or not model:IsA("Model")
		then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local h = type(stage) == "string" and handlers[stage]
		if h and root then
			h(model, root, n :: number?, a)
		end
	end
)
