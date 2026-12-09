--!strict
-- Joe awakening: "THE SOVEREIGN OF KEYS" (27.5 s: door, throne room, ship and Jupiter, pyramid, reveal). Client presentation only.
-- Fx "Awaken"(model, duration) / "AwakenEnd"(model) for StreamerId "joe". Everyone near sees the door, the circle,
-- the lightning and the landing; only the activating player gets the camera, the other places and the title.
-- Also owns Fx "AwakenReserve"(model, window) / "AwakenReserveEnd"(model) for BOTH characters: it must look like the
-- start of an ordinary awakening and never hint at anything else.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared:WaitForChild("Animation"):WaitForChild("Clips") :: ModuleScript) :: any
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Lib = script.Parent:WaitForChild("Lib")
local Keys = require(Lib:WaitForChild("JoeKeys") :: ModuleScript) :: any
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
local Sets = require(Lib:WaitForChild("JoeSets") :: ModuleScript) :: any
local Look = require(Lib:WaitForChild("JoeLook") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("joe")
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local rng = Random.new()

local CFG = Config.Joe.Awakening
local POP: number = CFG.PopTime -- he lands here: the same instant the server shoves everyone back
local NEAR = 150
local RGB = Color3.fromRGB
local V3 = Vector3.new
local DARK_RED = RGB(120, 8, 18)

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

-- ───────────── awakened look (anyone playing Joe) ─────────────
local runs: { [Model]: any } = {}
local looks: { [Model]: any } = {}

-- Joe wears his costume all the time; the halo of keys and the blood join it once he is awakened. The cinematic
-- takes it off (the stand-in wears its own) and puts it back at the end.
local function dropLook(model: Model)
	local current = looks[model]
	if current then
		current.Destroy()
		looks[model] = nil
	end
end

local function setLook(model: Model, awakened: boolean)
	local current = looks[model]
	if current and current.Awakened == awakened then
		return
	end
	dropLook(model)
	local handle: any = Look.Apply(model, awakened)
	handle.Awakened = awakened
	looks[model] = handle
end

local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function check()
		if model:GetAttribute("StreamerId") ~= "joe" or runs[model] then
			if not runs[model] then
				dropLook(model)
			end
			return
		end
		setLook(model, model:GetAttribute("Awakened") == true)
	end
	model:GetAttributeChangedSignal("Awakened"):Connect(check)
	model:GetAttributeChangedSignal("StreamerId"):Connect(check)
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(Workspace) and looks[model] then
			looks[model].Destroy()
			looks[model] = nil
		end
	end)
	check()
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, model in CollectionService:GetTagged("CombatEntity") do
	watch(model)
end

local function prefetch()
	local char = player.Character
	if char and char:GetAttribute("StreamerId") == "joe" then
		Sets.PrefetchFriend()
	end
end
local function watchCharacter(char: Model)
	char:GetAttributeChangedSignal("StreamerId"):Connect(prefetch)
	prefetch()
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	watchCharacter(player.Character)
end

-- ───────────── awakening run ─────────────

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

-- local nightfall for the pyramid; the saved values always go back
local function night(run: any, on: boolean)
	if on and not run.Day then
		run.Day = {
			ClockTime = Lighting.ClockTime,
			Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient,
			ExposureCompensation = Lighting.ExposureCompensation,
		}
		Lighting.ClockTime = 0
		Lighting.Ambient = RGB(112, 52, 62)
		Lighting.OutdoorAmbient = RGB(60, 24, 34)
		Lighting.ExposureCompensation = 0.1
	elseif not on and run.Day then
		for name, value in run.Day do
			(Lighting :: any)[name] = value
		end
		run.Day = nil
	end
end

local function showReal(run: any)
	if run.Hidden then
		run.Hidden = false
		for _, d in run.Model:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
			end
		end
	end
end

local function dropStandIn(run: any)
	if run.StandLook then
		run.StandLook.Destroy()
		run.StandLook = nil
	end
	if run.Stand then
		run.Stand:Destroy()
		run.Stand = nil
		run.StandTracks = {}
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
	night(run, false)
	dropStandIn(run)
	showReal(run)
	local model: Model = run.Model
	task.delay(1.5, function()
		if model:GetAttribute("StreamerId") == "joe" and not runs[model] then
			setLook(model, model:GetAttribute("Awakened") == true)
		end
	end)
	for _, c in run.Conns do
		c:Disconnect()
	end
	for _, tr in run.Tracks do
		pcall(tr.Stop, tr, 0.25)
	end
	for _, name in { "Gui", "CC", "EQ", "Folder", "Stage" } do
		if run[name] then
			run[name]:Destroy()
		end
	end
end

-- a local double of Joe for the pyramid and the leap, so the real character never has to move
local function makeStandIn(run: any)
	local model: Model = run.Model
	local archivable = model.Archivable
	model.Archivable = true
	local copy = model:Clone()
	model.Archivable = archivable
	for _, tag in CollectionService:GetTags(copy) do
		CollectionService:RemoveTag(copy, tag)
	end
	for _, d in copy:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("BillboardGui") or d:IsA("ForceField") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Anchored = d.Name == "HumanoidRootPart"
		end
	end
	copy.Name = "JoeDouble"
	local hum = copy:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	copy.Parent = run.Folder
	run.Stand = copy
	run.StandLook = Look.Apply(copy)
	run.StandTracks = {}
end

local function standClip(run: any, name: string)
	if run.Stand then
		playClip({ Model = run.Stand, Tracks = run.StandTracks }, name)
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
		ZIndex = 3,
	}, gui)
	for _, y in { 0, 0.9 } do
		mk("Frame", {
			Position = UDim2.fromScale(0, y),
			Size = UDim2.fromScale(1, 0.1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 4,
		}, gui)
	end
	run.Title = mk("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.78),
		Size = UDim2.fromScale(0.7, 0.085),
		BackgroundTransparency = 1,
		Font = Enum.Font.Michroma,
		Text = "THE SOVEREIGN OF KEYS",
		TextScaled = true,
		TextColor3 = RGB(228, 186, 92),
		TextTransparency = 1,
		ZIndex = 5,
	}, gui)
	run.Stroke = mk("UIStroke", { Color = DARK_RED, Thickness = 2.5, Transparency = 1 }, run.Title)
	run.CC = mk("ColorCorrectionEffect", { Name = "JoeAwakeningCC" }, Lighting)
	run.EQ = mk(
		"EqualizerSoundEffect",
		{ Name = "JoeAwakeningEQ", LowGain = 0, MidGain = 0, HighGain = 0 },
		SoundService
	)
end

-- ───────────── the camera: one entry per shot, hard cuts between them ─────────────
-- { from, to, eye0, look0, eye1, look1, fov0, fov1 }; points are in the space named by the first field
local SHOTS: { { any } } = {
	-- the door
	{ "Ground", 0, 2.4, V3(12, 5, 5), V3(0, 3.5, -3), V3(9, 8, 11), V3(0, 4.5, -6), 58, 52 },
	{ "Ground", 2.4, 4.2, V3(7, 7, 3), V3(0, 4.5, -7), V3(5, 6, 3), V3(0, 5, -9), 52, 46 },
	-- the throne room
	{ "Room", 4.2, 6.4, V3(0, 7, 8), V3(0, 9, -80), V3(0, 9, -30), V3(0, 13, -86), 70, 62 },
	{ "Room", 6.4, 8, V3(-6, 5, -34), V3(4, 6, -48), V3(-3, 5.5, -36), V3(4, 6, -48), 50, 44 },
	{ "Room", 8, 9.2, V3(12, 12, -62), V3(0, 18, -88), V3(4, 14, -58), V3(0, 19, -88), 52, 46 },
	-- the friend looks up, then what he sees
	{ "Sky", 9.2, 10.3, V3(2.2, 5.2, -5), V3(0, 5.4, 0), V3(1.2, 4.6, -3.6), V3(0, 6, 0), 40, 34 },
	{ "Sky", 10.3, 13.4, V3(0, 6, 12), V3(0, 40, -120), V3(0, 7, 12), V3(25, 230, -430), 62, 74 },
	-- the door again, alone; the strike
	{ "Ground", 13.4, 15.2, V3(5, 4, 5), V3(0, 4.5, -6), V3(3, 4.2, 3), V3(0, 4.5, -6), 48, 44 },
	-- circle and pyramid
	{ "Ground", 15.2, 17.4, V3(14, 3, 2), V3(0, 4, -34), V3(18, 8, 8), V3(0, 22, -34), 66, 70 },
	{ "Ground", 17.4, 18.1, V3(-4, 10, 16), V3(0, 28, -34), V3(0, 22, 12), V3(0, 36, -34), 70, 62 },
	-- the strike on the summit he appears in
	{
		"Ground",
		18.1,
		19.6,
		V3(7, 27, -10),
		V3(0, 32, -34),
		V3(3.5, 28, -17),
		V3(0, 30, -34),
		58,
		50,
	},
	-- 19.6 to 23 is the orbit (below); then one long push into his face
	{
		"Ground",
		23,
		26,
		V3(0, 32, 2),
		V3(0, 28, -34),
		V3(0.3, 29.4, -29),
		V3(0, 29.3, -34),
		56,
		36,
	},
	-- and back to him
	{ "Ground", 26, 28.5, V3(3, 4, 11), V3(0, 3, 0), V3(0, 6, 15), V3(0, 3, 0), 60, 70 },
}

-- one full lap of the pyramid, closing in and rising; walls pull the camera in instead of swallowing it
local function orbit(run: any, t: number): (CFrame, number)
	local u = smooth(seg(t, 19.6, 23))
	local ground: CFrame = run.Ground
	local a = u * math.pi * 2
	local radius = 50 - 14 * u
	local target = ground:PointToWorldSpace(V3(0, 22 + 6 * u, -34))
	local eye =
		ground:PointToWorldSpace(V3(math.sin(a) * radius, 20 + 12 * u, -34 + math.cos(a) * radius))
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { run.Folder, run.Model }
	local hit = Workspace:Raycast(target, eye - target, params)
	if hit then
		eye = hit.Position + (target - eye).Unit * 1.5
	end
	return CFrame.lookAt(eye, target), 66 - 10 * u
end

local function shotAt(run: any, t: number): (CFrame?, number)
	if t >= 19.6 and t < 23 then
		return orbit(run, t)
	end
	for _, s in SHOTS do
		if t >= s[2] and t < s[3] then
			local u = smooth(seg(t, s[2], s[3]))
			local space: CFrame = if s[1] == "Room"
				then run.RoomAt
				elseif s[1] == "Sky" then run.SkyAt
				else run.Ground
			local eye = space:PointToWorldSpace((s[4] :: Vector3):Lerp(s[6], u))
			local look = space:PointToWorldSpace((s[5] :: Vector3):Lerp(s[7], u))
			return CFrame.lookAt(eye, look), s[8] + (s[9] - s[8]) * u
		end
	end
	return nil, 60
end

-- ───────────── the scenes ─────────────
local function step(run: any, dt: number)
	local t = os.clock() - run.T0
	local root: BasePart = run.Root
	if not root.Parent or t > run.Duration + 0.8 then
		cleanupRun(run)
		return
	end
	local ground: CFrame = run.Ground
	local mine = run.IsLocal
	local function once(name: string, at: number, fn: () -> ())
		if t >= at and not run.Did[name] then
			run.Did[name] = true
			local ok, err = pcall(fn) -- one broken set must not stop the rest
			if not ok then
				warn("[JoeAwakening]", name, err)
				player:SetAttribute("AwakeningErr", name .. ": " .. tostring(err))
			end
		end
	end
	local function sound(name: string, at: Vector3?, volume: number?)
		Keys.Sound(name, if mine then nil else (at or root.Position), volume)
	end

	-- scene 1: the door
	once("still", 0, function()
		playClip(run, "AwakenSmile")
		run.Door = Sets.Door(run.Folder, ground * CFrame.new(0, 0, -7))
		run.Door.Appear(0)
		for _ = 1, 18 do
			local mote = Sets.Part(
				run.Folder,
				Vector3.one * rng:NextNumber(0.15, 0.4),
				ground
					* CFrame.new(
						rng:NextNumber(-10, 10),
						rng:NextNumber(0, 3),
						rng:NextNumber(-14, 6)
					),
				RGB(255, 214, 130),
				Enum.Material.Neon
			)
			TweenService:Create(
				mote,
				TweenInfo.new(4),
				{ CFrame = mote.CFrame + V3(0, rng:NextNumber(5, 11), 0), Transparency = 1 }
			):Play()
			Debris:AddItem(mote, 4)
		end
	end)
	once("rise", 0.7, function()
		sound("DoorRise")
	end)
	once("reach", 2.0, function()
		playClip(run, "AwakenLock")
	end)
	once("open", 2.8, function()
		sound("Unlock")
	end)
	if run.Door then
		run.Door.Appear(seg(t, 0.7, 1.8))
		run.Door.Open(if t < 13.4 then smooth(seg(t, 2.8, 4.1)) else 1 - smooth(seg(t, 13.7, 15)))
	end

	-- scenes 2 and 3: only the player sees the other places
	if mine then
		once("room", 3.4, function()
			run.Room = Sets.ThroneRoom(run.Stage, run.RoomAt)
			run.Friend = Sets.Friend(
				run.Stage,
				run.RoomAt * CFrame.new(4, 0, -48) * CFrame.Angles(0, math.rad(25), 0)
			)
		end)
		once("sing", 4.4, function()
			sound("Drone", nil, 1.6)
		end)
		-- the keys rattle over the whole throne room scene, one burst after another
		if t >= 4.4 and t < 9.2 and t >= (run.NextKeys or 0) then
			run.NextKeys = t + 1.6
			sound("KeyRattle")
		end
		once("sky", 5.5, function()
			run.Sky = Sets.Sky(run.Stage, run.SkyAt)
		end)
		once("skyFriend", 9.2, function()
			if run.Friend then
				run.Friend.Model:PivotTo(
					run.SkyAt
						* CFrame.new(
							0,
							run.Friend.Model:GetPivot().Position.Y - run.RoomAt.Position.Y,
							0
						)
				)
			end
			for _, key in run.Room and run.Room.Keys or {} do
				Keys.Express(key, "Neutral")
			end
			sound("Shadow")
		end)
		once("rumble", 10.3, function()
			sound("Drone", nil, 3)
			sound("DoorRise", nil, 1.2)
		end)
		if run.Room and t < 9.2 then
			run.Room.Step(t)
			for i, key in run.Room.Keys do
				Keys.Express(
					key,
					if math.sin(t * 6 + i * 0.7) > -0.35 then "Singing" else "Neutral"
				)
			end
		end
		if run.Friend and t < 13.4 then
			if t < 9.2 then
				run.Friend.Pose("present", t)
			else
				run.Friend.Pose("lookup", (t - 9.4) * 2)
			end
		end
		if run.Sky and t >= 9.2 and t < 13.4 then
			run.Sky.Step(t - 9.2, dt)
		end
		once("leaveStage", 13.4, function()
			run.Stage:ClearAllChildren()
			run.Room, run.Friend, run.Sky = nil, nil, nil
		end)
	end

	-- scene 4: Joe is gone, the door shuts itself, silence, then the strike
	once("gone", 13.4, function()
		run.Hidden = mine
		if mine then
			night(run, true)
		end
	end)
	once("shut", 14.9, function()
		sound("DoorSlam")
	end)
	once("strike", 15.0, function()
		local at = ground:PointToWorldSpace(V3(0, 0, -7))
		Sets.Bolt(run.Folder, at + V3(6, 130, 0), at, 1.8, 0.35)
		Sets.Shockwave(run.Folder, at, 22)
		sound("Boom")
		run.Shake = 2.2
	end)

	-- scene 5: the circle and the pyramid
	once("circle", 15.2, function()
		if run.Door then
			run.Door.Destroy()
			run.Door = nil
		end
		run.Circle = Sets.Circle(run.Folder, ground * CFrame.new(0, 54, -34), 30)
		if mine then
			run.Pyramid = Sets.Pyramid(run.Folder, ground * CFrame.new(0, 0, -34), 34, 26)
		end
		sound("DoorRise", nil, 1.4)
		sound("Drone", nil, 3)
	end)
	if run.Circle then
		run.Circle.Step(t, smooth(seg(t, 15.2, 17.2)))
	end
	if run.Pyramid and t < 19.2 then
		run.Pyramid.Build(seg(t, 15.3, 18.2))
		if t < 18.2 then
			-- the whole ground heaves as the stone climbs: a rumble that builds
			run.Shake = math.max(run.Shake, 0.9 + 1.6 * seg(t, 15.3, 18.2))
		end
		if t < 18.2 and rng:NextNumber() < dt * 14 then
			local a = rng:NextNumber(0, 6.28)
			local at = ground:PointToWorldSpace(V3(math.cos(a) * 20, 0.5, -34 + math.sin(a) * 20))
			local dust = Sets.Part(
				run.Folder,
				Vector3.one * rng:NextNumber(1, 2.6),
				CFrame.new(at),
				RGB(70, 50, 56),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
			TweenService:Create(dust, TweenInfo.new(0.9), {
				Size = Vector3.one * 5,
				Position = at + V3(math.cos(a) * 7, 2, math.sin(a) * 7),
				Transparency = 1,
			}):Play()
			Debris:AddItem(dust, 1)
		end
	end
	-- the five bolts fold into one enormous strike on the summit, and he is standing in it
	local summitTop = ground:PointToWorldSpace(V3(0, 26, -34))
	local sky = ground:PointToWorldSpace(V3(0, 54, -34))
	once("gather", 17.6, function()
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2 + math.pi
			Sets.Bolt(
				run.Folder,
				ground:PointToWorldSpace(V3(math.sin(a) * 30, 54, -34 + math.cos(a) * 30)),
				summitTop,
				1.4,
				0.5
			)
		end
	end)
	once("connect", 18.1, function()
		local column = Sets.Part(
			run.Folder,
			V3(28, 3, 3),
			CFrame.new((sky + summitTop) / 2) * CFrame.Angles(0, 0, math.pi / 2),
			RGB(255, 40, 55),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		column.Transparency = 0.35
		mk("PointLight", { Color = RGB(255, 60, 60), Brightness = 4, Range = 40 }, column)
		TweenService:Create(
			column,
			TweenInfo.new(1.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Size = V3(28, 0.2, 0.2), Transparency = 1 }
		):Play()
		Debris:AddItem(column, 2)
		Sets.Shockwave(run.Folder, summitTop, 16)
		sound("Boom")
		sound("Heavy", nil, 1.4)
		run.Shake = 6
		if mine and not reducedFlashing() then
			local flash =
				mk("ColorCorrectionEffect", { Brightness = 0.35, Contrast = 0.6 }, Lighting)
			Debris:AddItem(flash, 0.09)
		end
	end)
	if t >= 18.1 and t < 19.8 and t >= run.NextColumn then
		run.NextColumn = t + (if reducedFlashing() then 0.45 else 0.09)
		local jitter = V3(rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5))
		Sets.Bolt(run.Folder, sky + jitter, summitTop, rng:NextNumber(0.6, 1.5), 0.11)
		run.Shake = math.max(run.Shake, 4.5)
	end
	if t >= 16.2 and t < 18.1 and t >= (run.NextMid or 0) then
		run.NextMid = t + (if reducedFlashing() then 0.8 else 0.38)
		local jitter = V3(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2))
		Sets.Bolt(run.Folder, sky + jitter, summitTop - V3(0, 10, 0) + jitter, 1.6, 0.14)
		run.Shake = math.max(run.Shake, 3.2)
	end
	once("appear", 18.7, function()
		if mine then
			makeStandIn(run)
			run.Stand:PivotTo(
				CFrame.lookAt(summitTop + V3(0, 3, 0), ground.Position + V3(0, 29, 0))
			)
			standClip(run, "SovereignKneel")
			-- first only a black shape inside the lightning
			run.Silhouette = mk("Highlight", {
				FillColor = Color3.new(),
				FillTransparency = 0,
				OutlineColor = RGB(255, 40, 40),
				DepthMode = Enum.HighlightDepthMode.Occluded,
			}, run.Stand)
		end
	end)

	-- five bolts hammer down from around the circle while the ground shakes
	if run.Circle and t >= 16.6 and t < POP then
		if t >= run.NextFive then
			run.NextFive = t + (if reducedFlashing() then 0.5 else 0.13)
			for i = 0, 4 do
				local a = i / 5 * math.pi * 2 + math.pi -- one behind, none dead in front
				local out = V3(math.sin(a), 0, math.cos(a))
				local rim = ground:PointToWorldSpace(V3(0, 54, -34) + out * 30)
				local foot = ground:PointToWorldSpace(V3(0, 0, -34) + out * 34)
				Sets.Bolt(run.Folder, rim, foot, 1, 0.15)
			end
		end
		if t >= (run.NextCrack or 0) then
			run.NextCrack = t + 0.7
			sound("Boom", nil, 0.7)
		end
		run.Shake = math.max(run.Shake, if t < 19.8 then 2 else 0.6)
	end

	-- scene 6: the reveal, the leap, the landing
	once("reveal", 19.4, function()
		if run.Silhouette then
			TweenService:Create(
				run.Silhouette,
				TweenInfo.new(0.7),
				{ FillTransparency = 1, OutlineTransparency = 1 }
			):Play()
		end
		if run.Stand then
			-- warm key light on his face, red rim from behind
			local top = ground:PointToWorldSpace(V3(0, 31, -34))
			for _, def in
				{
					{ V3(2.5, 0.5, 4.5), RGB(255, 236, 214), 1.2 },
					{ V3(-3, 1, -3), RGB(255, 40, 40), 3 },
				}
			do
				local lamp = Sets.Part(
					run.Folder,
					Vector3.one * 0.2,
					CFrame.new(top) * ground.Rotation * CFrame.new(def[1]),
					def[2]
				)
				lamp.Transparency = 1
				mk("PointLight", { Color = def[2], Brightness = def[3], Range = 14 }, lamp)
			end
		end
		if run.Silhouette then
			Debris:AddItem(run.Silhouette, 0.8)
		end
		sound("KeyRattle", nil, 1.4)
		sound("Siren", nil, 1.2)
	end)
	once("hand", 23.6, function()
		standClip(run, "SovereignHand")
		if run.Stand then
			run.Stand:SetAttribute("SideEye", 1)
		end
		sound("Drone", nil, 2.5)
	end)
	once("lastBolt", 24.5, function()
		Sets.Bolt(
			run.Folder,
			ground:PointToWorldSpace(V3(-14, 60, -40)),
			ground:PointToWorldSpace(V3(-9, 24, -36)),
			1,
			0.2
		)
		sound("Siren", nil, 1)
	end)
	-- back to him: the pyramid is gone and he is standing where he started, awakened
	once("back", POP, function()
		night(run, false)
		dropStandIn(run)
		showReal(run)
		run.Folder:ClearAllChildren()
		run.Pyramid, run.Circle = nil, nil
		setLook(run.Model, true)
		playClip(run, "SovereignLand")
		Sets.Shockwave(run.Folder, ground.Position, 40)
		Sets.Bolt(run.Folder, ground.Position + V3(0, 90, 0), ground.Position, 1.6, 0.25)
		sound("Boom")
		sound("Heavy", nil, 1.3)
		run.Shake = 3
		if mine and not reducedFlashing() then
			local flash = mk(
				"ColorCorrectionEffect",
				{ Contrast = 1.2, Saturation = -1, Brightness = 0.25 },
				Lighting
			)
			Debris:AddItem(flash, 0.1)
		end
		if not mine then
			ImpactFrame.Shake(1.5)
		end
	end)
	once("release", run.Duration, function()
		releaseCamera(run)
	end)
	if run.Hidden then
		for _, d in run.Model:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
			end
		end
	end
	run.Shake = math.max(0, run.Shake - dt * 3.5)
end

local function cameraStep(run: any, t: number)
	local cam = Workspace.CurrentCamera
	if not cam or not run.CamOwned then
		return
	end
	local cf, fov = shotAt(run, t)
	if not cf then
		return
	end
	if not reducedShake() and run.Shake > 0 then
		local amp = run.Shake * 0.5
		cf = cf
			* CFrame.new(
				math.noise(t * 31, 1) * amp,
				math.noise(t * 27, 4) * amp,
				math.noise(t * 23, 9) * amp * 0.4
			)
			* CFrame.Angles(0, 0, math.noise(t * 19, 7) * run.Shake * 0.012)
	end
	cam.CFrame = cf
	cam.Focus = cf * CFrame.new(0, 0, -20) -- the other places are far from the character
	cam.FieldOfView = fov

	-- cuts, light and sound of each place
	local dip = 0
	for _, cut in { 4.2, 9.2, 13.4, POP } do
		dip = math.max(dip, 1 - math.abs(t - cut) / 0.18)
	end
	if t >= 14.4 and t < 15 then
		dip = math.max(dip, 0.55) -- the held breath before the strike
	end
	run.Black.BackgroundTransparency = 1 - math.clamp(dip, 0, 1)
	local quiet = seg(t, 0, 0.6) * (1 - seg(t, 4.2, 4.5))
	run.EQ.MidGain = -14 * quiet
	run.EQ.HighGain = -30 * quiet
	local red = smooth(seg(t, 13.4, 15)) * (1 - smooth(seg(t, run.Duration - 0.6, run.Duration)))
	local dusk = quiet * 0.5
	run.CC.Saturation = -0.4 * dusk - 0.1 * red
	run.CC.Brightness = -0.1 * dusk - 0.04 * red
	run.CC.Contrast = 0.06 * red
	run.CC.TintColor = Color3.new(1, 1, 1):Lerp(RGB(255, 205, 200), red)
	local alpha = smooth(seg(t, 24.4, 24.9)) * (1 - smooth(seg(t, POP - 0.35, POP)))
	run.Title.TextTransparency = 1 - alpha
	run.Stroke.Transparency = 1 - alpha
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
	local flat = V3(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else -Vector3.zAxis
	local feet = root.Position - V3(0, hum.HipHeight + root.Size.Y / 2, 0)
	local run: any = {
		Model = model,
		Root = root,
		IsLocal = isLocal,
		Ground = CFrame.lookAt(feet, feet + flat),
		-- private places, far above the map
		RoomAt = CFrame.new(feet + V3(0, 2500, 0)),
		SkyAt = CFrame.new(feet + V3(0, 6000, 0)),
		T0 = os.clock(),
		Duration = if type(durationArg) == "number" and durationArg > 1
			then durationArg
			else CFG.TransformTime,
		Folder = mk("Folder", { Name = "JoeAwakenFx" }, Workspace),
		Stage = mk("Folder", { Name = "JoeAwakenStage" }, Workspace),
		Tracks = {},
		StandTracks = {},
		Conns = {},
		Did = {},
		Shake = 0,
		NextFive = 0,
		NextColumn = 0,
		Dead = false,
	}
	runs[model] = run
	dropLook(model)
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
		Sets.PrefetchFriend()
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
				step(run, dt)
				if not run.Dead and run.IsLocal then
					cameraStep(run, os.clock() - run.T0)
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
