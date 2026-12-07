--!strict
-- Character select: a small button at the top-left beside the Roblox menu. Click it to list the playable
-- characters; picking one sends intent only ("Character", id): the server validates and switches.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Action = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Action") :: RemoteEvent

local CHARACTERS = {
	{ id = "ishow_speed", name = "ISHOWSPEED", role = "Rushdown" },
	{ id = "caseoh", name = "CASEOH", role = "The Heavyweight" },
	{ id = "kai_cenat", name = "KY SENATE", role = "The Hype King" },
	{ id = "cuffem", name = "CUFFIN", role = "The Monsta" },
}

local gui = Instance.new("ScreenGui")
gui.Name = "CharacterSelect"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.Parent = player:WaitForChild("PlayerGui")

local function current(): string
	local c = player.Character
	return (
		c and c:GetAttribute("StreamerId")
		or player:GetAttribute("StreamerId")
		or "ishow_speed"
	) :: string
end

local button = Instance.new("TextButton")
button.Position = UDim2.fromOffset(112, 8)
button.Size = UDim2.fromOffset(190, 36)
button.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
button.BackgroundTransparency = 0.15
button.AutoButtonColor = true
button.Font = Enum.Font.GothamBold
button.TextSize = 14
button.TextColor3 = Color3.new(1, 1, 1)
button.Parent = gui
Instance.new("UICorner", button).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 200, 80)
stroke.Thickness = 1.5
stroke.Parent = button

local list = Instance.new("Frame")
list.Position = UDim2.fromOffset(112, 48)
list.Size = UDim2.fromOffset(190, #CHARACTERS * 44 + 8)
list.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
list.BackgroundTransparency = 0.1
list.Visible = false
list.Parent = gui
Instance.new("UICorner", list).CornerRadius = UDim.new(0, 8)
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 4)
layout.Parent = list
local pad = Instance.new("UIPadding")
pad.PaddingTop, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 4), UDim.new(0, 4), UDim.new(0, 4)
pad.Parent = list

local rows: { [string]: TextButton } = {}
for _, ch in CHARACTERS do
	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, 40)
	row.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	row.Font = Enum.Font.GothamBold
	row.TextSize = 14
	row.TextColor3 = Color3.new(1, 1, 1)
	row.Text = `{ch.name}\n{ch.role}`
	row.Parent = list
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
	rows[ch.id] = row
	row.Activated:Connect(function()
		Action:FireServer("Character", ch.id)
		list.Visible = false
	end)
end

local function refresh()
	local id = current()
	for _, ch in CHARACTERS do
		if ch.id == id then
			button.Text = `MENU: {ch.name}`
		end
		rows[ch.id].BackgroundColor3 = if ch.id == id
			then Color3.fromRGB(110, 80, 20)
			else Color3.fromRGB(40, 40, 50)
	end
end
button.Activated:Connect(function()
	list.Visible = not list.Visible
	refresh()
end)
player:GetAttributeChangedSignal("StreamerId"):Connect(refresh)
task.spawn(function()
	while gui.Parent do
		refresh()
		task.wait(0.5)
	end
end)
