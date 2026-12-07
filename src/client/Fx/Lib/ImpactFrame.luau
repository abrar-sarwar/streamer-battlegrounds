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

local RED = Color3.fromRGB(225, 18, 28)
local BLACK = Color3.fromRGB(8, 0, 2)

-- Red screen-edge overlay: four edge frames fading to clear toward the middle, so the centre (the avatar) stays open.
local function redVignette(gui: Instance, depth: number): { Frame }
	local out: { Frame } = {}
	local defs = {
		{ UDim2.fromScale(0, 0), UDim2.fromScale(1, depth), 90 }, -- top
		{ UDim2.fromScale(0, 1 - depth), UDim2.fromScale(1, depth), 270 }, -- bottom
		{ UDim2.fromScale(0, 0), UDim2.fromScale(depth * 0.6, 1), 0 }, -- left
		{ UDim2.fromScale(1 - depth * 0.6, 0), UDim2.fromScale(depth * 0.6, 1), 180 }, -- right
	}
	for _, d in defs do
		local f = Instance.new("Frame")
		f.Position = d[1] :: UDim2
		f.Size = d[2] :: UDim2
		f.BackgroundColor3 = RED
		f.BorderSizePixel = 0
		local g = Instance.new("UIGradient")
		g.Rotation = d[3] :: number
		g.Transparency = NumberSequence.new(0, 1)
		g.Parent = f
		f.Parent = gui
		table.insert(out, f)
	end
	return out
end

-- Puts a bright silhouette on the focus model (the avatar the frame is about): frame 1 white on red/black,
-- frame 2 red on black. Returns the Highlight so the caller can fade it.
local function focusHighlight(focus: Instance?): Highlight?
	if not focus or not focus.Parent then
		return nil
	end
	local h = Instance.new("Highlight")
	h.Name = "ImpactFocus"
	h.Adornee = focus
	h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	h.FillColor = Color3.new(1, 1, 1)
	h.FillTransparency = 0
	h.OutlineColor = BLACK
	h.OutlineTransparency = 0
	h.Parent = focus
	return h
end

local function worldCC(contrast: number, brightness: number): ColorCorrectionEffect
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Saturation = -1
	cc.Contrast = contrast
	cc.Brightness = brightness
	cc.TintColor = Color3.fromRGB(255, 70, 70)
	cc.Parent = Lighting
	return cc
end

-- Red/black impact frame (heavy). The world snaps to a red and black high-contrast look with a red vignette
-- overlay, the focus avatar is cut out as a bright silhouette, the camera gets a hard shake and FOV punch, and a
-- red ring pulses out; three frames (white-on-red, red-on-black, fade). No lines.
-- tint is unused (kept for call compatibility); focus = the avatar model the frame is on.
function ImpactFrame.Flash(seconds: number?, _tint: Color3?, focus: Instance?)
	local total = seconds or 0.34
	local gui = newGui()
	local cc = worldCC(1.5, -0.1)
	local vig = redVignette(gui, 0.42)
	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = BLACK
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.ZIndex = 0
	dim.Parent = gui
	local hl = focusHighlight(focus)
	ImpactFrame.Shake(5)
	ImpactFrame.FovPunch(9, 0.3)

	task.spawn(function()
		task.wait(0.06) -- frame 2: inverted, red silhouette on black
		dim.BackgroundTransparency = 0.12
		cc.Contrast = 2.2
		cc.Brightness = -0.25
		if hl then
			hl.FillColor = RED
			hl.OutlineColor = Color3.new(1, 1, 1)
		end
		screenRing(gui, RED, total * 0.8)
		task.wait(0.06) -- frame 3: fade out
		TweenService:Create(dim, TweenInfo.new(total * 0.55), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(cc, TweenInfo.new(total * 0.55), {
			Saturation = 0,
			Contrast = 0,
			Brightness = 0,
			TintColor = Color3.new(1, 1, 1),
		}):Play()
		for _, f in vig do
			TweenService:Create(f, TweenInfo.new(total * 0.55), { BackgroundTransparency = 1 })
				:Play()
		end
		if hl then
			TweenService:Create(
				hl,
				TweenInfo.new(total * 0.35),
				{ FillTransparency = 1, OutlineTransparency = 1 }
			):Play()
		end
		task.wait(total * 0.75)
		if hl then
			hl:Destroy()
		end
		gui:Destroy()
		cc:Destroy()
	end)
end

-- Light red/black impact frame for ordinary heavy hits: red vignette, one white-on-red silhouette frame, ring,
-- shake and FOV punch. strength ~0.5 .. 2.
function ImpactFrame.Hit(strength: number?, focus: Instance?)
	local k = math.clamp(strength or 1, 0.4, 2)
	local gui = newGui()
	local cc = worldCC(0.9 + 0.4 * k, -0.05)
	local vig = redVignette(gui, 0.3 + 0.08 * k)
	local hl = focusHighlight(focus)
	ImpactFrame.Shake(2 + 1.6 * k)
	ImpactFrame.FovPunch(4 + 4 * k, 0.28)
	task.spawn(function()
		task.wait(0.05)
		if hl then
			hl.FillColor = RED
			hl.OutlineColor = Color3.new(1, 1, 1)
		end
		screenRing(gui, RED, 0.28)
		TweenService:Create(cc, TweenInfo.new(0.2), {
			Saturation = 0,
			Contrast = 0,
			Brightness = 0,
			TintColor = Color3.new(1, 1, 1),
		}):Play()
		for _, f in vig do
			TweenService:Create(f, TweenInfo.new(0.22), { BackgroundTransparency = 1 }):Play()
		end
		if hl then
			TweenService
				:Create(hl, TweenInfo.new(0.15), { FillTransparency = 1, OutlineTransparency = 1 })
				:Play()
		end
		task.wait(0.3)
		if hl then
			hl:Destroy()
		end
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
