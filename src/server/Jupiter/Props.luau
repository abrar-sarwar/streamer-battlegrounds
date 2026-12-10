--!strict
-- Procedural prop builders shared by the Jupiter world, the spaceship and the enemies. Everything is plain anchored
-- Parts (no unanchored physics). Decorative parts skip collision/queries/shadows to keep the world cheap.
local CollectionService = game:GetService("CollectionService")

local Props = {}

Props.GOLD = Color3.fromRGB(214, 168, 72)
Props.DARK_GOLD = Color3.fromRGB(122, 92, 34)
Props.BLACK = Color3.fromRGB(16, 15, 20)
Props.STONE = Color3.fromRGB(28, 26, 34)

function Props.part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	opts: {
		Shape: Enum.PartType?,
		Collide: boolean?,
		Transparency: number?,
		Neon: boolean?,
		Deco: boolean?,
	}?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = if opts and opts.Neon
		then Enum.Material.Neon
		else (material or Enum.Material.Slate)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts then
		if opts.Shape then
			p.Shape = opts.Shape
		end
		if opts.Transparency then
			p.Transparency = opts.Transparency
		end
		if opts.Collide == false or opts.Deco then
			p.CanCollide = false
		end
		if opts.Deco then
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
		end
	end
	p.Parent = parent
	return p
end

-- A golden key: ring bow, shaft, two teeth. Origin at the shaft's centre, pointing along +Y.
function Props.key(
	parent: Instance,
	name: string,
	cf: CFrame,
	scale: number,
	collide: boolean?,
	color: Color3?
): Model
	local m = Instance.new("Model")
	m.Name = name
	local gold = color or Props.GOLD
	local deco = collide ~= true
	local o = { Deco = deco }
	Props.part(m, "Shaft", Vector3.new(0.7, 8, 0.7) * scale, cf, gold, Enum.Material.Metal, o)
	local bow = Props.part(
		m,
		"Bow",
		Vector3.new(0.5, 3.4, 3.4) * scale,
		cf * CFrame.new(0, 5.2 * scale, 0) * CFrame.Angles(0, 0, math.rad(90)),
		gold,
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder, Deco = deco }
	)
	Props.part(
		m,
		"BowHole",
		Vector3.new(0.6, 1.6, 1.6) * scale,
		bow.CFrame,
		Color3.new(0, 0, 0),
		Enum.Material.SmoothPlastic,
		{ Shape = Enum.PartType.Cylinder, Deco = deco }
	)
	Props.part(
		m,
		"Tooth1",
		Vector3.new(1.6, 0.8, 0.6) * scale,
		cf * CFrame.new(1 * scale, -3.2 * scale, 0),
		gold,
		Enum.Material.Metal,
		o
	)
	Props.part(
		m,
		"Tooth2",
		Vector3.new(1.2, 0.8, 0.6) * scale,
		cf * CFrame.new(0.8 * scale, -2 * scale, 0),
		gold,
		Enum.Material.Metal,
		o
	)
	m:SetAttribute("KeyScale", scale)
	CollectionService:AddTag(m, "JupiterKey") -- clients dress these with Joe's key model (JupiterKeys.client)
	m.Parent = parent
	return m
end

-- Abandoned astronaut helmet: pale shell with a dark visor.
function Props.helmet(parent: Instance, cf: CFrame, scale: number): Model
	local m = Instance.new("Model")
	m.Name = "Helmet"
	local o = { Shape = Enum.PartType.Ball, Deco = true }
	Props.part(
		m,
		"Shell",
		Vector3.new(3, 3, 3) * scale,
		cf,
		Color3.fromRGB(190, 186, 176),
		Enum.Material.SmoothPlastic,
		o
	)
	Props.part(
		m,
		"Visor",
		Vector3.new(2.2, 1.6, 1.4) * scale,
		cf * CFrame.new(0, 0.1 * scale, -1.2 * scale),
		Color3.fromRGB(20, 14, 10),
		Enum.Material.Glass,
		{ Shape = Enum.PartType.Ball, Deco = true }
	)
	m.Parent = parent
	return m
end

function Props.crate(parent: Instance, cf: CFrame, size: Vector3): Part
	return Props.part(parent, "Crate", size, cf, Color3.fromRGB(88, 82, 70), Enum.Material.Metal)
end

-- Broken comm tower: leaning mast with a dish and a red beacon.
function Props.commTower(parent: Instance, base: Vector3, lean: number, height: number): Model
	local m = Instance.new("Model")
	m.Name = "CommTower"
	local cf = CFrame.new(base) * CFrame.Angles(0, 0, math.rad(lean))
	Props.part(
		m,
		"Mast",
		Vector3.new(3, height, 3),
		cf * CFrame.new(0, height / 2, 0),
		Color3.fromRGB(110, 106, 100),
		Enum.Material.Metal
	)
	local top = cf * CFrame.new(0, height, 0)
	Props.part(
		m,
		"Dish",
		Vector3.new(14, 2, 14),
		top * CFrame.Angles(math.rad(50), 0, 0),
		Color3.fromRGB(150, 146, 140),
		Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	local beacon = Props.part(
		m,
		"Beacon",
		Vector3.new(2, 2, 2),
		top * CFrame.new(0, 3, 0),
		Color3.fromRGB(255, 40, 30),
		nil,
		{ Shape = Enum.PartType.Ball, Neon = true, Deco = true }
	)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 50, 40)
	l.Range = 30
	l.Brightness = 2
	l.Parent = beacon
	m.Parent = parent
	return m
end

-- A glowing symbol (ring + cross) on the ground.
function Props.symbol(parent: Instance, pos: Vector3, radius: number): Model
	local m = Instance.new("Model")
	m.Name = "GlowSymbol"
	local flat = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	local o = { Shape = Enum.PartType.Cylinder, Neon = true, Deco = true }
	Props.part(m, "Ring", Vector3.new(0.3, radius * 2, radius * 2), flat, Props.GOLD, nil, o)
	Props.part(
		m,
		"Inner",
		Vector3.new(0.35, radius * 1.7, radius * 1.7),
		flat,
		Color3.fromRGB(14, 10, 8),
		Enum.Material.SmoothPlastic,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	Props.part(
		m,
		"BarA",
		Vector3.new(radius * 1.5, 0.3, 0.8),
		CFrame.new(pos + Vector3.new(0, 0.05, 0)),
		Props.GOLD,
		nil,
		{ Neon = true, Deco = true }
	)
	Props.part(
		m,
		"BarB",
		Vector3.new(0.8, 0.3, radius * 1.5),
		CFrame.new(pos + Vector3.new(0, 0.05, 0)),
		Props.GOLD,
		nil,
		{ Neon = true, Deco = true }
	)
	m.Parent = parent
	return m
end

-- Readable terminal / log (storytelling). Text is shown on the part's front face.
function Props.terminal(parent: Instance, cf: CFrame, text: string): Part
	local p = Props.part(
		parent,
		"Terminal",
		Vector3.new(7, 5, 1),
		cf,
		Color3.fromRGB(34, 36, 40),
		Enum.Material.Metal
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = Color3.fromRGB(6, 14, 8)
	t.TextColor3 = Color3.fromRGB(120, 255, 150)
	t.Font = Enum.Font.Code
	t.TextScaled = true
	t.TextWrapped = true
	t.Text = text
	t.Parent = gui
	return p
end

-- Client spins tagged parts about their own Y axis (see JupiterAmbience.client.luau). Server never animates.
function Props.spin(part: BasePart, degPerSecond: number)
	part:SetAttribute("SpinSpeed", degPerSecond)
	CollectionService:AddTag(part, "JupiterSpin")
end

return Props
