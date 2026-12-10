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
frame.Visible = true -- open by default (Studio only); backtick hides it, Left Shift frees the mouse to click it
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
header("JUPITER 2011 EVENT")
button("START event (30 s warning)", "Jupiter", "start")
button("Skip warning", "Jupiter", "skipwarning")
button("Skip travel", "Jupiter", "skiptravel")
button("Jump to wave 1", "Jupiter", "wave 1")
button("Jump to boss", "Jupiter", "spawnboss")
button("Boss to 60% (phase 2)", "Jupiter", "bosshealth 60")
button("Boss to 25% (phase 3)", "Jupiter", "bosshealth 25")
button("Kill boss (ending)", "Jupiter", "killboss")
button("Force victory", "Jupiter", "victory")
button("Force defeat", "Jupiter", "defeat")
button("STOP + clean up", "Jupiter", "stop")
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
	end
end)

-- Local-only combat readout: your state, the nearest fighter's state and the damage of each change.
local CollectionService = game:GetService("CollectionService")
local readout = diag:Clone()
readout.Position = UDim2.new(1, -268, 0, 156)
readout.Size = UDim2.fromOffset(260, 110)
readout.Parent = gui
local watching = false
local lastHealth: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local log: { string } = {}
local combo, comboAt = 0, 0

order += 1
local toggle = Instance.new("TextButton")
toggle.LayoutOrder = order
toggle.Size = UDim2.new(1, 0, 0, 24)
toggle.BackgroundColor3 = Color3.fromRGB(44, 46, 58)
toggle.BorderSizePixel = 0
toggle.Font = Enum.Font.GothamMedium
toggle.TextSize = 12
toggle.TextColor3 = Color3.new(1, 1, 1)
toggle.Text = "State + damage readout"
toggle.Parent = frame
toggle.Activated:Connect(function()
	watching = not watching
	readout.Visible = watching
	toggle.BackgroundColor3 = if watching
		then Color3.fromRGB(40, 120, 70)
		else Color3.fromRGB(44, 46, 58)
end)

RunService.Heartbeat:Connect(function()
	local me = player.Character
	local root = me and me:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not watching or not me or not root then
		return
	end
	local nearest: Instance? = nil
	local best = math.huge
	for _, m in CollectionService:GetTagged("CombatEntity") do
		local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and m ~= me then
			local frac = m:GetAttribute("HealthFrac") or 1
			local was = lastHealth[m]
			if was and frac < was - 1e-4 then
				if os.clock() - comboAt > 1.5 then
					combo = 0
				end
				local dealt = (was - frac) * 100
				combo += dealt
				comboAt = os.clock()
				table.insert(
					log,
					1,
					string.format("%s  -%.1f%%  (combo %.1f%%)", m.Name, dealt, combo)
				)
				log[5] = nil
			end
			lastHealth[m] = frac
			local d = (r.Position - root.Position).Magnitude
			if d < best then
				best, nearest = d, m
			end
		end
	end
	readout.Text = string.format(
		"me: %s\ntarget: %s  %.1f studs\n%s",
		tostring(me:GetAttribute("State")),
		if nearest then tostring(nearest:GetAttribute("State")) else "-",
		if nearest then best else 0,
		table.concat(log, "\n")
	)
end)

gui.Parent = player:WaitForChild("PlayerGui")
