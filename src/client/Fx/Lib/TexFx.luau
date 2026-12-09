--!strict
-- Effects drawn with our own uploaded textures (assets/textures/gunfx): glints, torn ground shockwaves, flipbook
-- bursts, fire and smoke puffs, screen speed lines. Local and cosmetic; everything removes itself.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Ids = require(ReplicatedStorage:WaitForChild("Shared").Cosmetics.AssetIds).Textures
local player = Players.LocalPlayer

local TexFx = {}

local function scale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function holder(pos: Vector3, size: Vector3, life: number): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.Position = pos
	p.Parent = Workspace
	Debris:AddItem(p, life)
	return p
end

local function out(seconds: number): TweenInfo
	return TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
end

local function board(
	pos: Vector3,
	id: string,
	studs: number,
	color: Color3,
	life: number
): (BillboardGui, ImageLabel)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(studs, studs)
	bb.LightInfluence = 0
	bb.Brightness = 3
	bb.Adornee = holder(pos, Vector3.one * 0.1, life)
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = id
	image.ImageColor3 = color
	image.Parent = bb
	bb.Parent = bb.Adornee
	return bb, image
end

-- Eight-point glint that snaps open and closes.
function TexFx.Glint(pos: Vector3, studs: number, color: Color3, life: number)
	local bb = board(pos, Ids.Flare, studs * 0.2, color, life)
	TweenService:Create(bb, out(life * 0.3), { Size = UDim2.fromScale(studs, studs) }):Play()
	task.delay(life * 0.3, function()
		TweenService:Create(bb, out(life * 0.7), { Size = UDim2.fromScale(0, 0) }):Play()
	end)
end

-- 4x4 flipbook burst played once, facing the camera.
function TexFx.Burst(pos: Vector3, studs: number, color: Color3, life: number)
	local _, image = board(pos, Ids.Burst, studs, color, life)
	image.ImageRectSize = Vector2.new(256, 256)
	local started = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - started) / life
		if u >= 1 or not image:IsDescendantOf(Workspace) then
			conn:Disconnect()
			return
		end
		local frame = math.floor(u * 16)
		image.ImageRectOffset = Vector2.new(frame % 4, frame // 4) * 256
	end)
end

-- Torn shockwave racing out along the floor.
function TexFx.Shockwave(ground: Vector3, diameter: number, color: Color3, seconds: number)
	local p = holder(
		ground + Vector3.new(0, 0.15, 0),
		Vector3.new(diameter * 0.12, 0.05, diameter * 0.12),
		seconds
	)
	p.CFrame = CFrame.new(p.Position) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local decal = Instance.new("Decal")
	decal.Texture = Ids.Shockwave
	decal.Face = Enum.NormalId.Top
	decal.Color3 = color
	decal.Parent = p
	TweenService:Create(p, out(seconds), { Size = Vector3.new(diameter, 0.05, diameter) }):Play()
	TweenService:Create(
		decal,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Transparency = 1 }
	):Play()
end

local function puffs(pos: Vector3, props: { [string]: any }, count: number, life: number)
	local at = Instance.new("Attachment")
	at.Parent = holder(pos, Vector3.one * 0.1, life + 0.2)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.Lifetime = NumberRange.new(life * 0.7, life)
	e.SpreadAngle = Vector2.new(360, 360)
	e.LightInfluence = 0
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = at
	e:Emit(math.max(1, math.floor(count * scale())))
end

function TexFx.Fire(pos: Vector3, size: number, color: Color3, count: number)
	puffs(pos, {
		Texture = Ids.Flame,
		Color = ColorSequence.new(Color3.fromRGB(255, 245, 210), color),
		LightEmission = 0.8,
		Brightness = 3,
		Size = NumberSequence.new(size, size * 0.4),
		Speed = NumberRange.new(2, 7),
		Drag = 3,
	}, count, 0.35)
end

function TexFx.Smoke(pos: Vector3, size: number, color: Color3, count: number)
	puffs(pos, {
		Texture = Ids.Smoke,
		Color = ColorSequence.new(color),
		LightEmission = 0,
		Size = NumberSequence.new(size * 0.5, size),
		Transparency = NumberSequence.new(0.35, 1),
		Speed = NumberRange.new(6, 18),
		Rotation = NumberRange.new(0, 360),
		Drag = 4,
	}, count, 1.1)
end

-- Speed lines closing on the screen; skipped with Reduced Flashing.
function TexFx.SpeedLines(color: Color3, seconds: number)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if not gui or player:GetAttribute("ReducedFlashing") == true then
		return
	end
	local sg = Instance.new("ScreenGui")
	sg.Name = "TexFxLines"
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 93
	local image = Instance.new("ImageLabel")
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(1.4, 1.4)
	image.BackgroundTransparency = 1
	image.Image = Ids.SpeedLines
	image.ImageColor3 = color
	image.Parent = sg
	sg.Parent = gui
	TweenService:Create(image, out(seconds), { Size = UDim2.fromScale(1, 1) }):Play()
	TweenService:Create(
		image,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ ImageTransparency = 1 }
	):Play()
	Debris:AddItem(sg, seconds)
end

return TexFx
