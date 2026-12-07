--!strict
-- Server-side character entitlement. Publishes Player attribute "Unlocked_<id>" for the menu (presentation only);
-- every selection and spawn is re-checked here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local Entitlements = require(Shared.Combat.Entitlements)
local CombatService = require("./CombatService")

local AccessService = {}

local overrides: { [number]: { [string]: boolean } } = {}
local grants: { [number]: { [string]: number } } = {}

function AccessService.Allowed(player: Player, id: string): boolean
	local policy = (Config.Access :: any)[id]
	return Entitlements.Allowed(policy, {
		UserId = player.UserId,
		CreatorUserId = if game.CreatorType == Enum.CreatorType.User then game.CreatorId else 0,
		IsStudio = RunService:IsStudio(),
		UnixTime = os.time(),
		Override = overrides[player.UserId] and overrides[player.UserId][id],
		GrantUntil = grants[player.UserId] and grants[player.UserId][id],
	})
end

local function refresh(player: Player)
	for id in Config.Access :: any do
		local ok = AccessService.Allowed(player, id)
		player:SetAttribute("Unlocked_" .. id, ok)
		if not ok and player:GetAttribute("StreamerId") == id then
			local ent = CombatService.ForPlayer(player)
			if ent and CombatService.SetStreamer(ent, "ishow_speed") then
				continue
			end
			player:SetAttribute("StreamerId", "ishow_speed") -- applies on respawn
		end
	end
end
AccessService.Refresh = refresh

-- Session grant (true), revoke (false) or back to the configured policy (nil).
function AccessService.SetOverride(player: Player, id: string, value: boolean?)
	local t = overrides[player.UserId] or {}
	overrides[player.UserId] = t
	t[id] = value :: any
	refresh(player)
end

-- Temporary promotional unlock for this server session.
function AccessService.GrantFor(player: Player, id: string, seconds: number)
	local t = grants[player.UserId] or {}
	grants[player.UserId] = t
	t[id] = os.time() + seconds
	refresh(player)
end

CombatService.CanSelect = AccessService.Allowed

Players.PlayerAdded:Connect(refresh)
for _, p in Players:GetPlayers() do
	refresh(p)
end
-- timed grants and events expire without anyone pressing anything
task.spawn(function()
	while true do
		task.wait(30)
		for _, p in Players:GetPlayers() do
			refresh(p)
		end
	end
end)

return AccessService
