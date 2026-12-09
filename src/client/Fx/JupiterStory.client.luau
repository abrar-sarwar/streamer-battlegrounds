--!strict
-- Jupiter ending cinematic (client only): Mateo's fall, CaseOh, the letters J-O-E in the dust, Joe on his spire,
-- the world collapsing, the float up and the fall back to Earth, plus the shorter defeat scene. The server runs the
-- timeline and sends "Story" cues; this script owns only cameras, subtitles and cosmetic effects. Every camera
-- shot is routed through JupiterCine, which always hands the camera back (end of scene, shot cap, or Reset).
-- LORE: Joe is only revealed here, at the very end. Joe's look comes from the existing JoeLook module.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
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
local Cine =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("JupiterCine") :: ModuleScript) :: any
local JoeLook =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("JoeLook") :: ModuleScript) :: any
local JoeKeys =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("JoeKeys") :: ModuleScript) :: any -- Joe's key sounds
local folder = ReplicatedStorage:WaitForChild("JupiterRemotes")
local fx = folder:WaitForChild("Fx") :: RemoteEvent
local event = folder:WaitForChild("Event") :: RemoteEvent
local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(240, 190, 80)
local WHITE = Color3.fromRGB(236, 232, 226)
local O = Config.World.Origin
local PERCH = Vector3.new(O.X + 300, O.Y + 175, O.Z - 1190)

local root = Instance.new("Folder")
root.Name = "JupiterStoryFx"
root.Parent = Workspace

local gui = Instance.new("ScreenGui")
gui.Name = "JupiterStoryGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 59
gui.Parent = player:WaitForChild("PlayerGui")

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function label(props: { [string]: any }): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = WHITE
	t.TextStrokeTransparency = 0.4
	for k, v in props do
		(t :: any)[k] = v
	end
	t.Parent = gui
	return t
end

-- letterbox bars + subtitle
local barT = Instance.new("Frame")
barT.Size = UDim2.fromScale(1, 0)
barT.BackgroundColor3 = Color3.new(0, 0, 0)
barT.BorderSizePixel = 0
barT.Parent = gui
local barB = barT:Clone()
barB.AnchorPoint = Vector2.new(0, 1)
barB.Position = UDim2.fromScale(0, 1)
barB.Parent = gui
local function letterbox(on: boolean)
	local h = if on then 70 else 0
	TweenService:Create(barT, TweenInfo.new(0.6), { Size = UDim2.new(1, 0, 0, h) }):Play()
	TweenService:Create(barB, TweenInfo.new(0.6), { Size = UDim2.new(1, 0, 0, h) }):Play()
end

local subtitle = label({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -90),
	Size = UDim2.fromOffset(1000, 40),
	Text = "",
	TextSize = 28,
	TextTransparency = 1,
})
local function say(speaker: string, line: string, seconds: number)
	subtitle.Text = `{speaker}:  "{line}"`
	subtitle.TextTransparency = 1
	TweenService:Create(subtitle, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	task.delay(seconds, function()
		if subtitle.Text:find(line, 1, true) then
			TweenService:Create(subtitle, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
	end)
end

local white = Instance.new("Frame")
white.Size = UDim2.fromScale(1, 1)
white.BackgroundColor3 = Color3.fromRGB(255, 240, 200)
white.BackgroundTransparency = 1
white.BorderSizePixel = 0
white.ZIndex = 20
white.Parent = gui

local function burst(pos: Vector3, color: Color3, count: number, speed: number, size: number?)
	local n = math.floor(count * math.clamp(fxScale(), 0.2, 1))
	local a = Instance.new("Part")
	a.Anchored, a.CanCollide, a.CanQuery, a.Transparency, a.Size =
		true, false, false, 1, Vector3.one
	a.Position = pos
	a.Parent = root
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size or 2),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Lifetime = NumberRange.new(0.8, 1.8)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(70, 70)
	e.Rate = 0
	e.Parent = a
	e:Emit(math.max(n, 1))
	Debris:AddItem(a, 2.5)
end

local function bossModel(): Model?
	local m = Workspace:FindFirstChild("MateoBoss")
	return if m and m:IsA("Model") then m else nil
end
local function storyActor(name: string): Model?
	local f = Workspace:FindFirstChild("JupiterStory")
	local m = f and f:FindFirstChild(name)
	return if m and m:IsA("Model") then m else nil
end

local token = 0
local center = Vector3.zero
local forward = Vector3.zAxis
local joeLook: any = nil
local lightingTween: ColorCorrectionEffect? = nil

local function tint(color: Color3, brightness: number, seconds: number)
	local effect = lightingTween
	if not effect then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "JupiterStoryTint"
		created.Parent = Lighting
		lightingTween = created
		effect = created
	end
	TweenService:Create(
		effect :: ColorCorrectionEffect,
		TweenInfo.new(seconds),
		{ TintColor = color, Brightness = brightness }
	):Play()
end

local function right(): Vector3
	return forward:Cross(Vector3.yAxis).Unit
end

-- ───────────── scenes ─────────────
local function scene(n: number, startTime: number, c: Vector3, f: Vector3)
	token += 1
	local mine = token
	center, forward = c, f
	letterbox(true)
	local function e(): number
		return math.max(0, Workspace:GetServerTimeNow() - startTime)
	end
	if n == 1 then
		tint(Color3.fromRGB(190, 170, 160), -0.12, 3)
		Cine.Shot(function()
			local t = e()
			local r = right()
			local from = center + forward * 70 + r * 52 + Vector3.new(0, 30 - t * 0.6, 0)
			return CFrame.lookAt(from - forward * (t * 1.2), center + Vector3.new(0, 15, 0)), 58
		end, 30, 1.2)
	elseif n == 2 then
		Cine.Shot(function()
			local actor = storyActor("CaseOhActor")
			local t = e()
			if actor and t < 9 then
				local p = actor:GetPivot().Position
				local r = (center - p)
				local side = Vector3.new(-r.Z, 0, r.X)
				side = if side.Magnitude > 0.1 then side.Unit else right()
				return CFrame.lookAt(p + side * 22 + Vector3.new(0, 5, 0), p + Vector3.new(0, 3, 0)),
					55
			end
			return CFrame.lookAt(
				center + forward * 48 + right() * 22 + Vector3.new(0, 9, 0),
				center + forward * 14 + Vector3.new(0, 11, 0)
			),
				50
		end, 40, 0.9)
	elseif n == 3 then
		Cine.Shot(function()
			local t = e()
			local k = math.clamp(t / 12, 0, 1)
			local letters = center + forward * 24
			local from = (center + forward * 70 + Vector3.new(0, 34, 0)):Lerp(
				letters + forward * 20 + Vector3.new(0, 15, 0),
				k * k * (3 - 2 * k)
			)
			return CFrame.lookAt(from, letters + Vector3.new(0, 0, 0)), 50 - 8 * k
		end, 40, 1.4)
	elseif n == 4 then
		Cine.Shot(function()
			local t = e()
			local landed = center + forward * 38
			if t < 3.5 then
				return CFrame.lookAt(landed + Vector3.new(7, 6, 7), landed), 40
			end
			-- the camera lifts and pans to the spire where Joe stands
			local k = math.clamp((t - 3.5) / 5, 0, 1)
			local s = k * k * (3 - 2 * k)
			local look = landed:Lerp(PERCH + Vector3.new(0, 6, 0), s)
			return CFrame.lookAt(center + forward * 90 + Vector3.new(0, 30 + 10 * s, 0), look),
				56 - 18 * s
		end, 40, 1.2)
	end
	task.delay(45, function()
		if token == mine and n ~= 4 then
			Cine.End()
		end
	end)
end

-- ───────────── Joe, the collapse ─────────────
local function joeAppears(model: Model)
	if joeLook then
		pcall(function()
			joeLook.Destroy()
		end)
	end
	local ok, look = pcall(function()
		return JoeLook.Apply(model)
	end)
	if ok then
		joeLook = look
	else
		warn("[Jupiter] could not dress Joe: " .. tostring(look))
	end
	burst(model:GetPivot().Position, GOLD, 50, 40, 3)
end

local function symbol(seconds: number)
	-- a massive gold-and-black sigil over the planet: concentric rings and keys, slowly turning
	local parts: { Part } = {}
	local c = Vector3.new(O.X, O.Y + 900, O.Z - 800)
	for i = 1, 4 do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CastShadow = true, false, false, false
		p.Shape = Enum.PartType.Cylinder
		p.Material = Enum.Material.Neon
		p.Color = if i % 2 == 0 then Color3.fromRGB(10, 8, 12) else GOLD
		p.Transparency = 0.35
		p.Size = Vector3.new(6, 700 - i * 120, 700 - i * 120)
		p.CFrame = CFrame.new(c)
			* CFrame.Angles(0, 0, math.rad(90))
			* CFrame.Angles(math.rad(-20), 0, 0)
		p.Parent = root
		table.insert(parts, p)
	end
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > seconds + 14 then
			conn:Disconnect()
			for _, p in parts do
				p:Destroy()
			end
			return
		end
		for i, p in parts do
			p.CFrame = CFrame.new(c)
				* CFrame.Angles(0, math.rad(t * 8 * (if i % 2 == 0 then 1 else -1)), math.rad(90))
				* CFrame.Angles(math.rad(-20), 0, 0)
		end
	end)
end

local function distort(seconds: number)
	tint(Color3.fromRGB(255, 190, 120), -0.3, 2)
	symbol(seconds)
	local t0 = os.clock()
	task.spawn(function()
		while os.clock() - t0 < seconds and token >= 0 do
			if fxScale() > 0.25 and math.random() < 0.3 then
				white.BackgroundTransparency = 0.85
				TweenService:Create(white, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
					:Play()
			end
			task.wait(0.4)
		end
	end)
end

local function collapse(seconds: number)
	tint(Color3.fromRGB(255, 170, 70), -0.2, 1.5)
	local t0 = os.clock()
	task.spawn(function()
		while os.clock() - t0 < seconds do
			local boss = bossModel()
			local base = if boss then boss:GetPivot().Position else center
			for _ = 1, 3 do
				local a = math.random() * 6.28
				burst(
					base
						+ Vector3.new(
							math.cos(a) * math.random(20, 160),
							2,
							math.sin(a) * math.random(20, 160)
						),
					if math.random() < 0.5 then GOLD else Color3.fromRGB(10, 8, 12),
					24,
					60,
					4
				)
			end
			task.wait(0.35)
		end
	end)
end

-- ───────────── return to Earth ─────────────
local function ascend()
	letterbox(false)
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local t0 = os.clock()
	Cine.Shot(function()
		local t = os.clock() - t0
		local p = if rootPart and rootPart.Parent then rootPart.Position else center
		local shakeAmp = (player:GetAttribute("ShakeScale") :: number?) or 1
		local j = Vector3.new(math.noise(t * 7, 1) * 1.4, math.noise(t * 7, 5) * 1.4, 0)
			* shakeAmp
			* (0.4 + t * 0.15)
		return CFrame.lookAt(p + Vector3.new(0, 7, 20) + j, p) * CFrame.Angles(
			0,
			0,
			math.noise(t * 3, 9) * 0.05 * shakeAmp * t / 3
		),
			70 + t * 2
	end, 12, 1)
	for i = 1, 8 do
		task.delay(i * 0.55, function()
			if Cine.IsActive() then
				white.BackgroundTransparency = if fxScale() > 0.25 then 0.8 else 0.95
				TweenService:Create(white, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
					:Play()
			end
		end)
	end
end

local function whiteOut(seconds: number)
	white.BackgroundTransparency = 0
	TweenService:Create(white, TweenInfo.new(seconds), { BackgroundTransparency = 1 }):Play()
end

local function fall(startTime: number, seconds: number)
	-- Earth is visible below: stop the Jupiter look and follow the descent from above
	tint(Color3.new(1, 1, 1), 0, 1)
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	Cine.Shot(function()
		local p = if rootPart and rootPart.Parent then rootPart.Position else center
		local t = math.max(0, Workspace:GetServerTimeNow() - startTime)
		local k = math.clamp(t / seconds, 0, 1)
		return CFrame.lookAt(p + Vector3.new(0, 14 - 8 * k, 26 - 8 * k), p - Vector3.new(0, 4, 0)),
			70
	end, seconds + 3, 0.5)
	task.delay(seconds + 0.4, function()
		Cine.End()
		burst(
			(rootPart and rootPart.Position or center) - Vector3.new(0, 3, 0),
			Color3.fromRGB(190, 150, 90),
			60,
			50,
			4
		)
	end)
end

local function defeat(startTime: number, bossPos: Vector3)
	letterbox(true)
	tint(Color3.fromRGB(255, 120, 90), -0.25, 2)
	Cine.Shot(function()
		local t = math.max(0, Workspace:GetServerTimeNow() - startTime)
		local k = math.clamp(t / 7, 0, 1)
		return CFrame.lookAt(
			bossPos + Vector3.new(80 - 40 * k, 20, 140 - 50 * k),
			bossPos + Vector3.new(0, 24 + 6 * k, 0)
		),
			60
	end, 12, 1)
	task.delay(7, function()
		Cine.End()
		letterbox(false)
	end)
end

-- ───────────── cue routing ─────────────
fx.OnClientEvent:Connect(function(kind: string, cue: any, a: any, b: any, c: any, d: any)
	if kind ~= "Story" then
		return
	end
	if cue == "Scene" then
		scene(a, b, c, d)
	elseif cue == "Line" then
		say(a, b, c)
	elseif cue == "KeysFall" then
		burst(a, GOLD, 90, 30, 3)
		JoeKeys.Sound("KeyRattle", a, 1.2)
	elseif cue == "Letter" then
		burst(b, GOLD, 40, 25, 2)
		JoeKeys.Sound("KeyImpact", b, 0.8)
	elseif cue == "Silence" then
		tint(Color3.fromRGB(150, 150, 160), -0.25, 2)
	elseif cue == "KeyLanded" then
		burst(a, GOLD, 40, 30, 2)
		JoeKeys.Sound("KeyImpact", a, 1.2)
		white.BackgroundTransparency = 0.85
		TweenService:Create(white, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
	elseif cue == "JoeAppears" then
		if typeof(a) == "Instance" and a:IsA("Model") then
			JoeKeys.Sound("KeyBoom", a:GetPivot().Position, 1)
			joeAppears(a)
		end
	elseif cue == "Distort" then
		distort(a)
	elseif cue == "Collapse" then
		collapse(a)
	elseif cue == "Ascend" then
		ascend()
	elseif cue == "WhiteOut" then
		whiteOut(a)
	elseif cue == "Fall" then
		fall(a, b)
	elseif cue == "DefeatScene" then
		defeat(a, b)
	end
end)

-- cleanup: the server's Reset (and nothing else) drops everything this script owns
event.OnClientEvent:Connect(function(kind: string)
	if kind ~= "Reset" then
		return
	end
	token += 1
	Cine.End()
	letterbox(false)
	subtitle.TextTransparency = 1
	white.BackgroundTransparency = 1
	if joeLook then
		pcall(function()
			joeLook.Destroy()
		end)
		joeLook = nil
	end
	if lightingTween then
		lightingTween:Destroy()
		lightingTween = nil
	end
	for _, c in root:GetChildren() do
		c:Destroy()
	end
end)
