--!strict
-- JUPITER 2011 -- THE FORGOTTEN EXPEDITION: the playable world, built procedurally under Workspace.JupiterWorld.
-- It is a walled warfront, not an open plain: one route, four gated stages, then a sealed boss chamber.
--
--   Stage 0  Forward Base     z +150 .. -90    arrive, regroup
--   Stage 1  The Trench       z  -90 .. -330   restart the two gate generators
--   Stage 2  The Colony       z -330 .. -560   blow the signal spires, then hold the uplink
--   Stage 3  The Siege Line   z -560 .. -750   escort the breaching cannon to the cathedral doors
--   Stage 4  Key Cathedral    a sealed ring around (0, 0, -900)
--
-- Gate i separates stage i-1 from stage i. Everything is anchored; decoration has collision and queries off.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Jupiter.JupiterEventConfig)
local Props = require("./Props")

local JupiterWorldService = {}

local o = Config.World.Origin
local O = Vector3.new(o.X, o.Y, o.Z)
JupiterWorldService.Origin = O

local function at(x: number, y: number, z: number): Vector3
	return O + Vector3.new(x, y, z)
end

export type Zone = {
	Name: string,
	HalfWidth: number,
	ZStart: number, -- relative to the origin; stages run toward -Z
	ZEnd: number,
}

JupiterWorldService.Zones = {
	[0] = { Name = "FORWARD BASE", HalfWidth = 75, ZStart = 150, ZEnd = -90 },
	[1] = { Name = "THE TRENCH", HalfWidth = 58, ZStart = -90, ZEnd = -330 },
	[2] = { Name = "THE COLONY", HalfWidth = 118, ZStart = -330, ZEnd = -560 },
	[3] = { Name = "THE SIEGE LINE", HalfWidth = 66, ZStart = -560, ZEnd = -748 },
} :: { [number]: Zone }

-- Fixed points other systems rely on (world space).
JupiterWorldService.ArenaCenter = at(0, 0, -900)
JupiterWorldService.ArenaRadius = 150
JupiterWorldService.JoePerch = at(300, 175, -1190)
JupiterWorldService.StoryPoint = at(0, 0, -840) -- where Mateo kneels and writes in the dust
JupiterWorldService.SpectatorDeck = at(0, 120, 120)
JupiterWorldService.EnemySpawns = {} :: { Vector3 }
JupiterWorldService.Shelters = {} :: { Vector3 } -- safe-structure centres for The Final Expedition
-- stage objective anchors
JupiterWorldService.Generators = { at(-44, 0, -226), at(44, 0, -190) }
JupiterWorldService.Spires = { at(-84, 0, -396), at(86, 0, -428), at(-62, 0, -512) }
JupiterWorldService.Uplink = at(0, 0, -470)
JupiterWorldService.CannonStart = at(0, 0, -592)
JupiterWorldService.CannonEnd = at(0, 0, -716)
JupiterWorldService.Locks = {} :: { Vector3 } -- the ward locks round the boss chamber

local folder: Folder? = nil
local gates: { [number]: Model } = {}
local opened: { [number]: boolean } = {}
local checkpoint = 0
local ready = false
local building = false

local budget = 0
local function pace(n: number?)
	budget += n or 1
	if budget >= 120 then
		budget = 0
		task.wait()
	end
end

local function sub(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local ROCK = Color3.fromRGB(74, 40, 32)
local ROCK_DARK = Color3.fromRGB(48, 28, 28)
local METAL = Color3.fromRGB(64, 68, 76)
local ARMY = Color3.fromRGB(96, 92, 72)
local V = Vector3.new
local CF = CFrame.new
local DECO: any = { Deco = true }

local function solid(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material
): Part
	return Props.part(parent, name, size, cf, color, mat)
end

local function deco(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material?
): Part
	return Props.part(parent, name, size, cf, color, mat or Enum.Material.Metal, DECO)
end

local function neon(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	return Props.part(parent, name, size, cf, color, nil, { Neon = true, Deco = true })
end

local function light(part: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = part
end

local function blocker(parent: Instance, size: Vector3, cf: CFrame)
	local p = Props.part(
		parent,
		"Blocker",
		size,
		cf,
		Color3.new(),
		Enum.Material.SmoothPlastic,
		{ Transparency = 1 }
	)
	p.CastShadow = false
	p.CanQuery = false
end

-- ───────────── ground and walls ─────────────

local function buildGround(root: Folder)
	local g = sub(root, "Ground")
	solid(
		g,
		"Plain",
		V(2200, 6, 1800),
		CF(at(0, -3, -600)),
		Color3.fromRGB(104, 48, 28),
		Enum.Material.Slate
	)
	-- a hard-packed road with guide lamps: it always points at the next stage
	deco(
		g,
		"Road",
		V(24, 0.2, 890),
		CF(at(0, 0.1, -305)),
		Color3.fromRGB(62, 46, 42),
		Enum.Material.Pebble
	)
	for z = 40, -730, -22 do
		for _, x in { -13, 13 } do
			neon(g, "GuideLamp", V(0.6, 0.35, 5), CF(at(x, 0.35, z)), Color3.fromRGB(255, 184, 80))
		end
		pace()
	end
	local rng = Random.new(2011)
	for _ = 1, 90 do
		local x = rng:NextNumber(14, 105) * (if rng:NextNumber() < 0.5 then -1 else 1)
		local s = rng:NextNumber(1, 4)
		deco(
			g,
			"Rubble",
			V(s * 1.6, s * 0.6, s),
			CF(at(x, s * 0.2, rng:NextNumber(-740, 40)))
				* CFrame.Angles(
					rng:NextNumber(-0.3, 0.3),
					rng:NextNumber(0, 6),
					rng:NextNumber(-0.3, 0.3)
				),
			ROCK_DARK,
			Enum.Material.Basalt
		)
		pace()
	end
end

-- A canyon face running along Z at x, with an unclimbable invisible wall inside it.
local function cliff(f: Instance, x: number, z0: number, z1: number, rng: Random)
	local side = if x < 0 then -1 else 1
	local length = z0 - z1
	local count = math.max(1, math.floor(length / 20 + 0.5))
	for i = 0, count - 1 do
		local z = z0 - (i + 0.5) * length / count
		local h = rng:NextNumber(46, 78)
		solid(
			f,
			"Cliff",
			V(24, h, length / count + 4),
			CF(at(x + side * (12 + rng:NextNumber(-2, 3)), h / 2 - 3, z))
				* CFrame.Angles(0, rng:NextNumber(-0.12, 0.12), side * rng:NextNumber(-0.06, 0.1)),
			if i % 2 == 0 then ROCK else ROCK_DARK,
			Enum.Material.Slate
		)
		deco(
			f,
			"Ledge",
			V(10, rng:NextNumber(8, 22), rng:NextNumber(8, 16)),
			CF(at(x + side * 2, rng:NextNumber(2, 10), z + rng:NextNumber(-8, 8)))
				* CFrame.Angles(
					rng:NextNumber(-0.25, 0.25),
					rng:NextNumber(0, 6),
					rng:NextNumber(-0.25, 0.25)
				),
			ROCK,
			Enum.Material.Basalt
		)
		pace(2)
	end
	blocker(f, V(2, 240, length), CF(at(x, 120, (z0 + z1) / 2)))
end

-- A fortified wall across the route with a gate in the middle. Gate 0 is just the base's back wall.
local GATE_W, GATE_H = 30, 26

local function barrier(f: Instance, z: number, halfWidth: number, index: number)
	local wing = halfWidth - GATE_W / 2
	for _, side in { -1, 1 } do
		local x = side * (GATE_W / 2 + wing / 2)
		solid(
			f,
			"Rampart",
			V(wing + 2, 34, 8),
			CF(at(x, 17, z)),
			METAL,
			Enum.Material.CorrodedMetal
		)
		solid(
			f,
			"Parapet",
			V(wing + 2, 4, 11),
			CF(at(x, 35, z)),
			Color3.fromRGB(46, 48, 56),
			Enum.Material.Metal
		)
		for k = 1, math.floor(wing / 14) do
			local bx = side * (GATE_W / 2 + k * 14 - 7)
			deco(f, "Buttress", V(3, 34, 3), CF(at(bx, 17, z + 5.4)), Color3.fromRGB(44, 46, 54))
		end
		solid(
			f,
			"Tower",
			V(8, 44, 12),
			CF(at(side * (GATE_W / 2 + 4), 22, z)),
			Color3.fromRGB(50, 52, 62),
			Enum.Material.Metal
		)
		local lamp = neon(
			f,
			"TowerLamp",
			V(3, 2, 3),
			CF(at(side * (GATE_W / 2 + 4), 45.5, z)),
			Color3.fromRGB(255, 70, 50)
		)
		light(lamp, lamp.Color, 40, 2)
		CollectionService:AddTag(lamp, "JupiterEmergency")
		blocker(f, V(wing + 2, 200, 3), CF(at(x, 136, z)))
	end
	solid(
		f,
		"Lintel",
		V(GATE_W + 2, 8, 9),
		CF(at(0, GATE_H + 4, z)),
		Color3.fromRGB(50, 52, 62),
		Enum.Material.Metal
	)
	blocker(f, V(GATE_W, 200, 3), CF(at(0, GATE_H + 108, z)))
	local gate = Instance.new("Model")
	gate.Name = "Gate" .. index
	gate.Parent = f
	for _, side in { -1, 1 } do
		local leaf = Instance.new("Model")
		leaf.Name = if side < 0 then "Left" else "Right"
		leaf.Parent = gate
		local slab = solid(
			leaf,
			"Slab",
			V(GATE_W / 2, GATE_H, 3),
			CF(at(side * GATE_W / 4, GATE_H / 2, z)),
			Color3.fromRGB(86, 80, 70),
			Enum.Material.DiamondPlate
		)
		for i = 0, 4 do
			deco(
				leaf,
				"Hazard",
				V(2.2, 8, 0.3),
				CF(at(side * (2 + i * 3), 4, z + 1.7)) * CFrame.Angles(0, 0, math.rad(side * 35)),
				if i % 2 == 0 then Color3.fromRGB(232, 176, 40) else Color3.fromRGB(24, 22, 22)
			)
		end
		local lock = neon(
			leaf,
			"Lock",
			V(1.2, 5, 0.4),
			CF(at(side * 1.2, 13, z + 1.7)),
			Color3.fromRGB(255, 50, 40)
		)
		light(lock, lock.Color, 16, 1.5)
		leaf.PrimaryPart = slab
	end
	gates[index] = gate
end

-- ───────────── war dressing ─────────────

local function sandbags(f: Instance, cf: CFrame, width: number)
	local n = math.floor(width / 3.4)
	for row = 0, 2 do
		for i = 0, n - 1 - (row % 2) do
			local x = -width / 2 + (i + 0.5 + (row % 2) * 0.5) * width / n
			local tone = if (i + row) % 2 == 0
				then Color3.fromRGB(176, 148, 104)
				else Color3.fromRGB(150, 126, 88)
			local tilt = CFrame.Angles(0, (i % 3 - 1) * 0.1, (i % 2 - 0.5) * 0.07)
			solid(
				f,
				"Sandbag",
				V(width / n - 0.45, 1.15, 2.4),
				cf * CF(x, 0.62 + row * 1.2, 0) * tilt,
				tone,
				Enum.Material.Fabric
			)
		end
	end
	pace(3)
end

-- A friendly trooper crouched behind cover. Clients fire his tracers (tag JupiterGunner).
local function trooper(f: Instance, cf: CFrame)
	local SUIT = Color3.fromRGB(205, 202, 190)
	local function d(
		name: string,
		size: Vector3,
		off: CFrame,
		color: Color3,
		mat: Enum.Material?
	): Part
		return deco(f, name, size, cf * off, color, mat or Enum.Material.Fabric)
	end
	for _, x in { -0.55, 0.55 } do
		d("Leg", V(0.85, 2, 1), CF(x, 1, 0.2), SUIT)
		d("Boot", V(0.95, 0.5, 1.3), CF(x, 0.25, 0), Color3.fromRGB(40, 36, 32))
	end
	d("Torso", V(2.2, 2, 1.3), CF(0, 3, 0), SUIT)
	d("Pack", V(1.6, 1.6, 0.9), CF(0, 3.1, 1), Color3.fromRGB(70, 66, 54))
	d(
		"Head",
		V(1.2, 1.2, 1.2),
		CF(0, 4.6, 0),
		Color3.fromRGB(220, 218, 210),
		Enum.Material.SmoothPlastic
	)
	d(
		"Visor",
		V(0.9, 0.55, 0.2),
		CF(0, 4.65, -0.62),
		Color3.fromRGB(240, 170, 60),
		Enum.Material.Glass
	)
	for _, x in { -1.25, 1.1 } do
		d(
			"Arm",
			V(0.7, 0.7, 2),
			CF(x, 3.3, -0.8) * CFrame.Angles(0, math.rad(if x < 0 then -22 else 12), 0),
			SUIT
		)
	end
	d(
		"Rifle",
		V(0.35, 0.5, 3.4),
		CF(0.25, 3.35, -1.9),
		Color3.fromRGB(34, 34, 38),
		Enum.Material.Metal
	)
	local muzzle = d(
		"Muzzle",
		V(0.2, 0.2, 0.2),
		CF(0.25, 3.35, -3.7),
		Color3.new(),
		Enum.Material.SmoothPlastic
	)
	muzzle.Transparency = 1
	CollectionService:AddTag(muzzle, "JupiterGunner")
	pace(4)
end

local function wreck(f: Instance, cf: CFrame)
	solid(
		f,
		"Chassis",
		V(9, 3, 14),
		cf * CF(0, 2.4, 0) * CFrame.Angles(0, 0, math.rad(9)),
		ARMY,
		Enum.Material.CorrodedMetal
	)
	solid(
		f,
		"Cab",
		V(6, 3, 5),
		cf * CF(0, 5, -2) * CFrame.Angles(math.rad(-8), 0, math.rad(12)),
		Color3.fromRGB(74, 70, 58),
		Enum.Material.CorrodedMetal
	)
	for _, x in { -5, 5 } do
		for _, z in { -5, 0, 5 } do
			Props.part(
				f,
				"Wheel",
				V(1.6, 4, 4),
				cf * CF(x, 1.8, z),
				Color3.fromRGB(28, 26, 26),
				Enum.Material.Rubber,
				{ Shape = Enum.PartType.Cylinder, Deco = true }
			)
		end
	end
	local fire = neon(f, "Fire", V(1, 1, 1), cf * CF(1, 6, 3), Color3.fromRGB(255, 120, 40))
	fire.Transparency = 1
	CollectionService:AddTag(fire, "JupiterFire")
	pace(4)
end

local function banner(f: Instance, cf: CFrame, text: string)
	deco(f, "Pole", V(0.6, 18, 0.6), cf * CF(-7, 9, 0), METAL)
	deco(f, "Pole", V(0.6, 18, 0.6), cf * CF(7, 9, 0), METAL)
	local sign = deco(
		f,
		"Sign",
		V(14, 4, 0.3),
		cf * CF(0, 16, 0),
		Color3.fromRGB(24, 22, 24),
		Enum.Material.SmoothPlastic
	)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Back
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 30
	g.Parent = sign
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = Color3.fromRGB(255, 196, 90)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.Parent = g
end

local function lampPost(f: Instance, pos: Vector3)
	deco(f, "Post", V(0.7, 14, 0.7), CF(pos + V(0, 7, 0)), METAL)
	local lamp =
		neon(f, "Lamp", V(2.4, 0.7, 1.4), CF(pos + V(0, 14.2, 0)), Color3.fromRGB(255, 214, 150))
	light(lamp, lamp.Color, 46, 1.6)
end

local function buildRoute(root: Folder)
	local walls = sub(root, "Walls")
	local rng = Random.new(41)
	local Z = JupiterWorldService.Zones
	for i = 0, 3 do
		local zone = Z[i]
		cliff(walls, -zone.HalfWidth, zone.ZStart, zone.ZEnd, rng)
		cliff(walls, zone.HalfWidth, zone.ZStart, zone.ZEnd, rng)
	end
	barrier(walls, 150, Z[0].HalfWidth, 0)
	barrier(walls, -90, Z[0].HalfWidth, 1)
	barrier(walls, -330, Z[2].HalfWidth, 2)
	barrier(walls, -560, Z[2].HalfWidth, 3)

	-- stage 0: the forward base
	local base = sub(root, "Stage0_Base")
	Props.part(
		base,
		"LandingPad",
		V(1.2, 120, 120),
		CF(at(0, 0.3, 20)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(52, 52, 58),
		Enum.Material.DiamondPlate,
		{ Shape = Enum.PartType.Cylinder }
	)
	for _, side in { -1, 1 } do
		for k = 0, 2 do
			local cf = CF(at(side * 56, 0, 40 - k * 36)) * CFrame.Angles(0, math.rad(side * 90), 0)
			solid(
				base,
				"Tent",
				V(20, 8, 14),
				cf * CF(0, 4, 0),
				Color3.fromRGB(112, 104, 78),
				Enum.Material.Fabric
			)
			deco(
				base,
				"TentRoof",
				V(21, 1, 9),
				cf * CF(0, 9.4, -3.4) * CFrame.Angles(math.rad(-24), 0, 0),
				Color3.fromRGB(96, 88, 66),
				Enum.Material.Fabric
			)
			deco(
				base,
				"TentRoof",
				V(21, 1, 9),
				cf * CF(0, 9.4, 3.4) * CFrame.Angles(math.rad(24), 0, 0),
				Color3.fromRGB(96, 88, 66),
				Enum.Material.Fabric
			)
			deco(
				base,
				"Door",
				V(5, 6, 0.3),
				cf * CF(0, 3, -7.1),
				Color3.fromRGB(44, 40, 32),
				Enum.Material.Fabric
			)
		end
		lampPost(base, at(side * 24, 0, -62))
		lampPost(base, at(side * 40, 0, 30))
		for k = 0, 3 do
			Props.crate(
				base,
				CF(at(side * (30 + k % 2 * 5), 2.5, -40 - k * 7)) * CFrame.Angles(0, k * 0.4, 0),
				V(5, 5, 5)
			)
		end
		sandbags(base, CF(at(side * 38, 0, -74)), 40)
		trooper(base, CF(at(side * 30, 0, -70)))
		trooper(base, CF(at(side * 46, 0, -70)))
	end
	banner(base, CF(at(0, 0, -66)), "THE TRENCH  >>")
	Props.terminal(
		base,
		CF(at(-24, 4, -50)) * CFrame.Angles(0, math.rad(20), 0),
		"EXPEDITION RELAY\nFOLLOW THE ROAD\nDO NOT ANSWER THE KEYS"
	)

	-- stage 1: the trench, staggered sandbag lines and two generator bays
	local t = sub(root, "Stage1_Trench")
	for k, z in { -132, -172, -214, -256, -296 } do
		local side = if k % 2 == 0 then 1 else -1
		sandbags(t, CF(at(side * 34, 0, z)), 34)
		trooper(t, CF(at(side * 28, 0, z + 4)))
		trooper(t, CF(at(side * 41, 0, z + 4)))
		wreck(t, CF(at(-side * 42, 0, z - 16)) * CFrame.Angles(0, k * 1.1, 0))
	end
	lampPost(t, at(-20, 0, -110))
	lampPost(t, at(20, 0, -310))
	banner(t, CF(at(0, 0, -312)), "THE COLONY  >>")

	-- stage 2: the ruined colony, buildings as cover with clear lanes between them
	local c = sub(root, "Stage2_Colony")
	local crng = Random.new(3)
	for i, spot in
		{
			{ -46, -372 },
			{ 50, -376 },
			{ -90, -454 },
			{ 92, -486 },
			{ -34, -532 },
			{ 46, -530 },
			{ 96, -366 },
		}
	do
		local cf = CF(at(spot[1], 0, spot[2])) * CFrame.Angles(0, math.rad((i * 90) % 180), 0)
		local w, h, d = crng:NextInteger(24, 32), crng:NextInteger(14, 24), crng:NextInteger(18, 24)
		solid(
			c,
			"WallBack",
			V(w, h, 2),
			cf * CF(0, h / 2, d / 2),
			Color3.fromRGB(116, 104, 94),
			Enum.Material.Concrete
		)
		solid(
			c,
			"WallSide",
			V(2, h * 0.7, d),
			cf * CF(-w / 2, h * 0.35, 0),
			Color3.fromRGB(106, 96, 88),
			Enum.Material.Concrete
		)
		solid(
			c,
			"WallStub",
			V(2, h * 0.35, d * 0.5),
			cf * CF(w / 2, h * 0.17, d * 0.25),
			Color3.fromRGB(100, 90, 84),
			Enum.Material.Concrete
		)
		deco(
			c,
			"Roof",
			V(w * 0.6, 1.2, d),
			cf * CF(-w * 0.18, h, 0) * CFrame.Angles(0, 0, math.rad(crng:NextInteger(-9, 9))),
			METAL
		)
		for k = 1, 3 do
			neon(
				c,
				"Window",
				V(3, 2.4, 0.3),
				cf * CF(-w / 2 + k * w / 4, h * 0.62, d / 2 - 1.2),
				Color3.fromRGB(255, 170, 70)
			)
		end
		if i % 2 == 0 then
			Props.key(
				c,
				"KeyThroughWall",
				cf * CF(w / 4, h * 0.6, d / 2) * CFrame.Angles(math.rad(70), 0, 0.5),
				2.6,
				false
			)
		end
		pace(6)
	end
	for _, spot in { { -26, -410 }, { 28, -414 }, { -72, -478 }, { 70, -456 } } do
		sandbags(c, CF(at(spot[1], 0, spot[2])) * CFrame.Angles(0, math.rad(spot[1]), 0), 20)
		trooper(c, CF(at(spot[1], 0, spot[2] + 4)))
	end
	wreck(c, CF(at(24, 0, -352)) * CFrame.Angles(0, 0.9, 0))
	wreck(c, CF(at(-88, 0, -540)) * CFrame.Angles(0, 2.2, 0))
	banner(c, CF(at(0, 0, -540)), "SIEGE LINE  >>")

	-- stage 3: trenches either side of the cannon road
	local s = sub(root, "Stage3_Siege")
	for k, z in { -598, -634, -670, -706 } do
		for _, side in { -1, 1 } do
			sandbags(s, CF(at(side * 36, 0, z)), 26)
			trooper(s, CF(at(side * 31, 0, z + 4)))
			trooper(s, CF(at(side * 41, 0, z + 4)))
			if k % 2 == 1 then
				-- artillery in the back line, barrels raised at the cathedral
				local cf = CF(at(side * 54, 0, z - 12))
				solid(s, "GunBase", V(8, 3, 10), cf * CF(0, 1.5, 0), ARMY, Enum.Material.Metal)
				solid(
					s,
					"GunBarrel",
					V(2, 2, 15),
					cf * CF(0, 5.5, -3) * CFrame.Angles(math.rad(32), 0, 0),
					Color3.fromRGB(54, 56, 52),
					Enum.Material.Metal
				)
				local m = neon(
					s,
					"ArtilleryMuzzle",
					V(0.4, 0.4, 0.4),
					cf * CF(0, 9.6, -9.6),
					Color3.fromRGB(255, 200, 120)
				)
				m.Transparency = 1
				CollectionService:AddTag(m, "JupiterArtillery")
			end
		end
		pace(4)
	end
end

-- ───────────── the boss chamber ─────────────

local function buildCathedral(root: Folder)
	local k = sub(root, "Stage4_Cathedral")
	local A = JupiterWorldService.ArenaCenter
	local R = JupiterWorldService.ArenaRadius
	local flat = CF(A + V(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local function disc(
		name: string,
		radius: number,
		y: number,
		color: Color3,
		mat: Enum.Material?,
		opts: any
	)
		Props.part(k, name, V(0.4, radius * 2, radius * 2), flat * CF(y, 0, 0), color, mat, opts)
	end
	Props.part(
		k,
		"ArenaFloor",
		V(2, R * 2 + 24, R * 2 + 24),
		flat,
		Props.STONE,
		Enum.Material.Basalt,
		{ Shape = Enum.PartType.Cylinder, Collide = true }
	)
	disc(
		"RingOuter",
		R - 6,
		-1.15,
		Props.GOLD,
		nil,
		{ Shape = Enum.PartType.Cylinder, Neon = true, Deco = true }
	)
	disc(
		"InlayOuter",
		R - 7.5,
		-1.2,
		Props.STONE,
		Enum.Material.Basalt,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	disc(
		"RingInner",
		62,
		-1.25,
		Props.DARK_GOLD,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	disc(
		"InlayInner",
		60,
		-1.3,
		Props.STONE,
		Enum.Material.Basalt,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	Props.symbol(k, A + V(0, 2.5, 0), 50)

	-- a sealed ring of wall: 32 faces, open only at the south doors
	local faces = 32
	for i = 0, faces - 1 do
		local a = (i + 0.5) / faces * math.pi * 2
		local dir = V(math.sin(a), 0, math.cos(a)) -- a = 0 is south (+Z)
		local pos = A + dir * (R + 6)
		local width = 2 * (R + 6) * math.tan(math.pi / faces) + 1.5
		local cf = CFrame.lookAt(pos, V(A.X, pos.Y, A.Z))
		local door = i == 0 or i == faces - 1
		local y0 = if door then 34 else 0
		solid(
			k,
			"ChamberWall",
			V(width, 90 - y0, 8),
			cf * CF(0, y0 + (90 - y0) / 2, 0),
			Props.STONE,
			Enum.Material.Basalt
		)
		deco(k, "WallBand", V(width, 2, 9), cf * CF(0, 40, 0), Props.DARK_GOLD)
		blocker(k, V(width, 150, 2), cf * CF(0, 165, 0))
		if i % 4 == 2 then
			solid(
				k,
				"Pilaster",
				V(9, 104, 6),
				cf * CF(0, 52, -5),
				Color3.fromRGB(44, 40, 54),
				Enum.Material.Basalt
			)
			Props.key(k, "WallKey", cf * CF(0, 54, -10) * CFrame.Angles(0, 0, math.pi), 4, false)
			-- vault ribs reaching in over the fight
			deco(
				k,
				"Rib",
				V(3, 4, 74),
				cf * CF(0, 100, -38) * CFrame.Angles(math.rad(14), 0, 0),
				Props.STONE,
				Enum.Material.Basalt
			)
			local brazier =
				neon(k, "Brazier", V(4, 2, 4), cf * CF(0, 22, -9.5), Color3.fromRGB(255, 160, 60))
			light(brazier, brazier.Color, 60, 2)
			CollectionService:AddTag(brazier, "JupiterFire")
		end
		pace(4)
	end
	-- south doors: jambs, and the broken leaves the cannon leaves behind
	for _, side in { -1, 1 } do
		solid(
			k,
			"DoorJamb",
			V(8, 40, 14),
			CF(A + V(side * 31, 20, R + 5)),
			Color3.fromRGB(44, 40, 54),
			Enum.Material.Basalt
		)
		deco(k, "DoorTrim", V(1, 36, 15), CF(A + V(side * 26.6, 18, R + 5)), Props.GOLD)
	end
	-- the passage from the siege line to the doors
	for _, side in { -1, 1 } do
		solid(
			k,
			"Passage",
			V(6, 44, 30),
			CF(at(side * 33, 22, -742)),
			Props.STONE,
			Enum.Material.Basalt
		)
		blocker(k, V(42, 200, 3), CF(at(side * 54, 100, -749)))
	end
	for s = 0, 3 do
		solid(
			k,
			"Step",
			V(60, 0.5, 8),
			CF(at(0, 0.25 + s * 0.45, -724 - s * 7)),
			Props.STONE,
			Enum.Material.Basalt
		)
	end
	local doors = Instance.new("Model")
	doors.Name = "Gate4"
	doors.Parent = k
	for _, side in { -1, 1 } do
		local leaf = Instance.new("Model")
		leaf.Name = if side < 0 then "Left" else "Right"
		leaf.Parent = doors
		local slab = solid(
			leaf,
			"Slab",
			V(27, 36, 5),
			CF(A + V(side * 13.5, 18, R + 5)),
			Color3.fromRGB(70, 56, 40),
			Enum.Material.Metal
		)
		for y = 6, 30, 8 do
			deco(leaf, "Bar", V(24, 1.4, 0.6), CF(A + V(side * 13.5, y, R + 8)), Props.GOLD)
		end
		neon(leaf, "Keyhole", V(2, 6, 0.4), CF(A + V(side * 2, 16, R + 8)), Props.GOLD)
		leaf.PrimaryPart = slab
	end
	gates[4] = doors

	-- cover pillars on the middle ring
	for i = 0, 5 do
		local a = math.rad(30 + i * 60)
		local p = A + V(math.sin(a) * 66, 0, math.cos(a) * 66)
		solid(
			k,
			"CoverPillar",
			V(9, 26, 9),
			CF(p + V(0, 13, 0)) * CFrame.Angles(0, -a, 0),
			Color3.fromRGB(46, 42, 58),
			Enum.Material.Basalt
		)
		deco(
			k,
			"PillarCap",
			V(11, 2, 11),
			CF(p + V(0, 26.5, 0)) * CFrame.Angles(0, -a, 0),
			Props.DARK_GOLD
		)
	end

	-- the ward locks: four consoles at the diagonals' neighbours
	table.clear(JupiterWorldService.Locks)
	for _, deg in { 68, 180, 292, 124 } do
		local a = math.rad(deg)
		table.insert(
			JupiterWorldService.Locks,
			A + V(math.sin(a) * (R - 22), 0, math.cos(a) * (R - 22))
		)
	end

	-- four shelters for The Final Expedition: walled, roofed alcoves open toward the centre
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		local c = A + V(math.cos(a) * 104, 0, math.sin(a) * 104)
		local face = CFrame.lookAt(c, A)
		local s = sub(k, "Shelter" .. (i + 1))
		local hull = Color3.fromRGB(60, 56, 70)
		solid(s, "Roof", V(32, 3, 26), face * CF(0, 22, 0), hull, Enum.Material.Metal)
		solid(s, "WallL", V(3, 22, 26), face * CF(-15, 11, 0), hull, Enum.Material.Metal)
		solid(s, "WallR", V(3, 22, 26), face * CF(15, 11, 0), hull, Enum.Material.Metal)
		solid(s, "WallBack", V(32, 22, 3), face * CF(0, 11, 13), hull, Enum.Material.Metal)
		local beacon =
			neon(s, "ShelterBeacon", V(4, 4, 4), face * CF(0, 26, 0), Color3.fromRGB(120, 255, 200))
		light(beacon, beacon.Color, 40, 1)
		s:SetAttribute("Center", c + V(0, 4, 0))
		s:SetAttribute("Radius", 13)
		CollectionService:AddTag(s, "JupiterShelter")
		table.insert(JupiterWorldService.Shelters, c + V(0, 4, 0))
	end

	-- Joe's perch: a lone spire beyond the eastern wall
	local P = JupiterWorldService.JoePerch
	Props.part(
		k,
		"PerchSpire",
		V(26, P.Y - O.Y, 26),
		CF(V(P.X, O.Y + (P.Y - O.Y) / 2 - 2, P.Z)),
		Props.STONE,
		Enum.Material.Basalt
	)
	Props.part(
		k,
		"PerchPlatform",
		V(44, 3, 44),
		CF(P - V(0, 1.5, 0)),
		Props.STONE,
		Enum.Material.Basalt
	)
	Props.symbol(k, P + V(0, 0.3, 0), 14)
	-- giant keys looming behind the chamber
	for i = -2, 2 do
		Props.key(
			k,
			"ArchKey",
			CF(A + V(i * 90, 200, -R - 90)) * CFrame.Angles(0, 0, math.rad(i * 3)),
			48,
			true,
			Props.DARK_GOLD
		)
		pace(6)
	end

	-- spectator deck
	local deck = JupiterWorldService.SpectatorDeck
	solid(
		k,
		"SpectatorDeck",
		V(60, 2, 60),
		CF(deck - V(0, 1, 0)),
		Color3.fromRGB(40, 40, 48),
		Enum.Material.DiamondPlate
	)
	for _, off in { V(30, 3, 0), V(-30, 3, 0), V(0, 3, 30), V(0, 3, -30) } do
		local size = if off.X ~= 0 then V(1, 6, 60) else V(60, 6, 1)
		Props.part(
			k,
			"DeckRail",
			size,
			CF(deck + off),
			Props.GOLD,
			Enum.Material.Metal,
			{ Transparency = 0.4 }
		)
	end
end

local function buildMountains(root: Folder)
	local m = sub(root, "Mountains")
	local rng = Random.new(77)
	-- dark ranges ringing the playable plain (the world edge reads as terrain, not a cliff)
	for i = 1, 70 do
		local side = i % 4
		local x, z
		if side == 0 then
			x, z = rng:NextInteger(-1500, 1500), rng:NextInteger(-1900, -1560)
		elseif side == 1 then
			x, z = rng:NextInteger(-1500, -1120), rng:NextInteger(-1600, 420)
		elseif side == 2 then
			x, z = rng:NextInteger(1120, 1500), rng:NextInteger(-1600, 420)
		else
			x, z = rng:NextInteger(-1300, 1300), rng:NextInteger(330, 560)
		end
		local h = rng:NextInteger(160, 520)
		local w = rng:NextInteger(120, 340)
		local p = Props.part(
			m,
			"Peak",
			Vector3.new(w, h, w * rng:NextNumber(0.7, 1.3)),
			CFrame.new(at(x, h / 2 - 8, z))
				* CFrame.Angles(
					rng:NextNumber(-0.08, 0.08),
					rng:NextNumber(0, math.pi),
					rng:NextNumber(-0.08, 0.08)
				),
			Color3.fromRGB(
				rng:NextInteger(26, 44),
				rng:NextInteger(18, 28),
				rng:NextInteger(20, 32)
			),
			Enum.Material.Basalt,
			{ Deco = true }
		)
		p.CanCollide = true -- they are the boundary
		pace()
	end
	-- invisible walls inside the ring so nobody climbs or walks out past the playable plain
	local wallMat = { Transparency = 1, Collide = true, Deco = false } :: any
	for _, w in
		{
			{ Vector3.new(2300, 600, 4), at(0, 280, 310) },
			{ Vector3.new(2300, 600, 4), at(0, 280, -1510) },
			{ Vector3.new(4, 600, 1900), at(-1110, 280, -600) },
			{ Vector3.new(4, 600, 1900), at(1110, 280, -600) },
		}
	do
		Props.part(
			m,
			"BoundaryWall",
			w[1],
			CFrame.new(w[2]),
			Color3.new(0, 0, 0),
			Enum.Material.SmoothPlastic,
			wallMat
		)
	end
end

local function buildSky(root: Folder)
	local s = sub(root, "Sky")
	local rng = Random.new(9)
	-- layered cloud decks and floating rocks give planetary scale
	for i, y in { 380, 620, 900 } do
		for _ = 1, 9 do
			Props.part(
				s,
				"CloudDeck" .. i,
				Vector3.new(
					rng:NextInteger(500, 1100),
					rng:NextInteger(8, 22),
					rng:NextInteger(300, 700)
				),
				CFrame.new(
					at(
						rng:NextInteger(-1800, 1800),
						y + rng:NextInteger(-40, 40),
						rng:NextInteger(-2200, 500)
					)
				) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
				Color3.fromRGB(
					rng:NextInteger(150, 220),
					rng:NextInteger(50, 90),
					rng:NextInteger(30, 50)
				),
				Enum.Material.SmoothPlastic,
				{ Deco = true, Transparency = 0.55 + i * 0.1 }
			)
			pace()
		end
	end
	for _ = 1, 28 do
		local sz = rng:NextInteger(18, 90)
		Props.part(
			s,
			"FloatingRock",
			Vector3.new(sz, sz * rng:NextNumber(0.4, 0.9), sz * rng:NextNumber(0.6, 1.1)),
			CFrame.new(
				at(
					rng:NextInteger(-1000, 1000),
					rng:NextInteger(90, 420),
					rng:NextInteger(-1400, 150)
				)
			)
				* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), rng:NextNumber(0, 6)),
			Color3.fromRGB(46, 34, 32),
			Enum.Material.Basalt,
			{ Deco = true }
		)
		pace()
	end
	-- Region 5, the Great Storm: a swirl of banded discs with a red eye, far beyond the mountains
	local storm = sub(root, "Region5_GreatStorm")
	local C = at(-1700, 520, -1900)
	for i = 1, 14 do
		local r = 120 + i * 62
		local band = Props.part(
			storm,
			"StormBand",
			Vector3.new(6 + i, r * 2, r * 2),
			CFrame.new(C + Vector3.new(0, 0, 0))
				* CFrame.Angles(0, 0, math.rad(90))
				* CFrame.Angles(math.rad(i * 4), 0, 0),
			Color3.fromRGB(
				math.clamp(230 - i * 6, 90, 255),
				math.clamp(110 - i * 5, 30, 120),
				math.clamp(50 - i * 2, 10, 60)
			),
			Enum.Material.SmoothPlastic,
			{ Shape = Enum.PartType.Cylinder, Deco = true, Transparency = 0.35 + i * 0.03 }
		)
		Props.spin(band, (if i % 2 == 0 then 1 else -1) * (2 + i * 0.4))
	end
	local eye = Props.part(
		storm,
		"StormEye",
		Vector3.new(120, 120, 120),
		CFrame.new(C),
		Color3.fromRGB(255, 60, 30),
		nil,
		{ Shape = Enum.PartType.Ball, Neon = true, Deco = true }
	)
	local el = Instance.new("PointLight")
	el.Color = Color3.fromRGB(255, 80, 40)
	el.Range = 60
	el.Brightness = 3
	el.Parent = eye
	storm:SetAttribute("Center", C)
	-- dust storm emitters drifting across the wastelands
	local dust = sub(root, "Dust")
	for i = 1, 6 do
		local e = Props.part(
			dust,
			"DustSource",
			Vector3.new(220, 6, 220),
			CFrame.new(at(-500 + i * 190, 8, -150 - (i % 3) * 200)),
			Color3.new(0, 0, 0),
			nil,
			{ Transparency = 1, Deco = true }
		)
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(176, 92, 52))
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.65),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 30),
			NumberSequenceKeypoint.new(1, 90),
		})
		pe.Lifetime = NumberRange.new(6, 10)
		pe.Rate = 3
		pe.Speed = NumberRange.new(12, 20)
		pe.Rotation = NumberRange.new(0, 360)
		pe.EmissionDirection = Enum.NormalId.Right
		pe.Parent = e
	end
end

-- ───────────── public ─────────────

-- Builds the whole world (yields; call from a task). Safe to call again: it rebuilds from scratch.
function JupiterWorldService.Build()
	if building then
		return
	end
	JupiterWorldService.Destroy()
	building = true
	ready = false
	table.clear(JupiterWorldService.EnemySpawns)
	table.clear(JupiterWorldService.Shelters)
	local root = Instance.new("Folder")
	root.Name = Config.World.FolderName
	root.Parent = Workspace
	folder = root
	root:SetAttribute("GroundY", O.Y)
	for _, f in { buildGround, buildMountains, buildRoute, buildCathedral, buildSky } do
		f(root)
		task.wait()
	end
	for i = 0, 3 do
		local zone = JupiterWorldService.Zones[i]
		for _, x in { -0.55, 0, 0.55 } do
			table.insert(JupiterWorldService.EnemySpawns, at(x * zone.HalfWidth, 3, zone.ZEnd + 24))
		end
	end
	building = false
	ready = folder == root
end

function JupiterWorldService.IsReady(): boolean
	return ready
end

-- Waits for the build to finish (bounded). Returns whether the world is usable.
function JupiterWorldService.WaitReady(timeout: number): boolean
	local t0 = os.clock()
	while not ready and os.clock() - t0 < timeout do
		task.wait(0.1)
	end
	return ready
end

function JupiterWorldService.Destroy()
	ready = false
	building = false
	checkpoint = 0
	table.clear(gates)
	table.clear(opened)
	if folder then
		folder:Destroy()
		folder = nil
	end
	local stale = Workspace:FindFirstChild(Config.World.FolderName)
	if stale then
		stale:Destroy()
	end
end

function JupiterWorldService.Folder(): Folder?
	return folder
end

-- Opens gate `index`: the leaves slide apart (the cathedral doors, gate 4, are the same mechanism).
function JupiterWorldService.OpenGate(index: number)
	local gate = gates[index]
	if not gate or opened[index] then
		return
	end
	opened[index] = true
	for _, leaf in gate:GetChildren() do
		if not leaf:IsA("Model") then
			continue
		end
		local side = if leaf.Name == "Left" then -1 else 1
		local from = leaf:GetPivot()
		local width = (leaf.PrimaryPart :: BasePart).Size.X
		for _, d in leaf:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanCollide = false
				d.CanQuery = false
				if d.Name == "Lock" then
					d.Color = Color3.fromRGB(80, 255, 140)
				end
			end
		end
		local value = Instance.new("CFrameValue")
		value.Value = from
		value.Changed:Connect(function(v)
			leaf:PivotTo(v)
		end)
		local tween = TweenService:Create(
			value,
			TweenInfo.new(2.2, Enum.EasingStyle.Quad),
			{ Value = from + V(side * (width - 1), 0, 0) }
		)
		tween.Completed:Connect(function()
			value:Destroy()
		end)
		tween:Play()
	end
end

-- Which stage revived and fallen players return to.
function JupiterWorldService.SetCheckpoint(zone: number)
	checkpoint = math.clamp(zone, 0, 4) -- 4: the boss chamber
end

-- Spot for participant `index` at the current checkpoint (just inside the stage's entrance).
function JupiterWorldService.CheckpointCFrame(index: number): CFrame
	if checkpoint == 0 then
		return JupiterWorldService.LandingCFrame(index)
	elseif checkpoint == 4 then
		return JupiterWorldService.ArenaEntryCFrame(index)
	end
	local col, row = (index - 1) % 5, ((index - 1) // 5) % 4
	local pos = at((col - 2) * 6, 5, JupiterWorldService.Zones[checkpoint].ZStart - 12 - row * 6)
	return CFrame.lookAt(pos, pos + V(0, 0, -1))
end

-- Spawn spot for participant `index` on the landing pad.
function JupiterWorldService.LandingCFrame(index: number): CFrame
	local a = index * 2.4
	local r = 8 + (index % 6) * 3.5
	local pos = at(math.cos(a) * r, 5, math.sin(a) * r)
	return CFrame.lookAt(pos, pos + V(0, 0, -1))
end

-- Where participant `index` stands for the boss entrance: inside the south doors, facing him.
function JupiterWorldService.ArenaEntryCFrame(index: number): CFrame
	local col = (index - 1) % 6
	local row = math.floor((index - 1) / 6)
	local pos = JupiterWorldService.ArenaCenter + V((col - 2.5) * 7, 5, 96 + row * 7)
	return CFrame.lookAt(pos, pos + V(0, 0, -1))
end

function JupiterWorldService.FloorY(): number
	return O.Y - Config.Safety.BoundsFloorBelowOrigin
end

return JupiterWorldService
