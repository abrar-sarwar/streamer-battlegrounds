--!strict
-- Local-only screen punch effects: impact frames (black/white flash with speed lines), camera shake,
-- FOV punch. Everything self-cleans. Shake goes through the player attribute "ShakeAdd", which
-- Presentation.client.luau folds into its bounded camera shake.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local ImpactFrame = {}

function ImpactFrame.Shake(mag: number)
	player:SetAttribute(
		"ShakeAdd",
		math.max(player:GetAttribute("ShakeAdd") or 0, math.clamp(mag, 0, 6))
	)
end

function ImpactFrame.FovPunch(amount: number, seconds: number)
	local cam = Workspace.CurrentCamera
	if not cam or cam.CameraType == Enum.CameraType.Scriptable then
		return
	end
	local base = cam.FieldOfView
	cam.FieldOfView = base + amount
	TweenService
		:Create(cam, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			FieldOfView = base,
		})
		:Play()
end

-- Radial ink speed lines around the screen centre. `inner` = fraction of the line length kept clear so the
-- subject in the middle stays readable; thicker lines near the edges, random lengths/angles like hand-drawn ink.
local function makeLines(
	parent: Instance,
	count: number,
	color: Color3,
	inner: number,
	thick: number
)
	local folder = Instance.new("Folder")
	folder.Name = "Lines"
	for i = 1, count do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(0.75 + math.random() * 0.45, 0, 0, math.random(thick, thick * 3))
		f.Rotation = i * (360 / count) + math.random(-5, 5)
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		local g = Instance.new("UIGradient")
		local start = inner + math.random() * 0.12
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(math.min(start, 0.95), 1),
			NumberSequenceKeypoint.new(math.min(start + 0.06, 0.98), 0),
			NumberSequenceKeypoint.new(1, 0),
		})
		g.Parent = f
		f.Parent = folder
	end
	folder.Parent = parent
	return folder
end

local function recolorLines(folder: Instance, color: Color3)
	for _, f in folder:GetChildren() do
		(f :: Frame).BackgroundColor3 = color
	end
end

-- An expanding ring (impact shockwave seen on screen).
local function screenRing(gui: Instance, color: Color3, seconds: number)
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.08, 0.08 * (16 / 9))
	ring.SizeConstraint = Enum.SizeConstraint.RelativeXX
	ring.BackgroundTransparency = 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 14
	stroke.Parent = ring
	ring.Parent = gui
	TweenService
		:Create(ring, TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromScale(1.5, 1.5),
		})
		:Play()
	TweenService:Create(stroke, TweenInfo.new(seconds), { Thickness = 1, Transparency = 1 }):Play()
	game:GetService("Debris"):AddItem(ring, seconds + 0.1)
end

local function newGui(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "ImpactFrame"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")
	return gui
end

-- Anime impact frame (heavy): the scene snaps to hard black/white contrast with ink speed lines for about
-- three frames (normal -> inverted -> colour pop) and an expanding ring, then eases back. The scene itself
-- stays visible (no solid white fill), so it reads as a stylised hit instead of blinding glare.
-- tint: colour of the pop frame (default warm white). seconds: total length (default 0.38).
function ImpactFrame.Flash(seconds: number?, tint: Color3?)
	local total = seconds or 0.38
	local gui = newGui()
	local pop = tint or Color3.fromRGB(255, 244, 220)

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Saturation = -1
	cc.Contrast = 1.8
	cc.Brightness = 0.05
	cc.Parent = Lighting

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.BackgroundTransparency = 0.82
	bg.Parent = gui
	local lines = makeLines(gui, 36, Color3.new(0, 0, 0), 0.2, 2)
	ImpactFrame.Shake(3.2)

	task.spawn(function()
		task.wait(0.05) -- frame 1: hard contrast + black ink lines
		bg.BackgroundColor3 = Color3.new(0, 0, 0) -- frame 2: inverted
		bg.BackgroundTransparency = 0.4
		recolorLines(lines, Color3.new(1, 1, 1))
		cc.Contrast = 2.6
		task.wait(0.05)
		lines:Destroy() -- frame 3: colour pop
		bg.BackgroundColor3 = pop
		bg.BackgroundTransparency = 0.68
		cc.Saturation = 0.4
		cc.Contrast = 0.5
		cc.TintColor = pop
		screenRing(gui, pop, total * 0.7)
		TweenService:Create(bg, TweenInfo.new(total * 0.6), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(cc, TweenInfo.new(total * 0.6), {
			Saturation = 0,
			Contrast = 0,
			Brightness = 0,
			TintColor = Color3.new(1, 1, 1),
		}):Play()
		task.wait(total * 0.7)
		gui:Destroy()
		cc:Destroy()
	end)
end

-- Light impact frame for ordinary heavy hits: two ink-line frames + ring + shake + FOV punch, no inversion of
-- the whole screen. strength ~0.5 .. 2.
function ImpactFrame.Hit(strength: number?)
	local k = math.clamp(strength or 1, 0.4, 2)
	local gui = newGui()
	local lines = makeLines(gui, 22, Color3.new(0, 0, 0), 0.28, 2)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactHitCC"
	cc.Saturation = -0.7
	cc.Contrast = 0.8 + 0.4 * k
	cc.Parent = Lighting
	ImpactFrame.Shake(1.2 + 1.2 * k)
	ImpactFrame.FovPunch(4 + 4 * k, 0.28)
	task.spawn(function()
		task.wait(0.04)
		recolorLines(lines, Color3.new(1, 1, 1))
		cc.Contrast = 1.2 + 0.5 * k
		task.wait(0.04)
		lines:Destroy()
		screenRing(gui, Color3.new(1, 1, 1), 0.28)
		TweenService:Create(cc, TweenInfo.new(0.2), { Saturation = 0, Contrast = 0 }):Play()
		task.wait(0.3)
		gui:Destroy()
		cc:Destroy()
	end)
end

-- Arena-wide impact: every client whose character is within `radius` studs of `pos` gets the frame + shake.
function ImpactFrame.Arena(pos: Vector3, radius: number, strength: number?)
	local root = player.Character
		and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and (root.Position - pos).Magnitude <= radius then
		ImpactFrame.Flash(0.45)
		ImpactFrame.Shake(strength or 4)
		ImpactFrame.FovPunch(14, 0.5)
	end
end

return ImpactFrame
