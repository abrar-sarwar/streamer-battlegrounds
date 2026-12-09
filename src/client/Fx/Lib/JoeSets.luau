--!strict
-- Sets for Joe's ultimate: the door, his throne room, the ship and Jupiter, the summoning circle, the pyramid and
-- the friend who shows off the throne. Everything is built on the client, collides with nothing and lives in the
-- folder the caller passes in.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local JoeKeys = require(script.Parent:WaitForChild("JoeKeys") :: ModuleScript) :: any

local RGB = Color3.fromRGB
local V3 = Vector3.new
local rng = Random.new()

local GOLD = RGB(214, 164, 62)
local CRIMSON = RGB(255, 25, 45)
local DEEP_RED = RGB(110, 6, 18)
local BLACK = RGB(8, 4, 8)
local STONE = RGB(34, 28, 34)
local WOOD = RGB(48, 28, 18)

local JoeSets = {}

local function part(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end
JoeSets.Part = part

local function light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
	return l
end

-- a jagged bolt: bright core inside a darker sleeve
function JoeSets.Bolt(folder: Instance, from: Vector3, to: Vector3, width: number, life: number)
	local joints = math.clamp(math.floor((to - from).Magnitude / 7), 4, 18)
	local prev = from
	for i = 1, joints do
		local point = from:Lerp(to, i / joints)
		if i < joints then
			point += rng:NextUnitVector() * (width * 2.2)
		end
		local mid = CFrame.lookAt((prev + point) / 2, point)
		local length = (point - prev).Magnitude + width * 0.5
		Debris:AddItem(
			part(folder, V3(width, width, length), mid, CRIMSON, Enum.Material.Neon),
			life
		)
		local sleeve =
			part(folder, V3(width * 2.2, width * 2.2, length), mid, DEEP_RED, Enum.Material.Neon)
		sleeve.Transparency = 0.7
		Debris:AddItem(sleeve, life)
		prev = point
	end
end

-- flat ring made of short bars
local function ring(
	folder: Instance,
	centre: CFrame,
	radius: number,
	thickness: number,
	count: number,
	color: Color3
): { { Part: Part, At: CFrame } }
	local out = {}
	for i = 1, count do
		local a = i / count * math.pi * 2
		local at = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, radius)
		local length = radius * math.pi * 2 / count * 1.04
		local p = part(
			folder,
			V3(length, thickness * 0.5, thickness),
			centre * at,
			color,
			Enum.Material.Neon
		)
		table.insert(out, { Part = p, At = at })
	end
	return out
end

-- ───────────── the door ─────────────
export type Door = { Open: (number) -> (), Appear: (number) -> (), Destroy: () -> () }

-- `at` is the floor point under the door; its front faces +Z of `at`.
function JoeSets.Door(folder: Instance, at: CFrame): Door
	local model = Instance.new("Model")
	model.Name = "JoeDoor"
	model.Parent = folder
	local pieces: { Part } = {}
	local function keep(p: Part): Part
		table.insert(pieces, p)
		return p
	end
	for _, x in { -3.3, 3.3 } do
		keep(
			part(model, V3(0.9, 11.6, 1.1), at * CFrame.new(x, 5.8, 0), BLACK, Enum.Material.Metal)
		)
		keep(
			part(
				model,
				V3(0.2, 11.6, 1.2),
				at * CFrame.new(x * 0.9, 5.8, 0),
				GOLD,
				Enum.Material.Metal
			)
		)
	end
	keep(part(model, V3(7.5, 0.9, 1.1), at * CFrame.new(0, 12, 0), BLACK, Enum.Material.Metal))
	keep(part(model, V3(3, 1.6, 1.2), at * CFrame.new(0, 13, 0), GOLD, Enum.Material.Metal))
	local glow = keep(
		part(
			model,
			V3(5.8, 11, 0.1),
			at * CFrame.new(0, 5.5, -0.35),
			RGB(255, 214, 120),
			Enum.Material.Neon
		)
	)
	local glowLight = light(glow, RGB(255, 200, 100), 26, 0)
	-- the leaf swings about its left edge
	local hinge = at * CFrame.new(-2.9, 5.5, 0.15)
	local leaf: { { Part: Part, Local: CFrame } } = {}
	local function onLeaf(
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	)
		local p = keep(part(model, size, hinge * offset, color, material, shape))
		table.insert(leaf, { Part = p, Local = offset })
	end
	onLeaf(V3(5.8, 11, 0.45), CFrame.new(2.9, 0, 0), WOOD, Enum.Material.Wood)
	for _, y in { -3.6, 0, 3.6 } do
		onLeaf(V3(5.6, 0.25, 0.55), CFrame.new(2.9, y, 0), GOLD, Enum.Material.Metal)
	end
	onLeaf(
		V3(0.7, 0.7, 0.7),
		CFrame.new(5, -0.4, 0.45),
		GOLD,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)

	return {
		Appear = function(u: number)
			for _, p in pieces do
				p.Transparency = 1 - math.clamp(u, 0, 1)
			end
		end,
		Open = function(u: number)
			local swing = CFrame.Angles(0, math.rad(-105) * math.clamp(u, 0, 1), 0)
			for _, entry in leaf do
				entry.Part.CFrame = hinge * swing * entry.Local
			end
			glowLight.Brightness = 5 * math.clamp(u, 0, 1)
		end,
		Destroy = function()
			model:Destroy()
		end,
	}
end

-- ───────────── the throne room ─────────────
export type Room = {
	Floor: CFrame, -- centre of the floor at the entrance; the throne is toward -Z
	Keys: { Model },
	Step: (number) -> (),
}

function JoeSets.ThroneRoom(folder: Instance, at: CFrame): Room
	local function box(
		size: Vector3,
		offset: Vector3,
		color: Color3,
		material: Enum.Material?
	): Part
		return part(folder, size, at * CFrame.new(offset), color, material)
	end
	box(V3(80, 1, 120), V3(0, -0.5, -40), RGB(22, 16, 22), Enum.Material.Marble)
	box(V3(14, 0.15, 96), V3(0, 0.08, -34), DEEP_RED, Enum.Material.Fabric)
	for _, x in { -7.4, 7.4 } do
		box(V3(0.5, 0.2, 96), V3(x, 0.1, -34), GOLD, Enum.Material.Metal)
	end
	-- walls, ceiling and the great window behind the throne
	for _, x in { -40, 40 } do
		box(V3(2, 60, 120), V3(x, 30, -40), RGB(18, 10, 18), Enum.Material.Slate)
	end
	box(V3(82, 60, 2), V3(0, 30, -101), RGB(18, 10, 18), Enum.Material.Slate)
	box(V3(82, 2, 122), V3(0, 61, -40), RGB(10, 6, 10))
	local window = part(
		folder,
		V3(0.5, 34, 34),
		at * CFrame.new(0, 30, -99.6) * CFrame.Angles(0, math.pi / 2, 0),
		RGB(150, 14, 28),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	light(window, CRIMSON, 60, 3)
	for _, a in { 0, 45, 90, 135 } do
		part(
			folder,
			V3(1, 36, 1),
			at * CFrame.new(0, 30, -99) * CFrame.Angles(0, 0, math.rad(a)),
			BLACK,
			Enum.Material.Metal
		)
	end
	-- pillars and braziers down the hall
	for i = 0, 4 do
		local z = -4 - i * 19
		for _, x in { -18, 18 } do
			box(V3(5, 52, 5), V3(x, 26, z), STONE, Enum.Material.Slate)
			box(V3(6.4, 2, 6.4), V3(x, 1, z), GOLD, Enum.Material.Metal)
			box(V3(6.4, 2, 6.4), V3(x, 50, z), GOLD, Enum.Material.Metal)
			local banner = box(
				V3(0.2, 20, 3.6),
				V3(x - math.sign(x) * 2.7, 28, z),
				DEEP_RED,
				Enum.Material.Fabric
			)
			banner.CastShadow = false
			local fire = box(
				V3(1.4, 1.4, 1.4),
				V3(x * 0.62, 5, z - 9),
				RGB(255, 170, 60),
				Enum.Material.Neon
			)
			fire.Shape = Enum.PartType.Ball
			light(fire, RGB(255, 160, 70), 26, 2.2)
			box(V3(0.6, 4.4, 0.6), V3(x * 0.62, 2.2, z - 9), GOLD, Enum.Material.Metal)
		end
	end
	-- the dais and the empty throne: this seat is Joe's
	for i = 0, 3 do
		box(V3(34 - i * 6, 1.4, 22 - i * 4), V3(0, 0.7 + i * 1.4, -84), STONE, Enum.Material.Marble)
		box(
			V3(34 - i * 6, 0.25, 0.4),
			V3(0, 1.4 + i * 1.4, -84 + (22 - i * 4) / 2),
			GOLD,
			Enum.Material.Metal
		)
	end
	local base = 5.6
	box(V3(8, 3, 6), V3(0, base + 1.5, -86), BLACK, Enum.Material.Metal)
	box(V3(6.6, 0.8, 5), V3(0, base + 3.3, -85.6), DEEP_RED, Enum.Material.Fabric)
	box(V3(8, 18, 1.6), V3(0, base + 12, -89), BLACK, Enum.Material.Metal)
	box(V3(5.6, 14, 0.3), V3(0, base + 11, -88), DEEP_RED, Enum.Material.Fabric)
	for _, x in { -4.6, 4.6 } do
		box(V3(1.4, 6, 6.4), V3(x, base + 3, -86), GOLD, Enum.Material.Metal)
		box(V3(0.9, 22, 0.9), V3(x, base + 11, -89), GOLD, Enum.Material.Metal)
	end
	local lamp = box(V3(1, 1, 1), V3(0, base + 24, -80), BLACK)
	lamp.Transparency = 1
	light(lamp, RGB(255, 200, 110), 44, 4)

	-- keys keep watch: a crown of them over the throne and a line down each side
	local keys: { Model } = {}
	local homes: { { Pos: Vector3, Seed: number, Look: Vector3 } } = {}
	local function key(offset: Vector3, scale: number, lookAt: Vector3)
		local k = JoeKeys.Get(scale, folder)
		table.insert(keys, k)
		table.insert(
			homes,
			{ Pos = at:PointToWorldSpace(offset), Seed = rng:NextNumber(0, 6), Look = lookAt }
		)
	end
	local crown = at:PointToWorldSpace(V3(0, 22, -88))
	for i = 1, 11 do
		local a = math.rad(-105 + (i - 1) * 21)
		key(V3(math.sin(a) * 13, 22 + math.cos(a) * 11, -88), 3, crown)
	end
	for i = 0, 4 do
		for _, x in { -11, 11 } do
			local z = -20 - i * 12
			key(V3(x, 7, z), 2.4, at:PointToWorldSpace(V3(x, -20, z)))
		end
	end
	local function place(t: number)
		for i, k in keys do
			local h = homes[i]
			local pos = h.Pos + V3(0, math.sin(t * 1.6 + h.Seed) * 0.45, 0)
			k:PivotTo(CFrame.lookAt(pos, h.Look))
		end
	end
	place(0)
	return { Floor = at, Keys = keys, Step = place }
end

-- ───────────── the ship and Jupiter ─────────────
-- Jupiter as a stack of thin coloured discs (no mesh memory needed), with the Great Red Spot laid on its face
local function jupiter(folder: Instance, centre: Vector3, diameter: number, toward: Vector3)
	local bands = {
		RGB(120, 86, 62),
		RGB(206, 178, 140),
		RGB(236, 218, 188),
		RGB(170, 108, 72),
		RGB(224, 200, 168),
		RGB(146, 92, 62),
		RGB(240, 226, 204),
		RGB(188, 140, 100),
	}
	local R = diameter / 2
	local N = 90
	local h = diameter / N
	for i = 1, N do
		local y = -R + h * (i - 0.5)
		local d = 2 * math.sqrt(R * R - y * y)
		local x = (y / R + math.noise(i * 0.31, 0.5) * 0.12 + 1) * 8.5
		local k = math.floor(x)
		local color = bands[k % #bands + 1]:Lerp(
			bands[(k + 1) % #bands + 1],
			math.clamp((x - k - 0.5) * 2, 0, 1)
		)
		part(
			folder,
			V3(h * 1.05, d, d),
			CFrame.new(centre + V3(0, y, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			color,
			nil,
			Enum.PartType.Cylinder
		)
	end
	local dir = (CFrame.lookAt(Vector3.zero, toward) * CFrame.Angles(
		math.rad(-20),
		math.rad(-16),
		0
	)).LookVector
	for i, spot in
		{
			{ 150, 84, RGB(196, 104, 70) },
			{ 116, 62, RGB(170, 52, 32) },
			{ 60, 30, RGB(126, 34, 24) },
		}
	do
		local p = part(
			folder,
			V3(spot[1], spot[2], 16),
			CFrame.lookAt(centre + dir * (R - 5 + i * 2.5), centre + dir * R * 2),
			spot[3]
		)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
end

export type Sky = { Eye: Vector3, Ship: Vector3, Planet: Vector3, Step: (number, number) -> () }

-- A private night sky around `at` (the viewer's feet).
function JoeSets.Sky(parent: Instance, at: CFrame): Sky
	-- built full size inside one model, then shrunk toward the viewer so it all stays within render range
	local SCALE = 0.4
	local folder = Instance.new("Model")
	folder.Name = "Sky"
	folder.Parent = parent
	local R = 1000
	for _, face in
		{
			{ V3(R, 0, 0), V3(2, 2048, 2048) },
			{ V3(-R, 0, 0), V3(2, 2048, 2048) },
			{ V3(0, R, 0), V3(2048, 2, 2048) },
			{ V3(0, 0, R), V3(2048, 2048, 2) },
			{ V3(0, 0, -R), V3(2048, 2048, 2) },
		}
	do
		part(folder, face[2], at * CFrame.new(face[1]), RGB(12, 6, 18))
	end
	part(folder, V3(300, 1, 300), at * CFrame.new(0, -0.5, 0), RGB(16, 10, 18), Enum.Material.Slate)
	for _ = 1, 140 do
		local dir = V3(rng:NextNumber(-1, 1), rng:NextNumber(0.1, 1), rng:NextNumber(-1, -0.2)).Unit
		part(
			folder,
			Vector3.one * rng:NextNumber(0.8, 2.2),
			CFrame.new(at.Position + dir * 900),
			RGB(235, 235, 255),
			Enum.Material.Neon
		)
	end
	local planet = at:PointToWorldSpace(V3(280, 540, -720))
	jupiter(folder, planet, 560, (at.Position - planet).Unit)
	-- a long space craft crossing overhead: pointed bow, bridge tower, swept wings and three engines
	local ship = Instance.new("Model")
	ship.Name = "Ship"
	ship.Parent = folder
	local centre = at
		* CFrame.new(-55, 125, -240)
		* CFrame.Angles(0, math.rad(-122), 0)
		* CFrame.Angles(math.rad(7), 0, math.rad(-12))
	local HULL, TRIM, DARK = RGB(128, 134, 150), RGB(82, 86, 100), RGB(34, 36, 46)
	local ENGINE = RGB(110, 200, 255)
	local function hull(
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		return part(ship, size, centre * offset, color, material or Enum.Material.Metal, shape)
	end
	hull(V3(52, 26, 190), CFrame.new(0, 0, 0), HULL)
	hull(V3(52, 13, 110), CFrame.new(0, 6.5, -150), HULL, nil, Enum.PartType.Wedge)
	hull(
		V3(52, 13, 110),
		CFrame.new(0, -6.5, -150) * CFrame.Angles(0, 0, math.pi),
		TRIM,
		nil,
		Enum.PartType.Wedge
	)
	hull(V3(30, 8, 170), CFrame.new(0, 17, 0), TRIM)
	hull(V3(26, 18, 40), CFrame.new(0, 30, 45), HULL)
	hull(V3(40, 7, 24), CFrame.new(0, 42, 45), TRIM)
	hull(V3(34, 2.4, 1), CFrame.new(0, 42, 32.6), ENGINE, Enum.Material.Neon)
	hull(V3(2, 26, 2), CFrame.new(10, 58, 52), DARK)
	hull(V3(24, 7, 150), CFrame.new(0, -16, 5), DARK)
	hull(V3(8, 1, 90), CFrame.new(0, -19.8, 0), CRIMSON, Enum.Material.Neon)
	for _, side in { -1, 1 } do
		hull(V3(100, 5, 52), CFrame.new(side * 68, -4, 52) * CFrame.Angles(0, -side * 0.5, 0), TRIM)
		hull(V3(14, 14, 90), CFrame.new(side * 112, -4, 78), HULL)
		hull(V3(4, 4, 60), CFrame.new(side * 112, -4, 5), DARK)
		hull(V3(8, 8, 2), CFrame.new(side * 112, -4, 124), ENGINE, Enum.Material.Neon)
		hull(V3(12, 16, 120), CFrame.new(side * 31, -2, 20), TRIM)
		for i = 0, 15 do
			hull(
				V3(0.8, 2, 4),
				CFrame.new(side * 37.3, 1, -34 + i * 7),
				RGB(255, 220, 150),
				Enum.Material.Neon
			)
		end
		for i = 0, 4 do
			hull(V3(0.8, 22, 1.2), CFrame.new(side * 26.2, 0, -80 + i * 36), DARK)
		end
	end
	for _, x in { -18, 0, 18 } do
		local turn = CFrame.Angles(0, math.pi / 2, 0)
		hull(V3(26, 18, 18), CFrame.new(x, 0, 106) * turn, DARK, nil, Enum.PartType.Cylinder)
		hull(
			V3(2, 14, 14),
			CFrame.new(x, 0, 120) * turn,
			ENGINE,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		local plume = hull(
			V3(46, 9, 9),
			CFrame.new(x, 0, 144) * turn,
			ENGINE,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		plume.Transparency = 0.6
	end

	local clouds: { Part } = {}
	for _ = 1, 22 do
		local p = part(
			folder,
			V3(rng:NextNumber(90, 240), rng:NextNumber(5, 14), rng:NextNumber(30, 80)),
			at
				* CFrame.new(
					rng:NextNumber(-420, 420),
					rng:NextNumber(70, 300),
					rng:NextNumber(-520, -300)
				),
			RGB(26, 14, 32)
		)
		p.Shape = Enum.PartType.Block
		p.Transparency = 0.55
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		table.insert(clouds, p)
	end
	folder.WorldPivot = at
	folder:ScaleTo(SCALE)
	local function shrink(point: Vector3): Vector3
		return at.Position + (point - at.Position) * SCALE
	end
	local nextFlash = 0.4
	return {
		Eye = at.Position,
		Ship = shrink(centre.Position),
		Planet = shrink(planet),
		Step = function(t: number, dt: number)
			for i, c in clouds do
				c.CFrame += V3(dt * (3 + i % 5) * SCALE, 0, 0)
			end
			if t >= nextFlash then
				nextFlash = t + rng:NextNumber(0.5, 1.2)
				local from = centre.Position
					+ V3(rng:NextNumber(-90, 90), -10, rng:NextNumber(-20, 20))
				JoeSets.Bolt(
					folder,
					shrink(from),
					shrink(from + V3(rng:NextNumber(-60, 60), -rng:NextNumber(50, 110), 0)),
					0.6,
					0.14
				)
			end
		end,
	}
end

-- ───────────── the summoning circle ─────────────
export type Circle = { Centre: Vector3, Step: (number, number) -> () }

function JoeSets.Circle(folder: Instance, at: CFrame, radius: number): Circle
	local rings = {}
	for i, def in
		{
			{ 1.0, 1.4, 1, CRIMSON },
			{ 0.86, 0.5, -1.6, GOLD },
			{ 0.62, 0.9, 2.2, CRIMSON },
			{ 0.36, 0.6, -3, CRIMSON },
		}
	do
		rings[i] = {
			Bars = ring(
				folder,
				at,
				radius * (def[1] :: number),
				def[2] :: number,
				48,
				def[4] :: Color3
			),
			Spin = def[3] :: number,
		}
	end
	-- two turning triangles, glyph strokes and key marks
	local flat: { { Part: Part, At: CFrame, Spin: number } } = {}
	local function mark(size: Vector3, offset: CFrame, color: Color3, spin: number)
		table.insert(flat, {
			Part = part(folder, size, at * offset, color, Enum.Material.Neon),
			At = offset,
			Spin = spin,
		})
	end
	for t = 0, 1 do
		for i = 0, 2 do
			local a = i * math.pi * 2 / 3 + t * math.pi / 3
			mark(
				V3(radius * 0.86 * 1.732, 0.3, 0.6),
				CFrame.Angles(0, a, 0) * CFrame.new(0, 0, radius * 0.43),
				DEEP_RED,
				0.5
			)
		end
	end
	for i = 1, 24 do
		local base = CFrame.Angles(0, i / 24 * math.pi * 2, 0) * CFrame.new(0, 0, radius * 0.74)
		mark(
			V3(0.35, 0.3, rng:NextNumber(2, 4)),
			base * CFrame.Angles(0, rng:NextNumber(-1, 1), 0),
			CRIMSON,
			-0.8
		)
		mark(
			V3(rng:NextNumber(1, 2.4), 0.3, 0.35),
			base * CFrame.new(0, 0, rng:NextNumber(-1, 1)),
			CRIMSON,
			-0.8
		)
	end
	for i = 1, 8 do
		local base = CFrame.Angles(0, i / 8 * math.pi * 2, 0) * CFrame.new(0, 0, radius * 0.94)
		mark(V3(0.5, 0.35, 4.4), base, GOLD, 1)
		mark(V3(2, 0.35, 0.6), base * CFrame.new(1, 0, 1.2), GOLD, 1)
		mark(V3(1.4, 0.35, 0.6), base * CFrame.new(0.7, 0, 0), GOLD, 1)
	end
	local nextArc = 0
	return {
		Centre = at.Position,
		Step = function(t: number, grow: number)
			local g = math.clamp(grow, 0, 1)
			local function place(p: Part, offset: CFrame, spin: number)
				local turned = CFrame.Angles(0, t * spin * 0.35, 0) * offset
				p.CFrame = at * (turned.Rotation + turned.Position * (0.25 + 0.75 * g))
				p.Transparency = 1 - g
			end
			for _, r in rings do
				for _, bar in r.Bars do
					place(bar.Part, bar.At, r.Spin)
				end
			end
			for _, m in flat do
				place(m.Part, m.At, m.Spin)
			end
			if g > 0.6 and t >= nextArc then
				nextArc = t + 0.12
				local a, b = rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28)
				JoeSets.Bolt(
					folder,
					at:PointToWorldSpace(V3(math.cos(a), 0, math.sin(a)) * radius),
					at:PointToWorldSpace(V3(math.cos(b), -0.05, math.sin(b)) * radius),
					0.45,
					0.1
				)
			end
		end,
	}
end

-- ───────────── the pyramid ─────────────
export type Pyramid = { Top: Vector3, Build: (number) -> () }

function JoeSets.Pyramid(folder: Instance, at: CFrame, base: number, height: number): Pyramid
	local LAYERS = 10
	local blocks: { { Part: Part, Home: CFrame, Order: number } } = {}
	local seams: { { Part: Part, Order: number } } = {}
	local h = height / LAYERS
	for i = 0, LAYERS - 1 do
		local width = base * (1 - i / (LAYERS + 1.2))
		local y = h * i + h / 2
		local n = math.max(2, 5 - math.floor(i / 2.5))
		local w = width / n
		for x = 0, n - 1 do
			for z = 0, n - 1 do
				if x > 0 and x < n - 1 and z > 0 and z < n - 1 then
					continue
				end
				local home = at
					* CFrame.new(-width / 2 + w * (x + 0.5), y, -width / 2 + w * (z + 0.5))
				local p = part(
					folder,
					V3(w - 0.18, h - 0.12, w - 0.18),
					home,
					STONE:Lerp(BLACK, rng:NextNumber(0, 0.5)),
					Enum.Material.Slate
				)
				table.insert(
					blocks,
					{ Part = p, Home = home, Order = (i + rng:NextNumber(0, 1)) / LAYERS }
				)
			end
		end
		local seam = part(
			folder,
			V3(width - 0.9, 0.16, width - 0.9),
			at * CFrame.new(0, h * (i + 1) - 0.06, 0),
			CRIMSON,
			Enum.Material.Neon
		)
		table.insert(seams, { Part = seam, Order = (i + 1) / LAYERS })
		part(folder, V3(width - 1.2, h - 0.2, width - 1.2), at * CFrame.new(0, y, 0), BLACK).Name =
			"Core"
	end
	local cores: { BasePart } = {}
	for _, child in folder:GetChildren() do
		if child.Name == "Core" then
			table.insert(cores, child :: BasePart)
		end
	end
	return {
		Top = at:PointToWorldSpace(V3(0, height, 0)),
		Build = function(u: number)
			for _, b in blocks do
				local k = math.clamp((u - b.Order * 0.8) / 0.22, 0, 1)
				local ease = 1 - (1 - k) ^ 3
				b.Part.Transparency = if k <= 0 then 1 else 0
				b.Part.CFrame = b.Home
					* CFrame.new(0, -(1 - ease) * (b.Home.Position.Y - at.Position.Y + 3), 0)
					* CFrame.Angles(0, (1 - ease) * 1.2, 0)
			end
			for i, c in cores do
				c.Transparency = if u > i / LAYERS then 0 else 1
			end
			for _, s in seams do
				s.Part.Transparency = if u > s.Order then 0.1 else 1
			end
		end,
	}
end

function JoeSets.Shockwave(folder: Instance, at: Vector3, radius: number)
	for i, color in { CRIMSON, GOLD, BLACK } do
		local p = part(
			folder,
			V3(0.4, 4, 4),
			CFrame.new(at + V3(0, 0.3 + i * 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			color,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		p.Transparency = 0.35
		TweenService:Create(
			p,
			TweenInfo.new(0.45 + i * 0.18, Enum.EasingStyle.Quad),
			{ Size = V3(0.2, radius * 2, radius * 2), Transparency = 1 }
		):Play()
		Debris:AddItem(p, 1.2)
	end
	for i = 1, 14 do
		local a = i / 14 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local dir = V3(math.cos(a), 0, math.sin(a))
		local length = rng:NextNumber(radius * 0.25, radius * 0.6)
		local crack = part(
			folder,
			V3(0.45, 0.1, length),
			CFrame.lookAt(at + dir * (length / 2 + 1.5) + V3(0, 0.1, 0), at + dir * radius),
			CRIMSON,
			Enum.Material.Neon
		)
		TweenService:Create(
			crack,
			TweenInfo.new(2.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Transparency = 1 }
		):Play()
		Debris:AddItem(crack, 2.5)
		local rock = part(
			folder,
			Vector3.one * rng:NextNumber(0.7, 1.8),
			CFrame.new(at + dir * 3),
			STONE,
			Enum.Material.Slate
		)
		TweenService:Create(rock, TweenInfo.new(0.7), {
			CFrame = CFrame.new(at + dir * rng:NextNumber(8, 16) + V3(0, rng:NextNumber(0, 2), 0))
				* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0),
			Transparency = 1,
		}):Play()
		Debris:AddItem(rock, 0.8)
	end
end

-- ───────────── the friend ─────────────
local friendTemplate: Model? = nil
local fetching = false

-- Fetches one friend's avatar ahead of time. Never yields the caller; failure just leaves the stand-in.
function JoeSets.PrefetchFriend()
	if friendTemplate or fetching then
		return
	end
	fetching = true
	task.spawn(function()
		pcall(function()
			local pages = Players:GetFriendsAsync(Players.LocalPlayer.UserId)
			local ids = {}
			for _, entry in pages:GetCurrentPage() do
				table.insert(ids, (entry :: any).Id)
			end
			for _ = 1, math.min(3, #ids) do
				local id = table.remove(ids, rng:NextInteger(1, #ids)) :: number
				local ok, model = pcall(function()
					local description = Players:GetHumanoidDescriptionFromUserIdAsync(id)
					return Players:CreateHumanoidModelFromDescriptionAsync(
						description,
						Enum.HumanoidRigType.R15
					)
				end)
				if ok and model then
					friendTemplate = model
					break
				end
			end
		end)
		if not friendTemplate then
			pcall(function()
				local description = Instance.new("HumanoidDescription")
				local skin = RGB(190, 140, 100)
				description.HeadColor, description.LeftArmColor, description.RightArmColor =
					skin, skin, skin
				description.TorsoColor = RGB(40, 40, 60)
				description.LeftLegColor, description.RightLegColor =
					RGB(20, 20, 26), RGB(20, 20, 26)
				friendTemplate = Players:CreateHumanoidModelFromDescriptionAsync(
					description,
					Enum.HumanoidRigType.R15
				)
			end)
		end
		fetching = false
	end)
end

export type Friend = { Model: Model, Pose: (string, number) -> () }

function JoeSets.Friend(folder: Instance, at: CFrame): Friend?
	if not friendTemplate then
		return nil
	end
	local model = friendTemplate:Clone()
	-- lihfolk-ignore: findfirstchild-chain (nil-checked before use)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		model:Destroy()
		return nil
	end
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	root.Anchored = true
	model:PivotTo(at * CFrame.new(0, hum.HipHeight + root.Size.Y / 2, 0))
	model.Parent = folder
	local joints: { [string]: any } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") or d:IsA("AnimationConstraint") then
			joints[d.Name] = d
		end
	end
	local function turn(name: string, rotation: CFrame)
		local j = joints[name]
		if j then
			j.Transform = rotation
		end
	end
	return {
		Model = model,
		-- "present": sweeps an arm at the throne. "lookup": freezes and cranes his neck at the sky.
		Pose = function(kind: string, t: number)
			if kind == "present" then
				local wave = math.sin(t * 3.2)
				turn(
					"RightShoulder",
					CFrame.Angles(math.rad(70 + wave * 12), math.rad(-35 - wave * 10), math.rad(35))
				)
				turn("RightElbow", CFrame.Angles(math.rad(20), 0, 0))
				turn("LeftShoulder", CFrame.Angles(math.rad(25), 0, math.rad(-35)))
				turn("LeftElbow", CFrame.Angles(math.rad(60), 0, 0))
				turn("Neck", CFrame.Angles(math.rad(wave * 5), math.rad(wave * 8), math.rad(8)))
				turn("Waist", CFrame.Angles(math.rad(-6), math.rad(wave * 6), 0))
			else
				local u = math.clamp(t, 0, 1)
				turn("Neck", CFrame.Angles(math.rad(42 * u), 0, 0))
				turn("Waist", CFrame.Angles(math.rad(12 * u), 0, 0))
				turn("RightShoulder", CFrame.Angles(math.rad(8), 0, math.rad(14 * u)))
				turn("LeftShoulder", CFrame.Angles(math.rad(8), 0, math.rad(-14 * u)))
				turn("RightElbow", CFrame.identity)
				turn("LeftElbow", CFrame.identity)
			end
		end,
	}
end

return JoeSets
