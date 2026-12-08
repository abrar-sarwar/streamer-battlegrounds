--!strict
-- AVALANCHE client presentation (CaseOh awakened slot 3). Pure cosmetics: the server decides damage and when the wave
-- reaches anyone. Event contract (see src/server/Abilities/caseoh/Avalanche.luau):
--   Crouch | Launch(landFloor, origin, eta) | Apex(pos) | Fall(landFloor, fallSeconds) | Impact(floorPos) | End
-- Everything is bounded (<= Config.CaseOh.Avalanche.MaxRocks pooled rocks, <= 16 dust emitters, 1 indicator) and
-- self-cleaning on End, caster death/respawn/destruction. Camera: only the caster's FOV is touched (and restored).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Config = require(Shared.Combat.Config)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("caseoh")
local DebrisPool = require(script.Parent.Lib.DebrisPool)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local ID = "avalanche"
local player = Players.LocalPlayer
local C = Config.CaseOh.Avalanche
local MAX_SHAKE_DIST = 120

type Run = {
	Model: Model,
	Tracks: { AnimationTrack },
	Gen: number,
	Indicator: { Instance },
	Rumble: Sound?,
	Group: DebrisPool.Group,
	WaveConn: RBXScriptConnection?,
	Anchors: { BasePart },
	SavedFov: number?,
	Conns: { RBXScriptConnection },
}
local runs: { [Model]: Run } = {}
local trackCache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any
local activeWaves = 0

-- ───────────── animation (tolerates missing clips) ─────────────
local function getTrack(model: Model, name: string): AnimationTrack?
	local clip = Clips.ForStreamer("caseoh", name)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local def = Clips.Defs[clip]
	if not hum or not def then
		return nil
	end
	local per = trackCache[model]
	if not per then
		per = {}
		trackCache[model] = per
	end
	local cached = per[clip]
	if cached then
		return cached
	end
	local animId = Clips.GetId(clip)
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
	local track = animator:LoadAnimation(anim)
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	per[clip] = track
	return track
end

local function stopTracks(run: Run)
	for _, t in run.Tracks do
		pcall(function()
			t:Stop(0.15)
		end)
	end
	table.clear(run.Tracks)
end

-- Plays `first`, then (if present) the looping clip `loop` when it ends. Replaces whatever played before.
local function playChain(run: Run, first: string, loop: string?)
	stopTracks(run)
	run.Gen += 1
	local gen = run.Gen
	local t = getTrack(run.Model, first)
	if t then
		t:Play(0.08, 1, 1)
		table.insert(run.Tracks, t)
	end
	if loop then
		local after = if t then math.max(t.Length - 0.05, 0.05) else 0
		task.delay(after, function()
			if run.Gen ~= gen or runs[run.Model] ~= run then
				return
			end
			local l = getTrack(run.Model, loop)
			if l then
				l:Play(0.12, 1, 1)
				table.insert(run.Tracks, l)
			end
		end)
	end
end

-- ───────────── camera (caster only, FOV only, always restored) ─────────────
local function fovTo(run: Run, widen: number?)
	if run.Model ~= player.Character then
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam or cam.CameraType == Enum.CameraType.Scriptable then
		return
	end
	if widen then
		run.SavedFov = run.SavedFov or cam.FieldOfView
		TweenService:Create(cam, TweenInfo.new(0.3, Enum.EasingStyle.Quad), {
			FieldOfView = run.SavedFov + widen * (if DebrisPool.ReducedShake() then 0.4 else 1),
		}):Play()
	elseif run.SavedFov then
		local base = run.SavedFov
		run.SavedFov = nil
		TweenService:Create(cam, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { FieldOfView = base })
			:Play()
	end
end

-- ───────────── lifecycle ─────────────
local function cleanup(model: Model, soft: boolean)
	local run = runs[model]
	if not run then
		return
	end
	runs[model] = nil
	run.Gen += 1
	stopTracks(run)
	fovTo(run, nil)
	for _, i in run.Indicator do
		i:Destroy()
	end
	if run.Rumble then
		run.Rumble:Stop()
		run.Rumble:Destroy()
	end
	if run.WaveConn then
		run.WaveConn:Disconnect()
		run.WaveConn = nil
		activeWaves = math.max(0, activeWaves - 1)
	end
	for _, a in run.Anchors do
		a:Destroy()
	end
	for _, c in run.Conns do
		c:Disconnect()
	end
	if soft then
		DebrisPool.Retire(run.Group)
	else
		DebrisPool.Clear(run.Group)
	end
end

local function begin(model: Model): Run
	cleanup(model, false)
	local run: Run = {
		Model = model,
		Tracks = {},
		Gen = 0,
		Indicator = {},
		Rumble = nil,
		Group = DebrisPool.NewGroup(math.max(C.MaxRocks, 1) + 60), -- rocks + cracks share the group cap
		WaveConn = nil,
		Anchors = {},
		SavedFov = nil,
		Conns = {},
	}
	runs[model] = run
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		table.insert(
			run.Conns,
			hum.Died:Connect(function()
				cleanup(model, true)
			end)
		)
	end
	table.insert(
		run.Conns,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				cleanup(model, false)
			end
		end)
	)
	return run
end

-- ───────────── effects ─────────────
local rng = Random.new()

local function flatDisc(
	pos: Vector3,
	diameter: number,
	color: Color3,
	transparency: number,
	neon: boolean
): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Color = color
	p.Transparency = transparency
	p.Size = Vector3.new(0.1, diameter, diameter)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = Workspace
	return p
end

local function crackBurst(
	run: Run,
	origin: Vector3,
	count: number,
	length: number,
	speed: number,
	life: number
)
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + (rng:NextNumber() - 0.5) * 0.5
		DebrisPool.Crack(run.Group, {
			Origin = origin,
			Angle = a,
			Length = length * (0.55 + rng:NextNumber() * 0.6),
			Speed = speed,
			Width = 0.5 + rng:NextNumber() * 0.7,
			Life = life,
		})
	end
end

local stages: { [string]: (run: Run, root: BasePart, a: any, b: any, c: any) -> () } = {}

stages.Crouch = function(run, root)
	playChain(run, "AvalancheCrouch", nil)
	local feet = root.Position - Vector3.new(0, 2.8, 0)
	DebrisPool.Sound("AvalancheCrack", root, 0.8, 1, 2)
	DebrisPool.Dust(feet, 1.1, 10)
	task.delay(0.35, function()
		if runs[run.Model] == run and root.Parent then
			DebrisPool.Dust(feet, 1.4, 12)
			crackBurst(run, feet, 6, 9, 14, 1.2)
			DebrisPool.Sound("AvalancheRumble", feet, 0.4, 1.4, 2)
		end
	end)
	DebrisPool.ShakeAt(feet, 1.4, 45)
end

stages.Launch = function(run, _root, landFloor: Vector3, origin: Vector3, eta: number)
	playChain(run, "AvalancheRise", "AvalancheRiseL")
	local feet = origin - Vector3.new(0, 2.8, 0)
	local k = DebrisPool.ViewerFactor(feet, 70, 180, 0.4)
	DebrisPool.Dust(feet, 2.4, math.floor(30 * k))
	crackBurst(run, feet, math.max(4, math.floor(10 * k)), 14, 40, 1.8)
	DebrisPool.Sound("AvalancheLaunch", feet, 1, 1, 4)
	DebrisPool.ShakeAt(feet, 3, 90)
	-- ground telegraph visible to everyone: faint outer zone, darker shadow that closes in as he falls
	local zone = flatDisc(landFloor, C.ImpactRadius * 2.1, Color3.fromRGB(255, 90, 40), 0.82, true)
	local shadow = flatDisc(landFloor, 4, Color3.fromRGB(14, 10, 10), 0.45, false)
	table.insert(run.Indicator, zone)
	table.insert(run.Indicator, shadow)
	TweenService:Create(
		shadow,
		TweenInfo.new(math.max(eta, 0.2), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.1, C.ImpactRadius * 2.1, C.ImpactRadius * 2.1), Transparency = 0.25 }
	):Play()
	TweenService:Create(zone, TweenInfo.new(math.max(eta, 0.2)), { Transparency = 0.55 }):Play()
end

stages.Apex = function(run, _root)
	fovTo(run, C.CameraFov)
end

stages.Fall = function(run, _root, landFloor: Vector3, fallTime: number)
	playChain(run, "AvalancheFall", "AvalancheFallL")
	local s = DebrisPool.Sound("AvalancheRumble", landFloor, 0.2, 0.6, fallTime + 1.5)
	if s then
		s.Looped = true
		run.Rumble = s
		TweenService
			:Create(s, TweenInfo.new(fallTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Volume = s.Volume * 5,
				PlaybackSpeed = s.PlaybackSpeed * 2.2,
			})
			:Play()
	end
end

local function buildWave(run: Run, center: Vector3)
	local speed, radius = C.WaveSpeed, C.WaveRadius
	local duration = radius / speed
	local rings = math.max(C.Rings, 1)
	local viewerK = DebrisPool.ViewerFactor(center, 60, 170, 0.3)
	local budget = math.floor(C.MaxRocks * viewerK)

	-- rock schedule: several rings, each erupting when the wave front reaches it; later rings are weaker
	local plan: { { T: number, Start: Vector3, Delta: Vector3, Peak: number, Dur: number, Size: number } } =
		{}
	local sumS = 0
	local rs: { number } = {}
	for i = 1, rings do
		local s = C.ImpactRadius + (i - 0.5) / rings * (radius - C.ImpactRadius)
		rs[i] = s
		sumS += s
	end
	local waveBudget = math.floor(budget * 0.75)
	for i = 1, rings do
		local n = math.max(2, math.floor(waveBudget * rs[i] / sumS))
		local weak = 1 - 0.5 * (i - 1) / rings -- loses momentum toward the edge
		for j = 1, n do
			local a = (j / n) * math.pi * 2 + rng:NextNumber() * 0.6
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local hop = (4 + rng:NextNumber() * 6) * weak
			table.insert(plan, {
				T = (rs[i] + (rng:NextNumber() - 0.5) * 4) / speed,
				Start = center + dir * rs[i],
				Delta = dir * hop,
				Peak = (4 + rng:NextNumber() * 9) * weak,
				Dur = 0.8 + rng:NextNumber() * 0.5,
				Size = (2.2 + rng:NextNumber() * 3.2)
					* (if rng:NextNumber() < 0.12 then 1.8 else 1),
			})
		end
	end
	table.sort(plan, function(x, y)
		return x.T < y.T
	end)

	-- dust wall: a ring of neutral anchor parts carrying emitters that ride the wave front
	local nAnchors = math.max(6, math.floor(16 * viewerK))
	for _ = 1, nAnchors do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = Vector3.one
		p.Position = center
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(140, 128, 112))
		e.Lifetime = NumberRange.new(1.4, 2.4)
		e.Rate = 14
		e.Speed = NumberRange.new(2, 7)
		e.SpreadAngle = Vector2.new(35, 35)
		e.EmissionDirection = Enum.NormalId.Top
		e.Drag = 2
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 5),
			NumberSequenceKeypoint.new(1, 13),
		})
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Parent = p
		p.Parent = Workspace
		table.insert(run.Anchors, p)
	end

	activeWaves += 1
	local t0 = os.clock()
	local nextRock = 1
	local acc = 0
	local ang0 = rng:NextNumber() * math.pi * 2
	run.WaveConn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / 30 then
			return
		end
		acc = 0
		local t = os.clock() - t0
		local r = math.min(speed * t, radius)
		local fade = math.clamp((t - duration * 0.7) / (duration * 0.3), 0, 1)
		while nextRock <= #plan and plan[nextRock].T <= t do
			local p = plan[nextRock]
			DebrisPool.Rock(run.Group, {
				Start = p.Start,
				Delta = p.Delta,
				Peak = p.Peak,
				Dur = p.Dur,
				Size = p.Size,
				Rest = 1.6 + rng:NextNumber() * 1.2,
			})
			nextRock += 1
		end
		for i, a in run.Anchors do
			local ang = ang0 + (i / #run.Anchors) * math.pi * 2
			a.Position = center + Vector3.new(math.cos(ang) * r, 1.5, math.sin(ang) * r)
			local e = a:FindFirstChildOfClass("ParticleEmitter")
			if e then
				e.Rate = if t > duration then 0 else 14 * (1 - fade * 0.8)
			end
		end
		-- continuous low rumble while the front passes the viewer
		local cam = Workspace.CurrentCamera
		if cam then
			local cp = cam.CFrame.Position
			local dView = Vector3.new(cp.X - center.X, 0, cp.Z - center.Z).Magnitude
			local gap = math.abs(dView - r)
			if gap < 28 and t < duration + 0.4 then
				local m = 1.2 * (1 - gap / 28) * (if DebrisPool.ReducedShake() then 0.25 else 1)
				if m > 0.05 then
					ImpactFrame.Shake(m)
				end
			end
		end
		if t > duration + 0.5 and run.WaveConn then
			run.WaveConn:Disconnect()
			run.WaveConn = nil
			activeWaves = math.max(0, activeWaves - 1)
			for _, a in run.Anchors do
				a:Destroy()
			end
			table.clear(run.Anchors)
		end
	end)
end

stages.Impact = function(run, _root, floorPos: Vector3)
	stopTracks(run)
	if run.Rumble then
		run.Rumble:Stop()
		run.Rumble:Destroy()
		run.Rumble = nil
	end
	for _, i in run.Indicator do
		i:Destroy()
	end
	table.clear(run.Indicator)
	fovTo(run, nil)
	playChain(run, "AvalancheLand", nil)

	local viewerK = DebrisPool.ViewerFactor(floorPos, 60, 170, 0.3)
	DebrisPool.Sound("AvalancheImpact", floorPos, 1, 1, 5)
	DebrisPool.Sound("Debris", floorPos, 1, 0.8, 4)
	DebrisPool.ShakeAt(floorPos, 6, MAX_SHAKE_DIST)
	local d = DebrisPool.ViewerDistance(floorPos)
	if d < 90 and not DebrisPool.ReducedFlashing() then
		ImpactFrame.Flash(0.2, nil, if run.Model == player.Character then nil else run.Model)
	elseif d < 90 then
		ImpactFrame.FovPunch(5, 0.25)
	end

	-- massive crater: dark depression, inner pit, fractures that grow with the wave front
	DebrisPool.Disc(floorPos, C.ImpactRadius * 1.05, 0.25, 7)
	DebrisPool.Disc(
		floorPos + Vector3.new(0, 0.03, 0),
		C.ImpactRadius * 0.55,
		0.3,
		7,
		Color3.fromRGB(20, 18, 18)
	)
	crackBurst(
		run,
		floorPos,
		math.max(6, math.floor(16 * viewerK)),
		C.WaveRadius * 0.8,
		C.WaveSpeed,
		5
	)
	DebrisPool.Dust(floorPos, 3.2, math.floor(40 * viewerK))
	DebrisPool.Dust(
		floorPos + Vector3.new(0, 1, 0),
		2.2,
		math.floor(24 * viewerK),
		Color3.fromRGB(110, 100, 90)
	)

	-- big rocks thrown out of the crater (counted inside the same cap)
	local big = math.floor(math.max(C.MaxRocks, 1) * 0.25 * viewerK)
	for i = 1, big do
		local a = (i / big) * math.pi * 2 + rng:NextNumber()
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		DebrisPool.Rock(run.Group, {
			Start = floorPos + dir * (2 + rng:NextNumber() * 5),
			Delta = dir * (10 + rng:NextNumber() * 28),
			Peak = 14 + rng:NextNumber() * 20,
			Dur = 1.2 + rng:NextNumber() * 0.8,
			Size = 3 + rng:NextNumber() * 4,
			Rest = 2.5,
		})
	end

	if activeWaves < 3 then
		buildWave(run, floorPos)
	end
end

stages.End = function(run)
	cleanup(run.Model, true)
end

Fx.OnClientEvent:Connect(
	function(
		kind: unknown,
		model: unknown,
		id: unknown,
		stage: unknown,
		_n: unknown,
		a: any,
		b: any,
		c: any
	)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or type(stage) ~= "string"
		then
			return
		end
		if not model:IsA("Model") or model:GetAttribute("StreamerId") ~= "caseoh" then
			return
		end
		local handler = stages[stage]
		if not handler then
			return
		end
		if stage == "End" then
			local existing = runs[model]
			if existing then
				handler(existing, nil :: any, nil, nil, nil)
			end
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		local run = runs[model]
		if stage == "Crouch" or not run then
			run = begin(model)
		end
		local ok, err = pcall(handler, run, root, a, b, c)
		if not ok then
			warn("[CaseohAvalanche] " .. tostring(err))
			cleanup(model, false)
		end
	end
)

-- caster respawn / character change: drop any run bound to a character that is gone
player.CharacterRemoving:Connect(function(char)
	cleanup(char, false)
end)
