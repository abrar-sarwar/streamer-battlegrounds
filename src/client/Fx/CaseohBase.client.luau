--!strict
-- CaseOh normal-moveset presentation: Earthquake Stomp, You're Banned, Lego Brick, Perfect Impact + M1 impact feedback.
-- Purely cosmetic: the server decides damage, timing and positions. Every effect is bounded and self-cleaning.
-- Sounds come only from CaseohAudio (empty Id = skipped). Shake is distance-scaled and honours the reduced options.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Config = require(Shared.Combat.Config)
local Audio = require(Shared.Cosmetics.CaseohAudio)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("caseoh")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local STREAMER = "caseoh"
local player = Players.LocalPlayer
local FAR = 80 -- never shake / flash anyone further than this
local MAX_CRACK_PARTS = 60

local fxFolder = Instance.new("Folder")
fxFolder.Name = "CaseohBaseFx"
fxFolder.Parent = Workspace

-- ───────────── options / distance ─────────────
local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end

local function reducedFlash(): boolean
	return Config.CaseOh.ReducedFlashing == true or player:GetAttribute("ReducedFlashing") == true
end

local function myRoot(): BasePart?
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

local function distToMe(pos: Vector3): number
	local r = myRoot()
	return if r then (r.Position - pos).Magnitude else math.huge
end

-- Camera shake, scaled by distance to the local player (0 beyond FAR) and by the reduced-shake option.
local function shakeAt(pos: Vector3, mag: number)
	local d = distToMe(pos)
	if d > FAR then
		return
	end
	local m = mag * (1 - d / FAR)
	if reducedShake() then
		m *= 0.25
	end
	if m > 0.05 then
		ImpactFrame.Shake(m)
	end
end

-- Flash frames are skipped entirely when either reduced option is on (they carry their own shake).
local function canFlash(pos: Vector3, within: number): boolean
	return not reducedFlash() and not reducedShake() and distToMe(pos) <= within
end

-- ───────────── animation ─────────────
local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

local function getTrack(model: Model, name: string): AnimationTrack?
	local full = "caseoh_" .. name
	if not Clips.Defs[full] then
		return nil -- clip not authored yet: tolerate
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local perModel = cache[model]
	if not perModel then
		perModel = {}
		cache[model] = perModel
	end
	local track = perModel[full]
	if track then
		return track
	end
	local id = Clips.GetId(full)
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
	local def = Clips.Defs[full]
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	perModel[full] = track
	return track
end

local function play(model: Model, name: string)
	local t = getTrack(model, name)
	if t then
		t:Play(0.06, 1, 1)
	end
end

local function stop(model: Model, name: string)
	local perModel = cache[model]
	local t = perModel and perModel["caseoh_" .. name]
	if t then
		t:Stop(0.12)
	end
end

-- Local-only slow motion: only the clip speed of the given models, never gameplay.
local function slowAnim(models: { Model }, speed: number, seconds: number)
	for _, m in models do
		local hum = m:FindFirstChildOfClass("Humanoid")
		local animator = hum and hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, t in animator:GetPlayingAnimationTracks() do
				local prev = t.Speed
				t:AdjustSpeed(prev * speed)
				task.delay(seconds, function()
					if t.IsPlaying then
						t:AdjustSpeed(prev)
					end
				end)
			end
		end
	end
end

-- ───────────── sound ─────────────
local function playEntry(entry: Audio.Entry?, parent: Instance, volume: number, pitch: number)
	if not entry or entry.Id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = entry.Id
	s.Volume = entry.Volume * volume
	s.PlaybackSpeed = entry.Pitch * pitch
	s.RollOffMaxDistance = 140
	s.Parent = parent
	SoundKit.Apply(s, "caseoh", SoundKit.KeyOf("caseoh", entry), volume)
	s:Play()
	Debris:AddItem(s, 3)
end

local function soundAt(entry: Audio.Entry?, pos: Vector3, volume: number, pitch: number)
	if not entry or entry.Id == "" then
		return
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Position = pos
	p.Parent = fxFolder
	playEntry(entry, p, volume, pitch)
	Debris:AddItem(p, 3.2)
end

-- ───────────── effect primitives ─────────────
local function neon(
	shape: Enum.PartType,
	size: Vector3,
	cf: CFrame,
	color: Color3,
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
	p.CFrame = cf
	p.Transparency = transparency
	p.Parent = fxFolder
	return p
end

-- Flat expanding ring on the ground.
local function groundRing(
	pos: Vector3,
	radius: number,
	color: Color3,
	seconds: number,
	thickness: number
)
	local cf = CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	local p = neon(Enum.PartType.Cylinder, Vector3.new(thickness, 1, 1), cf, color, 0.25)
	TweenService
		:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = Vector3.new(thickness, radius * 2, radius * 2),
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(p, seconds + 0.1)
end

local function puff(pos: Vector3, size: number, color: Color3, seconds: number, rise: number)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = Vector3.one * (size * 0.4)
	p.Position = pos
	p.Transparency = 0.45
	p.Parent = fxFolder
	TweenService
		:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.one * size,
			Transparency = 1,
			Position = pos + Vector3.new(0, rise, 0),
		})
		:Play()
	Debris:AddItem(p, seconds + 0.1)
end

local DUST = Color3.fromRGB(176, 166, 152)

local function dustRing(pos: Vector3, radius: number, count: number, size: number)
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + math.random() * 0.4
		local off = Vector3.new(math.cos(a), 0, math.sin(a))
		puff(
			pos + off * radius * (0.5 + math.random() * 0.5) + Vector3.new(0, 0.6, 0),
			size,
			DUST,
			0.7,
			2.5
		)
	end
end

-- Radial ground cracks that spread out then fade (bounded by MAX_CRACK_PARTS live parts).
local liveCracks = 0
local function cracks(pos: Vector3, lines: number, length: number)
	for i = 1, lines do
		if liveCracks >= MAX_CRACK_PARTS then
			return
		end
		local a = (i / lines) * math.pi * 2 + (math.random() - 0.5) * 0.5
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local len = length * (0.6 + math.random() * 0.4)
		local base = pos + Vector3.new(0, 0.08, 0)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Slate
		p.Color = Color3.fromRGB(28, 24, 22)
		p.Size = Vector3.new(0.3, 0.05, 0.4)
		p.CFrame = CFrame.lookAt(base + dir * 0.2, base + dir)
		p.Parent = fxFolder
		liveCracks += 1
		local finalCf = CFrame.lookAt(base + dir * (len * 0.5 + 0.8), base + dir * 5)
		TweenService
			:Create(p, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.3, 0.05, len),
				CFrame = finalCf,
			})
			:Play()
		TweenService:Create(
			p,
			TweenInfo.new(1.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1.8),
			{
				Transparency = 1,
			}
		):Play()
		Debris:AddItem(p, 3.4)
		task.delay(3.4, function()
			liveCracks -= 1
		end)
	end
end

-- Small rocks thrown up and back down (tweened, not physics, so nothing can push players).
local function rocks(pos: Vector3, count: number, spread: number, height: number)
	for _ = 1, count do
		local a = math.random() * math.pi * 2
		local r = spread * (0.3 + math.random() * 0.7)
		local s = 0.4 + math.random() * 0.5
		local start = pos + Vector3.new(0, 0.5, 0)
		local apex = start
			+ Vector3.new(
				math.cos(a) * r * 0.5,
				height * (0.6 + math.random() * 0.4),
				math.sin(a) * r * 0.5
			)
		local land = pos + Vector3.new(math.cos(a) * r, s * 0.4, math.sin(a) * r)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Slate
		p.Color = Color3.fromRGB(90, 82, 74)
		p.Size = Vector3.new(s, s * 0.8, s * 1.1)
		p.CFrame = CFrame.new(start) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		p.Parent = fxFolder
		local up = TweenService:Create(
			p,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Position = apex,
				Orientation = Vector3.new(math.random() * 360, math.random() * 360, 0),
			}
		)
		local down = TweenService:Create(
			p,
			TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = land }
		)
		up.Completed:Once(function()
			down:Play()
		end)
		up:Play()
		TweenService:Create(
			p,
			TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.9),
			{
				Transparency = 1,
			}
		):Play()
		Debris:AddItem(p, 1.7)
	end
end

-- Concentrated energy burst: bright core + a bounded spark spray.
local function energyBurst(pos: Vector3, size: number, color: Color3, sparks: number)
	local core = neon(
		Enum.PartType.Ball,
		Vector3.one * (size * 0.3),
		CFrame.new(pos),
		Color3.fromRGB(255, 244, 214),
		0
	)
	TweenService
		:Create(core, TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Size = Vector3.one * size,
			Transparency = 1,
		})
		:Play()
	Debris:AddItem(core, 0.22)
	for i = 1, sparks do
		local a = (i / sparks) * math.pi * 2 + math.random() * 0.5
		local dir = Vector3.new(math.cos(a), (math.random() - 0.2) * 0.9, math.sin(a)).Unit
		local len = 1 + size * 0.25
		local sp = neon(
			Enum.PartType.Block,
			Vector3.new(0.14, 0.14, len),
			CFrame.lookAt(pos + dir * 0.5, pos + dir * 2),
			if i % 2 == 0 then Color3.new(1, 1, 1) else color,
			0
		)
		TweenService
			:Create(sp, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = CFrame.lookAt(pos + dir * (2 + size * 0.5), pos + dir * 6),
				Size = Vector3.new(0.04, 0.04, len * 1.5),
				Transparency = 1,
			})
			:Play()
		Debris:AddItem(sp, 0.25)
	end
end

local function nearestOpponent(pos: Vector3, exclude: Model): Model?
	local best: Model? = nil
	local bestD = 9
	for _, m in CollectionService:GetTagged("CombatEntity") do
		if m ~= exclude and m:IsA("Model") then
			local r = m:FindFirstChild("HumanoidRootPart")
			if r and r:IsA("BasePart") then
				local d = (r.Position - pos).Magnitude
				if d < bestD then
					bestD = d
					best = m
				end
			end
		end
	end
	return best
end

local function groundBelow(root: BasePart): Vector3
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local drop = (if hum then hum.HipHeight else 2) + root.Size.Y * 0.5
	return root.Position - Vector3.new(0, drop, 0)
end

-- ───────────── per-ability stage handlers ─────────────
type Stage = (model: Model, root: BasePart, a: any, b: any, c: any) -> ()
local abilities: { [string]: { [string]: Stage } } = {}

-- EARTHQUAKE ----------------------------------------------------------------------------------------
local quake: { [string]: Stage } = {}
abilities.earthquake = quake

quake.Windup = function(model, root, combo)
	play(model, "EarthquakeStomp")
	if combo == true then
		energyBurst(root.Position, 6, Color3.fromRGB(255, 190, 80), 12) -- combo-boosted: the slam is charged
	end
	-- dust gathers inward under his feet for the 0.9 s foot raise
	task.spawn(function()
		for i = 1, 2 do
			if not root.Parent then
				return
			end
			local g = groundBelow(root)
			for k = 1, 2 do
				local a = math.random() * math.pi * 2
				local from = g
					+ Vector3.new(math.cos(a), 0, math.sin(a)) * (7 - i * 0.8)
					+ Vector3.new(0, 0.5, 0)
				puff(from, 1.6 + k * 0.4, DUST, 0.4, 0.8)
			end
			task.wait(0.1)
		end
	end)
end

quake.Stomp = function(_model, root, pos, radius, combo)
	local p = if typeof(pos) == "Vector3" then pos else groundBelow(root)
	local r = if type(radius) == "number"
		then math.clamp(radius, 4, 40)
		else Config.CaseOh.Earthquake.Radius
	groundRing(p, r, Color3.fromRGB(232, 214, 186), 0.45, 0.5)
	groundRing(p, r * 0.7, Color3.fromRGB(255, 255, 255), 0.3, 0.3)
	cracks(p, 9, r * 0.9)
	rocks(p, 9, r * 0.8, 6)
	dustRing(p, r * 0.7, 8, 5)
	soundAt(Audio.Slam, p, 1, 1)
	soundAt(Audio.Debris, p, 0.7, 1)
	shakeAt(p, if combo == true then 8 else 5)
	if combo == true then
		groundRing(p, r * 1.15, Color3.fromRGB(255, 170, 60), 0.5, 0.6)
		rocks(p, 9, r, 9)
		cracks(p, 9, r * 1.1)
	end
end

quake.End = function(model)
	stop(model, "EarthquakeStomp")
end

-- YOU'RE BANNED -------------------------------------------------------------------------------------
local banned: { [string]: Stage } = {}
abilities.youre_banned = banned
local grabbed: { [Model]: Model } = setmetatable({}, { __mode = "k" }) :: any

banned.Windup = function(model)
	play(model, "BannedReach")
end

banned.Miss = function(model)
	stop(model, "BannedReach")
	play(model, "BannedMiss")
end

banned.Grab = function(model, root, victim)
	stop(model, "BannedReach")
	play(model, "BannedHold")
	local at = root.Position
	if typeof(victim) == "Instance" and victim:IsA("Model") then
		grabbed[model] = victim
		local vr = victim:FindFirstChild("HumanoidRootPart")
		if vr and vr:IsA("BasePart") then
			at = vr.Position
		end
	end
	soundAt(Audio.Grab, at, 1, 1)
	soundAt(Audio.VoiceBanned, root.Position, 1, 1)
	energyBurst(at, 3, Color3.fromRGB(255, 120, 60), 5)
	shakeAt(at, 1.2)
end

banned.Slam = function(_model, root, n, pos)
	local p = if typeof(pos) == "Vector3" then pos else groundBelow(root)
	local second = n == 2
	dustRing(p, 4, 6, if second then 6 else 5)
	groundRing(p, if second then 9 else 7, Color3.fromRGB(232, 214, 186), 0.35, 0.4)
	cracks(p, if second then 7 else 5, if second then 7 else 5)
	rocks(p, if second then 7 else 5, 5, 4)
	-- layered "that hurt" impact: deep slam + meaty punch + a high crack, and a short freeze on both bodies
	soundAt(Audio.Slam, p, if second then 1 else 0.85, if second then 0.9 else 1.05)
	soundAt(Audio.PunchHeavy, p, 1, if second then 0.7 else 0.85)
	soundAt(Audio.Punch, p, 0.9, 1.5)
	energyBurst(
		p + Vector3.new(0, 1.5, 0),
		if second then 5 else 4,
		Color3.fromRGB(255, 150, 70),
		10
	)
	shakeAt(p, if second then 6 else 4.5)
	local v = grabbed[_model]
	slowAnim(if v then { _model, v } else { _model }, 0.08, if second then 0.14 else 0.1)
end

banned.Lift = function(model)
	play(model, "BannedLift")
end

banned.Throw = function(model, root)
	play(model, "BannedThrow")
	local victim = grabbed[model]
	grabbed[model] = nil
	local mine = player.Character
	local involved = mine ~= nil and (mine == model or mine == victim)
	local pos = root.Position
	if involved or distToMe(pos) < 40 then
		shakeAt(if involved then (myRoot() :: BasePart).Position else pos, 7)
	end
	-- the final punch: bass boom + crack, big shake and a full impact frame on the victim
	soundAt(Audio.PerfectImpact, pos, 1, 1.2)
	soundAt(Audio.PunchHeavy, pos, 1.2, 0.6)
	soundAt(Audio.Punch, pos, 1, 1.8)
	local focus = victim or model
	energyBurst(pos + Vector3.new(0, 1.5, 0), 7, Color3.fromRGB(255, 255, 255), 16)
	slowAnim({ model, focus }, 0.05, 0.16)
	if involved and canFlash(pos, 80) then
		ImpactFrame.Hit(2, focus)
		ImpactFrame.FovPunch(10, 0.3)
	elseif canFlash(pos, 40) then
		ImpactFrame.Flash(0.2, nil, focus)
	end
end

banned.End = function(model)
	grabbed[model] = nil
	stop(model, "BannedReach")
	stop(model, "BannedMiss")
	stop(model, "BannedHold")
	stop(model, "BannedLift")
	stop(model, "BannedThrow")
end

-- LEGO BRICK ----------------------------------------------------------------------------------------
local lego: { [string]: Stage } = {}
abilities.lego_brick = lego

local function clearGlow(model: Model)
	local g = model:FindFirstChild("CaseohCounterGlow")
	if g then
		g:Destroy()
	end
end

lego.Stance = function(model)
	play(model, "LegoStance")
	clearGlow(model)
	local h = Instance.new("Highlight")
	h.Name = "CaseohCounterGlow"
	h.FillColor = Color3.fromRGB(255, 150, 60)
	h.FillTransparency = 0.88
	h.OutlineColor = Color3.fromRGB(255, 190, 90)
	h.OutlineTransparency = 0.55
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
	TweenService
		:Create(h, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), {
			OutlineTransparency = 0.2,
		})
		:Play()
	Debris:AddItem(h, 1.1)
end

lego.Trigger = function(model, root, attacker)
	clearGlow(model)
	local list: { Model } = { model }
	if typeof(attacker) == "Instance" and attacker:IsA("Model") then
		table.insert(list, attacker)
	end
	if distToMe(root.Position) <= 60 then
		slowAnim(list, 0.3, 0.3)
	end
	soundAt(Audio.Grab, root.Position, 0.6, 1.6)
end

lego.SizeUp = function(model, root)
	-- the server scales the model itself; here is the build-up: rumble and a swelling orange glow
	local g = model:FindFirstChild("CaseohCounterGlow")
	if g and g:IsA("Highlight") then
		g.FillTransparency = 0.6
		g.OutlineTransparency = 0.1
	end
	soundAt(Audio.PunchHeavy, root.Position, 0.8, 0.5)
	shakeAt(root.Position, 2)
end

-- a giant red 1x1 brick falls onto each held attacker
lego.Brick = function(_model, _root, at, victim)
	if typeof(at) ~= "Vector3" then
		return
	end
	local brick = Instance.new("Part")
	brick.Name = "CaseohBrick"
	brick.Size = Vector3.new(7, 4.2, 7)
	brick.Color = Color3.fromRGB(205, 30, 30)
	brick.Material = Enum.Material.SmoothPlastic
	brick.Anchored = true
	brick.CanCollide = false
	brick.CanQuery = false
	brick.CanTouch = false
	brick.CastShadow = false
	local top = at + Vector3.new(0, 30, 0)
	brick.CFrame = CFrame.new(top) * CFrame.Angles(0, math.rad(math.random(0, 90)), 0)
	for _, o in
		{
			Vector3.new(-1.7, 0, -1.7),
			Vector3.new(1.7, 0, -1.7),
			Vector3.new(-1.7, 0, 1.7),
			Vector3.new(1.7, 0, 1.7),
		}
	do
		local stud = Instance.new("Part")
		stud.Shape = Enum.PartType.Cylinder
		stud.Size = Vector3.new(0.9, 2.2, 2.2)
		stud.Color = brick.Color
		stud.Material = Enum.Material.SmoothPlastic
		stud.Anchored = false
		stud.CanCollide = false
		stud.CanQuery = false
		stud.CanTouch = false
		stud.Massless = true
		stud.CFrame = brick.CFrame
			* CFrame.new(o + Vector3.new(0, 2.5, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = brick, stud
		w.Parent = brick
		stud.Parent = brick
	end
	brick.Parent = workspace
	TweenService
		:Create(brick, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			CFrame = CFrame.new(at + Vector3.new(0, 2.1, 0))
				* CFrame.Angles(0, math.rad(math.random(0, 90)), 0),
		})
		:Play()
	task.delay(0.24, function()
		energyBurst(at, 5, Color3.fromRGB(255, 80, 60), 12)
		dustRing(at - Vector3.new(0, 1, 0), 3, 7, 5)
		soundAt(Audio.PunchHeavy, at, 1.3, 0.7)
		shakeAt(at, 4)
		local v = if typeof(victim) == "Instance" and victim:IsA("Model") then victim else nil
		if v and canFlash(at, 40) then
			ImpactFrame.Hit(1.1, v)
		end
	end)
	task.delay(1.1, function()
		TweenService:Create(brick, TweenInfo.new(0.4), { Transparency = 1 }):Play()
		Debris:AddItem(brick, 0.5)
	end)
end

lego.Punch = function(model, root, hitPos, attacker)
	clearGlow(model)
	play(model, "LegoPunch")
	local p = if typeof(hitPos) == "Vector3" then hitPos else root.Position
	local victim = if typeof(attacker) == "Instance" and attacker:IsA("Model")
		then attacker
		else nil
	energyBurst(p, 5, Color3.fromRGB(255, 160, 70), 10)
	cracks(p - Vector3.new(0, 2.5, 0), 5, 5)
	dustRing(p - Vector3.new(0, 2.5, 0), 3, 5, 4)
	soundAt(Audio.PunchHeavy, p, 1.1, 0.9)
	if canFlash(p, 40) then
		ImpactFrame.Hit(1.3, victim or model)
	else
		shakeAt(p, 3)
	end
end

lego.Fail = function(model)
	clearGlow(model)
	play(model, "LegoFail")
end

lego.End = function(model)
	clearGlow(model)
	stop(model, "LegoStance")
	stop(model, "LegoFail")
end

-- PERFECT IMPACT ------------------------------------------------------------------------------------
local perfect: { [string]: Stage } = {}
abilities.perfect_impact = perfect
local charges: { [Model]: { Instance } } = setmetatable({}, { __mode = "k" }) :: any

local function clearCharge(model: Model)
	local list = charges[model]
	if list then
		for _, i in list do
			if i.Parent then
				i:Destroy()
			end
		end
		charges[model] = nil
	end
end

local function fistOf(model: Model): BasePart?
	for _, n in { "RightHand", "Right Arm", "LeftHand" } do
		local h = model:FindFirstChild(n)
		if h and h:IsA("BasePart") then
			return h
		end
	end
	return nil
end

perfect.Windup = function(model, root, serverCenter)
	clearCharge(model)
	play(model, "PerfectCharge")
	local center = if type(serverCenter) == "number"
		then serverCenter
		else Workspace:GetServerTimeNow() + 1
	local remaining = math.clamp(center - Workspace:GetServerTimeNow(), 0.15, 1.5)
	-- distinct cue at the peak, scheduled on server time so latency does not shift it
	if distToMe(root.Position) <= 60 then
		task.delay(remaining, function()
			if root.Parent then
				playEntry(Audio.PerfectCue, root, 1, 1)
			end
		end)
	end
	local fist = fistOf(model)
	if not fist then
		return
	end
	local orb = Instance.new("Part")
	orb.Name = "CaseohFistCharge"
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.Color = Color3.fromRGB(255, 120, 50)
	orb.Size = Vector3.one * 0.3
	orb.Massless = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.CastShadow = false
	orb.Transparency = 0.25
	orb.CFrame = fist.CFrame
	orb.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = fist
	weld.Part1 = orb
	weld.Parent = orb
	TweenService
		:Create(orb, TweenInfo.new(remaining, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = Vector3.one * 2.4,
			Color = Color3.fromRGB(255, 250, 225),
			Transparency = 0,
		})
		:Play()
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = 6
	light.Brightness = 0
	light.Parent = orb
	TweenService:Create(light, TweenInfo.new(remaining), { Brightness = 3, Range = 12 }):Play()

	-- subtle converging ring (screen-space billboard) that closes on the fist exactly at the cue
	local bb = Instance.new("BillboardGui")
	bb.Name = "CaseohFistRing"
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(150, 150)
	bb.Adornee = orb
	bb.Parent = orb
	local ringF = Instance.new("Frame")
	ringF.AnchorPoint = Vector2.new(0.5, 0.5)
	ringF.Position = UDim2.fromScale(0.5, 0.5)
	ringF.Size = UDim2.fromScale(1, 1)
	ringF.BackgroundTransparency = 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = ringF
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 220, 160)
	stroke.Thickness = 2
	stroke.Transparency = 0.5
	stroke.Parent = ringF
	ringF.Parent = bb
	TweenService:Create(
		ringF,
		TweenInfo.new(remaining, Enum.EasingStyle.Linear),
		{ Size = UDim2.fromScale(0.22, 0.22) }
	):Play()
	TweenService:Create(stroke, TweenInfo.new(remaining), { Transparency = 0.05, Thickness = 3 })
		:Play()

	charges[model] = { orb }
	Debris:AddItem(orb, remaining + 1.2) -- safety net if End never arrives
end

perfect.Normal = function(model, root, pos)
	clearCharge(model)
	play(model, "PerfectNormal")
	local p = if typeof(pos) == "Vector3" then pos else root.Position
	energyBurst(p, 3.5, Color3.fromRGB(255, 190, 90), 6)
	puff(p - Vector3.new(0, 2, 0), 4, DUST, 0.5, 1.5)
	soundAt(Audio.PunchHeavy, p, 0.9, 1)
	shakeAt(p, 1.8)
end

perfect.Perfect = function(model, root, pos)
	clearCharge(model)
	play(model, "PerfectHit")
	local p = if typeof(pos) == "Vector3" then pos else root.Position
	local floor = p - Vector3.new(0, 2.6, 0)
	local victim = nearestOpponent(p, model)
	energyBurst(p, 7, Color3.fromRGB(255, 150, 50), 12)
	groundRing(floor, 16, Color3.fromRGB(255, 220, 170), 0.5, 0.5)
	groundRing(floor, 10, Color3.new(1, 1, 1), 0.3, 0.3)
	cracks(floor, 10, 10)
	rocks(floor, 7, 8, 5)
	dustRing(floor, 6, 6, 5)
	soundAt(Audio.PerfectImpact, p, 1.2, 1)
	if canFlash(p, 45) then
		ImpactFrame.Flash(0.3, nil, victim or model)
		if distToMe(p) <= 30 then
			ImpactFrame.FovPunch(8, 0.3)
		end
	else
		shakeAt(p, 5)
	end
	shakeAt(p, 4)
end

perfect.End = function(model)
	clearCharge(model)
	stop(model, "PerfectCharge")
	stop(model, "PerfectNormal")
	stop(model, "PerfectHit")
end

-- ───────────── Fx dispatch ─────────────
local function isCaseoh(m: unknown): boolean
	return typeof(m) == "Instance" and m:IsA("Model") and m:GetAttribute("StreamerId") == STREAMER
end

local function onAbility(model: unknown, id: unknown, stage: unknown, a: any, b: any, c: any)
	if not isCaseoh(model) or type(id) ~= "string" or type(stage) ~= "string" then
		return
	end
	local m = model :: Model
	local set = abilities[id]
	local handler = set and set[stage]
	if not handler then
		return
	end
	local root = m:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		handler(m, root, a, b, c)
	elseif stage == "End" then
		handler(m, m :: any, nil, nil, nil)
	end
end

-- M1 / finisher impact feedback for CaseOh attackers: weighty sound, small dust, tier-scaled power.
local HEAVY_KINDS = { M1_4 = true, Uppercut = true, Downslam = true }
local function onHit(
	victim: unknown,
	kind: unknown,
	pos: unknown,
	_dir: unknown,
	strength: unknown,
	attacker: unknown
)
	if not isCaseoh(attacker) or typeof(pos) ~= "Vector3" or type(kind) ~= "string" then
		return
	end
	if string.sub(kind, 1, 2) ~= "M1" and not HEAVY_KINDS[kind] then
		return -- abilities handle their own impacts
	end
	if distToMe(pos) > FAR then
		return
	end
	local tier = (attacker :: Model):GetAttribute("PassiveTier")
	local t = if type(tier) == "number" then math.clamp(tier, 0, 3) else 0
	local heavy = HEAVY_KINDS[kind] == true or (type(strength) == "number" and strength >= 1)
	local power = 1 + 0.18 * t
	if heavy or t >= 2 then
		soundAt(Audio.PunchHeavy, pos, power, 1 - 0.06 * t)
	else
		soundAt(Audio.Punch, pos, power, 1 - 0.05 * t)
	end
	puff(pos - Vector3.new(0, 1.2, 0), if heavy then 3.2 else 2, DUST, 0.45, 1)
	if heavy and t >= 2 then
		puff(pos - Vector3.new(0, 1.6, 0), 4, DUST, 0.55, 1.2)
	end
	if typeof(victim) == "Instance" and victim == player.Character then
		shakeAt(pos, if heavy then 1 + 0.3 * t else 0.3)
	end
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Ability" then
		onAbility(...)
	elseif kind == "Hit" then
		onHit(...)
	end
end)
