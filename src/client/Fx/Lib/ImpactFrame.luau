--!strict
-- Local-only screen punch effects: a short colour punch, camera shake,
-- FOV punch. Everything self-cleans. Shake goes through the player attribute "ShakeAdd", which
-- Presentation.client.luau folds into its bounded camera shake.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local ImpactFrame = {}

function ImpactFrame.Shake(mag: number)
	mag *= player:GetAttribute("ShakeScale") or 1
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
	cam.FieldOfView = base + amount * (player:GetAttribute("ShakeScale") or 1)
	TweenService
		:Create(cam, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			FieldOfView = base,
		})
		:Play()
end

local active = false
local INK = Color3.fromRGB(15, 6, 4)
local FIRE = Color3.fromRGB(255, 140, 30)

-- Speed lines rushing in from the screen edges toward the centre; each fades to nothing at its inner end.
local function speedLines(gui: ScreenGui, count: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local view = cam.ViewportSize
	local centre = view / 2
	local reach = view.Magnitude / 2
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + math.random() * 0.2
		local length = reach * (0.35 + math.random() * 0.3)
		local mid = centre + Vector2.new(math.cos(a), math.sin(a)) * (reach - length / 2)
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromOffset(mid.X, mid.Y)
		line.Size = UDim2.fromOffset(length, math.random(3, 11))
		line.Rotation = math.deg(a)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = if i % 4 == 0 then FIRE else INK
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new(1, 0) -- solid at the screen edge
		fade.Parent = line
		line.Parent = gui
	end
end

-- Impact frame: the picture darkens and warms, ink speed lines close in and the struck fighter gets a hot
-- outline, then everything snaps back. Colour and silhouette stay readable. Skipped with Reduced Flashing.
local function frames(seconds: number, focus: Instance?)
	if active or player:GetAttribute("ReducedFlashing") == true then
		return
	end
	active = true
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Contrast = 0.6
	cc.Brightness = -0.12
	cc.TintColor = Color3.fromRGB(255, 205, 170)
	cc.Parent = Lighting
	local gui = Instance.new("ScreenGui")
	gui.Name = "ImpactFrame"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")
	speedLines(gui, 46)
	local hl: Highlight? = nil
	if focus and focus.Parent then
		local h = Instance.new("Highlight")
		h.Name = "ImpactFocus"
		h.Adornee = focus
		h.FillColor = FIRE
		h.FillTransparency = 0.65
		h.OutlineColor = FIRE
		h.Parent = focus
		hl = h
	end
	task.delay(seconds, function()
		if hl then
			hl:Destroy()
		end
		gui:Destroy()
		cc:Destroy()
		active = false
	end)
end

-- Heavy version (ability finishers). tint is unused, kept for call compatibility.
function ImpactFrame.Flash(seconds: number?, _tint: Color3?, focus: Instance?)
	local total = math.min(seconds or 0.34, 0.5)
	frames(math.max(0.16, total * 0.5), focus)
	ImpactFrame.Shake(5)
	ImpactFrame.FovPunch(9, 0.3)
end

-- Light version for ordinary finishers. strength ~0.5 .. 2.
function ImpactFrame.Hit(strength: number?, focus: Instance?)
	local k = math.clamp(strength or 1, 0.4, 2)
	frames(0.09 + 0.03 * k, focus)
	ImpactFrame.Shake(2 + 1.6 * k)
	ImpactFrame.FovPunch(4 + 4 * k, 0.28)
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
