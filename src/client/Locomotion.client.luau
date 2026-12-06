--!strict
-- Movement feel: battlegrounds-style combat camera lock (Shift toggles, default ON), sprint
-- (double-tap W, or hold Left Ctrl / R3), and the always-on fight stance / sprint pose.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Clips = require(ReplicatedStorage:WaitForChild("Shared").Animation.Clips)
local Action = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Action") :: RemoteEvent
local player = Players.LocalPlayer

-- ───────────── combat camera lock ─────────────
local lockOn = true
player:SetAttribute("CombatLock", true)
local mouseWasSet = false
player.CameraMinZoomDistance = 14 -- battlegrounds-style distance so the whole fight is readable
player.CameraMaxZoomDistance = 24

ContextActionService:BindAction("CombatLockToggle", function(_, state)
	if state == Enum.UserInputState.Begin then
		lockOn = not lockOn
		player:SetAttribute("CombatLock", lockOn)
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)

local NO_TURN: { [string]: boolean } = {
	Stunned = true,
	Ragdolled = true,
	Grabbed = true,
	Awakening = true,
	Cinematic = true,
	Dead = true,
	Casting = true,
	Dashing = true,
}

-- ───────────── sprint ─────────────
local sprinting = false
local function setSprint(on: boolean)
	if sprinting ~= on then
		sprinting = on
		Action:FireServer("Sprint", on)
	end
end

local lastW = 0
UserInputService.InputBegan:Connect(function(input)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.W then
		local t = os.clock()
		if t - lastW < 0.35 then
			setSprint(true)
		end
		lastW = t
	elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.ButtonR3 then
		setSprint(true)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if
		input.KeyCode == Enum.KeyCode.W
		or input.KeyCode == Enum.KeyCode.LeftControl
		or input.KeyCode == Enum.KeyCode.ButtonR3
	then
		setSprint(false)
	end
end)

-- ───────────── per-frame: turn to camera, pick stance/sprint pose ─────────────
local tracks: { [string]: AnimationTrack } = {}
local tracksFor: Humanoid? = nil

local function getTrack(hum: Humanoid, name: string): AnimationTrack?
	if tracksFor ~= hum then
		tracksFor = hum
		tracks = {}
	end
	local t = tracks[name]
	if t then
		return t
	end
	local id = Clips.GetId(name)
	local animator = hum:FindFirstChildOfClass("Animator")
	if not id or not animator then
		return nil
	end
	local a = Instance.new("Animation")
	a.AnimationId = id
	t = animator:LoadAnimation(a)
	t.Priority = Clips.Defs[name].Priority or Enum.AnimationPriority.Action
	t.Looped = true
	tracks[name] = t
	return t
end

local function want(hum: Humanoid, name: string?)
	for _, n in { "FightStance", "SprintPose" } do
		local t = getTrack(hum, n)
		if t then
			if n == name and not t.IsPlaying then
				t:Play(0.2)
			elseif n ~= name and t.IsPlaying then
				t:Stop(0.2)
			end
		end
	end
end

RunService.RenderStepped:Connect(function()
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not c or not hum or not root or hum.Health <= 0 then
		return
	end
	local state = c:GetAttribute("State")
	local mine = c:GetAttribute("StreamerId") == "ishow_speed"

	local turn = lockOn
		and not NO_TURN[state :: string]
		and player:GetAttribute("DevPanelOpen") ~= true
		and state ~= nil
	if turn then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		mouseWasSet = true
		hum.AutoRotate = false
		local look = Workspace.CurrentCamera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
		end
	else
		hum.AutoRotate = true
		if mouseWasSet then
			mouseWasSet = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end

	if not mine then
		return
	end
	local stateName = state :: string?
	if stateName == "Idle" or stateName == "Attacking" or stateName == "Casting" then
		local fast = hum.WalkSpeed >= 22 and hum.MoveDirection.Magnitude > 0.1
		want(hum, if fast and stateName == "Idle" then "SprintPose" else "FightStance")
	else
		want(hum, nil)
	end
end)
