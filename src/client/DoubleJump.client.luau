--!strict
-- Jump rules: no jumping while punching or otherwise busy, except a fresh press on the 3rd punch (jump, then
-- the 4th hit is the downslam). Holding jump from earlier stays grounded, so the 4th hit is the uppercut. And one extra jump in mid-air. The owner simulates its own character, so this is done on the client; it is only
-- allowed while the server says the fighter is free (Idle), never during stun, attacks or casts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config)
local player = Players.LocalPlayer
local SoundKit = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript
) :: any
local HitFx = require(script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("HitFx"))

local used = false
local airSince = 0
local lastRequest = 0

local heldSinceBefore = false -- jump was already down when the 3rd punch started

local function fighting(character: Model): boolean
	local state = character:GetAttribute("State")
	if
		character:GetAttribute("ComboStep") == 3
		and (state == "Attacking" or state == "Idle")
		and not heldSinceBefore
	then
		return false
	end
	return os.clock() < ((player:GetAttribute("PunchingUntil") :: number?) or 0)
		or (state ~= nil and state ~= "Idle")
end

RunService.Heartbeat:Connect(function()
	if not UserInputService:IsKeyDown(Enum.KeyCode.Space) then
		heldSinceBefore = false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not fighting(character))
	end
end)

local function bind(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	used = false
	heldSinceBefore = false
	character:GetAttributeChangedSignal("ComboStep"):Connect(function()
		heldSinceBefore = character:GetAttribute("ComboStep") == 3
			and UserInputService:IsKeyDown(Enum.KeyCode.Space)
	end)
	humanoid.StateChanged:Connect(function(_, state)
		if state == Enum.HumanoidStateType.Landed or state == Enum.HumanoidStateType.Running then
			used = false
		elseif
			state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
		then
			if humanoid.FloorMaterial == Enum.Material.Air then
				airSince = os.clock()
			end
		end
	end)
end

UserInputService.JumpRequest:Connect(function()
	-- JumpRequest repeats every frame while the button is held: only a fresh press counts.
	local fresh = os.clock() - lastRequest > 0.08
	lastRequest = os.clock()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not fresh or used or not character or not humanoid or not root then
		return
	end
	local state = humanoid:GetState()
	local airborne = state == Enum.HumanoidStateType.Freefall
		or state == Enum.HumanoidStateType.Jumping
	if not airborne or os.clock() - airSince < 0.12 or fighting(character) then
		return
	end
	used = true
	SoundKit.Play("jump", root)
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, Config.DoubleJump.Speed, v.Z)
	HitFx.Shockwave(root.Position - Vector3.new(0, 2.8, 0), 5)
end)

player.CharacterAdded:Connect(bind)
if player.Character then
	bind(player.Character)
end
