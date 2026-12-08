--!strict
-- BUSTDOWN AVALANCHE: Kai's awakening (7.5 s music-video cinematic). Client presentation only; the server owns the
-- transformation protection, the beat-drop shove (Config.Ultimate.BlastRadius) and the awakened clock.
--
-- Everyone within NEAR studs sees: the full-body "Awaken" clip, stage props (speakers, spot, floor, lights) from 1.5 s,
--   the chain + watch + a faint diamond sparkle (until AwakenEnd), and the beat-drop shockwaves.
-- Only the ACTIVATING player gets: the scripted camera (restored on every exit path + a watchdog), muffled ambience,
--   the purple/blue colour grade, the title card. Lighting changes are local to that client; nearby viewers only see
--   point/spot lights on the props, so nothing is forced on the rest of the server.
-- Music is OPTIONAL (KaiAudio.AwakeningMusic.Id is empty by default). When set it is client-side, distance-aware, capped
-- to the two nearest awakened Kais at once, user-controllable (volume/mute) and stopped the instant he stops being
-- awakened, dies or switches character. The cinematic beats come from Config.Kai.Awakening, never from the audio.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Audio =
	require(Shared:WaitForChild("Cosmetics"):WaitForChild("KaiAudio") :: ModuleScript) :: any
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local KaiFx =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("KaiFx") :: ModuleScript) :: any
local ImpactFrame =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("kai_cenat")
local DebrisPool =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("DebrisPool") :: ModuleScript) :: any

local player = Players.LocalPlayer
local CFG = Config.Kai.Awakening
local PURPLE, BLUE, GOLD, PINK = KaiFx.PURPLE, KaiFx.BLUE, KaiFx.GOLD, KaiFx.PINK
local NEAR = 150
local BEAT = 60 / CFG.Bpm
local STAGE_LIMIT: number = Config.Kai.StageLimit

type Run = {
	Model: Model,
	Root: BasePart,
	Hum: Humanoid,
	IsLocal: boolean,
	T0: number,
	Dur: number,
	Dead: boolean,
	Stage: { Instance },
	Pulse: { { Part: BasePart, Base: Vector3 } },
	Floor: Part?,
	Conns: { RBXScriptConnection },
	Events: { { T: number, Fn: () -> (), Done: boolean } },
	LastBeat: number,
	Cam: { Type: Enum.CameraType, CF: CFrame, Fov: number, Subject: Instance? }?,
	Undo: { () -> () },
}
local runs: { [Model]: Run } = setmetatable({}, { __mode = "k" }) :: any

-- ───────────── awakened look (chain, watch, sparkle): outlives the run until AwakenEnd ─────────────
local looks: { [Model]: { Instance } } = setmetatable({}, { __mode = "k" }) :: any

local function weldTo(a: BasePart, b: BasePart, c0: CFrame)
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0 = a, b, c0
	w.Parent = b
end

local function gold(parent: Instance, size: Vector3, name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		false, false, false, false, false
	p.Size = size
	p.Color = GOLD
	p.Material = Enum.Material.Metal
	p.Parent = parent
	return p
end

local function dressLook(model: Model)
	if looks[model] then
		return
	end
	local torso = model:FindFirstChild("UpperTorso")
	local wrist = model:FindFirstChild("LeftHand")
	local items: { Instance } = {}
	looks[model] = items
	if torso and torso:IsA("BasePart") then
		-- chain: a U of small gold links round the neck + a pendant with a purple gem (original design)
		local n = 11
		for i = 1, n do
			local a = math.pi * (0.1 + 0.8 * (i - 1) / (n - 1))
			local link = gold(model, Vector3.new(0.22, 0.22, 0.22), "KaiChain")
			weldTo(
				torso,
				link,
				CFrame.new(math.cos(a) * 0.95, 0.55 - math.sin(a) * 0.95 * 0.9 + 0.5, -0.62)
			)
			table.insert(items, link)
		end
		local pendant = gold(model, Vector3.new(0.55, 0.55, 0.16), "KaiPendant")
		weldTo(torso, pendant, CFrame.new(0, -0.45, -0.7))
		local gem = Instance.new("Part")
		gem.Name = "KaiGem"
		gem.Size = Vector3.new(0.3, 0.3, 0.1)
		gem.Color = PURPLE
		gem.Material = Enum.Material.Neon
		gem.Anchored, gem.CanCollide, gem.CanQuery, gem.CanTouch, gem.CastShadow =
			false, false, false, false, false
		gem.Parent = model
		weldTo(pendant, gem, CFrame.new(0, 0, -0.12))
		table.insert(items, pendant)
		table.insert(items, gem)
		-- faint diamond glitter, low rate (not a constant big particle cloud)
		local e = Instance.new("ParticleEmitter")
		e.Name = "KaiGlitter"
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.new(1, 1, 1), GOLD)
		e.Lifetime = NumberRange.new(0.6, 1.1)
		e.Speed = NumberRange.new(0.5, 1.5)
		e.Rate = 3
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.LightEmission = 1
		e.Parent = torso
		table.insert(items, e)
	end
	if wrist and wrist:IsA("BasePart") then
		local band = gold(model, Vector3.new(0.9, 0.18, 0.9), "KaiWatchBand")
		weldTo(wrist, band, CFrame.new(0, 0.15, 0))
		local face = Instance.new("Part")
		face.Name = "KaiWatchFace"
		face.Size = Vector3.new(0.5, 0.12, 0.5)
		face.Color = BLUE
		face.Material = Enum.Material.Neon
		face.Anchored, face.CanCollide, face.CanQuery, face.CanTouch, face.CastShadow =
			false, false, false, false, false
		face.Parent = model
		weldTo(band, face, CFrame.new(0, 0.14, 0))
		table.insert(items, band)
		table.insert(items, face)
	end
end

local function undress(model: Model)
	local items = looks[model]
	looks[model] = nil
	if items then
		for _, i in items do
			if i.Parent then
				i:Destroy()
			end
		end
	end
end

-- ───────────── music: client-side, distance aware, capped, user controlled ─────────────
local music: { [Model]: Sound } = {}
local function musicVolume(): number
	if player:GetAttribute("KaiMusicMuted") == true then
		return 0
	end
	local v = player:GetAttribute("KaiMusicVolume")
	return if type(v) == "number" then math.clamp(v, 0, 1) else 1
end

local function stopMusic(model: Model)
	local s = music[model]
	music[model] = nil
	if s then
		TweenService:Create(s, TweenInfo.new(0.12), { Volume = 0 }):Play()
		Debris:AddItem(s, 0.2)
	end
end

local function startMusic(model: Model, root: BasePart)
	local entry = Audio.AwakeningMusic
	if entry.Id == "" or music[model] then
		return -- no licensed track configured: silence, gameplay unaffected
	end
	local s = Instance.new("Sound")
	s.Name = "KaiAwakeningMusic"
	s.SoundId = entry.Id
	s.Looped = true
	s.Volume = 0
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 25
	s.RollOffMaxDistance = CFG.FarMusicDistance
	s.Parent = root
	s:Play()
	music[model] = s
end

local musicAcc = 0
RunService.Heartbeat:Connect(function(dt)
	musicAcc += dt
	if musicAcc < 0.2 then
		return
	end
	musicAcc = 0
	local list: { { M: Model, D: number } } = {}
	for model, s in music do
		local root = model:FindFirstChild("HumanoidRootPart")
		if
			not s.Parent
			or not root
			or model:GetAttribute("Awakened") ~= true
			or model:GetAttribute("Alive") == false
		then
			stopMusic(model)
		else
			table.insert(list, { M = model, D = KaiFx.Dist((root :: BasePart).Position) })
		end
	end
	table.sort(list, function(a, b)
		return a.D < b.D
	end)
	local user = musicVolume()
	for i, e in list do
		local s = music[e.M]
		if s then
			local cinematic = runs[e.M] ~= nil
			local base: number = if cinematic then Audio.AwakeningMusic.Volume else CFG.DuckedVolume
			local want = if i <= 2 then base * user * (if i == 2 then 0.6 else 1) else 0 -- at most two sources audible
			if e.D > CFG.FarMusicDistance then
				want = 0
			end
			s.Volume += (want - s.Volume) * 0.4
		end
	end
end)

-- ───────────── helpers ─────────────
local function mkPart(
	run: Run,
	size: Vector3,
	color: Color3,
	cf: CFrame,
	mat: Enum.Material?,
	shape: Enum.PartType?
): Part?
	if #run.Stage >= STAGE_LIMIT then
		return nil
	end
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Size, p.Color, p.CFrame = size, color, cf
	p.Material = mat or Enum.Material.Neon
	if shape then
		p.Shape = shape
	end
	p.Parent = KaiFx.Folder
	table.insert(run.Stage, p)
	return p
end

local function floorY(root: BasePart): number
	local rp = RaycastParams.new()
	rp.FilterDescendantsInstances = { root.Parent :: Instance }
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local r = Workspace:Raycast(root.Position, Vector3.new(0, -12, 0), rp)
	return if r then r.Position.Y else root.Position.Y - 3
end

-- ───────────── stage ─────────────
local function buildStage(run: Run)
	local root = run.Root
	local fy = floorY(root)
	local base = CFrame.new(root.Position.X, fy, root.Position.Z)
		* CFrame.Angles(0, math.atan2(-root.CFrame.LookVector.X, -root.CFrame.LookVector.Z), 0)
	-- dance floor disc under him
	local disc = mkPart(
		run,
		Vector3.new(0.3, 22, 22),
		PURPLE,
		CFrame.new(base.Position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	if disc then
		disc.Transparency = 0.55
		run.Floor = disc
	end
	local ring = mkPart(
		run,
		Vector3.new(0.35, 24, 24),
		GOLD,
		CFrame.new(base.Position + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	if ring then
		ring.Transparency = 0.7
	end
	-- stylised speaker props at both sides + behind (box, neon cone, light)
	for i, off in { Vector3.new(-9, 0, -2), Vector3.new(9, 0, -2), Vector3.new(0, 0, 10) } do
		local cf = base
			* CFrame.new(off)
			* CFrame.lookAt(
				Vector3.zero,
				-off.Unit * Vector3.new(1, 0, 1) + Vector3.new(0, 0.001, 0)
			)
		local box = mkPart(
			run,
			Vector3.new(4, 7, 3.2),
			Color3.fromRGB(24, 20, 40),
			cf * CFrame.new(0, 3.5, 0),
			Enum.Material.SmoothPlastic
		)
		if box then
			local cone = mkPart(
				run,
				Vector3.new(2.6, 2.6, 0.5),
				if i == 3 then BLUE else PURPLE,
				cf * CFrame.new(0, 2.2, -1.7),
				Enum.Material.Neon,
				Enum.PartType.Cylinder
			)
			local cone2 = mkPart(
				run,
				Vector3.new(1.4, 1.4, 0.5),
				GOLD,
				cf * CFrame.new(0, 5.4, -1.7),
				Enum.Material.Neon,
				Enum.PartType.Cylinder
			)
			if cone then
				cone.CFrame = cone.CFrame * CFrame.Angles(0, math.rad(90), 0)
				table.insert(run.Pulse, { Part = cone, Base = cone.Size })
			end
			if cone2 then
				cone2.CFrame = cone2.CFrame * CFrame.Angles(0, math.rad(90), 0)
				table.insert(run.Pulse, { Part = cone2, Base = cone2.Size })
			end
			local pl = Instance.new("PointLight")
			pl.Color = if i == 3 then BLUE else PURPLE
			pl.Range = 16
			pl.Brightness = 1.2
			pl.Parent = box
		end
	end
	-- spotlight from above, aimed at Kai
	local rig = mkPart(
		run,
		Vector3.new(1, 1, 1),
		Color3.fromRGB(30, 30, 40),
		CFrame.new(base.Position + Vector3.new(0, 26, 6)),
		Enum.Material.SmoothPlastic
	)
	if rig then
		rig.Transparency = 1
		local sp = Instance.new("SpotLight")
		sp.Face = Enum.NormalId.Bottom
		sp.Angle = 38
		sp.Range = 44
		sp.Brightness = 3
		sp.Color = Color3.fromRGB(255, 235, 200)
		sp.Parent = rig
		rig.CFrame = CFrame.lookAt(rig.Position, base.Position + Vector3.new(0, 2, 0))
			* CFrame.Angles(math.rad(90), 0, 0)
		-- a faint visible beam (neon cone-ish slab, very transparent)
		local beam = mkPart(
			run,
			Vector3.new(9, 26, 9),
			Color3.fromRGB(255, 240, 210),
			CFrame.new(base.Position + Vector3.new(0, 13, 0)),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		if beam then
			beam.CFrame = CFrame.new(base.Position + Vector3.new(0, 13, 0))
				* CFrame.Angles(0, 0, math.rad(90))
			beam.Size = Vector3.new(26, 9, 9)
			beam.Transparency = 0.93
		end
	end
	KaiFx.Sound("Stage", root, 0.8, 1, 2)
end

local function beatPulse(run: Run, idx: number)
	local k = if idx % 2 == 0 then 1.18 else 1.1
	for _, e in run.Pulse do
		if e.Part.Parent then
			e.Part.Size = e.Base * k
			TweenService:Create(
				e.Part,
				TweenInfo.new(BEAT * 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = e.Base }
			):Play()
		end
	end
	if run.Floor and run.Floor.Parent then
		run.Floor.Color = if idx % 3 == 0 then BLUE elseif idx % 3 == 1 then PURPLE else PINK
		run.Floor.Transparency = 0.4
		TweenService:Create(run.Floor, TweenInfo.new(BEAT * 0.9), { Transparency = 0.6 }):Play()
	end
end

-- ───────────── local-only: camera, grade, muffle, title ─────────────
local function shotCF(run: Run, idx: number, u: number): (CFrame, number)
	local root = run.Root
	local p = root.Position
	local look = root.CFrame.LookVector
	local right = root.CFrame.RightVector
	local calm = KaiFx.ReducedMotion()
	local function at(
		d: number,
		h: number,
		ty: number,
		fov: number,
		orbit: number?
	): (CFrame, number)
		local dir = look
		if orbit then
			dir = (CFrame.Angles(0, math.rad(orbit), 0) * CFrame.lookAt(Vector3.zero, look)).LookVector
		end
		local pos = p + dir * d + Vector3.new(0, h, 0)
		return CFrame.lookAt(pos, p + Vector3.new(0, ty, 0)), fov
	end
	local _ = right
	if idx == 0 then -- buildup: slow approach from the front, head height
		return at(if calm then 11 else 17 - 8 * u, 3.2 - 0.8 * u, 2.2, 58 - 6 * u)
	elseif idx == 1 then -- music begins: lower cinematic angle
		return at(9 - (if calm then 0 else 1.2 * u), 0.5, 3.2, 62)
	elseif idx == 2 then -- close-up of his face
		return at(3.6 - (if calm then 0 else 0.4 * u), 3.1, 3.0, 42)
	elseif idx == 3 then -- dancing feet
		return at(5.2, 0.9, 0.5, 55)
	elseif idx == 4 then -- low-angle full body
		return at(11, 0.4, 3.6, 72)
	elseif idx == 5 then -- rotating medium shot
		return at(9.5, 2.6, 2.8, 60, if calm then 0 else -55 + 110 * u)
	elseif idx == 6 then -- wide shot of the stage
		return at(if calm then 24 else 26 - 5 * u, 8, 3, 64)
	end
	return at(12.5, 2.0, 3.4, 56 + (if calm then 0 else 8 * u)) -- final hero shot
end

local function shotIndex(t: number): (number, number)
	local marks: { number } = CFG.BeatMarkers -- {3.0, 3.75, 4.5, 5.0, 5.5, 6.4}
	local phases: { number } = CFG.Phases -- {1.5, 3.0, 5.5, 7.5}
	if t < phases[1] then
		return 0, t / phases[1]
	elseif t < marks[1] then
		return 1, (t - phases[1]) / (marks[1] - phases[1])
	end
	for i = 1, #marks do
		local a = marks[i]
		local b = marks[i + 1] or (a + 1.1)
		if t < b then
			return i + 1, (t - a) / (b - a)
		end
	end
	return #marks + 1, 1
end

local titleGui: ScreenGui? = nil
local function showTitle()
	if titleGui then
		titleGui:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "KaiTitle"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.Parent = player:WaitForChild("PlayerGui")
	titleGui = gui
	local function line(text: string, y: number, color: Color3, delay: number)
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, y)
		l.Size = UDim2.fromScale(0.9, 0.16)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBlack
		l.Text = text
		l.TextScaled = true
		l.TextColor3 = color
		l.TextTransparency = 1
		l.Rotation = -4
		l.Parent = gui
		local st = Instance.new("UIStroke")
		st.Thickness = 3
		st.Color = Color3.fromRGB(30, 10, 60)
		st.Transparency = 1
		st.Parent = l
		local grad = Instance.new("UIGradient")
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color),
			ColorSequenceKeypoint.new(1, GOLD),
		})
		grad.Parent = l
		local sc = Instance.new("UIScale")
		sc.Scale = 1.5
		sc.Parent = l
		task.delay(delay, function()
			TweenService:Create(
				l,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ TextTransparency = 0 }
			):Play()
			TweenService:Create(st, TweenInfo.new(0.22), { Transparency = 0 }):Play()
			TweenService:Create(
				sc,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end)
		task.delay(delay + 1.45, function()
			TweenService:Create(l, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			TweenService:Create(st, TweenInfo.new(0.3), { Transparency = 1 }):Play()
		end)
	end
	line("BUSTDOWN", 0.4, Color3.fromRGB(255, 255, 255), 0)
	line("AVALANCHE", 0.54, PINK, 0.12)
	Debris:AddItem(gui, 2.2)
end

-- ───────────── run ─────────────
local function endRun(run: Run, reason: string)
	if run.Dead then
		return
	end
	run.Dead = true
	for _, c in run.Conns do
		c:Disconnect()
	end
	for i = #run.Undo, 1, -1 do
		pcall(run.Undo[i])
	end
	-- stage fades out; the awakened look (chain/watch/glitter) stays until AwakenEnd
	for _, i in run.Stage do
		if i:IsA("BasePart") then
			TweenService:Create(i, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		end
		Debris:AddItem(i, 0.7)
	end
	if runs[run.Model] == run then
		runs[run.Model] = nil
	end
	_ = reason
end

local function startRun(model: Model, duration: number)
	local old = runs[model]
	if old then
		endRun(old, "restart")
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not hum then
		return
	end
	if KaiFx.Dist(root.Position) > NEAR and model ~= player.Character then
		dressLook(model)
		return
	end
	local run: Run = {
		Model = model,
		Root = root,
		Hum = hum,
		IsLocal = model == player.Character,
		T0 = os.clock(),
		Dur = duration,
		Dead = false,
		Stage = {},
		Pulse = {},
		Conns = {},
		Events = {},
		LastBeat = -1,
		Undo = {},
	}
	runs[model] = run
	KaiFx.Play(model, "Awaken", 1, 0.05)
	table.insert(run.Undo, function()
		KaiFx.Stop(model, "Awaken", 0.3)
	end)
	startMusic(model, root)
	if run.IsLocal then
		-- muffled battlefield: a global EQ on SoundService, removed on every exit path
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain, eq.MidGain, eq.LowGain = -30, -8, 0
		eq.Parent = SoundService
		table.insert(run.Undo, function()
			TweenService:Create(eq, TweenInfo.new(0.4), { HighGain = 0, MidGain = 0 }):Play()
			Debris:AddItem(eq, 0.5)
		end)
		-- camera
		local cam = Workspace.CurrentCamera
		if cam then
			run.Cam = {
				Type = cam.CameraType,
				CF = cam.CFrame,
				Fov = cam.FieldOfView,
				Subject = cam.CameraSubject,
			}
			cam.CameraType = Enum.CameraType.Scriptable
			table.insert(run.Undo, function()
				local c = Workspace.CurrentCamera
				if c then
					c.CameraType = Enum.CameraType.Custom
					c.CameraSubject = hum
					c.FieldOfView = if run.Cam then run.Cam.Fov else 70
				end
			end)
		end
		-- colour grade (local to this client only)
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "KaiGrade"
		cc.Parent = Lighting
		table.insert(run.Undo, function()
			TweenService:Create(
				cc,
				TweenInfo.new(0.5),
				{ TintColor = Color3.new(1, 1, 1), Saturation = 0, Contrast = 0 }
			):Play()
			Debris:AddItem(cc, 0.6)
		end)
		run.Events[#run.Events + 1] = {
			T = CFG.Phases[1],
			Done = false,
			Fn = function()
				TweenService:Create(cc, TweenInfo.new(0.6), {
					TintColor = Color3.fromRGB(205, 170, 255),
					Saturation = 0.25,
					Contrast = 0.08,
				}):Play()
				TweenService:Create(eq, TweenInfo.new(0.6), { HighGain = -12 }):Play()
			end,
		}
		run.Events[#run.Events + 1] = {
			T = CFG.PopTime,
			Done = false,
			Fn = function()
				TweenService:Create(eq, TweenInfo.new(0.25), { HighGain = 0, MidGain = 0 }):Play()
			end,
		}
	end
	-- phase 2: stage + accessories
	run.Events[#run.Events + 1] = {
		T = CFG.Phases[1],
		Done = false,
		Fn = function()
			buildStage(run)
			dressLook(model)
			KaiFx.Burst(root.Position + Vector3.new(0, 3, 0), GOLD, 20, 18, 0.6, 0.7)
			KaiFx.Sound("ArmorUp", root, 0.8, 1.4, 2)
		end,
	}
	-- beat drop
	run.Events[#run.Events + 1] = {
		T = CFG.PopTime,
		Done = false,
		Fn = function()
			local fy = floorY(root)
			local pos = Vector3.new(root.Position.X, fy, root.Position.Z)
			KaiFx.Ring(pos, 26, PURPLE, 0.6, 0.05, 0.5)
			KaiFx.Ring(pos, 34, BLUE, 0.8, 0.05, 0.4)
			KaiFx.Ring(pos, CFG.BlastRadius, GOLD, 1.0, 0.05, 0.3)
			KaiFx.Burst(pos + Vector3.new(0, 3, 0), Color3.new(1, 1, 1), 40, 50, 0.9, 1.0) -- diamond glitter
			KaiFx.Burst(pos + Vector3.new(0, 3, 0), PINK, 24, 36, 0.8, 0.9)
			if run.Floor and run.Floor.Parent then
				run.Floor.Color = GOLD
				run.Floor.Transparency = 0.15 -- the ground lights up
				TweenService:Create(run.Floor, TweenInfo.new(0.9), { Transparency = 0.8 }):Play()
			end
			KaiFx.Sound("BassDrop", root, 1.2, 1, 3)
			KaiFx.Shake(pos, 3.2, 120)
			DebrisPool.Dust(pos, 5, 18, Color3.fromRGB(190, 170, 230))
			if run.IsLocal then
				KaiFx.Flash(GOLD, 0.25, 0.25)
				ImpactFrame.FovPunch(10, 0.4)
				showTitle()
			end
		end,
	}
	-- beat-synced loop: camera, stage pulse, build-up thumps (synthetic when no music is licensed)
	table.insert(
		run.Conns,
		RunService.RenderStepped:Connect(function()
			local t = os.clock() - run.T0
			if run.Dead then
				return
			end
			if
				t > run.Dur + 0.2
				or t > run.Dur + 2
				or hum.Health <= 0
				or model:GetAttribute("Alive") == false
				or model.Parent == nil
			then
				return endRun(run, "done")
			end
			for _, e in run.Events do
				if not e.Done and t >= e.T then
					e.Done = true
					local ok, err = pcall(e.Fn)
					if not ok then
						warn("[KaiAwakening]", err)
					end
				end
			end
			local bi = math.floor(t / BEAT)
			if bi ~= run.LastBeat and t >= CFG.Phases[1] then
				run.LastBeat = bi
				beatPulse(run, bi)
				if t < CFG.PopTime - 0.2 and bi % 2 == 0 then
					KaiFx.Sound("DanceStep", root, 0.5, 0.8, 1)
				end
			elseif bi ~= run.LastBeat and t < CFG.Phases[1] then
				run.LastBeat = bi
				if run.IsLocal then
					KaiFx.Sound("AwakenBuild", root, 0.3 + 0.2 * (t / CFG.Phases[1]), 0.8, 1) -- distant rhythmic beat
				end
			end
			if run.IsLocal and run.Cam then
				local cam = Workspace.CurrentCamera
				if cam then
					local idx, u = shotIndex(t)
					local cf, fov = shotCF(run, idx, math.clamp(u, 0, 1))
					cam.CFrame = cf
					cam.FieldOfView = fov
				end
			end
		end)
	)
	-- watchdog: whatever else goes wrong, the camera and audio come back
	task.delay(duration + 2.5, function()
		if not run.Dead then
			endRun(run, "watchdog")
		end
	end)
end

-- ───────────── wiring ─────────────
local function isKai(model: Instance): boolean
	return model:IsA("Model") and model:GetAttribute("StreamerId") == "kai_cenat"
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Awaken" then
		local model, duration = ...
		if typeof(model) == "Instance" and isKai(model) then
			startRun(
				model :: Model,
				if type(duration) == "number" then duration else CFG.TransformTime
			)
		end
	elseif kind == "AwakenEnd" then
		local model = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			local r = runs[model]
			if r then
				endRun(r, "end")
			end
			undress(model)
			stopMusic(model)
		end
	end
end)

local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function check()
		local awakened = model:GetAttribute("Awakened") == true
		if isKai(model) and awakened then
			local root = model:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				dressLook(model :: Model) -- late joiners / streamed-in Kais also see the awakened look
				startMusic(model :: Model, root)
			end
		else
			local r = runs[model]
			if r then
				endRun(r, "attr")
			end
			undress(model)
			stopMusic(model)
		end
	end
	model:GetAttributeChangedSignal("Awakened"):Connect(check)
	model:GetAttributeChangedSignal("Alive"):Connect(function()
		if model:GetAttribute("Alive") == false then
			local r = runs[model]
			if r then
				endRun(r, "dead")
			end
			undress(model)
			stopMusic(model)
		end
	end)
	model:GetAttributeChangedSignal("StreamerId"):Connect(check)
	task.defer(check)
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, m in CollectionService:GetTagged("CombatEntity") do
	watch(m)
end
