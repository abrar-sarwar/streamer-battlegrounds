--!strict
-- Client presentation for REALITY BREAKER (awakened key 2): rubber fist + carry-through, run-up, gatling of
-- stretched punches, giant falling fist with ground shadow, arena-wide impact frame, hit-stop.
-- Cosmetic only; every Instance self-cleans (Debris / Destroy on End). Sounds are placeholder built-ins.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Clips = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Animation"):WaitForChild("Clips")
)
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent
local RubberArm = require(script.Parent.Lib.RubberArm)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("ishow_speed")
local player = Players.LocalPlayer

local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(255, 215, 90)
local ID = "reality_breaker"
local ARENA_RADIUS = 250

local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any
local liveArms: { [Model]: { RubberArm.Arm } } = setmetatable({}, { __mode = "k" }) :: any
local liveParts: { [Model]: { Instance } } = setmetatable({}, { __mode = "k" }) :: any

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
	local clipId = Clips.GetId(name)
	if not clipId then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = clipId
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
		t:Play(0.06, 1, 1)
	end
end

local function stopClip(model: Model, name: string)
	local perModel = cache[model]
	local t = perModel and perModel[name]
	if t then
		t:Stop(0.08)
	end
end

local function stopAll(model: Model)
	local perModel = cache[model]
	if perModel then
		for _, t in perModel do
			t:Stop(0.12)
		end
	end
end

local function track(model: Model, inst: Instance)
	local list = liveParts[model]
	if not list then
		list = {}
		liveParts[model] = list
	end
	table.insert(list, inst)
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

local function sound(soundId: string, parent: Instance, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = soundId -- placeholder built-in
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.Parent = parent
	SoundKit.Apply(s, "speed", soundId, volume)
	s:Play()
	Debris:AddItem(s, 2)
end

local function involvesMe(pos: Vector3, radius: number): boolean
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return r ~= nil and (r.Position - pos).Magnitude < radius
end

local function shakeNear(pos: Vector3, mag: number)
	if involvesMe(pos, 60) then
		ImpactFrame.Shake(mag)
	end
end

local function flatRing(pos: Vector3, radius: number, color: Color3, life: number)
	local p = part(
		Vector3.new(0.3, 2, 2),
		CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		Enum.PartType.Cylinder
	)
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, life + 0.05)
end

local function spark(pos: Vector3, scale: number)
	local p = part(Vector3.one * scale, CFrame.new(pos), WHITE, Enum.PartType.Ball)
	TweenService:Create(p, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * scale * 3,
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, 0.22)
	for i = 1, 4 do
		local d = Vector3.new(math.random() - 0.5, math.random() - 0.2, math.random() - 0.5).Unit
		local l = part(Vector3.new(0.12, 0.12, 1.4), CFrame.lookAt(pos, pos + d), GOLD)
		TweenService:Create(l, TweenInfo.new(0.2), {
			Transparency = 1,
			CFrame = CFrame.lookAt(pos, pos + d) * CFrame.new(0, 0, -2.5 - i * 0.2),
		}):Play()
		Debris:AddItem(l, 0.25)
	end
end

local function glow(model: Model, life: number)
	local h = Instance.new("Highlight")
	h.FillColor = GOLD
	h.OutlineColor = WHITE
	h.FillTransparency = 0.9
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	TweenService:Create(h, TweenInfo.new(life), { FillTransparency = 0.45 }):Play()
	Debris:AddItem(h, life + 0.05)
end

local function newArm(model: Model, side: string, fist: number?): RubberArm.Arm
	local arm = RubberArm.new(model, side, { Thickness = 1.1, FistSize = fist or 2.1 })
	local list = liveArms[model]
	if not list then
		list = {}
		liveArms[model] = list
	end
	-- cap simultaneous arms (<=4): drop the oldest
	while #list >= 4 do
		local old = table.remove(list, 1)
		if old then
			old:Destroy()
		end
	end
	table.insert(list, arm)
	return arm
end

local function destroyArms(model: Model)
	local list = liveArms[model]
	if list then
		for _, a in list do
			a:Destroy()
		end
		liveArms[model] = nil
	end
end

-- Chest point of the victim. A dead/removed victim falls back to the last known position sent by the server so
-- the stage still plays out on that spot instead of bailing.
local function chest(m: Model?, fallback: unknown): Vector3?
	local r = m and m:FindFirstChild("HumanoidRootPart") :: BasePart?
	if r and r.Parent and (m :: Model):GetAttribute("Alive") ~= false then
		return r.Position + Vector3.new(0, 0.8, 0)
	end
	if typeof(fallback) == "Vector3" then
		return fallback + Vector3.new(0, 0.8, 0)
	end
	return r and r.Position + Vector3.new(0, 0.8, 0)
end

local function flatDir(from: Vector3, to: Vector3): Vector3
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	return if d.Magnitude > 0.01 then d.Unit else Vector3.new(0, 0, -1)
end

-- Freeze animation tracks for a moment (hit-stop), then restore each track's own speed.
local function hitStop(models: { Model }, seconds: number)
	local saved: { [AnimationTrack]: number } = {}
	for _, m in models do
		local hum = m:FindFirstChildOfClass("Humanoid")
		local animator = hum and hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, t in animator:GetPlayingAnimationTracks() do
				saved[t] = t.Speed
				t:AdjustSpeed(0.03)
			end
		end
	end
	task.delay(seconds, function()
		for t, speed in saved do
			if t.IsPlaying then
				t:AdjustSpeed(speed)
			end
		end
	end)
end

-- STAGE 1: rubber fist to the locked aim point, then keeps stretching past the victim.
local function fistPunch(model: Model, aim: Vector3)
	local arm = newArm(model, "Right", 2.6)
	local launched = os.clock()
	local from = arm:Shoulder()
	local dir = flatDir(from, aim)
	local goalBase = aim + Vector3.new(0, 0.8, 0)
	arm:Punch(
		function(): Vector3
			local carry = math.clamp((os.clock() - launched - 0.15) / 0.3, 0, 1)
			return goalBase + dir * (7 * (1 - (1 - carry) ^ 2))
		end,
		0.15,
		0.4,
		0.22,
		function()
			spark(goalBase, 2.2)
			flatRing(goalBase - Vector3.new(0, 2.8, 0), 9, WHITE, 0.35)
			shakeNear(goalBase, 2.5)
			sound("rbxasset://sounds/kerplunk.wav", model, 0.9, 0.9)
		end,
		1.5
	)
	-- speed streaks along the path
	for i = 1, 5 do
		local p = from:Lerp(goalBase, i / 6)
		local l = part(Vector3.new(0.2, 0.2, 5), CFrame.lookAt(p, p + dir), WHITE)
		TweenService:Create(l, TweenInfo.new(0.22), { Transparency = 1 }):Play()
		Debris:AddItem(l, 0.25)
	end
end

local function runTrail(model: Model, seconds: number)
	task.spawn(function()
		local t0 = os.clock()
		local n = 0
		while os.clock() - t0 < seconds and model.Parent and n < 10 do
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then
				return
			end
			n += 1
			local p = part(
				Vector3.new(2, 4, 1),
				root.CFrame * CFrame.new(0, 0, 2),
				WHITE,
				Enum.PartType.Block
			)
			p.Transparency = 0.6
			TweenService:Create(p, TweenInfo.new(0.25), { Transparency = 1 }):Play()
			Debris:AddItem(p, 0.3)
			task.wait(0.04)
		end
	end)
end

local function gatlingPunch(model: Model, victim: Model?, i: number, lastPos: unknown)
	local target = chest(victim, lastPos)
	if not target then
		return
	end
	local side = if i % 2 == 1 then "Right" else "Left"
	local arm = newArm(model, side, 2)
	local from = arm:Shoulder()
	local dir = flatDir(from, target)
	local jitter = Vector3.new((math.random() - 0.5) * 1.6, (math.random() - 0.5) * 1.6, 0)
	local goal = target + jitter + dir * (1.5 + math.random() * 2.5)
	arm:Punch(goal, 0.05, 0.03, 0.06, function()
		spark(target + jitter, 0.9)
		shakeNear(target, 1)
		if i % 3 == 1 then
			sound("rbxasset://sounds/swordslash.wav", model, 0.5, 1.4 + (i % 4) * 0.1)
		end
	end, 1.2)
end

-- STAGE 3: giant glowing fist forms overhead, falls on the shadow circle.
local function giantFist(model: Model, victim: Model?, pos: Vector3)
	local ground = pos - Vector3.new(0, 2.9, 0)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local filter: { Instance } = { model }
	if victim then
		table.insert(filter, victim)
	end
	rp.FilterDescendantsInstances = filter
	local hit = Workspace:Raycast(pos, Vector3.new(0, -12, 0), rp)
	if hit then
		ground = hit.Position + Vector3.new(0, 0.1, 0)
	end

	local shadow = part(
		Vector3.new(0.2, 3, 3),
		CFrame.new(ground) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(20, 20, 20),
		Enum.PartType.Cylinder
	)
	shadow.Material = Enum.Material.SmoothPlastic
	shadow.Transparency = 0.7
	track(model, shadow)
	local total = 0.65
	TweenService
		:Create(shadow, TweenInfo.new(total, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = Vector3.new(0.2, 16, 16),
			Transparency = 0.3,
		})
		:Play()
	Debris:AddItem(shadow, total + 0.4)

	local startPos = pos + Vector3.new(0, 48, 0)
	local endPos = pos + Vector3.new(0, 5, 0)
	local fist = part(Vector3.one * 3, CFrame.new(startPos), WHITE, Enum.PartType.Ball)
	fist.Transparency = 0.05
	local halo = part(Vector3.one * 4, CFrame.new(startPos), GOLD, Enum.PartType.Ball)
	halo.Transparency = 0.6
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 40
	light.Brightness = 4
	light.Parent = fist
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0, 0)
	a0.Parent = fist
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0, 0)
	a1.Parent = fist
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.3
	trail.Color = ColorSequence.new(WHITE, GOLD)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.LightEmission = 1
	trail.Parent = fist
	track(model, fist)
	track(model, halo)
	Debris:AddItem(fist, 2)
	Debris:AddItem(halo, 2)

	task.spawn(function()
		local t0 = os.clock()
		while fist.Parent and os.clock() - t0 < total + 0.3 do
			local t = os.clock() - t0
			local size: number
			local at: Vector3
			if t < 0.3 then
				local a = t / 0.3
				a = 1 - (1 - a) ^ 3
				size = 3 + 11 * a
				at = startPos
			else
				local a = math.clamp((t - 0.3) / 0.35, 0, 1)
				size = 14
				at = startPos:Lerp(endPos, a * a)
			end
			fist.Size = Vector3.one * size
			halo.Size = Vector3.one * (size * 1.25)
			a0.Position = Vector3.new(0, size / 2, 0)
			a1.Position = Vector3.new(0, -size / 2, 0)
			fist.CFrame = CFrame.new(at)
			halo.CFrame = CFrame.new(at)
			task.wait()
		end
		if fist.Parent then
			TweenService:Create(fist, TweenInfo.new(0.2), { Transparency = 1 }):Play()
			TweenService:Create(halo, TweenInfo.new(0.2), { Transparency = 1 }):Play()
			light:Destroy()
		end
	end)
	sound("rbxasset://sounds/bass.wav", model, 0.8, 0.6)
end

local function groundImpact(pos: Vector3)
	local ground = pos - Vector3.new(0, 2.9, 0)
	flatRing(ground, 14, WHITE, 0.45)
	flatRing(ground, 26, GOLD, 0.6)
	flatRing(ground, 40, WHITE, 0.8)
	spark(pos, 7)
	for i = 1, 8 do
		local ang = i / 8 * math.pi * 2
		local d = Vector3.new(math.cos(ang), 0.5, math.sin(ang))
		local p = part(Vector3.new(1.2, 1.2, 1.2), CFrame.new(ground + d * 3), WHITE)
		p.Material = Enum.Material.Slate
		p.Color = Color3.fromRGB(150, 140, 125)
		p.Transparency = 0
		TweenService
			:Create(p, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = CFrame.new(ground + d * (9 + i % 3 * 3) + Vector3.new(0, 4, 0))
					* CFrame.Angles(i, i * 2, 0),
				Transparency = 1,
			})
			:Play()
		Debris:AddItem(p, 0.55)
	end
end

Fx.OnClientEvent:Connect(
	function(
		kind: unknown,
		model: unknown,
		id: unknown,
		stage: unknown,
		a: unknown,
		b: unknown,
		c: unknown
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
		if not root then
			return
		end
		local victim: Model? = if typeof(a) == "Instance" and a:IsA("Model") then a else nil

		if stage == "Windup" then
			play(model, "RbPunch")
			glow(model, 0.35)
			flatRing(root.Position - Vector3.new(0, 2.8, 0), 6, GOLD, 0.4)
			sound("rbxasset://sounds/bass.wav", root, 0.6, 0.8)
		elseif stage == "Fist" then
			local aim = if typeof(b) == "Vector3"
				then b
				else root.Position + root.CFrame.LookVector * 35
			fistPunch(model, aim)
			sound("rbxasset://sounds/swordslash.wav", root, 1, 0.6)
		elseif stage == "FistHit" then
			shakeNear(root.Position, 3)
		elseif stage == "Run" then
			stopClip(model, "RbPunch")
			play(model, "RbRun")
			runTrail(model, 0.4)
			sound("rbxasset://sounds/swordslash.wav", root, 0.8, 0.8)
		elseif stage == "Gatling" then
			stopClip(model, "RbRun")
			play(model, "RbGatling")
		elseif stage == "Punch" then
			local v = if typeof(a) == "number" then a else 1
			gatlingPunch(model, if typeof(b) == "Instance" and b:IsA("Model") then b else nil, v, c)
		elseif stage == "Giant" then
			stopClip(model, "RbGatling")
			destroyArms(model)
			play(model, "RbGiantFist")
			glow(model, 0.65)
			giantFist(model, victim, if typeof(b) == "Vector3" then b else root.Position)
		elseif stage == "ArenaImpact" then
			local pos = if typeof(a) == "Vector3" then a else root.Position
			groundImpact(pos)
			ImpactFrame.Arena(pos, ARENA_RADIUS, 5)
			sound("rbxasset://sounds/bass.wav", root, 1, 0.5)
			sound("rbxasset://sounds/kerplunk.wav", root, 1, 0.5)
		elseif stage == "HitStop" then
			local list = { model }
			if victim then
				table.insert(list, victim)
			end
			hitStop(list, if typeof(b) == "number" then b else 0.12)
		elseif stage == "End" then
			stopAll(model)
			destroyArms(model)
			local list = liveParts[model]
			if list then
				for _, p in list do
					Debris:AddItem(p, 0.4)
				end
				liveParts[model] = nil
			end
		end
	end
)
