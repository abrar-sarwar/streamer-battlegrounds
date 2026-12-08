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

local function healthColor(f: number): Color3
	local red, yellow, green =
		Color3.fromRGB(235, 50, 50), Color3.fromRGB(250, 200, 40), Color3.fromRGB(60, 220, 95)
	if f > 0.5 then
		return yellow:Lerp(green, (f - 0.5) / 0.5)
	end
	return red:Lerp(yellow, f / 0.5)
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
	Size = UDim2.fromOffset(360, 126),
	BackgroundTransparency = 1,
}, gui) :: Frame

local PANEL = Color3.fromRGB(0, 0, 0)
local GOLD = Color3.fromRGB(255, 190, 40)
local HOT = Color3.fromRGB(255, 92, 72)

local function bar(name: string, y: number, w: number, h: number): Frame
	local f = new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, root) :: Frame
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
		FontFace = Font.new(
			"rbxasset://fonts/families/BuilderSans.json",
			Enum.FontWeight.ExtraBold
		),
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 16,
		TextStrokeTransparency = 0.2,
		ZIndex = 6,
	}, parent) :: any
	for k, v in props do
		(t :: any)[k] = v
	end
	return t
end

-- Awakening meter (thin, above health)
local ultName = label({
	Size = UDim2.new(1, 0, 0, 12),
	Position = UDim2.fromOffset(0, 0),
	Text = speed.UltimateName,
	TextColor3 = Color3.fromRGB(210, 210, 216),
}, root)
local ultBack = bar("Ultimate", 15, 360, 6)
local ultFill = fill(ultBack, GOLD, 2)
ultFill.Size = UDim2.fromScale(0, 1)
local prompt = label({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0, -2),
	Size = UDim2.fromOffset(150, 22),
	BackgroundTransparency = 0,
	BackgroundColor3 = GOLD,
	TextColor3 = Color3.fromRGB(28, 18, 0),
	TextStrokeTransparency = 1,
	TextSize = 13,
	Text = "[G]  AWAKEN",
	Visible = false,
}, root)
local promptScale = new("UIScale", {}, prompt) :: UIScale

local healthBack = bar("Health", 26, 360, 12)
local healthTrail = fill(healthBack, Color3.fromRGB(255, 255, 255), 2)
local healthFill = fill(healthBack, healthColor(1), 3)

-- Combat tag: shows while you are in combat, then briefly confirms you are out.
local combatLabel = label({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0, -26),
	Size = UDim2.fromOffset(220, 20),
	Text = "",
}, root)
local wasInCombat, outUntil = false, 0

-- Ability slots
local slots: { { Frame: Frame, Name: TextLabel, Cool: Frame, Key: TextLabel, Accent: Frame, Left: TextLabel } } =
	{}
for i = 1, 4 do
	local f = new("Frame", {
		Position = UDim2.fromOffset((i - 1) * 91, 45),
		Size = UDim2.fromOffset(87, 58),
		BackgroundColor3 = PANEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, root) :: Frame
	new("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.72, Thickness = 1 }, f)
	local accent = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, f) :: Frame
	local key = label({
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.fromOffset(12, 12),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = tostring(i),
		TextColor3 = GOLD,
	}, f)
	local name = label({
		Position = UDim2.fromOffset(4, 18),
		Size = UDim2.new(1, -8, 1, -24),
		TextWrapped = true,
		TextScaled = true,
		Text = "",
	}, f)
	new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 11 }, name)
	local left = label({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -5, 0, 4),
		Size = UDim2.fromOffset(34, 12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		ZIndex = 8,
	}, f)
	local cool = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 7,
	}, f) :: Frame
	slots[i] = { Frame = f, Name = name, Cool = cool, Key = key, Accent = accent, Left = left }
end

-- Keyboard hint (desktop only), shown briefly so it does not clutter the screen
local hint = label({
	Position = UDim2.fromOffset(0, 107),
	Size = UDim2.new(1, 0, 0, 14),
	TextSize = 12,
	TextColor3 = Color3.fromRGB(220, 220, 228),
	Text = "M1 attack    F block    Q dash (+ A/S/D)    SPACE on 4th hit: uppercut / downslam",
	Visible = UserInputService.KeyboardEnabled,
}, root)
task.delay(20, function()
	hint.Visible = false
end)

local readyCue = new("Sound", {
	SoundId = "rbxasset://sounds/electronicpingshort.wav",
	Volume = 0.5,
}, gui) :: Sound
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
	healthFill.BackgroundColor3 = healthColor(f)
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

	local combatLeft = ((c:GetAttribute("CombatUntil") :: number?) or 0)
		- workspace:GetServerTimeNow()
	if combatLeft > 0 then
		combatLabel.Text = `IN COMBAT  {math.ceil(combatLeft)}`
		combatLabel.TextColor3 = Color3.fromRGB(255, 80, 70)
	elseif wasInCombat then
		outUntil = os.clock() + 2.5
		combatLabel.Text = "OUT OF COMBAT"
		combatLabel.TextColor3 = Color3.fromRGB(90, 230, 120)
	elseif os.clock() > outUntil then
		combatLabel.Text = ""
	end
	wasInCombat = combatLeft > 0

	local uf = c:GetAttribute("UltFrac") or 0
	local awakened = c:GetAttribute("Awakened") == true
	ultFill.Size = UDim2.fromScale(uf, 1)
	local full = uf >= 0.999 and not awakened and c:GetAttribute("State") ~= "Awakening"
	prompt.Visible = full
	if full and not wasFull then
		readyCue:Play()
	end
	wasFull = full
	local still = player:GetAttribute("ReducedFlashing") == true
	local pulse = if still then 0 else 0.5 + 0.5 * math.sin(os.clock() * 5)
	promptScale.Scale = 1 + 0.06 * pulse
	ultFill.BackgroundColor3 = if awakened
		then HOT
		elseif full then GOLD:Lerp(Color3.new(1, 1, 1), 0.5 * pulse)
		else GOLD
	if awakened ~= wasAwakened then
		wasAwakened = awakened
		for _, slot in slots do -- the same bar turns into the awakened bar
			slot.Name.TextTransparency = 1
			TweenService:Create(slot.Name, TweenInfo.new(0.45), { TextTransparency = 0 }):Play()
		end
	end

	speed = streamers[c:GetAttribute("StreamerId") :: string] or streamers.ishow_speed
	ultName.Text = speed.UltimateName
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
		local accent = if awakened then HOT else GOLD
		slot.Key.TextColor3 = accent
		slot.Accent.BackgroundColor3 = if frac > 0 then Color3.fromRGB(80, 80, 90) else accent
		slot.Frame.BackgroundTransparency = if state == "Casting" then 0.05 else 0.25
	end
end)

UserInputService.ModalEnabled = false
