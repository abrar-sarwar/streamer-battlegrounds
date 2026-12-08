--!strict
-- Sounds that belong to no particular effect script: menus, jumping and landing, knockouts.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local SoundKit = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript
) :: any

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function button(inst: Instance)
	if inst:IsA("GuiButton") and not inst:FindFirstAncestor("DevPanel") then
		inst.Activated:Connect(function()
			SoundKit.Play("ui_click")
		end)
	end
end
playerGui.DescendantAdded:Connect(button)
for _, d in playerGui:GetDescendants() do
	button(d)
end

local function bind(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local fallSpeed = 0
	humanoid.StateChanged:Connect(function(old, state)
		if state == Enum.HumanoidStateType.Freefall then
			fallSpeed = 0
		elseif state == Enum.HumanoidStateType.Landed then
			SoundKit.Play(if fallSpeed > 75 then "land_heavy" else "land", root)
		elseif
			state == Enum.HumanoidStateType.Jumping and old == Enum.HumanoidStateType.Freefall
		then
			SoundKit.Play("jump", root)
		end
	end)
	task.spawn(function()
		while character.Parent do
			fallSpeed = math.max(fallSpeed, -root.AssemblyLinearVelocity.Y)
			task.wait(0.1)
		end
	end)
end
player.CharacterAdded:Connect(bind)
if player.Character then
	task.spawn(bind, player.Character)
end

local function watch(model: Instance)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") then
		humanoid.Died:Connect(function()
			SoundKit.Play("knockout", root.Position)
		end)
	end
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(function(model)
	task.defer(watch, model)
end)
for _, model in CollectionService:GetTagged("CombatEntity") do
	watch(model)
end
