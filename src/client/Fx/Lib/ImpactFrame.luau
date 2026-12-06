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

-- Manga-style impact frame: 2-3 hard frames (white -> inverted black/white -> fade) with radial speed lines.
-- tint: color of the final fade (default warm white). seconds: total length (default 0.45).
function ImpactFrame.Flash(seconds: number?, tint: Color3?)
	local total = seconds or 0.45
	local gui = Instance.new("ScreenGui")
	gui.Name = "ImpactFrame"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Parent = Lighting
	cc.Saturation = -1
	cc.Contrast = 1.5

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.Parent = gui

	local lines = Instance.new("Folder")
	lines.Parent = gui
	for i = 1, 28 do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(0.9, 0, 0, math.random(2, 7))
		f.Rotation = i * (360 / 28) + math.random(-4, 4)
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BorderSizePixel = 0
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 1),
			NumberSequenceKeypoint.new(0.4, 0),
			NumberSequenceKeypoint.new(1, 0),
		})
		g.Parent = f
		f.Parent = lines
	end
	ImpactFrame.Shake(3)

	task.spawn(function()
		task.wait(total * 0.18) -- hard white
		bg.BackgroundColor3 = Color3.new(0, 0, 0) -- inverted
		for _, f in lines:GetChildren() do
			(f :: Frame).BackgroundColor3 = Color3.new(1, 1, 1)
		end
		cc.Contrast = 2
		task.wait(total * 0.22)
		bg.BackgroundColor3 = tint or Color3.fromRGB(255, 244, 220)
		lines:Destroy()
		TweenService:Create(bg, TweenInfo.new(total * 0.6), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(cc, TweenInfo.new(total * 0.6), { Saturation = 0, Contrast = 0 }):Play()
		task.wait(total * 0.6)
		gui:Destroy()
		cc:Destroy()
	end)
end

-- Arena-wide impact: every client whose character is within `radius` studs of `pos` gets the frame + shake.
function ImpactFrame.Arena(pos: Vector3, radius: number, strength: number?)
	local root = player.Character
		and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and (root.Position - pos).Magnitude <= radius then
		ImpactFrame.Flash(0.5)
		ImpactFrame.Shake(strength or 4)
		ImpactFrame.FovPunch(14, 0.5)
	end
end

return ImpactFrame
