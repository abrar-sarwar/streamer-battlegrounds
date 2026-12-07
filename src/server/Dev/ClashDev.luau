--!strict
-- Studio-only secret-event test controls (reached solely through DevTools, which never connects outside Studio).
-- A "counterpart" dummy of the other character lets one tester run the whole event: it presses at BOT_RATE.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CombatService = require("../Combat/CombatService")
local ClashService = require("../Combat/ClashService")

local BOT_RATE = 6

local ClashDev = {}
local bots: { [Player]: CombatService.Entity } = {}
local pending: { [Player]: { Winner: string?, Tie: boolean?, Rate: number? } } = {}

local function removeBot(player: Player)
	local bot = bots[player]
	if bot then
		bots[player] = nil
		CombatService.Unregister(bot.Model)
		bot.Model:Destroy()
	end
end

function ClashDev.SpawnCounterpart(player: Player, ent: CombatService.Entity)
	local mine = ent.Streamer and ent.Streamer.Id
	if mine ~= "caseoh" and mine ~= "joe" then
		return
	end
	removeBot(player)
	local theirs = if mine == "joe" then "caseoh" else "joe"
	local model = Players:CreateHumanoidModelFromDescription(
		Instance.new("HumanoidDescription"),
		Enum.HumanoidRigType.R15
	)
	model.Name = "ClashBot_" .. theirs
	model:PivotTo(ent.Root.CFrame * CFrame.new(0, 0, -18) * CFrame.Angles(0, math.pi, 0))
	model.Parent = Workspace
	local bot = CombatService.Register(model, { IsDummy = true, StreamerId = theirs })
	if not bot then
		model:Destroy()
		return
	end
	bot.Root:SetNetworkOwner(nil)
	bot.Ult = 100
	bots[player] = bot
end

local function apply(player: Player, ent: CombatService.Entity)
	local s = ClashService.Dev.SessionOf(ent)
	local o = pending[player]
	if not s then
		return
	end
	local bot = bots[player]
	if bot and bot.Streamer then
		s.Bot[bot.Streamer.Id] = BOT_RATE
	end
	if o then
		s.ForceWinner = o.Winner
		s.ForceTie = o.Tie
		if o.Rate then
			s.Bot[ent.Streamer and ent.Streamer.Id or "joe"] = o.Rate
		end
		pending[player] = nil
	end
end

-- Fill both meters and start the clash against the counterpart dummy right away.
function ClashDev.Start(player: Player, ent: CombatService.Entity)
	if not bots[player] or not bots[player].Alive then
		ClashDev.SpawnCounterpart(player, ent)
	end
	local bot = bots[player]
	if bot and ent.State == "Idle" then
		ent.Ult, bot.Ult = 100, 100
		ClashService.Dev.Start(ent, bot)
		apply(player, ent)
	end
end

local function set(player: Player, ent: CombatService.Entity, o: any)
	pending[player] = o
	apply(player, ent)
end

function ClashDev.WinCaseOh(player: Player, ent: CombatService.Entity)
	set(player, ent, { Winner = "caseoh" })
end
function ClashDev.WinJoe(player: Player, ent: CombatService.Entity)
	set(player, ent, { Winner = "joe" })
end
function ClashDev.Tie(player: Player, ent: CombatService.Entity)
	set(player, ent, { Tie = true })
end
function ClashDev.Spam(player: Player, ent: CombatService.Entity)
	set(player, ent, { Rate = 200 }) -- the server rate cap must hold this to MaxPressesPerSecond
end
function ClashDev.Disconnect(player: Player, _ent: CombatService.Entity)
	removeBot(player) -- the same path as a participant leaving
end
function ClashDev.FailCinematic(player: Player, _ent: CombatService.Entity)
	CombatService.Remotes.Fx:FireClient(player, "IncidentFail")
end
-- The counterpart presses G (the real activation path: reservation, matching or normal awakening).
function ClashDev.CounterpartAwaken(player: Player, _ent: CombatService.Entity)
	local bot = bots[player]
	if bot then
		CombatService.Awaken(bot, false)
		local s = ClashService.Dev.SessionOf(bot)
		if s and bot.Streamer then
			s.Bot[bot.Streamer.Id] = BOT_RATE
		end
	end
end

function ClashDev.Reset(player: Player, _ent: CombatService.Entity)
	ClashService.Dev.Reset()
	removeBot(player)
	pending[player] = nil
end

Players.PlayerRemoving:Connect(function(p)
	removeBot(p)
	pending[p] = nil
end)

return ClashDev
