--!strict
-- Server bootstrap: registers player characters as combat entities, builds the Combat Lab in Studio.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatService = require("./Combat/CombatService")
local Validate = require(ReplicatedStorage:WaitForChild("Shared").Streamers.Validate)

local STREAMER_ID = "ishow_speed" -- single character in this phase; character select comes later

local streamer = CombatService.GetStreamer(STREAMER_ID)
assert(streamer, "missing streamer module " .. STREAMER_ID)
local problem = Validate(streamer)
assert(problem == nil, problem)

require("./Abilities/Register")

local function onCharacter(player: Player, character: Model)
	local hum = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not hum or not root then
		return
	end
	hum.RequiresNeck = false
	CombatService.Register(character, { Player = player, StreamerId = STREAMER_ID })
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(c)
		onCharacter(player, c)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	onPlayer(p)
end

if RunService:IsStudio() then
	local Lab = require("./Dev/CombatLab")
	Lab.Build()
	require("./Dev/DevTools")
end
