--!strict
-- The one fictional spacecraft set: CaseOh's awakening corridor (built by CaseohVision) plus blocky avatar
-- astronauts and the only exit. Local-only, cosmetic, bloodless. Layout, looking from the exit toward the window:
-- one fallen crewmate on the left with scattered gear, an unidentified one on the right, a frightened survivor at the
-- back under Jupiter, and Joe waiting calmly beside the door behind the viewer.
-- API: ShipScene.Create({ CaseOhVariant = bool? }) -> scene; scene.Folder; scene:Shot(name) -> (CFrame, fov);
--      scene:Step(dt); scene:Lock(); scene:Run(u); scene:Destroy()
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config)
local Vision = require(script.Parent:WaitForChild("CaseohVision") :: ModuleScript) :: any
local JoeKeys = require(script.Parent:WaitForChild("JoeKeys") :: ModuleScript) :: any

local player = Players.LocalPlayer
local V3 = Vector3.new
local RGB = Color3.fromRGB

-- kept apart from CaseOh's own vision so both can exist on one client
local OFFSET = V3(3000, 0, 0)
local SILHOUETTE = RGB(6, 6, 9)

local SUIT = RGB(222, 225, 230)
local DARK = RGB(34, 34, 40)
local SKIN = RGB(204, 150, 118)

type Piece = { Part: BasePart, Offset: CFrame, Limb: string?, Size: Vector3 }
type Figure = { Pieces: { Piece }, Base: CFrame }

local ShipScene = {}
ShipScene.__index = ShipScene

local function reducedFlashing(): boolean
	return Config.CaseOh.ReducedFlashing == true or player:GetAttribute("ReducedFlashing") == true
end

local function part(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

type Look = { Suit: Color3, Trim: Color3, Width: number?, Helmet: boolean?, Scared: boolean? }

-- A Roblox-style avatar standing on `base` (feet), facing its -Z.
local function figure(parent: Instance, base: CFrame, look: Look): Figure
	local f: Figure = { Pieces = {}, Base = base }
	local w = look.Width or 1
	local function add(
		size: Vector3,
		offset: CFrame,
		color: Color3,
		limb: string?,
		mat: Enum.Material?
	): Part
		local p = part(parent, size, base * offset, color, mat)
		table.insert(f.Pieces, { Part = p, Offset = offset, Limb = limb, Size = size })
		return p
	end
	for _, side in { -1, 1 } do
		local leg = if side < 0 then "LegL" else "LegR"
		local arm = if side < 0 then "ArmL" else "ArmR"
		add(V3(0.95 * w, 2, 1), CFrame.new(side * 0.5 * w, 1, 0), look.Suit, leg)
		add(V3(1 * w, 0.45, 1.2), CFrame.new(side * 0.5 * w, 0.22, -0.1), DARK, leg)
		add(V3(0.9, 1.9, 0.95), CFrame.new(side * (w + 0.48), 3, 0), look.Suit, arm)
		add(V3(0.8, 0.45, 0.85), CFrame.new(side * (w + 0.48), 1.9, 0), DARK, arm)
	end
	add(V3(2 * w, 2, 1.1 * w), CFrame.new(0, 3, 0), look.Suit, "Torso")
	add(V3(1.3 * w, 0.3, 0.1), CFrame.new(0, 3.5, -0.57 * w), look.Trim, "Torso")
	add(V3(1.5, 1.7, 0.6), CFrame.new(0, 3.1, 0.55 * w + 0.3), RGB(120, 124, 134), "Torso")
	add(V3(1.2, 1.2, 1.2), CFrame.new(0, 4.65, 0), SKIN, "Head")
	for _, side in { -1, 1 } do
		local eye = if look.Scared then V3(0.26, 0.3, 0.05) else V3(0.18, 0.12, 0.05)
		add(eye, CFrame.new(side * 0.26, 4.8, -0.61), RGB(14, 10, 10), "Head")
	end
	add(
		if look.Scared then V3(0.34, 0.3, 0.05) else V3(0.5, 0.07, 0.05),
		CFrame.new(0, 4.35, -0.61),
		RGB(40, 14, 14),
		"Head"
	)
	if look.Helmet then
		local shell = add(
			V3(1.9, 1.9, 1.9),
			CFrame.new(0, 4.7, 0),
			RGB(190, 220, 240),
			"Head",
			Enum.Material.Glass
		)
		shell.Shape = Enum.PartType.Ball
		shell.Transparency = 0.75
		add(V3(1.6, 0.25, 1.6), CFrame.new(0, 3.95, 0), look.Trim, "Head")
	end
	return f
end

local function pose(f: Figure, fn: ((limb: string?) -> CFrame?)?)
	for _, piece in f.Pieces do
		local extra = fn and fn(piece.Limb)
		piece.Part.CFrame = if extra then f.Base * extra * piece.Offset else f.Base * piece.Offset
	end
end

-- rotation about a point in figure space
local function about(point: Vector3, rot: CFrame): CFrame
	return CFrame.new(point) * rot * CFrame.new(-point)
end

function ShipScene.Create(options: { CaseOhVariant: boolean? }?): any
	local env, origin = Vision.BuildEnvironment()
	local folder = env.Env :: Folder
	folder.Name = "ShipSceneEnv"
	if env.HandsFolder then
		env.HandsFolder:Destroy()
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Color == SILHOUETTE then
				d:Destroy() -- the vision's shadow figure; this set has real occupants
			else
				d.CFrame += OFFSET
			end
		end
	end
	local at = origin + OFFSET
	local function cf(x: number, y: number, z: number): CFrame
		return CFrame.new(at + V3(x, y, z))
	end

	local self: any = setmetatable({
		Folder = folder,
		Origin = at,
		Env = env,
		Variant = options ~= nil and options.CaseOhVariant == true,
		Time = 0,
		Locked = false,
		Destroyed = false,
		Keys = {},
	}, ShipScene)

	local built, err = pcall(function()
		-- left: lying on his back, motionless, gear around him
		figure(
			folder,
			cf(-4.2, 0.6, -15) * CFrame.Angles(0, 0.35, 0) * CFrame.Angles(math.rad(90), 0, 0),
			{
				Suit = SUIT,
				Trim = RGB(200, 30, 30),
			}
		)
		local gear = {
			{ V3(1.5, 1.5, 1.5), cf(-2.2, 0.75, -19), RGB(235, 236, 240), Enum.PartType.Ball },
			{ V3(0.9, 0.5, 1.3), cf(-5.6, 0.25, -21), RGB(120, 124, 134), Enum.PartType.Block },
			{
				V3(0.2, 0.2, 1.4),
				cf(-2.6, 0.1, -13) * CFrame.Angles(0, 0.8, 0),
				RGB(150, 150, 160),
				Enum.PartType.Block,
			},
			{
				V3(0.7, 0.7, 0.7),
				cf(-5.4, 0.35, -11) * CFrame.Angles(0, 0.4, 0),
				RGB(200, 90, 30),
				Enum.PartType.Block,
			},
			{
				V3(0.15, 0.15, 2.6),
				cf(-3, 0.08, -22) * CFrame.Angles(0, -0.5, 0),
				DARK,
				Enum.PartType.Block,
			},
		}
		for _, g in gear do
			local p =
				part(folder, g[1] :: Vector3, g[2] :: CFrame, g[3] :: Color3, Enum.Material.Metal)
			p.Shape = g[4] :: Enum.PartType
		end
		-- right: face hidden behind a dark visor, never identified
		local unknown = figure(
			folder,
			cf(4.3, 0.6, -27) * CFrame.Angles(0, -0.5, 0) * CFrame.Angles(math.rad(90), 0, 0),
			{ Suit = RGB(170, 174, 182), Trim = RGB(90, 90, 100), Helmet = true }
		)
		for _, piece in unknown.Pieces do
			if piece.Part.Material == Enum.Material.Glass then
				piece.Part.Color = RGB(8, 10, 16)
				piece.Part.Transparency = 0
			end
		end
		-- back: alive and terrified
		self.CaseOh = figure(folder, cf(-1.8, 0, -53) * CFrame.Angles(0, math.pi, 0), {
			Suit = SUIT,
			Trim = RGB(240, 120, 30),
			Width = 1.45,
			Scared = true,
		})
		if self.Variant then
			self.PastSelf = figure(folder, cf(1.2, 0, -42) * CFrame.Angles(0, math.pi, 0), {
				Suit = RGB(240, 228, 205),
				Trim = RGB(240, 120, 30),
				Width = 1.45,
				Helmet = true,
				Scared = true,
			})
			local lamp = part(
				folder,
				V3(0.6, 0.2, 0.6),
				cf(1.2, 8.3, -40),
				RGB(255, 240, 220),
				Enum.Material.Neon
			)
			local light = Instance.new("PointLight")
			light.Range = 14
			light.Brightness = 3
			light.Parent = lamp
		end
		-- the only exit, in the rear wall
		part(folder, V3(5.6, 7.4, 0.15), cf(0, 3.7, 10.65), RGB(255, 214, 160), Enum.Material.Neon).Transparency =
			0.25
		for _, x in { -3.1, 3.1 } do
			part(folder, V3(0.6, 8, 0.9), cf(x, 4, 10.3), DARK, Enum.Material.Metal)
		end
		part(folder, V3(6.8, 0.7, 0.9), cf(0, 7.9, 10.3), DARK, Enum.Material.Metal)
		self.DoorPanel = part(
			folder,
			V3(5.6, 7.4, 0.4),
			cf(0, 10.8, 10.3),
			RGB(86, 90, 100),
			Enum.Material.DiamondPlate
		)
		self.DoorLight = part(
			folder,
			V3(0.5, 0.5, 0.2),
			cf(-3.1, 5, 9.75),
			RGB(60, 255, 110),
			Enum.Material.Neon
		)
		-- Joe, calm beside it, holding the keys
		figure(folder, cf(3.6, 0, 8), { Suit = DARK, Trim = RGB(190, 20, 30) })
		for i = 1, 3 do
			local key = JoeKeys.Get(0.55, folder)
			key:PivotTo(
				cf(2.1 + i * 0.12, 1.5, 7.6) * CFrame.Angles(math.rad(-90), 0, (i - 2) * 0.45)
			)
			table.insert(self.Keys, key)
		end
		self.LockKey = JoeKeys.Get(1, folder)
		self.LockKey:PivotTo(cf(2.2, 3.2, 6.8))
		table.insert(self.Keys, self.LockKey)

		self.Runner = figure(folder, cf(-1, -40, -24), { Suit = RGB(120, 124, 134), Trim = DARK })
	end)
	if not built then
		self:Destroy()
		error(err, 0)
	end
	return self
end

local SHOTS: { [string]: { any } } = {
	Corridor = { V3(0, 5, 6), V3(0, 3.2, -30), 72 },
	Wide = { V3(-4.5, 7.8, 9), V3(1, 1.5, -22), 80 },
	Speed = { V3(0.8, 5.6, -6), V3(-4, 0.5, -14), 58 },
	Unknown = { V3(0, 5.6, -17), V3(4, 0.5, -25), 58 },
	CaseOh = { V3(1, 4.6, -43), V3(-1.8, 3.8, -53), 52 },
	Joe = { V3(0, 4.6, 0), V3(2.6, 3.6, 8), 50 },
	Door = { V3(-2.5, 5.5, -11), V3(0, 3.5, 11), 62 },
	Jupiter = { V3(0, 5, -55), V3(0, 5.2, -120), 55 },
}

function ShipScene.Shot(self: any, name: string): (CFrame, number)
	local s = SHOTS[name] or SHOTS.Corridor
	local from, to, fov = s[1] :: Vector3, s[2] :: Vector3, s[3] :: number
	if name == "CaseOh" and self.Variant then
		from, to, fov = V3(-2.2, 4.4, -33), V3(0.4, 3.8, -45), 52
	end
	return CFrame.lookAt(self.Origin + from, self.Origin + to), fov
end

function ShipScene.Step(self: any, dt: number)
	if self.Destroyed then
		return
	end
	self.Time += dt
	local t: number = self.Time
	local reduced = reducedFlashing()
	for _, l in self.Env.CeilLights do
		local on = reduced or math.noise(l.Idx * 7.3, t * 9) > -0.15
		l.Light.Brightness = if on then l.Base else 0.15
		l.Part.Color = if on then RGB(225, 238, 255) else RGB(40, 44, 52)
	end
	for _, l in self.Env.RedLights do
		l.Light.Brightness = if reduced
			then 1.8
			else 0.8 + 2.6 * (0.5 + 0.5 * math.sin(t * 5 + l.Idx))
	end
	for _, d in self.Env.Debris do
		local sway = V3(math.sin(t * 0.6 + d.Ph) * 0.6, math.cos(t * 0.5 + d.Ph) * 0.5, 0)
		d.Part.CFrame = CFrame.new(self.Origin + d.Base + sway)
			* CFrame.Angles(t * d.Spin.X * 0.7, t * d.Spin.Y * 0.7, t * d.Spin.Z * 0.7)
	end
	-- heavy, frightened breathing
	local breath = math.sin(t * 6.5)
	local function frighten(f: Figure?)
		if not f then
			return
		end
		pose(f, function(limb: string?): CFrame?
			if limb == "Torso" then
				return CFrame.new(0, breath * 0.07, 0)
			elseif limb == "Head" then
				return CFrame.new(math.noise(t * 11, 2) * 0.05, breath * 0.11, 0)
			elseif limb == "ArmL" or limb == "ArmR" then
				local side = if limb == "ArmL" then -1 else 1
				return about(V3(side * 1.9, 3.8, 0), CFrame.Angles(0.7 + breath * 0.08, 0, 0))
			end
			return nil
		end)
		for _, piece in f.Pieces do
			if piece.Limb == "Torso" then
				piece.Part.Size = piece.Size * (1 + math.max(breath, 0) * 0.04)
			end
		end
	end
	frighten(self.CaseOh)
	frighten(self.PastSelf)
end

function ShipScene.Run(self: any, u: number)
	local f: Figure? = self.Runner
	if self.Destroyed or not f then
		return
	end
	local k = math.clamp(u, 0, 1)
	f.Base = CFrame.lookAt(
		self.Origin + V3(-1 + k, math.abs(math.sin(k * 22)) * 0.3, -24 + 31 * k),
		self.Origin + V3(-1 + k, math.abs(math.sin(k * 22)) * 0.3, 11)
	)
	pose(f, function(limb: string?): CFrame?
		local swing = if k < 1 then math.sin(k * 22) else 0
		if limb == "LegL" or limb == "ArmR" then
			return about(
				V3(0, if limb == "LegL" then 2 else 3.8, 0),
				CFrame.Angles(swing * 0.9, 0, 0)
			)
		elseif limb == "LegR" or limb == "ArmL" then
			return about(
				V3(0, if limb == "LegR" then 2 else 3.8, 0),
				CFrame.Angles(-swing * 0.9, 0, 0)
			)
		end
		return nil
	end)
end

function ShipScene.Lock(self: any)
	if self.Destroyed or self.Locked then
		return
	end
	self.Locked = true
	local panel: BasePart = self.DoorPanel
	TweenService
		:Create(panel, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			CFrame = CFrame.new(self.Origin + V3(0, 3.7, 10.3)),
		})
		:Play()
	JoeKeys.Sound("DoorSlam")
	local key: Model = self.LockKey
	local seat = CFrame.lookAt(self.Origin + V3(1.9, 3.4, 9), self.Origin + V3(1.9, 3.4, 11))
	key:PivotTo(seat)
	task.delay(0.4, function()
		if self.Destroyed then
			return
		end
		key:PivotTo(seat * CFrame.Angles(0, 0, math.rad(90)))
		self.DoorLight.Color = RGB(255, 30, 30)
		JoeKeys.Sound("Lock")
	end)
end

function ShipScene.Destroy(self: any)
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	for _, key in self.Keys do
		JoeKeys.Release(key)
	end
	table.clear(self.Keys)
	self.Folder:Destroy()
end

return ShipScene
