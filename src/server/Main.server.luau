--!strict
-- Server bootstrap: registers player characters as combat entities, builds the Combat Lab in Studio.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatService = require("./Combat/CombatService")
local AccessService = require("./Combat/AccessService")
local Validate = require(ReplicatedStorage:WaitForChild("Shared").Streamers.Validate)

-- Every playable streamer module is validated at startup. A player's character is the StreamerId attribute on
-- the Player (set by character select / the Studio dev panel); it survives respawns and defaults to Speed.
local DEFAULT_STREAMER = "ishow_speed"
for _, id in require(ReplicatedStorage.Shared.Combat.Roster) do
	local streamer = CombatService.GetStreamer(id)
	assert(streamer, "missing streamer module " .. id)
	local problem = Validate(streamer)
	assert(problem == nil, problem)
end

require("./Combat/KaiService") -- Kai passive (Hype) listeners
require("./Combat/CuffemService") -- Cuffem passive, fear, poison, form
require("./Abilities/Register")
require("./Combat/ParanoiaService")
require("./Combat/ClashService")
require("./Combat/SettingsService")
require("./Jupiter/JupiterEventService").Start() -- JUPITER 2011 world event (dev-started until AutoSchedule is enabled)

local function onCharacter(player: Player, character: Model)
	local hum = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not hum or not root then
		return
	end
	hum.RequiresNeck = false
	local id = player:GetAttribute("StreamerId")
	if
		type(id) ~= "string"
		or not CombatService.GetStreamer(id)
		or not AccessService.Allowed(player, id)
	then
		id = DEFAULT_STREAMER
	end
	player:SetAttribute("StreamerId", id)
	CombatService.Register(character, { Player = player, StreamerId = id })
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
