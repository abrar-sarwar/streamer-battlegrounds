--!strict
-- CaseOh awakening: the LOCAL player's "2011 Jupiter incident" flashback. Client only, cosmetic only.
-- Builds a far-away spacecraft corridor (client parts in Workspace.CaseohVisionEnv at y=6000), a screen overlay
-- (static, VHS tracking, chroma split, scanlines, analog text, title), lighting/audio-muffle effects, and drives the
-- camera (Scriptable) through the 7.5 s timeline. The real character is never moved.
-- CaseohAwakening.client.luau owns the run; it calls Start / Step / ReleaseCamera / Destroy and always calls Destroy.
--   0-1.0   muffled audio, slow push toward his face
--   1.0-2.5 static, VHS, 2-3 frame Jupiter flash, cut back, glitch, corridor
--   2.5-4.5 first-person astronaut (hands, text, window with Jupiter), then rapid flash shots
--   4.5-6.0 back to the battlefield, close on his lowered head and fists (transformation happens in the world)
--   6.0-7.5 head rises, shockwave at PopTime, camera pulls out, title, camera released
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any

local player = Players.LocalPlayer
local rng = Random.new()
local Vision: { [string]: any } = {}

type V = { [string]: any }

local ORIGIN = Vector3.new(0, 6000, 0)
local TEX_SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local FLASH_T = 1.55 -- the first Jupiter flash (2-3 frames)
local CORRIDOR_T = 1.85 -- cut from the glitching battlefield to the corridor
local SHOTS_T = 4.0 -- rapid flash shots start

-- ───────────── helpers ─────────────
local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end
local function seg(t: number, a: number, b: number): number
	return clamp01((t - a) / (b - a))
end
local function smooth(x: number): number
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end
local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end
local function angDiff(a: number, b: number): number
	return (b - a + math.pi) % (2 * math.pi) - math.pi
end

local function reducedFlashing(): boolean
	return Config.CaseOh.ReducedFlashing == true or player:GetAttribute("ReducedFlashing") == true
end
local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end

local function mk(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, val in props do
		(inst :: any)[k] = val
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function envPart(
	parent: Instance,
	size: Vector3,
	pos: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = CFrame.new(ORIGIN + pos)
	p.Parent = parent
	return p
end

local V3 = Vector3.new

-- ellipsoid: a block with a sphere SpecialMesh (Ball parts are not reliably non-uniform)
local function ellipsoid(
	parent: Instance,
	size: Vector3,
	pos: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local p = envPart(parent, size, pos, color, material)
	mk("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, p)
	return p
end
local RGB = Color3.fromRGB

-- ───────────── Jupiter bands ─────────────
local BANDS = {
	RGB(236, 220, 190),
	RGB(205, 160, 110),
	RGB(172, 108, 70),
	RGB(232, 205, 165),
	RGB(140, 92, 62),
	RGB(214, 170, 120),
	RGB(240, 228, 205),
	RGB(186, 128, 84),
}
local function bandColor(i: number): Color3
	local idx = (math.floor((i - 1) / 2) + (i % 3 == 0 and 1 or 0)) % #BANDS + 1
	return BANDS[idx]
end

-- ───────────── environment ─────────────
local function buildJupiter(folder: Folder)
	local R = 150
	local center = V3(0, 6, -330)
	local n = 36
	-- stacked flat cylinders (vertical axis) read as a banded sphere through the window
	for i = 1, n do
		local y = -R + (i - 0.5) * (2 * R / n)
		local d = 2 * math.sqrt(math.max(R * R - y * y, 1))
		local disc = envPart(
			folder,
			V3(2 * R / n + 0.6, d, d),
			center + V3(0, y, 0),
			bandColor(i),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		disc.CFrame = CFrame.new(ORIGIN + center + V3(0, y, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	end
	-- Great Red Spot (an oval facing the window) and its lighter eye
	local dir = V3(0.1, -0.08, 0.99).Unit
	local spotPos = center + dir * (R * 0.985)
	local spot = ellipsoid(
		folder,
		V3(R * 0.32, R * 0.2, R * 0.05),
		spotPos,
		RGB(176, 64, 40),
		Enum.Material.SmoothPlastic
	)
	spot.CFrame = CFrame.lookAt(ORIGIN + spotPos, ORIGIN + spotPos + dir)
	local eye = ellipsoid(
		folder,
		V3(R * 0.16, R * 0.1, R * 0.06),
		spotPos + dir * 1.5,
		RGB(222, 120, 80),
		Enum.Material.SmoothPlastic
	)
	eye.CFrame = CFrame.lookAt(ORIGIN + spotPos + dir * 1.5, ORIGIN + spotPos + dir * 3)
	-- soft orange atmosphere halo behind it
	local halo = envPart(
		folder,
		V3(1, 1, 1) * (R * 2.18),
		center + V3(0, 0, -4),
		RGB(255, 150, 70),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	halo.Transparency = 0.88
	-- black backdrop and a few stars so the sky never shows through the window
	envPart(folder, V3(2400, 1400, 2), V3(0, 0, -620), RGB(2, 2, 6), Enum.Material.SmoothPlastic)
	for _ = 1, 8 do
		local s = envPart(
			folder,
			V3(1, 1, 1) * rng:NextNumber(1.5, 3),
			V3(rng:NextNumber(-300, 300), rng:NextNumber(-120, 160), -610),
			RGB(255, 255, 255),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		s.CanCollide = false
	end
end

local function buildHands(v: V)
	local hands = Instance.new("Folder")
	hands.Name = "Hands"
	v.HandsFolder = hands
	local rig: { any } = {}
	for _, side in { -1, 1 } do
		local GLOVE = RGB(58, 60, 70)
		local SLEEVE = RGB(222, 225, 230)
		local function hp(size: Vector3, color: Color3, mat: Enum.Material): Part
			local p = envPart(hands, size, V3(0, 0, 0), color, mat)
			return p
		end
		local palm = hp(V3(0.95, 0.3, 1.0), GLOVE, Enum.Material.Fabric)
		local cuff = hp(V3(1.2, 0.5, 0.45), RGB(240, 120, 30), Enum.Material.SmoothPlastic)
		local sleeve = hp(V3(1.1, 0.95, 1.8), SLEEVE, Enum.Material.Fabric)
		local thumb = hp(V3(0.3, 0.25, 0.6), GLOVE, Enum.Material.Fabric)
		local fingers: { Part } = {}
		for i = 1, 4 do
			table.insert(fingers, hp(V3(0.2, 0.22, 0.6), GLOVE, Enum.Material.Fabric))
			fingers[i].Name = "Finger" .. i
		end
		table.insert(rig, {
			Side = side,
			Palm = palm,
			Cuff = cuff,
			Sleeve = sleeve,
			Thumb = thumb,
			Fingers = fingers,
		})
	end
	v.Hands = rig
end

local function buildEnv(v: V)
	local folder = Instance.new("Folder")
	folder.Name = "CaseohVisionEnv"
	folder.Parent = Workspace
	v.Env = folder

	local METAL = RGB(78, 82, 92)
	local DARK = RGB(40, 42, 48)
	-- shell: floor, ceiling, walls, rear wall
	envPart(
		folder,
		V3(14.6, 0.6, 72),
		V3(0, -0.3, -25),
		RGB(46, 48, 54),
		Enum.Material.DiamondPlate
	)
	envPart(folder, V3(14.6, 0.6, 72), V3(0, 9.3, -25), RGB(58, 60, 66), Enum.Material.Metal)
	envPart(folder, V3(0.6, 9.6, 72), V3(-7.3, 4.5, -25), METAL, Enum.Material.Metal)
	envPart(folder, V3(0.6, 9.6, 72), V3(7.3, 4.5, -25), METAL, Enum.Material.Metal)
	envPart(folder, V3(14.6, 9.6, 0.6), V3(0, 4.5, 11), DARK, Enum.Material.Metal)
	-- end wall with the window opening (x -5..5, y 2.5..7)
	envPart(folder, V3(14.6, 2.5, 0.6), V3(0, 1.25, -60.3), METAL, Enum.Material.Metal)
	envPart(folder, V3(14.6, 2.3, 0.6), V3(0, 8.15, -60.3), METAL, Enum.Material.Metal)
	envPart(folder, V3(2.3, 4.5, 0.6), V3(-6.15, 4.75, -60.3), METAL, Enum.Material.Metal)
	envPart(folder, V3(2.3, 4.5, 0.6), V3(6.15, 4.75, -60.3), METAL, Enum.Material.Metal)
	local glass = envPart(
		folder,
		V3(10, 4.5, 0.1),
		V3(0, 4.75, -60.05),
		RGB(150, 190, 220),
		Enum.Material.Glass
	)
	glass.Transparency = 0.82
	envPart(folder, V3(10.6, 0.35, 0.8), V3(0, 2.45, -59.9), DARK, Enum.Material.Metal)
	envPart(folder, V3(10.6, 0.35, 0.8), V3(0, 7.05, -59.9), DARK, Enum.Material.Metal)
	envPart(folder, V3(0.35, 4.8, 0.8), V3(-5.1, 4.75, -59.9), DARK, Enum.Material.Metal)
	envPart(folder, V3(0.35, 4.8, 0.8), V3(5.1, 4.75, -59.9), DARK, Enum.Material.Metal)

	-- ribs
	for _, z in { -2, -14, -26, -38, -50 } do
		envPart(folder, V3(0.9, 9, 1.2), V3(-6.6, 4.5, z), RGB(96, 100, 108), Enum.Material.Metal)
		envPart(folder, V3(0.9, 9, 1.2), V3(6.6, 4.5, z), RGB(96, 100, 108), Enum.Material.Metal)
		envPart(folder, V3(14, 0.8, 1.2), V3(0, 8.6, z), RGB(96, 100, 108), Enum.Material.Metal)
	end

	-- flickering ceiling strips
	local ceil: { any } = {}
	for i, z in { -8, -20, -32, -44, -56 } do
		local p = envPart(
			folder,
			V3(2.6, 0.18, 5),
			V3(0, 8.45, z),
			RGB(225, 238, 255),
			Enum.Material.Neon
		)
		local l = mk("PointLight", {
			Color = RGB(200, 220, 255),
			Range = 22,
			Brightness = 1.5,
			Shadows = false,
		}, p)
		table.insert(ceil, { Part = p, Light = l, Base = 1.5, Idx = i })
	end
	v.CeilLights = ceil

	-- red emergency beads (pulsing)
	local reds: { any } = {}
	for i, z in { -6, -18, -30, -42, -54 } do
		local sideX = if i % 2 == 0 then -6.6 else 6.6
		local p = envPart(
			folder,
			V3(0.8, 0.8, 0.8),
			V3(sideX, 6.6, z),
			RGB(255, 30, 30),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		local l = mk("PointLight", {
			Color = RGB(255, 40, 30),
			Range = 20,
			Brightness = 2.4,
			Shadows = false,
		}, p)
		table.insert(reds, { Part = p, Light = l, Idx = i })
	end
	v.RedLights = reds

	-- damaged panels (buckled plates)
	for i = 1, 5 do
		local z = -4 - i * 10
		local sideX = if i % 2 == 0 then -6.2 else 6.2
		local panel = envPart(
			folder,
			V3(0.25, rng:NextNumber(2.5, 4), rng:NextNumber(3, 5)),
			V3(sideX, rng:NextNumber(2.5, 5), z),
			RGB(60, 62, 70),
			Enum.Material.CorrodedMetal
		)
		panel.CFrame = panel.CFrame
			* CFrame.Angles(
				rng:NextNumber(-0.3, 0.3),
				rng:NextNumber(-0.2, 0.2),
				rng:NextNumber(-0.4, 0.4)
			)
	end

	-- floating debris
	local debris: { any } = {}
	for _ = 1, 10 do
		local s = rng:NextNumber(0.3, 0.9)
		local base = V3(rng:NextNumber(-5, 5), rng:NextNumber(1.5, 7), rng:NextNumber(-55, 6))
		local p = envPart(
			folder,
			V3(s, s * rng:NextNumber(0.4, 1), s * rng:NextNumber(0.6, 1.4)),
			base,
			RGB(rng:NextInteger(70, 110), rng:NextInteger(70, 105), rng:NextInteger(75, 110)),
			Enum.Material.Metal
		)
		table.insert(debris, {
			Part = p,
			Base = base,
			Ph = rng:NextNumber(0, 6),
			Spin = V3(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)),
		})
	end
	v.Debris = debris

	-- low fog and floating dust
	local fogPart = envPart(
		folder,
		V3(12, 0.4, 60),
		V3(0, 0.9, -25),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic
	)
	fogPart.Transparency = 1
	mk("ParticleEmitter", {
		Texture = TEX_SMOKE,
		Color = ColorSequence.new(RGB(170, 120, 120)),
		Size = NumberSequence.new(5, 8),
		Lifetime = NumberRange.new(5, 8),
		Rate = 7,
		Speed = NumberRange.new(0.2, 0.8),
		SpreadAngle = Vector2.new(30, 30),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.86),
			NumberSequenceKeypoint.new(1, 1),
		}),
		LightEmission = 0.1,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	}, fogPart)
	local dustPart = envPart(
		folder,
		V3(12, 7, 60),
		V3(0, 4.5, -25),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic
	)
	dustPart.Transparency = 1
	mk("ParticleEmitter", {
		Texture = TEX_SPARK,
		Color = ColorSequence.new(RGB(255, 190, 160)),
		Size = NumberSequence.new(0.12, 0.05),
		Lifetime = NumberRange.new(3, 5),
		Rate = 8,
		Speed = NumberRange.new(0.1, 0.5),
		SpreadAngle = Vector2.new(180, 180),
		Transparency = NumberSequence.new(0.2, 1),
		LightEmission = 0.5,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	}, dustPart)

	-- props for the rapid flash shots: damaged helmet, warning monitor, astronaut silhouette
	local helmetPos = V3(-3.5, 3.2, -16)
	v.HelmetPos = helmetPos
	local helm = envPart(
		folder,
		V3(1, 1, 1) * 2.6,
		helmetPos,
		RGB(230, 232, 236),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	local visor = ellipsoid(
		folder,
		V3(2.0, 1.5, 1.0),
		helmetPos + V3(0, 0, 1.0),
		RGB(15, 18, 28),
		Enum.Material.Glass
	)
	visor.Transparency = 0.25
	for _ = 1, 3 do
		local crack = envPart(
			folder,
			V3(0.06, rng:NextNumber(0.8, 1.5), 0.06),
			helmetPos + V3(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.3, 0.4), 1.5),
			RGB(255, 255, 255),
			Enum.Material.Neon
		)
		crack.CFrame = crack.CFrame * CFrame.Angles(0, 0, rng:NextNumber(-0.8, 0.8))
	end
	v.HelmetPart = helm

	local monitorPos = V3(6.5, 4.2, -22)
	v.MonitorPos = monitorPos
	envPart(
		folder,
		V3(0.6, 2.8, 3.8),
		monitorPos + V3(0.3, 0, 0),
		RGB(25, 26, 30),
		Enum.Material.Metal
	)
	local screen = envPart(
		folder,
		V3(0.1, 2.3, 3.3),
		monitorPos + V3(-0.02, 0, 0),
		RGB(180, 20, 20),
		Enum.Material.Neon
	)
	local sg = mk("SurfaceGui", {
		Face = Enum.NormalId.Left,
		SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
		CanvasSize = Vector2.new(330, 230),
		LightInfluence = 0,
	}, screen)
	mk("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.Code,
		Text = "WARNING\nPRESSURE LOSS\nO2 LOW",
		TextColor3 = RGB(255, 235, 220),
		TextScaled = true,
	}, sg)
	v.MonitorScreen = screen

	local sil = RGB(6, 6, 9)
	local sx, sz = 0, -52
	envPart(folder, V3(1.9, 2.5, 1.2), V3(sx, 3.7, sz), sil, Enum.Material.SmoothPlastic)
	envPart(
		folder,
		V3(1.4, 1.4, 1.4),
		V3(sx, 5.7, sz),
		sil,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	envPart(folder, V3(0.7, 2.4, 0.8), V3(sx - 1.4, 3.6, sz), sil, Enum.Material.SmoothPlastic)
	envPart(folder, V3(0.7, 2.4, 0.8), V3(sx + 1.4, 3.6, sz), sil, Enum.Material.SmoothPlastic)
	envPart(folder, V3(0.8, 2.6, 0.9), V3(sx - 0.5, 1.3, sz), sil, Enum.Material.SmoothPlastic)
	envPart(folder, V3(0.8, 2.6, 0.9), V3(sx + 0.5, 1.3, sz), sil, Enum.Material.SmoothPlastic)

	buildJupiter(folder)
	buildHands(v)
end

-- The same spacecraft for other presentations (Lib/ShipScene): returns buildEnv's handles and the origin it used.
function Vision.BuildEnvironment(): (V, Vector3)
	local v: V = {}
	buildEnv(v)
	return v, ORIGIN
end

-- ───────────── overlay gui ─────────────
local function full(
	name: string,
	color: Color3,
	transparency: number,
	z: number,
	parent: Instance
): Frame
	return mk("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
		ZIndex = z,
	}, parent)
end

local function textLine(
	parent: Instance,
	text: string,
	y: number,
	size: number,
	z: number
): { TextLabel }
	local out: { TextLabel } = {}
	for i, col in { RGB(255, 40, 40), RGB(40, 230, 255), RGB(235, 240, 235) } do
		local lbl = mk("TextLabel", {
			Size = UDim2.new(0.6, 0, 0, size + 6),
			Position = UDim2.fromScale(0.06, y),
			BackgroundTransparency = 1,
			Font = Enum.Font.Code,
			Text = text,
			TextSize = size,
			TextColor3 = col,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTransparency = if i == 3 then 0.05 else 0.45,
			Visible = false,
			ZIndex = z + i,
		}, parent)
		table.insert(out, lbl)
	end
	return out
end

local function buildGui(v: V)
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = mk("ScreenGui", {
		Name = "CaseohVision",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 800,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)
	v.Gui = gui

	-- Jupiter (flash / zoom shot)
	local jbg = full("JupiterBG", RGB(2, 2, 6), 0, 1, gui)
	jbg.Visible = false
	v.JupBG = jbg
	local jc = mk("Frame", {
		Name = "Jupiter",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.15, 1.15),
		BackgroundTransparency = 1,
		ZIndex = 2,
	}, jbg)
	mk("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height }, jc)
	v.JupC = jc
	local disc = mk("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 2,
	}, jc)
	mk("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
	local keys: { ColorSequenceKeypoint } = {}
	for k = 0, 19 do
		table.insert(keys, ColorSequenceKeypoint.new(k / 19, bandColor(k * 2 + 1)))
	end
	mk("UIGradient", { Rotation = 90, Color = ColorSequence.new(keys) }, disc)
	mk("UIStroke", { Color = RGB(255, 160, 80), Thickness = 5, Transparency = 0.55 }, disc)
	local spot = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.63, 0.63),
		Size = UDim2.fromScale(0.3, 0.18),
		BackgroundColor3 = RGB(176, 64, 40),
		BorderSizePixel = 0,
		ZIndex = 3,
	}, jc)
	mk("UICorner", { CornerRadius = UDim.new(0.5, 0) }, spot)
	local eye = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = RGB(222, 120, 80),
		BorderSizePixel = 0,
	}, spot)
	mk("UICorner", { CornerRadius = UDim.new(0.5, 0) }, eye)
	local shade = mk("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 4,
	}, jc)
	mk("UICorner", { CornerRadius = UDim.new(0.5, 0) }, shade)
	mk("UIGradient", {
		Rotation = 20,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.95),
			NumberSequenceKeypoint.new(0.45, 0.78),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
	}, shade)

	-- the frightened-CaseOh shot: silhouette shapes in red light
	local fr = full("Fright", RGB(38, 4, 6), 0, 3, gui)
	fr.Visible = false
	v.Fright = fr
	mk("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(RGB(110, 10, 12), RGB(14, 0, 2)),
	}, fr)
	local box = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 3,
	}, fr)
	mk("UIAspectRatioConstraint", { AspectRatio = 1, DominantAxis = Enum.DominantAxis.Height }, box)
	local function shape(
		pos: UDim2,
		size: UDim2,
		color: Color3,
		round: number,
		parent: Instance,
		rot: number?
	): Frame
		local f = mk("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = pos,
			Size = size,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Rotation = rot or 0,
			ZIndex = 3,
		}, parent)
		mk("UICorner", { CornerRadius = UDim.new(round, 0) }, f)
		return f
	end
	shape(UDim2.fromScale(0.5, 0.98), UDim2.fromScale(0.95, 0.55), RGB(70, 22, 22), 0.4, box)
	shape(UDim2.fromScale(0.5, 0.44), UDim2.fromScale(0.5, 0.52), RGB(150, 84, 70), 0.5, box)
	for _, ex in { 0.4, 0.6 } do
		local eyeW = shape(
			UDim2.fromScale(ex, 0.4),
			UDim2.fromScale(0.13, 0.13),
			RGB(250, 245, 240),
			0.5,
			box
		)
		shape(UDim2.fromScale(0.5, 0.44), UDim2.fromScale(0.3, 0.3), RGB(10, 0, 0), 0.5, eyeW)
	end
	shape(UDim2.fromScale(0.39, 0.3), UDim2.fromScale(0.16, 0.025), RGB(30, 10, 10), 0.3, box, 18)
	shape(UDim2.fromScale(0.61, 0.3), UDim2.fromScale(0.16, 0.025), RGB(30, 10, 10), 0.3, box, -18)
	shape(UDim2.fromScale(0.5, 0.6), UDim2.fromScale(0.16, 0.12), RGB(12, 0, 0), 0.5, box)
	shape(UDim2.fromScale(0.68, 0.5), UDim2.fromScale(0.02, 0.05), RGB(190, 220, 255), 0.5, box)
	full("RedWash", RGB(255, 0, 0), 0.75, 4, fr)

	-- hard-cut black
	v.Black = full("Black", Color3.new(0, 0, 0), 1, 5, gui)

	-- static noise pool, tracking bars, chroma split
	local noise = mk(
		"Frame",
		{ Name = "Noise", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 10 },
		gui
	)
	v.Noise = {}
	for _ = 1, 28 do
		local f = mk("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 10,
		}, noise)
		table.insert(v.Noise, f)
	end
	v.Bars = {}
	for _ = 1, 3 do
		local b = mk("Frame", {
			Size = UDim2.fromScale(1, 0.035),
			BackgroundColor3 = RGB(230, 235, 240),
			BackgroundTransparency = 0.8,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 11,
		}, gui)
		table.insert(v.Bars, b)
	end
	v.ChromaR = full("ChromaR", RGB(255, 0, 40), 0.95, 12, gui)
	v.ChromaB = full("ChromaB", RGB(0, 190, 255), 0.95, 12, gui)
	v.ChromaR.Visible = false
	v.ChromaB.Visible = false

	-- helmet vignette (4 gradient edges)
	local vig = mk("Frame", {
		Name = "Vignette",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 20,
		Visible = false,
	}, gui)
	v.Vig = vig
	local edges: { { any } } = {
		{ 0, UDim2.fromScale(0.2, 1), UDim2.fromScale(0, 0) },
		{ 180, UDim2.fromScale(0.2, 1), UDim2.fromScale(0.8, 0) },
		{ 90, UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0) },
		{ 270, UDim2.fromScale(1, 0.22), UDim2.fromScale(0, 0.78) },
	}
	for _, def in edges do
		local f = mk("Frame", {
			Size = def[2],
			Position = def[3],
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			ZIndex = 20,
		}, vig)
		mk("UIGradient", {
			Rotation = def[1],
			Transparency = NumberSequence.new(0.1, 1),
		}, f)
	end

	-- analog text
	local txt = mk(
		"Frame",
		{ Name = "Text", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 30 },
		gui
	)
	v.TextLines = {
		{ Labels = textLine(txt, "CLASSIFIED RECORDING", 0.12, 30, 30), At = 2.55 },
		{ Labels = textLine(txt, "MISSION DATE: 2011", 0.19, 26, 30), At = 2.95 },
		{ Labels = textLine(txt, "LOCATION: JUPITER", 0.25, 26, 30), At = 3.35 },
	}
	v.Rec = mk("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.94, 0.12),
		Size = UDim2.fromOffset(160, 28),
		BackgroundTransparency = 1,
		Font = Enum.Font.Code,
		Text = "REC",
		TextSize = 26,
		TextColor3 = RGB(255, 50, 50),
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
		ZIndex = 34,
	}, txt)
	v.Timecode = mk("TextLabel", {
		Position = UDim2.fromScale(0.06, 0.84),
		Size = UDim2.fromOffset(300, 24),
		BackgroundTransparency = 1,
		Font = Enum.Font.Code,
		Text = "00:00:00:00",
		TextSize = 22,
		TextColor3 = RGB(235, 240, 235),
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		ZIndex = 34,
	}, txt)

	-- scanlines
	local scan = mk("Frame", {
		Name = "Scan",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 40,
		Visible = false,
	}, gui)
	v.Scan = scan
	for i = 0, 45 do
		mk("Frame", {
			Position = UDim2.fromScale(0, i / 45),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			ZIndex = 40,
		}, scan)
	end

	-- letterbox
	v.BarTop = mk("Frame", {
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 50,
	}, gui)
	v.BarBot = mk("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BorderSizePixel = 0,
		ZIndex = 50,
	}, gui)

	-- title
	local title = mk("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.78, 0.075),
		BackgroundTransparency = 1,
		Font = Enum.Font.Michroma,
		Text = "THE 2011 JUPITER INCIDENT",
		TextScaled = true,
		TextColor3 = RGB(238, 236, 232),
		TextTransparency = 1,
		ZIndex = 60,
	}, gui)
	mk("UIStroke", { Color = RGB(150, 10, 10), Thickness = 1.5, Transparency = 0.2 }, title)
	v.Title = title
	v.TitleScale = mk("UIScale", { Scale = 1.1 }, title)
	v.TitleLineTop = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.435),
		Size = UDim2.fromScale(0, 0.002),
		BackgroundColor3 = RGB(190, 20, 20),
		BorderSizePixel = 0,
		ZIndex = 60,
	}, gui)
	v.TitleLineBot = mk("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.565),
		Size = UDim2.fromScale(0, 0.002),
		BackgroundColor3 = RGB(190, 20, 20),
		BorderSizePixel = 0,
		ZIndex = 60,
	}, gui)
end

-- ───────────── lighting / audio effects ─────────────
local function buildEffects(v: V)
	v.CC = mk("ColorCorrectionEffect", { Name = "CaseohVisionCC" }, Lighting)
	v.Blur = mk("BlurEffect", { Name = "CaseohVisionBlur", Size = 0 }, Lighting)
	v.EQ = mk(
		"EqualizerSoundEffect",
		{ Name = "CaseohMuffleEQ", LowGain = 0, MidGain = 0, HighGain = 0 },
		SoundService
	)
	v.Reverb = mk(
		"ReverbSoundEffect",
		{ Name = "CaseohMuffleReverb", WetLevel = -80, DryLevel = 0 },
		SoundService
	)
end

-- ───────────── lifecycle ─────────────
-- Builds everything. Raises on failure; the caller then calls Vision.Destroy (safe on a half-built vision).
function Vision.new(model: Model, root: BasePart, duration: number): V
	local cfg = Config.CaseOh.Awakening
	local cam = Workspace.CurrentCamera
	local v: V = {
		Model = model,
		Root = root,
		Duration = duration,
		Phases = cfg.Phases,
		Pop = cfg.PopTime,
		Cam = cam,
		Active = false,
		Destroyed = false,
		Reduced = reducedFlashing(),
		NextTick = 0,
		SavedType = if cam then cam.CameraType else Enum.CameraType.Custom,
		SavedFov = if cam
				and cam.FieldOfView >= 50
				and cam.FieldOfView <= 90
			then cam.FieldOfView
			else 70,
		StartAng = 0,
		StartR = 12,
		StartH = 4,
		ShotList = if reducedFlashing() then { 1, 3, 6 } else { 1, 2, 3, 4, 5, 6 },
		FlashLen = if reducedFlashing() then 0.3 else 0.055,
	}
	local built, err = pcall(function()
		buildEffects(v)
		buildGui(v)
		buildEnv(v)
	end)
	if not built then
		Vision.Destroy(v) -- no half-built folders / effects left behind
		error(err, 0)
	end
	-- starting orbit parameters from the player's current camera
	if cam then
		local head = root.Position + Vector3.new(0, 1.5, 0)
		local h = model:FindFirstChild("Head")
		if h and h:IsA("BasePart") then
			head = h.Position
		end
		local o = cam.CFrame.Position - head
		v.StartAng = math.atan2(o.X, o.Z)
		v.StartR = math.clamp(Vector3.new(o.X, 0, o.Z).Magnitude, 6, 30)
		v.StartH = math.clamp(o.Y, -1, 12)
	end
	return v
end

-- takes the camera (Scriptable). CaseohAwakening binds the render step.
function Vision.Start(v: V)
	local cam = v.Cam :: Camera?
	if not cam then
		error("no camera")
	end
	player:SetAttribute("CinematicCamera", true) -- before Scriptable so the Locomotion watchdog stays quiet
	cam.CameraType = Enum.CameraType.Scriptable
	v.Active = true
end

function Vision.ReleaseCamera(v: V)
	if not v.Active then
		return
	end
	v.Active = false
	pcall(function()
		local cam = Workspace.CurrentCamera
		if cam then
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local from = (root.CFrame * CFrame.new(0, 3, 14)).Position
				cam.CFrame = CFrame.lookAt(from, root.Position)
			end
			cam.FieldOfView = v.SavedFov
			if hum then
				cam.CameraSubject = hum
			end
			cam.CameraType = Enum.CameraType.Custom
		end
	end)
	pcall(function()
		player:SetAttribute("CinematicCamera", false)
	end)
end

function Vision.Destroy(v: V)
	if v.Destroyed then
		return
	end
	v.Destroyed = true
	Vision.ReleaseCamera(v)
	for _, key in { "Gui", "Env", "HandsFolder", "CC", "Blur", "EQ", "Reverb" } do
		local inst = v[key]
		if inst then
			pcall(function()
				(inst :: Instance):Destroy()
			end)
			v[key] = nil
		end
	end
end

-- ───────────── camera poses ─────────────
local function headPos(v: V): Vector3
	local h = (v.Model :: Model):FindFirstChild("Head")
	if h and h:IsA("BasePart") then
		return h.Position
	end
	return (v.Root :: BasePart).Position + Vector3.new(0, 1.5, 0)
end

local function polar(focus: Vector3, ang: number, r: number, h: number, look: Vector3): CFrame
	return CFrame.lookAt(focus + Vector3.new(math.sin(ang) * r, h, math.cos(ang) * r), look)
end

local function realPose(v: V, t: number): (CFrame, number)
	local P = v.Phases
	local root = v.Root :: BasePart
	local head = headPos(v)
	local f = root.CFrame.LookVector
	f = Vector3.new(f.X, 0, f.Z)
	f = if f.Magnitude > 0.01 then f.Unit else Vector3.new(0, 0, -1)
	local faceAng = math.atan2(f.X, f.Z)
	local u = smooth(seg(t, 0, 2.3))
	local ang = v.StartAng + angDiff(v.StartAng, faceAng) * u
	local r = lerp(v.StartR, 4.4, u)
	local h = lerp(v.StartH, 0.5, u)
	local fov = lerp(v.SavedFov, 56, u)
	local lookOff = 0
	local focus = head
	local lookAt = head
	if t >= P[3] then
		local d = seg(t, P[3], P[4])
		r = lerp(4.4, 3.5, smooth(d))
		h = lerp(0.5, 0.1, d)
		lookOff = -1.4 * smooth(seg(t, P[3], P[4] - 0.1)) + 1.7 * smooth(seg(t, P[4], v.Pop + 0.3))
		ang += 0.06 * math.sin(t * 0.8)
		lookAt = head + Vector3.new(0, lookOff, 0)
	end
	if t >= v.Pop + 0.05 then
		local e = smooth(seg(t, v.Pop + 0.05, v.Duration))
		ang = faceAng + math.pi * e
		r = lerp(3.5, 14, e)
		h = lerp(0.1, 3, e)
		focus = head:Lerp(root.Position, e)
		lookAt = lookAt:Lerp(root.Position, e)
		fov = lerp(56, v.SavedFov, e)
	end
	if t >= v.Pop then
		fov += 12 * math.exp(-(t - v.Pop) * 6)
	end
	local cf = polar(focus, ang, r, h, lookAt)
	if t >= v.Pop and not reducedShake() then
		local amp = 0.7 * math.exp(-(t - v.Pop) * 5)
		cf *= CFrame.new(math.noise(t * 31, 1.3) * amp, math.noise(t * 29, 7.7) * amp, 0)
	end
	return cf, fov
end

local function envPose(v: V, t: number, mode: string, shot: number): (CFrame, number)
	local P = v.Phases
	if mode == "corridor" then
		local z = lerp(10, -2, smooth(seg(t, CORRIDOR_T, P[2])))
		return CFrame.new(ORIGIN + V3(0, 4.2, z)) * CFrame.Angles(0, 0, 0.05 * math.sin(t * 7)), 72
	elseif mode == "fp" then
		local down = 1 - smooth(seg(t, 3.15, 3.75))
		local yaw = 0.55 * (1 - smooth(seg(t, 3.15, 4.0)))
		local pitch = lerp(0.03, -0.78, down) + 0.025 * math.sin(t * 2.2)
		local z = -26 - 4 * smooth(seg(t, 3.0, 4.0))
		local pos = V3(0.05 * math.sin(t * 1.1), 4.3 + 0.07 * math.sin(t * 2.2), z)
		return CFrame.new(ORIGIN + pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(
			pitch,
			0,
			0.02 * math.sin(t * 0.9)
		),
			82
	end
	-- rapid flash shots
	if shot == 2 then
		return CFrame.new(ORIGIN + V3(0, 4, 2)) * CFrame.Angles(0, 0, 0.14), 78
	elseif shot == 3 then
		local hp = v.HelmetPos :: Vector3
		return CFrame.lookAt(ORIGIN + hp + V3(1.6, 0.5, 4), ORIGIN + hp) * CFrame.Angles(
			0,
			0,
			-0.12
		),
			60
	elseif shot == 4 then
		local mp = v.MonitorPos :: Vector3
		return CFrame.lookAt(ORIGIN + V3(2.8, 4, -17.5), ORIGIN + mp) * CFrame.Angles(0, 0, 0.1), 60
	elseif shot == 5 then
		return CFrame.lookAt(ORIGIN + V3(0, 3.6, -34), ORIGIN + V3(0, 4.4, -52)), 55
	end
	return CFrame.new(ORIGIN + V3(0, 4, 2)), 70
end

-- ───────────── per-frame ─────────────
local function glitchLevel(v: V, t: number): number
	local P = v.Phases
	if t < P[1] then
		return 0.08 + 0.12 * seg(t, 0.4, P[1])
	elseif t < 1.18 then
		return 0.9
	elseif t < FLASH_T then
		return 0.4
	elseif t < 1.7 then
		return 1
	elseif t < CORRIDOR_T then
		return 0.8
	elseif t < P[2] then
		return 0.3
	elseif t < SHOTS_T then
		return 0.2 + 0.08 * math.sin(t * 5)
	elseif t < P[3] then
		return 0.7
	elseif t < P[4] then
		return 0.45 + 0.5 * seg(t, P[3], P[4])
	elseif t < v.Pop then
		return 1
	end
	return 0
end

local function updateStatic(v: V, level: number, now: number)
	local reduced = v.Reduced
	-- reduced flashing: refresh the noise only a few times per second and at half strength
	if reduced then
		if now < v.NextTick then
			return
		end
		v.NextTick = now + 0.25
		level *= 0.5
	end
	local noise = v.Noise :: { Frame }
	local active = if level > 0.02 then math.floor(level * #noise + 0.5) else 0
	for i, f in noise do
		if i <= active then
			f.Visible = true
			f.Position = UDim2.fromScale(rng:NextNumber(0, 1), rng:NextNumber(0, 1))
			f.Size = UDim2.fromScale(rng:NextNumber(0.05, 0.5), rng:NextNumber(0.002, 0.02))
			f.BackgroundTransparency = rng:NextNumber(0.25, 0.75)
			local g = rng:NextInteger(120, 255)
			f.BackgroundColor3 = Color3.fromRGB(g, g, g)
		else
			f.Visible = false
		end
	end
end

local function setBars(v: V, show: boolean, t: number, level: number)
	for i, b in v.Bars :: { Frame } do
		b.Visible = show
		if show then
			b.Position = UDim2.fromScale(0, (t * (0.35 + 0.1 * i) + i * 0.33) % 1)
			b.BackgroundTransparency = math.clamp(0.9 - level * 0.3, 0.5, 0.95)
		end
	end
end

function Vision.Step(v: V, t: number, _dt: number)
	if v.Destroyed then
		return
	end
	local P = v.Phases
	local cam = v.Cam :: Camera?
	local reduced: boolean = v.Reduced
	local now = os.clock()
	local level = glitchLevel(v, t)

	-- which view?
	local mode = "real"
	local shot = 0
	if t >= CORRIDOR_T and t < P[2] then
		mode = "corridor"
	elseif t >= P[2] and t < SHOTS_T then
		mode = "fp"
	elseif t >= SHOTS_T and t < P[3] then
		mode = "shots"
		local list = v.ShotList :: { number }
		local k = math.clamp(math.floor(seg(t, SHOTS_T, P[3]) * #list) + 1, 1, #list)
		shot = list[k]
	end
	local jupFlash = t >= FLASH_T and t < FLASH_T + v.FlashLen
	local jupShot = mode == "shots" and shot == 1
	local fright = mode == "shots" and shot == 6

	-- camera
	if v.Active and cam and t < v.Duration then
		local cf: CFrame, fov: number
		if mode == "real" then
			cf, fov = realPose(v, t)
		else
			cf, fov = envPose(v, t, mode, shot)
		end
		if level > 0.5 and not reducedShake() then
			cf *= CFrame.Angles(
				rng:NextNumber(-1, 1) * 0.006 * level,
				rng:NextNumber(-1, 1) * 0.006 * level,
				0
			)
		end
		cam.CFrame = cf
		cam.FieldOfView = fov
	end

	-- env animation (only when it is on screen)
	local inEnv = mode ~= "real"
	if inEnv then
		local rate = if reduced then 2 else 9
		for _, l in v.CeilLights :: { any } do
			local on = math.noise(l.Idx * 7.3, t * rate) > -0.15
			l.Light.Brightness = if on then l.Base else 0.15
			l.Part.Color = if on then RGB(225, 238, 255) else RGB(40, 44, 52)
		end
		for _, l in v.RedLights :: { any } do
			local pulse = 0.5 + 0.5 * math.sin(t * 5 + l.Idx)
			l.Light.Brightness = 0.8 + 2.6 * pulse
		end
		for _, d in v.Debris :: { any } do
			local b: Vector3 = d.Base
			local ph: number = d.Ph
			local pos = b
				+ V3(
					math.sin(t * 0.6 + ph) * 0.6,
					math.cos(t * 0.5 + ph * 1.3) * 0.5,
					math.sin(t * 0.4 + ph * 0.7) * 0.8
				)
			local sp: Vector3 = d.Spin
			d.Part.CFrame = CFrame.new(ORIGIN + pos)
				* CFrame.Angles(t * sp.X * 0.7, t * sp.Y * 0.7, t * sp.Z * 0.7)
		end
		local screen = v.MonitorScreen :: Part
		screen.Color = if math.sin(t * (reduced and 3 or 11)) > 0
			then RGB(190, 20, 20)
			else RGB(70, 8, 8)
	end

	-- hands (first person only)
	local hands = v.HandsFolder :: Folder
	local showHands = mode == "fp" and t < 3.95
	if showHands then
		if hands.Parent == nil then
			hands.Parent = v.Env
		end
		local camCF: CFrame = if cam then cam.CFrame else CFrame.new()
		local drop = 2.2 * smooth(seg(t, 3.1, 3.8))
		for _, hd in v.Hands :: { any } do
			local side: number = hd.Side
			local curl = 0.45 + 0.3 * math.sin(t * 2.6 + side)
			local palmCF = camCF
				* CFrame.new(side * 0.8, -0.35 - drop, -1.9)
				* CFrame.Angles(math.rad(-12), side * math.rad(-12), side * math.rad(8))
			hd.Palm.CFrame = palmCF
			hd.Cuff.CFrame = palmCF * CFrame.new(0, -0.05, 0.7)
			hd.Sleeve.CFrame = palmCF * CFrame.new(0, -0.15, 1.5) * CFrame.Angles(math.rad(8), 0, 0)
			hd.Thumb.CFrame = palmCF
				* CFrame.new(-side * 0.6, 0.02, -0.15)
				* CFrame.Angles(0, side * 0.5, 0)
				* CFrame.new(0, 0, -0.1)
			for i, fp in hd.Fingers :: { Part } do
				local x = (i - 2.5) * 0.24
				fp.CFrame = palmCF
					* CFrame.new(x, 0, -0.5)
					* CFrame.Angles(-curl, 0, 0)
					* CFrame.new(0, 0, -0.3)
			end
		end
	elseif hands.Parent ~= nil then
		hands.Parent = nil
	end

	-- gui layers
	local jbg = v.JupBG :: Frame
	local jupVisible = (jupFlash or jupShot) and mode ~= "fp"
	jbg.Visible = jupVisible
	if jupVisible then
		local jc = v.JupC :: Frame
		if jupShot then
			jc.Size = UDim2.fromScale(3.4, 3.4)
			jc.Position = UDim2.fromScale(0.28, 0.3)
		else
			jc.Size = UDim2.fromScale(1.15, 1.15)
			jc.Position = UDim2.fromScale(0.5, 0.5)
		end
		-- reduced flashing: the flash is a dimmed fade instead of a hard cut
		jbg.BackgroundTransparency = if reduced then 0.45 else 0
	end
	local frightFrame = v.Fright :: Frame
	frightFrame.Visible = fright
	local black = v.Black :: Frame
	-- hard cuts: a one-frame black dip on every view change
	local cutKey = mode .. shot .. (if jupFlash then "f" else "")
	if cutKey ~= v.LastCut then
		v.LastCut = cutKey
		v.CutAt = now
	end
	local sinceCut = now - ((v.CutAt :: number?) or 0)
	black.BackgroundTransparency = if reduced then 1 else (if sinceCut < 0.04 then 0.2 else 1)

	updateStatic(v, level, now)
	setBars(v, level > 0.3 and not reduced or (reduced and level > 0.6), t, level)
	local cr, cb = v.ChromaR :: Frame, v.ChromaB :: Frame
	local chroma = level > 0.25
	cr.Visible = chroma
	cb.Visible = chroma
	if chroma then
		local spread = level * (if reduced then 3 else 9)
		cr.Position = UDim2.fromOffset(-spread * rng:NextNumber(0.4, 1), 0)
		cb.Position = UDim2.fromOffset(spread * rng:NextNumber(0.4, 1), 0)
		cr.BackgroundTransparency = 0.95 - 0.05 * level
		cb.BackgroundTransparency = 0.95 - 0.05 * level
	end

	local fpOrShots = mode == "fp" or mode == "shots"
	local vigFrame = v.Vig :: Frame
	vigFrame.Visible = mode == "fp" or (t >= P[3] and t < v.Pop)
	local scanFrame = v.Scan :: Frame
	scanFrame.Visible = fpOrShots or level > 0.6
	if scanFrame.Visible then
		scanFrame.Position = UDim2.fromOffset(0, -((t * 40) % 8))
	end

	-- text overlays
	local showText = mode == "fp" and t < SHOTS_T
	for _, line in v.TextLines :: { any } do
		local on = showText and t >= line.At
		for i, lbl in line.Labels :: { TextLabel } do
			lbl.Visible = on
			if on then
				local jit = level * (if reduced then 1 else 3)
				local dx = if i == 1 then -jit else (if i == 2 then jit else 0)
				lbl.Position =
					UDim2.new(0.06, dx + rng:NextNumber(-1, 1) * jit * 0.3, lbl.Position.Y.Scale, 0)
				lbl.TextTransparency = (if i == 3 then 0.05 else 0.45)
					+ (if (not reduced) and math.noise(t * 14, i) > 0.3 then 0.4 else 0)
			end
		end
	end
	local rec = v.Rec :: TextLabel
	rec.Visible = showText
	if showText then
		rec.Text = if (t * (if reduced then 1 else 2)) % 1 < 0.6 then "REC" else ""
	end
	local tc = v.Timecode :: TextLabel
	tc.Visible = showText
	if showText and now >= (v.NextTc or 0) then
		v.NextTc = now + 0.1
		local fr = math.floor(t * 24)
		tc.Text = string.format(
			"00:%02d:%02d:%02d",
			math.floor(fr / 1440) % 60,
			math.floor(fr / 24) % 60,
			fr % 24
		)
	end

	-- letterbox
	local bar = 0.1
		* smooth(seg(t, P[2], P[2] + 0.3))
		* (1 - smooth(seg(t, v.Duration - 0.1, v.Duration + 0.4)))
	local barTop = v.BarTop :: Frame
	local barBot = v.BarBot :: Frame
	barTop.Size = UDim2.fromScale(1, bar)
	barBot.Size = UDim2.fromScale(1, bar)

	-- title
	local ta = smooth(seg(t, v.Pop + 0.15, v.Pop + 0.55))
		* (1 - smooth(seg(t, v.Duration - 0.1, v.Duration + 0.5)))
	local titleLabel = v.Title :: TextLabel
	local titleScale = v.TitleScale :: UIScale
	titleLabel.TextTransparency = 1 - ta
	titleScale.Scale = lerp(1.1, 1, smooth(seg(t, v.Pop + 0.15, v.Duration)))
	local lineW = 0.62
		* smooth(seg(t, v.Pop + 0.2, v.Pop + 0.7))
		* (1 - smooth(seg(t, v.Duration - 0.1, v.Duration + 0.5)))
	local lineTop = v.TitleLineTop :: Frame
	local lineBot = v.TitleLineBot :: Frame
	lineTop.Size = UDim2.fromScale(lineW, 0.002)
	lineBot.Size = UDim2.fromScale(lineW, 0.002)

	-- color grading / blur
	local br, ct, sat = 0, 0, 0
	local tint = Color3.new(1, 1, 1)
	if mode == "corridor" then
		br, ct, sat, tint = -0.12, 0.2, -0.2, RGB(255, 175, 165)
	elseif mode == "fp" then
		br, ct, sat, tint = -0.08, 0.25, -0.25, RGB(225, 215, 235)
	elseif mode == "shots" then
		br, ct, sat, tint = -0.05, 0.35, -0.6, RGB(255, 210, 210)
	elseif t < P[3] then
		local a = seg(t, 0, 1)
		br, ct, sat, tint =
			-0.05 * a,
			0.05 * a,
			-0.35 * a - 0.2 * seg(t, P[1], P[2]),
			Color3.new(1, 1, 1):Lerp(RGB(225, 232, 255), a)
	else
		local d = seg(t, P[3], P[4])
		br, ct, sat, tint = -0.1 * d, 0.15, -0.5 - 0.3 * d, RGB(255, 205, 205)
	end
	if t >= v.Pop then
		local k = math.exp(-(t - v.Pop) * 4)
		br = (if reduced then 0.05 else 0.25) * k
		sat = -0.4 * k
		ct = 0.3 * k
		tint = Color3.new(1, 1, 1):Lerp(RGB(255, 210, 190), k)
	end
	br += rng:NextNumber(-1, 1) * level * (if reduced then 0.02 else 0.12) * (if reduced
		then 0.3
		else 1)
	-- fade everything to neutral after control returns
	local out = smooth(seg(t, v.Duration, v.Duration + 0.5))
	local cc = v.CC :: ColorCorrectionEffect
	cc.Brightness = br * (1 - out)
	cc.Contrast = ct * (1 - out)
	cc.Saturation = sat * (1 - out)
	cc.TintColor = tint:Lerp(Color3.new(1, 1, 1), out)
	local blur = v.Blur :: BlurEffect
	blur.Size = level * (if reduced then 2 else 5) * (1 - out)

	-- audio muffle: strong at the start, partial through the vision, gone at the pop
	local m: number
	if t < P[1] then
		m = seg(t, 0, 0.4)
	elseif t < v.Pop then
		m = lerp(1, 0.55, seg(t, P[1], P[1] + 0.3)) + 0.25 * seg(t, P[3], v.Pop)
	else
		m = 0 -- snaps clean with the awakening hit
	end
	local eq = v.EQ :: EqualizerSoundEffect
	eq.MidGain = -18 * m
	eq.HighGain = -40 * m
	local reverb = v.Reverb :: ReverbSoundEffect
	reverb.WetLevel = lerp(-80, -8, m)
end

return Vision
