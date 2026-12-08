--!strict
-- Client presentation for AROUND THE WORLD (awakened key 1). Plays clips + self-cleaning FX only.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Clips = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Animation"):WaitForChild("Clips")
)
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent
local player = Players.LocalPlayer

local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(255, 215, 90)
local RubberArm = require(script.Parent.Lib.RubberArm)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("ishow_speed")

local ID = "around_the_world"
local ALL = { "AtwWindup", "AtwOrbit", "AtwStrike", "AtwSlam", "AtwLaunch" }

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
	for _, other in ALL do
		if other ~= name then
			local perModel = cache[model]
			local t = perModel and perModel[other]
			if t and t.IsPlaying then
				t:Stop(0.05)
			end
		end
	end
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

local function ringAt(pos: Vector3, radius: number, color: Color3)
	local p = part(
		Vector3.new(0.4, 2, 2),
		CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		Enum.PartType.Cylinder
	)
	TweenService:Create(p, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, 0.4)
end

local function puff(pos: Vector3, scale: number, color: Color3?)
	local p = part(Vector3.one * 1.5, CFrame.new(pos), color or WHITE, Enum.PartType.Ball)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 0.35
	TweenService:Create(p, TweenInfo.new(0.5), { Size = Vector3.one * 4 * scale, Transparency = 1 })
		:Play()
	Debris:AddItem(p, 0.55)
end

local function trailOn(root: BasePart, seconds: number)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 2, 0), Vector3.new(0, -2, 0)
	a0.Parent, a1.Parent = root, root
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = a0, a1
	t.Lifetime = 0.45
	t.LightEmission = 1
	t.Color = ColorSequence.new(WHITE, GOLD)
	t.Transparency = NumberSequence.new(0.1, 1)
	t.Parent = root
	task.delay(seconds, function()
		t.Enabled = false
		Debris:AddItem(t, 0.6)
		Debris:AddItem(a0, 0.6)
		Debris:AddItem(a1, 0.6)
	end)
end

local function sound(id: string, parent: Instance, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = id -- placeholder built-in
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.Parent = parent
	SoundKit.Apply(s, "speed", id, volume)
	s:Play()
	Debris:AddItem(s, 2)
end

local function shake(mag: number)
	ImpactFrame.Shake(mag)
end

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
	return a ~= nil and b ~= nil and (a.Position - b.Position).Magnitude < 80
end

-- Freeze the caster's animation for a beat on heavy hits.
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

type Cast = { Arms: { RubberArm.Arm }, Conns: { RBXScriptConnection }, Junk: { Instance } }
local casts: { [Model]: Cast } = setmetatable({}, { __mode = "k" }) :: any

local function cast(model: Model): Cast
	local c = casts[model]
	if not c then
		c = { Arms = {}, Conns = {}, Junk = {} }
		casts[model] = c
	end
	return c :: Cast
end

local function cleanup(model: Model)
	local c = casts[model]
	if not c then
		return
	end
	casts[model] = nil
	for _, a in c.Arms do
		a:Destroy()
	end
	for _, k in c.Conns do
		k:Disconnect()
	end
	for _, i in c.Junk do
		i:Destroy()
	end
end

local function newArm(model: Model, side: string, thick: number, fist: number): RubberArm.Arm
	local c = cast(model)
	-- cap simultaneous arms per caster
	while #c.Arms >= 4 do
		local old = table.remove(c.Arms, 1)
		if old then
			old:Destroy()
		end
	end
	local arm = RubberArm.new(model, side, { Thickness = thick, FistSize = fist })
	table.insert(c.Arms, arm)
	return arm
end

local function rootOf(m: Instance?): BasePart?
	if m and m:IsA("Model") then
		return m:FindFirstChild("HumanoidRootPart") :: BasePart?
	end
	return nil
end

-- Victim position tracker that survives the victim dying or being removed: follows the live root while the victim
-- is alive, then freezes on the last known position (server also passes one as `fallback`). Lets every stage
-- play out fully instead of bailing when the target is gone.
local function tracker(m: Instance?, fallback: unknown): (() -> Vector3)?
	local r = rootOf(m)
	local pos: Vector3? = if typeof(fallback) == "Vector3" then fallback else nil
	if r then
		pos = r.Position
	end
	if not pos then
		return nil
	end
	local last: Vector3 = pos
	return function()
		if r and r.Parent and (m :: Instance):GetAttribute("Alive") ~= false then
			last = r.Position
		end
		return last
	end
end

local function groundRingAt(pos: Vector3, radius: number, color: Color3, delay: number?)
	task.delay(delay or 0, function()
		ringAt(pos, radius, color)
	end)
end

-- Ground shockwave: 3 staggered rings, dust ring, dark crater disc.
local function groundShock(pos: Vector3, big: number)
	groundRingAt(pos, 10 * big, WHITE)
	groundRingAt(pos, 16 * big, GOLD, 0.06)
	groundRingAt(pos, 23 * big, WHITE, 0.12)
	local crater = part(
		Vector3.new(0.3, 9 * big, 9 * big),
		CFrame.new(pos + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(40, 36, 34),
		Enum.PartType.Cylinder
	)
	crater.Material = Enum.Material.SmoothPlastic
	crater.Transparency = 0.2
	TweenService:Create(crater, TweenInfo.new(0.9), { Transparency = 1 }):Play()
	Debris:AddItem(crater, 1)
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		puff(pos + Vector3.new(math.cos(a) * 5 * big, 1.5, math.sin(a) * 5 * big), 1.5 * big, WHITE)
	end
end

local function near(model: Model): boolean
	return involvesMe(model)
end

local handlers: { [string]: (model: Model, root: BasePart, n: any, a: any, b: any) -> () } = {}

handlers.Windup = function(model, root)
	play(model, "AtwWindup")
	local floorPos = root.Position - Vector3.new(0, 2.8, 0)
	ringAt(floorPos, 7, GOLD)
	groundRingAt(floorPos, 11, WHITE, 0.15)
	for i = 1, 5 do
		local ang = i / 5 * math.pi * 2
		puff(floorPos + Vector3.new(math.cos(ang) * 2.5, 0.8, math.sin(ang) * 2.5), 0.9, WHITE)
	end
	sound("rbxasset://sounds/swordlunge.wav", root, 0.5, 0.6)
end

-- Stage 1: lasso orbit. Both rubber arms circle the victim while a helix of white beads wraps them.
handlers.Orbit = function(model, root, n, victimModel, lastPos)
	play(model, "AtwOrbit")
	trailOn(root, 0.9)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.7, 1.4)
	local vpos = tracker(victimModel, lastPos)
	if not vpos then
		return
	end
	local c = cast(model)
	local duration = if type(n) == "number" then n else 0.75
	local armR = newArm(model, "Right", 0.9, 1.7)
	local armL = newArm(model, "Left", 0.9, 1.7)
	local beads: { Part } = {}
	for _ = 1, 12 do
		local b = part(Vector3.one * 0.9, CFrame.new(), WHITE, Enum.PartType.Ball)
		b.Transparency = 0.25
		table.insert(beads, b)
		table.insert(c.Junk, b)
	end
	local t0 = os.clock()
	local lastPuff = 0
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > duration + 0.1 or not root.Parent then -- dead/removed victim: keep circling the last spot
			conn:Disconnect()
			for _, b in beads do
				TweenService
					:Create(b, TweenInfo.new(0.2), { Transparency = 1, Size = Vector3.one * 0.2 })
					:Play()
				Debris:AddItem(b, 0.25)
			end
			return
		end
		local f = math.clamp(t / duration, 0, 1)
		local r = 9 - 5.5 * f
		local phi = t * 15
		local center = vpos()
		armR:SetTarget(center + Vector3.new(math.cos(phi) * r, 1.2, math.sin(phi) * r), 1)
		armL:SetTarget(
			center + Vector3.new(math.cos(phi + math.pi) * r, -0.6, math.sin(phi + math.pi) * r),
			1
		)
		for i, b in beads do
			local a = phi + i * 0.55
			local h = (i - 6.5) * 0.42
			local rr = (r * 0.55) * (1 - 0.35 * f) + 1.2
			b.Position = center + Vector3.new(math.cos(a) * rr, h, math.sin(a) * rr)
		end
		if t - lastPuff > 0.07 then
			lastPuff = t
			puff(root.Position - Vector3.new(0, 1.8, 0), 0.8, WHITE)
		end
	end)
	table.insert(c.Conns, conn)
end

-- Opener: the lasso snaps tight and the right arm whips into the victim.
handlers.Strike = function(model, root, _n, victimModel, lastPos)
	play(model, "AtwStrike")
	local vpos = tracker(victimModel, lastPos)
	local c = casts[model]
	if c then
		for _, a in c.Arms do
			a:Destroy()
		end
		c.Arms = {}
	end
	if not vpos then
		return
	end
	local arm = newArm(model, "Right", 1.1, 2.2)
	arm:Punch(
		function()
			return vpos() + Vector3.new(0, 0.8, 0)
		end,
		0.08,
		0.12,
		0.2,
		function()
			puff(vpos(), 1.2, GOLD)
			ringAt(vpos() - Vector3.new(0, 2.8, 0), 6, WHITE)
			if near(model) then
				shake(1.5)
			end
			sound("rbxasset://sounds/kerplunk.wav", root, 0.6, 1.2)
		end,
		1.2
	)
end

-- Stage 2: rocket slingshot slam. Arm shoots out and grabs, he is slung in, a huge overhead slam follows.
handlers.Slam = function(model, root, _n, victimModel, lastPos)
	play(model, "AtwSlam")
	local vpos = tracker(victimModel, lastPos)
	if not vpos then
		return
	end
	local c = cast(model)
	local grab = newArm(model, "Right", 1.2, 2.4)
	grab:Punch(
		function()
			return vpos()
		end,
		0.2,
		0.1,
		0.12,
		function()
			puff(vpos(), 1.4, GOLD)
			sound("rbxasset://sounds/swordlunge.wav", root, 0.6, 0.8)
		end,
		1.3
	)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.7, 0.5)

	-- the slingshot: speed trail while he is flung in
	task.delay(0.3, function()
		if not root.Parent then
			return
		end
		trailOn(root, 0.35)
		sound("rbxasset://sounds/swordslash.wav", root, 0.8, 0.6)
	end)

	-- the overhead slam arm (custom path: up and over, then crashing down)
	task.delay(0.3, function()
		if not root.Parent or casts[model] ~= c then
			return
		end
		local arm = newArm(model, "Left", 1.7, 4.2)
		local t0 = os.clock()
		local impacted = false
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function()
			local t = os.clock() - t0
			if t > 0.55 or not root.Parent then -- victim death does not cut the slam short
				conn:Disconnect()
				arm:Destroy()
				return
			end
			local floorPos = vpos() - Vector3.new(0, 2.8, 0)
			local up = root.Position + Vector3.new(0, 18, 0) + root.CFrame.LookVector * 1.5
			local goal: Vector3
			if t < 0.15 then
				local a = t / 0.15
				a = a * a * (3 - 2 * a)
				goal = arm:Shoulder():Lerp(up, a)
			elseif t < 0.25 then
				local a = (t - 0.15) / 0.1
				a = a * a
				goal = up:Lerp(floorPos + Vector3.new(0, 1.2, 0), a)
			else
				goal = floorPos + Vector3.new(0, 1.2, 0)
				if not impacted then
					impacted = true
					groundShock(floorPos, 1)
					if near(model) then
						ImpactFrame.Flash(0.4)
						shake(4)
						ImpactFrame.FovPunch(8, 0.3)
					end
					hitstop(model, 0.08)
					sound("rbxasset://sounds/bass.wav", root, 1, 0.7)
					sound("rbxasset://sounds/kerplunk.wav", root, 1, 0.6)
				end
			end
			arm:SetTarget(goal, 1)
		end)
		table.insert(c.Conns, conn)
	end)
end

-- Stage 3: spinning gale launch. Both arms windmill around him, then sweep up through the victim.
handlers.Launch = function(model, root, _n, victimModel, lastPos)
	play(model, "AtwLaunch")
	local vpos = tracker(victimModel, lastPos)
	local c = cast(model)
	local armR = newArm(model, "Right", 1.3, 2.4)
	local armL = newArm(model, "Left", 1.3, 2.4)
	local gale = part(Vector3.new(0.5, 6, 6), root.CFrame, WHITE, Enum.PartType.Cylinder)
	gale.Transparency = 0.65
	table.insert(c.Junk, gale)
	sound("rbxasset://sounds/swordlunge.wav", root, 0.8, 0.5)
	local t0 = os.clock()
	local SPIN_START, HIT_AT = 0.2, 0.7
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if not root.Parent or t > HIT_AT + 0.45 then
			conn:Disconnect()
			gale:Destroy()
			return
		end
		local pivot = root.Position + Vector3.new(0, 0.5, 0)
		if t < HIT_AT then
			local f = math.clamp((t - SPIN_START) / (HIT_AT - SPIN_START), 0, 1)
			local r = 4 + 9 * f
			local phi = math.max(t - SPIN_START, 0) * 24
			armR:SetTarget(
				pivot + Vector3.new(math.cos(phi) * r, 0.5 * math.sin(phi * 0.5), math.sin(phi) * r),
				1
			)
			armL:SetTarget(
				pivot
					+ Vector3.new(
						math.cos(phi + math.pi) * r,
						-0.5 * math.sin(phi * 0.5),
						math.sin(phi + math.pi) * r
					),
				1
			)
			local s = 6 + 18 * f
			gale.Size = Vector3.new(0.5, s, s)
			gale.CFrame = CFrame.new(pivot) * CFrame.Angles(phi * 0.3, 0, math.pi / 2)
			gale.Transparency = 0.8 - 0.25 * f
			if f > 0.1 and math.random() < 0.5 then
				puff(
					pivot + Vector3.new((math.random() - 0.5) * s, -1, (math.random() - 0.5) * s),
					0.8,
					WHITE
				)
			end
		else
			gale.Transparency = math.min(gale.Transparency + 0.1, 1)
		end
	end)
	table.insert(c.Conns, conn)

	task.delay(HIT_AT, function()
		if not root.Parent or casts[model] ~= c then
			return
		end
		local from = (if vpos then vpos() else root.Position + root.CFrame.LookVector * 5)
		armR:Destroy()
		armL:Destroy()
		local up = newArm(model, "Right", 1.7, 4)
		up:Punch(from + Vector3.new(0, 16, 0), 0.1, 0.15, 0.25, nil, 1.3)
		local floorPos = from - Vector3.new(0, 2.8, 0)
		groundShock(floorPos, 0.8)
		puff(from + Vector3.new(0, 1, 0), 3, GOLD)
		for i = 1, 4 do
			puff(from + Vector3.new(0, i * 3.5, 0), 2.2, WHITE) -- launch column
		end
		if near(model) then
			ImpactFrame.Flash(0.5)
			shake(6)
			ImpactFrame.FovPunch(14, 0.4)
		end
		hitstop(model, 0.1)
		sound("rbxasset://sounds/bass.wav", root, 1, 0.5)
		sound("rbxasset://sounds/kerplunk.wav", root, 1, 0.5)
	end)
end

handlers.ArenaImpact = function(_model, _root, n, pos)
	if typeof(pos) == "Vector3" then
		ImpactFrame.Arena(pos, if type(n) == "number" then n else 120, 5)
	end
end

handlers.Whiff = function(model, root)
	play(model, "AtwStrike")
	puff(root.Position - Vector3.new(0, 2.8, 0), 1, WHITE)
end

handlers.End = function(model)
	cleanup(model)
	stopAll(model)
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
			or type(stage) ~= "string"
		then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		local h = handlers[stage]
		if root and h then
			h(model, root, n, a, b)
		end
	end
)
