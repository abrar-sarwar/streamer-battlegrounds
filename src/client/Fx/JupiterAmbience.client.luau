--!strict
-- Jupiter ambience (client only, cosmetic): spinning storm bands, pulsing emergency lights, flickering ship screens
-- and distant lightning. Lightning frequency follows the server-mirrored attribute "Threat" (0..1) on the
-- JupiterRemotes folder; reduced-effects players get dimmer, non-strobing flashes. Everything idles at zero cost when
-- no tagged object exists.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(
	ReplicatedStorage:WaitForChild("Shared")
		:WaitForChild("Jupiter")
		:WaitForChild("JupiterEventConfig")
)
local folder = ReplicatedStorage:WaitForChild("JupiterRemotes")
local remote = folder:WaitForChild("Event") :: RemoteEvent
local player = Players.LocalPlayer

local onJupiter = false
remote.OnClientEvent:Connect(function(kind: string, a: any)
	if kind == "World" then
		onJupiter = a == true
	elseif kind == "Reset" then
		onJupiter = false
	end
end)

local function fxScale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

-- spin tagged storm bands about their own axis (parts are cylinders: the axis is local X)
RunService.RenderStepped:Connect(function(dt)
	for _, inst in CollectionService:GetTagged("JupiterSpin") do
		if inst:IsA("BasePart") then
			local speed = (inst:GetAttribute("SpinSpeed") :: number?) or 0
			inst.CFrame *= CFrame.Angles(math.rad(speed) * dt, 0, 0)
		end
	end
end)

-- Motor6D spinners (the boss's key rings): clients animate the joint locally, the server never touches it
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for _, inst in CollectionService:GetTagged("JupiterMotor") do
		if inst:IsA("Motor6D") then
			local speed = (inst:GetAttribute("Speed") :: number?) or 0
			local axis = inst:GetAttribute("Axis")
			local ang = math.rad(speed * t)
			inst.Transform = if axis == "Z"
				then CFrame.Angles(0, 0, ang)
				else CFrame.Angles(0, ang, 0)
		end
	end
end)

-- emergency lights breathe, screens flicker (only the ship interior is tagged)
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.1 then
		return
	end
	acc = 0
	local calm = fxScale() <= 0.25
	local pulse = if calm then 0.5 else 0.5 + 0.5 * math.sin(os.clock() * 3)
	for _, inst in CollectionService:GetTagged("JupiterEmergency") do
		if inst:IsA("BasePart") then
			inst.Transparency = 0.1 + 0.5 * (1 - pulse)
			local l = inst:FindFirstChildOfClass("PointLight")
			if l then
				l.Brightness = 0.3 + 1.1 * pulse
			end
		end
	end
	if not calm then
		for _, inst in CollectionService:GetTagged("JupiterScreen") do
			if inst:IsA("BasePart") and math.random() < 0.06 then
				inst.Transparency = 0.25
				task.delay(0.07, function()
					inst.Transparency = 0
				end)
			end
		end
	end
end)

-- distant lightning over the planet
local function bolt(origin: Vector3, to: Vector3)
	local f = Instance.new("Folder")
	f.Name = "JupiterBolt"
	local prev = origin
	local steps = 9
	for i = 1, steps do
		local t = i / steps
		local p = origin:Lerp(to, t)
			+ (
				if i < steps
					then Vector3.new(math.random(-18, 18), 0, math.random(-18, 18))
					else Vector3.zero
			)
		local seg = Instance.new("Part")
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CastShadow = false
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(255, 236, 190)
		seg.Size = Vector3.new(2.4, 2.4, (p - prev).Magnitude)
		seg.CFrame = CFrame.lookAt((p + prev) / 2, p)
		seg.Parent = f
		prev = p
	end
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 220, 160)
	l.Range = 120
	l.Brightness = 6
	l.Parent = f:FindFirstChildOfClass("Part")
	f.Parent = Workspace
	task.delay(0.16, function()
		for _, c in f:GetChildren() do
			if c:IsA("BasePart") then
				TweenService:Create(c, TweenInfo.new(0.2), { Transparency = 1 }):Play()
			end
		end
		task.delay(0.25, function()
			f:Destroy()
		end)
	end)
end

task.spawn(function()
	while true do
		local threat = (folder:GetAttribute("Threat") :: number?) or 0.2
		task.wait(math.max(0.8, 7 - 5.5 * threat) * (0.6 + math.random() * 0.8))
		local cam = Workspace.CurrentCamera
		if onJupiter and cam and fxScale() > 0 then
			local a = math.random() * math.pi * 2
			local r = 250 + math.random() * 700
			local base = cam.CFrame.Position + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local gy = Config.World.Origin.Y
			bolt(Vector3.new(base.X, gy + 480, base.Z), Vector3.new(base.X, gy, base.Z))
		end
	end
end)
