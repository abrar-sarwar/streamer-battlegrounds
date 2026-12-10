--!strict
-- JUPITER 2011 departure cinematic (client presentation only). Every client renders its OWN window sequence from the
-- server-synced state timestamps; the ship interior is one shared room. Covers:
--   ship approach + engines (Warning milestones), the boarding beam, and the 26 s flight: Earth falling away,
--   acceleration, Jupiter growing in the windows, atmosphere entry with lightning, landing.
-- Fully local scenery (a camera-centred "sky box" with stars, an Earth disk and a banded Jupiter disk) that is
-- destroyed the moment the state leaves Boarding/Departure. A watchdog in JupiterEventUI clears overlays; this script
-- additionally self-destructs its scenery if no state update arrives (MaxClientLockSeconds).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(
	ReplicatedStorage:WaitForChild("Shared")
		:WaitForChild("Jupiter")
		:WaitForChild("JupiterEventConfig")
)
local folder = ReplicatedStorage:WaitForChild("JupiterRemotes")
local remote = folder:WaitForChild("Event") :: RemoteEvent
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local DEPART = Config.Travel.DepartureSeconds
local BOARD = Config.Travel.BoardingSeconds

local function new<T>(class: string, props: { [string]: any }, parent: Instance?): T
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	i.Parent = parent
	return i :: any
end

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end
local function seg(t: number, a: number, b: number): number -- 0..1 progress of t inside [a,b]
	return math.clamp((t - a) / (b - a), 0, 1)
end

-- ───────────── overlay (glow, lightning, captions) ─────────────
local gui = new(
	"ScreenGui",
	{ Name = "JupiterCinematics", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 55 },
	playerGui
) :: ScreenGui
local glow = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 120, 40),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
}, gui) :: Frame
new("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.5, 0.75),
		NumberSequenceKeypoint.new(1, 0.1),
	}),
}, glow)
local flash = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 244, 220),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 5,
}, gui) :: Frame
local caption = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 0.68),
	Size = UDim2.fromOffset(900, 40),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = Color3.fromRGB(236, 232, 226),
	TextSize = 26,
	Font = Enum.Font.GothamBold,
	TextTransparency = 1,
	TextStrokeTransparency = 0.5,
}, gui) :: TextLabel

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end
local function shakeScale(): number
	return (player:GetAttribute("ShakeScale") :: number?) or 1
end

local function showCaption(text: string)
	caption.Text = text
	caption.TextTransparency = 1
	TweenService:Create(caption, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	task.delay(3.2, function()
		if caption.Text == text then
			TweenService:Create(caption, TweenInfo.new(0.7), { TextTransparency = 1 }):Play()
		end
	end)
end

local function lightning()
	if fxScale() <= 0.25 then
		flash.BackgroundTransparency = 0.88 -- reduced effects: one soft, non-strobing tint instead of a flash
		TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		return
	end
	flash.BackgroundTransparency = 0.45
	TweenService:Create(
		flash,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

-- ───────────── ship exterior (visible over Earth) ─────────────
local shipBase: CFrame? = nil
local shipModel: Model? = nil
local shipT0 = 0.0 -- server time the ship became visible
local enginesOn = false

local function findShip()
	local m = Workspace:FindFirstChild("JupiterShip")
	if m and m:IsA("Model") then
		shipModel = m
		shipBase = m:GetPivot()
	end
end

local function lightEngines()
	enginesOn = true
	local ship = shipModel
	if not ship then
		return
	end
	for _, d in ship:GetDescendants() do
		if d:GetAttribute("Engine") then
			if d:IsA("BasePart") then
				d.Transparency = 0.05
			elseif d:IsA("ParticleEmitter") then
				d.Enabled = true
			end
		end
		if d:IsA("PointLight") and d.Parent and d.Parent:GetAttribute("Engine") then
			d.Brightness = 5
		end
	end
end

-- ───────────── beam ─────────────
local beams: { Instance } = {}
local function clearBeams()
	for _, b in beams do
		b:Destroy()
	end
	table.clear(beams)
end
local function raiseBeams()
	clearBeams()
	local f = new("Folder", { Name = "JupiterBeams" }, Workspace)
	table.insert(beams, f)
	for _, pl in Players:GetPlayers() do
		if pl:GetAttribute("JupiterParticipant") and pl.Character then
			local root = pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				new("Part", {
					Name = "Beam",
					Anchored = true,
					CanCollide = false,
					CanQuery = false,
					CastShadow = false,
					Material = Enum.Material.Neon,
					Color = Color3.fromRGB(255, 226, 150),
					Transparency = 0.55,
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(420, 11, 11),
					CFrame = CFrame.new(root.Position + Vector3.new(0, 200, 0))
						* CFrame.Angles(0, 0, math.rad(90)),
				}, f)
			end
		end
	end
	task.delay(BOARD, function()
		if f.Parent then
			f:Destroy()
		end
	end)
end

-- ───────────── sky box (Departure) ─────────────
local dome: Model? = nil
local earth: { Part: Part, Gui: BillboardGui }? = nil
local jupiter: { Part: Part, Gui: BillboardGui }? = nil
local stars: { { Part: Part, Dir: Vector3 } } = {}
local R = 200 -- farther backdrops were not drawn in Studio testing, so the sky stayed visible
local K = R / 1300 -- the planets were sized for a 1300-stud sky

local function disk(name: string, build: (Frame) -> ()): { Part: Part, Gui: BillboardGui }
	local part = new("Part", {
		Name = name,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Transparency = 1,
		Size = Vector3.one,
	}, dome)
	local g = new("BillboardGui", {
		Adornee = part,
		Size = UDim2.fromScale(100, 100),
		AlwaysOnTop = false,
		LightInfluence = 0,
		MaxDistance = 1e6,
	}, part) :: BillboardGui
	local circle = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, g) :: Frame
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, circle)
	build(circle)
	return { Part = part, Gui = g }
end

local function buildDome()
	if dome then
		return
	end
	dome = new("Model", { Name = "JupiterSkyBox" }, Workspace)
	-- six inward-facing black plates so the daytime sky never shows through the observation windows
	for _, d in
		{
			Vector3.xAxis,
			-Vector3.xAxis,
			Vector3.yAxis,
			-Vector3.yAxis,
			Vector3.zAxis,
			-Vector3.zAxis,
		}
	do
		new("Part", {
			Name = "Plate",
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
			Color = Color3.fromRGB(2, 2, 6),
			Material = Enum.Material.SmoothPlastic,
			Size = Vector3.new(R * 2.6, R * 2.6, 4),
			CFrame = CFrame.lookAt(d * (R * 1.3), Vector3.zero),
		}, dome)
	end
	local rng = Random.new(2011)
	for _ = 1, 220 do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1))
		if dir.Magnitude > 0.2 then
			dir = dir.Unit
			local s = rng:NextNumber(1.5, 4.5)
			local p = new("Part", {
				Name = "Star",
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Material = Enum.Material.Neon,
				Color = Color3.fromRGB(rng:NextInteger(190, 255), rng:NextInteger(200, 255), 255),
				Size = Vector3.new(s, s, s),
			}, dome)
			table.insert(stars, { Part = p, Dir = dir })
		end
	end
	earth = disk("Earth", function(c)
		c.BackgroundColor3 = Color3.fromRGB(34, 98, 190)
		for _, land in
			{
				{ 0.25, 0.2, 0.3, 0.25, 20 },
				{ 0.55, 0.45, 0.28, 0.3, -30 },
				{ 0.3, 0.62, 0.2, 0.18, 10 },
			}
		do
			local f = new("Frame", {
				Position = UDim2.fromScale(land[1], land[2]),
				Size = UDim2.fromScale(land[3], land[4]),
				Rotation = land[5],
				BackgroundColor3 = Color3.fromRGB(64, 150, 78),
				BorderSizePixel = 0,
			}, c)
			new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
		end
		for _, cl in { { 0.1, 0.35 }, { 0.5, 0.15 }, { 0.6, 0.7 } } do
			local f = new("Frame", {
				Position = UDim2.fromScale(cl[1], cl[2]),
				Size = UDim2.fromScale(0.35, 0.07),
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
			}, c)
			new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
		end
		local shade = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
		}, c)
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.85),
				NumberSequenceKeypoint.new(0.6, 0.9),
				NumberSequenceKeypoint.new(1, 0.1),
			}),
			Rotation = 20,
		}, shade)
		new(
			"UIStroke",
			{ Color = Color3.fromRGB(140, 200, 255), Thickness = 6, Transparency = 0.4 },
			c
		)
	end)
	jupiter = disk("Jupiter", function(c)
		c.BackgroundColor3 = Color3.fromRGB(190, 120, 70)
		local bands = {
			{ 0.08, 0.1, 150, 96, 60 },
			{ 0.18, 0.08, 214, 150, 100 },
			{ 0.26, 0.12, 170, 80, 50 },
			{ 0.38, 0.1, 232, 188, 140 },
			{ 0.48, 0.1, 150, 70, 44 },
			{ 0.58, 0.12, 220, 160, 110 },
			{ 0.7, 0.09, 168, 90, 56 },
			{ 0.8, 0.1, 206, 142, 96 },
			{ 0.9, 0.1, 130, 76, 52 },
		}
		for _, b in bands do
			new("Frame", {
				Position = UDim2.fromScale(0, b[1]),
				Size = UDim2.fromScale(1, b[2]),
				BackgroundColor3 = Color3.fromRGB(b[3], b[4], b[5]),
				BorderSizePixel = 0,
			}, c)
		end
		local spot = new("Frame", {
			Position = UDim2.fromScale(0.55, 0.56),
			Size = UDim2.fromScale(0.22, 0.12),
			BackgroundColor3 = Color3.fromRGB(178, 52, 34),
			BorderSizePixel = 0,
		}, c)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, spot)
		local shade = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
		}, c)
		new("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.05),
				NumberSequenceKeypoint.new(0.55, 0.85),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Rotation = 200,
		}, shade)
	end)
end

local function destroyDome()
	if dome then
		dome:Destroy()
	end
	dome, earth, jupiter = nil, nil, nil
	table.clear(stars)
end

-- ───────────── per-frame ─────────────
local state = "Idle"
local stateEnds: number? = nil
local lastMsg = os.clock()
local nextBolt = 0.0
local camOffsetOn = false

local function setCamShake(amount: number)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if amount > 0 and shakeScale() > 0 then
		local k = amount * shakeScale()
		hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
		camOffsetOn = true
	elseif camOffsetOn then
		hum.CameraOffset = Vector3.zero
		camOffsetOn = false
	end
end

local lastCaption = ""
local function captionAt(t: number)
	local want = ""
	if t > 1 and t < 5 then
		want = "LEAVING EARTH"
	elseif t > 10 and t < 13 then
		want = "ACCELERATING"
	elseif t > 13.5 and t < 17 then
		want = "JUPITER: 2011"
	elseif t > 18.5 and t < 22 then
		want = "ATMOSPHERIC ENTRY"
	elseif t > 23.5 and t < 26 then
		want = "LANDING"
	end
	if want ~= "" and want ~= lastCaption then
		showCaption(want)
	end
	lastCaption = want
end

RunService.RenderStepped:Connect(function()
	local cam = Workspace.CurrentCamera
	-- ship approach over Earth: starts high, settles at the hover point, gentle sway
	if shipBase and shipModel and shipModel.Parent then
		local base = shipBase :: CFrame
		local elapsed = Workspace:GetServerTimeNow() - shipT0
		local from = (shipModel:GetAttribute("ApproachFrom") :: number?) or 900
		local k = ease(elapsed / 8)
		local sway = math.sin(os.clock() * 0.7) * 3
		shipModel:PivotTo(base * CFrame.new(0, (1 - k) * from + sway, (1 - k) * -from * 0.6))
	end
	if not cam then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if state == "Boarding" and stateEnds then
		-- beam pulse + faint rumble
		setCamShake(0.05)
		if #beams == 0 then
			raiseBeams()
		end
		for _, b in beams do
			for _, p in b:GetChildren() do
				if p:IsA("BasePart") then
					p.Transparency = 0.45 + 0.15 * math.sin(os.clock() * 8)
				end
			end
		end
	elseif state == "Departure" and stateEnds then
		buildDome()
		local t = (DEPART - math.max(0, stateEnds - now)) * 26 / DEPART -- the sequence is authored on a 26 s clock
		local d = dome :: Model
		d:PivotTo(CFrame.new(cam.CFrame.Position))
		local pos = cam.CFrame.Position
		-- Earth: huge and close, falling away
		if earth then
			local e = earth :: { Part: Part, Gui: BillboardGui }
			local dir = Vector3.new(0.12, -0.5, -0.86).Unit
			local size = lerp(2400, 140, ease(seg(t, 0, 13)))
			e.Part.Position = pos + dir * (1100 * K)
			e.Gui.Size = UDim2.fromScale(size * K, size * K)
			e.Gui.Enabled = t < 14
		end
		if jupiter then
			local j = jupiter :: { Part: Part, Gui: BillboardGui }
			local dir = Vector3.new(0.1, 0.12, -1).Unit
			local size = lerp(30, 2600, ease(seg(t, 11, 22)))
			j.Part.Position = pos + dir * (1150 * K)
			j.Gui.Size = UDim2.fromScale(size * K, size * K)
			j.Gui.Enabled = t > 10.5
		end
		-- stars stream past faster during acceleration
		local speed = lerp(0, 1, ease(seg(t, 5, 12))) * (1 - ease(seg(t, 22, 26)))
		for _, s in stars do
			local dir = s.Dir
			-- streak: stretch toward the direction of travel (-Z looking out of the windows)
			local streak = 1 + speed * 14
			s.Part.Size = Vector3.new(2.5, 2.5, 2.5 * streak) * K
			s.Part.CFrame =
				CFrame.lookAt(pos + dir * (R * 0.9), pos + dir * (R * 0.9) + Vector3.zAxis)
		end
		-- atmosphere entry: orange glow, lightning, shake
		local entry = ease(seg(t, 17.5, 22)) * (1 - ease(seg(t, 24, 26)))
		glow.Visible = entry > 0.01
		glow.BackgroundTransparency = 1 - entry * 0.55 * math.max(fxScale(), 0.4)
		setCamShake(0.05 + 0.12 * speed + 0.3 * entry)
		if entry > 0.2 and os.clock() > nextBolt then
			lightning()
			nextBolt = os.clock() + 0.5 + math.random() * 1.3
		end
		captionAt(t)
	else
		if dome then
			destroyDome()
		end
		if glow.Visible then
			glow.Visible = false
		end
		if camOffsetOn and state ~= "Warning" then
			setCamShake(0)
		end
	end
	-- scenery never outlives the server's silence
	if (dome or #beams > 0) and os.clock() - lastMsg > Config.Safety.MaxClientLockSeconds then
		state = "Idle"
		destroyDome()
		clearBeams()
	end
end)

remote.OnClientEvent:Connect(function(kind: string, a: any, b: any)
	lastMsg = os.clock()
	if kind == "State" then
		state = a
		stateEnds = b
		if a ~= "Boarding" then
			clearBeams()
		end
		if a == "Idle" or a == "Cooldown" then
			shipModel, shipBase = nil, nil
			enginesOn = false
		end
	elseif kind == "Milestone" then
		if a == "ShipVisible" then
			shipT0 = if type(b) == "number" then b else Workspace:GetServerTimeNow()
			task.spawn(function()
				for _ = 1, 50 do
					findShip()
					if shipModel then
						break
					end
					task.wait(0.1)
				end
				if enginesOn then
					lightEngines()
				end
			end)
		elseif a == "EnginesOn" then
			lightEngines()
		end
	elseif kind == "Reset" then
		state = "Idle"
		stateEnds = nil
		shipModel, shipBase = nil, nil
		enginesOn = false
		destroyDome()
		clearBeams()
		glow.Visible = false
		setCamShake(0)
	end
end)
