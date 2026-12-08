--!strict
-- Impact frame for a strike: for a split second the scene goes deep red, the striker is cut out dark with a blue
-- edge, the ball burns bright, and red trails run from the real contact point to the screen edges.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local KickFrame = {}

local RED = Color3.fromRGB(255, 25, 30)
local HOT = Color3.fromRGB(255, 160, 60)
local INK = Color3.fromRGB(8, 0, 4)

local function cutout(target: Instance, fill: Color3, outline: Color3): Highlight
	local h = Instance.new("Highlight")
	h.Adornee = target
	h.FillColor = fill
	h.FillTransparency = 0
	h.OutlineColor = outline
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.Parent = target
	return h
end

function KickFrame.Play(contact: Vector3, striker: Model, ball: BasePart?, seconds: number)
	local cam = Workspace.CurrentCamera
	if not cam or player:GetAttribute("ReducedFlashing") == true then
		return
	end
	-- cut to a side-on view of the strike for the length of the frame, so the foot and ball are both visible
	local restore: (() -> ())? = nil
	local root = striker:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and cam.CameraType == Enum.CameraType.Custom then
		local focus = root.Position:Lerp(contact, 0.6)
		local offset = root.CFrame.RightVector * 10 + Vector3.new(0, 0.8, 0)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { striker }
		params.RespectCanCollide = true
		local wall = Workspace:Raycast(focus, offset, params)
		local eye = if wall then focus:Lerp(wall.Position, 0.85) else focus + offset
		local before = cam.CFrame
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(eye, focus)
		player:SetAttribute("CinematicCamera", true)
		restore = function()
			player:SetAttribute("CinematicCamera", false)
			cam.CFrame = before
			cam.CameraType = Enum.CameraType.Custom
		end
	end
	local view = cam.ViewportSize
	local screen = cam:WorldToViewportPoint(contact)
	-- if the contact is behind or off screen, burst from the middle instead
	local from = if screen.Z > 0
		then Vector2.new(math.clamp(screen.X, 0, view.X), math.clamp(screen.Y, 0, view.Y))
		else view / 2

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Brightness = -0.3
	cc.Contrast = 1
	cc.Saturation = -0.4
	cc.TintColor = Color3.fromRGB(255, 70, 70)
	cc.Parent = Lighting

	local gui = Instance.new("ScreenGui")
	gui.Name = "KickFrame"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 95
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")

	local reach = view.Magnitude
	local trails: { Frame } = {}
	for i = 1, 56 do
		local a = (i / 56) * math.pi * 2 + math.random() * 0.1
		local dir = Vector2.new(math.cos(a), math.sin(a))
		local gap = view.Y * (0.1 + math.random() * 0.22) -- clear space around the strike
		local mid = from + dir * (gap + reach / 2)
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromOffset(mid.X, mid.Y)
		line.Size =
			UDim2.fromOffset(reach, if i % 4 == 0 then math.random(14, 26) else math.random(3, 9))
		line.Rotation = math.deg(a)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = if i % 5 == 0 then HOT elseif i % 3 == 0 then INK else RED
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0),
			NumberSequenceKeypoint.new(1, 0),
		})
		fade.Parent = line
		line.Parent = gui
		table.insert(trails, line)
	end

	-- contact flare: drawn on screen so a large avatar can never hide where the foot met the ball
	local function disc(size: number, color: Color3, z: number)
		local d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromOffset(from.X, from.Y)
		d.Size = UDim2.fromOffset(size, size)
		d.BackgroundColor3 = color
		d.BorderSizePixel = 0
		d.ZIndex = z
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = d
		d.Parent = gui
	end
	for i = 1, 10 do
		local spike = Instance.new("Frame")
		spike.AnchorPoint = Vector2.new(0.5, 0.5)
		spike.Position = UDim2.fromOffset(from.X, from.Y)
		spike.Size = UDim2.fromOffset(view.Y * (if i % 2 == 0 then 0.42 else 0.26), 8)
		spike.Rotation = i * 18 + math.random(-6, 6)
		spike.BorderSizePixel = 0
		spike.BackgroundColor3 = Color3.new(1, 1, 1)
		spike.ZIndex = 3
		local taper = Instance.new("UIGradient")
		taper.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		taper.Parent = spike
		spike.Parent = gui
	end
	disc(view.Y * 0.11, RED, 4)
	disc(view.Y * 0.085, HOT, 5)
	disc(view.Y * 0.06, Color3.new(1, 1, 1), 6)

	local marks = { cutout(striker, INK, Color3.fromRGB(70, 165, 255)) }
	if ball and ball.Parent then
		table.insert(marks, cutout(ball, HOT, RED))
	end

	local started = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		for _, line in trails do
			line.BackgroundTransparency = math.random() * 0.3
		end
		if os.clock() - started >= seconds then
			conn:Disconnect()
			gui:Destroy()
			cc:Destroy()
			for _, h in marks do
				h:Destroy()
			end
			if restore then
				restore()
			end
		end
	end)
end

return KickFrame
