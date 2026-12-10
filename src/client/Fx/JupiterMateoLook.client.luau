--!strict
-- Dresses Boss Mateo (and any model tagged "MateoModel") in the Blender-built head and suit. Cosmetic only: the server
-- rig stays the hitbox; its block head and chest props are hidden locally and the meshes follow the rig every frame.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MateoMesh =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("MateoMesh") :: ModuleScript) :: any

local UNIT = 1.1 -- studs per mesh unit on an unscaled character
local HEAD_AT = CFrame.new(0, 0.4, 0) -- mesh origin relative to the rig's Head
local NECK_AT = CFrame.new(0, 0.65, 0) -- neck ring relative to the rig's UpperTorso

-- server stand-in pieces the meshes replace
local HIDDEN = {
	Head = true,
	Skull = true,
	Jowl = true,
	DoubleChin = true,
	Chin = true,
	SuitCollar = true,
	Brow = true,
	EyeSocket = true,
	Mouth = true,
	Belly = true,
	BellySeam = true,
	ChestPlate = true,
	ChestGold = true,
	BackPack = true,
	Belt = true,
	Pauldron = true,
	ShinPlate = true,
	UpperTorso = true,
	LowerTorso = true,
}

local function dress(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local head = model:WaitForChild("Head", 10) :: BasePart?
	local torso = model:WaitForChild("UpperTorso", 10) :: BasePart?
	if not head or not torso then
		return
	end
	task.wait(0.2) -- let the server finish scaling the rig
	local scale = model:GetScale()
	local ok, headMesh, headOffset = pcall(MateoMesh.Get, "Head", UNIT * scale)
	if not ok then
		warn("[Jupiter] Mateo mesh unavailable, keeping the plain boss: " .. tostring(headMesh))
		return
	end
	local jawMesh, jawOffset = MateoMesh.Get("Jaw", UNIT * scale)
	local torsoMesh, torsoOffset = MateoMesh.Get("Torso", UNIT * scale)
	local folder = Instance.new("Folder")
	folder.Name = "MateoLook"
	local mouth = Instance.new("Part")
	mouth.Shape = Enum.PartType.Ball
	mouth.Anchored = true
	mouth.CanCollide = false
	mouth.CanQuery = false
	mouth.CastShadow = false
	mouth.Color = Color3.fromRGB(30, 6, 8)
	mouth.Material = Enum.Material.SmoothPlastic
	mouth.Size = Vector3.new(0.8, 0.5, 0.4) * UNIT * scale
	mouth.Parent = folder
	headMesh.Parent, jawMesh.Parent, torsoMesh.Parent = folder, folder, folder
	if not model.Parent then
		return
	end
	folder.Parent = Workspace

	local open = 0
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function(dt)
		if not model.Parent or not head.Parent or not torso.Parent then
			connection:Disconnect()
			folder:Destroy()
			return
		end
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and HIDDEN[d.Name] then
				d.LocalTransparencyModifier = 1
			end
		end
		local goal = if model:GetAttribute("MouthOpen") then 1 else 0
		open += (goal - open) * math.min(1, dt * 12)
		local headCF = head.CFrame * (HEAD_AT.Rotation + HEAD_AT.Position * scale)
		headMesh.CFrame = headCF * CFrame.new(headOffset)
		jawMesh.CFrame = headCF
			* CFrame.new(jawOffset + Vector3.new(0, -0.42 * UNIT * scale * open, 0))
		mouth.CFrame = headCF * CFrame.new(Vector3.new(0, -0.42, -0.86) * UNIT * scale)
		mouth.Transparency = if open > 0.05 then 0 else 1
		mouth.Size = Vector3.new(0.85, 0.12 + 0.55 * open, 0.35) * UNIT * scale
		torsoMesh.CFrame = torso.CFrame
			* (NECK_AT.Rotation + NECK_AT.Position * scale)
			* CFrame.new(torsoOffset)
	end)
end

for _, m in CollectionService:GetTagged("MateoModel") do
	task.spawn(dress, m)
end
CollectionService:GetInstanceAddedSignal("MateoModel"):Connect(function(m)
	task.spawn(dress, m)
end)
