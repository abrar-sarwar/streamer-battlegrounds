--!strict
-- Inside the capsule everyone is in first person and floating. Client-only: the character's physics belong to its
-- player, so this drives it with a LinearVelocity while the event state is Departure, and bobs the loose objects.
-- Also swaps the ship's round stand-in cylinders (tag JupiterLathe) for smooth lathe meshes.
local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(
	ReplicatedStorage:WaitForChild("Shared")
		:WaitForChild("Jupiter")
		:WaitForChild("JupiterEventConfig")
)
local remotes = ReplicatedStorage:WaitForChild("JupiterRemotes")
local player = Players.LocalPlayer
local origin = Config.Ship.InteriorOrigin
local ORIGIN = Vector3.new(origin.X, origin.Y, origin.Z)

local SPEED = 18

-- ───────────── lathe meshes ─────────────
local SIDES = 40

local function latheMesh(profile: { Vector2 }, mid: number): MeshPart
	local mesh = AssetService:CreateEditableMesh()
	assert(mesh, "no editable mesh memory left")
	-- every band gets its own rings: smooth around the axis, a crisp edge between bands
	for k = 1, #profile - 1 do
		local rows = {}
		for r, p in { profile[k], profile[k + 1] } do
			rows[r] = {}
			for i = 0, SIDES - 1 do
				local a = i / SIDES * math.pi * 2
				rows[r][i] =
					mesh:AddVertex(Vector3.new(math.cos(a) * p.X, p.Y - mid, math.sin(a) * p.X))
			end
		end
		for i = 0, SIDES - 1 do
			local j = (i + 1) % SIDES
			-- both sides, so open bells and dishes read from inside too
			mesh:AddTriangle(rows[1][i], rows[2][i], rows[2][j])
			mesh:AddTriangle(rows[1][i], rows[2][j], rows[1][j])
		end
	end
	local fixed =
		AssetService:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	mesh:Destroy()
	return AssetService:CreateMeshPartAsync(Content.fromObject(fixed))
end

local function swap(stand: Instance)
	if not stand:IsA("BasePart") then
		return
	end
	local text, mid = stand:GetAttribute("Profile"), stand:GetAttribute("Mid")
	if type(text) ~= "string" or type(mid) ~= "number" then
		return
	end
	local profile = {}
	for r, y in string.gmatch(text, "(-?[%d%.]+),(-?[%d%.]+)") do
		table.insert(profile, Vector2.new(tonumber(r) :: number, tonumber(y) :: number))
	end
	local ok, mesh = pcall(latheMesh, profile, mid)
	if not ok then
		warn("[Jupiter] lathe mesh unavailable, keeping the cylinder: " .. tostring(mesh))
		return
	end
	if not stand.Parent then
		mesh:Destroy()
		return
	end
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	mesh.Color = stand.Color
	mesh.Material = stand.Material
	mesh.DoubleSided = true
	mesh.CFrame = stand.CFrame * CFrame.Angles(0, 0, math.rad(-90)) -- the stand-in's axis is its X
	mesh.Parent = stand.Parent
	stand.LocalTransparencyModifier = 1
end

for _, s in CollectionService:GetTagged("JupiterLathe") do
	task.spawn(swap, s)
end
CollectionService:GetInstanceAddedSignal("JupiterLathe"):Connect(function(s)
	task.spawn(swap, s)
end)

-- ───────────── floating ─────────────
local velocity: LinearVelocity? = nil
local align: AlignOrientation? = nil
local current = Vector3.zero
local hint: ScreenGui? = nil
local controls: any = nil

local function moveVector(): Vector3
	if not controls then
		local ok, module = pcall(function()
			return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")) :: any
		end)
		if ok then
			controls = module:GetControls()
		end
	end
	return if controls then controls:GetMoveVector() else Vector3.zero
end

local function stop()
	if velocity then
		velocity:Destroy()
		velocity = nil
	end
	if align then
		align:Destroy()
		align = nil
	end
	if hint then
		hint:Destroy()
		hint = nil
		player.CameraMode = Enum.CameraMode.Classic
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.PlatformStand = false
			hum.AutoRotate = true
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	current = Vector3.zero
end

local function start(root: BasePart)
	local attachment = root:FindFirstChild("RootAttachment") :: Attachment?
	if not attachment then
		return
	end
	local v = Instance.new("LinearVelocity")
	v.Attachment0 = attachment
	v.MaxForce = 1e6
	v.RelativeTo = Enum.ActuatorRelativeTo.World
	v.VectorVelocity = Vector3.zero
	v.Parent = root
	velocity = v
	local a = Instance.new("AlignOrientation")
	a.Mode = Enum.OrientationAlignmentMode.OneAttachment
	a.Attachment0 = attachment
	a.Responsiveness = 18
	a.MaxTorque = 1e6
	a.Parent = root
	align = a
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	local gui = Instance.new("ScreenGui")
	gui.Name = "JupiterZeroG"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0.5, 1)
	text.Position = UDim2.new(0.5, 0, 1, -110)
	text.Size = UDim2.fromOffset(520, 26)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.Code
	text.TextSize = 18
	text.TextColor3 = Color3.fromRGB(230, 232, 236)
	text.TextStrokeTransparency = 0.4
	text.Text = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		then "ZERO G — WASD drift · SPACE up · C down · E hatches"
		else "ZERO G — look where you want to drift"
	text.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	hint = gui
end

RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	-- the loose gear drifts
	for i, p in CollectionService:GetTagged("JupiterFloaty") do
		if p:IsA("BasePart") then
			local home = p:GetAttribute("Home") :: CFrame?
			if not home then
				home = p.CFrame
				p:SetAttribute("Home", home)
			end
			local phase = (home :: CFrame).Position.X + (home :: CFrame).Position.Z
			p.CFrame = (home :: CFrame) + Vector3.new(0, math.sin(t * 0.6 + phase) * 0.35, 0)
			p.CFrame *= CFrame.Angles(
				math.sin(t * 0.3 + i) * 0.25,
				0,
				math.cos(t * 0.24 + i) * 0.25
			)
		end
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local aboard = remotes:GetAttribute("State") == "Departure"
		and root ~= nil
		and hum ~= nil
		and hum.Health > 0
		and (root.Position - ORIGIN).Magnitude < 200
	if not aboard then
		if hint or velocity then
			stop()
		end
		return
	end
	local body, humanoid = root :: BasePart, hum :: Humanoid
	if not velocity or velocity.Parent ~= body then
		stop()
		start(body)
	end
	local v, a, camera = velocity, align, Workspace.CurrentCamera
	if not v or not a or not camera then
		return
	end
	humanoid.PlatformStand = true
	humanoid.AutoRotate = false
	local goal = camera.CFrame:VectorToWorldSpace(moveVector()) * SPEED
	if not UserInputService:GetFocusedTextBox() then
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			goal += Vector3.new(0, SPEED * 0.7, 0)
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.C) then
			goal -= Vector3.new(0, SPEED * 0.7, 0)
		end
	end
	current = current:Lerp(goal, 1 - math.exp(-dt * 2.2)) -- momentum: you drift on after letting go
	v.VectorVelocity = current + Vector3.new(0, math.sin(t * 1.3) * 0.5, 0)
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0.1 then
		a.CFrame = CFrame.lookAt(Vector3.zero, flat) * CFrame.Angles(0, 0, math.sin(t * 0.5) * 0.06)
	end
end)
