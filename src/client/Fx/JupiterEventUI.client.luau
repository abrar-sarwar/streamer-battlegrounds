--!strict
-- JUPITER 2011 client presentation (Phase 1): emergency-broadcast warning + 30 s countdown, screen fade,
-- Jupiter atmosphere tint, end cards, developer notices. Presentation only: the server decides everything and the
-- client sends nothing back. Every overlay has a watchdog (Config.Safety.MaxClientLockSeconds) and the server's
-- "Reset" clears all of it, so nothing here can leave a player with a stuck screen.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Jupiter"):WaitForChild("JupiterEventConfig"))
local Rules = require(Shared:WaitForChild("Jupiter"):WaitForChild("EventRules"))
local folder = ReplicatedStorage:WaitForChild("JupiterRemotes")
local remote = folder:WaitForChild("Event") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local RED = Color3.fromRGB(150, 12, 18)
local BRIGHT_RED = Color3.fromRGB(255, 52, 44)
local GOLD = Color3.fromRGB(214, 168, 72)
local WHITE = Color3.fromRGB(236, 232, 226)

local function new<T>(class: string, props: { [string]: any }, parent: Instance?): T
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	i.Parent = parent
	return i :: any
end

local gui = new("ScreenGui", {
	Name = "JupiterEvent",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 60,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui) :: ScreenGui

-- ───────────── edge vignette (dark red emergency light) ─────────────
local vignette = new(
	"Frame",
	{ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false },
	gui
) :: Frame
local edges = {}
for _, e in
	{
		{ "T", UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0), 90 },
		{ "B", UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0.78), 270 },
	}
do
	local f = new(
		"Frame",
		{ Name = e[1], Size = e[2], Position = e[3], BackgroundColor3 = RED, BorderSizePixel = 0 },
		vignette
	) :: Frame
	new("UIGradient", {
		Rotation = e[4],
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, f)
	table.insert(edges, f)
end

-- ───────────── warning panel ─────────────
local panel = new("Frame", {
	Name = "Warning",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.06),
	Size = UDim2.fromOffset(640, 190),
	BackgroundTransparency = 1,
	Visible = false,
}, gui) :: Frame
local function label(
	text: string,
	y: number,
	h: number,
	size: number,
	color: Color3,
	font: Enum.Font
): TextLabel
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, h),
		Text = text,
		TextColor3 = color,
		TextSize = size,
		Font = font,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		TextStrokeTransparency = 0.35,
	}, panel)
end
local title = label("JUPITER 2011", 0, 26, 22, BRIGHT_RED, Enum.Font.GothamBlack)
title.TextTransparency = 0
label("WARNING: STAY CLEAR OF INBOUND", 28, 24, 17, WHITE, Enum.Font.GothamBold)
local countdown = label("00:30", 54, 84, 76, WHITE, Enum.Font.Code)
local status = label("", 142, 22, 15, GOLD, Enum.Font.Code)
local bar = new("Frame", {
	Position = UDim2.fromOffset(120, 172),
	Size = UDim2.fromOffset(400, 3),
	BackgroundColor3 = Color3.fromRGB(40, 8, 10),
	BorderSizePixel = 0,
}, panel) :: Frame
local barFill = new(
	"Frame",
	{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = BRIGHT_RED, BorderSizePixel = 0 },
	bar
) :: Frame

-- ───────────── fade + end card + notice ─────────────
local fade = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 50,
}, gui) :: Frame
local card = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(900, 80),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = WHITE,
	TextSize = 44,
	Font = Enum.Font.GothamBlack,
	TextTransparency = 1,
	ZIndex = 51,
}, gui) :: TextLabel
local notice = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 0.82),
	Size = UDim2.fromOffset(700, 24),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = GOLD,
	TextSize = 16,
	Font = Enum.Font.Code,
	TextStrokeTransparency = 0.5,
}, gui) :: TextLabel

-- ───────────── wave banner, transmission, counter, spectate ─────────────
local banner = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.2),
	Size = UDim2.fromOffset(900, 56),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = WHITE,
	TextSize = 48,
	Font = Enum.Font.GothamBlack,
	TextTransparency = 1,
	TextStrokeTransparency = 0.4,
}, gui) :: TextLabel
local bannerSub = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.2),
	Size = UDim2.fromOffset(900, 28),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = GOLD,
	TextSize = 22,
	Font = Enum.Font.GothamBold,
	TextTransparency = 1,
}, gui) :: TextLabel
bannerSub.Position = UDim2.new(0.5, 0, 0.2, 58)
local transmission = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.31),
	Size = UDim2.fromOffset(900, 24),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = BRIGHT_RED,
	TextSize = 18,
	Font = Enum.Font.Code,
	TextTransparency = 1,
}, gui) :: TextLabel
local counter = new("TextLabel", {
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0, 18, 0.4, 0),
	Size = UDim2.fromOffset(260, 40),
	BackgroundTransparency = 1,
	Text = "",
	TextColor3 = WHITE,
	TextSize = 15,
	Font = Enum.Font.Code,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextStrokeTransparency = 0.5,
	Visible = false,
}, gui) :: TextLabel
local spectate = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 0.94),
	Size = UDim2.fromOffset(900, 30),
	BackgroundTransparency = 1,
	Text = "SPECTATING: YOU RETURN WHEN THE WAVE ENDS",
	TextColor3 = GOLD,
	TextSize = 20,
	Font = Enum.Font.GothamBold,
	TextStrokeTransparency = 0.4,
	Visible = false,
}, gui) :: TextLabel

local function flashText(lbl: TextLabel, text: string, seconds: number)
	lbl.Text = text
	lbl.TextTransparency = 1
	TweenService:Create(lbl, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
	task.delay(seconds, function()
		if lbl.Text == text then
			TweenService:Create(lbl, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end)
end

-- ───────────── state ─────────────
local state = "Idle"
local endsAt: number? = nil
local onJupiter = false
local lastServerMsg = os.clock()
local savedLighting: { [string]: any }? = nil
local tint: ColorCorrectionEffect? = nil
local shaking = false
local noticeSeq = 0

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function setFade(toBlack: boolean, seconds: number)
	TweenService:Create(
		fade,
		TweenInfo.new(math.max(0.01, seconds)),
		{ BackgroundTransparency = if toBlack then 0 else 1 }
	):Play()
end

local function setJupiterLook(on: boolean)
	if on then
		if not savedLighting then
			savedLighting = {
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
				FogColor = Lighting.FogColor,
				FogStart = Lighting.FogStart,
				FogEnd = Lighting.FogEnd,
			}
		end
		Lighting.Ambient = Color3.fromRGB(96, 46, 30)
		Lighting.OutdoorAmbient = Color3.fromRGB(140, 70, 40)
		Lighting.FogColor = Color3.fromRGB(150, 62, 30)
		Lighting.FogStart = 80
		Lighting.FogEnd = 1400
		if not tint then
			tint = new("ColorCorrectionEffect", {
				Name = "JupiterTint",
				TintColor = Color3.fromRGB(255, 196, 160),
				Saturation = 0.1,
				Contrast = 0.08,
			}, Lighting)
		end
	else
		if savedLighting then
			for k, v in savedLighting do
				(Lighting :: any)[k] = v
			end
			savedLighting = nil
		end
		if tint then
			tint:Destroy()
			tint = nil
		end
	end
end

local function setShake(on: boolean)
	if shaking == on then
		return
	end
	shaking = on
	if not on then
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.CameraOffset = Vector3.zero
		end
	end
end

local function clearAll()
	vignette.Visible = false
	panel.Visible = false
	setShake(false)
	setFade(false, 0.3)
	card.TextTransparency = 1
	card.Text = ""
	setJupiterLook(false)
	onJupiter = false
	counter.Visible = false
	spectate.Visible = false
	banner.TextTransparency = 1
	bannerSub.TextTransparency = 1
	transmission.TextTransparency = 1
end

local function showCard(text: string, seconds: number)
	card.Text = text
	TweenService:Create(card, TweenInfo.new(0.4), { TextTransparency = 0 }):Play()
	task.delay(seconds, function()
		if card.Text == text then
			TweenService:Create(card, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end)
end

local function applyState(newState: string, newEnds: number?, info: { [string]: any }?)
	lastServerMsg = os.clock()
	state = newState
	endsAt = newEnds
	local warning = newState == "Warning"
	panel.Visible = warning
	vignette.Visible = warning
	status.Text = ""
	if not warning then
		setShake(false)
	end
	if newState == "Idle" or newState == "Cooldown" then
		clearAll()
	end
	if info and info.Title and onJupiter then
		showCard(info.Title, 3)
	end
end

remote.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any)
	lastServerMsg = os.clock()
	if kind == "State" then
		applyState(a, b, c)
	elseif kind == "Milestone" then
		status.Text = if a == "ShipVisible" then "INBOUND VESSEL DETECTED" else "ENGINES ACTIVATING"
	elseif kind == "Fade" then
		setFade(a == true, if type(b) == "number" then b else 0.5)
	elseif kind == "World" then
		onJupiter = a == true
		setJupiterLook(onJupiter)
	elseif kind == "Notice" and type(a) == "string" then
		noticeSeq += 1
		local mine = noticeSeq
		notice.Text = a
		task.delay(5, function()
			if noticeSeq == mine then
				notice.Text = ""
			end
		end)
	elseif kind == "Banner" then
		flashText(banner, tostring(a), 3.2)
		flashText(bannerSub, tostring(b or ""), 3.2)
	elseif kind == "Transmission" then
		flashText(transmission, "[ TRANSMISSION ] " .. tostring(a), 4.5)
	elseif kind == "Spectate" then
		spectate.Visible = a == true
	elseif kind == "Silence" then
		banner.Text = ""
		setJupiterLook(true)
		Lighting.Ambient = Color3.fromRGB(30, 22, 26)
		Lighting.OutdoorAmbient = Color3.fromRGB(46, 30, 30)
		Lighting.FogEnd = 500
		counter.Visible = false
	elseif kind == "Reset" then
		clearAll()
		state = "Idle"
	end
end)

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	-- watchdog: a black screen or lock never outlives the server's silence
	if
		(fade.BackgroundTransparency < 1 or onJupiter or panel.Visible)
		and t - lastServerMsg > Config.Safety.MaxClientLockSeconds
	then
		if
			state == "Idle"
			or state == "Cooldown"
			or state == "Warning"
			or t - lastServerMsg > Config.Safety.MaxClientLockSeconds * 2
		then
			clearAll()
			state = "Idle"
		end
	end
	local remaining = folder:GetAttribute("Remaining") :: number?
	local wave = folder:GetAttribute("Wave") :: number?
	if state == "SurvivalWave" and remaining and wave and wave > 0 and remaining > 0 then
		counter.Visible = true
		counter.Text = `WAVE {wave}\nKEY INFECTED REMAINING: {remaining}`
	elseif counter.Visible then
		counter.Visible = false
	end
	if state ~= "Warning" or not endsAt then
		return
	end
	local total = Config.Warning.Seconds
	local left = Rules.Remaining(endsAt, Workspace:GetServerTimeNow())
	countdown.Text = Rules.FormatCountdown(left)
	barFill.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
	-- urgency: red edges pulse faster as the time runs out; reduced effects keep a steady glow instead
	local calm = fxScale() <= 0.25
	local pulse = if calm then 0.5 else 0.5 + 0.5 * math.sin(t * (2 + (1 - left / total) * 7))
	for _, f in edges do
		f.BackgroundTransparency = 0.25 + 0.5 * (1 - pulse)
	end
	countdown.TextColor3 = if left <= 10 then BRIGHT_RED else WHITE
	-- subtle camera vibration in the last 10 s (CameraOffset only: the camera itself is never taken over)
	local amp = (player:GetAttribute("ShakeScale") :: number?) or 1
	if left <= 10 and amp > 0 then
		setShake(true)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local k = 0.04 * amp * (1 + (10 - left) / 10)
			hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
		end
	end
end)

-- a client that loaded after the last broadcast reads the state the server mirrors on the folder
local initial = folder:GetAttribute("State")
if type(initial) == "string" then
	applyState(initial, folder:GetAttribute("EndsAt") :: number?, nil)
end
