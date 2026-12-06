--!strict
-- Training dummies. They are full combat entities (same health/damage/state rules as players), so every
-- player attack, block, counter and passive is tested against the real pipeline.
-- Behaviour is driven by global toggles (Settings) that the dev panel flips at runtime:
--   Attack: dummies swing M1 chains at nearby players        Block: blocker dummies hold guard
--   Move:   mover dummy patrols                              Trigger(): every dummy swings once, on demand
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config)
local CombatService = require("./CombatService")

export type Kind = "Stationary" | "Blocker" | "Mover" | "Counter" | "Target"

local KIND_COLORS: { [string]: Color3 } = {
	Stationary = Color3.fromRGB(150, 150, 160),
	Blocker = Color3.fromRGB(70, 120, 220),
	Mover = Color3.fromRGB(80, 190, 110),
	Counter = Color3.fromRGB(220, 80, 80),
	Target = Color3.fromRGB(220, 190, 80),
}

local Dummies = {}
Dummies.Settings = { Attack = false, Block = false, Move = false }

type Spec = { Kind: Kind, CFrame: CFrame, Name: string, Patrol: { Vector3 }? }
local specs: { Spec } = {}
local live: { [Model]: Spec } = {}
local folder: Folder? = nil

local function nearestPlayer(from: Vector3, range: number): (CombatService.Entity?, number)
	local best, bestD = nil, range
	for _, p in Players:GetPlayers() do
		local e = CombatService.ForPlayer(p)
		if e and e.Alive then
			local d = (e.Root.Position - from).Magnitude
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	return best, bestD
end

local function face(ent: CombatService.Entity, at: Vector3)
	local p = ent.Root.Position
	ent.Root.CFrame = CFrame.lookAt(p, Vector3.new(at.X, p.Y, at.Z))
end

local function build(spec: Spec): CombatService.Entity?
	local desc = Instance.new("HumanoidDescription")
	local c = KIND_COLORS[spec.Kind]
	desc.HeadColor, desc.TorsoColor, desc.LeftArmColor = c, c, c
	desc.RightArmColor, desc.LeftLegColor, desc.RightLegColor = c, c, c
	local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	model.Name = spec.Name
	model:PivotTo(spec.CFrame)
	model.Parent = folder
	local hum = model:WaitForChild("Humanoid") :: Humanoid
	hum.DisplayName = spec.Name
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local ent = CombatService.Register(model, { IsDummy = true })
	if not ent then
		model:Destroy()
		return nil
	end
	ent.Brain = { Spec = spec, NextAttackAt = 0, PatrolIdx = 1, CounterAt = 0 }
	ent.Root:SetNetworkOwner(nil) -- server simulates dummies
	live[model] = spec
	return ent
end

function Dummies.Init(parent: Instance)
	local f = Instance.new("Folder")
	f.Name = "Dummies"
	f.Parent = parent
	folder = f
end

function Dummies.Add(kind: Kind, cf: CFrame, name: string, patrol: { Vector3 }?)
	local spec: Spec = { Kind = kind, CFrame = cf, Name = name, Patrol = patrol }
	table.insert(specs, spec)
	return build(spec)
end

function Dummies.ClearAll()
	for model in live do
		CombatService.Unregister(model)
		model:Destroy()
	end
	table.clear(live)
end

function Dummies.RespawnAll()
	Dummies.ClearAll()
	for _, spec in specs do
		task.spawn(build, spec)
	end
end

function Dummies.SetHealthAll(value: number)
	for model in live do
		local e = CombatService.Get(model)
		if e then
			CombatService.SetHealth(e, value)
		end
	end
end

function Dummies.Trigger()
	for model in live do
		local e = CombatService.Get(model)
		if e and e.Alive then
			local target = nearestPlayer(e.Root.Position, Config.Dummy.SightRange)
			if target then
				face(e, target.Root.Position)
			end
			CombatService.TryM1(e, false)
		end
	end
end

-- Dummy death -> respawn at its original spot after a short delay.
CombatService.Died.Event:Connect(function(ent: CombatService.Entity)
	if not ent.IsDummy then
		return
	end
	local spec = live[ent.Model]
	task.delay(3, function()
		if ent.Model.Parent then
			CombatService.Unregister(ent.Model)
			live[ent.Model] = nil
			ent.Model:Destroy()
		end
		if spec and folder then
			build(spec)
		end
	end)
end)

-- Counter dummies hit back shortly after being struck (for testing counter moves).
CombatService.Hit.Event:Connect(
	function(attacker: CombatService.Entity?, target: CombatService.Entity)
		if
			not Dummies.Settings.Attack
			or not target.IsDummy
			or not attacker
			or attacker.IsDummy
		then
			return
		end
		local brain = target.Brain
		if brain and brain.Spec.Kind == "Counter" then
			brain.CounterAt = CombatService.Now() + Config.Dummy.CounterDelay
		end
	end
)

local acc = 0
RunService.Heartbeat:Connect(function(dt: number)
	acc += dt
	if acc < 0.1 then
		return -- brains tick at 10 Hz
	end
	acc = 0
	local t = CombatService.Now()
	local s = Dummies.Settings
	for model, spec in live do
		local ent = CombatService.Get(model)
		if not ent or not ent.Alive then
			continue
		end
		local brain = ent.Brain
		local target, dist = nearestPlayer(ent.Root.Position, Config.Dummy.SightRange)

		-- blocking
		if spec.Kind == "Blocker" or spec.Kind == "Target" then
			local want = s.Block and spec.Kind == "Blocker"
			if want and ent.State == "Idle" then
				CombatService.SetBlock(ent, true)
			elseif not want and ent.State == "Blocking" then
				CombatService.SetBlock(ent, false)
			end
		end

		-- patrol
		if spec.Kind == "Mover" and spec.Patrol then
			if s.Move and ent.State == "Idle" then
				local goal = spec.Patrol[brain.PatrolIdx]
				ent.Humanoid.WalkSpeed = 10
				ent.Humanoid:MoveTo(goal)
				local flat = (ent.Root.Position - goal) * Vector3.new(1, 0, 1)
				if flat.Magnitude < 3 then
					brain.PatrolIdx = brain.PatrolIdx % #spec.Patrol + 1
				end
			elseif ent.State == "Idle" then
				ent.Humanoid:MoveTo(ent.Root.Position)
			end
		end

		-- aggression
		if s.Attack and target and ent.State == "Idle" and t >= brain.NextAttackAt then
			if dist <= Config.Dummy.AttackRange and spec.Kind ~= "Blocker" then
				face(ent, target.Root.Position)
				CombatService.TryM1(ent, false)
				if ent.M1Index >= Config.M1ComboLength then
					brain.NextAttackAt = t + Config.Dummy.AttackInterval
				end
			end
		end
		if brain.CounterAt > 0 and t >= brain.CounterAt then
			brain.CounterAt = 0
			if target and dist <= Config.Dummy.AttackRange + 3 then
				face(ent, target.Root.Position)
				CombatService.TryM1(ent, false)
			end
		end
		if ent.State == "Idle" and not s.Move then
			ent.Humanoid.WalkSpeed = Config.Movement.WalkSpeed
		end
	end
end)

return Dummies
