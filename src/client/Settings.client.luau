--!strict
-- Settings menu (top right) and the three volume groups. Values live as attributes on the local player so every
-- effect script can read them without depending on this one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Settings = require(ReplicatedStorage:WaitForChild("Shared").Combat.Settings)
local remote =
	ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Settings") :: RemoteEvent
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local values = Settings.Sanitize(nil)

local SoundKit = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript
) :: any
local master, sfx = SoundKit.Group("Master"), SoundKit.Group("SFX")
local music, voice = SoundKit.Group("Music"), SoundKit.Group("Voice")
local combat, ui = SoundKit.Group("Combat"), SoundKit.Group("UI")

-- Sounds are created all over the effect scripts: route each one by what it is.
local function route(inst: Instance)
	if not inst:IsA("Sound") or inst.SoundGroup then
		return
	end
	local name = string.lower(inst.Name)
	if string.find(name, "voice") then
		inst.SoundGroup = voice
	elseif string.find(name, "music") or (inst.Looped and inst.TimeLength > 10) then
		inst.SoundGroup = music
	else
		inst.SoundGroup = sfx
	end
end
for _, container in { Workspace :: Instance, SoundService, playerGui } do
	container.DescendantAdded:Connect(function(d)
		task.defer(route, d)
	end)
end

local labels: { [string]: TextLabel } = {}

local function apply()
	for key, v in values do
		player:SetAttribute(key, v)
	end
	if values.PerformanceMode == 1 then
		player:SetAttribute("FxScale", math.min(values.FxScale, 0.25))
	end
	player:SetAttribute("ReducedFlashing", values.ReducedFlash == 1)
	master.Volume = values.MasterVolume
	combat.Volume = values.CombatVolume
	ui.Volume = values.UiVolume
	sfx.Volume = values.SfxVolume
	music.Volume = values.MusicVolume
	voice.Volume = values.VoiceVolume
	for _, item in Settings.Items do
		local label = labels[item.Key]
		if label then
			local i = table.find(item.Steps, values[item.Key]) or 1
			label.Text = if item.Names then item.Names[i] else tostring(values[item.Key])
		end
	end
end

local function new(class: string, props: { [string]: any }, parent: Instance): any
	local i = Instance.new(class)
	for k, v in props do
		(i :: any)[k] = v
	end
	i.Parent = parent
	return i
end

local gui = new("ScreenGui", {
	Name = "SettingsMenu",
	ResetOnSpawn = false,
	DisplayOrder = 30,
	ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
}, playerGui)

local function textButton(props: { [string]: any }, parent: Instance): TextButton
	local b = new("TextButton", {
		BackgroundColor3 = Color3.fromRGB(10, 10, 10),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		FontFace = Font.new(
			"rbxasset://fonts/families/BuilderSans.json",
			Enum.FontWeight.ExtraBold
		),
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 16,
	}, parent)
	for k, v in props do
		(b :: any)[k] = v
	end
	return b
end

local open = textButton({
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -8, 0, 8),
	Size = UDim2.fromOffset(84, 30),
	Text = "SETTINGS",
}, gui)

local panel = new("CanvasGroup", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -8, 0, 44),
	Size = UDim2.fromOffset(260, #Settings.Items * 32 + 12),
	BackgroundColor3 = Color3.fromRGB(10, 10, 10),
	BackgroundTransparency = 0.1,
	BorderSizePixel = 0,
	GroupTransparency = 1,
	Visible = false,
}, gui)

for i, item in Settings.Items do
	local row = new("Frame", {
		Position = UDim2.fromOffset(10, 6 + (i - 1) * 32),
		Size = UDim2.new(1, -20, 0, 30),
		BackgroundTransparency = 1,
	}, panel)
	new("TextLabel", {
		Size = UDim2.new(1, -112, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(215, 215, 222),
		Text = item.Label,
	}, row)
	labels[item.Key] = new("TextLabel", {
		Position = UDim2.new(1, -80, 0, 0),
		Size = UDim2.fromOffset(48, 30),
		BackgroundTransparency = 1,
		FontFace = Font.new(
			"rbxasset://fonts/families/BuilderSans.json",
			Enum.FontWeight.ExtraBold
		),
		TextSize = 15,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "",
	}, row)
	for _, side in { { -1, "<", -108 }, { 1, ">", -28 } } do
		local b = textButton({
			Position = UDim2.new(1, side[3] :: number, 0, 2),
			Size = UDim2.fromOffset(28, 26),
			Text = side[2] :: string,
		}, row)
		b.Activated:Connect(function()
			local at = table.find(item.Steps, values[item.Key]) or 1
			values[item.Key] = item.Steps[math.clamp(at + (side[1] :: number), 1, #item.Steps)]
			apply()
			remote:FireServer(values)
		end)
	end
end

local shown = false
open.Activated:Connect(function()
	shown = not shown
	player:SetAttribute("DevPanelOpen", shown) -- frees the mouse while a menu is open
	if shown then
		panel.Visible = true
	end
	local tween = TweenService:Create(
		panel,
		TweenInfo.new(0.15),
		{ GroupTransparency = if shown then 0 else 1 }
	)
	tween.Completed:Once(function()
		panel.Visible = shown
	end)
	tween:Play()
end)

remote.OnClientEvent:Connect(function(raw: unknown)
	values = Settings.Sanitize(raw)
	apply()
end)
apply()
remote:FireServer(nil)
