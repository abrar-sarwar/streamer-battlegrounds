--!strict
-- Cinematic layer for I GOT A GUN! (local, cosmetic): dark sky grade, in-pull streaks, hanging debris, four-point
-- star flares, light pillars, flat impact rings and a near-black beat before the first shot.
-- Honours the "FxScale" and "ReducedFlashing" player settings. Every instance lives in one folder per caster.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local TexFx = require(script.Parent.TexFx)
local RANGE = 140 -- viewers further than this keep their own sky
local ORANGE = Color3.fromRGB(255, 120, 25)
local HOT = Color3.fromRGB(255, 240, 200)
local VIOLET = Color3.fromRGB(150, 80, 255)
local INK = Color3.fromRGB(8, 4, 12)

local MinigunFx = {}

type State = { Folder: Folder, Grade: ColorCorrectionEffect?, Conn: RBXScriptConnection? }
local states: { [Model]: State } = {}

local function scale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end
local function calm(): boolean
	return player:GetAttribute("ReducedFlashing") == true
end
local function near(pos: Vector3): boolean
	local cam = Workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - pos).Magnitude <= RANGE
end

local function tween(i: Instance, seconds: number, goal: { [string]: any })
	TweenService
		:Create(i, TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), goal)
		:Play()
end

local function state(model: Model): State
	local s = states[model]
	if not s then
		local folder = Instance.new("Folder")
		folder.Name = "CaseohGunFx"
		folder.Parent = Workspace
		s = { Folder = folder }
		states[model] = s
	end
	return s :: State
end

local function part(
	folder: Folder,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = material or Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = folder
	return p
end

local function grade(s: State, seconds: number, brightness: number, contrast: number, tint: Color3)
	local g = s.Grade
	if not g then
		local new = Instance.new("ColorCorrectionEffect")
		new.Name = "CaseohGunGrade"
		new.Parent = Lighting
		s.Grade = new
		g = new
	end
	tween(
		g :: ColorCorrectionEffect,
		seconds,
		{ Brightness = brightness, Contrast = contrast, TintColor = tint }
	)
end

-- Four-point glint: two tapered bars on a billboard.
local function star(folder: Folder, pos: Vector3, studs: number, color: Color3, life: number)
	local anchor = part(folder, Vector3.one * 0.1, CFrame.new(pos), color)
	anchor.Transparency = 1
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(0.1, 0.1)
	bb.LightInfluence = 0
	bb.Brightness = 3
	bb.Adornee = anchor
	for _, horizontal in { true, false } do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, 0.5)
		bar.Size = if horizontal then UDim2.fromScale(1, 0.05) else UDim2.fromScale(0.05, 1)
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = color
		local g = Instance.new("UIGradient")
		g.Rotation = if horizontal then 0 else 90
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = bar
		bar.Parent = bb
	end
	bb.Parent = anchor
	tween(bb, life * 0.35, { Size = UDim2.fromScale(studs, studs) })
	task.delay(life * 0.35, function()
		tween(bb, life * 0.65, { Size = UDim2.fromScale(0, 0) })
	end)
	Debris:AddItem(anchor, life)
end

-- Flat ring made of segments, racing outward along the plane of `cf` (its XY plane).
local function ring(
	folder: Folder,
	cf: CFrame,
	radius: number,
	color: Color3,
	seconds: number,
	width: number
)
	local n = 28
	for i = 1, n do
		local turn = cf * CFrame.Angles(0, 0, i / n * math.pi * 2)
		if i % 5 == 0 then
			continue -- gaps keep it from reading as a hoop
		end
		local length = radius * math.pi * 2 / n * (0.5 + math.random() * 0.9)
		local reach = radius * (0.8 + math.random() * 0.35)
		local p = part(
			folder,
			Vector3.new(0.2, width * (0.4 + math.random()), 0.2),
			turn * CFrame.new(1, 0, 0),
			color
		)
		tween(p, seconds, {
			CFrame = turn * CFrame.new(reach, 0, 0),
			Size = Vector3.new(0.1, length, 0.1),
			Transparency = 1,
		})
		Debris:AddItem(p, seconds)
	end
end

local function pillar(
	folder: Folder,
	pos: Vector3,
	width: number,
	height: number,
	color: Color3,
	seconds: number
)
	local cf = CFrame.new(pos + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	for _, layer in { { 1, 0.65, color }, { 0.45, 0.2, HOT } } do
		local w = width * (layer[1] :: number)
		local p = part(folder, Vector3.new(height, w * 0.1, w * 0.1), cf, layer[3] :: Color3)
		p.Shape = Enum.PartType.Cylinder
		p.Transparency = layer[2] :: number
		tween(p, 0.12, { Size = Vector3.new(height, w, w) })
		task.delay(0.12, function()
			tween(p, seconds, { Size = Vector3.new(height, 0.05, 0.05), Transparency = 1 })
		end)
		Debris:AddItem(p, seconds + 0.15)
	end
end

-- Rocks torn off the floor that rise and hang.
local function debris(folder: Folder, centre: Vector3, count: number, life: number)
	for _ = 1, math.floor(count * scale()) do
		local a, r = math.random() * math.pi * 2, 9 + math.random() * 14
		local pos = centre + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local size = Vector3.new(math.random(), math.random(), math.random()) * 0.5
			+ Vector3.one * 0.15
		local p =
			part(folder, size, CFrame.new(pos), Color3.fromRGB(105, 88, 82), Enum.Material.Slate)
		TweenService
			:Create(p, TweenInfo.new(life, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				CFrame = CFrame.new(pos + Vector3.new(0, 1 + math.random() * 6, 0))
					* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
			})
			:Play()
		Debris:AddItem(p, life)
	end
end

-- The weapon lands in his arms.
function MinigunFx.Slam(model: Model, root: BasePart)
	local ground = root.Position - Vector3.new(0, 2.8, 0)
	if not near(ground) then
		return
	end
	local s = state(model)
	local flat = CFrame.new(ground) * CFrame.Angles(math.pi / 2, 0, 0)
	ring(s.Folder, flat, 22, HOT, 0.45, 1.6)
	ring(s.Folder, flat, 34, ORANGE, 0.7, 0.8)
	pillar(s.Folder, ground, 7, 90, ORANGE, 0.5)
	debris(s.Folder, ground, 12, 3)
	star(s.Folder, root.Position + Vector3.new(0, 1, 0), 22, HOT, 0.4)
	TexFx.Glint(root.Position + Vector3.new(0, 1, 0), 30, HOT, 0.45)
	TexFx.Burst(root.Position, 22, ORANGE, 0.5)
	TexFx.Shockwave(ground, 48, HOT, 0.6)
	TexFx.Smoke(ground + Vector3.new(0, 1, 0), 7, Color3.fromRGB(120, 105, 100), 14)
	grade(s, 0.4, -0.12, 0.25, Color3.fromRGB(205, 185, 255))
end

-- Wind-up: the world dims while streaks are dragged into the muzzle and glints pop along the barrels.
function MinigunFx.Charge(model: Model, root: BasePart, muzzle: () -> Vector3?, seconds: number)
	if not near(root.Position) then
		return
	end
	local s = state(model)
	grade(s, seconds, -0.28, 0.45, Color3.fromRGB(180, 150, 255))
	debris(s.Folder, root.Position - Vector3.new(0, 2.8, 0), 16, seconds + 1)
	local started, nextStreak, nextBeat = os.clock(), 0, 0
	s.Conn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local u = (now - started) / seconds
		local at = muzzle()
		if u >= 1 or not at then
			if s.Conn then
				s.Conn:Disconnect()
				s.Conn = nil
			end
			return
		end
		if now >= nextStreak then
			nextStreak = now + (0.05 - 0.035 * u) / math.max(scale(), 0.2)
			local from = at + Random.new():NextUnitVector() * (9 + 14 * math.random())
			local color = if math.random() < 0.4
				then VIOLET
				elseif math.random() < 0.5 then HOT
				else ORANGE
			local p =
				part(s.Folder, Vector3.new(0.18, 0.18, 3 + 5 * u), CFrame.lookAt(from, at), color)
			tween(p, 0.28, {
				CFrame = CFrame.lookAt(at:Lerp(from, 0.04), at),
				Size = Vector3.new(0.05, 0.05, 0.3),
			})
			Debris:AddItem(p, 0.28)
		end
		if now >= nextBeat then
			nextBeat = now + 0.55 - 0.38 * u
			local aim = root.CFrame.LookVector
			ring(
				s.Folder,
				CFrame.lookAt(at, at + aim),
				3 + 5 * u,
				if u > 0.6 then HOT else ORANGE,
				0.3,
				0.5
			)
			TexFx.Glint(at - aim * math.random() * 5, 5 + 12 * u, HOT, 0.3)
			TexFx.Fire(at, 1 + 2.5 * u, ORANGE, 3)
		end
	end)
end

-- Three graphic frames (black, white, accent), each one huge spiked star on the muzzle. Plays once per cast and
-- never with Reduced Flashing.
local function impactFrames(at: Vector3)
	local cam = Workspace.CurrentCamera
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if calm() or not cam or not gui then
		return
	end
	local screen = cam:WorldToViewportPoint(at)
	local centre = if screen.Z > 0 then Vector2.new(screen.X, screen.Y) else cam.ViewportSize / 2
	local reach = cam.ViewportSize.Magnitude * 2
	local sg = Instance.new("ScreenGui")
	sg.Name = "CaseohGunFrames"
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 92
	sg.Parent = gui
	Debris:AddItem(sg, 0.5)
	local looks = { { INK, HOT }, { HOT, INK }, { ORANGE, INK } }
	task.spawn(function()
		for _, look in looks do
			if not sg.Parent then
				return
			end
			sg:ClearAllChildren()
			local bg = Instance.new("Frame")
			bg.Size = UDim2.fromScale(1, 1)
			bg.BorderSizePixel = 0
			bg.BackgroundColor3 = look[1]
			bg.Parent = sg
			local turn = math.random() * 180
			for i = 1, 14 do
				local spike = Instance.new("Frame")
				spike.AnchorPoint = Vector2.new(0.5, 0.5)
				spike.Position = UDim2.fromOffset(centre.X, centre.Y)
				local long = if i % 7 == 1 then 1 else 0.2 + math.random() * 0.4
				spike.Size =
					UDim2.fromOffset(reach * long, if i % 7 == 1 then 46 else math.random(3, 14))
				spike.Rotation = turn + i * 180 / 14
				spike.BorderSizePixel = 0
				spike.BackgroundColor3 = look[2]
				local taper = Instance.new("UIGradient")
				taper.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				})
				taper.Parent = spike
				spike.Parent = sg
			end
			task.wait(0.07)
		end
		sg:Destroy()
	end)
end

-- Near-black beat, then the release.
function MinigunFx.Peak(model: Model, root: BasePart, muzzle: () -> Vector3?, seconds: number)
	if not near(root.Position) then
		return
	end
	local s = state(model)
	if not calm() then
		grade(s, 0.05, -0.75, 0.8, INK:Lerp(Color3.new(1, 1, 1), 0.6))
	end
	task.delay(seconds, function()
		local at = muzzle()
		if states[model] ~= s or not at then
			return
		end
		local aim = root.CFrame.LookVector
		impactFrames(at)
		TexFx.Glint(at, 50, HOT, 0.55)
		TexFx.Burst(at, 30, ORANGE, 0.45)
		TexFx.Fire(at, 6, ORANGE, 18)
		TexFx.Shockwave(root.Position - Vector3.new(0, 2.8, 0), 70, VIOLET, 0.7)
		TexFx.SpeedLines(HOT, 0.45)
		for k = 1, 3 do
			ring(
				s.Folder,
				CFrame.lookAt(at + aim * k * 4, at + aim * 40),
				6 + k * 5,
				if k == 2 then VIOLET else HOT,
				0.4,
				1.2
			)
		end
		pillar(s.Folder, root.Position - Vector3.new(0, 2.8, 0), 11, 140, VIOLET, 0.7)
		grade(s, 0.5, -0.1, 0.3, Color3.fromRGB(255, 210, 185))
	end)
end

-- Ammo swap: the sky comes back.
function MinigunFx.Calm(model: Model)
	local s = states[model]
	if s and s.Grade then
		grade(s, 0.4, 0, 0, Color3.new(1, 1, 1))
	end
end

function MinigunFx.Barrage(model: Model, root: BasePart, big: boolean)
	if not near(root.Position) then
		return
	end
	local s = state(model)
	grade(
		s,
		0.3,
		-0.1,
		0.3,
		if big then Color3.fromRGB(255, 190, 160) else Color3.fromRGB(255, 215, 185)
	)
	if big then
		local ground = root.Position - Vector3.new(0, 2.8, 0)
		pillar(s.Folder, ground, 14, 140, ORANGE, 0.8)
		TexFx.Shockwave(ground, 90, ORANGE, 0.8)
		TexFx.Burst(root.Position, 34, ORANGE, 0.5)
		TexFx.Smoke(ground + Vector3.new(0, 1, 0), 10, Color3.fromRGB(120, 105, 100), 18)
		ring(s.Folder, CFrame.new(ground) * CFrame.Angles(math.pi / 2, 0, 0), 40, ORANGE, 0.6, 2)
		debris(s.Folder, ground, 14, 3)
	end
end

function MinigunFx.Finale(model: Model, origin: Vector3, radius: number)
	if not near(origin) then
		return
	end
	local s = state(model)
	local flat = CFrame.new(origin - Vector3.new(0, 2.5, 0)) * CFrame.Angles(math.pi / 2, 0, 0)
	ring(s.Folder, flat, radius, HOT, 0.5, 3)
	ring(s.Folder, flat, radius * 1.4, VIOLET, 0.8, 1.5)
	pillar(s.Folder, origin - Vector3.new(0, 2.8, 0), 20, 160, ORANGE, 0.9)
	TexFx.Shockwave(origin - Vector3.new(0, 2.8, 0), radius * 2.6, HOT, 0.9)
	TexFx.Burst(origin, radius, ORANGE, 0.6)
	TexFx.SpeedLines(ORANGE, 0.5)
	for _ = 1, math.floor(12 * scale()) do
		star(
			s.Folder,
			origin + Random.new():NextUnitVector() * radius * 0.6,
			8 + math.random() * 12,
			HOT,
			0.7
		)
	end
end

function MinigunFx.Stop(model: Model)
	local s = states[model]
	if not s then
		return
	end
	states[model] = nil
	if s.Conn then
		s.Conn:Disconnect()
	end
	local g = s.Grade
	if g then
		tween(g, 0.5, { Brightness = 0, Contrast = 0, TintColor = Color3.new(1, 1, 1) })
		Debris:AddItem(g, 0.6)
	end
	Debris:AddItem(s.Folder, 1.2)
end

return MinigunFx
