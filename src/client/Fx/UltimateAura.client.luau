--!strict
-- Extra layers over every character's ultimate, on top of their own cinematics: a build-up while they transform,
-- a blast at the pop, and an aura for as long as they stay awakened. Presentation only.
-- Layering follows common battlegrounds VFX (converging streaks -> flash, rings, pillar, debris -> lingering aura)
-- using built-in textures.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Lib = script.Parent:WaitForChild("Lib")
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
local HitFx = require(Lib:WaitForChild("HitFx") :: ModuleScript) :: any
local Lightning = require(Lib:WaitForChild("Lightning") :: ModuleScript) :: any
local TexFx = require(Lib:WaitForChild("TexFx") :: ModuleScript) :: any

local Streamers = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Streamers")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local rng = Random.new()
local UP = Vector3.yAxis

type Style = { Color: Color3, Second: Color3, Signature: string }
local STYLES: { [string]: Style } = {
	ishow_speed = {
		Color = Color3.fromRGB(255, 20, 45),
		Second = Color3.fromRGB(25, 0, 8),
		Signature = "lightning",
	},
	kai_cenat = {
		Color = Color3.fromRGB(165, 80, 255),
		Second = Color3.fromRGB(255, 200, 70),
		Signature = "orbit",
	},
	caseoh = {
		Color = Color3.fromRGB(255, 120, 25),
		Second = Color3.fromRGB(255, 220, 120),
		Signature = "rubble",
	},
	joe = {
		Color = Color3.fromRGB(255, 200, 45),
		Second = Color3.fromRGB(255, 245, 200),
		Signature = "spiral",
	},
	cuffem = {
		Color = Color3.fromRGB(60, 230, 105),
		Second = Color3.fromRGB(210, 255, 120),
		Signature = "bass",
	},
}

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function neon(size: Vector3, cf: CFrame, color: Color3, life: number): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = Workspace
	Debris:AddItem(p, life)
	return p
end

local function tween(
	i: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?
)
	TweenService:Create(
		i,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goal
	):Play()
end

-- A flat ring on the ground that grows (or closes in) and fades.
local function ring(pos: Vector3, color: Color3, from: number, to: number, seconds: number)
	local p =
		neon(Vector3.new(from, from, 0.2), CFrame.lookAt(pos, pos + UP), color, seconds + 0.05)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://3270017" -- Roblox's classic torus
	mesh.Scale = Vector3.new(from, from, 1.5)
	mesh.Parent = p
	tween(mesh, seconds, { Scale = Vector3.new(to, to, 0.4) })
	tween(p, seconds, { Transparency = 1 }, Enum.EasingStyle.Linear)
end

-- Streak flying into the body: energy being drawn in.
local function gather(at: Vector3, color: Color3, reach: number)
	local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 1), rng:NextNumber(-1, 1))
	if dir.Magnitude < 0.1 then
		return
	end
	dir = dir.Unit
	local from = at + dir * reach
	local p = neon(Vector3.new(0.18, 0.18, 3), CFrame.lookAt(from, at), color, 0.3)
	tween(p, 0.25, {
		CFrame = CFrame.lookAt(at + dir * 1.5, at),
		Size = Vector3.new(0.05, 0.05, 0.5),
	}, Enum.EasingStyle.Quart)
end

local function emitter(
	parent: Instance,
	texture: string,
	color: Color3,
	rate: number,
	props: { [string]: any }
): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/" .. texture
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = rate * fxScale()
	e.Rotation = NumberRange.new(0, 360)
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- Rising embers and a soft glow on the body. Returns what to destroy to end it.
local function aura(root: BasePart, style: Style, strength: number): { Instance }
	local at = Instance.new("Attachment")
	at.Position = Vector3.new(0, -2.2, 0)
	at.Parent = root
	emitter(at, "fire_main.dds", style.Color, 14 * strength, {
		Lifetime = NumberRange.new(0.5, 0.8),
		Speed = NumberRange.new(5, 9),
		SpreadAngle = Vector2.new(35, 35),
		Size = NumberSequence.new(2.4 * strength, 0),
		Transparency = NumberSequence.new(0.5, 1),
		ZOffset = -1,
	})
	emitter(at, "fire_sparks_main.dds", style.Second, 20 * strength, {
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(6, 14),
		SpreadAngle = Vector2.new(45, 45),
		Size = NumberSequence.new(0.9, 0),
		Brightness = 3,
	})
	local light = Instance.new("PointLight")
	light.Color = style.Color
	light.Brightness = 2 * strength
	light.Range = 14
	light.Shadows = false
	light.Parent = root
	return { at, light }
end

-- The thing only this character does while building up.
local function signature(root: BasePart, style: Style, u: number, tick: number)
	local pos = root.Position
	local feet = pos - Vector3.new(0, 2.8, 0)
	if style.Signature == "lightning" then
		for _ = 1, 1 + math.floor(u * 3) do
			local a = rng:NextUnitVector() * (3 + 3 * u)
			Lightning.Bolt(
				pos + a,
				pos + a * 0.3,
				0.2,
				0.8,
				if rng:NextNumber() < 0.6 then style.Color else style.Second
			)
		end
		if tick % 4 == 0 then
			Lightning.Bolt(
				pos + Vector3.new(rng:NextNumber(-8, 8), 22, rng:NextNumber(-8, 8)),
				feet,
				0.4,
				1.4,
				if rng:NextNumber() < 0.6 then style.Color else style.Second
			)
		end
	elseif style.Signature == "orbit" then
		for i = 0, 2 do
			local a = tick * 0.55 + i * math.pi * 2 / 3
			local p = pos
				+ Vector3.new(math.cos(a), math.sin(tick * 0.3 + i) * 0.7, math.sin(a))
					* (3 + 2 * u)
			local orb = neon(
				Vector3.one * (0.5 + 0.5 * u),
				CFrame.new(p),
				if i == 0 then style.Second else style.Color,
				0.35
			)
			orb.Shape = Enum.PartType.Ball
			tween(orb, 0.35, { Size = Vector3.one * 0.05, Transparency = 1 })
		end
	elseif style.Signature == "rubble" then
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(3, 6 + 6 * u)
		local s = rng:NextNumber(0.4, 1.4)
		local rock = neon(
			Vector3.one * s,
			CFrame.new(feet + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)),
			Color3.fromRGB(110, 100, 90),
			1.1
		)
		rock.Material = Enum.Material.Slate
		tween(rock, 1.1, {
			CFrame = rock.CFrame
				* CFrame.new(0, rng:NextNumber(4, 9), 0)
				* CFrame.Angles(1.5, 2, 0.5),
			Transparency = 0.6,
		})
		if tick % 3 == 0 then
			HitFx.Dust(feet, 1 + u)
		end
	elseif style.Signature == "spiral" then
		for i = 0, 1 do
			local a = tick * 0.7 + i * math.pi
			local h = (tick % 14) / 14 * 7
			local p = feet + Vector3.new(math.cos(a) * 3, h, math.sin(a) * 3)
			local mote = neon(
				Vector3.new(0.35, 0.9, 0.35),
				CFrame.new(p),
				if i == 0 then style.Color else style.Second,
				0.6
			)
			tween(mote, 0.6, { Size = Vector3.new(0.05, 0.2, 0.05), Transparency = 1 })
		end
	elseif style.Signature == "bass" then
		if tick % 4 == 0 then -- thump rings on the beat
			ring(feet + Vector3.new(0, 0.2, 0), style.Color, 3, 14 + 16 * u, 0.45)
			if player.Character and (player.Character:GetPivot().Position - pos).Magnitude < 40 then
				ImpactFrame.Shake(0.8 + u)
			end
		end
	end
end

local function pop(model: Model, root: BasePart, style: Style, id: string)
	local pos = root.Position
	local feet = pos - Vector3.new(0, 2.8, 0)
	ImpactFrame.For(id).At(pos, 110, 2)
	SoundKit.Play("ult_pop", pos)
	HitFx.Burst(pos, style.Color, 2.5)
	HitFx.Burst(feet + Vector3.new(0, 1, 0), style.Second, 2)
	HitFx.Crater(feet, 2)
	-- textured layers in the character's colour
	TexFx.Burst(pos, 34, style.Color, 0.55)
	TexFx.Glint(pos, 55, style.Second, 0.6)
	TexFx.Shockwave(feet, 80, style.Color, 0.8)
	TexFx.Shockwave(feet + UP * 0.1, 48, style.Second, 0.55)
	TexFx.Fire(pos, 7, style.Color, 24)
	TexFx.Smoke(feet + UP, 10, style.Color:Lerp(Color3.fromRGB(90, 85, 95), 0.7), 20)
	for _ = 1, math.floor(8 * fxScale()) do
		TexFx.Glint(
			pos + rng:NextUnitVector() * rng:NextNumber(6, 16),
			rng:NextNumber(5, 12),
			style.Second,
			0.8
		)
	end
	local camera = Workspace.CurrentCamera
	if camera and (camera.CFrame.Position - pos).Magnitude <= 110 then
		TexFx.SpeedLines(style.Second, 0.5)
	end
	-- pillar of light
	local pillar = neon(
		Vector3.new(60, 7, 7),
		CFrame.new(feet + UP * 30) * CFrame.Angles(0, 0, math.pi / 2),
		style.Second,
		0.8
	)
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Transparency = 0.25
	tween(pillar, 0.75, { Size = Vector3.new(60, 0.2, 0.2), Transparency = 1 })
	for i = 0, 2 do
		task.delay(i * 0.12, function()
			ring(
				feet + Vector3.new(0, 0.3 + i, 0),
				if i == 1 then style.Second else style.Color,
				4,
				55 - i * 10,
				0.6
			)
		end)
	end
	if style.Signature == "lightning" then
		for _ = 1, 12 do
			local a = rng:NextNumber(0, math.pi * 2)
			Lightning.Bolt(
				pos,
				feet + Vector3.new(math.cos(a) * 20, 0, math.sin(a) * 20),
				0.45,
				1.8,
				if rng:NextNumber() < 0.6 then style.Color else style.Second
			)
		end
	end
	model:SetAttribute("UltPopped", os.clock()) -- local marker, handy when testing
end

local running: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local auras: { [Model]: { Instance } } = setmetatable({}, { __mode = "k" }) :: any

local function transform(model: Model, duration: number?)
	local id = model:GetAttribute("StreamerId")
	local style = if type(id) == "string" then STYLES[id] else nil
	local root = model:FindFirstChild("HumanoidRootPart")
	local module = if type(id) == "string" then Streamers:FindFirstChild(id) else nil
	if
		not style
		or not root
		or not root:IsA("BasePart")
		or not module
		or not module:IsA("ModuleScript")
	then
		return
	end
	local timing = (require(module) :: any).Awakening
	-- Speed's 22 s cinematic flashes at design second 20 (Awakening.client T_FLASH), scaled to the real duration
	local popTime: number = if timing then timing.PopTime else (duration or 22) * 20 / 22
	local token = (running[model] or 0) + 1
	running[model] = token
	-- Speed stays completely clean until he has finished the apple (design second 7.4 of the 20 before the pop)
	local quiet = if id == "ishow_speed" then popTime * 7.4 / 20 else 0
	local length = if id == "cuffem" then 2.5 else 4 -- the riser's peak lands on the pop
	task.delay(math.max(0, popTime - length), function()
		if running[model] == token and model:GetAttribute("State") == "Awakening" then
			local rise =
				SoundKit.Play(if id == "cuffem" then "monster_build" else "ult_build", root)
			if rise then
				model:GetAttributeChangedSignal("State"):Once(function()
					rise:Destroy() -- interrupted, or the transformation is over
				end)
			end
		end
	end)
	task.spawn(function()
		local started = os.clock()
		local tick = 0
		task.wait(quiet)
		if running[model] ~= token or model:GetAttribute("State") ~= "Awakening" and quiet > 0 then
			return
		end
		local build = aura(root, style, 1)
		while running[model] == token and root.Parent do
			local u = (os.clock() - started) / popTime
			if u >= 1 then
				pop(model, root, style, id :: string)
				break
			end
			-- interrupted before the pop
			if u > 0.1 and model:GetAttribute("State") ~= "Awakening" then
				break
			end
			tick += 1
			for _ = 1, math.floor((1 + 4 * u * u) * fxScale()) do
				gather(
					root.Position,
					if rng:NextNumber() < 0.5 then style.Color else style.Second,
					9 + 6 * u
				)
			end
			if tick % 8 == 0 then -- rings closing in
				ring(root.Position - Vector3.new(0, 2.6, 0), style.Color, 22, 3, 0.6)
			end
			signature(root, style, u, tick)
			if tick % 5 == 0 then
				TexFx.Glint(root.Position + rng:NextUnitVector() * 4, 3 + 9 * u, style.Second, 0.35)
				TexFx.Fire(root.Position - UP * 2.4, 1.5 + 3 * u, style.Color, 5)
			end
			task.wait(0.09)
		end
		for _, i in build do
			i:Destroy()
		end
	end)
end

-- The aura that stays while awakened.
local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function refresh()
		local id = model:GetAttribute("StreamerId")
		local style = if type(id) == "string" then STYLES[id] else nil
		local root = model:FindFirstChild("HumanoidRootPart")
		local on = model:GetAttribute("Awakened") == true
		if on and not auras[model] and style and root and root:IsA("BasePart") then
			auras[model] = aura(root, style, 0.55)
		elseif not on and auras[model] then
			for _, i in auras[model] do
				i:Destroy()
			end
			auras[model] = nil
		end
	end
	model:GetAttributeChangedSignal("Awakened"):Connect(refresh)
	refresh()
end

Fx.OnClientEvent:Connect(function(kind: unknown, model: unknown, duration: unknown)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return
	end
	if kind == "Awaken" then
		transform(model, if type(duration) == "number" then duration else nil)
	elseif kind == "AwakenEnd" then
		running[model] = (running[model] or 0) + 1
	end
end)

CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, model in CollectionService:GetTagged("CombatEntity") do
	watch(model)
end
