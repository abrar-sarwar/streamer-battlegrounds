--!strict
-- Every key on Jupiter is Joe's key: the server builds plain stand-in keys (tag JupiterKey, attribute KeyScale) because
-- Joe's faced brass key is sculpted in code on the client (JoeKeyMesh). This script hides each stand-in and puts a
-- static Joe key in its place, welded when the stand-in belongs to something that moves (the boss's key rings).
-- It also rattles the nearest keys now and then with Joe's key sound. Cosmetic only; no remote, no authority.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Lib = script.Parent:WaitForChild("Lib")
local JoeKeys = require(Lib:WaitForChild("JoeKeys") :: ModuleScript) :: any

local player = Players.LocalPlayer

local TAG = "JupiterKey"
local PER_FRAME = 6 -- conversions per frame, so a wasteland full of keys never hitches
local LENGTH = 4.7 -- Joe's key is ~2.2 studs at scale 1; the stand-ins are ~10.4 studs per unit of KeyScale
local CENTRE = 1.45 -- the stand-in's visual centre sits this far (per unit) above its shaft's centre

local queue: { Model } = {}
local queued: { [Model]: boolean } = {}

local function enqueue(inst: Instance)
	if inst:IsA("Model") and not queued[inst] and not inst:GetAttribute("JoeKeyed") then
		queued[inst] = true
		table.insert(queue, inst)
	end
end

local function convert(m: Model)
	local shaft = m:FindFirstChild("Shaft")
	if not m.Parent or not shaft or not shaft:IsA("BasePart") then
		return
	end
	m:SetAttribute("JoeKeyed", true)
	local scale = (m:GetAttribute("KeyScale") :: number?) or 1
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") then
			d.Transparency = 1 -- the stand-in stays as the invisible physical/anchor body
		end
	end
	local ok, joe = pcall(JoeKeys.GetStatic, scale * LENGTH, m)
	if not ok or typeof(joe) ~= "Instance" then
		warn("[Jupiter] Joe key unavailable, keeping the stand-in: " .. tostring(joe))
		for _, d in m:GetChildren() do
			if d:IsA("BasePart") and d.Name ~= "BowHole" then
				d.Transparency = 0
			end
		end
		return
	end
	-- the tip points along -Z in Joe's key; the stand-in's tip points along -Y
	joe:PivotTo(
		shaft.CFrame * CFrame.new(0, CENTRE * scale, 0) * CFrame.Angles(math.rad(-90), 0, 0)
	)
	if not shaft.Anchored then
		for _, d in joe:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.Massless = true
				local w = Instance.new("WeldConstraint")
				w.Part0 = shaft
				w.Part1 = d
				w.Parent = d
			end
		end
	end
end

for _, inst in CollectionService:GetTagged(TAG) do
	enqueue(inst)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(enqueue)

local loadedAt = os.clock()
RunService.Heartbeat:Connect(function()
	-- give Joe's faced mesh up to 20 s to finish sculpting so these keys get the faces too (never happens when
	-- the place disallows the mesh APIs: then everyone, Joe included, uses the same plain key)
	if not JoeKeys.Sculpted() and os.clock() - loadedAt < 20 then
		return
	end
	for _ = 1, PER_FRAME do
		local m = table.remove(queue, 1)
		if not m then
			return
		end
		queued[m] = nil
		convert(m)
	end
end)

-- ───────────── the sound of the keys ─────────────
-- Players on Jupiter hear the nearest keys rattle every few seconds, louder in the wastelands' wind.
task.spawn(function()
	local rng = Random.new()
	while true do
		task.wait(rng:NextNumber(4, 9))
		if player:GetAttribute("JupiterParticipant") then
			local cam = Workspace.CurrentCamera
			if cam then
				local best, bestD = nil :: Model?, 160
				for _, k in CollectionService:GetTagged(TAG) do
					if k:IsA("Model") and k.Parent then
						local d = (k:GetPivot().Position - cam.CFrame.Position).Magnitude
						if d < bestD and rng:NextNumber() < 0.15 then
							best, bestD = k, d
						end
					end
				end
				if best then
					JoeKeys.Sound(
						"KeyRattle",
						best:GetPivot().Position,
						0.35 + 0.4 * (1 - bestD / 160)
					)
				end
			end
		end
	end
end)
