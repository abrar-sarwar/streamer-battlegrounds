--!strict
-- Local-only screen punch effects: a short colour punch, camera shake,
-- FOV punch. Everything self-cleans. Shake goes through the player attribute "ShakeAdd", which
-- Presentation.client.luau folds into its bounded camera shake.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local ImpactFrame = {} :: any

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
local INK = Color3.fromRGB(10, 4, 8)
local FIRE = Color3.fromRGB(255, 140, 30)
local THEMES: { [string]: Color3 } = {
	ishow_speed = Color3.fromRGB(50, 140, 255),
	kai_cenat = Color3.fromRGB(170, 90, 255),
	caseoh = Color3.fromRGB(255, 120, 25),
	joe = Color3.fromRGB(255, 200, 45),
	cuffem = Color3.fromRGB(70, 230, 105),
}

-- Speed lines rushing in toward `centre` (screen pixels); each fades to nothing at its inner end.
local function speedLines(gui: ScreenGui, count: number, centre: Vector2, color: Color3)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local reach = cam.ViewportSize.Magnitude
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + math.random() * 0.2
		local gap = cam.ViewportSize.Y * (0.22 + math.random() * 0.25)
		local mid = centre + Vector2.new(math.cos(a), math.sin(a)) * (gap + reach / 2)
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromOffset(mid.X, mid.Y)
		line.Size = UDim2.fromOffset(reach, math.random(3, if i % 5 == 0 then 22 else 10))
		line.Rotation = math.deg(a)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = if i % 3 == 0
			then color
			elseif i % 7 == 0 then Color3.new(1, 1, 1)
			else INK
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 0),
			NumberSequenceKeypoint.new(1, 0),
		})
		fade.Parent = line
		line.Parent = gui
	end
end

local function rootOf(focus: Instance?): BasePart?
	local r = focus and focus:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

-- Two beats, then everything snaps back:
--   1. a hard dark frame with the colour drained and the fighter cut out black
--   2. the character's colour floods back, with speed lines closing on the hit and a layered burst on it
-- Skipped with Reduced Flashing (the burst still plays).
local function frames(
	seconds: number,
	focus: Instance?,
	theme: Color3?,
	strength: number,
	at: Vector3?
)
	local id = focus and focus:GetAttribute("StreamerId")
	local color = theme or (type(id) == "string" and THEMES[id]) or FIRE
	local root = rootOf(focus)
	local pos = at or (root and root.Position)
	if active then
		return
	end
	if pos then
		-- required here, not at the top: HitFx -> DebrisPool -> ImpactFrame would be a cycle
		local HitFx = require(script.Parent:WaitForChild("HitFx")) :: any
		HitFx.Burst(pos, color, strength)
	end
	local cam = Workspace.CurrentCamera
	if not cam or player:GetAttribute("ReducedFlashing") == true then
		return
	end
	active = true
	local centre = cam.ViewportSize / 2
	if pos then
		local screen = cam:WorldToViewportPoint(pos)
		if screen.Z > 0 then
			centre = Vector2.new(
				math.clamp(screen.X, 0, cam.ViewportSize.X),
				math.clamp(screen.Y, 0, cam.ViewportSize.Y)
			)
		end
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ImpactCC"
	cc.Saturation = -1
	cc.Contrast = 1.3
	cc.Brightness = -0.2
	cc.Parent = Lighting
	local hl: Highlight? = nil
	if focus and focus.Parent then
		local h = Instance.new("Highlight")
		h.Name = "ImpactFocus"
		h.Adornee = focus
		h.FillColor = INK
		h.FillTransparency = 0
		h.OutlineColor = color
		h.Parent = focus
		hl = h
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "ImpactFrame"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")
	local first = math.min(0.06, seconds * 0.4)
	task.delay(first, function()
		cc.Saturation = -0.15
		cc.Contrast = 0.55
		cc.Brightness = -0.12
		cc.TintColor = color:Lerp(Color3.new(1, 1, 1), 0.45)
		if hl then
			hl.FillColor = color
			hl.FillTransparency = 0.55
		end
		speedLines(gui, 52, centre, color)
	end)
	task.delay(math.max(seconds, first + 0.08), function()
		if hl then
			hl:Destroy()
		end
		gui:Destroy()
		cc:Destroy()
		active = false
	end)
end

local function flash(theme: Color3?, seconds: number?, focus: Instance?)
	local total = math.min(seconds or 0.34, 0.5)
	frames(math.max(0.2, total * 0.55), focus, theme, 1.8, nil)
	ImpactFrame.Shake(5)
	ImpactFrame.FovPunch(9, 0.3)
end

local function hit(theme: Color3?, strength: number?, focus: Instance?, at: Vector3?)
	local k = math.clamp(strength or 1, 0.4, 2)
	frames(0.12 + 0.04 * k, focus, theme, k, at)
	ImpactFrame.Shake(2 + 1.6 * k)
	ImpactFrame.FovPunch(4 + 4 * k, 0.28)
end

local function distanceTo(pos: Vector3): number
	local root = rootOf(player.Character)
	return if root then (root.Position - pos).Magnitude else math.huge
end

local function arena(theme: Color3?, pos: Vector3, radius: number, strength: number?)
	if distanceTo(pos) <= radius then
		flash(theme, 0.45, nil)
		ImpactFrame.Shake(strength or 4)
		ImpactFrame.FovPunch(14, 0.5)
	end
end

local function bind(api: any, theme: Color3?)
	-- Heavy version (ability finishers). The tint argument is unused, kept for call compatibility.
	api.Flash = function(seconds: number?, _tint: Color3?, focus: Instance?)
		flash(theme, seconds, focus)
	end
	-- Light version for ordinary finishers. strength ~0.5 .. 2.
	api.Hit = function(strength: number?, focus: Instance?)
		hit(theme, strength, focus, nil)
	end
	-- A hit at a world position, felt only by players within `radius` studs of it.
	api.At = function(pos: Vector3, radius: number, strength: number?)
		if distanceTo(pos) <= radius then
			hit(theme, strength, nil, pos)
		end
	end
	-- Arena-wide impact for everyone within `radius` studs of `pos`.
	api.Arena = function(pos: Vector3, radius: number, strength: number?)
		arena(theme, pos, radius, strength)
	end
end

bind(ImpactFrame, nil)

-- The same API in one character's colour.
function ImpactFrame.For(streamerId: string): any
	local api = setmetatable({}, { __index = ImpactFrame })
	bind(api, THEMES[streamerId])
	return api
end

return ImpactFrame
