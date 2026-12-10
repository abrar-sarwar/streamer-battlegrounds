--!strict
-- Developer controls. Studio-only: outside Studio this module never connects its handler, so a
-- production server ignores every Dev remote call.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Stats = game:GetService("Stats")

local CombatService = require("../Combat/CombatService")
local Dummies = require("../Combat/Dummies")
local Lab = require("./CombatLab")
local KaiService = require("../Combat/KaiService")
local AccessService = require("../Combat/AccessService")
local ClashDev = require("./ClashDev")
local JupiterEventService = require("../Jupiter/JupiterEventService")
local Roster = require(game:GetService("ReplicatedStorage").Shared.Combat.Roster)

local DevTools = {}

if not RunService:IsStudio() then
	return DevTools
end

local state = {
	Hitboxes = false,
	Markers = false,
	NoCooldowns = false,
	Passive = true,
	DummyAttack = false,
	DummyBlock = false,
	DummyMove = false,
	Diag = false,
}

local function pushState(player: Player)
	CombatService.Remotes.Fx:FireClient(player, "DevState", table.clone(state))
end

local function finite(n: unknown): number?
	if type(n) == "number" and n == n and math.abs(n) ~= math.huge then
		return n
	end
	return nil
end

local handlers: { [string]: (player: Player, ent: CombatService.Entity, arg: unknown) -> () } = {
	HealSelf = function(_, ent)
		CombatService.SetHealth(ent, ent.MaxHealth)
	end,
	SetHealth = function(_, ent, arg)
		local n = finite(arg)
		if n then
			CombatService.SetHealth(ent, n)
		end
	end,
	-- Heavyweight/Crashout thresholds: sets health to a fraction of max (clamped 1%..100%).
	SetHealthPct = function(_, ent, arg)
		local n = finite(arg)
		if n then
			CombatService.SetHealth(ent, ent.MaxHealth * math.clamp(n, 0.01, 1))
		end
	end,
	-- Character switch (whitelisted ids only; Studio-only like every dev command).
	SetStreamer = function(_, ent, arg)
		if type(arg) == "string" and table.find(Roster, arg) then
			CombatService.SetStreamer(ent, arg)
		end
	end,
	-- Kai passive: sets Hype to a level's threshold (0 resets). Studio-only like every dev command.
	KaiHype = function(_, ent, arg)
		local n = finite(arg)
		if n and ent.Streamer and ent.Streamer.Id == "kai_cenat" then
			if n <= 0 then
				KaiService.Reset(ent)
			else
				KaiService.SetLevel(ent, math.floor(math.clamp(n, 0, 4)))
			end
		end
	end,
	SetDummyHealth = function(_, _, arg)
		local n = finite(arg)
		if n then
			Dummies.SetHealthAll(n)
		end
	end,
	UltFill = function(_, ent)
		ent.Ult = 100
	end,
	UltEmpty = function(_, ent)
		ent.Ult = 0
		CombatService.EndAwakening(ent)
	end,
	ResetCooldowns = function(_, ent)
		CombatService.ResetCooldowns(ent)
		table.clear(ent.DashReady)
		ent.RecoverReadyAt = 0
	end,
	ToggleNoCooldowns = function(_, ent)
		state.NoCooldowns = not state.NoCooldowns
		ent.Dev.NoCooldowns = state.NoCooldowns
		if state.NoCooldowns then
			CombatService.ResetCooldowns(ent)
		end
	end,
	ToggleHitboxes = function()
		state.Hitboxes = not state.Hitboxes
		CombatService.ShowHitboxes = state.Hitboxes
	end,
	ToggleMarkers = function()
		state.Markers = not state.Markers
	end,
	RespawnDummies = function()
		Dummies.RespawnAll()
	end,
	ResetLab = function()
		Lab.Reset()
	end,
	DummyAttack = function()
		state.DummyAttack = not state.DummyAttack
		Dummies.Settings.Attack = state.DummyAttack
	end,
	DummyBlock = function()
		state.DummyBlock = not state.DummyBlock
		Dummies.Settings.Block = state.DummyBlock
	end,
	DummyMove = function()
		state.DummyMove = not state.DummyMove
		Dummies.Settings.Move = state.DummyMove
	end,
	DummyTrigger = function()
		Dummies.Trigger()
	end,
	TogglePassive = function(_, ent)
		state.Passive = not state.Passive
		ent.Dev.PassiveEnabled = state.Passive
	end,
	Awaken = function(_, ent)
		if ent.Awakened then
			CombatService.EndAwakening(ent)
		elseif ent.State == "Idle" then
			CombatService.Awaken(ent, true)
		end
	end,
	JoeGrant = function(player)
		AccessService.SetOverride(player, "joe", true)
	end,
	JoeRevoke = function(player)
		AccessService.SetOverride(player, "joe", false)
	end,
	JoeTimedGrant = function(player)
		AccessService.SetOverride(player, "joe", nil)
		AccessService.GrantFor(player, "joe", 60)
	end,
	ClashCounterpart = ClashDev.SpawnCounterpart,
	ClashStart = ClashDev.Start,
	ClashCounterpartG = ClashDev.CounterpartAwaken,
	ClashWinCaseOh = ClashDev.WinCaseOh,
	ClashWinJoe = ClashDev.WinJoe,
	ClashTie = ClashDev.Tie,
	ClashSpam = ClashDev.Spam,
	ClashDisconnect = ClashDev.Disconnect,
	ClashFailCinematic = ClashDev.FailCinematic,
	ClashReset = ClashDev.Reset,
	-- "/jupiter <command>" lines from the panel's JUPITER 2011 EVENT section
	Jupiter = function(player, _ent, arg)
		if type(arg) == "string" then
			JupiterEventService.RunDev(player, "/jupiter " .. arg)
		end
	end,
	ToggleDiag = function()
		state.Diag = not state.Diag
	end,
}

CombatService.Remotes.Dev.OnServerEvent:Connect(
	function(player: Player, command: unknown, arg: unknown)
		if type(command) ~= "string" then
			return
		end
		local handler = handlers[command]
		local ent = CombatService.ForPlayer(player)
		if handler and ent then
			handler(player, ent, arg)
			pushState(player)
		end
	end
)

-- Basic diagnostics (only sent while enabled).
task.spawn(function()
	while true do
		task.wait(1)
		if state.Diag then
			local entCount = 0
			for _ in CombatService.All() do
				entCount += 1
			end
			local info = {
				Instances = #Workspace:GetDescendants(),
				Entities = entCount,
				Hits = CombatService.DiagHits,
				MemMB = math.floor(Stats:GetTotalMemoryUsageMb()),
				HeartbeatMs = math.floor(Stats.HeartbeatTimeMs * 100) / 100,
			}
			for _, p in game:GetService("Players"):GetPlayers() do
				local ent = CombatService.ForPlayer(p)
				local bonus = if ent then CombatService.PassiveBonus(ent) else 0
				info.CrashoutBonus = bonus
				CombatService.Remotes.Fx:FireClient(p, "DevDiag", info)
			end
		end
	end
end)

return DevTools
