--!strict
-- Boss Mateo presentation (client only): the cinematic entrance, the boss health bar, and every boss attack's
-- visuals (shockwaves, key rain, craters, portals, gravity lockdown ring, The Final Expedition structure,
-- possession silhouette). The server judges all damage; nothing here is authoritative.
-- LORE: Boss Mateo has no sword. Visuals are keys, gravity and gold-and-black corruption only.
-- Budgets: key rain <= 30 keys, rings <= 24 parts, expedition <= 60 parts; all pooled by destruction on a timer.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Jupiter"):WaitForChild("JupiterEventConfig"))
local BossRules = require(Shared:WaitForChild("Jupiter"):WaitForChild("BossRules"))
local Cine =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("JupiterCine") :: ModuleScript) :: any
local folder = ReplicatedStorage:WaitForChild("JupiterRemotes")
local fx = folder:WaitForChild("Fx") :: RemoteEvent
local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(240, 190, 80)
local DARK = Color3.fromRGB(14, 12, 18)
local CRIMSON = Color3.fromRGB(170, 20, 28)
local WHITE = Color3.fromRGB(236, 232, 226)
local O = Config.World.Origin
local ARENA = Vector3.new(O.X, O.Y, O.Z - 900)

local root = Instance.new("Folder")
root.Name = "JupiterBossFx"
root.Parent = Workspace

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end
local function shakeScale(): number
	return (player:GetAttribute("ShakeScale") :: number?) or 1
end

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = GOLD
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = root
	return p
end

local function burst(pos: Vector3, color: Color3, count: number, speed: number)
	local n = math.floor(count * math.clamp(fxScale(), 0.2, 1))
	if n <= 0 then
		return
	end
	local a = part({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(pos) })
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.7, 1.6)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Rate = 0
	e.Parent = a
	e:Emit(n)
	Debris:AddItem(a, 2.2)
end

local function dust(pos: Vector3, size: number)
	local n = math.floor(14 * math.clamp(fxScale(), 0.2, 1))
	local a = part({ Size = Vector3.one, Transparency = 1, CFrame = CFrame.new(pos) })
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(150, 84, 52))
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.3),
		NumberSequenceKeypoint.new(1, size),
	})
	e.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1.5, 3)
	e.Speed = NumberRange.new(10, 26)
	e.SpreadAngle = Vector2.new(80, 80)
	e.Rate = 0
	e.Parent = a
	e:Emit(n)
	Debris:AddItem(a, 4)
end

-- ───────────── screen effects ─────────────
local gui = Instance.new("ScreenGui")
gui.Name = "JupiterBossGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 57
gui.Parent = player:WaitForChild("PlayerGui")

local function frame(props: { [string]: any }, parent: Instance): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do
		(f :: any)[k] = v
	end
	f.Parent = parent
	return f
end
local function text(props: { [string]: any }, parent: Instance): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = WHITE
	for k, v in props do
		(t :: any)[k] = v
	end
	t.Parent = parent
	return t
end

local flash = frame({
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 240, 210),
	BackgroundTransparency = 1,
	ZIndex = 30,
}, gui)
local function doFlash(seconds: number)
	flash.BackgroundTransparency = if fxScale() > 0.25 then 0.3 else 0.9
	TweenService:Create(flash, TweenInfo.new(seconds), { BackgroundTransparency = 1 }):Play()
end

local dim: ColorCorrectionEffect? = nil
local function doDim(seconds: number)
	local effect = dim
	if not effect then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "JupiterBossDim"
		created.Parent = Lighting
		dim = created
		effect = created
	end
	local e = effect :: ColorCorrectionEffect
	TweenService:Create(
		e,
		TweenInfo.new(0.5),
		{ Brightness = -0.22, Contrast = 0.15, TintColor = Color3.fromRGB(255, 205, 190) }
	):Play()
	task.delay(seconds, function()
		if dim == e and e.Parent then
			TweenService:Create(
				e,
				TweenInfo.new(1.0),
				{ Brightness = 0, Contrast = 0, TintColor = Color3.new(1, 1, 1) }
			):Play()
		end
	end)
end

local shakeUntil, shakeAmp = 0, 0
local shaking = false
local function shake(amount: number, seconds: number, pos: Vector3?)
	local cam = Workspace.CurrentCamera
	local scale = shakeScale()
	if pos and cam then
		local d = (cam.CFrame.Position - pos).Magnitude
		scale *= math.clamp(1 - d / 500, 0.08, 1) -- far thumps are quiet
	end
	shakeAmp = math.max(shakeAmp, amount * scale)
	shakeUntil = math.max(shakeUntil, os.clock() + seconds)
end

-- ───────────── boss health bar ─────────────
local barRoot = frame({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0.025),
	Size = UDim2.fromOffset(880, 74),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
local nameLabel = text({
	Size = UDim2.new(1, 0, 0, 28),
	Text = "MATEO O ALGO",
	TextSize = 26,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextStrokeTransparency = 0.4,
}, barRoot)
local phaseLabel = text({
	Position = UDim2.new(1, 0, 0, 6),
	AnchorPoint = Vector2.new(1, 0),
	Size = UDim2.fromOffset(420, 20),
	Text = "",
	TextSize = 14,
	Font = Enum.Font.GothamBold,
	TextColor3 = GOLD,
	TextXAlignment = Enum.TextXAlignment.Right,
}, barRoot)
local barBack = frame(
	{ Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = DARK },
	barRoot
)
local barStroke = Instance.new("UIStroke")
barStroke.Color = Color3.fromRGB(150, 112, 40)
barStroke.Thickness = 2
barStroke.Parent = barBack
local barGhost = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = CRIMSON }, barBack)
local barFill = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = GOLD }, barBack)
Instance.new("UIGradient", barFill).Color =
	ColorSequence.new(Color3.fromRGB(255, 226, 150), Color3.fromRGB(190, 120, 30))
for _, mark in { BossRules.Phase2At, BossRules.Phase3At } do
	frame({
		Position = UDim2.fromScale(mark, -0.2),
		Size = UDim2.new(0, 2, 1.4, 0),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.35,
	}, barBack)
end
local subLabel = text({
	Position = UDim2.fromOffset(0, 54),
	Size = UDim2.new(1, 0, 0, 18),
	Text = "",
	TextSize = 14,
	Font = Enum.Font.GothamBold,
	TextColor3 = Color3.fromRGB(190, 150, 70),
	TextXAlignment = Enum.TextXAlignment.Left,
}, barRoot)

local ghost = 1.0
local storyHideBar = false

-- ───────────── title card ─────────────
local card = text({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.4),
	Size = UDim2.fromOffset(1100, 100),
	Text = "",
	TextSize = 84,
	TextTransparency = 1,
	TextStrokeTransparency = 1,
	ZIndex = 40,
}, gui)
local cardSub = text({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.4),
	Size = UDim2.fromOffset(1100, 40),
	Text = "",
	TextSize = 30,
	Font = Enum.Font.GothamBold,
	TextColor3 = GOLD,
	TextTransparency = 1,
	ZIndex = 40,
}, gui)
cardSub.Position = UDim2.new(0.5, 0, 0.4, 70)
local function showTitle()
	card.Text = (folder:GetAttribute("BossName") :: string?) or Config.Boss.Name
	cardSub.Text = (folder:GetAttribute("BossTitle") :: string?) or Config.Boss.Title
	card.TextTransparency, cardSub.TextTransparency = 1, 1
	card.TextStrokeTransparency = 1
	TweenService
		:Create(card, TweenInfo.new(0.5), { TextTransparency = 0, TextStrokeTransparency = 0.3 })
		:Play()
	TweenService:Create(cardSub, TweenInfo.new(0.8), { TextTransparency = 0 }):Play()
	task.delay(4, function()
		TweenService
			:Create(card, TweenInfo.new(1), { TextTransparency = 1, TextStrokeTransparency = 1 })
			:Play()
		TweenService:Create(cardSub, TweenInfo.new(1), { TextTransparency = 1 }):Play()
	end)
end

-- ───────────── attack visuals ─────────────
local function bossModel(): Model?
	local m = Workspace:FindFirstChild("MateoBoss")
	return if m and m:IsA("Model") then m else nil
end

local function shockwave(pos: Vector3, radius: number, seconds: number)
	local ring = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 4, 4),
		CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 0.2,
	})
	TweenService:Create(
		ring,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(2, radius * 2, radius * 2), Transparency = 1 }
	):Play()
	Debris:AddItem(ring, seconds + 0.2)
	dust(pos, radius * 0.4)
end

local function crater(pos: Vector3, radius: number)
	local disc = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, radius * 1.6, radius * 1.6),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = DARK,
		Material = Enum.Material.Basalt,
		Transparency = 0.1,
	})
	local rim = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.35, radius * 1.9, radius * 1.9),
		CFrame = disc.CFrame * CFrame.new(-0.02, 0, 0),
		Transparency = 0.5,
	})
	TweenService:Create(rim, TweenInfo.new(5), { Transparency = 1 }):Play()
	TweenService:Create(disc, TweenInfo.new(6), { Transparency = 1 }):Play()
	Debris:AddItem(disc, 6.3)
	Debris:AddItem(rim, 5.3)
	shockwave(pos, radius * 1.3, 0.5)
	burst(pos + Vector3.new(0, 2, 0), GOLD, 40, 50)
	local l = Instance.new("PointLight")
	l.Color = GOLD
	l.Range = 60
	l.Brightness = 6
	l.Parent = rim
	TweenService:Create(l, TweenInfo.new(0.5), { Brightness = 0 }):Play()
end

local function keyShape(parent: Instance, cf: CFrame, scale: number): Part
	local shaft = part({ Size = Vector3.new(0.9, 0.9, 9) * scale, CFrame = cf })
	shaft.Parent = parent
	local bow = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.7, 4, 4) * scale,
		CFrame = cf * CFrame.new(0, 0, -5.5 * scale) * CFrame.Angles(0, math.rad(90), 0),
	})
	bow.Parent = parent
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = shaft, bow
	w.Parent = bow
	shaft.Anchored, bow.Anchored = true, true
	w:Destroy()
	return shaft
end

-- keys gather high above, hover rotating, then strike one after another (times match the server's impacts)
local function keyRain(points: { Vector3 }, interval: number, kind: string)
	local lead = if kind == "execution" then 1.6 else 1.8
	local scale = if kind == "execution" then 0.8 else 2.6
	local count = math.min(#points, 30)
	local t0 = os.clock()
	local keys: { { Model: Model, Pos: Vector3, Spin: number } } = {}
	for i = 1, count do
		local p = points[i]
		local m = Instance.new("Model")
		m.Name = "RainKey"
		m.Parent = root
		local hover = p + Vector3.new(0, 150 + (i % 5) * 12, 0)
		local pivot = CFrame.new(hover) * CFrame.Angles(math.rad(90), 0, 0)
		keyShape(m, pivot, scale)
		m.PrimaryPart = m:FindFirstChildOfClass("Part")
		table.insert(keys, { Model = m, Pos = p, Spin = math.random() * 6 })
	end
	task.spawn(function()
		-- gather: rotate in place until it is each key's turn to fall
		while os.clock() - t0 < lead do
			for i, k in keys do
				if k.Model.Parent then
					local p = k.Pos
					local hover = p + Vector3.new(0, 150 + (i % 5) * 12, 0)
					k.Model:PivotTo(
						CFrame.new(hover)
							* CFrame.Angles(math.rad(90), 0, (os.clock() - t0) * 3 + k.Spin)
					)
				end
			end
			task.wait(1 / 30)
		end
		for i, k in keys do
			task.delay((i - 1) * interval, function()
				if not k.Model.Parent then
					return
				end
				local from = k.Model:GetPivot().Position
				for s = 1, 6 do
					k.Model:PivotTo(
						CFrame.new(from:Lerp(k.Pos, s / 6)) * CFrame.Angles(math.rad(90), 0, 0)
					)
					task.wait(0.03)
				end
				k.Model:Destroy()
				if kind == "orbital" then
					crater(k.Pos, 18)
				else
					burst(k.Pos + Vector3.new(0, 1, 0), GOLD, 22, 38)
					dust(k.Pos, 8)
				end
			end)
		end
	end)
	task.delay(lead + count * interval + 1, function()
		for _, k in keys do
			if k.Model.Parent then
				k.Model:Destroy()
			end
		end
	end)
end

local function portal(pos: Vector3, seconds: number)
	local ring = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.8, 2, 2),
		CFrame = CFrame.new(pos + Vector3.new(0, 10, 0))
			* CFrame.Angles(0, math.rad(math.random(0, 180)), 0),
		Transparency = 0.1,
	})
	TweenService
		:Create(
			ring,
			TweenInfo.new(0.8, Enum.EasingStyle.Back),
			{ Size = Vector3.new(0.8, 22, 22) }
		)
		:Play()
	local inner = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.9, 1, 1),
		CFrame = ring.CFrame,
		Color = DARK,
		Material = Enum.Material.SmoothPlastic,
	})
	TweenService
		:Create(
			inner,
			TweenInfo.new(0.8, Enum.EasingStyle.Back),
			{ Size = Vector3.new(0.9, 19, 19) }
		)
		:Play()
	local l = Instance.new("PointLight")
	l.Color = GOLD
	l.Range = 50
	l.Brightness = 3
	l.Parent = ring
	burst(pos + Vector3.new(0, 4, 0), GOLD, 30, 20)
	task.delay(seconds, function()
		TweenService:Create(ring, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		TweenService:Create(inner, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		Debris:AddItem(ring, 0.6)
		Debris:AddItem(inner, 0.6)
	end)
end

local lockdownParts: { Part } = {}
local function lockdown(center: Vector3, radius: number, seconds: number)
	for _, p in lockdownParts do
		p:Destroy()
	end
	table.clear(lockdownParts)
	local n = 24
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local k = part({
			Size = Vector3.new(3, 60, 3),
			CFrame = CFrame.new(
				center + Vector3.new(math.cos(a) * radius, 30, math.sin(a) * radius)
			),
			Transparency = 0.15,
		})
		k:SetAttribute("Angle", a)
		table.insert(lockdownParts, k)
	end
	local zone = part({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, Config.Boss.LockdownRadius * 2, Config.Boss.LockdownRadius * 2),
		CFrame = CFrame.new(center + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 0.6,
		Color = CRIMSON,
	})
	table.insert(lockdownParts, zone)
	local t0 = os.clock()
	local c: RBXScriptConnection
	c = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > seconds + 0.8 then
			c:Disconnect()
			for _, p in lockdownParts do
				p:Destroy()
			end
			table.clear(lockdownParts)
			return
		end
		for _, p in lockdownParts do
			local a = p:GetAttribute("Angle") :: number?
			if a then
				local ang = a + t * 0.9
				local r = radius * (1 - 0.06 * math.sin(t * 2))
				p.CFrame = CFrame.new(
					center
						+ Vector3.new(
							math.cos(ang) * r,
							30 + math.sin(t * 3 + a) * 8,
							math.sin(ang) * r
						)
				)
			else
				p.Transparency = 0.45 + 0.25 * math.sin(t * 6)
			end
		end
	end)
end

local expedition: { Part } = {}
local function finalExpedition(center: Vector3, seconds: number)
	for _, p in expedition do
		p:Destroy()
	end
	table.clear(expedition)
	local rng = Random.new(7)
	local n = if fxScale() > 0.5 then 60 else 28
	for i = 1, n do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(0, 180) ^ 0.9
		local p = part({
			Size = Vector3.new(rng:NextNumber(3, 9), rng:NextNumber(30, 90), rng:NextNumber(3, 9)),
			CFrame = CFrame.new(
				center + Vector3.new(math.cos(a) * r, 380 + (i % 7) * 10, math.sin(a) * r)
			) * CFrame.Angles(0, a, rng:NextNumber(-0.4, 0.4)),
			Transparency = 0.1,
		})
		p:SetAttribute("Y0", p.Position.Y)
		table.insert(expedition, p)
	end
	-- mark the shelters
	for _, s in CollectionService:GetTagged("JupiterShelter") do
		local h = Instance.new("Highlight")
		h.FillColor = Color3.fromRGB(120, 255, 200)
		h.FillTransparency = 0.75
		h.OutlineColor = Color3.fromRGB(120, 255, 200)
		h.Adornee = s
		h.Parent = s
		Debris:AddItem(h, seconds + 2)
	end
	local t0 = os.clock()
	local c: RBXScriptConnection
	c = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > seconds + 0.5 then
			c:Disconnect()
			for _, p in expedition do
				p:Destroy()
			end
			table.clear(expedition)
			return
		end
		local k = math.clamp(t / seconds, 0, 1)
		for _, p in expedition do
			local y0 = p:GetAttribute("Y0") :: number
			local target = ARENA.Y + 40 + (y0 - O.Y - 380) * 0.2
			p.Position = Vector3.new(p.Position.X, y0 + (target - y0) * (k * k), p.Position.Z)
		end
	end)
end

local silhouette: Model? = nil
local function possession(seconds: number)
	local boss = bossModel()
	if not boss then
		return
	end
	if silhouette then
		silhouette:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "PossessionSilhouette"
	local base = boss:GetPivot()
	local back = base * CFrame.new(0, 12, 46)
	local function limb(size: Vector3, off: Vector3): Part
		return part({
			Size = size,
			CFrame = back * CFrame.new(off),
			Color = Color3.new(0, 0, 0),
			Material = Enum.Material.ForceField,
			Transparency = 0.25,
		})
	end
	for _, p in
		{
			limb(Vector3.new(9, 14, 5), Vector3.new(0, 0, 0)),
			limb(Vector3.new(6, 6, 6), Vector3.new(0, 11, 0)),
			limb(Vector3.new(3, 12, 3), Vector3.new(-7, 0, 0)),
			limb(Vector3.new(3, 12, 3), Vector3.new(7, 0, 0)),
			limb(Vector3.new(3.4, 14, 3.4), Vector3.new(-2.5, -13, 0)),
			limb(Vector3.new(3.4, 14, 3.4), Vector3.new(2.5, -13, 0)),
		}
	do
		p.Parent = m
	end
	for _, side in { -1, 1 } do
		part({
			Size = Vector3.new(1.2, 0.5, 0.3),
			CFrame = back * CFrame.new(side * 1.4, 11.4, -3.1),
		}).Parent =
			m
	end
	m.Parent = root
	silhouette = m
	local t0 = os.clock()
	task.spawn(function()
		while m.Parent and os.clock() - t0 < seconds do
			for _, d in m:GetChildren() do
				if d:IsA("BasePart") and d.Material == Enum.Material.ForceField then
					d.Transparency = 0.15 + math.random() * 0.4
				end
			end
			task.wait(0.12)
		end
		if m.Parent then
			m:Destroy()
		end
		silhouette = nil
	end)
	doDim(seconds)
end

local function wave(origin: Vector3, dir: Vector3, length: number, width: number, speed: number)
	local w = part({
		Size = Vector3.new(width, 26, 5),
		CFrame = CFrame.lookAt(
			origin + Vector3.new(0, 13, 0),
			origin + dir * 10 + Vector3.new(0, 13, 0)
		),
		Color = WHITE,
		Transparency = 0.1,
	})
	local g =
		part({ Size = Vector3.new(width * 1.3, 32, 9), CFrame = w.CFrame, Transparency = 0.6 })
	local t0 = os.clock()
	local c: RBXScriptConnection
	c = RunService.RenderStepped:Connect(function()
		local d = (os.clock() - t0) * speed
		if d >= length then
			c:Disconnect()
			w:Destroy()
			g:Destroy()
			return
		end
		local cf = CFrame.lookAt(
			origin + dir * d + Vector3.new(0, 13, 0),
			origin + dir * (d + 10) + Vector3.new(0, 13, 0)
		)
		w.CFrame, g.CFrame = cf, cf
	end)
	doFlash(0.25)
end

-- ───────────── entrance cinematic ─────────────
local introToken = 0
local function intro(startServerTime: number, seconds: number)
	introToken += 1
	local mine = introToken
	storyHideBar = true
	local function elapsed(): number
		return Workspace:GetServerTimeNow() - startServerTime
	end
	local cathedral = ARENA + Vector3.new(0, 110, -250)
	local stand = ARENA + Vector3.new(0, 36, 190)
	Cine.Shot(function(t)
		local e = math.max(elapsed(), t)
		local boss = bossModel()
		if e < 7 then
			-- the Cathedral, shaking; the camera drifts slowly closer
			local k = e / 7
			return CFrame.lookAt(stand:Lerp(stand + Vector3.new(0, 4, -50), k), cathedral), 62
		elseif e < 14 and boss then
			-- the giant walks out of the dust: a low angle that follows him
			local p = boss:GetPivot().Position
			return CFrame.lookAt(p + Vector3.new(34, -6, 120), p + Vector3.new(0, 16, 0)), 58
		elseif e < 18 and boss then
			-- close on the helmet as the eyes light
			local head = boss:FindFirstChild("Head") :: BasePart?
			local p = if head
				then head.Position
				else boss:GetPivot().Position + Vector3.new(0, 28, 0)
			local look = boss:GetPivot().LookVector
			look = Vector3.new(look.X, 0, look.Z).Unit
			return CFrame.lookAt(p + look * 78 + Vector3.new(14, 4, 0), p), 34
		end
		local p = if boss then boss:GetPivot().Position else cathedral
		return CFrame.lookAt(p + Vector3.new(-40, 22, 150), p + Vector3.new(0, 18, 0)), 66
	end, seconds + 4, 0.1)
	-- scripted beats (bound to the server clock so late joiners stay in sync)
	task.spawn(function()
		local beats = {
			{ 3.5, "thump" },
			{ 5.5, "bolt" },
			{ 8, "step" },
			{ 10, "step" },
			{ 12, "step" },
			{ 14.5, "eyes" },
			{ 18.5, "shock" },
			{ 19.5, "title" },
		}
		for _, b in beats do
			while elapsed() < b[1] do
				if mine ~= introToken then
					return
				end
				task.wait(0.05)
			end
			local boss = bossModel()
			local pos = if boss then boss:GetPivot().Position else ARENA + Vector3.new(0, 0, -250)
			if b[2] == "thump" then
				shake(0.6, 3, ARENA)
				dust(ARENA + Vector3.new(0, 4, -240), 60)
			elseif b[2] == "bolt" then
				doFlash(0.3)
				burst(ARENA + Vector3.new(0, 4, -220), GOLD, 80, 70)
				shake(1, 0.5, ARENA)
			elseif b[2] == "step" then
				shake(0.5, 0.4, pos)
			elseif b[2] == "eyes" then
				doFlash(0.25)
			elseif b[2] == "shock" then
				shockwave(Vector3.new(pos.X, ARENA.Y + 2, pos.Z), 120, 1.0)
				doFlash(0.4)
				shake(1.6, 1.2, pos)
			elseif b[2] == "title" then
				showTitle()
			end
		end
	end)
	task.delay(seconds, function()
		if mine == introToken then
			Cine.End()
			storyHideBar = false
		end
	end)
end

-- ───────────── event routing ─────────────
fx.OnClientEvent:Connect(function(kind: string, sub: any, a: any, b: any, c: any, d: any)
	if kind == "Shake" then
		shake(sub, a, b)
		return
	end
	if kind ~= "Boss" then
		return
	end
	if sub == "Dim" then
		doDim(a)
	elseif sub == "Wave" then
		wave(a, b, c, d, 520)
	elseif sub == "Shockwave" then
		shockwave(a, b, c)
	elseif sub == "KeyRain" then
		keyRain(a, b, c)
	elseif sub == "Portal" then
		portal(a, b)
	elseif sub == "Crater" then
		crater(a, b)
	elseif sub == "Lockdown" then
		lockdown(a, b, c)
	elseif sub == "FinalExpedition" then
		finalExpedition(a, b)
	elseif sub == "Possession" then
		possession(a)
	elseif sub == "Phase" then
		doFlash(0.4)
		shake(1, 1)
	elseif sub == "Flash" then
		doFlash(a)
	elseif sub == "Intro" then
		intro(a, b)
	end
end)

-- ───────────── per-frame: bar, camera shake ─────────────
RunService.RenderStepped:Connect(function(dt)
	local frac = folder:GetAttribute("BossHealth") :: number?
	if frac and not storyHideBar then
		barRoot.Visible = true
		local name = (folder:GetAttribute("BossName") :: string?) or Config.Boss.Name
		nameLabel.Text = name
		local phase = (folder:GetAttribute("BossPhase") :: number?) or 1
		phaseLabel.Text = BossRules.PhaseNames[phase] or ""
		subLabel.Text = (folder:GetAttribute("BossTitle") :: string?) or Config.Boss.Title
		barFill.Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1)
		ghost = math.max(frac, ghost - dt * 0.12) -- the crimson trail drains behind the real bar
		barGhost.Size = UDim2.fromScale(math.clamp(ghost, 0, 1), 1)
	else
		barRoot.Visible = false
		ghost = 1
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and not Cine.IsActive() then
		local left = shakeUntil - os.clock()
		if left > 0 and shakeAmp > 0 then
			local k = shakeAmp * math.min(1, left)
			hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
			shaking = true
		elseif shaking then
			shaking = false
			shakeAmp = 0
			hum.CameraOffset = Vector3.zero
		end
	end
end)

-- the server's Reset (cleanup) drops everything this script owns
local event = folder:WaitForChild("Event") :: RemoteEvent
event.OnClientEvent:Connect(function(kind: string)
	if kind == "Reset" then
		Cine.End()
		storyHideBar = false
		introToken += 1
		for _, c in root:GetChildren() do
			c:Destroy()
		end
		table.clear(lockdownParts)
		table.clear(expedition)
		silhouette = nil
		if dim then
			dim.Brightness, dim.Contrast, dim.TintColor = 0, 0, Color3.new(1, 1, 1)
		end
		card.TextTransparency, cardSub.TextTransparency = 1, 1
		barRoot.Visible = false
	end
end)
