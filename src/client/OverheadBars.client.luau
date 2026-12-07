--!strict
-- Health bars (no numbers) over other fighters and dummies.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local function healthColor(f: number): Color3
	local red, yellow, green =
		Color3.fromRGB(225, 55, 55), Color3.fromRGB(240, 200, 60), Color3.fromRGB(70, 210, 100)
	if f > 0.5 then
		return yellow:Lerp(green, (f - 0.5) / 0.5)
	end
	return red:Lerp(yellow, f / 0.5)
end

local function attach(model: Instance)
	if not model:IsA("Model") or model == player.Character then
		return
	end
	local head = model:WaitForChild("Head", 5) :: BasePart?
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "OverheadBar"
	gui.Size = UDim2.fromOffset(110, 26)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = 80
	gui.Adornee = head

	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, 0, 0, 12)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextSize = 11
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.5
	name.Text = model.Name
	name.Parent = gui

	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(0, 15)
	back.Size = UDim2.new(1, 0, 0, 8)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	back.BorderSizePixel = 0
	back.Parent = gui

	local trail = Instance.new("Frame")
	trail.Size = UDim2.fromScale(1, 1)
	trail.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	trail.BackgroundTransparency = 0.35
	trail.BorderSizePixel = 0
	trail.Parent = back

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = healthColor(1)
	fill.BorderSizePixel = 0
	fill.Parent = back

	local function update()
		local f = model:GetAttribute("HealthFrac") or 1
		fill.Size = UDim2.fromScale(f, 1)
		fill.BackgroundColor3 = healthColor(f)
		TweenService
			:Create(
				trail,
				TweenInfo.new(0.5, Enum.EasingStyle.Quad),
				{ Size = UDim2.fromScale(f, 1) }
			)
			:Play()
	end
	model:GetAttributeChangedSignal("HealthFrac"):Connect(update)
	update()
	gui.Parent = head
end

CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(attach)
for _, m in CollectionService:GetTagged("CombatEntity") do
	task.spawn(attach, m)
end
