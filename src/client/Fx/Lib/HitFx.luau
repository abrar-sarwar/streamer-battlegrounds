--!strict
-- Shared hit, ground and swing effects. Local presentation only; every instance cleans itself up.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local DebrisPool = require(script.Parent:WaitForChild("DebrisPool"))

local player = Players.LocalPlayer
local HitFx = {}

local rng = Random.new()
local WHITE = Color3.new(1, 1, 1)
local SPARK = Color3.fromRGB(255, 196, 60)
local EMBER = Color3.fromRGB(255, 122, 30)
local OUT = Enum.EasingDirection.Out

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function part(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = material
	p.Color = color
	p.Size = size
	p.CFrame = cf
	return p
end

-- A pointed streak (a stretched sphere mesh tapers at both ends) that shoots outward and thins away.
local function needle(
	from: Vector3,
	dir: Vector3,
	length: number,
	width: number,
	color: Color3,
	life: number
)
	local p = part(
		Vector3.new(width, width, length),
		CFrame.lookAt(from, from + dir),
		color,
		Enum.Material.Neon
	)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.Parent = Workspace
	local info = TweenInfo.new(life, Enum.EasingStyle.Quart, OUT)
	TweenService:Create(p, info, { CFrame = p.CFrame + dir * length * 1.1 }):Play()
	TweenService
		:Create(mesh, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Scale = Vector3.new(0, 0, 0.6),
		})
		:Play()
	Debris:AddItem(p, life + 0.03)
end

-- Contact spark: uneven needles in the plane facing the camera, biased along the blow.
function HitFx.Impact(pos: Vector3, dir: Vector3?, strength: number, color: Color3?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local right, up = cam.CFrame.RightVector, cam.CFrame.UpVector
	local k = math.clamp(strength, 0.3, 2)
	local count = math.max(3, math.floor((5 + 4 * k) * fxScale()))
	local base = rng:NextNumber(0, math.pi)
	for i = 1, count do
		local a = base + (i / count) * math.pi * 2 + rng:NextNumber(-0.35, 0.35)
		local d = (right * math.cos(a) + up * math.sin(a)).Unit
		local long = i % 3 == 0
		needle(
			pos + d * 0.3,
			d,
			(if long then 3.4 else 1.5) * (0.6 + 0.5 * k),
			(if long then 0.22 else 0.14) * (0.7 + 0.3 * k),
			color or (if long then EMBER else SPARK),
			0.1 + 0.05 * k
		)
	end
	if dir and dir.Magnitude > 0.01 and k >= 1 then
		for _ = 1, 3 do
			local d = (dir.Unit + Vector3.new(
				rng:NextNumber(-0.25, 0.25),
				rng:NextNumber(-0.1, 0.35),
				rng:NextNumber(-0.25, 0.25)
			)).Unit
			needle(pos, d, 4 + 2 * k, 0.25, color or EMBER, 0.2)
		end
	end
end

-- Layered hit burst (built-in textures): bright core, glow, expanding ring, flying streaks and a smoke puff.
function HitFx.Burst(pos: Vector3, color: Color3, strength: number)
	local k = math.clamp(strength, 0.5, 2.5)
	local anchor = part(Vector3.one * 0.2, CFrame.new(pos), color, Enum.Material.SmoothPlastic)
	anchor.Transparency = 1
	anchor.Parent = Workspace
	Debris:AddItem(anchor, 1.2)
	local at = Instance.new("Attachment")
	at.Parent = anchor
	local hot = color:Lerp(WHITE, 0.65)
	local function layer(texture: string, count: number, props: { [string]: any })
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/" .. texture
		e.Enabled = false
		e.Rotation = NumberRange.new(0, 360)
		e.LightEmission = 1
		for key, value in props do
			(e :: any)[key] = value
		end
		e.Parent = at
		e:Emit(math.max(1, math.floor(count * fxScale())))
	end
	local function swell(peak: number): NumberSequence
		return NumberSequence.new({
			NumberSequenceKeypoint.new(0, peak * 0.2),
			NumberSequenceKeypoint.new(0.25, peak),
			NumberSequenceKeypoint.new(1, 0),
		})
	end
	layer("explosion01_core_main.dds", 3, {
		Color = ColorSequence.new(hot, color),
		Brightness = 3,
		Lifetime = NumberRange.new(0.07, 0.12),
		Speed = NumberRange.new(0),
		Size = swell(3.5 * k),
		ZOffset = 2,
	})
	layer("explosion01_implosion_main.dds", 1, {
		Color = ColorSequence.new(color),
		Lifetime = NumberRange.new(0.22),
		Speed = NumberRange.new(0),
		Size = swell(8 * k),
		Transparency = NumberSequence.new(0.35, 1),
	})
	layer("explosion01_shockwave_main.dds", 1, {
		Color = ColorSequence.new(hot, color),
		Brightness = 2,
		Lifetime = NumberRange.new(0.24),
		Speed = NumberRange.new(0),
		Size = NumberSequence.new(1, 11 * k),
		Transparency = NumberSequence.new(0, 1),
	})
	layer("fire_sparks_main.dds", 18 * k, {
		Color = ColorSequence.new(hot, color),
		Brightness = 4,
		Lifetime = NumberRange.new(0.12, 0.35),
		Speed = NumberRange.new(20 * k, 50 * k),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 6,
		Size = swell(1.1 * k),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(1.4),
		Rotation = NumberRange.new(0),
	})
	layer("smoke_main.dds", 6 * k, {
		Color = ColorSequence.new(Color3.fromRGB(70, 64, 60)),
		LightEmission = 0,
		Lifetime = NumberRange.new(0.35, 0.7),
		Speed = NumberRange.new(8, 16),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 5,
		Size = NumberSequence.new(1.2 * k, 3.5 * k),
		Transparency = NumberSequence.new(0.65, 1),
		ZOffset = -1,
	})
end

-- Floor under a point, so dust and rubble match whatever the fighter is standing on.
local function floorAt(pos: Vector3): (Vector3, Color3, Enum.Material)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, m in game:GetService("CollectionService"):GetTagged("CombatEntity") do
		table.insert(ignore, m)
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), params)
	if hit then
		local inst = hit.Instance
		return hit.Position,
			if inst:IsA("Terrain") then Color3.fromRGB(120, 110, 95) else inst.Color,
			hit.Material
	end
	return pos, Color3.fromRGB(130, 130, 130), Enum.Material.Concrete
end

function HitFx.Dust(pos: Vector3, scale: number)
	DebrisPool.Dust(
		pos,
		scale * 0.45,
		math.floor((4 + 4 * scale) * fxScale()),
		Color3.fromRGB(190, 185, 178)
	)
end

-- Ground shockwave: smoke thrown outward and thin ground streaks, instead of a solid glowing disc.
function HitFx.Shockwave(pos: Vector3, radius: number, color: Color3?)
	local count = math.max(6, math.floor(14 * fxScale()))
	for i = 1, count do
		local a = (i / count) * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		local d = Vector3.new(math.cos(a), 0, math.sin(a))
		needle(
			pos + d * radius * 0.3,
			d,
			radius * rng:NextNumber(0.25, 0.5),
			0.16,
			color or WHITE,
			0.24
		)
		if i % 2 == 0 then
			HitFx.Dust(pos + d * radius * 0.55, 1.1)
		end
	end
end

-- Slam crater: tilted slabs of the real floor heave up in a ring, chunks fly, then it all sinks away.
function HitFx.Crater(pos: Vector3, strength: number)
	local floor, color, material = floorAt(pos)
	local folder = Instance.new("Folder")
	folder.Name = "Crater"
	folder.Parent = Workspace
	Debris:AddItem(folder, 5.2)
	local radius = 4.5 + 1.2 * math.min(strength, 2)
	local solid: { Part } = {}
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.35)
	local function slab(size: Vector3, cf: CFrame, c: Color3): Part
		local p = part(size, cf - Vector3.new(0, 1.2, 0), c, material)
		p.CastShadow = true
		p.Parent = folder
		TweenService:Create(p, TweenInfo.new(0.09, Enum.EasingStyle.Back, OUT), { CFrame = cf })
			:Play()
		table.insert(solid, p)
		return p
	end
	local function ringOfSlabs(r: number, n: number, tall: number, tilt: number)
		for i = 1, n do
			local a = (i / n) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
			local width = (2 * math.pi * r / n) * rng:NextNumber(0.65, 1.05)
			local h = tall * rng:NextNumber(0.7, 1.4)
			local cf = CFrame.new(floor)
				* CFrame.Angles(0, a, 0)
				* CFrame.new(0, h * 0.2, -r)
				* CFrame.Angles(
					math.rad(tilt + rng:NextNumber(-12, 12)),
					math.rad(rng:NextNumber(-18, 18)),
					math.rad(rng:NextNumber(-12, 12))
				)
			slab(
				Vector3.new(width, h, rng:NextNumber(0.9, 1.7)),
				cf,
				if i % 3 == 0 then dark else color
			)
		end
	end
	ringOfSlabs(radius, 13, 1.5, 34)
	ringOfSlabs(radius * 0.58, 8, 0.8, 20)
	-- cracks run out in jagged, narrowing segments
	for i = 1, 8 do
		local heading = (i / 8) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
		local from = floor
			+ Vector3.new(0, 0.04, 0)
			+ Vector3.new(math.sin(heading), 0, math.cos(heading)) * radius
		for seg = 1, 3 do
			local a = heading + rng:NextNumber(-0.6, 0.6)
			local len = rng:NextNumber(0.8, 1.8)
			local to = from + Vector3.new(math.sin(a), 0, math.cos(a)) * len
			slab(
				Vector3.new(0.34 / seg, 0.06, len + 0.1),
				CFrame.lookAt((from + to) / 2, to),
				dark:Lerp(Color3.new(0, 0, 0), 0.4)
			)
			from = to
		end
	end
	for _ = 1, math.floor(14 * fxScale()) do
		local a = rng:NextNumber(0, math.pi * 2)
		local s = rng:NextNumber(0.35, 1.2)
		local rock = part(
			Vector3.new(s, s * rng:NextNumber(0.6, 1.2), s),
			CFrame.new(floor + Vector3.new(math.cos(a) * 2, 1, math.sin(a) * 2)),
			color,
			material
		)
		rock.Anchored = false
		rock.CanCollide = true
		rock.Parent = folder
		local out = rng:NextNumber(10, 28)
		rock.AssemblyLinearVelocity =
			Vector3.new(math.cos(a) * out, rng:NextNumber(22, 46), math.sin(a) * out)
		rock.AssemblyAngularVelocity =
			Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12))
		table.insert(solid, rock)
	end
	HitFx.Shockwave(floor + Vector3.new(0, 0.3, 0), radius * 1.8)
	HitFx.Dust(floor + Vector3.new(0, 0.5, 0), 2.6)
	task.delay(4, function()
		for _, p in solid do
			if p.Parent then
				p.Anchored = true
				p.CanCollide = false
				TweenService:Create(
					p,
					TweenInfo.new(1),
					{ Transparency = 1, CFrame = p.CFrame - Vector3.new(0, 1.4, 0) }
				):Play()
			end
		end
	end)
end

-- Short white trail behind the striking limb.
function HitFx.Swing(model: Model, limbName: string, seconds: number)
	local limb = model:FindFirstChild(limbName)
	if not limb or not limb:IsA("BasePart") then
		return
	end
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.55, 0)
	a1.Position = Vector3.new(0, -0.55, 0)
	a0.Parent, a1.Parent = limb, limb
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(WHITE)
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Lifetime = 0.12
	trail.LightEmission = 0.8
	trail.FaceCamera = true
	trail.Parent = limb
	task.delay(seconds, function()
		trail.Enabled = false
		Debris:AddItem(trail, 0.15)
		Debris:AddItem(a0, 0.15)
		Debris:AddItem(a1, 0.15)
	end)
end

return HitFx
