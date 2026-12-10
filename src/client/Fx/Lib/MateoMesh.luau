--!strict
-- Boss Mateo's head, jaw and suit torso, built with EditableMesh from the data assets/blender/mateo_boss.py writes
-- (no uploaded asset). NOTE: a published game needs "Allow Mesh and Image APIs"; without it the caller keeps the
-- plain server-built boss.
local AssetService = game:GetService("AssetService")

export type Piece = { Part: MeshPart, Size: Vector3, Offset: Vector3 }

local MateoMesh = {}

local cache: { [string]: Piece } = {}

local function numbers(text: string): { number }
	local out = {}
	for n in string.gmatch(text, "-?%d+") do
		table.insert(out, tonumber(n) :: number)
	end
	return out
end

local function build(name: string): Piece
	local data = require(script.Parent:WaitForChild("MateoMesh" .. name) :: ModuleScript) :: any
	local mesh = AssetService:CreateEditableMesh()
	assert(mesh, "no editable mesh memory left")

	local colorIds = {}
	for i, c in data.Palette do
		colorIds[i] = mesh:AddColor(Color3.fromRGB(c[1], c[2], c[3]), 1)
	end
	local verts, colours, tris = numbers(data.Verts), numbers(data.Colours), numbers(data.Tris)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	local positions = {}
	for i = 0, #verts // 3 - 1 do
		local p = Vector3.new(verts[i * 3 + 1], verts[i * 3 + 2], verts[i * 3 + 3]) / 1000
		positions[i + 1] = p
		low, high = low:Min(p), high:Max(p)
	end
	local offset = (low + high) / 2
	local ids = {}
	for i, p in positions do
		ids[i] = mesh:AddVertex(p - offset)
	end
	for i = 0, #tris // 3 - 1 do
		local a, b, c = tris[i * 3 + 1] + 1, tris[i * 3 + 2] + 1, tris[i * 3 + 3] + 1
		local face = mesh:AddTriangle(ids[a], ids[b], ids[c])
		mesh:SetFaceColors(
			face,
			{ colorIds[colours[a]], colorIds[colours[b]], colorIds[colours[c]] }
		)
		if i % 1500 == 1499 then
			task.wait()
		end
	end
	local fixed =
		AssetService:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	mesh:Destroy()
	local part = AssetService:CreateMeshPartAsync(Content.fromObject(fixed))
	part.Name = "Mateo" .. name
	part.Size = high - low
	part.Color = Color3.new(1, 1, 1)
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return { Part = part, Size = high - low, Offset = offset }
end

-- Returns a fresh copy scaled to `unit` studs per mesh unit, plus its offset from the mesh origin (yields on first use).
function MateoMesh.Get(name: "Head" | "Jaw" | "Torso", unit: number): (MeshPart, Vector3)
	local piece = cache[name]
	if not piece then
		piece = build(name)
		cache[name] = piece
	end
	local part = piece.Part:Clone()
	part.Size = piece.Size * unit
	return part, piece.Offset * unit
end

return MateoMesh
