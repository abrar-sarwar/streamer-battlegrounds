--!strict
-- Joe awakening: "THE KEEPER OF THE KEYS" (about 8.5 s, Config.Joe.Awakening.Phases). Client presentation only.
-- Fx "Awaken"(model, duration) / "AwakenEnd"(model) for StreamerId "joe". Everyone near sees body, key, portals and
-- shockwave; only the activating player gets the camera, overlay, muffle, ship vision and title.
-- Also owns Fx "AwakenReserve"(model, window) / "AwakenReserveEnd"(model) for BOTH characters: it must look like the
-- start of an ordinary awakening and never hint at anything else.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared:WaitForChild("Animation"):WaitForChild("Clips") :: ModuleScript) :: any
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Lib = script.Parent:WaitForChild("Lib")
local Keys = require(Lib:WaitForChild("JoeKeys") :: ModuleScript) :: any
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("joe")
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local rng = Random.new()

local CFG = Config.Joe.Awakening
local PH: { number } = CFG.Phases -- {2, 3, 5, 7, 8.5}
local POP: number = CFG.PopTime
local NEAR = 150
local RGB = Color3.fromRGB
local V3 = Vector3.new
local DARK_RED = RGB(120, 8, 18)

local ShipScene: any = nil
task.spawn(function()
	local ok, mod = pcall(function()
		return require(Lib:WaitForChild("ShipScene", 10) :: ModuleScript) :: any
	end)
	if ok then
		ShipScene = mod
	end
end)

local function seg(t: number, a: number, b: number): number
	return math.clamp((t - a) / (b - a), 0, 1)
end
local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function reducedFlashing(): boolean
	return Config.CaseOh.ReducedFlashing == true or player:GetAttribute("ReducedFlashing") == true
end
local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end

local function mk(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function fxPart(parent: Instance, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	return mk("Part", {
		Size = size,
		Color = color,
		Material = Enum.Material.Neon,
		Shape = shape or Enum.PartType.Block,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, parent)
end

local function rootOf(model: Model): BasePart?
	local r = model:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function playClip(run: any, name: string)
	pcall(function()
		local streamer = run.Model:GetAttribute("StreamerId")
		local full = Clips.ForStreamer(streamer, name)
		local id = full == streamer .. "_" .. name and Clips.GetId(full)
		local hum = run.Model:FindFirstChildOfClass("Humanoid")
		if not id or not hum then
			return
		end
		local animator = hum:FindFirstChildOfClass("Animator") or mk("Animator", {}, hum)
		local anim = mk("Animation", { AnimationId = id })
		local track = animator:LoadAnimation(anim)
		local def = Clips.Defs[full]
		track.Priority = (def and def.Priority) or Enum.AnimationPriority.Action4
		track.Looped = def ~= nil and def.Looped == true
		for _, old in run.Tracks do
			old:Stop(0.15)
		end
		table.insert(run.Tracks, track)
		track:Play(0.15)
	end)
end

-- ───────────── reservation anticipation (both characters) ─────────────
local reserves: { [Model]: any } = {}

local function endReserve(model: Model)
	local r = reserves[model]
	if not r then
		return
	end
	reserves[model] = nil
	for _, c in r.Cleanups do
		pcall(c)
	end
	for _, tr in r.Tracks do
		pcall(tr.Stop, tr, 0.2)
	end
end

local function startReserve(model: Model, window: number)
	endReserve(model)
	local root = rootOf(model)
	if not root then
		return
	end
	local isLocal = model == player.Character
	local r: any = { Model = model, Tracks = {}, Cleanups = {} }
	reserves[model] = r
	local light = mk("PointLight", { Color = RGB(255, 40, 30), Range = 12, Brightness = 0 }, root)
	TweenService:Create(light, TweenInfo.new(1.2), { Brightness = 2 }):Play()
	table.insert(r.Cleanups, function()
		light:Destroy()
	end)
	playClip(r, if model:GetAttribute("StreamerId") == "joe" then "AwakenSmile" else "AwakenStill")
	if isLocal then
		local cc = mk("ColorCorrectionEffect", { Name = "AwakenReserveCC" }, Lighting)
		local eq = mk(
			"EqualizerSoundEffect",
			{ Name = "AwakenReserveEQ", LowGain = 0, MidGain = 0, HighGain = 0 },
			SoundService
		)
		TweenService:Create(cc, TweenInfo.new(0.8), { Saturation = -0.35, Brightness = -0.05 })
			:Play()
		TweenService:Create(eq, TweenInfo.new(0.5), { MidGain = -16, HighGain = -35 }):Play()
		local cam = Workspace.CurrentCamera
		local fov = cam and cam.FieldOfView
		if cam and fov and cam.CameraType == Enum.CameraType.Custom then
			TweenService:Create(cam, TweenInfo.new(1), { FieldOfView = fov - 10 }):Play()
			table.insert(r.Cleanups, function()
				TweenService:Create(cam, TweenInfo.new(0.1), { FieldOfView = fov }):Play()
				cam.FieldOfView = fov
			end)
		end
		table.insert(r.Cleanups, function()
			cc:Destroy()
			eq:Destroy()
		end)
	end
	task.delay(window + 1.5, function()
		if reserves[model] == r then
			endReserve(model)
		end
	end)
end

-- ───────────── awakening run ─────────────
local runs: { [Model]: any } = {}

local function releaseCamera(run: any)
	if not run.CamOwned then
		return
	end
	run.CamOwned = false
	local cam = Workspace.CurrentCamera
	if cam then
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		cam.CameraType = Enum.CameraType.Custom
		if hum then
			cam.CameraSubject = hum
		end
		cam.FieldOfView = run.SavedFov
	end
	player:SetAttribute("CinematicCamera", false)
end

local function dropShip(run: any)
	if run.Ship then
		pcall(run.Ship.Destroy, run.Ship)
		run.Ship = nil
	end
end

local function cleanupRun(run: any)
	if run.Dead then
		return
	end
	run.Dead = true
	if runs[run.Model] == run then
		runs[run.Model] = nil
	end
	releaseCamera(run)
	dropShip(run)
	for _, c in run.Conns do
		c:Disconnect()
	end
	for _, tr in run.Tracks do
		pcall(tr.Stop, tr, 0.25)
	end
	Keys.Release(run.Key)
	for _, k in run.Orbit do
		Keys.Release(k.Model)
	end
	for _, name in { "Gui", "CC", "EQ", "Folder" } do
		if run[name] then
			run[name]:Destroy()
		end
	end
end

local function buildOverlay(run: any)
	local gui = mk("ScreenGui", {
		Name = "JoeAwakening",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 700,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
	run.Gui = gui
	run.Black = mk("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, gui)
	run.Noise = {}
	for _ = 1, 24 do
		table.insert(
			run.Noise,
			mk("Frame", { BorderSizePixel = 0, Visible = false, ZIndex = 2 }, gui)
		)
	end
	run.Title = mk("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.78, 0.09),
		BackgroundTransparency = 1,
		Font = Enum.Font.Michroma,
		Text = "THE KEEPER OF THE KEYS",
		TextScaled = true,
		TextColor3 = RGB(232, 225, 215),
		TextTransparency = 1,
		ZIndex = 5,
	}, gui)
	run.Stroke = mk("UIStroke", { Color = DARK_RED, Thickness = 2, Transparency = 1 }, run.Title)
	run.CC = mk("ColorCorrectionEffect", { Name = "JoeAwakeningCC" }, Lighting)
	run.EQ = mk(
		"EqualizerSoundEffect",
		{ Name = "JoeAwakeningEQ", LowGain = 0, MidGain = 0, HighGain = 0 },
		SoundService
	)
end

local function portals(run: any)
	local root: BasePart = run.Root
	for i = 1, 5 do
		local a = math.rad(-72 + (i - 1) * 36)
		local pos = (root.CFrame * CFrame.new(math.sin(a) * 8, 1.5 + math.cos(a) * 3, 5)).Position
		local ring = fxPart(run.Folder, V3(0.15, 0.2, 0.2), DARK_RED, Enum.PartType.Cylinder)
		ring.CFrame = CFrame.lookAt(pos, root.Position) * CFrame.Angles(0, math.pi / 2, 0)
		ring.Transparency = 0.15
		local hole = fxPart(run.Folder, V3(0.2, 0.2, 0.2), RGB(5, 0, 2), Enum.PartType.Cylinder)
		hole.Material = Enum.Material.SmoothPlastic
		hole.CFrame = ring.CFrame
		local info = TweenInfo.new(0.5, Enum.EasingStyle.Back)
		TweenService:Create(ring, info, { Size = V3(0.15, 4.2, 4.2) }):Play()
		TweenService:Create(hole, info, { Size = V3(0.22, 3.4, 3.4) }):Play()
		for j = 1, 3 do
			table.insert(run.Orbit, {
				Model = Keys.Get(1, run.Folder),
				From = pos,
				Born = os.clock() + (j - 1) * 0.25,
				Angle = (i * 3 + j) / 15 * math.pi * 2,
				Height = (j - 2) * 1.2,
			})
		end
	end
	Keys.Sound("KeyRattle", root.Position)
end

local function shockwave(run: any)
	local root: BasePart = run.Root
	local radius = (CFG.BlastRadius or 30) :: number
	for i, color in { RGB(15, 0, 4), DARK_RED } do
		local dome = fxPart(run.Folder, V3(2, 2, 2), color, Enum.PartType.Ball)
		dome.Position = root.Position
		dome.Transparency = 0.35
		TweenService:Create(
			dome,
			TweenInfo.new(0.5 + i * 0.12, Enum.EasingStyle.Quad),
			{ Size = Vector3.one * radius * (1.6 - i * 0.2), Transparency = 1 }
		):Play()
		Debris:AddItem(dome, 1)
	end
	Keys.Sound("Boom", root.Position)
	local char = player.Character
	local mine = char and rootOf(char)
	if mine and not reducedShake() then
		local d = (mine.Position - root.Position).Magnitude
		if d < 70 then
			ImpactFrame.Shake(4 * (1 - d / 70))
		end
	end
end

local function cameraStep(run: any, t: number, dt: number)
	local cam = Workspace.CurrentCamera
	if not cam or not run.CamOwned then
		return
	end
	local root: BasePart = run.Root
	local head = run.Model:FindFirstChild("Head")
	local focus = if head then head.Position else root.Position + V3(0, 1.5, 0)
	local look = root.CFrame.LookVector
	local right = root.CFrame.RightVector
	local cf: CFrame
	local fov = 60
	local inShip = t >= PH[2] + 0.4 and t < PH[3]
	if inShip and run.Ship then
		local name = if t < 3.9 then "Corridor" elseif t < 4.5 then "Joe" else "Door"
		local ok = pcall(function()
			local c, f = run.Ship:Shot(name)
			run.Ship:Step(dt)
			cf, fov = c, f
		end)
		if not ok then
			dropShip(run)
		end
	end
	run.Black.BackgroundTransparency = 1
	if inShip and not run.Ship then
		run.Black.BackgroundTransparency = 0
	end
	if not (inShip and run.Ship) then
		if t < PH[1] then
			local u = smooth(t / PH[1])
			cf = CFrame.lookAt(focus + look * (9 - 4.5 * u) + right * (2 * (1 - u)), focus)
			fov = 60 - 8 * u
		elseif t < PH[2] + 0.4 then
			local at = if run.Key then run.Key:GetPivot().Position else focus
			cf = CFrame.lookAt(at + look * 4 + right * 2 + V3(0, 1, 0), at)
		else
			local u = smooth(seg(t, PH[3], PH[4]))
			cf = CFrame.lookAt(focus + look * (12 - 7 * u) + V3(0, 2 - 2 * u, 0), focus)
			if t >= POP then
				local e = smooth(seg(t, POP, PH[5]))
				cf = CFrame.lookAt(focus + look * (6 + 12 * e) + V3(0, 4 * e, 0), focus)
				fov = 70
			end
		end
	end
	if not reducedShake() and t >= POP then
		local amp = 0.6 * math.exp(-(t - POP) * 5)
		cf *= CFrame.new(math.noise(t * 30, 1) * amp, math.noise(t * 27, 4) * amp, 0)
	end
	cam.CFrame = cf
	cam.FieldOfView = fov

	-- static around the vision cut
	local level = if t >= PH[2] and t < PH[2] + 0.45 then 1 elseif inShip then 0.2 else 0
	if reducedFlashing() then
		level *= 0.3
	end
	for i, f in run.Noise do
		f.Visible = i <= level * #run.Noise
		if f.Visible and (not reducedFlashing() or rng:NextNumber() < 0.1) then
			f.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber())
			f.Size = UDim2.fromScale(rng:NextNumber(0.05, 0.5), rng:NextNumber(0.002, 0.015))
			f.BackgroundTransparency = rng:NextNumber(0.3, 0.75)
		end
	end
	if t >= POP - 0.3 and t < POP then
		run.Black.BackgroundTransparency = 0 -- the black cut before the shockwave
	end
	local muffle = if t < PH[1] then seg(t, 0, 0.4) elseif t < POP then 0.6 else 0
	run.EQ.MidGain = -18 * muffle
	run.EQ.HighGain = -38 * muffle
	local out = seg(t, PH[5] - 0.2, PH[5] + 0.5)
	run.CC.Saturation = -0.5 * (1 - out)
	run.CC.TintColor = RGB(255, 210, 215):Lerp(Color3.new(1, 1, 1), out)
	local alpha = smooth(seg(t, POP + 0.05, POP + 0.35)) * (1 - smooth(out))
	run.Title.TextTransparency = 1 - alpha
	run.Stroke.Transparency = 1 - alpha
end

local function step(run: any)
	local t = os.clock() - run.T0
	local root: BasePart = run.Root
	if not root.Parent or t > run.Duration + 0.8 then
		cleanupRun(run)
		return
	end
	local function once(name: string, at: number, fn: () -> ())
		if t >= at and not run.Did[name] then
			run.Did[name] = true
			fn()
		end
	end
	local hand = run.Model:FindFirstChild("RightHand")
	once("smile", 0, function()
		playClip(run, "AwakenSmile")
	end)
	once("drop", PH[1], function()
		playClip(run, "AwakenDropKey")
		run.Key = Keys.Get(1.2, run.Folder)
		run.DropFrom = if hand then hand.Position else root.Position
	end)
	once("dropSound", PH[2] - 0.1, function()
		Keys.Sound("KeyDrop", root.Position)
		Keys.Sound("Static", nil, if run.IsLocal then 1 else 0)
	end)
	once("ship", PH[2] + 0.1, function()
		if run.IsLocal and ShipScene then
			local ok, scene = pcall(ShipScene.Create, {})
			if ok then
				run.Ship = scene
			else
				warn("[JoeAwakening] ship", scene)
			end
		end
	end)
	once("back", PH[3], function()
		dropShip(run)
		Keys.Release(run.Key)
		run.Key = nil
		playClip(run, "AwakenRaise")
		portals(run)
	end)
	once("grab", PH[4], function()
		playClip(run, "AwakenLock")
		run.Key = Keys.Get(1.4, run.Folder)
	end)
	once("lock", PH[4] + 0.45, function()
		Keys.Sound("Lock", if run.IsLocal then nil else root.Position, 1.2)
	end)
	once("pop", POP, function()
		shockwave(run)
	end)
	once("release", run.Duration, function()
		releaseCamera(run)
	end)

	if run.Key then
		if t < PH[3] then
			local u = seg(t, PH[1], PH[2] - 0.1)
			local floor = root.Position.Y - 2.8
			local from: Vector3 = run.DropFrom
			local pos = V3(from.X, from.Y + (floor - from.Y) * u * u, from.Z)
			run.Key:PivotTo(CFrame.new(pos) * CFrame.Angles(u * 7, u * 3, 0))
		elseif hand then
			local turn = smooth(seg(t, PH[4] + 0.25, PH[4] + 0.5)) * math.pi / 2
			run.Key:PivotTo(
				CFrame.lookAt(
					hand.Position + root.CFrame.LookVector * 0.8,
					hand.Position + root.CFrame.LookVector * 5
				) * CFrame.Angles(0, 0, turn)
			)
		end
	end
	local now = os.clock()
	for _, k in run.Orbit do
		local u = smooth((now - k.Born) / 0.8)
		local a = k.Angle + now * 1.4
		local target = root.Position + V3(math.cos(a) * 5, k.Height, math.sin(a) * 5)
		local pos = (k.From :: Vector3):Lerp(target, u)
		k.Model:PivotTo(CFrame.lookAt(pos, root.Position))
	end
end

local function startRun(model: Model, durationArg: unknown)
	local root = rootOf(model)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 then
		return
	end
	local isLocal = model == player.Character
	local cam = Workspace.CurrentCamera
	if not isLocal and cam and (cam.CFrame.Position - root.Position).Magnitude > NEAR then
		return
	end
	if runs[model] then
		cleanupRun(runs[model])
	end
	local run: any = {
		Model = model,
		Root = root,
		IsLocal = isLocal,
		T0 = os.clock(),
		Duration = if type(durationArg) == "number" and durationArg > 1
			then durationArg
			else CFG.TransformTime,
		Folder = mk("Folder", { Name = "JoeAwakenFx" }, Workspace),
		Tracks = {},
		Orbit = {},
		Conns = {},
		Did = {},
		Dead = false,
	}
	runs[model] = run
	table.insert(
		run.Conns,
		hum.Died:Connect(function()
			cleanupRun(run)
		end)
	)
	table.insert(
		run.Conns,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				cleanupRun(run)
			end
		end)
	)
	if isLocal and cam then
		buildOverlay(run)
		run.SavedFov = if cam.FieldOfView >= 50 and cam.FieldOfView <= 90
			then cam.FieldOfView
			else 70
		player:SetAttribute("CinematicCamera", true)
		cam.CameraType = Enum.CameraType.Scriptable
		run.CamOwned = true
	end
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	local a, b = ...
	if kind == "Incident" then
		-- a = stage, b = caseoh model: drop any leftover anticipation on the participants
		local _, caseoh, joe = ...
		if typeof(caseoh) == "Instance" then
			endReserve(caseoh :: Model)
		end
		if typeof(joe) == "Instance" then
			endReserve(joe :: Model)
		end
		return
	end
	if typeof(a) ~= "Instance" or not a:IsA("Model") then
		return
	end
	local model = a :: Model
	local ok, err = pcall(function()
		if kind == "AwakenReserve" then
			startReserve(model, if type(b) == "number" then b else 3)
		elseif kind == "AwakenReserveEnd" then
			endReserve(model)
		elseif kind == "Awaken" then
			endReserve(model)
			if model:GetAttribute("StreamerId") == "joe" then
				startRun(model, b)
			end
		elseif kind == "AwakenEnd" then
			endReserve(model)
			if runs[model] then
				cleanupRun(runs[model])
			end
		end
	end)
	if not ok then
		warn("[JoeAwakening]", kind, err)
		if runs[model] then
			cleanupRun(runs[model])
		end
		endReserve(model)
	end
end)

RunService:BindToRenderStep(
	"JoeAwakening",
	Enum.RenderPriority.Camera.Value + 1,
	function(dt: number)
		for _, run in runs do
			local ok, err = pcall(function()
				step(run)
				if not run.Dead and run.IsLocal then
					cameraStep(run, os.clock() - run.T0, dt)
				end
			end)
			if not ok then
				warn("[JoeAwakening] step", err)
				cleanupRun(run)
			end
		end
	end
)

local function onCharacterChange()
	for _, run in runs do
		if run.IsLocal then
			cleanupRun(run)
		end
	end
	for model in reserves do
		if model == player.Character then
			endReserve(model)
		end
	end
end
player.CharacterRemoving:Connect(onCharacterChange)
player.CharacterAdded:Connect(onCharacterChange)
