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

-- Impact punch: a very short contrast and saturation kick with a coloured outline on the focus fighter. The
-- picture keeps its colour and the fighter stays visible. Skipped with Reduced Flashing.
local function frames(seconds: number, focus: Instance?)
	if active or player:GetAttribute("ReducedFlashing") == true then
		return
	end
	active = true
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Contrast = 0.35
	cc.Saturation = 0.25
	cc.Parent = Lighting
	local hl: Highlight? = nil
	if focus and focus.Parent then
		local h = Instance.new("Highlight")
		h.Name = "ImpactFocus"
		h.Adornee = focus
		h.FillTransparency = 1
		h.OutlineColor = Color3.fromRGB(255, 170, 40)
		h.Parent = focus
		hl = h
	end
	task.delay(seconds, function()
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
	frames(total * 0.45, focus)
	ImpactFrame.Shake(5)
	ImpactFrame.FovPunch(9, 0.3)
end

-- Light version for ordinary finishers. strength ~0.5 .. 2.
function ImpactFrame.Hit(strength: number?, focus: Instance?)
	local k = math.clamp(strength or 1, 0.4, 2)
	frames(0.06 + 0.02 * k, focus)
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
