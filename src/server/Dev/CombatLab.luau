--!strict
-- Combat Lab: a plain enclosed test room (NOT the final map). Studio-only; never built in live servers.
-- Floor 180x180, walls 60 tall, grid markings, distance markers, breakable wall + props, dummy stations.
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local CombatService = require("../Combat/CombatService")
local Dummies = require("../Combat/Dummies")

local FLOOR = 180
local HALF = FLOOR / 2
local WALL_H = 60

local Lab = {}
local root: Folder? = nil
local props: Folder? = nil

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function label(adornee: BasePart, text: string, offsetY: number)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(90, 26)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 90
	bb.Adornee = adornee
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = Color3.fromRGB(235, 235, 240)
	t.TextStrokeTransparency = 0.4
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.Parent = bb
	bb.Parent = adornee
end

local function buildProps()
	if props then
		props:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "Props"
	f.Parent = root

	-- Breakable test wall (5 wide x 4 high of 4x4x2 blocks) at the east side.
	local wallColor = Color3.fromRGB(190, 160, 120)
	for x = 0, 4 do
		for y = 0, 3 do
			local b = part(
				"WallBlock",
				Vector3.new(4, 4, 2),
				CFrame.new(55 + x * 4, 2 + y * 4, -30),
				wallColor,
				f
			)
			CollectionService:AddTag(b, "Breakable")
		end
	end
	-- Destructible crates.
	for i = 0, 5 do
		local c = part(
			"Crate",
			Vector3.new(3, 3, 3),
			CFrame.new(-60 + i * 4, 1.5, -30),
			Color3.fromRGB(150, 110, 70),
			f
		)
		c.Material = Enum.Material.WoodPlanks
		CollectionService:AddTag(c, "Breakable")
	end
	props = f
end

local function buildDummies()
	Dummies.Init(root :: Folder)
	local face = CFrame.Angles(0, math.pi, 0) -- dummies look toward the spawn (+Z)
	Dummies.Add("Stationary", CFrame.new(-30, 4, 15) * face, "Stationary Dummy")
	Dummies.Add("Blocker", CFrame.new(-10, 4, 15) * face, "Blocking Dummy")
	Dummies.Add(
		"Mover",
		CFrame.new(10, 4, 15) * face,
		"Moving Dummy",
		{ Vector3.new(0, 4, 15), Vector3.new(30, 4, 15) }
	)
	Dummies.Add("Counter", CFrame.new(30, 4, 15) * face, "Counter Dummy")
	-- Multi-target ring
	for i = 1, 5 do
		local a = (i / 5) * math.pi * 2
		local pos = Vector3.new(math.cos(a) * 10, 4, -40 + math.sin(a) * 10)
		Dummies.Add("Target", CFrame.new(pos), "Target " .. i)
	end
end

function Lab.Build()
	if Workspace:FindFirstChild("CombatLab") then
		Workspace.CombatLab:Destroy()
	end
	local r = Instance.new("Folder")
	r.Name = "CombatLab"
	r.Parent = Workspace
	root = r

	local gray = Color3.fromRGB(120, 122, 128)
	part("Floor", Vector3.new(FLOOR, 2, FLOOR), CFrame.new(0, -1, 0), gray, r)
	local wallColor = Color3.fromRGB(205, 208, 214)
	local t = 2
	part(
		"WallN",
		Vector3.new(FLOOR + t * 2, WALL_H, t),
		CFrame.new(0, WALL_H / 2, -HALF - t / 2),
		wallColor,
		r
	)
	part(
		"WallS",
		Vector3.new(FLOOR + t * 2, WALL_H, t),
		CFrame.new(0, WALL_H / 2, HALF + t / 2),
		wallColor,
		r
	)
	part(
		"WallE",
		Vector3.new(t, WALL_H, FLOOR),
		CFrame.new(HALF + t / 2, WALL_H / 2, 0),
		wallColor,
		r
	)
	part(
		"WallW",
		Vector3.new(t, WALL_H, FLOOR),
		CFrame.new(-HALF - t / 2, WALL_H / 2, 0),
		wallColor,
		r
	)
	local ceiling = part(
		"Ceiling",
		Vector3.new(FLOOR + t * 2, 1, FLOOR + t * 2),
		CFrame.new(0, WALL_H + 0.5, 0),
		wallColor,
		r
	)
	ceiling.Transparency = 0.85
	-- Corner pillars make corners obvious.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(
				"Corner",
				Vector3.new(3, WALL_H, 3),
				CFrame.new(sx * (HALF - 1), WALL_H / 2, sz * (HALF - 1)),
				Color3.fromRGB(240, 120, 60),
				r
			)
		end
	end

	-- Grid lines every 20 studs.
	local grid = Instance.new("Folder")
	grid.Name = "Grid"
	grid.Parent = r
	local lineColor = Color3.fromRGB(80, 82, 90)
	for i = -4, 4 do
		local o = i * 20
		local a =
			part("GridX", Vector3.new(FLOOR, 0.05, 0.3), CFrame.new(0, 0.03, o), lineColor, grid)
		local b =
			part("GridZ", Vector3.new(0.3, 0.05, FLOOR), CFrame.new(o, 0.03, 0), lineColor, grid)
		for _, g in { a, b } do
			g.CanCollide = false
			g.CanQuery = false
			g.CanTouch = false
		end
	end

	-- Distance markers along the spawn axis (Z), every 20 studs.
	for i = 1, 8 do
		local z = 70 - i * 20
		local m = part(
			"Marker",
			Vector3.new(1, 5, 1),
			CFrame.new(HALF - 6, 2.5, z),
			Color3.fromRGB(255, 220, 90),
			r
		)
		m.CanCollide = false
		m.CanQuery = false
		label(m, `{i * 20} studs`, 4)
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LabSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, 0.5, 60)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 0.6
	spawn.Color = Color3.fromRGB(90, 200, 120)
	spawn.Parent = r

	-- Lighting: bright, flat, cheap.
	Lighting.ClockTime = 14
	Lighting.Brightness = 2
	Lighting.Ambient = Color3.fromRGB(150, 150, 155)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 155)
	Lighting.GlobalShadows = false

	buildProps()
	buildDummies()
end

-- Rebuild breakables + respawn dummies.
function Lab.Reset()
	buildProps()
	Dummies.RespawnAll()
end

-- Breakables react to strong hits (finishers/abilities) through CombatService.BoxImpact.
CombatService.OnBoxImpact = function(
	cf: CFrame,
	size: Vector3,
	direction: Vector3,
	strength: number
)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list = CollectionService:GetTagged("Breakable")
	if #list == 0 then
		return
	end
	params.FilterDescendantsInstances = list
	for _, p in Workspace:GetPartBoundsInBox(cf, size, params) do
		if p:IsA("BasePart") and p.Anchored then
			p.Anchored = false
			p.AssemblyLinearVelocity = direction * (30 + 40 * strength) + Vector3.new(0, 18, 0)
			p.AssemblyAngularVelocity =
				Vector3.new(math.random() * 8, math.random() * 8, math.random() * 8)
			CollectionService:RemoveTag(p, "Breakable")
			Debris:AddItem(p, 6)
		end
	end
end

return Lab
