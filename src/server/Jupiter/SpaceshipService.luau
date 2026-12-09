--!strict
-- The expedition ship. Two parts, both plain anchored parts:
--   * Exterior "JupiterShip": hovers over Earth (visible 10 s before the jump), later a landed copy on Jupiter.
--     Engine glow parts carry the attribute Engine=true; the client lights them at the "EnginesOn" milestone.
--   * Interior "JupiterShipInterior": ONE shared room far above everything (Config.Ship.InteriorOrigin). Every client
--     renders its own camera sequence through the windows; nobody gets a private copy of the ship.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Jupiter.JupiterEventConfig)
local Props = require("./Props")

local SpaceshipService = {}

local io = Config.Ship.InteriorOrigin
local IO = Vector3.new(io.X, io.Y, io.Z)
SpaceshipService.InteriorOrigin = IO
SpaceshipService.WindowDirection = Vector3.new(0, 0, -1) -- the observation windows look down -Z

local HULL = Color3.fromRGB(58, 60, 68)
local PLATE = Color3.fromRGB(34, 36, 42)
local CYAN = Color3.fromRGB(110, 220, 255)

local exterior: Model? = nil
local landed: Model? = nil
local interior: Folder? = nil

-- ───────────── exterior ─────────────

local function buildHull(parent: Instance, cf: CFrame, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	-- long axis along -Z (nose forward)
	local function p(
		n: string,
		size: Vector3,
		off: CFrame,
		color: Color3,
		mat: Enum.Material?,
		o: any?
	)
		return Props.part(m, n, size, cf * off, color, mat or Enum.Material.Metal, o)
	end
	p(
		"Hull",
		Vector3.new(46, 46, 190),
		CFrame.new(),
		HULL,
		nil,
		{ Shape = Enum.PartType.Cylinder, Collide = true }
	)
	m:FindFirstChild("Hull").CFrame = cf * CFrame.Angles(0, math.rad(90), 0)
	p(
		"Nose",
		Vector3.new(46, 40, 60),
		CFrame.new(0, -2, -112) * CFrame.Angles(math.rad(-90), 0, 0),
		PLATE,
		nil,
		{ Shape = Enum.PartType.Cylinder }
	)
	m:FindFirstChild("Nose").CFrame = cf
		* CFrame.new(0, 0, -120)
		* CFrame.Angles(0, math.rad(90), 0)
	m:FindFirstChild("Nose").Size = Vector3.new(60, 30, 30)
	p("Spine", Vector3.new(10, 8, 150), CFrame.new(0, 26, 10), PLATE)
	p(
		"WingL",
		Vector3.new(90, 3, 70),
		CFrame.new(-60, -6, 30) * CFrame.Angles(0, math.rad(-12), math.rad(4)),
		HULL
	)
	p(
		"WingR",
		Vector3.new(90, 3, 70),
		CFrame.new(60, -6, 30) * CFrame.Angles(0, math.rad(12), math.rad(-4)),
		HULL
	)
	p(
		"StripeL",
		Vector3.new(2, 3.2, 150),
		CFrame.new(-23, 8, 0),
		Props.GOLD,
		Enum.Material.Metal,
		{ Deco = true }
	)
	p(
		"StripeR",
		Vector3.new(2, 3.2, 150),
		CFrame.new(23, 8, 0),
		Props.GOLD,
		Enum.Material.Metal,
		{ Deco = true }
	)
	for i = -4, 4 do
		p(
			"Window",
			Vector3.new(3.4, 3.4, 1),
			CFrame.new(0, 18, i * 14 - 24),
			CYAN,
			nil,
			{ Neon = true, Deco = true }
		)
		m:GetChildren()[#m:GetChildren()].CFrame = cf
			* CFrame.new(23.5, 12, i * 14 - 20)
			* CFrame.Angles(0, math.rad(90), 0)
	end
	-- four engines at the stern: housing + glow + flame emitter + light
	for i, x in { -30, -10, 10, 30 } do
		local pos = CFrame.new(x, if i % 2 == 0 then -4 else 6, 98)
		p(
			"EngineHousing",
			Vector3.new(16, 14, 14),
			pos,
			PLATE,
			nil,
			{ Shape = Enum.PartType.Cylinder }
		)
		m:GetChildren()[#m:GetChildren()].CFrame = cf * pos * CFrame.Angles(0, math.rad(90), 0)
		local glow = p(
			"EngineGlow",
			Vector3.new(12, 12, 12),
			pos * CFrame.new(0, 0, 9),
			Color3.fromRGB(150, 220, 255),
			nil,
			{ Neon = true, Shape = Enum.PartType.Ball, Deco = true }
		)
		glow.Transparency = 0.92
		glow:SetAttribute("Engine", true)
		local l = Instance.new("PointLight")
		l.Range = 120
		l.Brightness = 0
		l.Color = Color3.fromRGB(150, 220, 255)
		l.Parent = glow
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/fire_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(180, 230, 255), Color3.fromRGB(255, 150, 60))
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 14),
			NumberSequenceKeypoint.new(1, 2),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Rate = 30
		pe.Speed = NumberRange.new(60, 90)
		pe.EmissionDirection = Enum.NormalId.Back
		pe.LightEmission = 1
		pe.Enabled = false
		pe:SetAttribute("Engine", true)
		pe.Parent = glow
	end
	m.PrimaryPart = m:FindFirstChild("Hull") :: BasePart
	m.Parent = parent
	return m
end

-- Builds the hovering ship above `center` (a point over Earth).
function SpaceshipService.BuildExterior(center: Vector3)
	SpaceshipService.DestroyExterior()
	local at = center + Vector3.new(0, Config.Ship.HoverHeight, 0)
	exterior = buildHull(
		Workspace,
		CFrame.new(at) * CFrame.Angles(math.rad(6), math.rad(25), 0),
		"JupiterShip"
	)
	CollectionService:AddTag(exterior :: Model, "JupiterShipExterior");
	(exterior :: Model):SetAttribute("HoverY", at.Y);
	(exterior :: Model):SetAttribute("ApproachFrom", Config.Ship.ApproachFrom)
end

function SpaceshipService.ExteriorPosition(): Vector3?
	return if exterior then exterior:GetPivot().Position else nil
end

function SpaceshipService.DestroyExterior()
	if exterior then
		exterior:Destroy()
		exterior = nil
	end
end

-- The ship, landed, beside the pad on Jupiter.
function SpaceshipService.BuildLanded(parent: Instance, groundPos: Vector3)
	if landed then
		landed:Destroy()
	end
	landed = buildHull(
		parent,
		CFrame.new(groundPos + Vector3.new(0, 30, 130)) * CFrame.Angles(0, math.rad(180), 0),
		"JupiterShipLanded"
	)
	for _, d in (landed :: Model):GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Engine") then
			d.Transparency = 0.6 -- engines cooling after landing
		end
	end
end

-- ───────────── interior ─────────────

local function box(
	parent: Instance,
	name: string,
	size: Vector3,
	localPos: Vector3,
	color: Color3,
	mat: Enum.Material?,
	o: any?
): Part
	return Props.part(
		parent,
		name,
		size,
		CFrame.new(IO + localPos),
		color,
		mat or Enum.Material.Metal,
		o
	)
end

local function screen(
	parent: Instance,
	localPos: Vector3,
	size: Vector3,
	text: string,
	color: Color3,
	facing: CFrame?
)
	local p = Props.part(
		parent,
		"Screen",
		size,
		(facing or CFrame.new()) + (IO + localPos),
		Color3.fromRGB(8, 14, 16),
		Enum.Material.SmoothPlastic,
		{ Deco = true }
	)
	CollectionService:AddTag(p, "JupiterScreen")
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 36
	g.LightInfluence = 0
	g.Brightness = 2
	g.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = color
	t.Font = Enum.Font.Code
	t.TextScaled = true
	t.Parent = g
	return p
end

function SpaceshipService.BuildInterior()
	SpaceshipService.DestroyInterior()
	local f = Instance.new("Folder")
	f.Name = "JupiterShipInterior"
	f.Parent = Workspace
	interior = f
	local W, L, H = 64, 110, 28 -- width, length, height; the long axis runs from z=+10 (back) to z=-100 (windows)
	local zc = -45
	box(f, "Floor", Vector3.new(W, 2, L), Vector3.new(0, -1, zc), PLATE, Enum.Material.DiamondPlate)
	box(f, "Ceiling", Vector3.new(W, 2, L), Vector3.new(0, H + 1, zc), HULL)
	box(f, "WallL", Vector3.new(2, H, L), Vector3.new(-W / 2 - 1, H / 2, zc), HULL)
	box(f, "WallR", Vector3.new(2, H, L), Vector3.new(W / 2 + 1, H / 2, zc), HULL)
	box(f, "WallBack", Vector3.new(W, H, 2), Vector3.new(0, H / 2, 11), HULL)
	-- front: the enormous observation window (glass panes between structural pillars)
	box(f, "WindowSill", Vector3.new(W, 5, 3), Vector3.new(0, 2.5, -100), PLATE)
	box(f, "WindowHead", Vector3.new(W, 4, 3), Vector3.new(0, H - 2, -100), PLATE)
	for i = -3, 3 do
		box(f, "WindowPillar", Vector3.new(2, H - 9, 3), Vector3.new(i * 9.2, H / 2, -100), HULL)
	end
	for i = -3, 2 do
		local pane = box(
			f,
			"WindowGlass",
			Vector3.new(7.2, H - 9, 0.5),
			Vector3.new(i * 9.2 + 4.6, H / 2, -100.2),
			Color3.fromRGB(150, 200, 230),
			Enum.Material.Glass,
			{ Transparency = 0.8 }
		)
		pane.Reflectance = 0
	end
	-- observation platform before the window
	box(
		f,
		"ObservationDeck",
		Vector3.new(W - 6, 1.5, 36),
		Vector3.new(0, 0.2, -80),
		Color3.fromRGB(44, 46, 54),
		Enum.Material.DiamondPlate
	)
	for i = -1, 1, 2 do
		box(
			f,
			"Rail",
			Vector3.new(0.6, 3.4, 36),
			Vector3.new(i * (W / 2 - 4), 2.4, -80),
			Props.GOLD,
			Enum.Material.Metal,
			{ Deco = true }
		)
	end
	-- passenger seating: rows of seats facing the window
	for row = 0, 3 do
		for col = -4, 4 do
			local x, z = col * 6, -14 - row * 11
			box(
				f,
				"SeatBase",
				Vector3.new(3.4, 1.4, 3.6),
				Vector3.new(x, 1.4, z),
				Color3.fromRGB(40, 42, 50)
			)
			box(
				f,
				"SeatBack",
				Vector3.new(3.4, 4.6, 0.8),
				Vector3.new(x, 3.8, z + 1.8),
				Color3.fromRGB(150, 36, 36),
				Enum.Material.Fabric
			)
		end
	end
	-- control panels with animated screens along both walls
	local msgs = {
		"ATMOS ENTRY\nSEQUENCE ARMED",
		"HULL STRESS\nMONITORING",
		"SIGNAL: JUPITER\nSOURCE UNKNOWN",
		"REACTOR\nNOMINAL",
		"KEY ANOMALY\nDETECTED",
		"COURSE LOCKED\n2011",
	}
	for i = 0, 5 do
		local z = -22 - i * 11
		for _, side in { -1, 1 } do
			box(f, "Console", Vector3.new(4, 6, 8), Vector3.new(side * (W / 2 - 3), 3, z), PLATE)
			local scr = screen(
				f,
				Vector3.new(side * (W / 2 - 4.9), 7.5, z),
				Vector3.new(7, 4, 0.4),
				msgs[(i % #msgs) + 1],
				if i % 3 == 0 then Color3.fromRGB(255, 80, 70) else Color3.fromRGB(120, 255, 200)
			)
			scr.CFrame = CFrame.lookAt(scr.Position, scr.Position + Vector3.new(-side, 0, 0))
		end
	end
	-- emergency lighting: red strips in the ceiling, pulsed by the client
	for i = 0, 5 do
		local strip = box(
			f,
			"EmergencyStrip",
			Vector3.new(W - 10, 0.6, 1.2),
			Vector3.new(0, H - 0.4, -10 - i * 18),
			Color3.fromRGB(255, 40, 30),
			nil,
			{ Neon = true, Deco = true }
		)
		CollectionService:AddTag(strip, "JupiterEmergency")
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 70, 50)
		l.Range = 36
		l.Brightness = 0.8
		l.Parent = strip
	end
	for i = 0, 3 do
		local lamp = box(
			f,
			"CabinLight",
			Vector3.new(10, 0.5, 4),
			Vector3.new(0, H - 0.6, -20 - i * 24),
			Color3.fromRGB(190, 215, 255),
			nil,
			{ Neon = true, Deco = true }
		)
		local l = Instance.new("PointLight")
		l.Range = 50
		l.Brightness = 0.7
		l.Color = Color3.fromRGB(180, 205, 255)
		l.Parent = lamp
	end
	-- metallic side corridors with warning screens
	for _, side in { -1, 1 } do
		local cx = side * (W / 2 + 28)
		box(
			f,
			"CorridorFloor",
			Vector3.new(54, 1, 14),
			Vector3.new(cx, -0.5, -30),
			PLATE,
			Enum.Material.DiamondPlate
		)
		box(f, "CorridorCeil", Vector3.new(54, 1, 14), Vector3.new(cx, 13, -30), HULL)
		box(f, "CorridorWallA", Vector3.new(54, 12, 1), Vector3.new(cx, 6, -37.5), HULL)
		box(f, "CorridorWallB", Vector3.new(54, 12, 1), Vector3.new(cx, 6, -22.5), HULL)
		box(f, "CorridorEnd", Vector3.new(1, 12, 14), Vector3.new(cx + side * 27, 6, -30), HULL)
		screen(
			f,
			Vector3.new(cx + side * 26.3, 6, -30),
			Vector3.new(10, 6, 0.4),
			"WARNING\nNO ACCESS\nPAST THIS POINT",
			Color3.fromRGB(255, 70, 60),
			CFrame.lookAt(Vector3.zero, Vector3.new(-side, 0, 0))
		)
		-- opening in the main hall wall: the full wall is replaced by two segments and a lintel over the doorway
		local wall = f:FindFirstChild(if side < 0 then "WallL" else "WallR") :: Part
		wall:Destroy()
		local wx = side * (W / 2 + 1)
		box(f, "WallFar", Vector3.new(2, H, 63), Vector3.new(wx, H / 2, -68.5), HULL) -- z -100..-37
		box(f, "WallNear", Vector3.new(2, H, 34), Vector3.new(wx, H / 2, -6), HULL) -- z -23..+11
		box(
			f,
			"WallLintel",
			Vector3.new(2, H - 12, 14),
			Vector3.new(wx, 12 + (H - 12) / 2, -30),
			HULL
		)
	end
	-- boundary so nobody leaves the shared room if a wall is clipped
	box(
		f,
		"SafetyFloor",
		Vector3.new(400, 2, 400),
		Vector3.new(0, -40, -40),
		Color3.new(0, 0, 0),
		Enum.Material.SmoothPlastic,
		{ Transparency = 1 }
	)
end

-- Seat/standing spot for participant `index` (grid of seats first, observation deck after that).
function SpaceshipService.SeatCFrame(index: number): CFrame
	local i = index - 1
	local look = IO + Vector3.new(0, 4, -100)
	if i < 36 then
		local row, col = i // 9, i % 9
		local pos = IO + Vector3.new((col - 4) * 6, 5, -14 - row * 11)
		return CFrame.lookAt(pos, Vector3.new(pos.X, pos.Y, look.Z))
	end
	local j = i - 36
	local pos = IO + Vector3.new(((j % 8) - 3.5) * 5, 4, -70 - (j // 8) * 6)
	return CFrame.lookAt(pos, Vector3.new(pos.X, pos.Y, look.Z))
end

function SpaceshipService.DestroyInterior()
	if interior then
		interior:Destroy()
		interior = nil
	end
	local stale = Workspace:FindFirstChild("JupiterShipInterior")
	if stale then
		stale:Destroy()
	end
end

function SpaceshipService.IsInteriorBuilt(): boolean
	return interior ~= nil
end

function SpaceshipService.DestroyAll()
	SpaceshipService.DestroyExterior()
	if landed then
		landed:Destroy()
		landed = nil
	end
	SpaceshipService.DestroyInterior()
	local stale = Workspace:FindFirstChild("JupiterShip")
	if stale then
		stale:Destroy()
	end
end

return SpaceshipService
