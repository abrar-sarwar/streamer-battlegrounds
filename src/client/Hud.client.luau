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
	Size = UDim2.fromOffset(460, 168),
	BackgroundTransparency = 1,
}, gui) :: Frame

local BAR_DARK = Color3.fromRGB(12, 12, 18)

-- Glossy bar shell: dark inset, soft outline, subtle top-to-bottom shading.
local function barShell(name: string, pos: UDim2, size: UDim2, radius: number): Frame
	local f = new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = pos,
		Size = size,
		BackgroundColor3 = BAR_DARK,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, root) :: Frame
	new("UICorner", { CornerRadius = UDim.new(0, radius) }, f)
	new("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(34, 34, 46), Color3.fromRGB(8, 8, 12)),
		Rotation = 90,
	}, f)
	return f
end
local function outline(parent: Frame, color: Color3, thickness: number, radius: number): UIStroke
	-- stroke on a transparent sibling frame so the clipped bar keeps its shape
	local o = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 8,
	}, parent.Parent) :: Frame
	o.AnchorPoint = parent.AnchorPoint
	o.Position = parent.Position
	o.Size = parent.Size
	new("UICorner", { CornerRadius = UDim.new(0, radius) }, o)
	return new(
			"UIStroke",
			{ Color = color, Thickness = thickness, Transparency = 0.15 },
			o
		) :: UIStroke
end
local function gloss(parent: Frame)
	local g = new("Frame", {
		Size = UDim2.fromScale(1, 0.45),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, parent) :: Frame
	new("UIGradient", {
		Transparency = NumberSequence.new(0.2, 1),
		Rotation = 90,
	}, g)
end

-- Ultimate bar (top)
local ultBack = barShell("Ultimate", UDim2.new(0.5, 0, 0, 14), UDim2.fromOffset(330, 16), 8)
local ultStroke = outline(ultBack, Color3.fromRGB(70, 56, 30), 2, 8)
local ultFill = new("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 3,
}, ultBack) :: Frame
local ultGrad = new("UIGradient", {
	Color = ColorSequence.new(Color3.fromRGB(255, 120, 30), Color3.fromRGB(255, 220, 90)),
}, ultFill) :: UIGradient
gloss(ultBack)
for i = 1, 3 do -- quarter ticks
	new("Frame", {
		Position = UDim2.fromScale(i / 4, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = BAR_DARK,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, ultBack)
end
local ultShine = new("Frame", {
	Size = UDim2.fromScale(0.25, 1),
	Position = UDim2.fromScale(-0.3, 0),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.55,
	BorderSizePixel = 0,
	ZIndex = 7,
	Visible = false,
	Rotation = 0,
}, ultBack) :: Frame
new("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, ultShine)
local ultName = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0, 11),
	Size = UDim2.fromOffset(330, 12),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	TextSize = 11,
	TextColor3 = Color3.fromRGB(255, 214, 130),
	Text = speed.UltimateName,
	TextTransparency = 0.2,
}, root) :: TextLabel
new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1.2, Transparency = 0.2 }, ultName)
local prompt = new("TextLabel", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0.5, 175, 0, 22),
	Size = UDim2.fromOffset(28, 24),
	BackgroundColor3 = Color3.fromRGB(255, 200, 60),
	Font = Enum.Font.GothamBlack,
	TextSize = 15,
	TextColor3 = Color3.fromRGB(30, 20, 0),
	Text = "G",
	Visible = false,
}, root) :: TextLabel
new("UICorner", { CornerRadius = UDim.new(0, 7) }, prompt)
new("UIStroke", { Color = Color3.fromRGB(255, 245, 190), Thickness = 1.5 }, prompt)

-- Health bar (directly above the ability slots)
local healthBack = barShell("Health", UDim2.new(0.5, 0, 0, 40), UDim2.fromOffset(440, 26), 9)
outline(healthBack, Color3.fromRGB(0, 0, 0), 2.5, 9)
local healthTrail = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BackgroundTransparency = 0.35,
	BorderSizePixel = 0,
	ZIndex = 2,
}, healthBack) :: Frame
local healthFill = new("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = healthColor(1),
	BorderSizePixel = 0,
	ZIndex = 3,
}, healthBack) :: Frame
new("UIGradient", {
	Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150)),
	Rotation = 90,
}, healthFill) -- darkens the lower half so the bar reads as a tube
gloss(healthBack)
for i = 1, 9 do -- subtle segment ticks
	new("Frame", {
		Position = UDim2.fromScale(i / 10, 0.55),
		Size = UDim2.new(0, 1, 0.45, 0),
		BackgroundColor3 = BAR_DARK,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, healthBack)
end

-- Ability slots
local slots: { { Frame: Frame, Name: TextLabel, Cool: Frame, Key: TextLabel, Accent: Frame } } = {}
local KEYS = { "1", "2", "3", "4" }
local row = new("Frame", {
	Name = "Slots",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromOffset(440, 86),
	BackgroundTransparency = 1,
}, root) :: Frame
new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 8),
}, row)
for i = 1, 4 do
	local f = new("Frame", {
		Size = UDim2.fromOffset(102, 82),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		LayoutOrder = i,
		ClipsDescendants = true,
	}, row) :: Frame
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, f)
	new("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(46, 46, 62), Color3.fromRGB(16, 16, 24)),
		Rotation = 90,
	}, f)
	new("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 0.82,
		Thickness = 1.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, f)
	local accent = new("Frame", {
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = Color3.fromRGB(255, 200, 80),
		BorderSizePixel = 0,
		ZIndex = 4,
	}, f) :: Frame
	local badge = new("Frame", {
		Position = UDim2.fromOffset(7, 10),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color3.fromRGB(10, 10, 14),
		BorderSizePixel = 0,
		ZIndex = 4,
	}, f) :: Frame
	new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, badge)
	new("UIStroke", { Color = Color3.fromRGB(255, 200, 80), Thickness = 1.5 }, badge)
	local key = new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextSize = 14,
		TextColor3 = Color3.fromRGB(255, 200, 80),
		Text = KEYS[i],
		ZIndex = 5,
	}, badge) :: TextLabel
	local name = new("TextLabel", {
		Position = UDim2.fromOffset(6, 36),
		Size = UDim2.new(1, -12, 1, -40),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextWrapped = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "",
		ZIndex = 4,
	}, f) :: TextLabel
	new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.4 }, name)
	local cool = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, f) :: Frame
	slots[i] = { Frame = f, Name = name, Cool = cool, Key = key, Accent = accent }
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
	local pulse = 0.5 + 0.5 * math.sin(os.clock() * 6)
	ultStroke.Color = if full then Color3.fromRGB(255, 200, 60) else Color3.fromRGB(70, 56, 30)
	ultStroke.Thickness = if full then 2.5 + pulse * 1.5 else 2
	ultGrad.Color = if awakened
		then ColorSequence.new(Color3.fromRGB(255, 50, 50), Color3.fromRGB(255, 150, 90))
		else ColorSequence.new(Color3.fromRGB(255, 120, 30), Color3.fromRGB(255, 220, 90))
	ultShine.Visible = full
	if full then
		ultShine.Position = UDim2.fromScale(-0.3 + 1.6 * ((os.clock() * 0.8) % 1), 0)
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
		slot.Name.TextTransparency = if frac > 0 then 0.5 else 0
		local accent = if awakened
			then Color3.fromRGB(255, 110, 80)
			else Color3.fromRGB(255, 200, 80)
		slot.Key.TextColor3 = accent
		slot.Accent.BackgroundColor3 = if frac > 0 then Color3.fromRGB(90, 90, 100) else accent
		slot.Frame.BackgroundColor3 = if state == "Casting"
			then Color3.fromRGB(255, 215, 170)
			else Color3.new(1, 1, 1)
	end
end)

UserInputService.ModalEnabled = false
