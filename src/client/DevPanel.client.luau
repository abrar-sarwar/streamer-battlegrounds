--!strict
-- Developer panel. Studio-only: the script exits immediately in live servers, and the server ignores Dev
-- remotes there as well. Toggle with the backtick key (`).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

if not RunService:IsStudio() then
	return
end

local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Dev = Remotes:WaitForChild("Dev") :: RemoteEvent
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "DevPanel"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50

local frame = Instance.new("ScrollingFrame")
frame.Size = UDim2.fromOffset(190, 420)
frame.Position = UDim2.fromOffset(8, 60)
frame.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
frame.BackgroundTransparency = 0.15
frame.BorderSizePixel = 0
frame.CanvasSize = UDim2.fromOffset(0, 0)
frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
frame.ScrollBarThickness = 4
frame.Parent = gui
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 3)
layout.Parent = frame
local pad = Instance.new("UIPadding")
pad.PaddingTop, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 4), UDim.new(0, 4), UDim.new(0, 4)
pad.Parent = frame

local buttons: { [string]: TextButton } = {}
local order = 0
local function button(label: string, command: string, arg: any?, stateKey: string?)
	order += 1
	local b = Instance.new("TextButton")
	b.LayoutOrder = order
	b.Size = UDim2.new(1, 0, 0, 24)
	b.BackgroundColor3 = Color3.fromRGB(44, 46, 58)
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = label
	b.Parent = frame
	b.Activated:Connect(function()
		Dev:FireServer(command, arg)
	end)
	if stateKey then
		buttons[stateKey] = b
		b:SetAttribute("Label", label)
	end
end
local function header(text: string)
	order += 1
	local l = Instance.new("TextLabel")
	l.LayoutOrder = order
	l.Size = UDim2.new(1, 0, 0, 16)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = 11
	l.TextColor3 = Color3.fromRGB(255, 200, 90)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = frame
end

header("PLAYER")
button("PLAY AS: IShowSpeed", "SetStreamer", "ishow_speed")
button("PLAY AS: CaseOh", "SetStreamer", "caseoh")
button("PLAY AS: Kai (Ky Senate)", "SetStreamer", "kai_cenat")
button("PLAY AS: Cuffem (Cuffin)", "SetStreamer", "cuffem")
button("Kai Hype = 0 (reset)", "KaiHype", 0)
button("Kai Hype = 1", "KaiHype", 1)
button("Kai Hype = 2", "KaiHype", 2)
button("Kai Hype = 3", "KaiHype", 3)
button("Kai Hype = 4", "KaiHype", 4)
button("PLAY AS: Joe", "SetStreamer", "joe")
button("Joe: grant access", "JoeGrant")
button("Joe: revoke access", "JoeRevoke")
button("Joe: 60 s promo grant", "JoeTimedGrant")
button("Health = 100%", "SetHealthPct", 1)
button("Health = 75%", "SetHealthPct", 0.75)
button("Health = 50%", "SetHealthPct", 0.5)
button("Health = 25%", "SetHealthPct", 0.25)
button("Heal to full", "HealSelf")
button("Health = 50", "SetHealth", 50)
button("Health = 20", "SetHealth", 20)
button("Health = 8 (Crashout max)", "SetHealth", 8)
button("Ultimate FULL", "UltFill")
button("Ultimate EMPTY", "UltEmpty")
button("Force awaken on/off", "Awaken")
button("Reset cooldowns", "ResetCooldowns")
button("No cooldowns", "ToggleNoCooldowns", nil, "NoCooldowns")
button("Passive (Crashout)", "TogglePassive", nil, "Passive")
header("DUMMIES")
button("Respawn dummies", "RespawnDummies")
button("Reset lab (props+dummies)", "ResetLab")
button("Dummy health = 100", "SetDummyHealth", 100)
button("Dummy health = 30", "SetDummyHealth", 30)
button("Dummies ATTACK", "DummyAttack", nil, "DummyAttack")
button("Blocker dummy BLOCKS", "DummyBlock", nil, "DummyBlock")
button("Moving dummy MOVES", "DummyMove", nil, "DummyMove")
button("Trigger dummy swing now", "DummyTrigger")
header("SECRET EVENT (be CaseOh or Joe)")
button("Spawn counterpart (full meter)", "ClashCounterpart")
button("Counterpart presses G", "ClashCounterpartG")
button("Start clash now", "ClashStart")
button("Force CaseOh wins", "ClashWinCaseOh")
button("Force Joe wins", "ClashWinJoe")
button("Force exact tie", "ClashTie")
button("Simulate input spam", "ClashSpam")
button("Counterpart disconnects", "ClashDisconnect")
button("Cinematic failure", "ClashFailCinematic")
button("Reset event + environment", "ClashReset")
header("DEBUG")
button("Hitboxes", "ToggleHitboxes", nil, "Hitboxes")
button("Animation markers", "ToggleMarkers", nil, "Markers")
button("Diagnostics", "ToggleDiag", nil, "Diag")

local diag = Instance.new("TextLabel")
diag.Size = UDim2.fromOffset(260, 90)
diag.Position = UDim2.new(1, -268, 0, 60)
diag.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
diag.BackgroundTransparency = 0.25
diag.BorderSizePixel = 0
diag.Font = Enum.Font.Code
diag.TextSize = 12
diag.TextColor3 = Color3.fromRGB(190, 255, 190)
diag.TextXAlignment = Enum.TextXAlignment.Left
diag.TextYAlignment = Enum.TextYAlignment.Top
diag.Visible = false
diag.Text = ""
diag.Parent = gui

Fx.OnClientEvent:Connect(function(kind: unknown, data: unknown)
	if kind == "DevState" and type(data) == "table" then
		for key, b in buttons do
			local on = (data :: any)[key] == true
			b.BackgroundColor3 = if on
				then Color3.fromRGB(40, 120, 70)
				else Color3.fromRGB(44, 46, 58)
		end
		diag.Visible = (data :: any).Diag == true
	elseif kind == "DevDiag" and type(data) == "table" then
		local d = data :: any
		diag.Text =
			`instances {d.Instances}\nentities {d.Entities}\nhits {d.Hits}\nmem {d.MemMB} MB\nheartbeat {d.HeartbeatMs} ms\ncrashout bonus {d.CrashoutBonus}`
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.Backquote then
		frame.Visible = not frame.Visible
		Players.LocalPlayer:SetAttribute("DevPanelOpen", frame.Visible)
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")
