--!strict
-- The expedition ship: an old moon-mission spacecraft, not a sci-fi cruiser. Two parts, all anchored parts:
--   * Exterior "JupiterShip": command module, service module, engine bell and foil-wrapped landing stage. It hovers
--     over Earth before the jump and later stands on its legs on Jupiter. Round pieces are stand-in cylinders that
--     clients replace with smooth lathe meshes (tag JupiterLathe).
--   * Interior "JupiterShipInterior": ONE shared capsule far above everything (Config.Ship.InteriorOrigin). Everyone
--     floats in it in first person. Four hatches lead to crew cabins; Joe's, at the back, is chained shut.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Jupiter.JupiterEventConfig)
local Props = require("./Props")
local Remotes = require("./JupiterRemotes")

local SpaceshipService = {}

local io = Config.Ship.InteriorOrigin
local IO = Vector3.new(io.X, io.Y, io.Z)
SpaceshipService.InteriorOrigin = IO
SpaceshipService.WindowDirection = Vector3.new(0, 0, -1) -- the windows look down -Z

local WHITE = Color3.fromRGB(214, 211, 202)
local CREAM = Color3.fromRGB(188, 182, 166)
local GREY = Color3.fromRGB(120, 122, 126)
local DARK = Color3.fromRGB(44, 46, 52)
local SILVER = Color3.fromRGB(172, 176, 184)
local FOIL = Color3.fromRGB(204, 158, 58)
local RAIL = Color3.fromRGB(222, 176, 44)
local RED = Color3.fromRGB(186, 36, 32)
local V = Vector3.new
local CF = CFrame.new
local DECO: any = { Deco = true }

local exterior: Model? = nil
local landed: Model? = nil
local interior: Folder? = nil
local token = 0

local function label(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	color: Color3,
	font: Enum.Font?
)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 0.4
	g.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = color
	t.Font = font or Enum.Font.GothamBlack
	t.TextScaled = true
	t.Parent = g
end

-- a round piece: profile is {radius, height} pairs about the part's local Y axis, relative to `cf`
local function lathe(
	parent: Instance,
	name: string,
	cf: CFrame,
	profile: { { number } },
	color: Color3,
	mat: Enum.Material
)
	local low, high, radius = math.huge, -math.huge, 0
	local words = {}
	for _, p in profile do
		radius = math.max(radius, p[1])
		low, high = math.min(low, p[2]), math.max(high, p[2])
		table.insert(words, string.format("%.2f,%.2f", p[1], p[2]))
	end
	local mid = (low + high) / 2
	local part = Props.part(
		parent,
		name,
		V(high - low, radius * 1.6, radius * 1.6),
		cf * CF(0, mid, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		mat,
		{ Shape = Enum.PartType.Cylinder, Collide = false }
	)
	part.CanQuery = false
	part:SetAttribute("Profile", table.concat(words, ";"))
	part:SetAttribute("Mid", mid)
	CollectionService:AddTag(part, "JupiterLathe")
end

-- ───────────── exterior ─────────────

local function buildStack(parent: Instance, base: CFrame, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	local function p(
		n: string,
		size: Vector3,
		off: CFrame,
		color: Color3,
		mat: Enum.Material?,
		o: any?
	): Part
		return Props.part(m, n, size, base * off, color, mat or Enum.Material.Metal, o)
	end
	local function beam(n: string, a: Vector3, b: Vector3, thick: number, color: Color3)
		local d = b - a
		Props.part(
			m,
			n,
			V(thick, thick, d.Magnitude),
			CFrame.lookAt(a + d / 2, b),
			color,
			Enum.Material.Metal,
			DECO
		)
	end
	-- origin = bottom of the descent stage
	local hull = p("Hull", V(34, 20, 34), CF(0, 22, 0), FOIL, Enum.Material.Foil)
	for i = 0, 3 do
		local face = CFrame.Angles(0, math.rad(i * 90 + 45), 0)
		p("FoilCorner", V(14, 19, 6), face * CF(0, 22, -19), FOIL, Enum.Material.Foil, DECO)
		-- landing leg, strut and foot pad
		local foot = base * face * CF(0, 1, -38)
		beam("Leg", (base * face * CF(0, 24, -20)).Position, foot.Position, 2.2, SILVER)
		beam("Strut", (base * face * CF(0, 13, -17)).Position, foot.Position, 1.2, SILVER)
		lathe(
			m,
			"Pad",
			foot * CF(0, -1, 0),
			{ { 0, 0 }, { 6, 0 }, { 5, 1.4 }, { 0, 1.6 } },
			FOIL,
			Enum.Material.Foil
		)
	end
	lathe(
		m,
		"DescentEngine",
		base * CF(0, 2, 0),
		{ { 11, 0 }, { 9.5, 3 }, { 7, 7 }, { 4, 10 } },
		DARK,
		Enum.Material.Metal
	)
	-- service module
	lathe(
		m,
		"ServiceModule",
		base * CF(0, 32, 0),
		{ { 17, 0 }, { 19, 2 }, { 19, 50 }, { 17.5, 52 } },
		SILVER,
		Enum.Material.Metal
	)
	for i = 0, 7 do
		local face = CFrame.Angles(0, math.rad(i * 45), 0)
		p("PanelSeam", V(0.8, 48, 0.8), face * CF(0, 58, -19.1), GREY, nil, DECO)
		if i % 2 == 0 then
			p("Radiator", V(9, 22, 0.5), face * CF(0, 66, -19.2), WHITE, nil, DECO)
			p("Thruster", V(3, 3, 4), face * CF(0, 46, -20), GREY, nil, DECO)
			for _, off in { V(0, 3, 0), V(0, -3, 0), V(3, 0, 0), V(-3, 0, 0) } do
				lathe(
					m,
					"Nozzle",
					base * face * CF(off.X, 46 + off.Y, -22),
					{ { 0.4, 0 }, { 1.2, -2 } },
					DARK,
					Enum.Material.Metal
				)
			end
		end
	end
	for _, y in { 33, 56, 80 } do
		lathe(
			m,
			"Band",
			base * CF(0, y, 0),
			{ { 19.3, 0 }, { 19.6, 0.6 }, { 19.3, 1.2 } },
			DARK,
			Enum.Material.Metal
		)
	end
	-- command module: the cone, its heat-shield rim, docking probe, windows and hatch
	lathe(
		m,
		"HeatShield",
		base * CF(0, 84, 0),
		{ { 17.5, 0 }, { 18.5, 1.5 }, { 17, 3 } },
		Color3.fromRGB(90, 62, 44),
		Enum.Material.CorrodedMetal
	)
	lathe(
		m,
		"CommandModule",
		base * CF(0, 87, 0),
		{ { 17, 0 }, { 13, 9 }, { 7.5, 21 }, { 4, 27 }, { 2.5, 28 } },
		WHITE,
		Enum.Material.Metal
	)
	lathe(
		m,
		"Probe",
		base * CF(0, 115, 0),
		{ { 2.4, 0 }, { 2.4, 4 }, { 0.7, 6 }, { 0.5, 11 }, { 0, 11.4 } },
		GREY,
		Enum.Material.Metal
	)
	for _, x in { -5, 5 } do
		p(
			"Window",
			V(3.4, 3.4, 1),
			CF(x, 97, -12.6) * CFrame.Angles(math.rad(-23), 0, 0),
			Color3.fromRGB(40, 60, 80),
			Enum.Material.Glass,
			DECO
		)
	end
	p("Hatch", V(7, 7, 1), CF(0, 92, -14.6) * CFrame.Angles(math.rad(-23), 0, 0), GREY, nil, DECO)
	-- dish antenna on a boom
	p("Boom", V(18, 1, 1), CF(27, 36, 0), SILVER, nil, DECO)
	lathe(
		m,
		"Dish",
		base * CF(36, 36, 0) * CFrame.Angles(0, 0, math.rad(-60)),
		{ { 0, 0 }, { 5, 1 }, { 9, 4 } },
		WHITE,
		Enum.Material.Metal
	)
	-- name and flag
	local plate =
		p("NamePlate", V(18, 7, 0.3), CF(0, 72, -19.5), WHITE, Enum.Material.SmoothPlastic, DECO)
	label(plate, Enum.NormalId.Front, "EXPEDITION 2011", Color3.fromRGB(30, 40, 90))
	for i = 0, 6 do
		p(
			"FlagStripe",
			V(12, 0.75, 0.3),
			CF(0, 66 - i * 0.75, -19.6),
			if i % 2 == 0 then RED else WHITE,
			Enum.Material.SmoothPlastic,
			DECO
		)
	end
	p(
		"FlagCanton",
		V(5.4, 3, 0.35),
		CF(3.3, 65.2, -19.65),
		Color3.fromRGB(30, 50, 120),
		Enum.Material.SmoothPlastic,
		DECO
	)
	-- engine glow + exhaust (lit by the client at the "EnginesOn" milestone)
	local glow = p(
		"EngineGlow",
		V(12, 12, 12),
		CF(0, 2, 0),
		Color3.fromRGB(255, 180, 90),
		nil,
		{ Neon = true, Shape = Enum.PartType.Ball, Deco = true }
	)
	glow.Transparency = 1
	glow:SetAttribute("Engine", true)
	local l = Instance.new("PointLight")
	l.Range = 60
	l.Brightness = 0
	l.Color = Color3.fromRGB(255, 180, 100)
	l.Parent = glow
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/fire_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 220, 150), Color3.fromRGB(255, 110, 40))
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 12),
		NumberSequenceKeypoint.new(1, 2),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(0.7, 1.2)
	pe.Rate = 40
	pe.Speed = NumberRange.new(40, 60)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.LightEmission = 1
	pe.Enabled = false
	pe:SetAttribute("Engine", true)
	pe.Parent = glow
	m.PrimaryPart = hull
	m.Parent = parent
	return m
end

-- Builds the hovering ship above `center` (a point over Earth).
function SpaceshipService.BuildExterior(center: Vector3)
	SpaceshipService.DestroyExterior()
	local at = center + V(0, Config.Ship.HoverHeight, 0)
	local m = buildStack(
		Workspace,
		CF(at) * CFrame.Angles(math.rad(4), math.rad(25), math.rad(3)),
		"JupiterShip"
	)
	exterior = m
	CollectionService:AddTag(m, "JupiterShipExterior")
	m:SetAttribute("HoverY", at.Y)
	m:SetAttribute("ApproachFrom", Config.Ship.ApproachFrom)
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

-- The ship, standing on its legs behind the landing pad on Jupiter.
function SpaceshipService.BuildLanded(parent: Instance, groundPos: Vector3)
	if landed then
		landed:Destroy()
	end
	landed = buildStack(parent, CF(groundPos + V(0, 1, 98)), "JupiterShipLanded")
end

-- ───────────── interior ─────────────

local function box(
	parent: Instance,
	name: string,
	size: Vector3,
	pos: Vector3 | CFrame,
	color: Color3,
	mat: Enum.Material?,
	o: any?
): Part
	local cf = if typeof(pos) == "CFrame" then CF(IO) * pos else CF(IO + pos)
	return Props.part(parent, name, size, cf, color, mat or Enum.Material.Metal, o)
end

local function light(part: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = part
end

local HALF_W, FRONT, BACK, H = 20, -52, 18, 18
local DOOR_W, DOOR_H = 8, 11

-- A wall with rectangular holes {centre, width, bottom, top}. `along` is the axis it runs on, `at` its fixed coordinate.
local function wall(
	f: Instance,
	along: "X" | "Z",
	at: number,
	from: number,
	to: number,
	holes: { { number } }
)
	table.sort(holes, function(a, b)
		return a[1] < b[1]
	end)
	local function piece(a: number, b: number, y0: number, y1: number)
		if b - a < 0.05 or y1 - y0 < 0.05 then
			return
		end
		local size = if along == "X" then V(b - a, y1 - y0, 1) else V(1, y1 - y0, b - a)
		local pos = if along == "X"
			then V((a + b) / 2, (y0 + y1) / 2, at)
			else V(at, (y0 + y1) / 2, (a + b) / 2)
		box(f, "Wall", size, pos, WHITE, Enum.Material.SmoothPlastic)
	end
	local cursor = from
	for _, h in holes do
		local a, b = h[1] - h[2] / 2, h[1] + h[2] / 2
		piece(cursor, a, 0, H)
		piece(a, b, 0, h[3])
		piece(a, b, h[4], H)
		cursor = b
	end
	piece(cursor, to, 0, H)
end

-- Quilted wall padding, handrails and cable runs: the clutter that makes it read as a real capsule.
local function dressHull(f: Instance)
	local rng = Random.new(1969)
	local mid, length = (BACK + FRONT) / 2, BACK - FRONT
	for _, side in { -1, 1 } do
		for z = FRONT + 5, BACK - 5, 8 do
			if math.abs(z + 24) >= 8 and math.abs(z) >= 8 then -- not across the hatches
				local first = rng:NextNumber() < 0.5
				box(
					f,
					"Pad",
					V(0.5, 7, 7.2),
					V(side * (HALF_W - 0.3), 5, z),
					if first then CREAM else WHITE,
					Enum.Material.SmoothPlastic,
					DECO
				)
				box(
					f,
					"Pad",
					V(0.5, 5, 7.2),
					V(side * (HALF_W - 0.3), 12, z),
					if first then WHITE else CREAM,
					Enum.Material.SmoothPlastic,
					DECO
				)
			end
		end
		-- chamfers turn the box cross-section into a capsule
		box(
			f,
			"ChamferTop",
			V(5, 1, length),
			CF(side * (HALF_W - 1.3), H - 1.3, mid) * CFrame.Angles(0, 0, math.rad(-side * 45)),
			GREY
		)
		box(
			f,
			"ChamferFloor",
			V(2, 0.8, length),
			CF(side * (HALF_W - 0.5), 0.5, mid) * CFrame.Angles(0, 0, math.rad(side * 45)),
			GREY,
			nil,
			DECO
		)
		box(
			f,
			"Rail",
			V(0.45, 0.45, length - 8),
			V(side * (HALF_W - 1.8), 13, mid),
			RAIL,
			Enum.Material.Metal,
			DECO
		)
		for z = FRONT + 6, BACK - 4, 10 do
			box(
				f,
				"RailMount",
				V(1.6, 0.3, 0.3),
				V(side * (HALF_W - 1), 13, z),
				SILVER,
				Enum.Material.Metal,
				DECO
			)
		end
		for i, c in { DARK, RED, RAIL } do
			box(
				f,
				"Cable",
				V(0.3, 0.3, length - 2),
				V(side * (HALF_W - 4 - i * 0.5), H - 0.3, mid),
				c,
				Enum.Material.SmoothPlastic,
				DECO
			)
		end
	end
	for z = FRONT + 4, BACK - 2, 10 do
		box(f, "Rib", V(HALF_W * 2 - 6, 0.8, 1), V(0, H - 0.4, z), GREY, nil, DECO)
		box(f, "FloorSeam", V(HALF_W * 2 - 3, 0.15, 0.35), V(0, 0.05, z), DARK, nil, DECO)
	end
	for z = FRONT + 9, BACK - 6, 20 do
		local lamp = box(
			f,
			"CabinLight",
			V(7, 0.4, 3),
			V(0, H - 0.3, z),
			Color3.fromRGB(255, 236, 205),
			Enum.Material.Neon,
			DECO
		)
		light(lamp, Color3.fromRGB(255, 225, 190), 34, 0.8)
	end
	for z = FRONT + 19, BACK - 6, 20 do
		local strip = box(
			f,
			"EmergencyStrip",
			V(10, 0.3, 0.8),
			V(0, H - 0.4, z),
			RED,
			Enum.Material.Neon,
			DECO
		)
		CollectionService:AddTag(strip, "JupiterEmergency")
		light(strip, RED, 22, 0.5)
	end
end

-- A bank of toggles, lamps and round dials on a flat board facing +Z of `cf` (local space, relative to IO).
local function switchBoard(f: Instance, cf: CFrame, width: number, height: number, seed: number)
	local rng = Random.new(seed)
	box(f, "Board", V(width, height, 0.6), cf, Color3.fromRGB(96, 100, 104), Enum.Material.Metal)
	local cols, rows = math.floor(width / 1.25), math.floor(height / 1.3)
	local lamps = { RED, Color3.fromRGB(255, 176, 40), Color3.fromRGB(90, 220, 120) }
	for c = 1, cols do
		for r = 1, rows do
			local at = cf
				* CF(
					-width / 2 + (c - 0.5) * width / cols,
					-height / 2 + (r - 0.5) * height / rows,
					0.4
				)
			local kind = rng:NextNumber()
			if kind < 0.55 then
				box(
					f,
					"Toggle",
					V(0.16, 0.16, 0.55),
					at
						* CFrame.Angles(math.rad(if kind < 0.3 then 28 else -28), 0, 0)
						* CF(0, 0, 0.18),
					SILVER,
					Enum.Material.Metal,
					DECO
				)
				box(f, "ToggleBase", V(0.45, 0.45, 0.15), at, DARK, Enum.Material.Metal, DECO)
			elseif kind < 0.72 then
				local lamp = box(
					f,
					"Lamp",
					V(0.45, 0.35, 0.2),
					at,
					lamps[rng:NextInteger(1, 3)],
					Enum.Material.Neon,
					DECO
				)
				if rng:NextNumber() < 0.25 then
					CollectionService:AddTag(lamp, "JupiterEmergency")
				end
			elseif kind < 0.84 then
				box(
					f,
					"Dial",
					V(0.2, 0.95, 0.95),
					at * CFrame.Angles(0, math.rad(90), 0),
					WHITE,
					Enum.Material.SmoothPlastic,
					{ Deco = true, Shape = Enum.PartType.Cylinder }
				)
				box(
					f,
					"Needle",
					V(0.08, 0.42, 0.05),
					at * CFrame.Angles(0, 0, rng:NextNumber(-2.4, 2.4)) * CF(0, 0.2, 0.15),
					RED,
					Enum.Material.SmoothPlastic,
					DECO
				)
			end
		end
	end
end

local function buildCockpit(f: Instance)
	-- three small framed windows, like a lander
	local windows = { { -11, 7, 8, 14 }, { 0, 10, 7, 15 }, { 11, 7, 8, 14 } }
	wall(f, "X", FRONT, -HALF_W, HALF_W, table.clone(windows))
	for _, w in windows do
		local x, wide, y0, y1 = w[1], w[2], w[3], w[4]
		box(
			f,
			"Glass",
			V(wide, y1 - y0, 0.3),
			V(x, (y0 + y1) / 2, FRONT),
			Color3.fromRGB(150, 190, 215),
			Enum.Material.Glass,
			{ Transparency = 1 } -- invisible pane: the Glass material tinted the view and hid the planets
		)
		for _, y in { y0, y1 } do
			box(
				f,
				"Frame",
				V(wide + 1.2, 0.8, 1),
				V(x, y, FRONT + 0.7),
				DARK,
				Enum.Material.Metal,
				DECO
			)
		end
		for _, sx in { -1, 1 } do
			box(
				f,
				"Frame",
				V(0.8, y1 - y0, 1),
				V(x + sx * wide / 2, (y0 + y1) / 2, FRONT + 0.7),
				DARK,
				Enum.Material.Metal,
				DECO
			)
			box(
				f,
				"Corner",
				V(1.8, 1.8, 0.9),
				CF(x + sx * wide / 2, y1, FRONT + 0.75) * CFrame.Angles(0, 0, math.rad(45)),
				DARK,
				Enum.Material.Metal,
				DECO
			)
		end
	end
	switchBoard(f, CF(0, 4, FRONT + 3.2) * CFrame.Angles(math.rad(-24), 0, 0), 30, 5.2, 11)
	switchBoard(f, CF(-17, 8, FRONT + 3) * CFrame.Angles(0, math.rad(32), 0), 6, 9, 12)
	switchBoard(f, CF(17, 8, FRONT + 3) * CFrame.Angles(0, math.rad(-32), 0), 6, 9, 13)
	switchBoard(f, CF(0, 16.4, FRONT + 3) * CFrame.Angles(math.rad(30), 0, 0), 24, 2.8, 14)
	local screen = box(
		f,
		"Screen",
		V(8, 2.2, 0.2),
		CF(0, 5.2, FRONT + 3.9) * CFrame.Angles(math.rad(-24), 0, 0),
		Color3.fromRGB(8, 24, 12),
		Enum.Material.SmoothPlastic,
		DECO
	)
	label(
		screen,
		Enum.NormalId.Back,
		"PROG 63  JUPITER\nSIGNAL: UNKNOWN",
		Color3.fromRGB(110, 255, 140),
		Enum.Font.Code
	)
	-- three launch couches facing the windows
	for _, x in { -9, 0, 9 } do
		local seat = CF(x, 2.2, FRONT + 12)
		local cloth = Color3.fromRGB(92, 94, 100)
		box(
			f,
			"CouchBack",
			V(5, 0.8, 6),
			seat * CF(0, 0.2, 1) * CFrame.Angles(math.rad(-18), 0, 0),
			cloth,
			Enum.Material.Fabric
		)
		box(
			f,
			"CouchLegs",
			V(5, 0.8, 3.4),
			seat * CF(0, 0.6, -3) * CFrame.Angles(math.rad(34), 0, 0),
			cloth,
			Enum.Material.Fabric
		)
		box(
			f,
			"CouchHead",
			V(3, 1.2, 1.6),
			seat * CF(0, 1.9, 4.4),
			DARK,
			Enum.Material.Leather,
			DECO
		)
		for _, sx in { -2.6, 2.6 } do
			box(
				f,
				"CouchFrame",
				V(0.35, 0.35, 8),
				seat * CF(sx, 0, 0),
				SILVER,
				Enum.Material.Metal,
				DECO
			)
		end
		box(f, "CouchPost", V(1, 2.2, 1), seat * CF(0, -1.2, 0), GREY, Enum.Material.Metal, DECO)
		for _, sx in { -1, 1 } do
			box(
				f,
				"Strap",
				V(0.5, 0.15, 5),
				seat * CF(sx, 1, 1) * CFrame.Angles(math.rad(-18), 0, 0),
				RAIL,
				Enum.Material.Fabric,
				DECO
			)
		end
	end
end

-- ───────────── cabins and hatches ─────────────

type Cabin = { Name: string, Title: string, Sub: string, Accent: Color3, At: Vector3, Out: Vector3 }

local CABINS: { Cabin } = {
	{
		Name = "caseoh",
		Title = "CASEOH",
		Sub = "SNACKS ARE RATIONED",
		Accent = Color3.fromRGB(232, 122, 36),
		At = V(-HALF_W - 0.5, 0, -24),
		Out = V(-1, 0, 0),
	},
	{
		Name = "speed",
		Title = "SPEED",
		Sub = "NO BACKFLIPS IN ZERO G",
		Accent = Color3.fromRGB(44, 120, 230),
		At = V(-HALF_W - 0.5, 0, 0),
		Out = V(-1, 0, 0),
	},
	{
		Name = "mateo",
		Title = "MATEO",
		Sub = "COMMANDER",
		Accent = Color3.fromRGB(214, 168, 72),
		At = V(HALF_W + 0.5, 0, -24),
		Out = V(1, 0, 0),
	},
	{
		Name = "kreek",
		Title = "KREEK",
		Sub = "FLIGHT ENGINEER",
		Accent = Color3.fromRGB(60, 190, 110),
		At = V(HALF_W + 0.5, 0, 0),
		Out = V(1, 0, 0),
	},
}

-- `cf` sits on the floor at the hatch, with -Z pointing into the cabin.
local function furnish(f: Instance, name: string, cf: CFrame, accent: Color3)
	local function b(
		n: string,
		size: Vector3,
		off: CFrame,
		color: Color3,
		mat: Enum.Material?,
		o: any?
	): Part
		return box(f, n, size, cf * off, color, mat, o or DECO)
	end
	-- sleeping bag strapped to the wall, shelf and porthole are in every cabin
	b("SleepBag", V(1, 9, 4), CF(-6.7, 6, -12), accent, Enum.Material.Fabric)
	for _, y in { 4, 8 } do
		b("Strap", V(0.2, 0.5, 4.6), CF(-6.1, y, -12), DARK, Enum.Material.Fabric)
	end
	b("Shelf", V(7, 0.4, 2), CF(2, 6, -14.9), SILVER)
	b(
		"PortRim",
		V(0.2, 5.8, 5.8),
		CF(7.2, 8, -8),
		SILVER,
		Enum.Material.Metal,
		{ Deco = true, Shape = Enum.PartType.Cylinder }
	)
	b(
		"Porthole",
		V(0.3, 5, 5),
		CF(7.1, 8, -8),
		Color3.fromRGB(20, 30, 60),
		Enum.Material.Glass,
		{ Deco = true, Shape = Enum.PartType.Cylinder }
	)
	local poster =
		b("Poster", V(6, 4, 0.2), CF(-2.5, 9.5, -15.8), accent, Enum.Material.SmoothPlastic)
	local rng = Random.new(#name * 31)
	local function floaty(p: Part)
		CollectionService:AddTag(p, "JupiterFloaty")
	end
	if name == "caseoh" then
		label(poster, Enum.NormalId.Back, "NO DIET\nIN SPACE", WHITE)
		b("Fridge", V(4, 7, 3), CF(4.6, 3.5, -14), WHITE, Enum.Material.SmoothPlastic, {})
		b("FridgeHandle", V(0.3, 3, 0.3), CF(3.2, 4, -12.4), SILVER)
		for _ = 1, 8 do
			local x, y, z = rng:NextNumber(-4, 4), rng:NextNumber(2, 10), rng:NextNumber(-12, -4)
			floaty(
				b(
					"Bun",
					V(1.6, 0.5, 1.6),
					CF(x, y + 0.4, z),
					Color3.fromRGB(204, 142, 70),
					Enum.Material.SmoothPlastic
				)
			)
			floaty(
				b(
					"Patty",
					V(1.7, 0.3, 1.7),
					CF(x, y, z),
					Color3.fromRGB(94, 50, 30),
					Enum.Material.SmoothPlastic
				)
			)
		end
	elseif name == "speed" then
		label(poster, Enum.NormalId.Back, "SIUUUU", WHITE)
		for _ = 1, 4 do
			local x, y, z = rng:NextNumber(-4, 4), rng:NextNumber(3, 10), rng:NextNumber(-12, -4)
			floaty(
				b(
					"Ball",
					V(2.2, 2.2, 2.2),
					CF(x, y, z),
					WHITE,
					Enum.Material.SmoothPlastic,
					{ Deco = true, Shape = Enum.PartType.Ball }
				)
			)
		end
		b("Jersey", V(0.2, 4, 3.4), CF(-7.1, 6, -4.5), RED, Enum.Material.Fabric)
		local number =
			b("JerseyNumber", V(0.1, 2, 2), CF(-6.95, 6, -4.5), RED, Enum.Material.Fabric)
		label(number, Enum.NormalId.Right, "7", WHITE)
	elseif name == "mateo" then
		label(poster, Enum.NormalId.Back, "LAST AUDIO\nRECORDING", Color3.fromRGB(30, 20, 10))
		-- his spare helmet with the dark visor, the recorder, and a flag
		b(
			"Helmet",
			V(3.6, 3.6, 3.6),
			CF(2, 8, -14.9),
			WHITE,
			Enum.Material.SmoothPlastic,
			{ Deco = true, Shape = Enum.PartType.Ball }
		)
		b(
			"Visor",
			V(2.8, 2.8, 2.8),
			CF(2, 8, -14.3),
			Color3.fromRGB(20, 22, 30),
			Enum.Material.Glass,
			{ Deco = true, Shape = Enum.PartType.Ball }
		)
		b("Recorder", V(2.6, 1.4, 0.8), CF(4.6, 6.9, -14.9), DARK)
		local red = b("RecLamp", V(0.4, 0.4, 0.4), CF(4, 7.8, -14.5), RED, Enum.Material.Neon)
		CollectionService:AddTag(red, "JupiterEmergency")
		for i = 0, 5 do
			b(
				"Stripe",
				V(0.2, 0.6, 6),
				CF(-7.1, 11.4 - i * 0.6, -4.5),
				if i % 2 == 0 then RED else WHITE,
				Enum.Material.Fabric
			)
		end
		b(
			"Canton",
			V(0.25, 2, 2.6),
			CF(-7.05, 10.7, -2.8),
			Color3.fromRGB(30, 50, 120),
			Enum.Material.Fabric
		)
	elseif name == "kreek" then
		label(poster, Enum.NormalId.Back, "LIVE FROM\nSPACE", WHITE)
		b("Desk", V(6, 0.5, 3), CF(3, 3.5, -14), DARK, Enum.Material.Metal, {})
		for _, x in { 1.6, 4.4 } do
			b(
				"Screen",
				V(2.6, 1.8, 0.2),
				CF(x, 5.2, -14.4),
				Color3.fromRGB(60, 190, 150),
				Enum.Material.Neon
			)
		end
		for _ = 1, 6 do
			local x, y, z = rng:NextNumber(-4, 4), rng:NextNumber(3, 10), rng:NextNumber(-11, -4)
			floaty(
				b(
					"Block",
					V(1.1, 1.1, 1.1),
					CF(x, y, z) * CFrame.Angles(x, y, z),
					accent,
					Enum.Material.SmoothPlastic
				)
			)
		end
	end
end

local function slide(hatch: Model, goal: CFrame)
	local value = Instance.new("CFrameValue")
	value.Value = hatch:GetPivot()
	value.Changed:Connect(function(v)
		hatch:PivotTo(v)
	end)
	local tween =
		TweenService:Create(value, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { Value = goal })
	tween.Completed:Connect(function()
		value:Destroy()
	end)
	tween:Play()
end

local function prompt(part: BasePart, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.HoldDuration = 0.2
	p.Parent = part
	return p
end

-- The hatch: slab, rim, wheel and name plates. +Z of `cf` faces into the capsule.
local function hatch(
	f: Instance,
	cf: CFrame,
	title: string,
	sub: string,
	accent: Color3
): (Model, Part)
	local m = Instance.new("Model")
	m.Name = "Hatch_" .. title
	m.Parent = f
	local function b(
		n: string,
		size: Vector3,
		off: CFrame,
		color: Color3,
		mat: Enum.Material?,
		o: any?
	): Part
		return box(m, n, size, cf * off, color, mat, o)
	end
	local slab =
		b("Slab", V(DOOR_W, DOOR_H, 0.8), CF(0, DOOR_H / 2, 0), SILVER, Enum.Material.Metal)
	b(
		"Inset",
		V(DOOR_W - 1.4, DOOR_H - 1.4, 0.2),
		CF(0, DOOR_H / 2, 0.45),
		WHITE,
		Enum.Material.SmoothPlastic,
		DECO
	)
	b(
		"Wheel",
		V(0.4, 2.6, 2.6),
		CF(0, 4, 0.75) * CFrame.Angles(0, math.rad(90), 0),
		accent,
		Enum.Material.Metal,
		{ Deco = true, Shape = Enum.PartType.Cylinder }
	)
	b(
		"WheelHub",
		V(0.6, 0.9, 0.9),
		CF(0, 4, 0.8) * CFrame.Angles(0, math.rad(90), 0),
		DARK,
		Enum.Material.Metal,
		{ Deco = true, Shape = Enum.PartType.Cylinder }
	)
	local plate = b(
		"Plate",
		V(DOOR_W - 1.8, 2, 0.15),
		CF(0, 8.2, 0.65),
		accent,
		Enum.Material.SmoothPlastic,
		DECO
	)
	label(plate, Enum.NormalId.Back, title, Color3.new(1, 1, 1))
	local small = b(
		"SubPlate",
		V(DOOR_W - 1.8, 0.8, 0.1),
		CF(0, 6.5, 0.6),
		CREAM,
		Enum.Material.SmoothPlastic,
		DECO
	)
	label(small, Enum.NormalId.Back, sub, DARK, Enum.Font.Code)
	m.PrimaryPart = slab
	return m, slab
end

-- Jambs, header and lamp around a hatch at `cf` (either facing).
local function frame(f: Instance, cf: CFrame)
	for _, sx in { -1, 1 } do
		box(
			f,
			"Jamb",
			V(1, DOOR_H + 1, 2.2),
			cf * CF(sx * (DOOR_W / 2 + 0.5), (DOOR_H + 1) / 2, 0),
			DARK,
			Enum.Material.Metal
		)
	end
	box(
		f,
		"Header",
		V(DOOR_W + 3, 1.2, 2.2),
		cf * CF(0, DOOR_H + 0.6, 0),
		DARK,
		Enum.Material.Metal
	)
end

local function doorLamp(f: Instance, face: CFrame, accent: Color3)
	local lamp = box(
		f,
		"DoorLamp",
		V(3, 0.5, 0.5),
		face * CF(0, DOOR_H + 1.6, 1.2),
		accent,
		Enum.Material.Neon,
		DECO
	)
	light(lamp, accent, 14, 0.8)
end

local function buildCabins(f: Instance)
	for _, c in CABINS do
		local cf = CFrame.lookAt(c.At, c.At + c.Out) -- -Z points into the cabin
		local function b(
			n: string,
			size: Vector3,
			off: CFrame,
			color: Color3,
			mat: Enum.Material?
		): Part
			return box(f, n, size, cf * off, color, mat)
		end
		b("CabinFloor", V(16, 1, 16), CF(0, -0.5, -8.5), DARK, Enum.Material.DiamondPlate)
		b("CabinCeil", V(16, 1, 16), CF(0, 14.5, -8.5), GREY)
		b("CabinBack", V(16, 14, 1), CF(0, 7, -16.4), CREAM, Enum.Material.Fabric)
		b("CabinL", V(1, 14, 16), CF(-7.8, 7, -8.5), WHITE, Enum.Material.SmoothPlastic)
		b("CabinR", V(1, 14, 16), CF(7.8, 7, -8.5), WHITE, Enum.Material.SmoothPlastic)
		local lamp = box(
			f,
			"CabinLamp",
			V(4, 0.3, 4),
			cf * CF(0, 13.8, -9),
			c.Accent:Lerp(Color3.new(1, 1, 1), 0.6),
			Enum.Material.Neon,
			DECO
		)
		light(lamp, lamp.Color, 22, 0.9)
		furnish(f, c.Name, cf, c.Accent)
		frame(f, cf)
		local face = cf * CFrame.Angles(0, math.pi, 0) -- +Z back into the capsule
		doorLamp(f, face, c.Accent)
		local door, slab = hatch(f, face, c.Title, c.Sub, c.Accent)
		local shut = door:GetPivot()
		local p = prompt(slab, "Open hatch", c.Title)
		local open = false
		p.Triggered:Connect(function()
			open = not open
			p.ActionText = if open then "Close hatch" else "Open hatch"
			slide(door, if open then shut + V(0, DOOR_H - 0.6, 0) else shut)
		end)
	end
end

-- Joe's hatch: chained, clawed, and something on the other side hits it.
local function buildJoeDoor(f: Instance)
	local face = CF(0, 0, BACK) * CFrame.Angles(0, math.pi, 0) -- +Z into the capsule
	frame(f, face)
	doorLamp(f, face, RED)
	local door, slab = hatch(f, face, "JOE", "KEEP THIS SHUT", RED)
	local function b(
		n: string,
		size: Vector3,
		off: CFrame,
		color: Color3,
		mat: Enum.Material?
	): Part
		return box(door, n, size, face * off, color, mat, DECO)
	end
	local warn_ = b(
		"Warning",
		V(7, 1.7, 0.1),
		CF(0, 1.5, 0.65) * CFrame.Angles(0, 0, math.rad(-4)),
		Color3.fromRGB(20, 8, 8),
		Enum.Material.SmoothPlastic
	)
	label(
		warn_,
		Enum.NormalId.Back,
		"DO NOT ENTER",
		Color3.fromRGB(255, 50, 40),
		Enum.Font.Creepster
	)
	-- claw marks: ragged gouges, two swipes
	local rng = Random.new(13)
	for _, centre in { V(-1.8, 5.2, 0), V(2, 3.6, 0) } do
		for i = -1, 1 do
			local tilt = CFrame.Angles(0, 0, math.rad(32 + rng:NextNumber(-5, 5)))
			b(
				"Gouge",
				V(0.28, 4.2 - math.abs(i), 0.08),
				CF(centre + V(i * 0.8, 0, 0.62)) * tilt,
				Color3.fromRGB(26, 20, 20),
				Enum.Material.SmoothPlastic
			)
			b(
				"Scar",
				V(0.08, 3.6 - math.abs(i), 0.1),
				CF(centre + V(i * 0.8 + 0.1, 0, 0.63)) * tilt,
				Color3.fromRGB(150, 24, 20),
				Enum.Material.SmoothPlastic
			)
		end
	end
	-- chains across the door and a heavy padlock
	for _, dir in { 1, -1 } do
		local run = CF(0, 5.6, 1) * CFrame.Angles(0, 0, math.rad(dir * 48))
		for i = -7, 7 do
			b(
				"Link",
				V(0.35, 1, if i % 2 == 0 then 0.18 else 0.55),
				run * CF(0, i * 0.8, 0),
				Color3.fromRGB(80, 78, 76),
				Enum.Material.CorrodedMetal
			)
		end
	end
	b(
		"Padlock",
		V(1.6, 1.8, 0.7),
		CF(0, 5.4, 1.3),
		Color3.fromRGB(150, 122, 62),
		Enum.Material.Metal
	)
	b("Shackle", V(1, 1, 0.25), CF(0, 6.6, 1.3), SILVER, Enum.Material.Metal)
	for i = -4, 4 do
		box(
			f,
			"Hazard",
			V(1, 0.12, 4),
			face * CF(i * 1.1, 0.08, 3) * CFrame.Angles(0, math.rad(35), 0),
			if i % 2 == 0 then RAIL else DARK,
			Enum.Material.SmoothPlastic,
			DECO
		)
	end
	local p = prompt(slab, "Open", "DO NOT ENTER")
	local home = door:GetPivot()
	local mine = token
	local banging = false
	local function bang()
		if banging or token ~= mine or not door.Parent then
			return
		end
		banging = true
		Remotes.Fx:FireAllClients("Shake", 0.5, 0.35, home.Position)
		for _ = 1, 3 do
			door:PivotTo(home * CF(0, 0, -0.5) * CFrame.Angles(0, 0, math.rad(1.4)))
			task.wait(0.07)
			door:PivotTo(home)
			task.wait(0.16)
		end
		banging = false
	end
	p.Triggered:Connect(function(player)
		Remotes.Event:FireClient(player, "Notice", "IT IS LOCKED. SOMETHING SCRATCHES BACK.")
		bang()
	end)
	task.spawn(function()
		while token == mine and door.Parent do
			task.wait(9 + math.random() * 6)
			bang()
		end
	end)
end

function SpaceshipService.BuildInterior()
	SpaceshipService.DestroyInterior()
	local f = Instance.new("Folder")
	f.Name = "JupiterShipInterior"
	f.Parent = Workspace
	interior = f
	local mid, length = (BACK + FRONT) / 2, BACK - FRONT
	box(
		f,
		"Floor",
		V(HALF_W * 2 + 2, 2, length + 2),
		V(0, -1, mid),
		GREY,
		Enum.Material.DiamondPlate
	)
	box(
		f,
		"Ceiling",
		V(HALF_W * 2 + 2, 2, length + 2),
		V(0, H + 1, mid),
		WHITE,
		Enum.Material.SmoothPlastic
	)
	local doors = { { -24, DOOR_W, 0, DOOR_H }, { 0, DOOR_W, 0, DOOR_H } }
	wall(f, "Z", -HALF_W - 0.5, FRONT, BACK, table.clone(doors))
	wall(f, "Z", HALF_W + 0.5, FRONT, BACK, table.clone(doors))
	wall(f, "X", BACK + 0.8, -HALF_W, HALF_W, {})
	dressHull(f)
	buildCockpit(f)
	buildCabins(f)
	buildJoeDoor(f)
	-- loose things drifting in the cabin
	local rng = Random.new(8)
	local colors = { WHITE, RAIL, SILVER, RED, CREAM }
	for _ = 1, 26 do
		local pos =
			V(rng:NextNumber(-15, 15), rng:NextNumber(3, 15), rng:NextNumber(FRONT + 8, BACK - 4))
		local size = if rng:NextNumber() < 0.4
			then V(0.2, 0.2, 1.4)
			else V(rng:NextNumber(0.5, 1.4), 0.25, rng:NextNumber(0.6, 1.6))
		local p = box(
			f,
			"Loose",
			size,
			CF(pos) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0),
			colors[rng:NextInteger(1, #colors)],
			Enum.Material.SmoothPlastic,
			DECO
		)
		CollectionService:AddTag(p, "JupiterFloaty")
	end
end

-- Where participant `index` starts floating (rows of five down the middle of the capsule).
function SpaceshipService.SeatCFrame(index: number): CFrame
	local i = index - 1
	local col, row = i % 5, (i // 5) % 5
	local pos = IO + V((col - 2) * 6, 5 + (i // 25) * 5, -32 + row * 8)
	return CFrame.lookAt(pos, pos + SpaceshipService.WindowDirection)
end

function SpaceshipService.DestroyInterior()
	token += 1 -- stops the banging on Joe's door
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
