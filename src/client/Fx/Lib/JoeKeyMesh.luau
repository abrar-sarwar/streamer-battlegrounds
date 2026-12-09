--!strict
-- Joe's key, sculpted in code (EditableMesh) so it needs no uploaded asset: a brass head with a three-dimensional
-- face, a loop with a hole, and a toothed shaft. Same shape as assets/blender/joe_key.py.
-- Shapes are written as (x right, y depth with the face toward -y, z up) and mapped to key space, where the tip
-- points along -Z and the face looks along +Y.
-- NOTE: a published game needs "Allow Mesh and Image APIs" turned on; without it the caller falls back to a plain key.
local AssetService = game:GetService("AssetService")

local HEAD_W, HEAD_H = 1.0, 1.08
local FACE = 1.2
local UNIT = 0.55 -- studs per sculpt unit
local MIDDLE = 0.9 -- lifts the sculpt so the pivot sits mid-key

local GOLD = Color3.fromRGB(214, 164, 62)
local LIP = Color3.fromRGB(176, 116, 48)
local SHADE = Color3.fromRGB(112, 74, 24)
local VOID = Color3.fromRGB(14, 6, 4)

export type Piece = { Name: string, Part: MeshPart, Offset: Vector3 }

local function toKey(v: Vector3): Vector3
	return Vector3.new(-v.X, -v.Y, v.Z + MIDDLE) * UNIT
end

-- ───────────── mesh writing ─────────────
type Sheet = { Mesh: EditableMesh, Min: Vector3, Max: Vector3 }

local function sheet(): Sheet
	local mesh = AssetService:CreateEditableMesh()
	assert(mesh, "no editable mesh memory left")
	return {
		Mesh = mesh,
		Min = Vector3.one * math.huge,
		Max = -Vector3.one * math.huge,
	}
end

local function vertex(s: Sheet, v: Vector3): (number, Vector3)
	local p = toKey(v)
	s.Min, s.Max = s.Min:Min(p), s.Max:Max(p)
	return s.Mesh:AddVertex(p), p
end

type V = { Id: number, At: Vector3 }
local function add(s: Sheet, v: Vector3): V
	local id = vertex(s, v)
	return { Id = id, At = v }
end

-- `out` says which way the triangle should face, so the winding never has to be worked out by hand
local function tri(s: Sheet, a: V, b: V, c: V, out: Vector3)
	local n = (b.At - a.At):Cross(c.At - a.At)
	if n.Magnitude < 1e-9 then
		return
	end
	if n:Dot(out) < 0 then
		b, c = c, b
	end
	s.Mesh:AddTriangle(a.Id, b.Id, c.Id)
end

-- ───────────── the face ─────────────
local function bump(
	x: number,
	z: number,
	cx: number,
	cz: number,
	sx: number,
	sz: number,
	h: number
): number
	return h * math.exp(-(((x - cx) / sx) ^ 2 + ((z - cz) / sz) ^ 2))
end

local function faceDepth(x: number, z: number): number
	local r2 = (x / HEAD_W) ^ 2 + (z / HEAD_H) ^ 2
	local d = 0.1 + 0.2 * math.max(0, 1 - r2) ^ 0.5
	local fx, fz = x / FACE, z / FACE
	for _, s in { -1, 1 } do
		d += bump(fx, fz, s * 0.34, 0.36, 0.27, 0.085, 0.085) -- brow ridge
		d += bump(fx, fz, s * 0.34, 0.17, 0.2, 0.12, -0.085) -- eye socket
		d += bump(fx, fz, s * 0.34, 0.16, 0.13, 0.075, 0.075) -- eyeball
		d += bump(fx, fz, s * 0.35, 0.0, 0.15, 0.045, 0.035) -- bag under the eye
		d += bump(fx, fz, s * 0.52, -0.12, 0.24, 0.2, 0.06) -- cheek
		d += bump(fx, fz, s * 0.155, -0.15, 0.085, 0.07, 0.11) -- nostril wing
		d += bump(fx, fz, s * 0.3, -0.34, 0.07, 0.17, -0.035) -- laugh line
	end
	d += bump(fx, fz, 0, 0.14, 0.085, 0.2, 0.075) -- nose bridge
	d += bump(fx, fz, 0, -0.1, 0.14, 0.1, 0.18) -- nose tip
	d += bump(fx, fz, 0, -0.43, 0.34, 0.14, 0.05) -- muzzle
	d += bump(fx, fz, 0, -0.74, 0.26, 0.12, 0.085) -- chin
	d += 0.006 * math.sin(fx * 13 + fz * 7) * math.sin(fz * 17 - fx * 5) -- worn, not machined
	d += 0.05 * math.exp(-(((math.sqrt(r2) - 0.92) / 0.045) ^ 2)) -- raised rim
	return d
end

local function head(s: Sheet)
	local RINGS, SEGS = 30, 64
	local function disc(front: boolean): { V }
		local sign = if front then -1 else 1
		local centre = add(s, Vector3.new(0, sign * (if front then faceDepth(0, 0) else 0.24), 0))
		local out = Vector3.new(0, sign, 0)
		local last: { V } = {}
		for i = 1, RINGS do
			local r = i / RINGS
			local row: { V } = {}
			for j = 1, SEGS do
				local a = j / SEGS * math.pi * 2
				local x, z = math.cos(a) * r * HEAD_W, math.sin(a) * r * HEAD_H
				local depth = if front
					then faceDepth(x, z)
					else 0.1 + 0.14 * math.max(0, 1 - r * r) ^ 0.5
				if i == RINGS then
					depth = 0.09
				end
				row[j] = add(s, Vector3.new(x, sign * depth, z))
			end
			for j = 1, SEGS do
				local n = j % SEGS + 1
				if i == 1 then
					tri(s, centre, row[j], row[n], out)
				else
					tri(s, last[j], row[j], row[n], out)
					tri(s, last[j], row[n], last[n], out)
				end
			end
			last = row
		end
		return last
	end
	local f, b = disc(true), disc(false)
	for j = 1, SEGS do
		local n = j % SEGS + 1
		local out = Vector3.new(f[j].At.X, 0, f[j].At.Z)
		tri(s, f[j], b[j], b[n], out)
		tri(s, f[j], b[n], f[n], out)
	end
end

local function tube(s: Sheet, points: { Vector3 }, radius: (number) -> number, sides: number)
	local n = #points
	local last: { V } = {}
	local lastCentre = points[1]
	for i, p in points do
		local t = (points[math.min(i + 1, n)] - points[math.max(i - 1, 1)]).Unit
		local side = t:Cross(Vector3.yAxis).Unit
		local up = side:Cross(t).Unit
		local r = radius((i - 1) / (n - 1))
		local row: { V } = {}
		for j = 1, sides do
			local a = j / sides * math.pi * 2
			row[j] = add(s, p + side * math.cos(a) * r + up * math.sin(a) * r)
		end
		if i > 1 then
			local mid = (p + lastCentre) / 2
			for j = 1, sides do
				local m = j % sides + 1
				tri(s, last[j], last[m], row[m], (last[j].At + row[m].At) / 2 - mid)
				tri(s, last[j], row[m], row[j], (last[j].At + row[m].At) / 2 - mid)
			end
		end
		if i == 1 or i == n then
			for j = 2, sides - 1 do
				tri(s, row[1], row[j], row[j + 1], if i == 1 then -t else t)
			end
		end
		last, lastCentre = row, p
	end
end

-- a curve lying on the face (lips, brows, lids)
local function onFace(
	s: Sheet,
	x0: number,
	x1: number,
	height: (number) -> number,
	radius: (number) -> number,
	lift: number
)
	local points = {}
	for i = 0, 16 do
		local u = i / 16
		local x, z = (x0 + (x1 - x0) * u) * FACE, height(u) * FACE
		points[i + 1] = Vector3.new(x, -(faceDepth(x, z) + lift), z)
	end
	tube(s, points, function(u)
		return radius(u) * FACE
	end, 8)
end

local PROFILE: { { number } } = {
	{ -0.27, -0.92 },
	{ 0.25, -0.92 },
	{ 0.25, -1.22 },
	{ 0.34, -1.32 },
	{ 0.2, -1.45 },
	{ 0.2, -1.62 },
	{ 0.43, -1.82 },
	{ 0.2, -1.98 },
	{ 0.2, -2.12 },
	{ 0.38, -2.3 },
	{ 0.18, -2.46 },
	{ 0.31, -2.64 },
	{ 0.15, -2.8 },
	{ 0.15, -2.98 },
	{ -0.04, -3.24 },
	{ -0.2, -2.98 },
	{ -0.2, -2.2 },
	{ -0.27, -2.08 },
	{ -0.27, -1.3 },
}

-- flat-shaded blade: every face gets its own vertices; the concave outline is ear-clipped
local function shaft(s: Sheet)
	local pts = {}
	for i, p in PROFILE do
		pts[i] = Vector2.new(p[1], p[2])
	end
	local area = 0
	for i, p in pts do
		local q = pts[i % #pts + 1]
		area += p.X * q.Y - q.X * p.Y
	end
	local turn = if area > 0 then 1 else -1
	local function cross(a: Vector2, b: Vector2, c: Vector2): number
		return ((b.X - a.X) * (c.Y - a.Y) - (b.Y - a.Y) * (c.X - a.X)) * turn
	end
	local left = {}
	for i = 1, #pts do
		left[i] = i
	end
	local ears: { { number } } = {}
	local guard = 0
	while #left > 3 and guard < 500 do
		guard += 1
		for k = 1, #left do
			local a, b, c = left[(k - 2) % #left + 1], left[k], left[k % #left + 1]
			if cross(pts[a], pts[b], pts[c]) <= 0 then
				continue
			end
			local blocked = false
			for _, j in left do
				local p = pts[j]
				if
					j ~= a
					and j ~= b
					and j ~= c
					and cross(pts[a], pts[b], p) >= 0
					and cross(pts[b], pts[c], p) >= 0
					and cross(pts[c], pts[a], p) >= 0
				then
					blocked = true
					break
				end
			end
			if not blocked then
				table.insert(ears, { a, b, c })
				table.remove(left, k)
				break
			end
		end
	end
	table.insert(ears, left)
	for _, depth in { -0.11, 0.11 } do
		local out = Vector3.new(0, depth, 0)
		for _, e in ears do
			local function at(i: number): V
				return add(s, Vector3.new(pts[i].X, depth, pts[i].Y))
			end
			tri(s, at(e[1]), at(e[2]), at(e[3]), out)
		end
	end
	for i, p in pts do
		local q = pts[i % #pts + 1]
		local out = Vector3.new((q.Y - p.Y) * turn, 0, -(q.X - p.X) * turn)
		local a = add(s, Vector3.new(p.X, -0.11, p.Y))
		local b = add(s, Vector3.new(q.X, -0.11, q.Y))
		local c = add(s, Vector3.new(q.X, 0.11, q.Y))
		local d = add(s, Vector3.new(p.X, 0.11, p.Y))
		tri(s, a, b, c, out)
		tri(s, a, c, d, out)
	end
end

local function loop(s: Sheet)
	local points = {}
	for i = 0, 28 do
		local a = i / 28 * math.pi * 2
		points[i + 1] = Vector3.new(math.sin(a) * 0.25, 0, HEAD_H + 0.13 + math.cos(a) * 0.23)
	end
	tube(s, points, function()
		return 0.095
	end, 10)
end

local JoeKeyMesh = {}

JoeKeyMesh.Unit = UNIT

local function piece(name: string, s: Sheet, color: Color3, material: Enum.Material): Piece
	-- centre the vertices on their own box, so the part's position is the piece's position (and scaling stays put)
	local offset = (s.Min + s.Max) / 2
	for _, id in s.Mesh:GetVertices() do
		s.Mesh:SetPosition(id, s.Mesh:GetPosition(id) - offset)
	end
	-- a resizable mesh reserves the largest possible size, so only a couple fit at once: keep an exact-size copy
	local fixed =
		AssetService:CreateEditableMeshAsync(Content.fromObject(s.Mesh), { FixedSize = true })
	s.Mesh:Destroy()
	local part = AssetService:CreateMeshPartAsync(Content.fromObject(fixed))
	part.Name = name
	part.Size = s.Max - s.Min
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.CFrame = CFrame.new(offset)
	return { Name = name, Part = part, Offset = offset }
end

local function sinPi(u: number, power: number): number
	return math.max(0, math.sin(u * math.pi)) ^ power
end

-- Builds the pieces once (yields). Errors if mesh APIs are unavailable.
function JoeKeyMesh.Build(): { Piece }
	local out: { Piece } = {}
	local body = sheet()
	head(body)
	loop(body)
	shaft(body)
	table.insert(out, piece("Body", body, GOLD, Enum.Material.Metal))
	local dark = sheet()
	for _, x in { -0.1, 0.07 } do
		for _, y in { -0.112, 0.112 } do
			tube(
				dark,
				{ Vector3.new(x, y, -1.05), Vector3.new(x, y, -2.0), Vector3.new(x, y, -2.85) },
				function(u)
					return 0.03 - 0.022 * math.max(0, u * 2 - 1)
				end,
				6
			)
		end
	end
	for _, side in { { -1, "L" }, { 1, "R" } } do
		local cx = (side[1] :: number) * 0.34
		local brow = sheet()
		onFace(brow, cx - 0.21, cx + 0.21, function(u)
			return 0.36 + 0.035 * math.sin(u * math.pi)
		end, function(u)
			return 0.012 + 0.026 * sinPi(u, 0.7)
		end, -0.004)
		table.insert(out, piece("Brow" .. (side[2] :: string), brow, SHADE, Enum.Material.Metal))
		local lid = sheet()
		onFace(lid, cx - 0.19, cx + 0.19, function(u)
			return 0.17 + 0.025 * math.sin(u * math.pi)
		end, function(u)
			return 0.014 + 0.07 * sinPi(u, 0.6)
		end, -0.008)
		onFace(dark, cx - 0.15, cx + 0.15, function(u)
			return 0.112 - 0.012 * math.sin(u * math.pi)
		end, function(u)
			return 0.004 + 0.016 * sinPi(u, 0.6)
		end, 0.002)
		table.insert(out, piece("Lid" .. (side[2] :: string), lid, GOLD, Enum.Material.Metal))
	end
	local upper = sheet()
	onFace(upper, -0.3, 0.3, function(u)
		return -0.385 + 0.045 * math.sin(u * math.pi) - 0.022 * math.exp(-(((u - 0.5) / 0.09) ^ 2))
	end, function(u)
		return 0.012 + 0.058 * sinPi(u, 0.7)
	end, 0.014)
	table.insert(out, piece("LipUpper", upper, LIP, Enum.Material.Metal))
	local lower = sheet()
	onFace(lower, -0.28, 0.28, function(u)
		return -0.435 - 0.075 * math.sin(u * math.pi)
	end, function(u)
		return 0.012 + 0.07 * sinPi(u, 0.7)
	end, 0.014)
	table.insert(out, piece("LipLower", lower, LIP, Enum.Material.Metal))
	local mouth = sheet()
	local cz = -0.43 * FACE
	local function skin(x: number, z: number, lift: number): V
		return add(mouth, Vector3.new(x, -(faceDepth(x, z) + lift), z))
	end
	local centre = skin(0, cz, 0.018)
	for i = 1, 24 do
		local a0, a1 = (i - 1) / 24 * math.pi * 2, i / 24 * math.pi * 2
		local function rim(a: number): V
			return skin(math.cos(a) * 0.22 * FACE, cz + math.sin(a) * 0.035 * FACE, 0.012)
		end
		tri(mouth, centre, rim(a0), rim(a1), -Vector3.yAxis)
	end
	table.insert(out, piece("Dark", dark, VOID, Enum.Material.SmoothPlastic))
	table.insert(out, piece("Mouth", mouth, VOID, Enum.Material.SmoothPlastic))
	return out
end

return JoeKeyMesh
