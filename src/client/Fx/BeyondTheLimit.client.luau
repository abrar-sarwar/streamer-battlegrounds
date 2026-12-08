--!strict
-- Client presentation for BEYOND THE LIMIT (ability id "beyond_the_limit"): slingshot grab (rubber arm),
-- drum gatling (pooled rubber arms), colossal uppercut (giant fist, pillar, arena impact). Purely cosmetic.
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
local RubberArm = require(script.Parent.Lib.RubberArm)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("ishow_speed")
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

local function involved(model: Model?, pos: Vector3, radius: number): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil
		and ((model ~= nil and model == char) or (root.Position - pos).Magnitude < radius)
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

-- ───────────── rubber arm pool (max 2 live arms per caster, well under the cap of 4) ─────────────
type Slot = {
	Arm: any,
	T0: number,
	Out: number,
	Hold: number,
	Back: number,
	Goal: () -> Vector3,
	Fist: number,
	OnImpact: (() -> ())?,
	Fired: boolean,
}
type Pool = { Right: Slot?, Left: Slot?, Arms: { [string]: any }, Conn: RBXScriptConnection }
local pools: { [Model]: Pool } = {}

local function killPool(model: Model)
	local pool = pools[model]
	if not pool then
		return
	end
	pools[model] = nil
	pool.Conn:Disconnect()
	for _, a in pool.Arms do
		a:Destroy()
	end
end

local function getPool(model: Model): Pool
	local existing = pools[model]
	if existing then
		return existing
	end
	local pool: Pool = { Arms = {}, Conn = nil :: any }
	pool.Conn = RunService.RenderStepped:Connect(function()
		if not model.Parent then
			killPool(model)
			return
		end
		for _, side in { "Right", "Left" } do
			local slot = (pool :: any)[side] :: Slot?
			local arm = pool.Arms[side]
			if arm then
				local from = arm:Shoulder()
				if slot then
					local t = os.clock() - slot.T0
					local goal = slot.Goal()
					if t < slot.Out then
						local a = t / slot.Out
						arm:SetTarget(from:Lerp(goal, 1 - (1 - a) ^ 3), slot.Fist)
					elseif t < slot.Out + slot.Hold then
						if not slot.Fired then
							slot.Fired = true
							if slot.OnImpact then
								task.spawn(slot.OnImpact)
							end
						end
						arm:SetTarget(goal, slot.Fist)
					elseif t < slot.Out + slot.Hold + slot.Back then
						local a = (t - slot.Out - slot.Hold) / slot.Back
						arm:SetTarget(goal:Lerp(from, a * a), slot.Fist)
					else
						(pool :: any)[side] = nil
					end
				else
					-- idle between punches: fist tucked at the guard so the hidden real arm is not missed
					local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
					if root then
						arm:SetTarget(
							from + root.CFrame.LookVector * 1.6 + Vector3.new(0, -0.4, 0),
							1
						)
					end
				end
			end
		end
	end)
	pools[model] = pool
	return pool
end

local function punch(
	model: Model,
	side: string,
	goal: () -> Vector3,
	out: number,
	hold: number,
	back: number,
	fist: number,
	onImpact: (() -> ())?
)
	local pool = getPool(model)
	if not pool.Arms[side] then
		pool.Arms[side] = RubberArm.new(model, side, { Thickness = 1, FistSize = 1.9 })
	end
	(pool :: any)[side] = {
		Arm = pool.Arms[side],
		T0 = os.clock(),
		Out = out,
		Hold = hold,
		Back = back,
		Goal = goal,
		Fist = fist,
		OnImpact = onImpact,
		Fired = false,
	} :: Slot
end

local function releaseArms(model: Model)
	killPool(model)
end

-- hit-stop: freeze the caster's playing tracks briefly (slow = speed multiplier)
local function hitstop(model: Model, seconds: number, slow: number)
	local per = cache[model]
	if not per then
		return
	end
	for _, t in per do
		if t.IsPlaying then
			t:AdjustSpeed(slow)
			task.delay(seconds, function()
				if t.IsPlaying then
					t:AdjustSpeed(1)
				end
			end)
		end
	end
end

-- ───────────── giant fist ─────────────
local fists: { [Model]: Part } = {}
local function clearFist(model: Model)
	local f = fists[model]
	if f then
		fists[model] = nil
		f:Destroy()
	end
end
local function giantFist(model: Model, root: BasePart, swell: number)
	clearFist(model)
	local fist = newPart(Enum.PartType.Ball, WHITE, Vector3.one * 2, 0.05)
	fist.Name = "GiantFist"
	fist.Parent = Workspace
	fists[model] = fist
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 40
	light.Brightness = 4
	light.Parent = fist
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 7, 0), Vector3.new(0, -7, 0)
	a0.Parent, a1.Parent = fist, fist
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.45
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(WHITE, GOLD)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Parent = fist
	local halo = newPart(Enum.PartType.Ball, GOLD, Vector3.one * 2, 0.6)
	halo.Parent = fist
	TweenService
		:Create(fist, TweenInfo.new(swell, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = Vector3.one * 16,
		})
		:Play()
	TweenService:Create(halo, TweenInfo.new(swell), { Size = Vector3.one * 22 }):Play()
	local started = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		if fist.Parent == nil or not root.Parent or os.clock() - started > 4 then
			conn:Disconnect()
			if fists[model] == fist then
				fists[model] = nil
			end
			fist:Destroy()
			return
		end
		local cf = root.CFrame * CFrame.new(2.5, 3.5, -9)
		fist.CFrame = cf * CFrame.Angles(0, 0, (os.clock() - started) * 3)
		halo.CFrame = cf
	end)
end

local CLIPS = { "BtlSling", "BtlBarrage", "BtlColossal" }
local function stopClips(model: Model)
	for _, c in CLIPS do
		stop(model, c)
	end
end
local function playOnly(model: Model, name: string)
	stopClips(model)
	play(model, name)
end

local function victimPos(v: unknown, fallback: Vector3): () -> Vector3
	local last = fallback
	return function()
		-- follows the live victim; once dead/removed it freezes on the last known spot (the server also sends one
		-- as the fallback) so the finisher keeps playing instead of bailing
		if typeof(v) == "Instance" and v.Parent and v:GetAttribute("Alive") ~= false then
			local r = (v :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
			if r then
				last = r.Position
			end
		end
		return last
	end
end

local function pillar(pos: Vector3)
	local p = newPart(Enum.PartType.Block, GOLD, Vector3.new(16, 160, 16), 0.2)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 70, 0))
	p.Parent = Workspace
	TweenService:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(2, 160, 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, 0.8)
	local core = newPart(Enum.PartType.Block, WHITE, Vector3.new(7, 160, 7), 0.1)
	core.CFrame = p.CFrame
	core.Parent = Workspace
	TweenService
		:Create(core, TweenInfo.new(0.45), { Size = Vector3.new(1, 160, 1), Transparency = 1 })
		:Play()
	Debris:AddItem(core, 0.5)
end

local handlers: { [string]: (model: Model, root: BasePart, n: number?, a: any, b: any) -> () } = {}
handlers.Windup = function(model, root)
	playOnly(model, "BtlSling")
	aura(model, root, 5)
	groundRing(root.Position - Vector3.new(0, 2.8, 0), 8, GOLD, 0.45)
	cloud(root.Position - Vector3.new(0, 2.4, 0), 6)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.6, 0.6)
end
handlers.Grab = function(model, root, _n, v, lastPos)
	local fallback = if typeof(lastPos) == "Vector3"
		then lastPos
		else root.Position + root.CFrame.LookVector * 30
	local goal = victimPos(v, fallback)
	punch(
		model,
		"Right",
		function()
			return goal() + Vector3.new(0, 0.5, 0)
		end,
		0.1,
		0.34,
		0.14,
		1.8,
		function()
			burst(goal(), 7, WHITE, 0.2)
			sound("rbxasset://sounds/kerplunk.wav", root, 0.8, 0.9)
			ImpactFrame.Shake(1.2)
		end
	)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.7, 1.4)
end
handlers.Yank = function(_model, root)
	trailOn(root, 0.4)
	speedLines(root, root.CFrame.LookVector)
	cloud(root.Position - Vector3.new(0, 2.4, 0), 6)
end
handlers.Barrage = function(model, root)
	playOnly(model, "BtlBarrage")
	releaseArms(model) -- fresh pool for the gatling
	sound("rbxasset://sounds/bass.wav", root, 0.7, 0.7)
	local pool = getPool(model)
	pool.Arms.Right = RubberArm.new(model, "Right", { Thickness = 1, FistSize = 1.9 })
	pool.Arms.Left = RubberArm.new(model, "Left", { Thickness = 1, FistSize = 1.9 })
end
handlers.Punch = function(model, root, n, v, lastPos)
	local i = n or 1
	local side = if i % 2 == 1 then "Right" else "Left"
	local base = victimPos(
		v,
		if typeof(lastPos) == "Vector3" then lastPos else root.Position + root.CFrame.LookVector * 5
	)
	local jitter = Vector3.new((math.random() - 0.5) * 2.4, (math.random() - 0.5) * 2.6, 0)
	local big = i % 4 == 0
	punch(
		model,
		side,
		function()
			return base() + jitter
		end,
		0.05,
		0.05,
		0.07,
		if big then 2.6 else 1.6,
		function()
			burst(base() + jitter, if big then 6 else 3.5, if i % 2 == 0 then GOLD else WHITE, 0.14)
			-- drums-of-liberation rhythm: deeper bass on every 4th, tick otherwise
			sound(
				if big then "rbxasset://sounds/bass.wav" else "rbxasset://sounds/kerplunk.wav",
				root,
				if big then 0.9 else 0.45,
				0.9 + (i % 4) * 0.12
			)
			if involved(model, base(), 45) then
				ImpactFrame.Shake(if big then 1.8 else 0.6)
			end
			if big then
				hitstop(model, 0.05, 0.05)
			end
			if (i == 6 or i == 12) and involved(model, base(), 60) then
				ImpactFrame.Flash(0.3)
			end
		end
	)
end
handlers.BarrageEnd = function(model)
	releaseArms(model)
end
handlers.Colossal = function(model, root)
	releaseArms(model)
	playOnly(model, "BtlColossal")
	aura(model, root, 3)
	giantFist(model, root, 0.6)
	groundRing(root.Position - Vector3.new(0, 2.8, 0), 12, GOLD, 0.6)
	sound("rbxasset://sounds/bass.wav", root, 0.8, 0.5)
	if involved(model, root.Position, 60) then
		ImpactFrame.Shake(1.5)
	end
end
handlers.Impact = function(model, root, _n, pos)
	local p = if typeof(pos) == "Vector3" then pos else root.Position + root.CFrame.LookVector * 4
	burst(p, 40, GOLD, 0.5)
	burst(p, 24, WHITE, 0.3)
	groundRing(p - Vector3.new(0, 3, 0), 30, GOLD, 0.55)
	task.delay(0.08, function()
		groundRing(p - Vector3.new(0, 3, 0), 46, WHITE, 0.6)
	end)
	pillar(p)
	for i = 1, 8 do
		local ang = i / 8 * math.pi * 2
		cloud(p + Vector3.new(math.cos(ang) * 8, -2, math.sin(ang) * 8), 9)
	end
	sound("rbxasset://sounds/bass.wav", root, 1, 0.6)
	sound("rbxasset://sounds/kerplunk.wav", root, 1, 0.5)
	if involved(model, p, 90) then
		ImpactFrame.Shake(6)
		ImpactFrame.FovPunch(24, 0.7)
	end
	hitstop(model, 0.35, 0.1) -- slow-mo on the caster
	task.delay(0.3, function()
		clearFist(model)
	end)
end
handlers.ArenaImpact = function(_model, _root, radius, pos)
	if typeof(pos) == "Vector3" then
		ImpactFrame.Arena(pos, radius or 250, 5)
	end
end
handlers.Whiff = function(model, root)
	punch(model, "Right", function()
		return root.Position + root.CFrame.LookVector * 38
	end, 0.12, 0.05, 0.2, 1.8, nil)
	cloud(root.Position - Vector3.new(0, 2.4, 0), 5)
	task.delay(0.5, function()
		releaseArms(model)
	end)
end
handlers.Blocked = function(model, root)
	releaseArms(model)
	burst(root.Position + root.CFrame.LookVector * 3.5, 5, WHITE, 0.15)
end
handlers.End = function(model)
	stopClips(model)
	releaseArms(model)
	clearFist(model)
	clearAura(model)
end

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
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local h = type(stage) == "string" and handlers[stage]
		if h and root then
			h(model, root, n :: number?, a, b)
		end
	end
)
