--!strict
-- Presentation for Cuffem's four awakened abilities. Cosmetic only; the server owns movement, damage, fear, poison and
-- every state. All props/camera/transparency changes live in a per-model Scope with Undo callbacks, run on End, on a new
-- cast, on death/character switch (CharacterRemoving) and by a watchdog, so nothing can stay hidden or stolen.
--   Fx "Ability"(model, id, phase, ...)  ids: river_monster, toxic_fart, papa_handsome, gangsta_or_monsta
-- Camera: only the ATTACKER (all four) and the VICTIM (Gangsta or Monsta) get any scripted camera; spectators keep
-- their own camera and just see the animations, form changes and effects.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local Lib = script.Parent:WaitForChild("Lib")
local CuffemFx = require(Lib:WaitForChild("CuffemFx") :: ModuleScript) :: any
local Look = require(Lib:WaitForChild("CuffemLook") :: ModuleScript) :: any
local DebrisPool = require(Lib:WaitForChild("DebrisPool") :: ModuleScript) :: any
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("cuffem")

local player = Players.LocalPlayer
local C = Config.Cuffem
local GREEN, DARK, YELLOW, TEAL, BASS =
	CuffemFx.GREEN, CuffemFx.DARK, CuffemFx.YELLOW, CuffemFx.TEAL, CuffemFx.BASS
local crackGroup = DebrisPool.NewGroup(24)
local rng = Random.new()

local function root(m: Model): BasePart?
	return CuffemFx.Root(m)
end
local function at(m: Model): Vector3
	local r = root(m)
	return if r then r.Position else Vector3.zero
end
local function floorOf(m: Model): Vector3
	return at(m) - Vector3.new(0, 2.9, 0)
end
local function snd(name: string, m: Model, vol: number?, pitch: number?)
	local r = root(m)
	if r then
		CuffemFx.Sound(name, r, vol, pitch)
	end
end
-- ───────────── local camera helper (attacker / victim only) ─────────────
type CamHandle = { Stop: () -> () }
local activeCam: CamHandle? = nil
local function stopCam()
	if activeCam then
		local c = activeCam
		activeCam = nil
		c.Stop()
	end
end
local function startCam(
	model: Model,
	drive: (t: number) -> (CFrame?, number?),
	maxSeconds: number
): CamHandle?
	stopCam()
	local cam = Workspace.CurrentCamera
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not cam or not hum then
		return nil
	end
	local saved = cam.FieldOfView
	cam.CameraType = Enum.CameraType.Scriptable
	local t0 = os.clock()
	local conn: RBXScriptConnection
	local handle: CamHandle
	handle = {
		Stop = function()
			conn:Disconnect()
			local c = Workspace.CurrentCamera
			if c then
				c.CameraType = Enum.CameraType.Custom
				c.CameraSubject = hum
				c.FieldOfView = saved
			end
		end,
	}
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > maxSeconds or not model.Parent or not hum.Parent then
			if activeCam == handle then
				stopCam()
			else
				handle.Stop()
			end
			return
		end
		local cf, fov = drive(t)
		local c = Workspace.CurrentCamera
		if c and cf then
			c.CFrame = cf
			if fov then
				c.FieldOfView = fov
			end
		end
	end)
	activeCam = handle
	return handle
end
player.CharacterRemoving:Connect(stopCam)

local function muffle(on: boolean): () -> ()
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Name = "CuffemMuffle2"
	eq.Parent = SoundService
	TweenService:Create(eq, TweenInfo.new(0.4), { HighGain = if on then -18 else 0 }):Play()
	return function()
		eq:Destroy()
	end
end

-- ───────────── local-only transparency (River Monster swim) ─────────────
local function dimBody(model: Model, to: number): () -> ()
	local saved: { [BasePart]: number } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			-- the shell (decor welded to UpperTorso) stays visible: he is never fully invisible
			local isShell = d.Name == "CuffemDecor"
				and d.Parent ~= nil
				and d.Parent.Name == "UpperTorso"
			if not isShell and d.Transparency < to then
				saved[d] = d.Transparency
				d.Transparency = to
			end
		end
	end
	return function()
		for p, t in saved do
			if p.Parent then
				p.Transparency = t
			end
		end
	end
end

local function puddle(pos: Vector3, radius: number, scope: Instance): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Material = Enum.Material.Glass
	p.Color = Color3.fromRGB(70, 150, 110)
	p.Transparency = 0.25
	p.Size = Vector3.new(0.12, 0.5, 0.5)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = CuffemFx.Folder
	CuffemFx.Own(scope, p)
	TweenService:Create(
		p,
		TweenInfo.new(0.35, Enum.EasingStyle.Back),
		{ Size = Vector3.new(0.12, radius * 2, radius * 2) }
	):Play()
	return p
end

local handlers: { [string]: (model: Model, phase: string, ...any) -> () } = {}

-- ───────────── RIVER MONSTER ─────────────
local restoreBody: { [Model]: () -> () } = setmetatable({}, { __mode = "k" }) :: any
local lastRipple: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local function undim(model: Model)
	local f = restoreBody[model]
	if f then
		restoreBody[model] = nil
		f()
	end
end
handlers.river_monster = function(model, phase, ...)
	local pos = ...
	if phase == "Puddle" and typeof(pos) == "Vector3" then
		CuffemFx.Cleanup(model)
		CuffemFx.OnCleanup(model, function()
			undim(model)
		end)
		puddle(pos - Vector3.new(0, 2.9, 0), 4.5, model)
		CuffemFx.Play(model, "RvPuddle")
		CuffemFx.Ring(pos - Vector3.new(0, 2.9, 0), 5, TEAL, 0.7, 0.2, 0.2)
		snd("Splash", model, 0.5, 1.2)
	elseif phase == "Dive" and typeof(pos) == "Vector3" then
		CuffemFx.Play(model, "RvDive", 1.0, 0.03)
		CuffemFx.Burst(pos - Vector3.new(0, 1.5, 0), TEAL, 26, 22, 0.8, 0.8) -- splash + droplets
		CuffemFx.Burst(pos - Vector3.new(0, 1.5, 0), GREEN, 14, 14, 0.5, 0.7)
		CuffemFx.Ring(pos - Vector3.new(0, 2.9, 0), 8, TEAL, 0.6, 0.1, 0.25)
		snd("Splash", model, 1.0)
		task.delay(0.25, function()
			undim(model)
			restoreBody[model] = dimBody(model, 0.92) -- body fades; the shell stays
		end)
	elseif phase == "Swim" then
		CuffemFx.Play(model, "RvSwim")
	elseif phase == "SwimPos" and typeof(pos) == "Vector3" then
		local t = os.clock()
		if (lastRipple[model] or 0) < t - 0.22 then
			lastRipple[model] = t
			CuffemFx.Ring(pos - Vector3.new(0, 2.9, 0), 4.5, TEAL, 0.6, 0.2, 0.18) -- the position indicator
			if rng:NextNumber() < 0.3 then
				snd("Swim", model, 0.5)
			end
		end
	elseif phase == "EmergeWind" and typeof(pos) == "Vector3" then
		puddle(pos - Vector3.new(0, 2.9, 0), 7, model)
		CuffemFx.Shake(pos, 0.35, 50) -- ground shakes
	elseif phase == "Emerge" and typeof(pos) == "Vector3" then
		undim(model)
		CuffemFx.Play(model, "RvEmerge", 1.0, 0.03)
		local g = pos - Vector3.new(0, 2.9, 0)
		CuffemFx.Burst(g + Vector3.new(0, 2, 0), TEAL, 30, 38, 1.0, 0.9) -- upward splash
		CuffemFx.Fragments(g, TEAL, 8, 7, 0.7, Enum.Material.Glass)
		CuffemFx.Ring(g, 12, TEAL, 0.6, 0.1, 0.4)
		DebrisPool.Dust(g, 1.8, 16, Color3.fromRGB(150, 160, 140))
		ImpactFrame.Hit(1.3, model)
		CuffemFx.Shake(pos, 0.9, 80)
		snd("Splash", model, 1.0, 0.8)
		snd("BassHuge", model, 0.7)
	elseif phase == "Leap" then
		CuffemFx.Play(model, "RvLeap")
	elseif phase == "Slam" then
		CuffemFx.Play(model, "RvSlam", 1.0, 0.03)
		task.delay(0.15, function()
			local g = floorOf(model)
			DebrisPool.Disc(g, 6, 0.3, 4, Color3.fromRGB(34, 44, 34))
			for i = 1, 6 do
				DebrisPool.Crack(crackGroup, {
					Origin = g,
					Angle = (i / 6) * math.pi * 2,
					Length = rng:NextNumber(5, 10),
					Speed = 40,
					Width = 0.4,
					Life = 4,
				})
			end
			DebrisPool.Dust(g, 2.0, 16, Color3.fromRGB(150, 150, 130))
			ImpactFrame.Hit(1.6, model)
			CuffemFx.Shake(g, 1.0, 80)
			snd("BassHuge", model, 1.0, 0.8)
		end)
	elseif phase == "End" then
		undim(model)
		task.delay(0.6, function()
			CuffemFx.Cleanup(model)
		end)
	end
end

-- ───────────── TOXIC FART ─────────────
handlers.toxic_fart = function(model, phase, ...)
	local a = ...
	if phase == "Rumble" then
		CuffemFx.Cleanup(model)
		CuffemFx.Play(model, "TxRumble")
		snd("Rumble", model, 0.7)
	elseif phase == "Buildup" and type(a) == "number" then
		CuffemFx.Play(model, "TxBuild")
		local r = root(model)
		if r then
			local e = Instance.new("ParticleEmitter") -- green particles behind him, readable from range
			e.Texture = "rbxasset://textures/particles/smoke_main.dds"
			e.Color = ColorSequence.new(GREEN, DARK)
			e.Lifetime = NumberRange.new(0.6, 1.0)
			e.Speed = NumberRange.new(2, 5)
			e.Rate = 24
			e.EmissionDirection = Enum.NormalId.Back
			e.SpreadAngle = Vector2.new(40, 40)
			e.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.6),
				NumberSequenceKeypoint.new(1, 2.2),
			})
			e.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(1, 1),
			})
			e.Parent = r
			CuffemFx.Own(model, e)
			-- telegraph: the burst radius, so opponents can read it and leave
			CuffemFx.Own(model, CuffemFx.Telegraph(floorOf(model), C.Toxic.InitialRadius, GREEN, a))
		end
	elseif phase == "Release" and typeof(a) == "Vector3" then
		CuffemFx.Play(model, "TxRelease", 1.0, 0.02)
		CuffemFx.Ring(a, C.Toxic.InitialRadius, GREEN, 0.7, 0.1, 0.5) -- green shockwave
		CuffemFx.Ring(a, C.Toxic.InitialRadius * 0.6, YELLOW, 0.5, 0.1, 0.3)
		CuffemFx.Burst(a + Vector3.new(0, 2, 0), GREEN, 40, 30, 1.6, 1.2) -- initial gas burst
		CuffemFx.Burst(a + Vector3.new(0, 2, 0), Color3.fromRGB(190, 230, 110), 14, 14, 0.5, 1.0) -- bubbles
		ImpactFrame.Hit(1.2, model)
		CuffemFx.Shake(a, 0.9, 80)
		snd("Fart", model, 1.0)
		snd("Poof", model, 0.7)
	elseif phase == "Laugh" then
		CuffemFx.Play(model, "TxLaugh")
		snd("VoiceLaugh", model)
	elseif phase == "End" then
		task.delay(0.4, function()
			CuffemFx.Cleanup(model)
		end)
	end
end

-- ───────────── SMILE IF YOU THINK PAPA HANDSOME ─────────────
local function coneEdges(model: Model, length: number, halfDeg: number)
	local r = root(model)
	if not r then
		return
	end
	for _, s in { -1, 1 } do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
			true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = YELLOW
		p.Transparency = 0.3
		p.Size = Vector3.new(0.25, 0.25, length)
		local base = CFrame.new(r.Position - Vector3.new(0, 2.7, 0))
			* CFrame.Angles(0, math.atan2(-r.CFrame.LookVector.X, -r.CFrame.LookVector.Z), 0)
		p.CFrame = base * CFrame.Angles(0, math.rad(s * halfDeg), 0) * CFrame.new(0, 0, -length / 2)
		p.Parent = CuffemFx.Folder
		TweenService:Create(p, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		game:GetService("Debris"):AddItem(p, 0.7)
	end
end
handlers.papa_handsome = function(model, phase, ...)
	local a, b = ...
	if phase == "Approach" then
		CuffemFx.Cleanup(model)
		CuffemFx.OnCleanup(model, function()
			Look.SetGlasses(model, true) -- glasses are ALWAYS restored
		end)
		CuffemFx.Play(model, "PpApproach")
		snd("VoicePapaHandsome", model)
	elseif phase == "GlassesOff" then
		CuffemFx.Play(model, "PpGlassesOff")
		if model == player.Character then
			ImpactFrame.FovPunch(-10, 0.9) -- brief push-in on his face; the camera is never taken over
		end
		task.delay(0.4, function()
			Look.SetGlasses(model, false)
			snd("GlassesOff", model, 0.7)
		end)
	elseif phase == "Reveal" then
		CuffemFx.Play(model, "PpReveal")
		snd("Fear", model, 0.9, 0.7)
	elseif phase == "FearPulse" then
		local len = if type(a) == "number" then a else C.Papa.ConeLength
		coneEdges(model, len, if type(b) == "number" then b else C.Papa.ConeHalfAngleDeg)
		CuffemFx.Burst(
			at(model)
				+ Vector3.new(0, 1, 0)
				+ (root(model) and root(model).CFrame.LookVector * 4 or Vector3.zero),
			YELLOW,
			18,
			20,
			0.8,
			0.6
		)
		if not CuffemFx.ReducedFlash() then
			CuffemFx.Flash(YELLOW, 0.12, 0.2)
		end
		CuffemFx.Shake(at(model), 0.4, 50)
	elseif phase == "Strike" and typeof(a) == "Vector3" then
		CuffemFx.Play(model, "PpStrike", 1.0, 0.03)
		local g = a - Vector3.new(0, 2.8, 0)
		ImpactFrame.Hit(1.5, model)
		CuffemFx.Ring(g, 14, YELLOW, 0.5, 0.1, 0.4)
		CuffemFx.Burst(a, BASS, 22, 36, 0.9, 0.6)
		DebrisPool.Dust(g, 1.6, 14, Color3.fromRGB(170, 160, 140))
		CuffemFx.Shake(a, 0.9, 80)
		snd("BassHuge", model, 1.0)
	elseif phase == "GlassesOn" then
		CuffemFx.Play(model, "PpGlassesOn")
		task.delay(0.4, function()
			Look.SetGlasses(model, true)
			snd("GlassesOff", model, 0.6, 0.8)
		end)
	elseif phase == "End" then
		Look.SetGlasses(model, true)
		snd("VoiceLaugh", model)
		task.delay(0.5, function()
			CuffemFx.Cleanup(model)
		end)
	end
end

-- ───────────── GANGSTA OR MONSTA?! ─────────────
local victimOf: { [Model]: Model } = setmetatable({}, { __mode = "k" }) :: any
local startedAt: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function monstaCamera(model: Model, victim: Model)
	local isAttacker = model == player.Character
	local isVictim = victim == player.Character
	if not isAttacker and not isVictim then
		return
	end
	local restoreAudio = muffle(true)
	CuffemFx.OnCleanup(model, function()
		restoreAudio()
		stopCam()
	end)
	local reduced = CuffemFx.ReducedMotion()
	startCam(model, function(t)
		local a, b = root(model), root(victim)
		if not a or not b then
			return nil, nil
		end
		local mid = (a.Position + b.Position) / 2 + Vector3.new(0, 1.8, 0)
		local axis = (b.Position - a.Position)
		axis = Vector3.new(axis.X, 0, axis.Z)
		local dir = if axis.Magnitude > 0.1 then axis.Unit else Vector3.zAxis
		local side = dir:Cross(Vector3.yAxis)
		local ang = if reduced then 0.5 else t * 0.55 -- the camera slowly circles both characters
		local radius = 9.5
		local phase = model:GetAttribute("CuffemMonstaPhase")
		if phase == "Transform" then
			radius = 6.2
		elseif phase == "Rampage" then
			radius = 5.4
		elseif phase == "FinalWind" then
			-- dramatic side angle, held still
			return CFrame.lookAt(mid + side * 11 + Vector3.new(0, 1, 0), mid), 52
		end
		local off = (side * math.cos(ang) + dir * math.sin(ang)) * radius
		return CFrame.lookAt(mid + off + Vector3.new(0, 1.8, 0), mid),
			if phase == "Rampage" then 50 else 60
	end, C.Monsta.Watchdog)
end

local function setPhase(model: Model, p: string?)
	model:SetAttribute("CuffemMonstaPhase", p) -- local-only attribute (client set, never replicated up)
end

handlers.gangsta_or_monsta = function(model, phase, ...)
	local a, b = ...
	if phase == "Lunge" then
		CuffemFx.Cleanup(model)
		Look.Lock(model, true)
		CuffemFx.OnCleanup(model, function()
			setPhase(model, nil)
			victimOf[model] = nil
			Look.Glow(model, false)
			-- hand the look back to the authoritative form
			local want = if model:GetAttribute("CuffemForm") == "Monster" then 1 else 0
			Look.Tween(model, want, 0.4)
			task.delay(0.5, function()
				if model.Parent then
					Look.Lock(model, false)
				end
			end)
		end)
		CuffemFx.Play(model, "MoLunge", 1.0, 0.03)
		CuffemFx.Burst(floorOf(model), GREEN, 10, 14, 0.8, 0.5)
		snd("Roar", model, 0.5, 1.2)
	elseif phase == "Miss" then
		CuffemFx.Play(model, "TkMiss")
	elseif phase == "Connect" and typeof(a) == "Instance" and a:IsA("Model") then
		victimOf[model] = a
		startedAt[model] = os.clock()
		ImpactFrame.Hit(1.0, a)
		monstaCamera(model, a)
		CuffemFx.Burst(at(a), YELLOW, 14, 20, 0.7, 0.4)
	elseif phase == "Revert" and type(a) == "number" then
		setPhase(model, "Revert")
		CuffemFx.Play(model, "MoRevert", 0.9 / math.max(a, 0.2))
		Look.Tween(model, 0, a) -- shell retracts, green fades back
		snd("ShellCrack", model, 0.6, 1.3)
		CuffemFx.Burst(at(model) + Vector3.new(0, 1, 1.5), GREEN, 14, 12, 0.7, 0.6)
	elseif phase == "Gangsta" and type(a) == "number" then
		setPhase(model, "Gangsta")
		local clips = { "GangstaP1", "GangstaP2", "GangstaP3", "Uppercut", "GangstaFinal" }
		CuffemFx.Play(model, clips[math.clamp(a, 1, 5)], 1.2, 0.02)
		snd(if a >= 4 then "PunchHeavy" else "Punch", model, 0.8 + 0.1 * a, 0.9 + 0.05 * a)
		snd("VoiceGangsta" .. math.clamp(a, 1, 3), model)
		local v = victimOf[model]
		CuffemFx.Burst(if v then at(v) else at(model), YELLOW, 8 + 3 * a, 16, 0.6, 0.35)
		CuffemFx.Shake(at(model), 0.12 + 0.05 * a, 50)
	elseif phase == "Transform" and type(a) == "number" then
		setPhase(model, "Transform")
		CuffemFx.Play(model, "MoTransform", 1.4 / math.max(a, 0.2))
		Look.Glow(model, true)
		Look.Tween(model, 1, a) -- hands, arms, shell, face again, in the same staged order
		snd("TransformBuild", model, 0.8, 0.8)
		snd("Breath", model, 0.6)
	elseif phase == "Rampage" and type(a) == "number" then
		setPhase(model, "Rampage")
		Look.Glow(model, false)
		CuffemFx.Play(model, "MoRampage", 1.3, 0.02)
		snd(if a == 3 then "Headbutt" else "PunchHeavy", model, 1.0, 0.7 + 0.08 * a)
		local v = victimOf[model]
		local p = if v then at(v) else at(model)
		CuffemFx.Burst(p, GREEN, 12 + 4 * a, 22, 0.9, 0.5)
		DebrisPool.Dust(
			p - Vector3.new(0, 2.6, 0),
			0.8 + 0.2 * a,
			6 + 2 * a,
			Color3.fromRGB(160, 150, 130)
		)
		CuffemFx.Shake(p, 0.2 + 0.12 * a, 60)
		if a == 4 then
			ImpactFrame.Hit(1.4, model)
		end
	elseif phase == "FinalWind" then
		setPhase(model, "FinalWind")
		CuffemFx.Play(model, "MoFinalWind")
		snd("Breath", model, 0.4, 0.5)
	elseif phase == "Impact" and typeof(a) == "Vector3" then
		setPhase(model, nil)
		CuffemFx.Play(model, "MoFinal", 1.0, 0.02)
		local r = root(model)
		local dir = if r then r.CFrame.LookVector else Vector3.zAxis
		local g = a - Vector3.new(0, 2.8, 0)
		ImpactFrame.Hit(2.2, if typeof(b) == "Instance" then b else model)
		if not CuffemFx.ReducedFlash() then
			CuffemFx.Flash(GREEN, 0.3, 0.35)
		end
		CuffemFx.Ring(g, 26, GREEN, 0.9, 0.05, 0.6) -- massive directional shockwave
		CuffemFx.Burst(a, GREEN, 36, 46, 1.2, 0.9)
		for i = -2, 2 do -- ground cracks fan out along the punch direction
			DebrisPool.Crack(crackGroup, {
				Origin = g,
				Angle = math.atan2(-dir.X, -dir.Z) + i * 0.28,
				Length = rng:NextNumber(14, 26),
				Speed = 60,
				Width = 0.6,
				Life = 5,
			})
		end
		for _ = 1, 6 do
			DebrisPool.Rock(crackGroup, {
				Start = g,
				Delta = dir * rng:NextNumber(10, 22)
					+ Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6)),
				Peak = rng:NextNumber(6, 14),
				Dur = rng:NextNumber(0.8, 1.3),
				Size = rng:NextNumber(1.2, 2.6),
				Rest = 1.5,
			})
		end
		DebrisPool.Dust(g, 2.6, 24, Color3.fromRGB(150, 150, 120))
		CuffemFx.Shake(g, 1.4, 100)
		snd("Roar", model, 1.1, 0.8)
		snd("BassHuge", model, 1.0, 0.7)
		snd("VoiceMonsterClean", model, 1.0)
	elseif phase == "FinalDone" then
		CuffemFx.Play(model, "MoEnd")
		if b == true then -- lethal: one extra short roar
			snd("Roar", model, 0.7, 1.1)
		end
		task.delay(0.5, stopCam)
	elseif phase == "Abort" then
		stopCam()
		CuffemFx.Cleanup(model)
	elseif phase == "End" then
		task.delay(0.6, function()
			CuffemFx.Cleanup(model)
		end)
	end
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Ability" then
		local model, id, phase = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and type(id) == "string"
			and type(phase) == "string"
		then
			local h = handlers[id]
			if h then
				local ok, err = pcall(h, model, phase, select(4, ...))
				if not ok then
					warn("[CuffemAwakened]", id, phase, err)
				end
			end
		end
	end
end)
