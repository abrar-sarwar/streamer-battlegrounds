--!strict
-- THE 2011 JUPITER INCIDENT: client presentation and clash input. The server (Combat/ClashService) decides everything.
-- Three independent layers, so a failure in one never locks the others:
--   1. clash input + HUD   - driven only by the "Clash" remote (participants)
--   2. world staging       - driven by Fx "Incident" (everyone): atmosphere, suit weapon, portals, keys, beam
--   3. participant cinematic (camera, overlay, ship memory) - Fx "Incident"; "IncidentFail" errors it on purpose
-- Never writes Lighting properties: only adds its own effect instances and parts, and removes them.
local ContextActionService = game:GetService("ContextActionService")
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
local Cosmetics = Shared:WaitForChild("Cosmetics")
local JoeAudio = require(Cosmetics:WaitForChild("JoeAudio") :: ModuleScript) :: any
local CaseAudio = require(Cosmetics:WaitForChild("CaseohAudio") :: ModuleScript) :: any
local Lib = script.Parent:WaitForChild("Lib")
local Keys = require(Lib:WaitForChild("JoeKeys") :: ModuleScript) :: any
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("caseoh")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local Clash = Remotes:WaitForChild("Clash") :: RemoteEvent

local player = Players.LocalPlayer
local rng = Random.new()
local I = Config.Incident
local RGB = Color3.fromRGB
local V3 = Vector3.new
local BLUE = RGB(80, 175, 255)
-- the clash "ammo" is the same brass slug with a copper nose as I GOT A GUN (CaseohGun.client.luau)
local BRASS = Color3.fromRGB(235, 180, 70)
local COPPER = Color3.fromRGB(200, 110, 60)
local SLUG_POOL, CASING_POOL = 40, 10
local SLUG_SPEED = 75 -- studs/s: the collision is only ~10-20 studs away, so slower than the gun so they read
local SLUG_SCALE = 1.7
local ICE = RGB(220, 242, 255)
local RED = RGB(125, 8, 20)
local BRIGHT_RED = RGB(220, 30, 45)
local METAL = RGB(150, 154, 164)
local DARK = RGB(30, 32, 40)

local ShipScene: any = nil
task.spawn(function()
	local ok, mod = pcall(function()
		return require(Lib:WaitForChild("ShipScene", 10) :: ModuleScript) :: any
	end)
	if ok then
		ShipScene = mod
	else
		warn("[Incident] ShipScene unavailable, using title cards", mod)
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

local function part(
	parent: Instance,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	return mk("Part", {
		Size = size,
		Color = color,
		Material = material,
		Shape = shape or Enum.PartType.Block,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, parent)
end

local function sound(
	registry: any,
	name: string,
	parent: Instance,
	looped: boolean,
	vol: number
): Sound?
	local e = registry[name]
	if not e or e.Id == "" then
		return nil
	end
	local s = mk("Sound", {
		SoundId = e.Id,
		Volume = e.Volume * vol,
		PlaybackSpeed = e.Pitch,
		Looped = looped,
		RollOffMaxDistance = 160,
	}, parent)
	s:Play()
	if not looped then
		Debris:AddItem(s, 5)
	end
	return s
end

local function rootOf(model: Model?): BasePart?
	local r = model and model:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function screenGui(name: string, order: number): ScreenGui
	return mk("ScreenGui", {
		Name = name,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = order,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))
end

local function label(
	parent: Instance,
	text: string,
	y: number,
	h: number,
	color: Color3,
	z: number?
): TextLabel
	local l = mk("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, y),
		Size = UDim2.fromScale(0.86, h),
		BackgroundTransparency = 1,
		Font = Enum.Font.Michroma,
		Text = text,
		TextScaled = true,
		TextColor3 = color,
		ZIndex = z or 10,
	}, parent)
	mk("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2 }, l)
	return l
end

-- ═════════════════════════ 1. clash input + HUD ═════════════════════════
local ACTION = "IncidentClash"
local clash: any = nil
local seqs: { [string]: number } = {}

local function send(down: boolean)
	local c = clash
	if not c or c.Held == down then
		return -- ignores key repeat and unmatched releases
	end
	c.Held = down
	seqs[c.Id] = (seqs[c.Id] or 0) + 1
	Clash:FireServer(c.Id, down, seqs[c.Id])
	if down then
		Keys.Sound("Press")
		c.Pulse = os.clock()
	end
end

local function endClash()
	local c = clash
	if not c then
		return
	end
	send(false)
	clash = nil
	ContextActionService:UnbindAction(ACTION)
	c.Gui:Destroy()
end

local function buildClash(id: string, side: string): any
	local gui = screenGui("IncidentClash", 960)
	local c: any =
		{ Id = id, Side = side, Gui = gui, Held = false, Meter = 0, Shown = 0, Pulse = 0 }
	label(gui, "FIGHT FOR YOUR SURVIVAL", 0.09, 0.045, RGB(235, 225, 215))
	c.Time = label(gui, "", 0.15, 0.04, METAL)
	c.Count = label(gui, "", 0.36, 0.18, ICE)
	c.Prompt = label(gui, "SPAM G!", 0.68, 0.09, RGB(255, 255, 255))
	c.PromptScale = mk("UIScale", {}, c.Prompt)

	-- skewed metal housing with chamfered end plates, blue (CaseOh) against dark red (Joe)
	local housing = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.22),
		Size = UDim2.fromScale(0.62, 0.055),
		BackgroundColor3 = RED,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, gui)
	mk("UIStroke", { Color = METAL, Thickness = 3 }, housing)
	mk(
		"UIGradient",
		{ Rotation = 90, Color = ColorSequence.new(RGB(255, 255, 255), RGB(90, 90, 90)) },
		housing
	)
	c.Fill = mk("Frame", {
		Size = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = BLUE,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, housing)
	mk(
		"UIGradient",
		{ Rotation = 90, Color = ColorSequence.new(RGB(255, 255, 255), RGB(70, 90, 120)) },
		c.Fill
	)
	c.Edge = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 10, 1.7, 0),
		Rotation = 12,
		BackgroundColor3 = ICE,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, housing)
	for _, x in { 0, 0.25, 0.75, 1 } do
		mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, 0.5),
			Size = if x == 0 or x == 1 then UDim2.fromOffset(22, 22) else UDim2.new(0, 3, 1, 0),
			Rotation = if x == 0 or x == 1 then 45 else 0,
			BackgroundColor3 = METAL,
			BorderSizePixel = 0,
			ZIndex = 6,
		}, housing)
	end
	label(gui, "CASEOH", 0.275, 0.028, BLUE).Position = UDim2.fromScale(0.26, 0.275)
	label(gui, "JOE", 0.275, 0.028, BRIGHT_RED).Position = UDim2.fromScale(0.74, 0.275)
	c.Noise = {}
	for _ = 1, 14 do
		table.insert(c.Noise, mk("Frame", { BorderSizePixel = 0, ZIndex = 1 }, gui))
	end

	local button = mk("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.83),
		Size = UDim2.fromScale(0.26, 0.16),
		BackgroundColor3 = if side == "caseoh" then RGB(24, 62, 110) else RGB(80, 8, 18),
		AutoButtonColor = false,
		Selectable = false, -- gamepad A goes through the action binding only
		Font = Enum.Font.Michroma,
		Text = "TAP / G / A",
		TextColor3 = RGB(255, 255, 255),
		TextSize = 22,
		ZIndex = 8,
	}, gui)
	mk("UICorner", { CornerRadius = UDim.new(0.25, 0) }, button)
	mk(
		"UIStroke",
		{ Color = METAL, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border },
		button
	)
	c.ButtonScale = mk("UIScale", {}, button)
	local function isPointer(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	button.InputBegan:Connect(function(input)
		if isPointer(input) then
			send(true)
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPointer(input) then
			send(false)
		end
	end)
	ContextActionService:BindActionAtPriority(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			send(true)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			send(false)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 100, Enum.KeyCode.G, Enum.KeyCode.ButtonA)
	return c
end

Clash.OnClientEvent:Connect(function(kind: unknown, id: unknown, ...: any)
	if type(id) ~= "string" then
		return
	end
	if kind == "Meter" then
		local value = ...
		if clash and clash.Id == id and type(value) == "number" then
			clash.Meter = math.clamp(value, -1, 1)
		end
		return
	end
	if kind ~= "Phase" then
		return
	end
	local phase, side, startsAt, duration, round = ...
	if phase == "Countdown" or phase == "Active" then
		if clash and clash.Id ~= id then
			endClash()
		end
		if not clash then
			clash = buildClash(id, side)
		end
		clash.Phase = phase
		clash.EndsAt = startsAt + duration
		clash.Round = round
		if phase == "Countdown" then
			clash.Meter = 0
		end
	elseif phase == "Victory" or phase == "End" then
		if clash and clash.Id == id then
			endClash()
		end
	end
end)

local function stepClash(dt: number)
	local c = clash
	if not c or not c.EndsAt then
		return
	end
	local left = c.EndsAt - Workspace:GetServerTimeNow()
	if left < -8 then
		endClash() -- the closing message never arrived
		return
	end
	c.Shown += (c.Meter - c.Shown) * (1 - math.exp(-dt * 12))
	local split = 0.5 + 0.5 * c.Shown
	c.Fill.Size = UDim2.fromScale(split, 1)
	c.Edge.Position = UDim2.fromScale(split, 0.5)
	if c.Phase == "Countdown" then
		c.Count.Text = tostring(math.max(1, math.ceil(left)))
		c.Time.Text = if (c.Round or 1) > 1 then "SUDDEN DEATH" else "GET READY"
	else
		c.Count.Text = ""
		c.Time.Text = if left > 0 then string.format("%.1f", left) else "..."
	end
	local k = math.exp(-(os.clock() - c.Pulse) * 14)
	local punch = if reducedShake() then 0.04 else 0.14
	c.ButtonScale.Scale = 1 - punch * k
	c.PromptScale.Scale = 1 + punch * k
	c.Prompt.TextColor3 =
		RGB(255, 255, 255):Lerp(if c.Side == "caseoh" then BLUE else BRIGHT_RED, k)
	for i, f in c.Noise do
		if not reducedFlashing() or rng:NextNumber() < 0.04 then
			f.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber(0, 0.32))
			f.Size = UDim2.fromScale(rng:NextNumber(0.02, 0.2), 0.003)
			f.BackgroundColor3 = if i % 2 == 0 then METAL else RGB(210, 215, 225)
			f.BackgroundTransparency = rng:NextNumber(0.55, 0.9)
		end
	end
end

-- ═════════════════════════ 2. world staging ═════════════════════════
local sessions: { [string]: any } = {}
local ended: { [string]: boolean } = {}
local failNext = false

local function notice(s: any, text: string, y: number, h: number, color: Color3, seconds: number)
	local l = label(s.Air.Gui, text, y, h, color)
	Debris:AddItem(l, seconds)
end

local function buildAtmosphere(s: any)
	local folder = mk("Folder", { Name = "IncidentSky" }, Workspace)
	local air: any = { Folder = folder, Sounds = {}, NextRattle = 0 }
	s.Air = air
	-- banded Jupiter held at a fixed offset from the camera so it reads as part of the sky
	air.Discs = {}
	local bands = {
		RGB(236, 220, 190),
		RGB(205, 160, 110),
		RGB(172, 108, 70),
		RGB(232, 205, 165),
		RGB(140, 92, 62),
	}
	local R, n = 320, 18
	for i = 1, n do
		local y = -R + (i - 0.5) * (2 * R / n)
		local d = 2 * math.sqrt(math.max(R * R - y * y, 1))
		local disc = part(
			folder,
			V3(2 * R / n + 1, d, d),
			bands[i % #bands + 1],
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		disc.Transparency = 1
		TweenService:Create(disc, TweenInfo.new(1.5), { Transparency = 0.1 }):Play()
		table.insert(air.Discs, { Part = disc, Y = y })
	end
	air.CC = mk("ColorCorrectionEffect", { Name = "IncidentTint" }, Lighting)
	TweenService:Create(air.CC, TweenInfo.new(1.5), {
		TintColor = RGB(220, 135, 135),
		Brightness = -0.06,
		Saturation = -0.25,
	}):Play()
	for name, volume in { Siren = 0.7, Drone = 1, Static = 0.35 } do
		local snd = sound(JoeAudio, name, SoundService, true, volume)
		if snd then
			table.insert(air.Sounds, snd)
		end
	end
	air.Gui = screenGui("IncidentAtmosphere", 600)
	notice(s, "THE INCIDENT HAS BEGUN.", 0.2, 0.045, RGB(255, 90, 90), 4)
end

local function fadeAtmosphere(s: any, seconds: number)
	local air = s.Air
	if not air then
		return
	end
	s.Air = nil
	local info = TweenInfo.new(seconds)
	TweenService
		:Create(air.CC, info, { TintColor = Color3.new(1, 1, 1), Brightness = 0, Saturation = 0 })
		:Play()
	for _, d in air.Discs do
		TweenService:Create(d.Part, info, { Transparency = 1 }):Play()
	end
	for _, snd in air.Sounds do
		TweenService:Create(snd, info, { Volume = 0 }):Play()
		Debris:AddItem(snd, seconds)
	end
	for _, item in { air.CC, air.Gui, air.Folder } do
		Debris:AddItem(item, seconds + 0.05)
	end
end

local function playClip(s: any, model: Model, streamer: string, name: string)
	pcall(function()
		local full = Clips.ForStreamer(streamer, name)
		local id = full == streamer .. "_" .. name and Clips.GetId(full)
		local hum = model:FindFirstChildOfClass("Humanoid")
		if not id or not hum then
			return
		end
		local animator = hum:FindFirstChildOfClass("Animator") or mk("Animator", {}, hum)
		local track = animator:LoadAnimation(mk("Animation", { AnimationId = id }))
		local def = Clips.Defs[full]
		track.Priority = (def and def.Priority) or Enum.AnimationPriority.Action4
		track.Looped = def ~= nil and def.Looped == true
		if s.Tracks[model] then
			s.Tracks[model]:Stop(0.15)
		end
		s.Tracks[model] = track
		track:Play(0.15)
	end)
end

-- local-only joint offsets for the recognition beat (C0 only; always restored)
local function joint(s: any, model: Model, partName: string, jointName: string): (Motor6D?, CFrame)
	local p = model:FindFirstChild(partName)
	local m = p and p:FindFirstChild(jointName)
	if not m or not m:IsA("Motor6D") then
		return nil, CFrame.identity
	end
	if not s.Joints[m] then
		s.Joints[m] = m.C0
	end
	return m, s.Joints[m]
end

local function restoreJoints(s: any)
	for m, c0 in s.Joints do
		m.C0 = c0
	end
	table.clear(s.Joints)
end

local function buildGun(parent: Instance): (Model, PointLight, Part)
	local gun = mk("Model", { Name = "IncidentGun" }, parent)
	local function add(
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = part(gun, size, color, mat, shape)
		p.CFrame = cf
		return p
	end
	add(V3(0.7, 0.9, 2.2), CFrame.identity, METAL, Enum.Material.Metal)
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		add(
			V3(3.1, 0.34, 0.34),
			CFrame.new(math.cos(a) * 0.42, 0.1 + math.sin(a) * 0.42, -2.6)
				* CFrame.Angles(0, math.pi / 2, 0),
			DARK,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	for _, z in { -3.9, -2.1, -1.2 } do
		add(
			V3(0.22, 1.5, 1.5),
			CFrame.new(0, 0.1, z) * CFrame.Angles(0, math.pi / 2, 0),
			METAL,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	add(
		V3(1.3, 1.3, 1.3),
		CFrame.new(0, -0.95, 0.2) * CFrame.Angles(0, 0, math.pi / 2),
		DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	for _, x in { -0.4, 0.4 } do
		add(V3(0.1, 0.12, 1.6), CFrame.new(x, 0.2, 0.1), BLUE, Enum.Material.Neon)
	end
	local core = add(
		Vector3.one * 0.4,
		CFrame.new(0, 0.1, -4.3),
		ICE,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	local light = mk("PointLight", { Color = BLUE, Brightness = 0, Range = 14 }, core)
	gun.WorldPivot = CFrame.identity
	return gun, light, core
end

local GUN_LOOP_SKIP = 0.95 -- gun_fire.mp3: shooting is loud from 0.94 s

local function buildConfrontation(s: any)
	if s.Stage then
		return
	end
	local caseRoot, joeRoot = rootOf(s.CaseOh), rootOf(s.Joe)
	if not caseRoot or not joeRoot then
		return
	end
	restoreJoints(s)
	local folder = mk("Folder", { Name = "IncidentStage" }, Workspace)
	local st: any = { Folder = folder, T0 = os.clock(), Keys = {}, Progress = 0, Shown = 0 }
	s.Stage = st
	st.Gun, st.Light, st.Core = buildGun(folder)
	local back = CFrame.lookAt(
		joeRoot.Position,
		V3(caseRoot.Position.X, joeRoot.Position.Y, caseRoot.Position.Z)
	)
	st.JoeFrame = back
	for i = 1, 5 do
		local a = math.rad(-70 + (i - 1) * 35)
		local pos = (back * CFrame.new(math.sin(a) * 9, 1 + math.cos(a) * 4, 4)).Position
		local ring =
			part(folder, V3(0.15, 0.2, 0.2), RED, Enum.Material.Neon, Enum.PartType.Cylinder)
		local hole = part(
			folder,
			V3(0.2, 0.2, 0.2),
			RGB(5, 0, 2),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		ring.CFrame = CFrame.lookAt(pos, caseRoot.Position) * CFrame.Angles(0, math.pi / 2, 0)
		hole.CFrame = ring.CFrame
		TweenService
			:Create(ring, TweenInfo.new(0.6, Enum.EasingStyle.Back), { Size = V3(0.15, 4, 4) })
			:Play()
		TweenService
			:Create(hole, TweenInfo.new(0.6, Enum.EasingStyle.Back), { Size = V3(0.22, 3.2, 3.2) })
			:Play()
	end
	for i = 1, 36 do
		local a = rng:NextNumber(-1, 1) * 1.4
		table.insert(st.Keys, {
			Model = Keys.Get(1, folder),
			Home = V3(
				math.sin(a) * rng:NextNumber(4, 10),
				rng:NextNumber(-1, 6),
				rng:NextNumber(0.5, 4)
			),
			Born = os.clock() + i * 0.05,
			Flies = i > 20,
			Phase = rng:NextNumber(),
		})
	end
	-- fixed pools (nothing is created during the clash): slugs fly muzzle -> collision, casings drop from the gun
	st.Slugs, st.Casings, st.SlugCarry, st.CasingCarry = {}, {}, 0, 0
	for _ = 1, SLUG_POOL do
		local body = part(
			folder,
			V3(3.4, 1.3, 1.3) * SLUG_SCALE,
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		local tip = part(
			folder,
			V3(1.4, 0.9, 0.9) * SLUG_SCALE,
			COPPER,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		body.Transparency, tip.Transparency = 1, 1
		table.insert(st.Slugs, { Body = body, Tip = tip, Dist = 0, Live = false })
	end
	for _ = 1, CASING_POOL do
		local c =
			part(folder, V3(1, 0.36, 0.36), BRASS, Enum.Material.Metal, Enum.PartType.Cylinder)
		c.Transparency = 1
		table.insert(
			st.Casings,
			{ Part = c, T = 0, Pos = Vector3.zero, Vel = Vector3.zero, Live = false }
		)
	end
	st.Ball = part(folder, Vector3.one, ICE, Enum.Material.Neon, Enum.PartType.Ball)
	st.BallLight = mk("PointLight", { Color = ICE, Brightness = 0, Range = 24 }, st.Ball)
	st.Ball.Transparency = 1
	Keys.Sound("KeyRattle", joeRoot.Position)
	playClip(s, s.Joe, "joe", "ClashCommand")
	playClip(s, s.CaseOh, "caseoh", "GunCharge")
end

local function dropStage(s: any)
	local st = s.Stage
	if not st then
		return
	end
	s.Stage = nil
	for _, k in st.Keys do
		Keys.Release(k.Model)
	end
	st.Folder:Destroy()
end

local function stepStage(s: any, dt: number)
	local st = s.Stage
	local caseRoot, joeRoot = rootOf(s.CaseOh), rootOf(s.Joe)
	if not st or not caseRoot or not joeRoot then
		return
	end
	local now = os.clock()
	local origin = (caseRoot.CFrame * CFrame.new(0.9, -0.5, -1.2)).Position
	local aim = CFrame.lookAt(origin, joeRoot.Position)
	st.Gun:PivotTo(aim)
	local muzzle = (aim * CFrame.new(0, 0.1, -4.3)).Position
	local target = joeRoot.Position + (caseRoot.Position - joeRoot.Position).Unit * 2
	local charge = smooth((now - st.T0) / I.Confrontation)
	st.Light.Brightness = 1 + 7 * charge
	st.Core.Size = Vector3.one * (0.4 + 1.8 * charge)

	local win: string? = s.Winner
	local vt = if s.VictoryAt then now - s.VictoryAt else 0
	st.Shown += (st.Progress - st.Shown) * (1 - math.exp(-dt * 8))
	local p: number = st.Shown
	-- +1 = CaseOh winning: the collision is pushed toward Joe
	local u = 0.5 + 0.4 * p
	local diameter = 0.9 + 0.5 * math.max(p, 0)
	if win == "caseoh" then
		u = u + (1.05 - u) * smooth(vt / 1.2)
		diameter = 1.4 + 3.5 * smooth(vt / 1.2) * (1 - seg(vt, 2.2, 3))
		if vt > 1.2 and not st.Shattered then
			st.Shattered = true
			for _, k in st.Keys do
				k.Velocity =
					V3(rng:NextNumber(-30, 30), rng:NextNumber(5, 35), rng:NextNumber(-30, 30))
				k.Pos = k.Model:GetPivot().Position
			end
			Keys.Sound("KeyImpact", joeRoot.Position, 1.5)
			Keys.Sound("Boom", joeRoot.Position)
		end
	elseif win == "joe" then
		u *= 1 - smooth(vt / 1.8)
		diameter *= 1 - seg(vt, 1.2, 2)
	end
	local hit = muzzle:Lerp(target, u)
	local fighting = s.Fighting or win ~= nil
	local fade = if win and vt > 3 then 1 else 0
	local length = (hit - muzzle).Magnitude
	-- the stream: more rounds the harder CaseOh is winning; it stops when the clash is decided
	local firing = fighting and fade == 0 and win ~= "joe"
	if firing then
		st.SlugCarry += dt * (11 + 14 * math.max(p, 0) + (if win == "caseoh" then 10 else 0))
		st.CasingCarry += dt * 6
	end
	local dir = if length > 0.1 then (hit - muzzle).Unit else aim.LookVector
	while st.SlugCarry >= 1 do
		st.SlugCarry -= 1
		for _, sl in st.Slugs do
			if not sl.Live then
				sl.Live, sl.Dist = true, 0
				sl.Off = V3(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.5, 0.5), 0)
				break
			end
		end
	end
	st.SlugCarry = math.min(st.SlugCarry, 1)
	for _, sl in st.Slugs do
		local body, tip = sl.Body :: Part, sl.Tip :: Part
		if sl.Live then
			sl.Dist += SLUG_SPEED * dt
			if sl.Dist >= math.max(length, 9) or not fighting then -- never shorter than 9 studs so a losing stream is still seen
				sl.Live = false
				body.Transparency, tip.Transparency = 1, 1
				body.CFrame = CFrame.new(0, -500, 0)
				tip.CFrame = body.CFrame
				if firing then
					st.Pulse = now -- every slug that lands kicks the collision ball
				end
			else
				local at = muzzle + dir * sl.Dist
				local look = CFrame.lookAt(at, at + dir)
				local offset = look:VectorToWorldSpace(sl.Off)
				body.CFrame = CFrame.lookAt(at + offset, at + offset + dir)
					* CFrame.Angles(0, math.pi / 2, 0)
				tip.CFrame = body.CFrame * CFrame.new(2.4 * SLUG_SCALE, 0, 0)
				body.Transparency, tip.Transparency = 0, 0
			end
		end
	end
	while st.CasingCarry >= 1 do
		st.CasingCarry -= 1
		for _, c in st.Casings do
			if not c.Live then
				c.Live, c.T = true, 0
				c.Pos = (aim * CFrame.new(0.6, 0.3, -1.2)).Position
				c.Vel = aim:VectorToWorldSpace(
					V3(rng:NextNumber(6, 12), rng:NextNumber(6, 12), rng:NextNumber(-2, 3))
				)
				break
			end
		end
	end
	st.CasingCarry = math.min(st.CasingCarry, 1)
	for _, c in st.Casings do
		local cp = c.Part :: Part
		if c.Live then
			c.T += dt
			if c.T > 0.8 then
				c.Live = false
				cp.Transparency = 1
				cp.CFrame = CFrame.new(0, -500, 0)
			else
				local pos = c.Pos + c.Vel * c.T + V3(0, -40 * c.T * c.T, 0)
				cp.CFrame = CFrame.new(pos) * CFrame.Angles(c.T * 17, c.T * 11, c.T * 23)
				cp.Transparency = 0
			end
		end
	end
	local intensity = 0.5 + 0.5 * math.abs(p)
	local kick = if st.Pulse then math.max(0, 1 - (now - st.Pulse) / 0.08) else 0
	local flicker = if reducedFlashing() then 0 else math.noise(now * 18, 2) * 0.8 + kick
	st.Ball.Transparency = if fighting and fade == 0 then 0.25 else 1
	st.Ball.Size = Vector3.one * math.max(0.5, 2.2 + 2 * intensity + flicker)
	st.Ball.CFrame = CFrame.new(hit)
	st.Ball.Color = if p >= 0 then ICE:Lerp(BLUE, p) else ICE:Lerp(BRIGHT_RED, -p)
	st.BallLight.Color = st.Ball.Color
	st.BallLight.Brightness = if st.Ball.Transparency < 1 then 3 + 5 * intensity else 0

	for _, k in st.Keys do
		local model: Model = k.Model
		if k.Velocity then
			k.Velocity += V3(0, -60 * dt, 0)
			k.Pos += k.Velocity * dt
			model:PivotTo(CFrame.new(k.Pos) * CFrame.Angles(now * 9, now * 7, 0))
			if vt > 3 then
				Keys.Release(model)
				k.Gone = true
			end
		elseif not k.Gone then
			local home = (st.JoeFrame * CFrame.new(k.Home)).Position
				+ V3(0, math.sin(now * 2 + k.Phase * 6) * 0.3, 0)
			local pos = home
			if win == "joe" then
				pos = home:Lerp(
					caseRoot.Position + (k.Home :: Vector3) * 0.15,
					smooth((vt - k.Phase) / 1.2)
				)
			elseif fighting and k.Flies then
				pos = home:Lerp(hit, (now * (0.8 + intensity) + k.Phase) % 1)
			end
			if (pos - caseRoot.Position).Magnitude > 0.05 then
				model:PivotTo(
					CFrame.lookAt(
						pos,
						if k.Flies and fighting and not win then hit else caseRoot.Position
					) * CFrame.new(0, 0, (1 - smooth((now - k.Born) / 0.4)) * 4)
				)
			end
		end
	end
	if fighting and not win and not reducedShake() and s.Role then
		ImpactFrame.Shake(0.4 + intensity)
	end
end

-- ═════════════════════════ 3. participant cinematic ═════════════════════════
local function dropShip(cine: any)
	if cine.Ship then
		pcall(cine.Ship.Destroy, cine.Ship)
		cine.Ship = nil
	end
end

local function releaseCinematic(s: any)
	local cine = s.Cine
	if not cine then
		return
	end
	s.Cine = nil
	dropShip(cine)
	local cam = Workspace.CurrentCamera
	if cam then
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		cam.CameraType = Enum.CameraType.Custom
		if hum then
			cam.CameraSubject = hum
		end
		cam.FieldOfView = cine.SavedFov
	end
	player:SetAttribute("CinematicCamera", false)
	cine.Gui:Destroy()
end

local function startCinematic(s: any)
	local cam = Workspace.CurrentCamera
	if s.Cine or s.NoCinematic or not s.Role or not cam then
		return
	end
	local gui = screenGui("IncidentCinematic", 900)
	local cine: any = {
		Gui = gui,
		SavedFov = if cam.FieldOfView >= 50 and cam.FieldOfView <= 90 then cam.FieldOfView else 70,
	}
	cine.Black = mk("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, gui)
	cine.Card = label(gui, "", 0.5, 0.16, RGB(238, 236, 232), 12)
	cine.Noise = {}
	for _ = 1, 24 do
		table.insert(
			cine.Noise,
			mk("Frame", { BorderSizePixel = 0, Visible = false, ZIndex = 5 }, gui)
		)
	end
	s.Cine = cine
	player:SetAttribute("CinematicCamera", true)
	cam.CameraType = Enum.CameraType.Scriptable
end

local function makeShip(s: any)
	local cine = s.Cine
	dropShip(cine)
	if ShipScene then
		local ok, scene = pcall(ShipScene.Create, { CaseOhVariant = s.Role == "caseoh" })
		if ok then
			cine.Ship = scene
		else
			warn("[Incident] ship", scene)
		end
	end
end

-- returns the ship camera for a shot, or nil (title-card fallback)
local function shipShot(cine: any, name: string, dt: number): (CFrame?, number)
	if not cine.Ship then
		return nil, 70
	end
	local ok, cf, fov = pcall(function()
		cine.Ship:Step(dt)
		return cine.Ship:Shot(name)
	end)
	if ok then
		return cf, fov
	end
	warn("[Incident] ship shot", cf)
	dropShip(cine)
	return nil, 70
end

local function stepCinematic(s: any, dt: number)
	local cine = s.Cine
	local cam = Workspace.CurrentCamera
	if not cine or not cam then
		return
	end
	if failNext then
		failNext = false
		error("IncidentFail (dev)")
	end
	local caseRoot, joeRoot = rootOf(s.CaseOh), rootOf(s.Joe)
	if not caseRoot or not joeRoot then
		return
	end
	local now = os.clock()
	local t = now - s.StageAt
	local stage: string = s.Name
	local mine = s.Role
	local toJoe = (joeRoot.Position - caseRoot.Position).Unit
	local side = toJoe:Cross(Vector3.yAxis).Unit
	local mid = (caseRoot.Position + joeRoot.Position) / 2
	local cf = CFrame.lookAt(mid + side * 26 + V3(0, 7, 0), mid)
	local fov = 62
	local card = ""
	local black = 0 -- opacity
	local static = 0

	if stage == "Start" or stage == "Recognition" then
		local u = smooth(t / I.Recognition)
		local me = if mine == "caseoh" then caseRoot else joeRoot
		local forward = if mine == "caseoh" then toJoe else -toJoe
		local face = me.Position + V3(0, 1.8, 0)
		if t < I.Recognition * 0.65 then
			cf = CFrame.lookAt(face + forward * (7 - 2 * u) + side * 2.5, face)
		else
			local them = (if mine == "caseoh" then joeRoot else caseRoot).Position + V3(0, 1.2, 0)
			cf = CFrame.lookAt(them - forward * 7 + side * 1.5, them)
		end
		fov = 52
	elseif stage == "Flashback" then
		if t < 0.9 then
			black = 1
			card = "2011\nJUPITER INCIDENT"
			static = 1 - t / 0.9
		else
			local u = seg(t, 0.9, I.Flashback)
			local shots = if mine == "caseoh"
				then { "Jupiter", "Corridor", "Speed", "Unknown", "CaseOh", "Wide" }
				else { "Corridor", "Wide", "Joe", "Door" }
			local name = shots[math.clamp(math.floor(u * #shots) + 1, 1, #shots)]
			local shot, f = shipShot(cine, name, dt)
			if shot then
				cf, fov = shot, f
				if mine == "caseoh" then
					-- unstable, breathing
					local amp = if reducedShake() then 0.15 else 1
					fov += math.sin(now * 5) * 2.5 * amp
					cf *= CFrame.new(
						math.noise(now * 3, 1) * 0.5 * amp,
						math.sin(now * 5) * 0.2 * amp,
						0
					) * CFrame.Angles(0, 0, math.noise(now * 2, 5) * 0.12 * amp)
					static = 0.15
				else
					cf *= CFrame.new(0, 0, -u) -- calm slow drift
					if u > 0.75 and not cine.Locked then
						cine.Locked = true
						pcall(function()
							cine.Ship:Lock()
						end)
					end
				end
			else
				black = 1
				card = "2011\nJUPITER INCIDENT"
			end
		end
	elseif stage == "Confrontation" then
		local u = smooth(t / I.Confrontation)
		cf = CFrame.lookAt(
			mid + side * (14 + 14 * u) + toJoe * (-8 * (1 - u)) + V3(0, 3 + 4 * u, 0),
			mid
		)
		if t > I.Confrontation - 1.6 then
			card = "THE 2011 JUPITER INCIDENT"
		end
	elseif stage == "Victory" then
		if s.Winner == "caseoh" then
			if t > 2.6 then
				card = "CASEOH WINS\nTHE SURVIVOR"
				cf = CFrame.lookAt(
					caseRoot.Position + toJoe * 9 + V3(0, 2, 0),
					caseRoot.Position + V3(0, 1, 0)
				)
			end
		elseif t >= 6.8 then
			card = "JOE WINS\nTHE KEEPER PREVAILS"
			cf = CFrame.lookAt(
				joeRoot.Position - toJoe * 9 + V3(0, 2, 0),
				joeRoot.Position + V3(0, 1, 0)
			)
		elseif t >= 2 then
			-- ship memory: the escape attempt, then the door locks
			if not cine.Memory then
				cine.Memory = true
				cine.Locked = false
				makeShip(s)
			end
			local shot, f = shipShot(cine, if t < 3.8 then "Corridor" else "Door", dt)
			if shot then
				cf, fov = shot, f
				pcall(function()
					cine.Ship:Run(seg(t, 2.2, 4.8))
				end)
				if t >= 4.8 and not cine.Locked then
					cine.Locked = true
					pcall(function()
						cine.Ship:Lock()
					end)
				end
			else
				black = 1
			end
			if t >= 5.4 then
				card = "YOU NEVER HAD THE KEYS."
				if not cine.Said then
					cine.Said = true
					Keys.Sound("VoiceNeverHadTheKeys")
				end
			end
		end
	end

	if not cine.Ship or stage ~= "Flashback" then
		if not reducedShake() and s.Fighting then
			cf *= CFrame.new(math.noise(now * 24, 3) * 0.25, math.noise(now * 21, 8) * 0.25, 0)
		end
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = cf
	cam.FieldOfView = fov
	cine.Black.BackgroundTransparency = 1 - black
	cine.Card.Text = card
	if reducedFlashing() then
		static *= 0.3
	end
	for i, f in cine.Noise do
		f.Visible = i <= static * #cine.Noise
		if f.Visible and (not reducedFlashing() or rng:NextNumber() < 0.1) then
			f.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber())
			f.Size = UDim2.fromScale(rng:NextNumber(0.05, 0.5), rng:NextNumber(0.002, 0.015))
			f.BackgroundTransparency = rng:NextNumber(0.3, 0.75)
		end
	end
end

-- ═════════════════════════ sessions ═════════════════════════
local function teardown(s: any, aborted: boolean)
	if sessions[s.Id] ~= s then
		return
	end
	sessions[s.Id] = nil
	ended[s.Id] = true
	releaseCinematic(s)
	restoreJoints(s)
	for _, tr in s.Tracks do
		pcall(tr.Stop, tr, 0.2)
	end
	if s.HeldKey then
		Keys.Release(s.HeldKey)
		s.HeldKey = nil
	end
	if s.GunLoop then
		s.GunLoop:Destroy()
		s.GunLoop = nil
	end
	dropStage(s)
	fadeAtmosphere(s, if aborted then 0.2 else I.AtmosphereTail)
	if clash and clash.Id == s.Id then
		endClash()
	end
end

local function enter(s: any, stage: string, duration: number?, extra: any)
	s.Name = stage
	s.StageAt = os.clock()
	s.Deadline = os.clock() + (duration or 3) + 8
	s.Fighting = stage == "Active"
	if stage ~= "End" then
		startCinematic(s)
	end
	if stage == "Recognition" then
		playClip(s, s.Joe, "joe", "AwakenSmile")
		s.HeldKey = s.HeldKey or Keys.Get(1.2, Workspace)
		local root = rootOf(s.CaseOh)
		if root then
			Keys.Sound("KeyRattle", root.Position)
		end
	elseif stage == "Flashback" then
		restoreJoints(s)
		if s.Cine then
			makeShip(s)
		end
		Keys.Sound("Static")
	elseif
		stage == "Confrontation"
		or stage == "Countdown"
		or stage == "Active"
		or stage == "Victory"
	then
		if s.Cine then
			dropShip(s.Cine)
		end
		if s.HeldKey then
			Keys.Release(s.HeldKey)
			s.HeldKey = nil
		end
		buildConfrontation(s)
		if s.Stage and stage == "Countdown" then
			s.Stage.Progress = 0
		end
		if stage == "Confrontation" then
			notice(s, "I GOT A GUN!", 0.78, 0.05, ICE, 2.2)
			local root = rootOf(s.CaseOh)
			if root then
				sound(CaseAudio, "GunVoice", root, false, 1) -- "I GOT A GUN!" (first part only)
				sound(CaseAudio, "GunCharge", root, false, 1)
			end
		elseif stage == "Active" then
			playClip(s, s.Joe, "joe", "ClashStruggle")
			-- the minigun roars for the whole struggle
			local root = rootOf(s.CaseOh)
			if root and not s.GunLoop then
				local loop = sound(CaseAudio, "GunLoop", root, true, 1)
				if loop then
					-- the recording opens with a quiet spin-up; start (and wrap) where the shooting is loud
					loop.TimePosition = GUN_LOOP_SKIP
					loop.DidLoop:Connect(function()
						loop.TimePosition = GUN_LOOP_SKIP
					end)
				end
				s.GunLoop = loop
			end
		elseif stage == "Victory" then
			if s.GunLoop then
				s.GunLoop:Destroy()
				s.GunLoop = nil
			end
			s.Winner = extra
			s.VictoryAt = os.clock()
			local joeWon = extra == "joe"
			if joeWon then
				playClip(s, s.Joe, "joe", "ClashVictory")
			end
			if not s.Role then
				-- spectators get the result as a banner, with camera and control untouched
				local text = if joeWon
					then "JOE WINS - THE KEEPER PREVAILS"
					else "CASEOH WINS - THE SURVIVOR"
				task.delay(if joeWon then 5 else 2.6, function()
					if sessions[s.Id] == s and s.Air then
						notice(s, text, 0.2, 0.05, if joeWon then BRIGHT_RED else BLUE, 3)
					end
				end)
			end
		end
	end
end

local function onIncident(stage: string, caseoh: any, joe: any, id: any, a: any, b: any)
	if type(id) ~= "string" or ended[id] then
		return
	end
	local s = sessions[id]
	if stage == "End" then
		if s then
			teardown(s, a == true)
		end
		ended[id] = true
		return
	end
	if typeof(caseoh) ~= "Instance" or typeof(joe) ~= "Instance" then
		if not s then
			return
		end
	end
	if not s then
		local mine = player.Character
		s = {
			Id = id,
			CaseOh = caseoh,
			Joe = joe,
			Role = if caseoh == mine then "caseoh" elseif joe == mine then "joe" else nil,
			Name = "Start",
			StageAt = os.clock(),
			Deadline = os.clock() + 12,
			Tracks = {},
			Joints = {},
		}
		sessions[id] = s
		buildAtmosphere(s)
	end
	if stage == "Progress" then
		if type(a) == "number" then
			buildConfrontation(s) -- covers a missed stage event
			if s.Stage then
				s.Stage.Progress = math.clamp(a, -1, 1)
			end
			s.Deadline = math.max(s.Deadline, os.clock() + 8)
		end
		return
	end
	enter(s, stage, if type(a) == "number" then a else nil, b)
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "IncidentFail" then
		failNext = true
	elseif kind == "Incident" then
		local ok, err = pcall(onIncident, ...)
		if not ok then
			warn("[Incident]", err)
			local _, _, _, id = ...
			local s = sessions[id]
			if s then
				s.NoCinematic = true
				releaseCinematic(s)
			end
		end
	end
end)

local function stepWorld(s: any, dt: number)
	local now = os.clock()
	local air = s.Air
	local cam = Workspace.CurrentCamera
	if air and cam then
		local center = cam.CFrame.Position + V3(0.25, 0.55, -0.8).Unit * 2600
		for _, d in air.Discs do
			d.Part.CFrame = CFrame.new(center + V3(0, d.Y, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		end
		local root = rootOf(s.Joe)
		if root and now >= air.NextRattle then
			air.NextRattle = now + rng:NextNumber(1.2, 2.5)
			Keys.Sound("KeyRattle", root.Position)
		end
		if
			not s.Role
			and not reducedShake()
			and root
			and (cam.CFrame.Position - root.Position).Magnitude < 90
		then
			ImpactFrame.Shake(0.35)
		end
	end
	local hand = s.HeldKey and s.Joe and s.Joe:FindFirstChild("RightHand")
	local joeRoot = rootOf(s.Joe)
	if hand and joeRoot then
		local at = hand.Position + joeRoot.CFrame.LookVector * 0.8
		s.HeldKey:PivotTo(CFrame.lookAt(at, at + joeRoot.CFrame.LookVector))
	end
	if s.Name == "Recognition" and s.CaseOh then
		-- he hears the keys, turns toward them, then steps back
		local t = now - s.StageAt
		local root, c0 = joint(s, s.CaseOh, "LowerTorso", "Root")
		if root then
			local turned = 2.2 * (1 - smooth(seg(t, 0.6, 1.5)))
			root.C0 = CFrame.new(0, 0, 1.6 * smooth(seg(t, 1.9, 2.5)))
				* c0
				* CFrame.Angles(0, turned, 0)
		end
		local neck, n0 = joint(s, s.CaseOh, "Head", "Neck")
		if neck then
			neck.C0 = n0
				* CFrame.Angles(
					0,
					-0.9 * smooth(seg(t, 0.3, 0.7)) * (1 - smooth(seg(t, 0.8, 1.5))),
					0
				)
		end
	end
	stepStage(s, dt)
end

RunService:BindToRenderStep("Incident", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
	local okClash, errClash = pcall(stepClash, dt)
	if not okClash then
		warn("[Incident] clash hud", errClash)
	end
	for _, s in sessions do
		if os.clock() > s.Deadline then
			teardown(s, true)
			continue
		end
		local ok, err = pcall(stepWorld, s, dt)
		if not ok then
			warn("[Incident] world", err)
			dropStage(s)
		end
		local okCine, errCine = pcall(stepCinematic, s, dt)
		if not okCine then
			warn("[Incident] cinematic", errCine)
			s.NoCinematic = true
			releaseCinematic(s)
		end
	end
end)

-- death / respawn: hand back camera and input at once; the server resolves the clash
local function onCharacterGone()
	endClash()
	for _, s in sessions do
		s.NoCinematic = true
		releaseCinematic(s)
	end
end
local function watchCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") then
		hum.Died:Connect(onCharacterGone)
	end
end
player.CharacterRemoving:Connect(onCharacterGone)
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end
