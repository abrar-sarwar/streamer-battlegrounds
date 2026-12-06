--!strict
-- Client presentation for WORLD CUP (ability id "world_cup"). Plays clips and draws the telegraph, the giant
-- football and the end shockwave. Purely cosmetic: the server owns position, hits and damage.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Fx = (ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx")) :: RemoteEvent

local ID = "world_cup"
local BALL_SPEED = 60 -- mirrors the server for smooth client prediction (visual only)
local BALL_RANGE = 55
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
RunService:BindToRenderStep("WorldCupShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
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
local telegraphs: { [Model]: { Instance } } = {}
local balls: { [Model]: Model } = {}

local function clearTelegraph(model: Model)
	local list = telegraphs[model]
	if list then
		for _, i in list do
			i:Destroy()
		end
		telegraphs[model] = nil
	end
end

-- 12 black "pentagons": flat discs at icosahedron face directions on a white sphere.
local function buildBall(): Model
	local m = Instance.new("Model")
	m.Name = "WorldCupBall"
	local body = newPart(Enum.PartType.Ball, WHITE, Vector3.one * 8, 0)
	body.Material = Enum.Material.SmoothPlastic
	body.Name = "Body"
	body.Parent = m
	local glow = newPart(Enum.PartType.Ball, GOLD, Vector3.one * 9.4, 0.7)
	glow.Name = "Glow"
	glow.Parent = m
	local phi = (1 + math.sqrt(5)) / 2
	local dirs: { Vector3 } = {}
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			table.insert(dirs, Vector3.new(0, a, b * phi).Unit)
			table.insert(dirs, Vector3.new(a, b * phi, 0).Unit)
			table.insert(dirs, Vector3.new(b * phi, 0, a).Unit)
		end
	end
	for i = 1, 12 do
		local d = dirs[i]
		local p = newPart(
			Enum.PartType.Cylinder,
			Color3.fromRGB(20, 20, 24),
			Vector3.new(0.5, 2.8, 2.8),
			0
		)
		p.Material = Enum.Material.SmoothPlastic
		p.Name = "Pent"
		p.CFrame = CFrame.lookAt(d * 3.9, d * 4.5) * CFrame.Angles(0, math.pi / 2, 0)
		p.Parent = m
	end
	m.PrimaryPart = body
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 22
	light.Brightness = 2
	light.Parent = body
	return m
end

local function launch(model: Model, origin: Vector3, look: Vector3)
	local old = balls[model]
	if old then
		old:Destroy()
	end
	local ball = buildBall()
	ball:PivotTo(CFrame.new(origin))
	ball.Parent = Workspace
	balls[model] = ball
	sound("rbxasset://sounds/bass.wav", ball.PrimaryPart :: BasePart, 0.8, 1.3)
	local started = os.clock()
	local roll = 0
	local nextPuff = 0
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function(dt)
		if balls[model] ~= ball or not ball.Parent then
			conn:Disconnect()
			return
		end
		local t = os.clock() - started
		local dist = math.min(BALL_SPEED * t, BALL_RANGE)
		local pos = origin + look * dist
		roll += (BALL_SPEED * dt) / 4
		local axis = look:Cross(Vector3.yAxis)
		ball:PivotTo(CFrame.new(pos) * CFrame.fromAxisAngle(axis, -roll) * CFrame.new())
		if t >= nextPuff then
			nextPuff = t + 0.07
			cloud(
				pos
					- Vector3.new(0, 2.5, 0)
					+ Vector3.new((math.random() - 0.5) * 4, 0, (math.random() - 0.5) * 4),
				5
			)
		end
		if t > 3 then -- safety: server Stop never arrived
			conn:Disconnect()
			ball:Destroy()
			balls[model] = nil
		end
	end)
	-- Golden speed trail
	local body = ball.PrimaryPart :: BasePart
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 3.5, 0), Vector3.new(0, -3.5, 0)
	a0.Parent, a1.Parent = body, body
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Lifetime = 0.35
	tr.LightEmission = 1
	tr.Color = ColorSequence.new(WHITE, GOLD)
	tr.Transparency = NumberSequence.new(0.2, 1)
	tr.Parent = body
end

local function stopBall(model: Model, pos: Vector3, reason: string)
	local ball = balls[model]
	balls[model] = nil
	if ball then
		ball:Destroy()
	end
	local floor = pos - Vector3.new(0, 3.5, 0)
	-- golden shockwave (visual only)
	groundRing(floor, 18, GOLD, 0.5)
	task.delay(0.08, function()
		groundRing(floor, 28, WHITE, 0.55)
	end)
	burst(pos, 22, GOLD, 0.35)
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		cloud(floor + Vector3.new(math.cos(a) * 6, 1.5, math.sin(a) * 6), 7)
	end
	sound("rbxasset://sounds/bass.wav", Workspace.Terrain, 1, if reason == "Wall" then 0.7 else 0.9)
	addShake(nil, pos, 0.9)
end

local function windup(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	clearTelegraph(model)
	stop(model, "WorldCupKick")
	play(model, "WorldCupWindup")
	sound("rbxasset://sounds/swordlunge.wav", root, 0.6, 0.6)

	-- trophy-style golden glow around the caster + ground arrow along the kick line
	local glow = newPart(Enum.PartType.Ball, GOLD, Vector3.one * 3, 0.6)
	glow.Parent = Workspace
	local arrow = newPart(Enum.PartType.Block, GOLD, Vector3.new(7, 0.15, BALL_RANGE), 0.65)
	arrow.Parent = Workspace
	local head = newPart(Enum.PartType.Block, GOLD, Vector3.new(11, 0.15, 6), 0.45)
	head.Parent = Workspace
	telegraphs[model] = { glow, arrow, head }
	local started = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - started
		if t > 0.8 or glow.Parent == nil or not root.Parent then
			conn:Disconnect()
			clearTelegraph(model)
			return
		end
		local look = root.CFrame.LookVector
		look = Vector3.new(look.X, 0, look.Z)
		if look.Magnitude < 0.01 then
			return
		end
		look = look.Unit
		local floor = root.Position - Vector3.new(0, 2.85, 0)
		glow.Position = root.Position + Vector3.new(0, 0.5, 0)
		glow.Size = Vector3.one * (3 + t * 9)
		glow.Transparency = 0.7 - t * 0.2
		arrow.CFrame =
			CFrame.lookAt(floor + look * (BALL_RANGE / 2 + 3), floor + look * (BALL_RANGE + 3))
		head.CFrame =
			CFrame.lookAt(floor + look * (BALL_RANGE + 6), floor + look * (BALL_RANGE + 7))
		arrow.Transparency = 0.8 - 0.3 * math.abs(math.sin(t * 14))
	end)
	groundRing(root.Position - Vector3.new(0, 2.8, 0), 9, GOLD, 0.6)
end

local handlers: { [string]: (model: Model, n: number?, a: any, b: any) -> () } = {}
handlers.Windup = function(model)
	windup(model)
end
handlers.Kick = function(model)
	clearTelegraph(model)
	stop(model, "WorldCupWindup")
	play(model, "WorldCupKick")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		sound("rbxasset://sounds/swordslash.wav", root, 0.8, 0.7)
		burst(root.Position + root.CFrame.LookVector * 3, 9, GOLD, 0.25)
		addShake(model, root.Position, 0.5)
	end
end
handlers.Launch = function(model, _n, origin, look)
	launch(model, origin, look)
end
handlers.Stop = function(model, _n, pos, reason)
	stopBall(model, pos, reason)
end
local function finish(model: Model)
	clearTelegraph(model)
	stop(model, "WorldCupWindup")
	stop(model, "WorldCupKick")
end
handlers.End = finish
handlers.Cancel = finish

Fx.OnClientEvent:Connect(
	function(
		kind: unknown,
		model: unknown,
		id: unknown,
		stage: unknown,
		n: unknown,
		a: unknown,
		b: unknown
	)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or not model:IsA("Model")
		then
			return
		end
		local h = type(stage) == "string" and handlers[stage]
		if h then
			h(model, n :: number?, a, b)
		end
	end
)
