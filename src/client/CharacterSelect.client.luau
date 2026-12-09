--!strict
-- Character select: a small button at the top-left beside the Roblox menu. Click it to list the playable
-- characters; picking one sends intent only ("Character", id): the server validates and switches.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local Action = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Action") :: RemoteEvent

local Roster = require(ReplicatedStorage:WaitForChild("Shared").Combat.Roster)

local STYLE: { [string]: string } = {
	ishow_speed = "Fast pressure. Stronger at low health.",
	caseoh = "Heavy hits and area control.",
	kai_cenat = "Builds hype to attack faster.",
	cuffem = "Taunts, counters, monster form.",
	joe = "Keys, traps and mind games.",
}
local INFO: { [string]: { name: string, role: string } } = {
	ishow_speed = { name = "ISHOWSPEED", role = "Rushdown" },
	caseoh = { name = "CASEOH", role = "The Heavyweight" },
	kai_cenat = { name = "KY SENATE", role = "The Hype King" },
	cuffem = { name = "CUFFIN", role = "The Monsta" },
	joe = { name = "JOE", role = "The Keeper of the Keys" },
}
-- characters that need the server-set player attribute "Unlocked_<id>"
local RESTRICTED: { [string]: boolean } = { joe = true }

local function unlocked(id: string): boolean
	return not RESTRICTED[id] or player:GetAttribute("Unlocked_" .. id) == true
end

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
button.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
button.BackgroundTransparency = 0.15
button.AutoButtonColor = true
button.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
button.TextSize = 17
button.TextColor3 = Color3.new(1, 1, 1)
button.Parent = gui
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 190, 40)
stroke.Thickness = 1.5
stroke.Parent = button

local list = Instance.new("Frame")
list.Position = UDim2.fromOffset(112, 48)
list.Size = UDim2.fromOffset(250, 0)
list.AutomaticSize = Enum.AutomaticSize.Y
list.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
list.BackgroundTransparency = 0.1
list.Visible = false
list.Parent = gui
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 4)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list
local pad = Instance.new("UIPadding")
pad.PaddingTop, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 4), UDim.new(0, 4), UDim.new(0, 4)
pad.PaddingBottom = UDim.new(0, 4)
pad.Parent = list

-- ───────────── locked card (a plain Frame: tapping it sends nothing and reveals nothing) ─────────────
local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	color: Color3
): Frame
	local f = Instance.new("Frame")
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function round(f: Frame, scale: number)
	Instance.new("UICorner", f).CornerRadius = UDim.new(scale, 0)
end

type Card = { Frame: Frame, Glow: UIStroke, Keys: { Frame }, Static: { Frame } }

local function lockedCard(order: number): Card
	local card = box(list, 0, 0, 0, 96, Color3.fromRGB(7, 5, 9))
	card.Size = UDim2.new(1, 0, 0, 96)
	card.LayoutOrder = order
	card.ClipsDescendants = true
	card.Active = true
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
	local glow = Instance.new("UIStroke")
	glow.Color = Color3.fromRGB(150, 14, 24)
	glow.Thickness = 1.5
	glow.Parent = card

	local shade = Color3.fromRGB(28, 20, 30)
	round(box(card, 76, 10, 30, 30, shade), 0.5) -- silhouette head
	round(box(card, 61, 42, 60, 40, shade), 0.35) -- shoulders

	local keys = {}
	for i, at in { Vector2.new(22, 20), Vector2.new(146, 30), Vector2.new(34, 48) } do
		local key = box(card, at.X, at.Y, 26, 10, Color3.new())
		key.BackgroundTransparency = 1
		key.Rotation = i * 55
		local gold = Color3.fromRGB(150, 122, 62)
		local bow = box(key, 0, 0, 10, 10, gold)
		bow.BackgroundTransparency = 1
		round(bow, 0.5)
		local ring = Instance.new("UIStroke")
		ring.Color = gold
		ring.Thickness = 2
		ring.Parent = bow
		box(key, 10, 4, 16, 3, gold)
		box(key, 22, 7, 3, 4, gold)
		table.insert(keys, key)
	end

	-- padlock
	local shackle = box(card, 166, 6, 10, 12, Color3.new())
	shackle.BackgroundTransparency = 1
	round(shackle, 0.5)
	local arc = Instance.new("UIStroke")
	arc.Color = Color3.fromRGB(190, 190, 200)
	arc.Thickness = 2
	arc.Parent = shackle
	round(box(card, 163, 13, 16, 12, Color3.fromRGB(190, 190, 200)), 0.2)

	local static = {}
	for _ = 1, 4 do
		local line = box(card, 0, 0, 0, 2, Color3.fromRGB(210, 210, 220))
		line.BackgroundTransparency = 0.6
		line.Visible = false
		line.ZIndex = 3
		table.insert(static, line)
	end

	local text = Instance.new("TextLabel")
	text.Position = UDim2.new(0, 0, 1, -22)
	text.Size = UDim2.new(1, 0, 0, 20)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextSize = 14
	text.TextColor3 = Color3.fromRGB(225, 70, 70)
	text.Text = "YOU DON'T HAVE THE KEYS."
	text.ZIndex = 2
	text.Parent = card
	return { Frame = card, Glow = glow, Keys = keys, Static = static }
end

local rows: { [string]: TextButton } = {}
local cards: { [string]: Card } = {}
for order, id in Roster do
	local info = INFO[id] or { name = string.upper(id), role = "" }
	local row = Instance.new("TextButton")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 52)
	row.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	row.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
	row.TextSize = 15
	row.RichText = true
	row.TextColor3 = Color3.new(1, 1, 1)
	row.Text =
		`<b>{info.name}</b>  <font transparency="0.3">{info.role}</font>\n<font size="11" transparency="0.25">{STYLE[id] or ""}</font>`
	row.TextWrapped = true
	local rowText = row.Text
	row.Parent = list
	rows[id] = row
	if RESTRICTED[id] then
		cards[id] = lockedCard(order)
	end
	row.Activated:Connect(function()
		if not unlocked(id) then
			return
		end
		local now = workspace:GetServerTimeNow()
		local character = player.Character
		local combat = (((character and character:GetAttribute("CombatUntil")) :: number?) or 0)
			- now
		local cooldown = ((player:GetAttribute("SwitchReadyAt") :: number?) or 0) - now
		if id ~= current() and (combat > 0 or cooldown > 0) then
			-- the server enforces both; this only says why nothing happened
			row.Text = if combat > 0
				then `IN COMBAT: {math.ceil(combat)}s`
				else `SWITCH COOLDOWN: {math.ceil(cooldown)}s`
			local label = rowText
			task.delay(1.2, function()
				row.Text = label
			end)
			return
		end
		Action:FireServer("Character", id)
		list.Visible = false
		player:SetAttribute("DevPanelOpen", false)
	end)
end

local function refresh()
	local id = current()
	button.Text = `MENU: {if INFO[id] then INFO[id].name else string.upper(id)}`
	for rowId, row in rows do
		local open = unlocked(rowId)
		row.Visible = open
		if cards[rowId] then
			cards[rowId].Frame.Visible = not open
		end
		row.BackgroundColor3 = if rowId == id
			then Color3.fromRGB(120, 30, 30)
			else Color3.fromRGB(30, 30, 30)
	end
end

-- floating keys, red glow and occasional static, only while the list is open
local staticUntil, nextStatic = 0, 0
RunService.RenderStepped:Connect(function()
	if not list.Visible then
		return
	end
	local now = os.clock()
	if now >= nextStatic then
		staticUntil = now + 0.18
		nextStatic = now + 2.5 + math.random() * 3
	end
	local noisy = now < staticUntil and player:GetAttribute("ReducedFlashing") ~= true
	for _, card in cards do
		if not card.Frame.Visible then
			continue
		end
		card.Glow.Transparency = 0.35 + math.sin(now * 1.8) * 0.3
		for i, key in card.Keys do
			key.Rotation = i * 55 + math.sin(now * 0.9 + i) * 25
			key.AnchorPoint = Vector2.new(0, math.sin(now * 1.4 + i * 2) * 0.5)
		end
		for _, line in card.Static do
			line.Visible = noisy
			if noisy then
				line.Position = UDim2.fromOffset(math.random(0, 120), math.random(0, 94))
				line.Size = UDim2.fromOffset(math.random(20, 90), math.random(1, 2))
			end
		end
	end
end)

local pop = Instance.new("UIScale")
pop.Parent = list
button.Activated:Connect(function()
	list.Visible = not list.Visible
	player:SetAttribute("DevPanelOpen", list.Visible) -- frees the mouse to click a character
	if list.Visible then
		pop.Scale = 0.92
		game:GetService("TweenService"):Create(pop, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end
	refresh()
end)
player:GetAttributeChangedSignal("StreamerId"):Connect(refresh)
for id in RESTRICTED do
	player:GetAttributeChangedSignal("Unlocked_" .. id):Connect(refresh)
end
task.spawn(function()
	while gui.Parent do
		refresh()
		task.wait(0.5)
	end
end)
