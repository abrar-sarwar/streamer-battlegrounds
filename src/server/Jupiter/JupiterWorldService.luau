--!strict
-- Jupiter world. PHASE 1 PLACEHOLDER: a landing platform with a few towers so transitions and bounds can be tested.
-- The real five-region world replaces Build() in Phase 2; the interface (Build / Destroy / LandingCFrame / Origin)
-- stays. Everything lives under Workspace.JupiterWorld so cleanup is one Destroy.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Jupiter.JupiterEventConfig)

local JupiterWorldService = {}

local o = Config.World.Origin
JupiterWorldService.Origin = Vector3.new(o.X, o.Y, o.Z)

local folder: Folder? = nil

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	pos: Vector3,
	color: Color3,
	material: Enum.Material
)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = pos
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function JupiterWorldService.Build()
	JupiterWorldService.Destroy()
	local f = Instance.new("Folder")
	f.Name = Config.World.FolderName
	local origin = JupiterWorldService.Origin
	local rust = Color3.fromRGB(122, 52, 28)
	part(
		f,
		"PlaceholderGround",
		Vector3.new(600, 4, 600),
		origin - Vector3.new(0, 2, 0),
		rust,
		Enum.Material.Slate
	)
	part(
		f,
		"LandingPad",
		Vector3.new(70, 1, 70),
		origin + Vector3.new(0, 0.5, 0),
		Color3.fromRGB(40, 40, 46),
		Enum.Material.Metal
	)
	for i = 1, 4 do
		local a = math.rad(i * 90 + 45)
		local pos = origin + Vector3.new(math.cos(a) * 60, 25, math.sin(a) * 60)
		part(
			f,
			"PlaceholderTower" .. i,
			Vector3.new(8, 50, 8),
			pos,
			Color3.fromRGB(190, 150, 60),
			Enum.Material.Metal
		)
	end
	f.Parent = Workspace
	folder = f
end

function JupiterWorldService.Destroy()
	if folder then
		folder:Destroy()
		folder = nil
	end
	-- also clear a folder left by an earlier crashed run
	local stale = Workspace:FindFirstChild(Config.World.FolderName)
	if stale then
		stale:Destroy()
	end
end

-- Spawn spot for participant `index` (a ring around the pad centre so nobody spawns inside anybody).
function JupiterWorldService.LandingCFrame(index: number): CFrame
	local a = index * 2.4
	local r = 6 + (index % 5) * 3
	local pos = JupiterWorldService.Origin + Vector3.new(math.cos(a) * r, 5, math.sin(a) * r)
	return CFrame.lookAt(pos, JupiterWorldService.Origin + Vector3.new(0, 5, 0))
end

-- Lowest Y a participant may be at before the bounds check puts them back.
function JupiterWorldService.FloorY(): number
	return JupiterWorldService.Origin.Y - Config.Safety.BoundsFloorBelowOrigin
end

return JupiterWorldService
