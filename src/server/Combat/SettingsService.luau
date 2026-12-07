--!strict
-- Saves player settings. A data store that is unavailable (Studio without API access) only means settings last
-- for the session; nothing else depends on it.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage:WaitForChild("Shared").Combat.Settings)
local Remotes = require("./Remotes")

local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore("PlayerSettings_v1")
end)

local current: { [Player]: { [string]: number } } = {}
local dirty: { [Player]: boolean } = {}
local lastSet: { [Player]: number } = {}

local function load(player: Player)
	local raw = nil
	if store then
		pcall(function()
			raw = (store :: DataStore):GetAsync(tostring(player.UserId))
		end)
	end
	if player.Parent and not dirty[player] then
		current[player] = Settings.Sanitize(raw)
		Remotes.Settings:FireClient(player, current[player])
	end
end

local function save(player: Player)
	local data = current[player]
	if store and data and dirty[player] then
		dirty[player] = nil
		pcall(function()
			(store :: DataStore):SetAsync(tostring(player.UserId), data)
		end)
	end
end

Remotes.Settings.OnServerEvent:Connect(function(player: Player, raw: unknown)
	if raw == nil then
		if current[player] then
			Remotes.Settings:FireClient(player, current[player]) -- the menu asked for what is loaded
		end
		return
	end
	local t = os.clock()
	if t - (lastSet[player] or 0) < 0.05 then
		return
	end
	lastSet[player] = t
	current[player] = Settings.Sanitize(raw)
	dirty[player] = true
end)

Players.PlayerAdded:Connect(load)
for _, p in Players:GetPlayers() do
	task.spawn(load, p)
end
Players.PlayerRemoving:Connect(function(player)
	save(player)
	current[player], dirty[player], lastSet[player] = nil, nil, nil
end)
game:BindToClose(function()
	for player in current do
		save(player)
	end
end)

return {}
