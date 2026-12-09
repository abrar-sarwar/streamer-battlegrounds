--!strict
-- JUPITER 2011 world event: the server-authoritative coordinator (Phase 1 foundation).
--
-- One EventMachine owns the state; every transition is validated. One event per server, ever: Start refuses unless
-- the machine is Idle. All timers are driven by the single run loop below and carry a run id, so Cleanup (bumping
-- the id) silently kills every pending step. Clients never talk back: there is no client -> server remote.
--
-- Phase 1 scope: Warning countdown (30 s, milestones), Boarding, a placeholder Departure, arrival on the
-- placeholder Jupiter platform, Exploration, then HOLD until a developer ends it (waves, boss, cinematics and the
-- secret key arrive in later phases). A hard watchdog returns everyone to Earth after Safety.MaxEventSeconds.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Jupiter.JupiterEventConfig)
local Machine = require(Shared.Jupiter.EventMachine)
local Rules = require(Shared.Jupiter.EventRules)
local CombatService = require("../Combat/CombatService")
local Remotes = require("./JupiterRemotes")
local World = require("./JupiterWorldService")

type Participant = { Return: CFrame, Index: number }

local JupiterEventService = {}

local machine = Machine.New()
local runId = 0
local participants: { [Player]: Participant } = {}
local stateEndsAt: number? = nil -- Workspace:GetServerTimeNow() timestamp shown on clients
local skip = false -- a developer asked to skip the current timed step
local stopRequested = false
local pendingOutcome: string? = nil
local starting = false
local nextRollAt = 0
local started = false

local R = Remotes.Event

-- ───────────────────────────── helpers ─────────────────────────────

local function log(text: string)
	print("[Jupiter] " .. text)
end

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function setState(to: Machine.State, secondsLeft: number?, info: { [string]: any }?): boolean
	local ok, why = Machine.Go(machine, to)
	if not ok then
		warn("[Jupiter] " .. tostring(why))
		return false
	end
	stateEndsAt = if secondsLeft then serverNow() + secondsLeft else nil
	log("state -> " .. to)
	Remotes.Folder:SetAttribute("State", to)
	Remotes.Folder:SetAttribute("EndsAt", stateEndsAt)
	R:FireAllClients("State", to, stateEndsAt, info)
	return true
end

local function participantList(): { Player }
	local list = {}
	for p in participants do
		table.insert(list, p)
	end
	return list
end

local function fireParticipants(...: any)
	for p in participants do
		R:FireClient(p, ...)
	end
end

local function rootOf(player: Player): BasePart?
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Exclusive-cinematic hold used while a participant is moved. Mirrors ClashService; always undone by release().
local function hold(player: Player)
	local ent = CombatService.ForPlayer(player)
	if not ent or not ent.Alive or ent.Protected then
		return
	end
	CombatService.Push(ent, Vector3.zero, 0.02, true)
	CombatService.SetState(ent, "Cinematic")
	ent.Protected = true
	ent.Root.AssemblyLinearVelocity = Vector3.zero
	ent.Root.Anchored = true
end

local function release(player: Player)
	local ent = CombatService.ForPlayer(player)
	if not ent then
		return
	end
	ent.Protected = false
	if ent.Root.Parent then
		ent.Root.Anchored = false
	end
	if ent.Alive and ent.State == "Cinematic" then
		CombatService.SetState(ent, "Idle")
	end
	CombatService.ReleaseControl(ent)
end

local function moveTo(player: Player, cf: CFrame)
	local root = rootOf(player)
	if not root then
		return
	end
	local ent = CombatService.ForPlayer(player)
	if ent then
		ent.InvulnUntil = math.max(ent.InvulnUntil, CombatService.Now() + 2) -- no landing damage, ever
	end
	root.AssemblyLinearVelocity = Vector3.zero
	local character = player.Character
	if character then
		character:PivotTo(cf)
	end
end

local function eligiblePlayers(): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		local ent = CombatService.ForPlayer(p)
		if rootOf(p) and not (ent and ent.Protected) then
			table.insert(list, p)
		end
	end
	return list
end

-- Waits up to `seconds`; returns false as soon as the run is cancelled or a stop was requested.
local function step(id: number, seconds: number): boolean
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if id ~= runId or stopRequested then
			return false
		end
		if skip then
			skip = false
			break
		end
		task.wait(0.1)
	end
	return id == runId and not stopRequested
end

-- ───────────────────────────── cleanup ─────────────────────────────

local function sendHome(withFade: boolean)
	if withFade then
		fireParticipants("Fade", true, Config.Travel.FadeSeconds)
		task.wait(Config.Travel.FadeSeconds)
	end
	for p, info in participants do
		moveTo(p, info.Return + Vector3.new(0, Config.Safety.ReturnLift, 0))
		release(p)
		R:FireClient(p, "World", false)
	end
	if withFade then
		fireParticipants("Fade", false, Config.Travel.FadeSeconds)
	end
end

-- Idempotent and total: safe to call from any state, any number of times, including after an error.
local function finalize(id: number)
	if id ~= runId then
		return -- a newer run (or an earlier finalize) already owns the machine
	end
	runId += 1 -- every pending step of the old run now exits silently
	local old = participants
	participants = {}
	for p, info in old do
		if p.Parent then
			pcall(function()
				moveTo(p, info.Return + Vector3.new(0, Config.Safety.ReturnLift, 0))
			end)
			pcall(release, p)
			R:FireClient(p, "World", false)
		end
	end
	World.Destroy()
	R:FireAllClients("Reset")
	stopRequested = false
	skip = false
	pendingOutcome = nil
	starting = false
	if Machine.Can(machine, "Cleanup") then
		setState("Cleanup")
	end
	if machine.State == "Cleanup" then
		setState("Cooldown")
		local mine = runId
		task.delay(Config.Schedule.CooldownSeconds, function()
			if runId == mine and machine.State == "Cooldown" then
				setState("Idle")
			end
		end)
	end
	nextRollAt = os.clock() + Rules.NextIntervalSeconds(Config.Schedule, math.random())
	log("cleanup complete")
end

-- Graceful end: bring everyone home from wherever they are, then clean up.
local function windDown(id: number)
	if id ~= runId then
		return
	end
	local outcome = pendingOutcome or "Aborted"
	machine.Outcome = outcome :: any
	if Machine.PlayersOffEarth(machine) then
		if outcome == "Defeat" and Machine.Can(machine, "Defeat") then
			setState("Defeat", nil, { Title = "JUPITER EXPEDITION FAILED" })
			task.wait(3) -- placeholder for the shorter defeat cinematic (Phase 5)
		end
		if id == runId and setState("ReturningToEarth", nil, { Outcome = outcome }) then
			sendHome(true)
			task.wait(Config.Travel.FadeSeconds)
		end
		if id == runId and outcome == "Victory" and Machine.Can(machine, "SecretKeyActive") then
			-- Phase 6 spawns the Forgotten Key here. Phase 1 deliberately spawns nothing.
			setState("SecretKeyActive")
		end
	end
	finalize(id)
end

-- ───────────────────────────── the run ─────────────────────────────

local function boardAll(id: number): boolean
	local index = 0
	for _, p in eligiblePlayers() do
		index += 1
		local root = rootOf(p)
		if root then
			participants[p] = { Return = root.CFrame, Index = index }
			hold(p)
		end
	end
	if index == 0 then
		log("nobody eligible at boarding: aborting")
		return false
	end
	return id == runId
end

local function run(id: number)
	local warn_ = Config.Warning
	-- WARNING: 30 s, absolute end time shared with every client, milestones for the ship
	setState("Warning", warn_.Seconds)
	local endsAt = os.clock() + warn_.Seconds
	local prev = warn_.Seconds :: number
	while true do
		if id ~= runId or stopRequested then
			return windDown(id)
		end
		if skip then
			skip = false
			break
		end
		local left = endsAt - os.clock()
		if left <= 0 then
			break
		end
		for _, t in Rules.CrossedMilestones(prev, left, { warn_.ShipVisibleAt, warn_.EnginesAt }) do
			R:FireAllClients(
				"Milestone",
				if t == warn_.ShipVisibleAt then "ShipVisible" else "EnginesOn"
			)
		end
		prev = left
		task.wait(0.1)
	end

	-- BOARDING: snapshot who is coming, protect them
	if not setState("Boarding", Config.Travel.BoardingSeconds) then
		return windDown(id)
	end
	if not boardAll(id) then
		return windDown(id)
	end
	fireParticipants("Fade", true, Config.Travel.FadeSeconds)
	if not step(id, Config.Travel.BoardingSeconds) then
		return windDown(id)
	end

	-- DEPARTURE: placeholder; the 20-30 s cinematic is Phase 2
	if not setState("Departure", Config.Travel.DepartureSeconds) then
		return windDown(id)
	end
	World.Build()
	if not step(id, Config.Travel.DepartureSeconds) then
		return windDown(id)
	end

	-- ARRIVAL
	if not setState("JupiterArrival") then
		return windDown(id)
	end
	for p, info in participants do
		moveTo(p, World.LandingCFrame(info.Index))
		release(p)
		R:FireClient(p, "World", true)
	end
	fireParticipants("Fade", false, Config.Travel.FadeSeconds)
	if not step(id, Config.Travel.FadeSeconds) then
		return windDown(id)
	end

	-- EXPLORATION, then hold (waves/boss are later phases)
	if not setState("Exploration", Config.Exploration.Seconds) then
		return windDown(id)
	end
	if not step(id, Config.Exploration.Seconds) then
		return windDown(id)
	end
	log("Phase 1 ends here: holding until a developer ends the event (or the watchdog fires)")
	local holding = true
	while holding do
		holding = step(id, 1)
	end
	windDown(id)
end

local function launch()
	runId += 1
	local id = runId
	stopRequested = false
	skip = false
	pendingOutcome = nil
	machine.Outcome = nil
	task.spawn(function()
		local ok, err = xpcall(run, debug.traceback, id)
		if not ok then
			warn("[Jupiter] event error, forcing cleanup: " .. tostring(err))
			finalize(id)
		end
	end)
	-- watchdog: nothing may keep players on Jupiter forever
	task.delay(Config.Safety.MaxEventSeconds, function()
		if id == runId and not stopRequested then
			warn("[Jupiter] watchdog: event exceeded MaxEventSeconds, returning everyone to Earth")
			pendingOutcome = "Aborted"
			stopRequested = true
		end
	end)
	-- bounds check: participants that fall out of the map go back to the landing pad
	task.spawn(function()
		while id == runId do
			task.wait(Config.Safety.BoundsCheckSeconds)
			if id == runId and Machine.PlayersOffEarth(machine) then
				for p, info in participants do
					local root = rootOf(p)
					if root and root.Position.Y < World.FloorY() then
						moveTo(p, World.LandingCFrame(info.Index))
					end
				end
			end
		end
	end)
end

-- ───────────────────────────── public control ─────────────────────────────

function JupiterEventService.Status(): string
	return `state={machine.State} participants={#participantList()} outcome={tostring(
		machine.Outcome
	)}`
end

-- source: "schedule" enforces the player minimum; "dev" only needs one eligible player.
function JupiterEventService.StartEvent(source: string): (boolean, string?)
	if starting or machine.State ~= "Idle" then
		return false, "an event is already running or cooling down (" .. machine.State .. ")"
	end
	local n = #eligiblePlayers()
	if n == 0 then
		return false, "no eligible players"
	end
	if source == "schedule" and n < Config.Schedule.MinPlayers then
		return false, "not enough players"
	end
	starting = true
	launch()
	return true, nil
end

-- Graceful stop (admin cancel): players on Jupiter are returned first.
function JupiterEventService.Stop(reason: string?): boolean
	if not Machine.IsActive(machine) then
		return false
	end
	log("stop requested: " .. tostring(reason))
	pendingOutcome = pendingOutcome or "Aborted"
	stopRequested = true
	return true
end

-- Immediate hard reset, whatever the state. For developers and the error path.
function JupiterEventService.Cleanup()
	finalize(runId)
end

function JupiterEventService.Skip(): boolean
	if machine.State == "Idle" or machine.State == "Cooldown" then
		return false
	end
	skip = true
	return true
end

function JupiterEventService.End(outcome: "Victory" | "Defeat"): boolean
	if not Machine.PlayersOffEarth(machine) then
		return false
	end
	pendingOutcome = outcome
	stopRequested = true
	return true
end

function JupiterEventService.GetState(): Machine.State
	return machine.State
end

function JupiterEventService.IsParticipant(player: Player): boolean
	return participants[player] ~= nil
end

-- ───────────────────────────── developer commands ─────────────────────────────

local function authorized(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if table.find(Config.Dev.DevUserIds, player.UserId) then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId
end

local function reply(player: Player, text: string)
	log(player.Name .. ": " .. text)
	R:FireClient(player, "Notice", text)
end

local function later(phase: string): (Player) -> ()
	return function(p)
		reply(p, "not implemented yet (" .. phase .. ")")
	end
end

local commands: { [string]: (player: Player, arg: string?) -> () } = {
	start = function(p)
		local ok, why = JupiterEventService.StartEvent("dev")
		reply(p, if ok then "event starting" else "refused: " .. tostring(why))
	end,
	stop = function(p)
		reply(
			p,
			if JupiterEventService.Stop("dev stop")
				then "stopping, returning players"
				else "no active event"
		)
	end,
	skipwarning = function(p)
		if machine.State ~= "Warning" then
			return reply(p, "not in the warning")
		end
		JupiterEventService.Skip()
		reply(p, "warning skipped")
	end,
	skiptravel = function(p)
		if machine.State ~= "Boarding" and machine.State ~= "Departure" then
			return reply(p, "not travelling")
		end
		JupiterEventService.Skip()
		reply(p, "travel step skipped")
	end,
	victory = function(p)
		reply(
			p,
			if JupiterEventService.End("Victory")
				then "victory: returning players"
				else "players are not on Jupiter"
		)
	end,
	defeat = function(p)
		reply(
			p,
			if JupiterEventService.End("Defeat")
				then "defeat: returning players"
				else "players are not on Jupiter"
		)
	end,
	cleanup = function(p)
		JupiterEventService.Cleanup()
		reply(p, "hard cleanup done")
	end,
	status = function(p)
		reply(p, JupiterEventService.Status())
	end,
	wave = later("Phase 3: survival waves"),
	spawnboss = later("Phase 4: Mateo boss"),
	bosshealth = later("Phase 4: Mateo boss"),
	spawnkey = later("Phase 6: Forgotten Key"),
	equipmateo = later("Phase 6: playable Mateo"),
	awakening = later("Phase 6: Mateo awakening"),
}

local function onChatted(player: Player, message: string)
	local prefix = Config.Dev.Prefix
	local lowered = string.lower(message)
	if string.sub(lowered, 1, #prefix) ~= prefix then
		return
	end
	if not authorized(player) then
		return -- silent: unauthorized users learn nothing
	end
	local cmd, arg = string.match(lowered, "^" .. prefix .. "%s+(%S+)%s*(.*)$")
	local fn = if cmd then commands[cmd] else nil
	if not fn then
		return reply(
			player,
			"commands: start stop skipwarning skiptravel victory defeat cleanup status (later: wave spawnboss bosshealth spawnkey equipmateo awakening)"
		)
	end
	fn(player, arg)
end

-- ───────────────────────────── lifecycle ─────────────────────────────

function JupiterEventService.Start()
	if started then
		return
	end
	started = true

	CombatService.CanDamage = function(attacker, target)
		if not Config.Players.DisablePvP then
			return true
		end
		local a, t = attacker.Player, target.Player
		return not (a and t and participants[a] and participants[t])
	end

	Players.PlayerAdded:Connect(function(player)
		-- a late joiner learns the current state (warning countdown) but is never boarded mid-event
		R:FireClient(player, "State", machine.State, stateEndsAt)
		player.Chatted:Connect(function(m)
			onChatted(player, m)
		end)
		player.CharacterAdded:Connect(function(character)
			local info = participants[player]
			if not info or not Machine.PlayersOffEarth(machine) then
				return
			end
			-- participant died or reset on Jupiter: DeathPolicy "RespawnAtLanding"
			character:WaitForChild("HumanoidRootPart", 10)
			if participants[player] and Machine.PlayersOffEarth(machine) then
				moveTo(player, World.LandingCFrame(info.Index))
				R:FireClient(player, "World", true)
			end
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.Chatted:Connect(function(m)
			onChatted(player, m)
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		participants[player] = nil
		if
			Machine.IsActive(machine)
			and Machine.PlayersOffEarth(machine)
			and next(participants) == nil
		then
			JupiterEventService.Stop("all participants left")
		end
	end)

	nextRollAt = os.clock() + Rules.NextIntervalSeconds(Config.Schedule, math.random())
	task.spawn(function()
		while true do
			task.wait(5)
			if
				Config.Schedule.AutoSchedule
				and machine.State == "Idle"
				and os.clock() >= nextRollAt
			then
				if Rules.ShouldStart(Config.Schedule, #eligiblePlayers(), math.random()) then
					JupiterEventService.StartEvent("schedule")
				else
					nextRollAt = os.clock()
						+ Rules.NextIntervalSeconds(Config.Schedule, math.random())
				end
			end
		end
	end)
end

return JupiterEventService
