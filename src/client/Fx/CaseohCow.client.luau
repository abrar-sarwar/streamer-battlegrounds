--!strict
-- THE COW! client presentation (cosmetic only; the server owns the cow position, catches and damage).
-- Events (Remotes.Fx "Ability", model, "the_cow", stage, ...):
--   Point(dir) Summon(groundPos, dir) Scrape(seconds) Charge(groundPos, dir, runStart, stopS)
--   Catch(victimModel) Impact(groundPos, carriedCount) End()
-- The cow is built from Parts here and moved locally along the server-sent line with the same speed curve
-- (no per-frame replication). It is destroyed on End and, as a safety, after Distance/StartSpeed + 3 s.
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
local Config = require(Shared.Combat.Config)
local Audio = require(Shared.Cosmetics.CaseohAudio)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("caseoh")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local ID = "the_cow"
local player = Players.LocalPlayer
local cfg = Config.CaseOh.Cow

local WHITE = Color3.fromRGB(245, 245, 240)
local BLACK = Color3.fromRGB(30, 28, 30)
local PINK = Color3.fromRGB(240, 170, 175)
local CREAM = Color3.fromRGB(235, 225, 190)
local BODY_Y = 4.2 -- body centre above the ground (legs reach the floor)
local DUST = Color3.fromRGB(185, 175, 160)

-- ───────────── helpers ─────────────
local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end
local function distanceTo(pos: Vector3): number
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if r then (r.Position - pos).Magnitude else math.huge
end
local function shake(pos: Vector3, mag: number)
	local d = distanceTo(pos)
	if d > 80 then
		return
	end
	ImpactFrame.Shake(mag * (1 - d / 80) * (if reducedShake() then 0.25 else 1))
end
local function playSound(name: string, parent: Instance, vol: number?, pitch: number?): Sound?
	local e = (Audio :: any)[name]
	if not e or e.Id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = e.Id
	s.Volume = e.Volume * (vol or 1)
	s.PlaybackSpeed = e.Pitch * (pitch or 1)
	s.RollOffMaxDistance = 140
	s.Parent = parent
	SoundKit.Apply(s, "caseoh", name, vol)
	s:Play()
	Debris:AddItem(s, 4)
	return s
end

-- distance along the run after t seconds: closed form of v(s) = Start + (End - Start) * s / Distance
local function distanceAt(t: number): number
	local a: number, b: number, d: number = cfg.StartSpeed, cfg.EndSpeed, cfg.Distance
	if t <= 0 then
		return 0
	end
	if b <= a then
		return math.min(a * t, d)
	end
	local k = (b - a) / d
	return math.min(a * d / (b - a) * (math.exp(k * t) - 1), d)
end
local function speedAt(s: number): number
	return cfg.StartSpeed + (cfg.EndSpeed - cfg.StartSpeed) * math.clamp(s / cfg.Distance, 0, 1)
end

-- ───────────── animation of the caster ─────────────
local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any
local function play(model: Model, name: string)
	local full = Clips.ForStreamer("caseoh", name)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local animId = Clips.GetId(full)
	local def = Clips.Defs[full]
	if not hum or not animId or not def then
		return
	end
	local perModel = cache[model]
	if not perModel then
		perModel = {}
		cache[model] = perModel
	end
	local track = perModel[full]
	if not track then
		local animator = hum:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = hum
		end
		local anim = Instance.new("Animation")
		anim.AnimationId = animId
		track = animator:LoadAnimation(anim)
		track.Priority = def.Priority or Enum.AnimationPriority.Action
		track.Looped = def.Looped == true
		perModel[full] = track
	end
	track:Play(0.06, 1, 1)
end

-- ───────────── dust ─────────────
local dustAlive = 0
local function puff(pos: Vector3, size: number, rise: number, seconds: number)
	if dustAlive >= 40 then
		return
	end
	dustAlive += 1
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = DUST
	p.Size = Vector3.one * size
	p.Transparency = 0.45
	p.Position = pos
	p.Parent = Workspace
	TweenService
		:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.one * size * 2.6,
			Transparency = 1,
			Position = pos + Vector3.new(0, rise, 0),
		})
		:Play()
	Debris:AddItem(p, seconds + 0.05)
	task.delay(seconds, function()
		dustAlive -= 1
	end)
end

-- ───────────── cow model ─────────────
type Cow = {
	Model: Model,
	Body: Part,
	Neck: Weld,
	Legs: { Weld }, -- FL, FR, BL, BR
	LegBase: { CFrame },
	Tail: Weld,
	Caster: Model,
	Dir: Vector3,
	Pos: Vector3,
	Start: Vector3,
	RunStart: number?,
	StopS: number,
	S: number,
	Phase: number,
	Mode: string, -- "Idle" | "Scrape" | "Run" | "Impact"
	Clock: number,
	Conn: RBXScriptConnection?,
	Hoof: Sound?,
	NextHoof: number,
	NextDust: number,
	Ground: number,
}
local cows: { [Model]: Cow } = {}

local function part(
	parent: Instance,
	body: Part,
	size: Vector3,
	color: Color3,
	offset: CFrame,
	shape: Enum.PartType?,
	material: Enum.Material?
): (Part, Weld)
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Shape = shape or Enum.PartType.Block
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.Anchored = false
	local w = Instance.new("Weld")
	w.Part0 = body
	w.Part1 = p
	w.C0 = offset
	w.Parent = p
	p.Parent = parent
	return p, w
end

local function buildCow(caster: Model, groundPos: Vector3, dir: Vector3): Cow
	local model = Instance.new("Model")
	model.Name = "CaseohCow"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(4.2, 3.4, 8)
	body.Color = WHITE
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = true
	body.CFrame = CFrame.lookAt(
		groundPos + Vector3.new(0, BODY_Y, 0),
		groundPos + Vector3.new(0, BODY_Y, 0) + dir
	)
	body.Parent = model
	model.PrimaryPart = body

	-- spots (slabs slightly wider than the body so they show on both flanks / the back)
	local spots = {
		{ Vector3.new(4.3, 1.6, 2.2), CFrame.new(0, 0.5, -1.2) },
		{ Vector3.new(4.3, 1.2, 1.8), CFrame.new(0, -0.6, 1.8) },
		{ Vector3.new(1.8, 3.5, 2), CFrame.new(0.5, 0, 2.6) },
		{ Vector3.new(4.3, 1.0, 1.4), CFrame.new(0, 0.9, 3) },
	}
	for _, s in spots do
		part(model, body, s[1] :: Vector3, BLACK, s[2] :: CFrame)
	end
	part(model, body, Vector3.new(1.4, 0.7, 1.4), PINK, CFrame.new(0, -1.85, 1.6)) -- udder

	-- head on a neck pivot so it can lower to scrape
	local neckPivot = CFrame.new(0, 0.7, -4.0)
	local head, neck =
		part(model, body, Vector3.new(2.6, 2.4, 2.4), WHITE, neckPivot * CFrame.new(0, 0, -1.2))
	part(model, head, Vector3.new(2.2, 1.2, 1.1), PINK, CFrame.new(0, -0.55, -1.5)) -- snout
	part(
		model,
		head,
		Vector3.new(0.35, 0.35, 0.2),
		BLACK,
		CFrame.new(-0.55, -0.5, -2.1),
		Enum.PartType.Ball
	) -- nostrils
	part(
		model,
		head,
		Vector3.new(0.35, 0.35, 0.2),
		BLACK,
		CFrame.new(0.55, -0.5, -2.1),
		Enum.PartType.Ball
	)
	part(
		model,
		head,
		Vector3.new(0.5, 0.5, 0.3),
		BLACK,
		CFrame.new(-0.8, 0.45, -1.2),
		Enum.PartType.Ball
	) -- eyes
	part(
		model,
		head,
		Vector3.new(0.5, 0.5, 0.3),
		BLACK,
		CFrame.new(0.8, 0.45, -1.2),
		Enum.PartType.Ball
	)
	part(
		model,
		head,
		Vector3.new(0.35, 1.3, 0.35),
		CREAM,
		CFrame.new(-1.0, 1.5, 0) * CFrame.Angles(0, 0, 0.5)
	) -- horns
	part(
		model,
		head,
		Vector3.new(0.35, 1.3, 0.35),
		CREAM,
		CFrame.new(1.0, 1.5, 0) * CFrame.Angles(0, 0, -0.5)
	)
	part(
		model,
		head,
		Vector3.new(1.2, 0.5, 0.8),
		WHITE,
		CFrame.new(-1.7, 0.8, 0.3) * CFrame.Angles(0, 0, 0.4)
	) -- ears
	part(
		model,
		head,
		Vector3.new(1.2, 0.5, 0.8),
		WHITE,
		CFrame.new(1.7, 0.8, 0.3) * CFrame.Angles(0, 0, -0.4)
	)
	part(model, head, Vector3.new(1.0, 1.0, 1.0), BLACK, CFrame.new(0.5, 0.9, 0.7)) -- head spot

	-- legs: weld C0 = hip pivot * swing * (down by half a leg)
	local legs: { Weld } = {}
	local legBase: { CFrame } = {}
	local hips = {
		CFrame.new(-1.4, -1.7, -2.6),
		CFrame.new(1.4, -1.7, -2.6),
		CFrame.new(-1.4, -1.7, 2.6),
		CFrame.new(1.4, -1.7, 2.6),
	}
	for _, hip in hips do
		local leg, w =
			part(model, body, Vector3.new(1.1, 2.6, 1.1), WHITE, hip * CFrame.new(0, -1.3, 0))
		part(model, leg, Vector3.new(1.2, 0.5, 1.2), BLACK, CFrame.new(0, -1.15, 0)) -- hoof
		table.insert(legs, w)
		table.insert(legBase, hip)
	end
	local _, tail = part(
		model,
		body,
		Vector3.new(0.4, 2.8, 0.4),
		WHITE,
		CFrame.new(0, 0.8, 4.1) * CFrame.new(0, -1.2, 0)
	)
	model.Parent = Workspace

	local hoof = Instance.new("Sound")
	hoof.Name = "Hoof"
	local e = (Audio :: any).CowHoof
	if e and e.Id ~= "" then
		hoof.SoundId = e.Id
		hoof.Volume = e.Volume
		hoof.PlaybackSpeed = e.Pitch
		hoof.RollOffMaxDistance = 120
		hoof.Parent = body
	end

	return {
		Model = model,
		Body = body,
		Neck = neck,
		Legs = legs,
		LegBase = legBase,
		Tail = tail,
		Caster = caster,
		Dir = dir,
		Pos = groundPos,
		Start = groundPos,
		RunStart = nil,
		StopS = cfg.Distance,
		S = 0,
		Phase = 0,
		Mode = "Idle",
		Clock = 0,
		Conn = nil,
		Hoof = if hoof.Parent then hoof else nil,
		NextHoof = 0,
		NextDust = 0,
		Ground = groundPos.Y,
	}
end

local NECK_PIVOT = CFrame.new(0, 0.7, -4.0)
local TAIL_PIVOT = CFrame.new(0, 0.8, 4.1)

local function destroyCow(caster: Model, poof: boolean)
	local cow = cows[caster]
	if not cow then
		return
	end
	cows[caster] = nil
	if cow.Conn then
		cow.Conn:Disconnect()
	end
	if poof and cow.Model.Parent then
		local p = cow.Body.Position
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			puff(p + Vector3.new(math.cos(a) * 2.5, -1, math.sin(a) * 2.5), 2.2, 3, 0.6)
		end
	end
	cow.Model:Destroy()
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function poseCow(cow: Cow, dt: number)
	cow.Clock += dt
	local speed = 0
	local bob = 0
	local headPitch = 0.1
	local swing = 0
	if cow.Mode == "Scrape" then
		-- head lowered, one front hoof scraping the ground, slight body rock
		headPitch = 0.75 + math.sin(cow.Clock * 5) * 0.05
		cow.Phase += dt * 14
		bob = math.sin(cow.Phase * 0.5) * 0.06
		cow.Legs[1].C0 = cow.LegBase[1]
			* CFrame.Angles(math.sin(cow.Phase) * 0.8 - 0.3, 0, 0)
			* CFrame.new(0, -1.3, 0)
		cow.Legs[2].C0 = cow.LegBase[2] * CFrame.new(0, -1.3, 0)
		cow.Legs[3].C0 = cow.LegBase[3] * CFrame.new(0, -1.3, 0)
		cow.Legs[4].C0 = cow.LegBase[4] * CFrame.new(0, -1.3, 0)
		if cow.Clock >= cow.NextHoof then
			cow.NextHoof = cow.Clock + 0.17
			puff(cow.Pos + cow.Dir * 3 + Vector3.new(0, 0.6, 0), 0.8, 1.6, 0.4)
			if cow.Hoof then
				cow.Hoof:Play()
			end
		end
	elseif cow.Mode == "Run" then
		local runStart = cow.RunStart
		local elapsed = if runStart then Workspace:GetServerTimeNow() - runStart else 0
		cow.S = math.min(distanceAt(elapsed), cow.StopS)
		speed = speedAt(cow.S)
		cow.Phase += dt * speed * 0.42
		swing = math.sin(cow.Phase) * 0.75
		bob = math.abs(math.sin(cow.Phase)) * 0.35
		headPitch = 0.35 - math.sin(cow.Phase * 2) * 0.1
		local order = { 1, -1, -1, 1 } -- diagonal gait
		for i = 1, 4 do
			cow.Legs[i].C0 = cow.LegBase[i]
				* CFrame.Angles(swing * order[i], 0, 0)
				* CFrame.new(0, -1.3, 0)
		end
		if cow.Clock >= cow.NextHoof then
			cow.NextHoof = cow.Clock + math.max(0.09, 0.3 - speed * 0.0025)
			if cow.Hoof then
				cow.Hoof:Play()
			end
		end
		if cow.Clock >= cow.NextDust then
			cow.NextDust = cow.Clock + math.max(0.045, 0.1 - speed * 0.0007)
			local back = cow.Pos - cow.Dir * 3.5
			puff(
				back + Vector3.new((math.random() - 0.5) * 3, 0.5, 0),
				1.6 + speed * 0.015,
				2.2,
				0.55
			)
		end
		if cow.S >= cow.StopS - 0.01 and cow.Mode == "Run" then
			cow.Mode = "Impact"
			cow.Clock = 0
		end
	elseif cow.Mode == "Impact" then
		-- skid, rear up and toss the head
		local k = math.clamp(cow.Clock / 0.5, 0, 1)
		headPitch = -0.5 * math.sin(k * math.pi)
		bob = math.sin(k * math.pi) * 0.5
		for i = 1, 4 do
			cow.Legs[i].C0 = cow.LegBase[i]
				* CFrame.Angles(0.5 * (if i <= 2 then k else -k), 0, 0)
				* CFrame.new(0, -1.3, 0)
		end
	else
		cow.Legs[1].C0 = cow.LegBase[1] * CFrame.new(0, -1.3, 0)
	end

	-- ground following (one short ray per frame)
	if cow.Mode ~= "Idle" then
		local flat = cow.Start + cow.Dir * cow.S
		local origin = Vector3.new(flat.X, cow.Ground + 6, flat.Z)
		rayParams.FilterDescendantsInstances = { cow.Model }
		local r = Workspace:Raycast(origin, Vector3.new(0, -16, 0), rayParams)
		if r then
			cow.Ground = cow.Ground + (r.Position.Y - cow.Ground) * math.min(1, dt * 14)
		end
		cow.Pos = Vector3.new(flat.X, cow.Ground, flat.Z)
	end
	cow.Neck.C0 = NECK_PIVOT * CFrame.Angles(headPitch, 0, 0) * CFrame.new(0, 0, -1.2)
	cow.Tail.C0 = TAIL_PIVOT
		* CFrame.Angles(0, math.sin(cow.Clock * (6 + speed * 0.1)) * 0.5, 0.3 + swing * 0.3)
		* CFrame.new(0, -1.2, 0)
	local p = cow.Pos + Vector3.new(0, BODY_Y + bob, 0)
	cow.Body.CFrame = CFrame.lookAt(p, p + cow.Dir)
end

local function startLoop(cow: Cow)
	if cow.Conn then
		return
	end
	cow.Conn = RunService.RenderStepped:Connect(function(dt)
		if cow.Model.Parent then
			poseCow(cow, math.min(dt, 0.1))
		end
	end)
end

-- ───────────── stages ─────────────
local stages: { [string]: (model: Model, root: BasePart, a: any, b: any, c: any, d: any) -> () } =
	{}

stages.Point = function(model, root)
	play(model, "CowPoint")
	playSound("VoiceCow", root, 1, 1)
end

stages.Summon = function(model, _root, groundPos, dir)
	destroyCow(model, false)
	local pos, d = groundPos :: Vector3, dir :: Vector3
	local cow = buildCow(model, pos, d)
	cows[model] = cow
	cow.Mode = "Idle"
	-- safety: never outlive the longest possible run
	task.delay(cfg.Distance / cfg.StartSpeed + 3 + cfg.Scrape + cfg.CarryTime, function()
		if cows[model] == cow then
			destroyCow(model, true)
		end
	end)
	for i = 1, 4 do
		local a = i / 4 * math.pi * 2
		puff(pos + Vector3.new(math.cos(a) * 3, 0.5, math.sin(a) * 3), 2, 2.5, 0.5)
	end
	playSound("CowMoo", cow.Body, 1, 1)
	shake(pos, 0.8)
	cow.Pos = pos
	startLoop(cow)
end

stages.Scrape = function(model)
	local cow = cows[model]
	if cow then
		cow.Mode = "Scrape"
		cow.Clock = 0
		cow.NextHoof = 0
	end
end

stages.Charge = function(model, _root, groundPos, dir, runStart, stopS)
	local cow = cows[model]
	if not cow then
		return
	end
	cow.Start = groundPos :: Vector3
	cow.Dir = dir :: Vector3
	cow.RunStart = runStart :: number
	cow.StopS = math.clamp(stopS :: number, 0, cfg.Distance)
	cow.Mode = "Run"
	cow.Clock = 0
	cow.NextDust = 0
	-- the wind-up dust burst and a second moo as it launches
	puff(cow.Pos - cow.Dir * 3, 3, 3, 0.6)
	playSound("CowMoo", cow.Body, 0.8, 1.2)
end

stages.Catch = function(_model, _root, victim)
	if typeof(victim) ~= "Instance" or not (victim :: Instance):IsA("Model") then
		return
	end
	local vr = (victim :: Model):FindFirstChild("HumanoidRootPart")
	if vr and vr:IsA("BasePart") then
		puff(vr.Position - Vector3.new(0, 2, 0), 2.5, 2, 0.5)
		playSound("Debris", vr, 0.8, 1.3)
		shake(vr.Position, 1.2)
	end
end

stages.Impact = function(model, _root, groundPos)
	local cow = cows[model]
	local pos = groundPos :: Vector3
	if cow then
		cow.Mode = "Impact"
		cow.Clock = 0
		cow.S = cow.StopS
		cow.StopS = (pos - cow.Start):Dot(cow.Dir)
		cow.S = cow.StopS
		cow.Pos = pos
	end
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		puff(pos + Vector3.new(math.cos(a) * 4, 0.8, math.sin(a) * 4), 2.6, 3.5, 0.7)
	end
	playSound("Slam", if cow then cow.Body else _root, 1, 1)
	shake(pos, 4)
end

stages.End = function(model)
	-- let the cow pop away after the pile-up
	local cow = cows[model]
	if cow then
		task.delay(0.35, function()
			if cows[model] == cow then
				destroyCow(model, true)
			end
		end)
	end
end

Fx.OnClientEvent:Connect(
	function(
		kind: unknown,
		model: unknown,
		id: unknown,
		stage: unknown,
		a: any,
		b: any,
		c: any,
		d: any
	)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or type(stage) ~= "string"
			or not (model :: Instance):IsA("Model")
		then
			return
		end
		local m = model :: Model
		if m:GetAttribute("StreamerId") ~= "caseoh" then
			return
		end
		local handler = stages[stage]
		local root = m:FindFirstChild("HumanoidRootPart")
		if handler and root and root:IsA("BasePart") then
			handler(m, root, a, b, c, d)
		elseif stage == "End" then
			stages.End(m, m :: any, nil, nil, nil, nil)
		end
	end
)

-- A caster that leaves or dies takes the cow with it.
Players.PlayerRemoving:Connect(function(pl)
	if pl.Character then
		destroyCow(pl.Character, false)
	end
end)
