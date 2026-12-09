--!strict
-- Client presentation for WORLD CUP (ability id "world_cup"). Plays clips and draws the telegraph, the giant
-- football and the end shockwave. Purely cosmetic: the server owns position, hits and damage.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Fx = (ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx")) :: RemoteEvent
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("ishow_speed")

local ID = "world_cup"
local BALL_SPEED = 70 -- mirrors the server for smooth client prediction (visual only)
local BALL_RANGE = 70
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
	SoundKit.Apply(s, "speed", id, volume)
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

-- Screen shake through the shared ImpactFrame helper, only when near / involving the local player.
local function addShake(model: Model?, pos: Vector3, mag: number)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and ((model ~= nil and model == char) or (root.Position - pos).Magnitude < 70) then
		ImpactFrame.Shake(mag)
	end
end
local function nearMe(pos: Vector3, dist: number): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - pos).Magnitude < dist
end

-- Freeze the caster's animation for a beat on heavy beats.
local function hitstop(model: Model, seconds: number)
	local per = cache[model]
	if not per then
		return
	end
	local playing: { AnimationTrack } = {}
	for _, t in per do
		if t.IsPlaying then
			t:AdjustSpeed(0.05)
			table.insert(playing, t)
		end
	end
	task.delay(seconds, function()
		for _, t in playing do
			t:AdjustSpeed(1)
		end
	end)
end

-- Stretchy rubber leg (client visual): hides the real right leg and draws a shaft + shoe.
-- theta: 0 = hanging down, +forward (degrees); len: studs from the hip.
type Leg = {
	Folder: Folder,
	Shaft: Part,
	Shoe: Part,
	Hidden: { BasePart },
	Root: BasePart,
	Dead: boolean,
}
local legs: { [Model]: Leg } = setmetatable({}, { __mode = "k" }) :: any
local function killLeg(model: Model)
	local l = legs[model]
	if not l then
		return
	end
	legs[model] = nil
	l.Dead = true
	for _, p in l.Hidden do
		if p.Parent then
			p.LocalTransparencyModifier = 0
		end
	end
	l.Folder:Destroy()
end
local function makeLeg(model: Model, root: BasePart): Leg
	killLeg(model)
	local hidden: { BasePart } = {}
	for _, n in { "RightUpperLeg", "RightLowerLeg", "RightFoot" } do
		local p = model:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			p.LocalTransparencyModifier = 1
			table.insert(hidden, p)
		end
	end
	local upper = model:FindFirstChild("RightUpperLeg") :: BasePart?
	local folder = Instance.new("Folder")
	folder.Name = "RubberLeg"
	folder.Parent = Workspace
	local shaft = newPart(
		Enum.PartType.Cylinder,
		if upper then upper.Color else Color3.fromRGB(60, 80, 140),
		Vector3.one,
		0
	)
	shaft.Material = Enum.Material.SmoothPlastic
	shaft.Parent = folder
	local shoe = newPart(Enum.PartType.Ball, WHITE, Vector3.one * 2.2, 0)
	shoe.Material = Enum.Material.SmoothPlastic
	shoe.Parent = folder
	local l: Leg =
		{ Folder = folder, Shaft = shaft, Shoe = shoe, Hidden = hidden, Root = root, Dead = false }
	legs[model] = l
	return l
end
local function poseLeg(l: Leg, thetaDeg: number, len: number)
	if l.Dead or not l.Root.Parent then
		return
	end
	local cf = l.Root.CFrame
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local hip = cf:PointToWorldSpace(Vector3.new(0.5, -0.9, 0))
	local th = math.rad(thetaDeg)
	local dir = Vector3.new(0, -math.cos(th), 0) + look * math.sin(th)
	local tip = hip + dir * len
	local thick = math.clamp(9 / len, 0.55, 1.1)
	local mid = hip + dir * (len / 2)
	l.Shaft.Size = Vector3.new(len, thick, thick)
	l.Shaft.CFrame = CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.pi / 2, 0)
	l.Shoe.CFrame = CFrame.lookAt(tip, tip + dir)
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
	local body = newPart(Enum.PartType.Ball, WHITE, Vector3.one * 10, 0)
	body.Material = Enum.Material.SmoothPlastic
	body.Name = "Body"
	body.Parent = m
	local glow = newPart(Enum.PartType.Ball, GOLD, Vector3.one * 11.8, 0.7)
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
			Vector3.new(0.6, 3.6, 3.6),
			0
		)
		p.Material = Enum.Material.SmoothPlastic
		p.Name = "Pent"
		p.CFrame = CFrame.lookAt(d * 4.9, d * 5.6) * CFrame.Angles(0, math.pi / 2, 0)
		p.Parent = m
	end
	m.PrimaryPart = body
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 32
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
		roll += (BALL_SPEED * dt) / 5
		local axis = look:Cross(Vector3.yAxis)
		ball:PivotTo(CFrame.new(pos) * CFrame.fromAxisAngle(axis, -roll) * CFrame.new())
		if t >= nextPuff then
			nextPuff = t + 0.07
			cloud(
				pos
					- Vector3.new(0, 3.5, 0)
					+ Vector3.new((math.random() - 0.5) * 4, 0, (math.random() - 0.5) * 4),
				5
			)
		end
		if t > BALL_RANGE / BALL_SPEED + 1.5 then -- safety: server Stop never arrived
			conn:Disconnect()
			ball:Destroy()
			balls[model] = nil
		end
	end)
	-- Golden speed trail
	local body = ball.PrimaryPart :: BasePart
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 5, 0), Vector3.new(0, -5, 0)
	a0.Parent, a1.Parent = body, body
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Lifetime = 0.55
	tr.LightEmission = 1
	tr.Color = ColorSequence.new(WHITE, GOLD)
	tr.Transparency = NumberSequence.new(0.2, 1)
	tr.Parent = body
end

local function goldRings(floor: Vector3, scale: number)
	groundRing(floor, 18 * scale, GOLD, 0.55)
	task.delay(0.08, function()
		groundRing(floor, 28 * scale, WHITE, 0.6)
	end)
	task.delay(0.16, function()
		groundRing(floor, 40 * scale, GOLD, 0.7)
	end)
end

local function stopBall(model: Model, pos: Vector3, reason: string)
	local ball = balls[model]
	balls[model] = nil
	if ball then
		ball:Destroy()
	end
	local floor = pos - Vector3.new(0, 4, 0)
	-- golden shockwave (visual only)
	goldRings(floor, 1)
	burst(pos, 28, GOLD, 0.4)
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		cloud(floor + Vector3.new(math.cos(a) * 8, 1.5, math.sin(a) * 8), 8)
	end
	sound("rbxasset://sounds/bass.wav", Workspace.Terrain, 1, if reason == "Wall" then 0.6 else 0.8)
	addShake(nil, pos, 3)
end

local function windup(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	clearTelegraph(model)
	stop(model, "WorldCupKick")
	play(model, "WorldCupWindup")
	sound("rbxasset://sounds/swordlunge.wav", root, 0.6, 0.5)

	-- trophy-style golden glow + aura rings, ground arrow lane along the kick line, stretching rubber leg
	local glow = newPart(Enum.PartType.Ball, GOLD, Vector3.one * 3, 0.6)
	glow.Parent = Workspace
	local aura = newPart(Enum.PartType.Cylinder, GOLD, Vector3.new(0.3, 8, 8), 0.5)
	aura.Parent = Workspace
	local arrow = newPart(Enum.PartType.Block, GOLD, Vector3.new(11, 0.15, BALL_RANGE), 0.65)
	arrow.Parent = Workspace
	local head = newPart(Enum.PartType.Block, GOLD, Vector3.new(16, 0.15, 8), 0.45)
	head.Parent = Workspace
	telegraphs[model] = { glow, aura, arrow, head }
	local leg = makeLeg(model, root)
	local started = os.clock()
	local lastCloud = 0
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - started
		if t > 1.1 or glow.Parent == nil or not root.Parent then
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
		glow.Size = Vector3.one * (3 + t * 10)
		glow.Transparency = 0.7 - math.min(t, 0.9) * 0.2
		aura.CFrame = CFrame.new(floor + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		aura.Size = Vector3.new(0.3, 8 + 4 * math.sin(t * 12), 8 + 4 * math.sin(t * 12))
		arrow.CFrame =
			CFrame.lookAt(floor + look * (BALL_RANGE / 2 + 3), floor + look * (BALL_RANGE + 3))
		head.CFrame =
			CFrame.lookAt(floor + look * (BALL_RANGE + 7), floor + look * (BALL_RANGE + 8))
		arrow.Transparency = 0.8 - 0.3 * math.abs(math.sin(t * 14))
		if t > 0.2 and t - lastCloud > 0.09 then
			lastCloud = t
			cloud(floor + Vector3.new((math.random() - 0.5) * 5, 0.8, (math.random() - 0.5) * 5), 3)
		end
		-- leg stretches back and up behind him, trembling at full tension
		local f = math.clamp((t - 0.2) / 0.55, 0, 1)
		f = f * f * (3 - 2 * f)
		local tremble = if t > 0.75 then math.sin(t * 60) * 1.5 else 0
		poseLeg(leg, -15 - 73 * f + tremble, 3.6 + 9 * f)
	end)
	groundRing(root.Position - Vector3.new(0, 2.8, 0), 9, GOLD, 0.6)
	task.delay(0.35, function()
		if root.Parent then
			groundRing(root.Position - Vector3.new(0, 2.8, 0), 13, WHITE, 0.6)
		end
	end)
end

-- Overhead scissor kick: the rubber leg whips from far behind, over the top, through the ball position.
local function kick(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	clearTelegraph(model)
	stop(model, "WorldCupWindup")
	play(model, "WorldCupKick")
	sound("rbxasset://sounds/swordslash.wav", root, 0.9, 0.6)
	local leg = legs[model] or makeLeg(model, root)
	local started = os.clock()
	local impacted = false
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - started
		if t > 0.9 or leg.Dead or not root.Parent then
			conn:Disconnect()
			killLeg(model)
			return
		end
		if t < 0.12 then
			poseLeg(leg, -88 - 6 * (t / 0.12), 12.5) -- final tension before the whip
		elseif t < 0.42 then
			local a = (t - 0.12) / 0.3
			a = 1 - (1 - a) ^ 3 -- whip: fast start, decelerating over the top
			poseLeg(leg, -94 + 275 * a, 12.5 + 3 * math.sin(a * math.pi))
			if not impacted and a > 0.55 then
				impacted = true
				local foot = root.Position + root.CFrame.LookVector * 5 + Vector3.new(0, 2, 0)
				burst(foot, 14, GOLD, 0.25)
				groundRing(root.Position - Vector3.new(0, 2.8, 0), 14, WHITE, 0.4)
				addShake(model, root.Position, 2.5)
				hitstop(model, 0.07)
				sound("rbxasset://sounds/kerplunk.wav", root, 1, 0.5)
			end
		else
			local a = math.clamp((t - 0.42) / 0.4, 0, 1)
			a = a * a * (3 - 2 * a)
			poseLeg(leg, 181 - 181 * a, 15.5 - 12.5 * a) -- recoil back to a normal leg length
		end
	end)
end

local handlers: { [string]: (model: Model, n: number?, a: any, b: any) -> () } = {}
handlers.Windup = function(model)
	windup(model)
end
handlers.Kick = function(model)
	kick(model)
end
handlers.Launch = function(model, _n, origin, look)
	launch(model, origin, look)
end
handlers.Stop = function(model, _n, pos, reason)
	stopBall(model, pos, reason)
end
-- n = radius, a = position, b = 1 on a victim hit, 0 at the end of the flight
handlers.ArenaImpact = function(model, n, pos, hit)
	if typeof(pos) ~= "Vector3" then
		return
	end
	local strength = if hit == 1 then 7 else 4
	ImpactFrame.Arena(pos, if type(n) == "number" then n else 150, strength)
	if hit == 1 then
		local floor = pos - Vector3.new(0, 4, 0)
		goldRings(floor, 1.2)
		burst(pos, 30, GOLD, 0.4)
		sound("rbxasset://sounds/bass.wav", Workspace.Terrain, 1, 0.5)
		if nearMe(pos, 150) then
			hitstop(model, 0.1)
		end
	end
end
local function finish(model: Model)
	clearTelegraph(model)
	killLeg(model)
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
		local h = if type(stage) == "string" then handlers[stage] else nil
		if h then
			h(model, n :: number?, a, b)
		end
	end
)
