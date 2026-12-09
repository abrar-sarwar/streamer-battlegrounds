--!strict
-- Joe's look: blonde hair, tank top, dark trousers and a long black cape with a red lining. Awakened (the default)
-- adds the halo of keys that reacts to the fight and the blood on his raised hand; pass false for his everyday
-- look without those two. Cosmetic and client side; Destroy puts the avatar back.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local JoeKeys = require(script.Parent:WaitForChild("JoeKeys") :: ModuleScript) :: any

local RGB = Color3.fromRGB
local V3 = Vector3.new

local BLONDE = RGB(238, 205, 108)
local SKIN = RGB(232, 186, 150)
local TANK = RGB(232, 232, 228)
local TROUSERS = RGB(22, 20, 26)
local CAPE = RGB(10, 8, 12)
local LINING = RGB(96, 6, 16)
local GOLD = RGB(214, 164, 62)

local KEYS = 14
local SEGMENTS = 6

local JoeLook = {}

export type Look = { Destroy: () -> () }

function JoeLook.Apply(model: Model, awakened: boolean?): Look
	local full = awakened ~= false
	local undo: { () -> () } = {}
	local folder = Instance.new("Folder")
	folder.Name = "JoeLook"
	folder.Parent = workspace
	-- lihfolk-ignore: findfirstchild-chain (nil-checked before use)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- lihfolk-ignore: findfirstchild-chain (nil-checked before use)
	local head = model:FindFirstChild("Head") :: BasePart?
	-- lihfolk-ignore: findfirstchild-chain (nil-checked before use)
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?

	local function set(inst: Instance, prop: string, value: any)
		local old = (inst :: any)[prop];
		(inst :: any)[prop] = value
		table.insert(undo, function()
			(inst :: any)[prop] = old
		end)
	end

	local function part(
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = Instance.new("Part")
		p.Shape = shape or Enum.PartType.Block
		p.Size = size
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = folder
		return p
	end

	-- clothes: plain colours over the body
	for _, d in model:GetChildren() do
		if d:IsA("Shirt") then
			set(d, "ShirtTemplate", "")
		elseif d:IsA("Pants") then
			set(d, "PantsTemplate", "")
		elseif d:IsA("ShirtGraphic") then
			set(d, "Graphic", "")
		elseif d:IsA("Accessory") then
			local handle = d:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				set(handle, "Transparency", 1)
			end
		end
	end
	-- Joe's own skin and face, whatever the avatar underneath looks like
	for _, name in
		{
			"Head",
			"LeftUpperArm",
			"LeftLowerArm",
			"LeftHand",
			"RightUpperArm",
			"RightLowerArm",
			"RightHand",
		}
	do
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			set(p, "Color", SKIN)
			if p:IsA("MeshPart") then
				pcall(set, p, "TextureID", "")
			end
			for _, child in p:GetChildren() do
				if child:IsA("SurfaceAppearance") or (child:IsA("Decal") and name == "Head") then
					set(child, "Parent", nil)
				end
			end
		end
	end
	for _, name in { "UpperTorso", "LowerTorso" } do
		local p = model:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			set(p, "Color", if name == "UpperTorso" then TANK else TROUSERS)
		end
	end
	for _, side in { "Left", "Right" } do
		for _, limb in { "UpperLeg", "LowerLeg", "Foot" } do
			local p = model:FindFirstChild(side .. limb)
			if p and p:IsA("BasePart") then
				set(p, "Color", TROUSERS)
			end
		end
	end

	local face: { { Part: Part, Offset: CFrame, Eye: number? } } = {}
	local sideEye = 0
	if head then
		local s = head.Size
		local function feature(
			size: Vector3,
			x: number,
			y: number,
			tilt: number,
			color: Color3,
			eye: number?
		)
			local p = part(size * s.Y, color, Enum.Material.SmoothPlastic)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			table.insert(face, {
				Part = p,
				Offset = CFrame.new(x * s.X, y * s.Y, -s.Z * 0.49)
					* CFrame.Angles(0, 0, math.rad(tilt)),
				Eye = eye,
			})
		end
		for _, side in { -1, 1 } do
			feature(V3(0.2, 0.09, 0.08), side * 0.18, 0.08, 0, RGB(245, 240, 235))
			feature(V3(0.08, 0.08, 0.1), side * 0.18, 0.07, 0, RGB(30, 18, 14), 1)
			feature(V3(0.23, 0.055, 0.11), side * 0.18, 0.12, 0, SKIN:Lerp(Color3.new(), 0.28))
			feature(V3(0.27, 0.05, 0.09), side * 0.18, 0.2, side * 9, RGB(110, 76, 40))
		end
		feature(V3(0.09, 0.2, 0.14), 0, -0.04, 0, SKIN:Lerp(Color3.new(), 0.08))
		feature(V3(0.32, 0.06, 0.09), 0, -0.2, 0, RGB(168, 92, 82))
		feature(V3(0.26, 0.08, 0.09), 0, -0.26, 0, RGB(186, 106, 94))
	end

	-- stylised blood on the hand he raises to his mouth: stains wrapped round it and a few drips
	local blood: { { Part: Part, Offset: CFrame, Drip: number } } = {}
	local hand = model:FindFirstChild("RightHand")
	local forearm = model:FindFirstChild("RightLowerArm")
	if full and hand and hand:IsA("BasePart") then
		local s = hand.Size
		local rng = Random.new(11)
		local function stain(on: BasePart, size: Vector3, offset: CFrame, drip: number)
			local p = part(size, RGB(122, 4, 10), Enum.Material.Glass)
			p.Reflectance = 0.05
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			table.insert(blood, { Part = p, Offset = offset, Drip = drip })
			p:SetAttribute("On", on.Name)
		end
		for _, side in
			{ Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis, -Vector3.yAxis }
		do
			for _ = 1, 7 do
				local spread = V3(
					rng:NextNumber(-0.42, 0.42),
					rng:NextNumber(-0.42, 0.42),
					rng:NextNumber(-0.42, 0.42)
				)
				local point = (spread * (Vector3.one - side:Abs()) + side * 0.5) * s
				local flat = Vector3.one - side:Abs() * 0.96
				stain(hand, flat * (s.X * rng:NextNumber(0.12, 0.38)), CFrame.new(point), 0)
			end
		end
		for i = 1, 4 do
			stain(
				hand,
				V3(0.1, 0.34, 0.1),
				CFrame.new((i - 2.5) * s.X * 0.22, -s.Y * 0.6, -s.Z * 0.35),
				i * 0.31
			)
		end
		if forearm and forearm:IsA("BasePart") then
			for i = 1, 3 do
				stain(
					forearm,
					V3(0.12, 0.55, 0.07),
					CFrame.new(
						(i - 2) * forearm.Size.X * 0.24,
						-forearm.Size.Y * 0.22 - i * 0.05,
						-forearm.Size.Z * 0.5
					),
					0
				)
			end
		end
	end

	-- hair: a swept mane of long tapered locks, off the face
	local hair: { { Part: Part, Offset: CFrame, Sway: number } } = {}
	if head then
		local s = head.Size
		local function lock(size: Vector3, offset: CFrame, sway: number, shade: number)
			local p = part(
				size * s.Y,
				BLONDE:Lerp(Color3.fromRGB(255, 240, 180), shade),
				Enum.Material.SmoothPlastic
			)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			table.insert(hair, { Part = p, Offset = offset, Sway = sway })
		end
		lock(V3(1.12, 0.62, 1.15), CFrame.new(0, s.Y * 0.4, s.Z * 0.08), 0, 0)
		-- top: swept up and back from the hairline
		for i = -3, 3 do
			local x = i * 0.13
			lock(
				V3(0.24, 0.3, 1.05),
				CFrame.new(s.X * x, s.Y * (0.56 - math.abs(x) * 0.3), s.Z * 0.02)
					* CFrame.Angles(math.rad(14), math.rad(i * 5), math.rad(-i * 8)),
				0.15,
				(i % 2) * 0.5
			)
		end
		-- sides and back: long locks falling past the shoulders
		for i = 0, 12 do
			local a = math.rad(-105 + i * 17.5)
			local length = 1.05 + math.cos(a) * 0.45 + (i % 2) * 0.18
			lock(
				V3(0.3, length, 0.3),
				CFrame.new(
					math.sin(a) * s.X * 0.54,
					s.Y * 0.38 - s.Y * length * 0.42,
					math.cos(a) * s.Z * 0.5 + s.Z * 0.08
				) * CFrame.Angles(-math.cos(a) * 0.16, 0, math.sin(a) * 0.2),
				1,
				(i % 3) * 0.3
			)
		end
	end

	-- cape: two layers of flat segments hanging from the shoulders
	local cape: { { Outer: Part, Inner: Part, Width: number } } = {}
	for i = 1, SEGMENTS do
		local width = 2.3 + i * 0.28
		table.insert(cape, {
			Outer = part(V3(width, 0.82, 0.08), CAPE, Enum.Material.Fabric),
			Inner = part(V3(width - 0.12, 0.82, 0.06), LINING, Enum.Material.Fabric),
			Width = width,
		})
	end
	local collar = part(V3(2.5, 0.35, 0.9), GOLD, Enum.Material.Metal)

	local keys: { Model } = {}
	local count = if full then KEYS else 0
	for i = 1, count do
		keys[i] = JoeKeys.Get(1.15, folder)
	end

	local spin, flare, hurt = 0, 0, 0
	local lastHealth = model:FindFirstChildOfClass("Humanoid")
	local health = if lastHealth then lastHealth.Health else 100
	local connection = RunService.RenderStepped:Connect(function(dt)
		if not root or not torso or not head or not root.Parent then
			return
		end
		local now = os.clock()
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then
			if hum.Health < health - 0.5 then
				hurt = 1
			end
			health = hum.Health
		end
		local busy = model:GetAttribute("State") == "Casting"
			or model:GetAttribute("State") == "Attacking"
		local countering = model:GetAttribute("State") == "Countering"
		flare += ((if busy then 1 else 0) - flare) * math.min(1, dt * 7)
		hurt = math.max(0, hurt - dt * 2)
		spin += dt * (0.35 + flare * 2.6)

		-- side-eye: with his head turned to his hand, the pupils slide to the corner toward the camera
		sideEye += ((model:GetAttribute("SideEye") or 0) - sideEye) * math.min(1, dt * 6)
		for _, f in face do
			local cf = head.CFrame * f.Offset
			if f.Eye then
				cf = cf
					* CFrame.new(-sideEye * 0.055 * head.Size.Y, sideEye * 0.01 * head.Size.Y, 0)
			end
			f.Part.CFrame = cf
		end
		for _, b in blood do
			local on = model:FindFirstChild(b.Part:GetAttribute("On") :: string)
			if on and on:IsA("BasePart") then
				local cf = on.CFrame * b.Offset
				if b.Drip > 0 then
					-- drips swell, fall and start again, straight down whatever the hand is doing
					local fall = (now * 0.8 + b.Drip) % 1
					cf = CFrame.new(cf.Position - V3(0, fall * fall * 1.3, 0))
					b.Part.Transparency = fall * fall
				end
				b.Part.CFrame = cf
			end
		end
		for _, h in hair do
			local wave = math.sin(now * 3 + h.Offset.X * 5) * 0.05 * h.Sway
			h.Part.CFrame = head.CFrame * h.Offset * CFrame.new(wave, 0, math.abs(wave))
		end

		-- the cape lifts with speed, and flutters more the further down it goes
		local speed = root.AssemblyLinearVelocity.Magnitude
		local lift = math.clamp(speed / 40, 0, 1) * 0.95 + 0.18 + flare * 0.25
		local point = torso.CFrame * CFrame.new(0, torso.Size.Y * 0.42, torso.Size.Z * 0.55)
		collar.CFrame = torso.CFrame * CFrame.new(0, torso.Size.Y * 0.5, 0.15)
		local frame = point
		for i, segment in cape do
			local flutter = math.sin(now * 5.5 - i * 0.9) * 0.1 * (i / SEGMENTS) * (1 + speed / 20)
			frame *= CFrame.Angles(-(lift / SEGMENTS) * 1.6 - flutter, 0, 0)
			local mid = frame * CFrame.new(0, -0.38, 0)
			segment.Outer.CFrame = mid * CFrame.new(0, 0, 0.07)
			segment.Inner.CFrame = mid
			frame *= CFrame.new(0, -0.76, 0)
		end

		-- in your own gameplay view the halo rides higher and tighter, so it does not block the fight
		local me = Players.LocalPlayer
		local own = me.Character == model and me:GetAttribute("CinematicCamera") ~= true
		local centre = root.CFrame
			* CFrame.new(0, if own then 7.5 else 2.2, if own then -1 else 2.4)
		local radius = (if own then 2.8 else 5) + flare * 1.8 + hurt * 0.8
		for i, key in keys do
			local a = spin + i / count * math.pi * 2
			local jitter = V3(math.noise(now * 20, i), math.noise(now * 20, i + 7), 0) * hurt
			local pos = centre:PointToWorldSpace(
				V3(math.cos(a) * radius, math.sin(a) * radius, math.sin(now * 2 + i) * 0.2) + jitter
			)
			key:PivotTo(CFrame.lookAt(pos, centre.Position, centre.LookVector))
			JoeKeys.Express(
				key,
				if hurt > 0.1
					then "Angry"
					elseif countering then "Demonic"
					elseif busy then "Screaming"
					else nil
			)
		end
	end)

	return {
		Destroy = function()
			connection:Disconnect()
			for _, key in keys do
				JoeKeys.Release(key)
			end
			folder:Destroy()
			for i = #undo, 1, -1 do
				pcall(undo[i])
			end
		end,
	}
end

return JoeLook
