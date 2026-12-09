--!strict
-- THE KEY INFECTED, as seen by every client: the server's enemy is an invisible R15 hitbox; what you see is JOE'S KEY
-- (the faced brass key, tracked so its face keeps turning to the camera) pogo-hopping toward you on its tip, leaning
-- into the run, pulling back and lunging when the server starts an attack (attributes AtkAt / AtkDur), and falling over
-- when it dies. Swarm enemies are a cloud of small flying keys. Casters float. Cosmetic only: hits, damage and
-- movement stay on the server; this reads the hitbox's position and attributes and never writes them.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyDefs = require(Shared:WaitForChild("Jupiter"):WaitForChild("EnemyDefs"))
local JoeKeys =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("JoeKeys") :: ModuleScript) :: any

local UNIT = 2.2 -- length of Joe's key at scale 1 (studs)

-- Len: key length in studs. Period/Hop: seconds per bounce and bounce height. Lean: forward tilt at full speed (deg).
local LOOK: {
	[string]: {
		Len: number,
		Period: number?,
		Hop: number?,
		Lean: number,
		Float: number?,
		Count: number?,
	},
} =
	{
		walker = { Len = 6, Period = 0.55, Hop = 2.2, Lean = 24 },
		runner = { Len = 4.5, Period = 0.34, Hop = 1.6, Lean = 38 },
		brute = { Len = 15, Period = 1.0, Hop = 1.6, Lean = 14 },
		sentinel = { Len = 9, Period = 0.8, Hop = 1.2, Lean = 14 },
		caster = { Len = 6, Lean = 10, Float = 4.5 },
		swarm = { Len = 3, Lean = 0, Count = 6 },
	}

local TINT = {
	sentinel = Color3.fromRGB(150, 165, 190),
	caster = Color3.fromRGB(150, 110, 255),
	brute = Color3.fromRGB(190, 80, 60),
}
local ELITE = Color3.fromRGB(255, 90, 40)

local folder = Instance.new("Folder")
folder.Name = "JupiterKeyEnemiesFx"
folder.Parent = Workspace

type Foe = {
	Model: Model,
	Keys: { Model },
	Look: any,
	Def: any,
	Seed: number,
	Last: Vector3,
	Speed: number,
	Dir: Vector3,
	AtkAt: number?,
	AtkDur: number,
	Lunged: boolean,
	DeadAt: number?,
}
local foes: { [Model]: Foe } = {}
local rng = Random.new()
local lastRattle = 0

local function tint(key: Model, color: Color3, amount: number)
	for _, d in key:GetDescendants() do
		if d:IsA("BasePart") and d.Material ~= Enum.Material.Neon then
			d.Color = d.Color:Lerp(color, amount)
		end
	end
end

local function remove(model: Model)
	local f = foes[model]
	if not f then
		return
	end
	foes[model] = nil
	for _, k in f.Keys do
		JoeKeys.Release(k)
	end
end

local function add(model: Model)
	if foes[model] then
		return
	end
	local variant = model:GetAttribute("Variant") :: string?
	if not variant then
		-- the attribute is set right after the tag on the server; wait a moment for it to replicate
		for _ = 1, 20 do
			task.wait(0.1)
			variant = model:GetAttribute("Variant") :: string?
			if variant then
				break
			end
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
		or model:WaitForChild("HumanoidRootPart", 3)
	local look = if variant then LOOK[variant] else nil
	local def = if variant then EnemyDefs.Variants[variant] else nil
	if not root or not look or not def or not model.Parent or foes[model] then
		return
	end
	local elite = model:GetAttribute("Elite") == true
	local keys: { Model } = {}
	for _ = 1, look.Count or 1 do
		local k = JoeKeys.Get((look.Len * (if elite then 1.25 else 1)) / UNIT, folder) :: Model
		local color = TINT[variant :: string]
		if color then
			tint(k, color, 0.45)
		end
		if elite then
			tint(k, ELITE, 0.5)
		end
		table.insert(keys, k)
	end
	local f: Foe = {
		Model = model,
		Keys = keys,
		Look = look,
		Def = def,
		Seed = rng:NextNumber(0, 10),
		Last = (root :: BasePart).Position,
		Speed = 0,
		Dir = (root :: BasePart).CFrame.LookVector,
		AtkAt = nil,
		AtkDur = 0.5,
		Lunged = false,
		DeadAt = nil,
	}
	foes[model] = f
	model:GetAttributeChangedSignal("AtkAt"):Connect(function()
		f.AtkAt = model:GetAttribute("AtkAt") :: number?
		f.AtkDur = (model:GetAttribute("AtkDur") :: number?) or 0.5
		f.Lunged = false
	end)
	model.Destroying:Connect(function()
		remove(model)
	end)
	if os.clock() - lastRattle > 0.25 then
		lastRattle = os.clock()
		JoeKeys.Sound("KeyRattle", (root :: BasePart).Position, 0.45)
	end
end

for _, m in CollectionService:GetTagged("JupiterKeyEnemy") do
	if m:IsA("Model") then
		task.spawn(add, m)
	end
end
CollectionService:GetInstanceAddedSignal("JupiterKeyEnemy"):Connect(function(m)
	if m:IsA("Model") then
		task.spawn(add, m)
	end
end)
CollectionService:GetInstanceRemovedSignal("JupiterKeyEnemy"):Connect(function(m)
	if m:IsA("Model") then
		remove(m)
	end
end)

-- the key's tip is its -Z axis: build the pose from a centre, a facing direction and a lean (radians, + = top forward)
local function pose(center: Vector3, dir: Vector3, lean: number): CFrame
	local tip = -Vector3.yAxis * math.cos(lean) - dir * math.sin(lean)
	local x = dir:Cross(Vector3.yAxis)
	x = if x.Magnitude > 1e-3 then x.Unit else Vector3.xAxis
	local z = -tip
	return CFrame.fromMatrix(center, x, z:Cross(x))
end

local function smoothstep(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	local serverNow = Workspace:GetServerTimeNow()
	for model, f in foes do
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or not model.Parent then
			remove(model)
			continue
		end
		local pos = root.Position
		local vel = (pos - f.Last) / math.max(dt, 1e-3)
		f.Last = pos
		local flat = Vector3.new(vel.X, 0, vel.Z)
		f.Speed += (flat.Magnitude - f.Speed) * math.min(1, dt * 8)
		local face = root.CFrame.LookVector
		face = Vector3.new(face.X, 0, face.Z)
		if flat.Magnitude > 2.5 then
			local want = flat.Unit
			f.Dir = (f.Dir + (want - f.Dir) * math.min(1, dt * 10))
		elseif face.Magnitude > 0.1 then
			f.Dir = f.Dir + (face.Unit - f.Dir) * math.min(1, dt * 6)
		end
		if f.Dir.Magnitude < 0.1 then
			f.Dir = Vector3.zAxis
		end
		local dir = f.Dir.Unit
		local look, def = f.Look, f.Def
		local frozen = model:GetAttribute("Frozen") == true
		local alive = model:GetAttribute("Alive") ~= false
		local ground = pos.Y - 3 * def.Scale
		local len = look.Len * (if model:GetAttribute("Elite") then 1.25 else 1)

		-- swarm: a cloud of small flying keys circling the hitbox, each pointing along its flight
		if look.Count then
			for i, k in f.Keys do
				local a = t * 2.2 + i * (math.pi * 2 / #f.Keys) + f.Seed
				local c = pos
					+ Vector3.new(math.cos(a) * 3.2, 0.8 * math.sin(t * 3 + i), math.sin(a) * 3.2)
				local tangent = Vector3.new(-math.sin(a), 0.15 * math.cos(t * 3 + i), math.cos(a))
				k:PivotTo(CFrame.lookAt(c, c + tangent))
			end
			continue
		end

		local h, lean, forward, rise = 0, 0, 0, 0
		if frozen then
			lean = 0.05 * math.sin(t * 1.5 + f.Seed)
		elseif not alive then
			f.DeadAt = f.DeadAt or t
			local k = smoothstep((t - f.DeadAt) / 0.35)
			lean = -math.rad(88) * k -- topples onto its back
			if k >= 1 and not model:GetAttribute("DeathSounded") then
				model:SetAttribute("DeathSounded", true)
				JoeKeys.Sound("KeyImpact", pos, 0.7)
			end
		else
			local speedFrac = math.clamp(f.Speed / math.max(def.Speed, 1), 0, 1.2)
			lean = math.rad(look.Lean) * speedFrac
			if look.Period then
				if f.Speed > 1.5 then
					local ph = ((t / (look.Period :: number)) + f.Seed) % 1
					h = (look.Hop :: number) * math.abs(math.sin(ph * math.pi))
					lean += math.rad(-7) * math.cos(ph * math.pi * 2) -- rocks as it springs
				else
					h = 0.2 * math.sin(t * 3 + f.Seed)
				end
			end
			if look.Float then
				rise = (look.Float :: number) + 0.6 * math.sin(t * 2.2 + f.Seed)
			end
			-- attacks: pull back during the windup, then lunge and recover
			local at = f.AtkAt
			if at then
				local e = serverNow - at
				if e < f.AtkDur then
					local k = smoothstep(e / f.AtkDur)
					lean = lean + (-math.rad(38) - lean) * k
					rise += 1.2 * k
					h = 0
				elseif e < f.AtkDur + 0.3 then
					local u = (e - f.AtkDur) / 0.3
					if not f.Lunged then
						f.Lunged = true
						JoeKeys.Sound("KeyImpact", pos, 0.6)
					end
					lean = math.rad(75) * math.sin(u * math.pi)
					forward = 3.2 * math.sin(u * math.pi)
					h = 0
				else
					f.AtkAt = nil
				end
			end
		end
		local center = Vector3.new(pos.X, ground + len / 2 * math.cos(lean) + h + rise, pos.Z)
			+ dir * forward
		if not alive and f.DeadAt then
			-- lying on the ground: centre drops to half the key's thickness above the floor
			local k = smoothstep((t - f.DeadAt) / 0.35)
			center = Vector3.new(pos.X, (ground + len / 2) * (1 - k) + (ground + 0.6) * k, pos.Z)
		end
		f.Keys[1]:PivotTo(pose(center, dir, lean))
	end
end)
