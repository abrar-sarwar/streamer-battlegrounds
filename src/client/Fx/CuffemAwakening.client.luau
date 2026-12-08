--!strict
-- I WANNA BE A MONSTER!: Cuffem's awakening (8 s). Client presentation only; the server owns the transformation
-- protection, the monster-release shove (Config.Ultimate.BlastRadius at PopTime) and the awakened clock.
--   0.0-1.5 look at hands (camera close on hands/face, ambience muffled, low rumble)
--   1.5-3.0 "I WANNA BE A MONSTER!" (twitching, green glow around the hands)
--   3.0-5.0 transformation (hands > arms > shoulders > back/shell > face), camera orbits to reveal the shell
--   5.0-6.5 "I'M A MONSTER!" (ground punches, cracks)   6.5-8.0 rise + roar, shockwave, title.
-- Everyone within NEAR studs sees the body transformation, the ground impacts and the final shockwave. ONLY the
-- activating player gets the scripted camera, the muffled audio and the title card; every one of those is restored on
-- every exit path (finish, AwakenEnd, death/respawn, character switch, error) plus a watchdog.
-- Voice and audio are OPTIONAL registry hooks (CuffemAudio); the cinematic's timing never depends on any audio asset.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Audio =
	require(Shared:WaitForChild("Cosmetics"):WaitForChild("CuffemAudio") :: ModuleScript) :: any
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local Lib = script.Parent:WaitForChild("Lib")
local CuffemFx = require(Lib:WaitForChild("CuffemFx") :: ModuleScript) :: any
local Look = require(Lib:WaitForChild("CuffemLook") :: ModuleScript) :: any
local DebrisPool = require(Lib:WaitForChild("DebrisPool") :: ModuleScript) :: any
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("cuffem")

local player = Players.LocalPlayer
local CFG = Config.Cuffem.Awakening
local NEAR = 150
local GREEN, YELLOW = CuffemFx.GREEN, CuffemFx.YELLOW
local crackGroup = DebrisPool.NewGroup(24)
local rng = Random.new()

type Run = {
	Model: Model,
	Root: BasePart,
	Hum: Humanoid,
	IsLocal: boolean,
	T0: number,
	Dur: number,
	Dead: boolean,
	Conns: { RBXScriptConnection },
	Undo: { () -> () },
	Fired: { [string]: boolean },
}
local runs: { [Model]: Run } = setmetatable({}, { __mode = "k" }) :: any

local function seg(t: number, a: number, b: number): number
	return math.clamp((t - a) / math.max(b - a, 1e-3), 0, 1)
end
local function ease(x: number): number
	return x * x * (3 - 2 * x)
end

local function cleanup(run: Run)
	if run.Dead then
		return
	end
	run.Dead = true
	runs[run.Model] = nil
	for _, c in run.Conns do
		c:Disconnect()
	end
	for i = #run.Undo, 1, -1 do
		pcall(run.Undo[i])
	end
	local model = run.Model
	if model.Parent then
		Look.Glow(model, false)
		-- progress re-derives from the authoritative CuffemForm. The server flips it to "Monster" a beat after the
		-- cinematic ends, so a normally finished run waits for it instead of flickering back to normal.
		if run.Fired.release and model:GetAttribute("CuffemForm") ~= "Monster" then
			task.delay(0.6, function()
				if model.Parent and not runs[model] then
					Look.Lock(model, false)
				end
			end)
		else
			Look.Lock(model, false)
		end
	end
end

local function sound(name: string, model: Model, vol: number?, pitch: number?)
	local r = CuffemFx.Root(model)
	if r then
		CuffemFx.Sound(name, r, vol, pitch, 6)
	end
end

-- ───────────── local-player only: camera / muffle / title ─────────────
local function startLocal(run: Run)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local saved = {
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
			c.CameraSubject = run.Hum
			c.FieldOfView = saved.Fov
		end
	end)

	-- muffled battlefield audio (local only)
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Name = "CuffemMuffle"
	eq.HighGain = 0
	eq.MidGain = 0
	eq.Parent = SoundService
	TweenService:Create(eq, TweenInfo.new(0.5), { HighGain = -22, MidGain = -6 }):Play()
	table.insert(run.Undo, function()
		eq:Destroy()
	end)

	local reduced = CuffemFx.ReducedMotion()
	local orbitStart = nil :: number?
	table.insert(
		run.Conns,
		RunService.RenderStepped:Connect(function()
			if run.Dead or not run.Root.Parent then
				return
			end
			local t = os.clock() - run.T0
			local rf = run.Root.CFrame
			local head = rf.Position + Vector3.new(0, 1.6, 0)
			local pos, target, fov
			if t < 1.5 then -- hands and face, closing in
				local k = ease(seg(t, 0, 1.5))
				pos = (rf * CFrame.new(0.6, 1.2 - 0.5 * k, -(6.6 - 2.6 * k))).Position
				target = rf.Position + rf.LookVector * 0.6 + Vector3.new(0, 0.9, 0)
				fov = 62 - 10 * k
			elseif t < 3.0 then -- face
				local k = ease(seg(t, 1.5, 3.0))
				pos = (rf * CFrame.new(0.3, 2.6, -(4.0 - 0.9 * k))).Position
				target = head + Vector3.new(0, 0.2, 0)
				fov = 52 - 8 * k
			elseif t < 5.0 then -- orbit: reveal the shell
				orbitStart = orbitStart or t
				local k = ease(seg(t, 3.0, 5.0))
				local ang = math.rad(160) * (if reduced then 0.3 * k else k)
				local rad = 8.5 - 1.5 * k
				local off = rf:VectorToWorldSpace(
					Vector3.new(math.sin(ang) * rad, 2.2 + 0.6 * k, -math.cos(ang) * rad)
				)
				pos = rf.Position + off
				target = rf.Position + Vector3.new(0, 1.4, 0)
				fov = 58
			elseif t < 6.5 then -- monster face, then down at the ground punches
				local k = ease(seg(t, 5.0, 6.5))
				local backSide = rf:VectorToWorldSpace(Vector3.new(0, 1.8 - 1.0 * k, 5.5 - 0.5 * k)) -- behind: sees shell
				local frontSide = rf:VectorToWorldSpace(Vector3.new(2.2, 1.8, -5.4))
				pos = rf.Position + (if t < 5.5 then frontSide else backSide + Vector3.new(0, 0, 0))
				target = if t < 5.5 then head else rf.Position + Vector3.new(0, -0.6, 0)
				fov = 48
			else -- rise, roar, pull back
				local k = ease(seg(t, 6.5, 8.0))
				pos = (rf * CFrame.new(3.5 * k, 2.6 + 1.2 * k, -(7 + 5 * k))).Position
				target = rf.Position + Vector3.new(0, 1.8, 0)
				fov = 60 + (if reduced then 0 else 10 * math.max(0, 1 - math.abs(t - 6.9) * 4))
			end
			local c = Workspace.CurrentCamera
			if c then
				c.CFrame = CFrame.lookAt(pos, target)
				c.FieldOfView = fov
			end
		end)
	)
end

local function title(run: Run)
	local gui = Instance.new("ScreenGui")
	gui.Name = "CuffemTitle"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.Parent = player:WaitForChild("PlayerGui")
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, 0.22)
	l.Size = UDim2.fromScale(0.8, 0.14)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.Text = Audio.Display.AwakenTitle
	l.TextScaled = true
	l.TextColor3 = GREEN
	l.TextStrokeColor3 = Color3.fromRGB(10, 40, 12)
	l.TextStrokeTransparency = 0
	l.TextTransparency = 1
	l.Parent = gui
	TweenService:Create(l, TweenInfo.new(0.15), { TextTransparency = 0 }):Play()
	task.delay(1.1, function()
		TweenService
			:Create(l, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 })
			:Play()
	end)
	Debris:AddItem(gui, 1.8)
	table.insert(run.Undo, function()
		gui:Destroy()
	end)
end

-- ───────────── world effects (everyone nearby) ─────────────
local function groundPunch(run: Run)
	local r = run.Root
	local p = r.Position + r.CFrame.LookVector * 2.8 - Vector3.new(0, 2.9, 0)
	CuffemFx.Ring(p, 6, YELLOW, 0.4, 0.1, 0.3)
	DebrisPool.Dust(p, 0.8, 8, Color3.fromRGB(170, 160, 140))
	DebrisPool.Crack(crackGroup, {
		Origin = p,
		Angle = rng:NextNumber(0, math.pi * 2),
		Length = rng:NextNumber(4, 8),
		Speed = 30,
		Width = 0.4,
		Life = 3,
	})
	CuffemFx.Shake(p, 0.5, 50)
	sound("GroundPunch", run.Model, 0.9, 0.9 + 0.1 * rng:NextNumber())
end

local function release(run: Run)
	local r = run.Root
	local ground = r.Position - Vector3.new(0, 2.9, 0)
	CuffemFx.Ring(ground, CFG.BlastRadius, GREEN, 0.9, 0.05, 0.6) -- the large green shockwave
	CuffemFx.Ring(ground, CFG.BlastRadius * 0.6, YELLOW, 0.6, 0.05, 0.4)
	DebrisPool.Disc(ground, 9, 0.35, 5, Color3.fromRGB(34, 40, 30))
	for i = 1, 9 do -- ground cracks radiating out
		DebrisPool.Crack(crackGroup, {
			Origin = ground,
			Angle = (i / 9) * math.pi * 2 + rng:NextNumber(-0.2, 0.2),
			Length = rng:NextNumber(10, 22),
			Speed = 55,
			Width = 0.55,
			Life = 5,
		})
	end
	DebrisPool.Dust(ground, 2.4, 22, Color3.fromRGB(150, 150, 120))
	for _ = 1, 5 do -- controlled debris: a handful of pooled rocks, never physics objects
		DebrisPool.Rock(crackGroup, {
			Start = ground,
			Delta = Vector3.new(rng:NextNumber(-14, 14), 0, rng:NextNumber(-14, 14)),
			Peak = rng:NextNumber(6, 12),
			Dur = rng:NextNumber(0.8, 1.2),
			Size = rng:NextNumber(1.2, 2.4),
			Rest = 1.5,
		})
	end
	CuffemFx.Burst(r.Position, GREEN, 28, 40, 1.0, 0.8)
	CuffemFx.Shake(ground, 1.1, 90)
	sound("Roar", run.Model, 1.0, 0.9)
	sound("BassHuge", run.Model, 0.9, 0.8)
	sound("VoiceWannaBeMonster", run.Model, 1.0)
	if run.IsLocal then
		ImpactFrame.Hit(1.4, run.Model)
		if not CuffemFx.ReducedFlash() then
			CuffemFx.Flash(GREEN, 0.28, 0.35)
		end
		title(run)
	end
end

-- ───────────── the run ─────────────
local function startRun(model: Model, dur: number)
	local old = runs[model]
	if old then
		cleanup(old)
	end
	local root = CuffemFx.Root(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	if
		(
			root.Position
			- (Workspace.CurrentCamera and Workspace.CurrentCamera.CFrame.Position or root.Position)
		).Magnitude > NEAR
	then
		-- far away: no cinematic, but the form still follows the replicated CuffemForm attribute
		return
	end
	local run: Run = {
		Model = model,
		Root = root,
		Hum = hum,
		IsLocal = model == player.Character,
		T0 = os.clock(),
		Dur = dur,
		Dead = false,
		Conns = {},
		Undo = {},
		Fired = {},
	}
	runs[model] = run
	Look.Lock(model, true)
	Look.Set(model, 0)
	CuffemFx.Play(model, "Awaken", 8.0 / math.max(dur, 1), 0.1)
	sound("TransformBuild", model, 0.6, 0.8)
	if run.IsLocal then
		startLocal(run)
	end

	local scale = math.max(dur, 1) / 8.0
	local function at(t: number, key: string, fn: () -> ())
		task.delay(t * scale, function()
			if not run.Dead and not run.Fired[key] then
				run.Fired[key] = true
				fn()
			end
		end)
	end
	at(1.5, "glow", function()
		Look.Glow(model, true)
		sound("VoiceWannaBeMonster", model, 0.8, 0.9)
	end)
	at(3.0, "build", function()
		sound("Breath", model, 0.5)
	end)
	at(4.2, "shell", function()
		sound("ShellCrack", model, 0.9)
		CuffemFx.Burst(run.Root.Position + Vector3.new(0, 1, 2), YELLOW, 14, 14, 0.7, 0.5)
		CuffemFx.Shake(run.Root.Position, 0.4, 40)
	end)
	for i, t in { 5.4, 5.65, 5.9, 6.15 } do
		at(t, "punch" .. i, function()
			groundPunch(run)
		end)
	end
	at(6.9, "release", function()
		Look.Glow(model, false)
		release(run)
	end)
	at(8.0, "done", function()
		cleanup(run)
	end)

	-- progress driver: nothing changes until 3.0 s, then the staged build to 1.0 at 5.0 s
	table.insert(
		run.Conns,
		RunService.Heartbeat:Connect(function()
			if run.Dead then
				return
			end
			local t = (os.clock() - run.T0) / scale
			Look.Set(model, ease(seg(t, 3.0, 5.0)))
			if not model.Parent or hum.Health <= 0 then
				cleanup(run)
			end
		end)
	)
	-- watchdog: whatever happens, everything is restored shortly after the cinematic should have ended
	task.delay(dur + 2.0, function()
		if not run.Dead then
			cleanup(run)
		end
	end)
	-- the character left the cinematic early (death, character switch)
	table.insert(
		run.Conns,
		model:GetAttributeChangedSignal("StreamerId"):Connect(function()
			if model:GetAttribute("StreamerId") ~= "cuffem" then
				cleanup(run)
			end
		end)
	)
	table.insert(
		run.Conns,
		model:GetAttributeChangedSignal("Alive"):Connect(function()
			if model:GetAttribute("Alive") == false then
				cleanup(run)
			end
		end)
	)
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Awaken" then
		local model, duration = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and model:GetAttribute("StreamerId") == "cuffem"
		then
			local ok, err = pcall(
				startRun,
				model,
				if type(duration) == "number" then duration else CFG.TransformTime
			)
			if not ok then
				warn("[CuffemAwakening]", err)
			end
		end
	elseif kind == "AwakenEnd" then
		local model = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			local run = runs[model]
			if run then
				cleanup(run)
			end
			if model:GetAttribute("StreamerId") == "cuffem" then
				Look.Glow(model, false)
			end
		end
	end
end)

-- the local character was removed or respawned mid-cinematic: hand the camera back immediately
player.CharacterRemoving:Connect(function(ch)
	local run = runs[ch]
	if run then
		cleanup(run)
	end
end)
