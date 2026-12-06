--!strict
-- Input: sends intent only. ContextActionService gives keyboard, mouse, touch buttons and gamepad from one binding.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Action = Remotes:WaitForChild("Action") :: RemoteEvent
local player = Players.LocalPlayer

local function humanoid(): Humanoid?
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function root(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function upHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.Space)
end

-- M1: tap or hold. Holding repeats the request; the server's recovery/buffer rules decide what actually swings.
local m1Held = false
local function onM1(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		if m1Held then
			return Enum.ContextActionResult.Sink
		end
		m1Held = true
		task.spawn(function()
			while m1Held do
				Action:FireServer("M1", nil, upHeld())
				task.wait(0.07)
			end
		end)
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		m1Held = false
	end
	return Enum.ContextActionResult.Sink
end

local function onBlock(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		Action:FireServer("Block", true)
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		Action:FireServer("Block", false)
	end
	return Enum.ContextActionResult.Sink
end

-- Direction relative to where the character faces. No movement input = backstep.
local function dashDirection(): string
	local hum, r = humanoid(), root()
	if not hum or not r then
		return "B"
	end
	local l = r.CFrame:VectorToObjectSpace(hum.MoveDirection)
	if l.Magnitude < 0.1 then
		return "B"
	end
	if math.abs(l.Z) >= math.abs(l.X) then
		return if l.Z < 0 then "F" else "B"
	end
	return if l.X > 0 then "R" else "L"
end

local function onDash(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		Action:FireServer("Dash", dashDirection())
	end
	return Enum.ContextActionResult.Sink
end

local function ability(slot: number)
	return function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			Action:FireServer("Ability", slot)
		end
		return Enum.ContextActionResult.Sink
	end
end

local function onAwaken(_, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		Action:FireServer("Awaken")
	end
	return Enum.ContextActionResult.Sink
end

ContextActionService:BindAction(
	"CombatM1",
	onM1,
	true,
	Enum.UserInputType.MouseButton1,
	Enum.KeyCode.ButtonR2
)
ContextActionService:BindAction("CombatBlock", onBlock, true, Enum.KeyCode.F, Enum.KeyCode.ButtonL2)
ContextActionService:BindAction("CombatDash", onDash, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)
ContextActionService:BindAction(
	"CombatA1",
	ability(1),
	true,
	Enum.KeyCode.One,
	Enum.KeyCode.ButtonX
)
ContextActionService:BindAction(
	"CombatA2",
	ability(2),
	true,
	Enum.KeyCode.Two,
	Enum.KeyCode.ButtonY
)
ContextActionService:BindAction(
	"CombatA3",
	ability(3),
	true,
	Enum.KeyCode.Three,
	Enum.KeyCode.ButtonL1
)
ContextActionService:BindAction(
	"CombatA4",
	ability(4),
	true,
	Enum.KeyCode.Four,
	Enum.KeyCode.ButtonR1
)
ContextActionService:BindAction(
	"CombatAwaken",
	onAwaken,
	true,
	Enum.KeyCode.G,
	Enum.KeyCode.ButtonA
)

-- Touch button layout (right side, thumb reachable).
local touch: { [string]: { Pos: UDim2, Label: string } } = {
	CombatM1 = { Pos = UDim2.new(1, -110, 1, -110), Label = "M1" },
	CombatBlock = { Pos = UDim2.new(1, -200, 1, -80), Label = "BLK" },
	CombatDash = { Pos = UDim2.new(1, -110, 1, -200), Label = "DASH" },
	CombatA1 = { Pos = UDim2.new(1, -290, 1, -110), Label = "1" },
	CombatA2 = { Pos = UDim2.new(1, -290, 1, -190), Label = "2" },
	CombatA3 = { Pos = UDim2.new(1, -210, 1, -270), Label = "3" },
	CombatA4 = { Pos = UDim2.new(1, -130, 1, -290), Label = "4" },
	CombatAwaken = { Pos = UDim2.new(1, -40, 1, -290), Label = "G" },
}
for name, info in touch do
	ContextActionService:SetPosition(name, info.Pos)
	ContextActionService:SetTitle(name, info.Label)
end

-- Double-tap W to sprint; release W to stop.
local lastW = 0
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= Enum.KeyCode.W then
		return
	end
	local t = os.clock()
	if t - lastW < 0.3 then
		Action:FireServer("Sprint", true)
	end
	lastW = t
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.W then
		Action:FireServer("Sprint", false)
	end
end)
