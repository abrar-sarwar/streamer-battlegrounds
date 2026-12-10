--!strict
-- Player HUD: health bar, ultimate bar and four ability slots. No numbers anywhere.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local CooldownRemote = Remotes:WaitForChild("Cooldown") :: RemoteEvent
local streamers = {
	ishow_speed = require(Shared.Streamers.ishow_speed),
	caseoh = require(Shared.Streamers.caseoh),
	kai_cenat = require(Shared.Streamers.kai_cenat),
	cuffem = require(Shared.Streamers.cuffem),
	joe = require(Shared.Streamers.joe),
}
local speed = streamers.ishow_speed -- the streamer currently shown (switched from the character attribute below)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Our bars replace Roblox's default health UI.
task.spawn(function()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end)
		if ok then
			break
		end
		task.wait(0.5)
	end
end)

local function new<T>(class: string, props: { [string]: any }, parent: Instance?): T
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	i.Parent = parent
	return i :: any
end

local gui = new("ScreenGui", {
	Name = "CombatHud",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
	DisplayOrder = 5,
}, playerGui) :: ScreenGui

-- Scales with the viewport so it reads on phones and large monitors.
local scale = new("UIScale", {}, gui) :: UIScale
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 720) * 1.3, 0.75, 1.9)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local root = new("Frame", {
	Name = "Root",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(420, 132),
	BackgroundTransparency = 1,
}, gui) :: Frame

local INK = Color3.fromRGB(10, 10, 18) -- near-black panel with a blue cast, never flat black
local GOLD = Color3.fromRGB(255, 190, 40)
local HOT = Color3.fromRGB(255, 92, 72)
local WHITE = Color3.new(1, 1, 1)
local DISPLAY = Font.fromEnum(Enum.Font.Bangers) -- comic display face for names and numbers

-- Per-character colours: A is the main accent, B is the highlight it fades into.
local THEMES: { [string]: { A: Color3, B: Color3 } } = {
	ishow_speed = { A = Color3.fromRGB(45, 150, 255), B = Color3.fromRGB(190, 235, 255) },
	caseoh = { A = Color3.fromRGB(255, 140, 30), B = Color3.fromRGB(255, 220, 140) },
	cuffem = { A = Color3.fromRGB(60, 220, 120), B = Color3.fromRGB(190, 120, 255) },
	joe = { A = Color3.fromRGB(215, 30, 50), B = Color3.fromRGB(255, 200, 70) },
	kai_cenat = { A = Color3.fromRGB(255, 80, 170), B = Color3.fromRGB(255, 170, 60) },
}
local theme = THEMES.ishow_speed

-- Hard-edged diagonal stripes (the screen-tone / hazard look) as a gradient.
local function stripes(a: Color3, b: Color3, n: number): ColorSequence
	local keys: { ColorSequenceKeypoint } = {}
	for i = 0, n - 1 do
		local c = if i % 2 == 0 then a else b
		table.insert(keys, ColorSequenceKeypoint.new(i / n, c))
		table.insert(keys, ColorSequenceKeypoint.new(math.min((i + 1) / n - 0.001, 1), c))
	end
	table.insert(keys, ColorSequenceKeypoint.new(1, if n % 2 == 0 then b else a))
	return ColorSequence.new(keys)
end

local function bar(name: string, y: number, w: number, h: number): Frame
	local f = new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, root) :: Frame
	new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2, Transparency = 0.1 }, f)
	-- inner hairline so the bar reads as a machined slot, not a rectangle
	local line = new("Frame", {
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		ZIndex = 8,
	}, f)
	line.Name = "Hairline"
	return f
end
local function fill(parent: Frame, color: Color3, z: number): Frame
	local f = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
	}, parent) :: Frame
	return f
end
local function label(props: { [string]: any }, parent: Instance): TextLabel
	local t = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = DISPLAY,
		TextColor3 = WHITE,
		TextSize = 16,
		TextStrokeTransparency = 0.35,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		ZIndex = 6,
	}, parent) :: any
	for k, v in props do
		(t :: any)[k] = v
	end
	return t
end
-- segment ticks laid over a bar (25/50/75 %)
local function ticks(parent: Frame, count: number)
	for i = 1, count - 1 do
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(i / count, 0),
			Size = UDim2.new(0, 2, 1, 0),
			BackgroundColor3 = INK,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 7,
		}, parent)
	end
end

-- Awakening meter (above health): a segmented charge gauge
local ultName = label({
	AnchorPoint = Vector2.new(1, 0),
	Size = UDim2.new(0.6, 0, 0, 14),
	Position = UDim2.new(1, -4, 0, 0),
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = speed.UltimateName,
	TextSize = 15,
	TextColor3 = Color3.fromRGB(225, 225, 235),
}, root)
local ultBack = bar("Ultimate", 18, 412, 9)
local ultFill = fill(ultBack, WHITE, 2) -- white: the gradient supplies the colour
ultFill.Size = UDim2.fromScale(0, 1)
local ultGrad = new("UIGradient", { Color = ColorSequence.new(GOLD) }, ultFill) :: UIGradient
ticks(ultBack, 5)
local prompt = label({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0, -4),
	Size = UDim2.fromOffset(176, 26),
	BackgroundTransparency = 0,
	BackgroundColor3 = GOLD,
	TextColor3 = Color3.fromRGB(28, 18, 0),
	TextStrokeTransparency = 1,
	TextSize = 18,
	Text = "[G]  AWAKEN",
	Visible = false,
	Rotation = -2,
}, root)
new("UIStroke", {
	Color = Color3.new(0, 0, 0),
	Thickness = 2,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
}, prompt)
local promptScale = new("UIScale", {}, prompt) :: UIScale

local healthBack = bar("Health", 31, 412, 17)
local healthTrail = fill(healthBack, WHITE, 2)
local healthFill = fill(healthBack, WHITE, 3)
local healthGrad = new("UIGradient", {
	Color = ColorSequence.new(theme.A, theme.B),
	Rotation = 0,
}, healthFill) :: UIGradient
-- a soft top sheen over the fill
new("Frame", {
	Size = UDim2.fromScale(1, 0.45),
	BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.78,
	BorderSizePixel = 0,
	ZIndex = 6,
}, healthBack)
ticks(healthBack, 4)

-- Ability cards: staggered and tilted like fighting-game move cards
local slots: {
	{
		Frame: Frame,
		Name: TextLabel,
		Cool: Frame,
		Key: TextLabel,
		Accent: Frame,
		Left: TextLabel,
		Badge: Frame,
		Stroke: UIStroke,
	}
} =
	{}
local CARD_W, CARD_H, GAP = 98, 60, 6
for i = 1, 4 do
	local f = new("Frame", {
		Position = UDim2.fromOffset((i - 1) * (CARD_W + GAP) + 2, 54 + (i % 2) * 4),
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Rotation = -2,
	}, root) :: Frame
	local stroke =
		new("UIStroke", { Color = theme.A, Transparency = 0.15, Thickness = 2 }, f) :: UIStroke
	-- screen-tone hatch across the card
	local hatch = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.93,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, f) :: Frame
	new("UIGradient", { Color = stripes(WHITE, INK, 9), Rotation = 55 }, hatch)
	-- corner number badge
	local badge = new("Frame", {
		Size = UDim2.fromOffset(24, 24),
		Position = UDim2.fromOffset(-4, -4),
		BackgroundColor3 = theme.A,
		BorderSizePixel = 0,
		Rotation = 0,
		ZIndex = 4,
	}, f) :: Frame
	local key = label({
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.fromOffset(18, 18),
		Text = tostring(i),
		TextSize = 20,
		TextColor3 = INK,
		TextStrokeTransparency = 1,
		ZIndex = 9,
	}, f)
	local accent = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, f) :: Frame
	new("UIGradient", { Color = ColorSequence.new(theme.A, theme.B) }, accent)
	local name = label({
		Position = UDim2.fromOffset(6, 16),
		Size = UDim2.new(1, -12, 1, -24),
		TextWrapped = true,
		TextScaled = true,
		Text = "",
		ZIndex = 6,
	}, f)
	new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11 }, name)
	local left = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -5, 0, 2),
		Size = UDim2.fromOffset(40, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		TextSize = 22,
		ZIndex = 9,
	}, f)
	local cool = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 7,
	}, f) :: Frame
	slots[i] = {
		Frame = f,
		Name = name,
		Cool = cool,
		Key = key,
		Accent = accent,
		Left = left,
		Badge = badge,
		Stroke = stroke,
	}
end

-- Keyboard hint (desktop only), shown briefly so it does not clutter the screen
local hint = label({
	Position = UDim2.fromOffset(0, 117),
	Size = UDim2.new(1, 0, 0, 14),
	TextSize = 13,
	FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
	TextColor3 = Color3.fromRGB(220, 220, 228),
	Text = "M1 attack    F block    Q dash (+ A/S/D)    4th hit: hold SPACE = uppercut, jump on 3rd = downslam",
	Visible = UserInputService.KeyboardEnabled,
}, root)
task.delay(20, function()
	hint.Visible = false
end)

local SoundKit = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript
) :: any
local wasFull, wasAwakened = false, false

-- Cooldown tracking (timing comes from the server; this is display only).
local cooldowns: { [string]: { Ready: number, Duration: number } } = {}
CooldownRemote.OnClientEvent:Connect(function(id: unknown, ready: unknown, duration: unknown)
	if id == "*" then
		table.clear(cooldowns)
	elseif type(id) == "string" and type(ready) == "number" and type(duration) == "number" then
		cooldowns[id] = { Ready = ready, Duration = duration }
	end
end)

local trailTween: Tween? = nil
local lastHealth = 1
local function setHealth(f: number)
	healthFill.Size = UDim2.fromScale(f, 1)
	if f < lastHealth then
		if trailTween then
			trailTween:Cancel()
		end
		trailTween = TweenService:Create(
			healthTrail,
			TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.25),
			{ Size = UDim2.fromScale(f, 1) }
		)
		trailTween:Play()
	else
		healthTrail.Size = UDim2.fromScale(f, 1)
	end
	lastHealth = f
end

-- Critical-health screen edge: subtle, no flashing.
local vignette = new(
	"Frame",
	{ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 },
	gui
) :: Frame
local vgrad = new(
	"UIStroke",
	{ Color = Color3.fromRGB(200, 20, 20), Thickness = 0, Transparency = 0.6 },
	vignette
) :: UIStroke

RunService.RenderStepped:Connect(function()
	local c = player.Character
	if not c then
		return
	end
	-- The ultimate cinematic owns the screen: hide the whole HUD while transforming.
	local state0 = c:GetAttribute("State")
	local cinematic = state0 == "Awakening"
		or state0 == "Cinematic" -- the shared clash
		or player:GetAttribute("CinematicCamera") == true -- a scripted camera (grab finishers) owns the screen
	if gui.Enabled == cinematic then
		gui.Enabled = not cinematic
	end
	local hf = c:GetAttribute("HealthFrac") or 1
	if math.abs(hf - lastHealth) > 1e-3 then
		setHealth(hf)
	end
	vgrad.Thickness = if hf <= 0.25 and hf > 0 then (0.25 - hf) * 60 else 0

	local uf = c:GetAttribute("UltFrac") or 0
	local awakened = c:GetAttribute("Awakened") == true
	ultFill.Size = UDim2.fromScale(uf, 1)
	local full = uf >= 0.999 and not awakened and c:GetAttribute("State") ~= "Awakening"
	prompt.Visible = full
	if full and not wasFull then
		SoundKit.Play("ui_ult_ready")
	end
	wasFull = full
	local still = player:GetAttribute("ReducedFlashing") == true
	local pulse = if still then 0 else 0.5 + 0.5 * math.sin(os.clock() * 5)
	promptScale.Scale = 1 + 0.06 * pulse
	if awakened ~= wasAwakened then
		wasAwakened = awakened
		for _, slot in slots do -- the same bar turns into the awakened bar
			slot.Name.TextTransparency = 1
			TweenService:Create(slot.Name, TweenInfo.new(0.45), { TextTransparency = 0 }):Play()
		end
	end

	local sid = c:GetAttribute("StreamerId") :: string
	speed = streamers[sid] or streamers.ishow_speed
	theme = THEMES[sid] or THEMES.ishow_speed
	ultName.Text = speed.UltimateName
	local accentColor = if awakened then HOT else theme.A
	local highlight = if awakened then GOLD else theme.B
	local lowHealth = hf <= 0.25
	-- health keeps the character's colours; it only turns alarm-red when nearly dead
	healthGrad.Color = if lowHealth
		then ColorSequence.new(Color3.fromRGB(235, 40, 40), Color3.fromRGB(255, 120, 90))
		else ColorSequence.new(accentColor, highlight)
	if awakened then
		ultGrad.Color = ColorSequence.new(HOT, GOLD)
	elseif full then
		ultGrad.Color = ColorSequence.new(GOLD, GOLD:Lerp(WHITE, 0.4 + 0.5 * pulse))
	else
		ultGrad.Color = ColorSequence.new(theme.A, GOLD)
	end
	local set = if awakened then speed.Awakened else speed.Abilities
	local t = workspace:GetServerTimeNow()
	local state = c:GetAttribute("State")
	for i, slot in slots do
		local ab = set[i]
		slot.Name.Text = ab.Name
		local cd = cooldowns[ab.Id]
		local frac = 0
		if cd and t < cd.Ready then
			frac = (cd.Ready - t) / cd.Duration
		end
		slot.Cool.Size = UDim2.fromScale(1, math.clamp(frac, 0, 1))
		slot.Left.Text = if cd and frac > 0 then tostring(math.ceil(cd.Ready - t)) else ""
		local ready = frac <= 0
		slot.Badge.BackgroundColor3 = if ready then accentColor else Color3.fromRGB(80, 80, 92)
		slot.Stroke.Color = if ready then accentColor else Color3.fromRGB(70, 70, 84)
		slot.Stroke.Thickness = if state == "Casting" then 3 else 2
		local grad = slot.Accent:FindFirstChildOfClass("UIGradient")
		if grad then
			grad.Color = if ready
				then ColorSequence.new(accentColor, highlight)
				else ColorSequence.new(Color3.fromRGB(80, 80, 92))
		end
		slot.Frame.BackgroundTransparency = if state == "Casting" then 0.02 else 0.12
	end
end)

UserInputService.ModalEnabled = false
