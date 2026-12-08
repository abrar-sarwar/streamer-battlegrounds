--!strict
-- Local-only screen punch effects: impact frames (black/white), camera shake,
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

local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)

local function silhouette(focus: Instance?): Highlight?
	if not focus or not focus.Parent then
		return nil
	end
	local h = Instance.new("Highlight")
	h.Name = "ImpactFocus"
	h.Adornee = focus
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.FillTransparency = 0
	h.OutlineTransparency = 0
	h.Parent = focus
	return h
end

local active = false

-- Anime-style impact frame: the world drops to hard black and white for a few frames with the focus fighter cut
-- out in the opposite tone, then snaps back. No tint, vignette or screen ring. Skipped with Reduced Flashing.
local function frames(steps: { { number } }, focus: Instance?)
	if active or player:GetAttribute("ReducedFlashing") == true then
		return
	end
	active = true
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Saturation = -1
	cc.Parent = Lighting
	local hl = silhouette(focus)
	task.spawn(function()
		for _, step in steps do -- { seconds, world brightness }
			local light = step[2] > 0
			cc.Brightness = step[2]
			cc.Contrast = 3
			if hl then
				hl.FillColor = if light then BLACK else WHITE
				hl.OutlineColor = if light then WHITE else BLACK
			end
			task.wait(step[1])
		end
		if hl then
			hl:Destroy()
		end
		cc:Destroy()
		active = false
	end)
end

-- Heavy version (ability finishers). tint is unused, kept for call compatibility.
function ImpactFrame.Flash(seconds: number?, _tint: Color3?, focus: Instance?)
	local total = math.min(seconds or 0.34, 0.5)
	frames({ { total * 0.22, 0.35 }, { total * 0.22, -0.35 }, { total * 0.12, 0.2 } }, focus)
	ImpactFrame.Shake(5)
	ImpactFrame.FovPunch(9, 0.3)
end

-- Light version for ordinary finishers. strength ~0.5 .. 2.
function ImpactFrame.Hit(strength: number?, focus: Instance?)
	local k = math.clamp(strength or 1, 0.4, 2)
	frames({ { 0.045, 0.3 }, { 0.035 + 0.015 * k, -0.3 } }, focus)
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
