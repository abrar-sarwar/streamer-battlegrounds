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
local Ship = require("./SpaceshipService")
local Infected = require("./KeyInfectedService")
local Waves = require("./SurvivalWaveService")
local Boss = require("./MateoBossService")
local Story = require("./StoryService")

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
local spectators: { [Player]: boolean } = {}
local waveRestart: number? = nil
local skipWaves = false -- developer: go straight to the boss
local storyPlayed = false -- the ending cinematic ran, so the cinematic return replaces the plain fade
local fast = false -- developer fast-forward (wave command): travel and waiting steps shrink to ~1 s
local inShip = false -- participants are seated in the shared ship interior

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

local function T(seconds: number): number
	return if fast then math.min(seconds, 1) else seconds
end

-- Participants who can fight right now (alive, not spectating).
local function aliveEntities(): { CombatService.Entity }
	local list = {}
	for p in participants do
		local ent = CombatService.ForPlayer(p)
		if ent and ent.Alive and not spectators[p] and not ent.Protected then
			table.insert(list, ent)
		end
	end
	return list
end

local function a_isParticipant(e: CombatService.Entity): boolean
	return e.Player ~= nil and participants[e.Player] ~= nil
end

local function reviveAll()
	for p, info in participants do
		if spectators[p] then
			spectators[p] = nil
			R:FireClient(p, "Spectate", false)
			release(p)
			if rootOf(p) then
				moveTo(p, World.CheckpointCFrame(info.Index))
			end
		end
		local ent = CombatService.ForPlayer(p)
		if ent and ent.Alive then
			CombatService.Heal(ent, ent.MaxHealth) -- revived players come back whole; survivors heal in the wave service
		end
	end
end

local function sendToDeck(player: Player)
	local root = rootOf(player)
	if not root then
		return
	end
	moveTo(
		player,
		CFrame.new(World.SpectatorDeck + Vector3.new(math.random(-12, 12), 4, math.random(-12, 12)))
	)
	hold(player)
	R:FireClient(player, "Spectate", true)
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
	for _, p in Players:GetPlayers() do
		p:SetAttribute("JupiterParticipant", nil)
	end
	for p, info in old do
		if p.Parent then
			pcall(function()
				moveTo(p, info.Return + Vector3.new(0, Config.Safety.ReturnLift, 0))
			end)
			pcall(release, p)
			R:FireClient(p, "World", false)
		end
	end
	table.clear(spectators)
	waveRestart = nil
	skipWaves = false
	storyPlayed = false
	Boss.Cleanup()
	Story.Cleanup()
	fast = false
	Infected.ClearAll()
	World.Destroy()
	Ship.DestroyAll()
	inShip = false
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
			Story.RunDefeat({
				Running = function()
					return id == runId
				end,
				Participants = participantList,
			})
		end
		if id == runId and setState("ReturningToEarth", nil, { Outcome = outcome }) then
			if storyPlayed and outcome == "Victory" then
				local returns: { [Player]: CFrame } = {}
				for p, info in participants do
					returns[p] = info.Return
				end
				Story.ReturnToEarth({
					Running = function()
						return id == runId
					end,
					Participants = participantList,
				}, returns, Config.Travel.FadeSeconds)
			else
				sendHome(true)
			end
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
			p:SetAttribute("JupiterParticipant", true) -- clients read this to draw the boarding beam
			hold(p)
		end
	end
	if index == 0 then
		log("nobody eligible at boarding: aborting")
		return false
	end
	return id == runId
end

-- Centre of everyone who could board: the ship hovers above it.
local function boardingCentroid(): Vector3
	local sum, n = Vector3.zero, 0
	for _, p in eligiblePlayers() do
		local root = rootOf(p)
		if root then
			sum += root.Position
			n += 1
		end
	end
	return if n > 0 then sum / n else Vector3.new(0, 20, 0)
end

local function run(id: number)
	local warn_ = Config.Warning
	-- the shared interior and the ship are built early, off the critical path
	task.spawn(Ship.BuildInterior)
	-- WARNING: 30 s, absolute end time shared with every client, milestones for the ship
	setState("Warning", T(warn_.Seconds))
	local endsAt = os.clock() + T(warn_.Seconds)
	local prev = T(warn_.Seconds) :: number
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
			if t == warn_.ShipVisibleAt then
				Ship.BuildExterior(boardingCentroid())
			end
			R:FireAllClients(
				"Milestone",
				if t == warn_.ShipVisibleAt then "ShipVisible" else "EnginesOn",
				serverNow()
			)
		end
		prev = left
		task.wait(0.1)
	end

	-- BOARDING: snapshot who is coming, protect them; the ship descends and the beam takes them (client sequence)
	if not Ship.ExteriorPosition() then
		Ship.BuildExterior(boardingCentroid()) -- the warning was skipped
	end
	if not setState("Boarding", T(Config.Travel.BoardingSeconds)) then
		return windDown(id)
	end
	if not boardAll(id) then
		return windDown(id)
	end
	task.spawn(World.Build) -- the planet builds while everyone is in transit
	local beamFade = math.max(0.3, T(Config.Travel.BoardingSeconds) - Config.Travel.FadeSeconds)
	if not step(id, beamFade) then
		return windDown(id)
	end
	fireParticipants("Fade", true, Config.Travel.FadeSeconds)
	if not step(id, Config.Travel.FadeSeconds) then
		return windDown(id)
	end
	for _ = 1, 100 do
		if Ship.IsInteriorBuilt() then
			break
		end
		task.wait(0.1)
	end

	-- DEPARTURE: everyone is seated in the one shared interior and may walk around; each client renders its own
	-- window sequence from the server-synced start time (see JupiterCinematics.client.luau)
	if not setState("Departure", T(Config.Travel.DepartureSeconds)) then
		return windDown(id)
	end
	inShip = true
	Ship.DestroyExterior()
	for p, info in participants do
		moveTo(p, Ship.SeatCFrame(info.Index))
		release(p)
		local ent = CombatService.ForPlayer(p)
		if ent then
			ent.InvulnUntil =
				math.max(ent.InvulnUntil, CombatService.Now() + Config.Travel.DepartureSeconds)
		end
	end
	fireParticipants("Fade", false, Config.Travel.FadeSeconds)
	if
		not step(id, math.max(0.2, T(Config.Travel.DepartureSeconds) - Config.Travel.FadeSeconds))
	then
		return windDown(id)
	end

	-- ARRIVAL: the ship has landed; fade through black, place everyone on the pad
	fireParticipants("Fade", true, Config.Travel.FadeSeconds)
	if not step(id, Config.Travel.FadeSeconds) then
		return windDown(id)
	end
	if not World.WaitReady(30) then
		warn("[Jupiter] world not ready in time: aborting and returning everyone")
		pendingOutcome = "Aborted"
		return windDown(id)
	end
	if not setState("JupiterArrival") then
		return windDown(id)
	end
	inShip = false
	local wf = World.Folder()
	if wf then
		Ship.BuildLanded(wf, World.Origin)
	end
	for p, info in participants do
		moveTo(p, World.LandingCFrame(info.Index))
		release(p)
		R:FireClient(p, "World", true)
	end
	Ship.DestroyInterior()
	fireParticipants("Fade", false, Config.Travel.FadeSeconds)
	if not step(id, Config.Travel.FadeSeconds) then
		return windDown(id)
	end

	-- EXPLORATION, then hold (waves/boss are later phases)
	if not setState("Exploration", T(Config.Exploration.Seconds)) then
		return windDown(id)
	end
	if not step(id, T(Config.Exploration.Seconds)) then
		return windDown(id)
	end
	-- SURVIVAL: four waves with recovery windows; spectators return between waves
	if not setState("SurvivalWave") then
		return windDown(id)
	end
	local ctx: Waves.Context = {
		Running = function()
			return id == runId and not stopRequested
		end,
		Alive = aliveEntities,
		Count = function()
			local n = 0
			for _ in participants do
				n += 1
			end
			return n
		end,
		Revive = reviveAll,
		Abort = function()
			return skipWaves
		end,
		Restart = function()
			local w = waveRestart
			waveRestart = nil
			return w
		end,
		Warp = function(zone)
			local limit = World.Origin.Z + World.Zones[zone].ZStart + 6
			for p, info in participants do
				local root = rootOf(p)
				if root and not spectators[p] and root.Position.Z > limit then
					moveTo(p, World.CheckpointCFrame(info.Index))
				end
			end
		end,
	}
	local first = waveRestart
	waveRestart = nil
	local result = if skipWaves then "Cleared" else Waves.Run(ctx, first)
	if skipWaves and (result == "Aborted" or result == "Cleared") then
		result = "Cleared"
	end
	if result == "Defeat" then
		pendingOutcome = "Defeat"
		return windDown(id)
	elseif result ~= "Cleared" then
		return windDown(id)
	end
	-- BOSS: the entrance, the fight, then the ending cinematic
	if not setState("BossIntroduction") then
		return windDown(id)
	end
	local count = 0
	for _ in participants do
		count += 1
	end
	if not Boss.Spawn(count) then
		warn("[Jupiter] boss could not be built: aborting and returning everyone")
		pendingOutcome = "Aborted"
		return windDown(id)
	end
	local bctx: Boss.Context = {
		Running = ctx.Running,
		Alive = aliveEntities,
		Count = ctx.Count,
		Revive = reviveAll,
	}
	local sctx: Story.Context = { Running = ctx.Running, Participants = participantList }
	for g = 1, 4 do
		World.OpenGate(g)
	end
	World.SetCheckpoint(4)
	reviveAll()
	-- the fight is inside the Cathedral chamber: bring everyone in through the breached doors
	local slot = 0
	for p, info in participants do
		slot += 1
		if rootOf(p) and not spectators[p] then
			moveTo(p, World.ArenaEntryCFrame(slot))
		end
		info.Index = slot
	end
	Story.Hold(sctx, true) -- everyone is safe (Protected) during the entrance
	local entered = Boss.Entrance(bctx)
	Story.Hold(sctx, false)
	if not entered then
		return windDown(id)
	end
	if not setState("BossCombat") then
		return windDown(id)
	end
	local fight = Boss.Run(bctx)
	if fight == "Victory" then
		pendingOutcome = "Victory"
		if setState("VictoryCinematic") then
			storyPlayed = Story.RunVictory(sctx)
		end
		Story.Hold(sctx, false)
	elseif fight == "Defeat" then
		pendingOutcome = "Defeat"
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
						moveTo(p, World.CheckpointCFrame(info.Index))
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
	wave = function(p, arg)
		local n = tonumber(arg or "") or 1
		n = math.clamp(math.floor(n), 1, 4)
		if machine.State == "Idle" then
			fast = true
			local ok, why = JupiterEventService.StartEvent("dev")
			if not ok then
				fast = false
				return reply(p, "refused: " .. tostring(why))
			end
			waveRestart = n
			return reply(p, "fast-forwarding to wave " .. n)
		end
		if machine.State == "SurvivalWave" or Machine.PlayersOffEarth(machine) then
			waveRestart = n
			skip = true
			return reply(p, "jumping to wave " .. n)
		end
		reply(p, "travel first: use /jupiter skipwarning, skiptravel")
	end,
	spawnboss = function(p)
		if machine.State == "Idle" then
			fast = true
			skipWaves = true
			local ok, why = JupiterEventService.StartEvent("dev")
			if not ok then
				fast = false
				skipWaves = false
				return reply(p, "refused: " .. tostring(why))
			end
			return reply(p, "fast-forwarding to the boss")
		end
		if
			Machine.PlayersOffEarth(machine)
			and machine.State ~= "SurvivalWave"
			and machine.State ~= "Exploration"
		then
			return reply(p, "boss already spawned")
		end
		skipWaves = true
		waveRestart = nil
		if machine.State == "SurvivalWave" then
			Infected.DissolveAll() -- the wave loop sees skipWaves and hands over to the boss
		end
		skip = true
		reply(p, "jumping to the boss")
	end,
	killboss = function(p)
		if not Boss.Exists() then
			return reply(p, "no boss")
		end
		Boss.Kill()
		reply(p, "boss killed")
	end,
	bosshealth = function(p, arg)
		local n = tonumber(arg or "")
		if not n or not Boss.Exists() then
			return reply(p, "no boss, or no number (percent)")
		end
		Boss.SetHealthFraction(n / 100)
		reply(p, "boss health set to " .. n .. "%")
	end,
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

-- Studio dev panel entry: runs one "/jupiter ..." command line as `player` (DevTools only connects in Studio).
function JupiterEventService.RunDev(player: Player, line: string)
	if RunService:IsStudio() and type(line) == "string" and #line < 60 then
		onChatted(player, line)
	end
end

function JupiterEventService.Start()
	if started then
		return
	end
	started = true

	CombatService.CanDamage = function(attacker, target)
		-- Studio testing only: workspace attribute JupiterGod makes participants unhittable during the event
		if RunService:IsStudio() and Workspace:GetAttribute("JupiterGod") and target.Player then
			return false
		end
		if not Config.Players.DisablePvP then
			return true
		end
		if
			target.Model:GetAttribute("Boss")
			and a_isParticipant(attacker)
			and Boss.IsUnreachable(attacker)
		then
			return false -- nobody chips the boss down from a spot he cannot reach
		end
		local a, t = attacker.Player, target.Player
		return not (a and t and participants[a] and participants[t])
	end

	-- Studio-only test hook: a script (or the MCP) sets Workspace attribute JupiterDevCommand to a command line
	-- ("/jupiter wave 2") and it runs as the first player. Never connected outside Studio.
	if RunService:IsStudio() then
		Workspace:GetAttributeChangedSignal("JupiterDevCommand"):Connect(function()
			local msg = Workspace:GetAttribute("JupiterDevCommand")
			if type(msg) == "string" and msg ~= "" then
				Workspace:SetAttribute("JupiterDevCommand", nil)
				local p = Players:GetPlayers()[1]
				if p then
					onChatted(p, msg)
				end
			end
		end)
	end
	Infected.Start()
	Infected.SetTargetProvider(aliveEntities)
	CombatService.Died.Event:Connect(function(ent)
		local p = ent.Player
		if
			p
			and participants[p]
			and Config.Players.DeathPolicy == "Spectate"
			and (
				machine.State == "SurvivalWave"
				or machine.State == "BossIntroduction"
				or machine.State == "BossCombat"
			)
		then
			spectators[p] = true
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		-- a late joiner learns the current state (warning countdown) but is never boarded mid-event
		R:FireClient(player, "State", machine.State, stateEndsAt)
		player.Chatted:Connect(function(m)
			onChatted(player, m)
		end)
		player.CharacterAdded:Connect(function(character)
			local info = participants[player]
			if info and inShip then
				character:WaitForChild("HumanoidRootPart", 10)
				if participants[player] and inShip then
					moveTo(player, Ship.SeatCFrame(info.Index))
				end
				return
			end
			if not info or not Machine.PlayersOffEarth(machine) then
				return
			end
			-- participant died or reset on Jupiter: spectate until the next recovery window, or respawn on the pad
			character:WaitForChild("HumanoidRootPart", 10)
			if participants[player] and Machine.PlayersOffEarth(machine) then
				if spectators[player] then
					task.wait(0.2)
					sendToDeck(player)
				else
					moveTo(player, World.CheckpointCFrame(info.Index))
					R:FireClient(player, "World", true)
				end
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
		spectators[player] = nil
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
