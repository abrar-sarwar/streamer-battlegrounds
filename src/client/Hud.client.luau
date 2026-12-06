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
local speed = require(Shared.Streamers.ishow_speed)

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
		Color3.fromRGB(225, 55, 55), Color3.fromRGB(240, 200, 60), Color3.fromRGB(70, 210, 100)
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
	scale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 720), 0.6, 1.4)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local root = new("Frame", {
	Name = "Root",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -14),
	Size = UDim2.fromOffset(420, 150),
	BackgroundTransparency = 1,
}, gui) :: Frame

-- Health bar (above the ultimate bar)
local healthBack = new("Frame", {
	Name = "Health",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 0),
	Size = UDim2.fromOffset(380, 16),
	BackgroundColor3 = Color3.fromRGB(18, 18, 22),
	BorderSizePixel = 0,
}, root) :: Frame
new("UICorner", { CornerRadius = UDim.new(0, 5) }, healthBack)
new(
	"UIStroke",
	{ Color = Color3.fromRGB(0, 0, 0), Thickness = 1.5, Transparency = 0.3 },
	healthBack
)
local healthTrail = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundTransparency = 0.4,
	BorderSizePixel = 0,
}, healthBack) :: Frame
new("UICorner", { CornerRadius = UDim.new(0, 5) }, healthTrail)
local healthFill = new(
	"Frame",
	{ Size = UDim2.fromScale(1, 1), BackgroundColor3 = healthColor(1), BorderSizePixel = 0 },
	healthBack
) :: Frame
new("UICorner", { CornerRadius = UDim.new(0, 5) }, healthFill)

-- Ultimate bar
local ultBack = new("Frame", {
	Name = "Ultimate",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 26),
	Size = UDim2.fromOffset(300, 12),
	BackgroundColor3 = Color3.fromRGB(18, 18, 22),
	BorderSizePixel = 0,
}, root) :: Frame
new("UICorner", { CornerRadius = UDim.new(0, 5) }, ultBack)
local ultStroke = new(
	"UIStroke",
	{ Color = Color3.fromRGB(0, 0, 0), Thickness = 1.5, Transparency = 0.3 },
	ultBack
) :: UIStroke
local ultFill = new("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.fromRGB(255, 170, 40),
	BorderSizePixel = 0,
}, ultBack) :: Frame
new("UICorner", { CornerRadius = UDim.new(0, 5) }, ultFill)
local ultName = new("TextLabel", {
	Position = UDim2.new(0, 0, 0, -14),
	Size = UDim2.new(1, 0, 0, 12),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	TextSize = 10,
	TextColor3 = Color3.fromRGB(255, 210, 120),
	Text = speed.UltimateName,
	TextTransparency = 0.25,
}, ultBack) :: TextLabel
local prompt = new("TextLabel", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(1, 8, 0.5, 0),
	Size = UDim2.fromOffset(26, 20),
	BackgroundColor3 = Color3.fromRGB(255, 200, 60),
	Font = Enum.Font.GothamBlack,
	TextSize = 14,
	TextColor3 = Color3.fromRGB(30, 20, 0),
	Text = "G",
	Visible = false,
}, ultBack) :: TextLabel
new("UICorner", { CornerRadius = UDim.new(0, 6) }, prompt)

-- Ability slots
local slots: { { Frame: Frame, Name: TextLabel, Cool: Frame, Key: TextLabel } } = {}
local KEYS = { "1", "2", "3", "4" }
local row = new("Frame", {
	Name = "Slots",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, 0),
	Size = UDim2.fromOffset(400, 84),
	BackgroundTransparency = 1,
}, root) :: Frame
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 8),
}, row)
for i = 1, 4 do
	local f = new("Frame", {
		Size = UDim2.fromOffset(90, 80),
		BackgroundColor3 = Color3.fromRGB(28, 28, 36),
		BorderSizePixel = 0,
		LayoutOrder = i,
	}, row) :: Frame
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, f)
	new("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Transparency = 0.8, Thickness = 1 }, f)
	local name = new("TextLabel", {
		Position = UDim2.new(0, 4, 0, 18),
		Size = UDim2.new(1, -8, 1, -22),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextWrapped = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "",
	}, f) :: TextLabel
	local key = new("TextLabel", {
		Position = UDim2.new(0, 6, 0, 3),
		Size = UDim2.fromOffset(20, 14),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 200, 80),
		Text = KEYS[i],
	}, f) :: TextLabel
	local cool = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, f) :: Frame
	new("UICorner", { CornerRadius = UDim.new(0, 8) }, cool)
	slots[i] = { Frame = f, Name = name, Cool = cool, Key = key }
end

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
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 6)
	ultStroke.Color = if full then Color3.fromRGB(255, 200, 60) else Color3.new(0, 0, 0)
	ultStroke.Thickness = if full then 2 + pulse * 1.5 else 1.5
	ultFill.BackgroundColor3 = if awakened
		then Color3.fromRGB(255, 90, 60)
		else Color3.fromRGB(255, 170, 40)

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
		slot.Name.TextTransparency = if frac > 0 then 0.5 else 0
		slot.Key.TextColor3 = if awakened
			then Color3.fromRGB(255, 110, 80)
			else Color3.fromRGB(255, 200, 80)
		slot.Frame.BackgroundColor3 = if state == "Casting"
			then Color3.fromRGB(70, 50, 30)
			else Color3.fromRGB(28, 28, 36)
	end
end)

UserInputService.ModalEnabled = false
