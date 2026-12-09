--!strict
-- Presentation for Jupiter combat (client only): ground telegraphs, key projectiles, spawn/death bursts, camera
-- shake. The server decides every hit; this script draws the warning and the pretty parts. Pools and hard caps keep
-- the cost flat: at most MAX_TELEGRAPHS rings and MAX_BOLTS projectiles exist at once, extras are simply not drawn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local folder = ReplicatedStorage:WaitForChild("JupiterRemotes")
local fx = folder:WaitForChild("Fx") :: RemoteEvent
local player = Players.LocalPlayer
local JoeKeys =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("JoeKeys") :: ModuleScript) :: any -- the bolts are Joe's keys

local MAX_TELEGRAPHS = 28
local MAX_BOLTS = 24
local RED = Color3.fromRGB(255, 48, 36)
local GOLD = Color3.fromRGB(240, 190, 80)

local root = Instance.new("Folder")
root.Name = "JupiterCombatFx"
root.Parent = Workspace

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = root
	return p
end

-- ───────────── telegraphs ─────────────
local active = 0
local function telegraph(
	shape: string,
	origin: Vector3,
	size: number,
	seconds: number,
	dir: Vector3?,
	lineWidth: number?
)
	if active >= MAX_TELEGRAPHS then
		return
	end
	active += 1
	local parts: { Part } = {}
	if shape == "Circle" then
		local p = part({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, size * 2, size * 2),
			CFrame = CFrame.new(origin + Vector3.new(0, 0.2, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = RED,
			Transparency = 0.75,
		})
		local fill = part({
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.35, 0.5, 0.5),
			CFrame = p.CFrame,
			Color = RED,
			Transparency = 0.45,
		})
		TweenService:Create(
			fill,
			TweenInfo.new(seconds, Enum.EasingStyle.Linear),
			{ Size = Vector3.new(0.35, size * 2, size * 2) }
		):Play()
		parts = { p, fill }
	else
		local d = dir or Vector3.zAxis
		d = Vector3.new(d.X, 0, d.Z)
		d = if d.Magnitude > 0.01 then d.Unit else Vector3.zAxis
		local width = if shape == "Line" then (lineWidth or 5) else size * 0.9
		local cf = CFrame.lookAt(
			origin + Vector3.new(0, 0.2, 0) + d * (size / 2),
			origin + Vector3.new(0, 0.2, 0) + d * size
		)
		local p = part({
			Size = Vector3.new(width, 0.3, size),
			CFrame = cf,
			Color = RED,
			Transparency = 0.75,
		})
		local fill = part({
			Size = Vector3.new(width, 0.35, 0.5),
			CFrame = CFrame.lookAt(origin + Vector3.new(0, 0.25, 0) + d * 0.25, origin + d * size),
			Color = RED,
			Transparency = 0.45,
		})
		TweenService:Create(
			fill,
			TweenInfo.new(seconds, Enum.EasingStyle.Linear),
			{ Size = Vector3.new(width, 0.35, size), CFrame = cf }
		):Play()
		parts = { p, fill }
	end
	task.delay(seconds, function()
		for _, p in parts do
			p:Destroy()
		end
		active -= 1
	end)
end

-- ───────────── projectiles ─────────────
type Bolt = {
	Part: Part,
	Origin: Vector3,
	Dir: Vector3,
	Speed: number,
	Born: number,
	Life: number,
	Key: Model?,
}
local bolts: { [number]: Bolt } = {}
local boltCount = 0

local function projectile(id: number, origin: Vector3, dir: Vector3, speed: number, life: number)
	if boltCount >= MAX_BOLTS then
		return
	end
	boltCount += 1
	local p = part({ Size = Vector3.new(1.1, 1.1, 5), Color = GOLD })
	p.Transparency = 1 -- carries the trail; the visible bolt is Joe's key riding on it
	local key = JoeKeys.GetStatic(2.2, root) :: Model
	JoeKeys.Sound("KeyLaunch", origin, 0.7)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0, -2.5)
	a0.Parent = p
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, 0, 2.5)
	a1.Parent = p
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Lifetime = 0.35
	tr.Color = ColorSequence.new(GOLD)
	tr.Transparency = NumberSequence.new(0.2, 1)
	tr.LightEmission = 1
	tr.Parent = p
	bolts[id] = {
		Part = p,
		Origin = origin,
		Dir = dir,
		Speed = speed,
		Born = Workspace:GetServerTimeNow(),
		Life = life,
		Key = key,
	}
end

RunService.RenderStepped:Connect(function()
	local t = Workspace:GetServerTimeNow()
	for id, b in bolts do
		local age = t - b.Born
		if age >= b.Life then
			JoeKeys.Sound("KeyImpact", b.Part.Position, 0.5)
			b.Part:Destroy()
			if b.Key then
				JoeKeys.Release(b.Key)
			end
			bolts[id] = nil
			boltCount -= 1
		else
			local cf = CFrame.lookAt(
				b.Origin + b.Dir * (b.Speed * math.max(0, age)),
				b.Origin + b.Dir * (b.Speed * age + 1)
			)
			b.Part.CFrame = cf
			if b.Key then
				b.Key:PivotTo(cf)
			end
		end
	end
end)

-- ───────────── bursts ─────────────
local function burst(pos: Vector3, color: Color3, count: number, speed: number, up: boolean)
	local n = math.floor(count * math.clamp(fxScale(), 0.2, 1))
	if n <= 0 then
		return
	end
	local anchor = part({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(pos) })
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.6, 1.3)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(if up then 35 else 180, if up then 35 else 180)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = anchor
	e:Emit(n)
	Debris:AddItem(anchor, 2)
end

local flashGui = Instance.new("ScreenGui")
flashGui.Name = "JupiterFlash"
flashGui.IgnoreGuiInset = true
flashGui.ResetOnSpawn = false
flashGui.DisplayOrder = 58
flashGui.Parent = player:WaitForChild("PlayerGui")
local flashFrame = Instance.new("Frame")
flashFrame.Size = UDim2.fromScale(1, 1)
flashFrame.BackgroundColor3 = Color3.fromRGB(255, 240, 210)
flashFrame.BackgroundTransparency = 1
flashFrame.BorderSizePixel = 0
flashFrame.Parent = flashGui

local function flash(seconds: number)
	-- reduced-effects: a soft, single, low-contrast tint instead of a full-screen flash
	local strong = fxScale() > 0.25
	flashFrame.BackgroundTransparency = if strong then 0.35 else 0.9
	TweenService:Create(flashFrame, TweenInfo.new(seconds), { BackgroundTransparency = 1 }):Play()
end

fx.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any, d: any, e: any, f: any)
	if kind == "Telegraph" then
		telegraph(a, b, c, d, e, f)
	elseif kind == "Projectile" then
		projectile(a, b, c, d, e)
	elseif kind == "Spawn" then
		burst(a + Vector3.new(0, 1, 0), GOLD, 30, 30, true)
	elseif kind == "Death" then
		burst(a + Vector3.new(0, 3, 0), GOLD, 45, 45, false)
		_ = b
	elseif kind == "Flash" then
		flash(a)
	elseif kind == "Burst" then -- generic: position, color, count, speed
		burst(a, b, c, d, e == true)
	end
	_ = f
end)
