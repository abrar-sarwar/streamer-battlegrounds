--!strict
-- Owner-side dash: predicts the movement the moment Q is pressed (the client simulates its own character), while
-- the server validates the request, owns the state/cooldown and decides contact. Only horizontal force is
-- applied, so gravity, slopes and floors behave normally.
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local DashMath = require(Shared.Combat.DashMath)
local Action = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Action") :: RemoteEvent

local player = Players.LocalPlayer
local DashController = {}

local CANCEL: { [string]: boolean } = {
	Stunned = true,
	Ragdolled = true,
	Grabbed = true,
	Awakening = true,
	Cinematic = true,
	Casting = true,
	Dead = true,
}

local dirs: { [string]: Vector3 } = {
	F = Vector3.new(0, 0, -1),
	B = Vector3.new(0, 0, 1),
	L = Vector3.new(-1, 0, 0),
	R = Vector3.new(1, 0, 0),
}

local readyAt: { [string]: number } = {}
local cancelCurrent: (() -> ())? = nil

local function direction(hum: Humanoid, root: BasePart): string
	local function down(k: Enum.KeyCode)
		return UserInputService:IsKeyDown(k)
	end
	local w, a = down(Enum.KeyCode.W), down(Enum.KeyCode.A)
	local s, d = down(Enum.KeyCode.S), down(Enum.KeyCode.D)
	if w or a or s or d then
		return DashMath.FromKeys(w, a, s, d)
	end
	local l = root.CFrame:VectorToObjectSpace(hum.MoveDirection) -- touch / gamepad stick
	if l.Magnitude < 0.2 then
		return "F"
	end
	if math.abs(l.Z) >= math.abs(l.X) then
		return if l.Z < 0 then "F" else "B"
	end
	return if l.X > 0 then "R" else "L"
end

-- Another fighter right in front: a forward dash stops on them.
local function contact(me: Model, pos: Vector3, dir: Vector3): boolean
	for _, other in CollectionService:GetTagged("CombatEntity") do
		local r = other ~= me and other:FindFirstChild("HumanoidRootPart")
		if r and r:IsA("BasePart") and other:GetAttribute("Alive") ~= false then
			local gap = r.Position - pos
			local flat = Vector3.new(gap.X, 0, gap.Z)
			if
				math.abs(gap.Y) < 6
				and flat.Magnitude <= Config.Dash.StopDistance
				and (flat.Magnitude < 0.6 or flat.Unit:Dot(dir) >= 0.2)
			then
				return true
			end
		end
	end
	return false
end

local function run(
	model: Model,
	hum: Humanoid,
	root: BasePart,
	dirKey: string,
	profile: any,
	speedMult: number
)
	local dir = root.CFrame:VectorToWorldSpace(dirs[dirKey])
	dir = Vector3.new(dir.X, 0, dir.Z).Unit

	local att = Instance.new("Attachment")
	att.Name = "DashAttachment"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "DashMover"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	lv.MaxAxesForce = Vector3.new(1e6, 0, 1e6) -- never holds the character up or down
	lv.VectorVelocity = Vector3.zero
	lv.Parent = root
	model:SetAttribute("LocalDash", true)

	local walls = RaycastParams.new()
	walls.FilterType = Enum.RaycastFilterType.Exclude
	walls.FilterDescendantsInstances = CollectionService:GetTagged("CombatEntity")
	walls.RespectCanCollide = true

	local elapsed = 0
	local conn: RBXScriptConnection
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		conn:Disconnect()
		att:Destroy()
		lv:Destroy()
		model:SetAttribute("LocalDash", nil)
		if root.Parent and not root.Anchored and hum.MoveDirection.Magnitude < 0.1 then
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0)
		end
		if cancelCurrent == finish then
			cancelCurrent = nil
		end
	end
	cancelCurrent = finish

	conn = RunService.PreSimulation:Connect(function(dt)
		if
			not root.Parent
			or hum.Health <= 0
			or root.Anchored
			or CANCEL[model:GetAttribute("State") :: string]
			or root:FindFirstChild("CombatPush") -- a server push (knockback) owns the velocity now
			or elapsed >= profile.Duration
		then
			finish()
			return
		end
		if dirKey == "F" then
			local want = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
			local camera = Workspace.CurrentCamera
			if player:GetAttribute("CombatLock") == true and camera then
				local look = camera.CFrame.LookVector
				want = Vector3.new(look.X, 0, look.Z)
			end
			if want.Magnitude > 0.1 then
				want = want.Unit
				local angle = math.atan2(dir:Cross(want).Y, dir:Dot(want))
				local limit = math.rad(Config.Dash.SteerRate) * math.min(dt, 0.05)
				dir = CFrame.Angles(0, math.clamp(angle, -limit, limit), 0):VectorToWorldSpace(dir)
				root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			end
			if contact(model, root.Position, dir) then
				finish()
				return
			end
		end
		local speed = DashMath.Speed(profile.Distance * speedMult, profile.Duration, elapsed, dt)
		elapsed += dt
		local hit = Workspace:Blockcast(
			CFrame.lookAt(root.Position, root.Position + dir),
			Vector3.new(2, 2.5, 1),
			dir * (speed * dt + 1),
			walls
		)
		if hit and math.abs(hit.Normal.Y) < 0.7 then
			finish() -- a wall: stop short, never push into it
			return
		end
		lv.VectorVelocity = dir * speed
	end)
	return dir
end

function DashController.Cancel()
	if cancelCurrent then
		cancelCurrent()
	end
end

-- onStart(model, dirKey, dir, duration) plays the local animation and effects.
function DashController.Bind(onStart: (Model, string, Vector3, number) -> ())
	ContextActionService:BindAction("CombatDash", function(_, state: Enum.UserInputState)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Sink
		end
		local model = player.Character
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		local root = model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not model or not hum or not root or hum.Health <= 0 then
			return Enum.ContextActionResult.Sink
		end
		local dirKey = direction(hum, root)
		local st = model:GetAttribute("State")
		if st == "Ragdolled" then
			Action:FireServer("Dash", dirKey) -- evasive recovery: server-driven
			return Enum.ContextActionResult.Sink
		end
		local name = DashMath.Profile(dirKey) :: string
		local profile = (Config.Dash :: any)[name]
		local t = os.clock()
		local confirmed = st == "Attacking"
			and dirKey ~= "F"
			and model:GetAttribute("DashCancel") == true
		if
			(st ~= "Idle" and st ~= "Blocking" and not confirmed)
			or cancelCurrent
			or t < (readyAt[name] or 0)
		then
			return Enum.ContextActionResult.Sink
		end
		readyAt[name] = t + profile.Cooldown
		Action:FireServer("Dash", dirKey)
		local mult = model:GetAttribute("SpeedMult")
		local dir =
			run(model, hum, root, dirKey, profile, if type(mult) == "number" then mult else 1)
		onStart(model, dirKey, dir, profile.Duration)
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)
	ContextActionService:SetPosition("CombatDash", UDim2.new(1, -110, 1, -200))
	ContextActionService:SetTitle("CombatDash", "DASH")
	local cooldown = ReplicatedStorage.CombatRemotes:WaitForChild("Cooldown") :: RemoteEvent
	cooldown.OnClientEvent:Connect(function(id: unknown)
		if id == "*" then
			table.clear(readyAt) -- dev reset / character switch
		end
	end)
	player.CharacterAdded:Connect(function()
		table.clear(readyAt)
		DashController.Cancel()
	end)
end

return DashController
