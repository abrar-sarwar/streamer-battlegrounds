--!strict
-- Creates the combat remotes once. Clients WaitForChild them under ReplicatedStorage.CombatRemotes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "CombatRemotes"

local function make(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = folder
	return r
end

local remotes = {
	Action = make("Action"), -- client -> server: intent only
	Fx = make("Fx"), -- server -> clients: presentation events
	Cooldown = make("Cooldown"), -- server -> owner: ability cooldown timing for the HUD
	Dev = make("Dev"), -- client -> server: Studio-only dev commands (ignored outside Studio)
	Settings = make("Settings"), -- both ways: a whitelisted settings table, saved per player
	Clash = make("Clash"), -- secret event: server -> participants state, participant -> server press/release only
}
folder.Parent = ReplicatedStorage

return remotes
