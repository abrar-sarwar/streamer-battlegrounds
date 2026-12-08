--!strict
-- Full-screen strike shot: the world drops dark, a football rushes the screen and red trails tear out to the edges.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local BallShot = {}

local RED = Color3.fromRGB(255, 30, 35)
local HOT = Color3.fromRGB(255, 150, 60)

local function ball(): Model
	local model = Instance.new("Model")
	local function sphere(size: Vector3, cf: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Material = Enum.Material.SmoothPlastic
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Anchored = true
		p.Parent = model
	end
	sphere(Vector3.one * 4, CFrame.identity, Color3.fromRGB(245, 245, 245))
	-- the twelve patches of a football sit on the corners of an icosahedron
	local g = 1.618
	for _, a in { -1, 1 } do
		for _, b in { -g, g } do
			for _, v in { Vector3.new(0, a, b), Vector3.new(a, b, 0), Vector3.new(b, 0, a) } do
				local unit = v.Unit
				sphere(
					Vector3.new(1.35, 1.35, 0.4),
					CFrame.lookAt(unit * 1.9, unit * 4),
					Color3.fromRGB(20, 20, 22)
				)
			end
		end
	end
	return model
end

function BallShot.Play(seconds: number)
	local cam = Workspace.CurrentCamera
	if not cam or player:GetAttribute("ReducedFlashing") == true then
		return
	end
	local view = cam.ViewportSize
	local gui = Instance.new("ScreenGui")
	gui.Name = "BallShot"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 95
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Brightness = -0.35
	cc.Contrast = 0.7
	cc.TintColor = Color3.fromRGB(255, 130, 130)
	cc.Parent = Lighting

	-- red trails: thick at the screen edge, thinning to nothing at the ball
	local centre = view / 2
	local reach = view.Magnitude / 2
	local trails: { Frame } = {}
	for i = 1, 64 do
		local a = (i / 64) * math.pi * 2 + math.random() * 0.09
		local dir = Vector2.new(math.cos(a), math.sin(a))
		local length = reach * (0.5 + math.random() * 0.45)
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Rotation = math.deg(a)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = if i % 5 == 0
			then HOT
			elseif i % 7 == 0 then Color3.new(0, 0, 0)
			else RED
		local thick = if i % 3 == 0 then math.random(18, 34) else math.random(4, 12)
		line.Size = UDim2.fromOffset(0, thick)
		line.Position = UDim2.fromOffset(centre.X, centre.Y)
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new(1, 0)
		fade.Parent = line
		line.Parent = gui
		local mid = centre + dir * (reach - length / 2 + 40)
		TweenService:Create(
			line,
			TweenInfo.new(seconds * 0.4, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{
				Size = UDim2.fromOffset(length, thick),
				Position = UDim2.fromOffset(mid.X, mid.Y),
			}
		):Play()
		table.insert(trails, line)
	end

	local frame = Instance.new("ViewportFrame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(view.Y * 0.2, view.Y * 0.2)
	frame.Ambient = Color3.fromRGB(190, 120, 120)
	frame.LightColor = Color3.fromRGB(255, 255, 255)
	frame.LightDirection = Vector3.new(-1, -1, -1)
	frame.Parent = gui
	local model = ball()
	model.Parent = frame
	local viewCam = Instance.new("Camera")
	viewCam.FieldOfView = 30
	viewCam.CFrame = CFrame.lookAt(Vector3.new(0, 0, 9.5), Vector3.zero)
	viewCam.Parent = frame
	frame.CurrentCamera = viewCam
	TweenService
		:Create(frame, TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(view.Y * 0.95, view.Y * 0.95),
		})
		:Play()

	local started = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt)
		model:PivotTo(CFrame.Angles(dt * 9, dt * 4, 0) * model:GetPivot())
		local jolt = Vector2.new(math.random(-9, 9), math.random(-9, 9))
		frame.Position = UDim2.new(0.5, jolt.X, 0.5, jolt.Y)
		for _, line in trails do
			line.BackgroundTransparency = math.random() * 0.25
		end
		if os.clock() - started >= seconds then
			conn:Disconnect()
			gui:Destroy()
			cc:Destroy()
		end
	end)
end

return BallShot
