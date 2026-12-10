--!strict
-- The war around the players, and the objective marker that says where to go. Cosmetic only. The server places
-- invisible markers (tags JupiterGunner / JupiterArtillery / JupiterFire) and publishes the Objective* attributes.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local remotes = ReplicatedStorage:WaitForChild("JupiterRemotes")
local player = Players.LocalPlayer
local RANGE = 260 -- nothing is simulated beyond this from the camera

local fx = Instance.new("Folder")
fx.Name = "JupiterWarFx"
fx.Parent = Workspace

local rng = Random.new()

local function quality(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function ghost(size: Vector3, cf: CFrame, color: Color3, life: number): Part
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
	p.Parent = fx
	Debris:AddItem(p, life)
	return p
end

local function flash(pos: Vector3, size: number, color: Color3)
	local p = ghost(Vector3.one * size * 0.4, CFrame.new(pos), color, 0.3)
	p.Shape = Enum.PartType.Ball
	TweenService:Create(p, TweenInfo.new(0.28), { Size = Vector3.one * size, Transparency = 1 })
		:Play()
end

local function tracer(from: Vector3, to: Vector3)
	local d = to - from
	local length = 6
	if d.Magnitude < length then
		return
	end
	local bolt = ghost(
		Vector3.new(0.18, 0.18, length),
		CFrame.lookAt(from + d.Unit * length / 2, to),
		Color3.fromRGB(255, 214, 120),
		1
	)
	local time = d.Magnitude / 420
	local tween = TweenService:Create(
		bolt,
		TweenInfo.new(time, Enum.EasingStyle.Linear),
		{ CFrame = bolt.CFrame + d - d.Unit * length }
	)
	tween.Completed:Connect(function()
		bolt:Destroy()
	end)
	tween:Play()
end

-- a shell lands: fireball and a column of dust
local function explosion(pos: Vector3)
	flash(pos + Vector3.new(0, 4, 0), 28, Color3.fromRGB(255, 170, 70))
	local holder = ghost(Vector3.one, CFrame.new(pos), Color3.new(), 4)
	holder.Transparency = 1
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(110, 70, 52))
	smoke.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 22) })
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(2, 3.5)
	smoke.Speed = NumberRange.new(10, 26)
	smoke.SpreadAngle = Vector2.new(45, 45)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Rate = 0
	smoke.Parent = holder
	smoke:Emit(math.floor(14 * quality()))
end

local function dressFire(p: Instance)
	if not p:IsA("BasePart") or p:FindFirstChild("Flames") then
		return
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = "Flames"
	e.Texture = "rbxasset://textures/particles/fire_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90), Color3.fromRGB(200, 60, 20))
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 3.5),
		NumberSequenceKeypoint.new(1, 0.5),
	})
	e.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(3, 7)
	e.Rate = 14
	e.LightEmission = 0.9
	e.Parent = p
end

-- ───────────── objective marker + panel ─────────────
local gui = Instance.new("ScreenGui")
gui.Name = "JupiterObjective"
gui.ResetOnSpawn = false
gui.DisplayOrder = 30
gui.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -14, 0, 66)
panel.Size = UDim2.fromOffset(300, 62)
panel.BackgroundColor3 = Color3.fromRGB(14, 12, 16)
panel.BackgroundTransparency = 0.25
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui
local stripe = Instance.new("Frame")
stripe.Size = UDim2.new(0, 4, 1, 0)
stripe.BackgroundColor3 = Color3.fromRGB(255, 186, 70)
stripe.BorderSizePixel = 0
stripe.Parent = panel

local function line(
	parent: Instance,
	y: number,
	size: number,
	color: Color3,
	font: Enum.Font
): TextLabel
	local t = Instance.new("TextLabel")
	t.Position = UDim2.fromOffset(12, y)
	t.Size = UDim2.new(1, -18, 0, size + 6)
	t.BackgroundTransparency = 1
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextColor3 = color
	t.Font = font
	t.TextSize = size
	t.TextWrapped = true
	t.Parent = parent
	return t
end
local title = line(panel, 6, 18, Color3.fromRGB(255, 196, 90), Enum.Font.GothamBlack)
local detail = line(panel, 32, 15, Color3.fromRGB(232, 230, 226), Enum.Font.GothamMedium)

local anchor = Instance.new("Part")
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.Transparency = 1
anchor.Size = Vector3.one
anchor.Parent = fx
local marker = Instance.new("BillboardGui")
marker.Adornee = anchor
marker.AlwaysOnTop = true
marker.Size = UDim2.fromOffset(120, 46)
marker.LightInfluence = 0
marker.Enabled = false
marker.Parent = anchor
local diamond = Instance.new("Frame")
diamond.AnchorPoint = Vector2.new(0.5, 0.5)
diamond.Position = UDim2.fromScale(0.5, 0.3)
diamond.Size = UDim2.fromOffset(14, 14)
diamond.Rotation = 45
diamond.BackgroundColor3 = Color3.fromRGB(255, 186, 70)
diamond.BorderSizePixel = 0
diamond.Parent = marker
local distance = Instance.new("TextLabel")
distance.Position = UDim2.fromScale(0, 0.58)
distance.Size = UDim2.fromScale(1, 0.4)
distance.BackgroundTransparency = 1
distance.TextColor3 = Color3.new(1, 1, 1)
distance.TextStrokeTransparency = 0.3
distance.Font = Enum.Font.GothamBold
distance.TextSize = 14
distance.Parent = marker

-- ───────────── the loop ─────────────
local nextShot: { [Instance]: number } = {}
local nextGun: { [Instance]: number } = {}
local nextShell = 0
local fireClock = 0

RunService.Heartbeat:Connect(function(dt)
	local camera = Workspace.CurrentCamera
	local world = Workspace:FindFirstChild("JupiterWorld")
	local participant = player:GetAttribute("JupiterParticipant") == true
	local text = remotes:GetAttribute("Objective") :: string?
	panel.Visible = participant and text ~= nil
	local target = remotes:GetAttribute("ObjectiveAt") :: Vector3?
	marker.Enabled = participant and target ~= nil
	if text then
		title.Text = text
		detail.Text = (remotes:GetAttribute("ObjectiveDetail") :: string?) or ""
	end
	local root = player.Character
		and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if target then
		anchor.Position = target
		distance.Text = if root then `{math.floor((target - root.Position).Magnitude)}m` else ""
	end
	if not world or not camera or not participant then
		return
	end
	local now, eye = os.clock(), camera.CFrame.Position
	for _, m in CollectionService:GetTagged("JupiterGunner") do
		if
			m:IsA("BasePart")
			and (m.Position - eye).Magnitude < RANGE
			and now >= (nextShot[m] or 0)
		then
			nextShot[m] = now + rng:NextNumber(0.5, 3.2) / math.max(quality(), 0.3)
			-- down range is -Z, toward the cathedral
			local aim = m.Position
				+ Vector3.new(
					rng:NextNumber(-26, 26),
					rng:NextNumber(-2, 12),
					-rng:NextNumber(90, 180)
				)
			task.spawn(function()
				for _ = 1, 3 do
					if not m.Parent then
						return
					end
					flash(m.Position, 1.6, Color3.fromRGB(255, 220, 140))
					tracer(m.Position, aim + rng:NextUnitVector() * 3)
					task.wait(0.09)
				end
			end)
		end
	end
	for _, m in CollectionService:GetTagged("JupiterArtillery") do
		if
			m:IsA("BasePart")
			and (m.Position - eye).Magnitude < RANGE + 120
			and now >= (nextGun[m] or 0)
		then
			nextGun[m] = now + rng:NextNumber(4, 9)
			flash(m.Position, 9, Color3.fromRGB(255, 190, 100))
			local shell = ghost(
				Vector3.new(0.8, 0.8, 7),
				CFrame.lookAt(m.Position, m.Position + Vector3.new(0, 1, -1)),
				Color3.fromRGB(255, 150, 60),
				1
			)
			TweenService:Create(
				shell,
				TweenInfo.new(0.9, Enum.EasingStyle.Linear),
				{ CFrame = shell.CFrame + Vector3.new(0, 150, -150) }
			):Play()
		end
	end
	-- incoming fire lands beyond the canyon walls on either side
	if now >= nextShell then
		nextShell = now + rng:NextNumber(1.2, 3.5)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		explosion(
			Vector3.new(
				eye.X + side * rng:NextNumber(150, 300),
				world:GetAttribute("GroundY") or 3000,
				eye.Z + rng:NextNumber(-260, 60)
			)
		)
		if rng:NextNumber() < 0.5 then
			local high = Vector3.new(
				eye.X + rng:NextNumber(-150, 150),
				eye.Y + rng:NextNumber(90, 170),
				eye.Z - rng:NextNumber(60, 260)
			)
			flash(high, rng:NextNumber(10, 22), Color3.fromRGB(255, 120, 90))
		end
	end
	fireClock += dt
	if fireClock > 1 then
		fireClock = 0
		for _, p in CollectionService:GetTagged("JupiterFire") do
			dressFire(p)
		end
		for m in nextShot do
			if not m.Parent then
				nextShot[m] = nil
			end
		end
		for m in nextGun do
			if not m.Parent then
				nextGun[m] = nil
			end
		end
	end
end)
