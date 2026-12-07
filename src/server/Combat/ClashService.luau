--!strict
-- THE 2011 JUPITER INCIDENT (secret CaseOh + Joe clash). Server-authoritative coordinator.
--
-- Reservation: the first eligible G press near an eligible counterpart waits Config.Incident.Window seconds in a
-- shielded anticipation state; a matching press confirms the clash, otherwise the normal awakening runs (meter used
-- once, no second press). With no eligible counterpart the interceptor declines and awakening is immediate.
--
-- Session: AwaitingCounterpart -> ClashReserved -> SharedFlashback -> Confrontation -> ClashCountdown -> ClashActive
--          -> Resolving -> CaseOhVictory | JoeVictory -> Restoring -> Completed (or Aborted)
--
-- Messages:
--   Remotes.Fx  "Incident"(stage, caseohModel, joeModel, sessionId, ...)  to everyone (presentation)
--       Start | Recognition(duration) | Flashback(duration) | Confrontation(duration) | Countdown(duration, round)
--       | Active(duration, round) | Progress(progress) | Victory(duration, side) | End(aborted)
--   Remotes.Clash server->participant: ("Phase", id, phase, side, startsAt, duration, round) and ("Meter", id, progress)
--   Remotes.Clash participant->server: (id, down: boolean, seq: integer)  - nothing else is accepted
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local ClashRules = require(Shared.Combat.ClashRules)
local States = require(Shared.Combat.States)
local CombatService = require("./CombatService")
local Cast = require("../Abilities/joe/Cast")

local I = Config.Incident
local Clash = CombatService.Remotes.Clash

type Entity = CombatService.Entity
type Side = "caseoh" | "joe"
type Reservation = { Ent: Entity, Side: Side, At: number, Seq: number }
type Participant = { Ent: Entity, Side: Side, Health: number, Tokens: number, TokenAt: number }
type Session = {
	Id: string,
	State: string,
	CaseOh: Participant,
	Joe: Participant,
	Round: any?,
	Rounds: number,
	Winner: Side?,
	Finalized: boolean,
	Progress: number,
	ForceWinner: Side?, -- dev simulation only (set by Studio DevTools)
	ForceTie: boolean?,
	Bot: { [string]: number }, -- dummy participants only: presses per second
}

local ClashService = {}

local reservations: { [Entity]: Reservation } = {}
local sessions: { [string]: Session } = {}
local inSession: { [Entity]: Session } = {}
local used = false
local nextId = 0
local rng = Random.new()

local achievements = Instance.new("BindableEvent")
-- (player, "THE SURVIVOR" | "THE KEEPER PREVAILS" | "YOU WEREN'T SUPPOSED TO SEE THAT"). No badge ids are invented:
-- connect a BadgeService award here once real badges exist.
ClashService.Achievement = achievements.Event

local function sideOf(e: Entity): Side?
	local s = e.Streamer
	if s and (s.Id == "caseoh" or s.Id == "joe") then
		return s.Id :: any
	end
	return nil
end

local function other(side: Side): Side
	return if side == "caseoh" then "joe" else "caseoh"
end

local function near(a: Entity, b: Entity): boolean
	return (a.Root.Position - b.Root.Position).Magnitude <= I.Distance
end

local function present(e: Entity): boolean
	return e.Alive and e.Model.Parent ~= nil and CombatService.Get(e.Model) == e
end

local function ready(e: Entity): boolean
	return present(e)
		and not e.Awakened
		and not e.Protected
		and not inSession[e]
		and e.Ult >= Config.HypeMax - 1e-6
		and States.Can(e.State, "Awaken")
end

-- ───────────────────────────── messaging ─────────────────────────────

local function broadcast(s: Session, stage: string, ...: any)
	CombatService.Fx("Incident", stage, s.CaseOh.Ent.Model, s.Joe.Ent.Model, s.Id, ...)
end

local function tell(s: Session, kind: string, ...: any)
	for _, p in { s.CaseOh, s.Joe } do
		local player = p.Ent.Player
		if player and player.Parent then
			if kind == "Phase" then
				local phase, startsAt, duration = ...
				Clash:FireClient(player, "Phase", s.Id, phase, p.Side, startsAt, duration, s.Rounds)
			else
				Clash:FireClient(player, kind, s.Id, ...)
			end
		end
	end
end

local function phase(s: Session, state: string, stage: string, duration: number)
	s.State = state
	tell(s, "Phase", stage, CombatService.Now(), duration)
	broadcast(s, stage, duration, s.Rounds)
end

-- ───────────────────────────── participants ─────────────────────────────

local function hold(p: Participant)
	local e = p.Ent
	e.Protected = false
	CombatService.SetCounter(e, nil)
	CombatService.Push(e, Vector3.zero, 0.02, true)
	CombatService.SetState(e, "Cinematic")
	e.Protected = true
	e.Root.AssemblyLinearVelocity = Vector3.zero
	e.Root.Anchored = true
end

local function unhold(p: Participant)
	local e = p.Ent
	e.Protected = false
	e.InvulnUntil = 0 -- the winner is vulnerable again as soon as play resumes
	if e.Root.Parent then
		e.Root.Anchored = false
	end
	if e.Alive and e.State == "Cinematic" then
		CombatService.SetState(e, "Idle")
	end
	CombatService.ReleaseControl(e)
end

-- Face each other at a fixed spacing when both spots are safe; otherwise only turn them where they stand.
local function stage(a: Entity, b: Entity)
	local mid = (a.Root.Position + b.Root.Position) / 2
	local dir = Cast.Flat(b.Root.Position - a.Root.Position, CombatService.FlatLook(a.Root))
	local half = dir * (I.StageSpacing / 2)
	local pa = Cast.Destination(a, mid, mid - half)
	local pb = Cast.Destination(b, mid, mid + half)
	if pa and pb then
		Cast.Place(a, pa, pb)
		Cast.Place(b, pb, pa)
	else
		Cast.Place(a, a.Root.Position, b.Root.Position)
		Cast.Place(b, b.Root.Position, a.Root.Position)
	end
end

-- ───────────────────────────── resolution ─────────────────────────────

local function forget(s: Session)
	sessions[s.Id] = nil
	for _, p in { s.CaseOh, s.Joe } do
		if inSession[p.Ent] == s then
			inSession[p.Ent] = nil
		end
	end
end

-- Nobody wins: free whoever is left, refund meters, allow the event to happen again.
local function abort(s: Session)
	if s.Finalized then
		return
	end
	s.Finalized = true
	s.State = "Aborted"
	for _, p in { s.CaseOh, s.Joe } do
		unhold(p)
		if p.Ent.Alive then
			p.Ent.Ult = Config.HypeMax
		end
	end
	used = false
	tell(s, "Phase", "End", CombatService.Now(), 0)
	broadcast(s, "End", true)
	forget(s)
end

-- Exactly once per session: loser dies through the normal death path, winner enters awakened play.
local function finalize(s: Session)
	if s.Finalized then
		return
	end
	local side = s.Winner
	if not side then
		abort(s)
		return
	end
	s.Finalized = true
	s.State = "Restoring"
	local winner = if side == "caseoh" then s.CaseOh else s.Joe
	local loser = if side == "caseoh" then s.Joe else s.CaseOh
	unhold(winner)
	unhold(loser)
	if present(loser.Ent) then
		CombatService.Defeat(loser.Ent)
	end
	local e = winner.Ent
	if present(e) then
		CombatService.SetHealth(e, winner.Health)
		CombatService.BeginAwakened(e, I.WinnerCooldownSlot[side])
		CombatService.Fx("AwakenLook", e.Model)
		if e.Player then
			achievements:Fire(
				e.Player,
				if side == "caseoh" then "THE SURVIVOR" else "THE KEEPER PREVAILS"
			)
		end
	end
	tell(s, "Phase", "End", CombatService.Now(), 0)
	broadcast(s, "End", false)
	s.State = "Completed"
	forget(s)
end

-- Idempotent: the first call decides the winner, later calls do nothing.
local function resolve(s: Session, side: Side)
	if s.Winner or s.Finalized then
		return
	end
	s.Winner = side
	if s.Round then
		s.Round.Closed = true
	end
end

-- Presence check used while the session runs. Returns false once the competition no longer needs to run.
local function watch(s: Session): boolean
	if s.Finalized then
		return false
	end
	local a, b = present(s.CaseOh.Ent), present(s.Joe.Ent)
	if not a and not b then
		abort(s)
		return false
	end
	if not a then
		resolve(s, "joe")
	elseif not b then
		resolve(s, "caseoh")
	end
	return s.Winner == nil
end

local function waitFor(s: Session, seconds: number): boolean
	local untilT = CombatService.Now() + seconds
	while CombatService.Now() < untilT do
		if not watch(s) then
			return false
		end
		task.wait()
	end
	return watch(s)
end

local function runRound(s: Session, duration: number): boolean
	s.Rounds += 1
	phase(s, "ClashCountdown", "Countdown", I.Countdown)
	-- the round exists during the countdown so releases are tracked; presses before StartsAt never count
	local startsAt = CombatService.Now() + I.Countdown
	s.Round = ClashRules.NewRound(startsAt, duration, I.Tolerance, I.MaxPressesPerSecond, s.Round)
	s.Progress = 0
	tell(s, "Meter", 0)
	if not waitFor(s, startsAt - CombatService.Now()) then
		return false
	end
	phase(s, "ClashActive", "Active", duration)
	local round = s.Round
	local lastSend = 0
	local botNext: { [string]: number } = {}
	while CombatService.Now() < round.EndsAt + I.Tolerance do
		if not watch(s) then
			return false
		end
		local t = CombatService.Now()
		for side, rate in s.Bot do
			if t <= round.EndsAt and t >= (botNext[side] or 0) then
				botNext[side] = t + 1 / math.max(rate, 0.1)
				local input = (round :: any)[side]
				ClashRules.Accept(round, side :: any, false, input.LastSeq + 1, t)
				ClashRules.Accept(round, side :: any, true, input.LastSeq + 1, t)
			end
		end
		if t - lastSend >= 0.1 then
			lastSend = t
			s.Progress = ClashRules.Progress(round)
			tell(s, "Meter", s.Progress)
			broadcast(s, "Progress", s.Progress)
		end
		task.wait()
	end
	round.Closed = true
	return true
end

local function compete(s: Session)
	if not waitFor(s, I.Recognition) then
		return
	end
	phase(s, "SharedFlashback", "Flashback", I.Flashback)
	if not waitFor(s, I.Flashback) then
		return
	end
	phase(s, "Confrontation", "Confrontation", I.Confrontation)
	if not waitFor(s, I.Confrontation) then
		return
	end
	local duration = I.Duration
	for attempt = 0, I.MaxSuddenDeaths do
		if not runRound(s, duration) then
			return
		end
		local side = s.ForceWinner or (if s.ForceTie then nil else ClashRules.RoundWinner(s.Round))
		s.ForceTie = nil
		if side then
			resolve(s, side)
			return
		end
		if attempt == I.MaxSuddenDeaths then
			resolve(s, ClashRules.BreakTie(s.Round, rng:NextNumber()))
		end
		duration = I.SuddenDeath
	end
end

local function drive(s: Session)
	local ok, err = xpcall(function()
		phase(s, "SharedFlashback", "Recognition", I.Recognition)
		compete(s)
		if s.Finalized then
			return
		end
		local side = s.Winner :: Side
		s.State = "Resolving"
		broadcast(s, "Progress", if side == "caseoh" then 1 else -1)
		task.wait(I.Resolving)
		local duration = I.Victory[side]
		s.State = if side == "caseoh" then "CaseOhVictory" else "JoeVictory"
		tell(s, "Phase", "Victory", CombatService.Now(), duration)
		broadcast(s, "Victory", duration, side)
		local winner = if side == "caseoh" then s.CaseOh else s.Joe
		local untilT = CombatService.Now() + duration
		while CombatService.Now() < untilT and present(winner.Ent) do
			task.wait(0.1)
		end
		finalize(s)
	end, debug.traceback)
	if not ok then
		warn("[incident] " .. tostring(err))
		if s.Winner then
			local done, why = pcall(finalize, s)
			if not done then
				warn("[incident] " .. tostring(why))
			end
		end
		abort(s) -- no-op when finalize already ran
		for _, p in { s.CaseOh, s.Joe } do
			pcall(unhold, p)
		end
		forget(s)
	end
end

local function start(a: Entity, b: Entity): Session
	local caseoh = if sideOf(a) == "caseoh" then a else b
	local joe = if caseoh == a then b else a
	used = true
	nextId += 1
	local function participant(e: Entity, side: Side): Participant
		return { Ent = e, Side = side, Health = e.Health, Tokens = 30, TokenAt = os.clock() }
	end
	local s: Session = {
		Id = `incident-{nextId}`,
		State = "ClashReserved",
		CaseOh = participant(caseoh, "caseoh"),
		Joe = participant(joe, "joe"),
		Round = nil,
		Rounds = 0,
		Winner = nil,
		Finalized = false,
		Progress = 0,
		Bot = {},
	}
	sessions[s.Id] = s
	inSession[caseoh] = s
	inSession[joe] = s
	for _, p in { s.CaseOh, s.Joe } do
		reservations[p.Ent] = nil
		p.Ent.Ult = 0 -- consumed exactly once, here
		hold(p)
	end
	stage(caseoh, joe)
	broadcast(s, "Start")
	local watchers: { Player } = game:GetService("Players"):GetPlayers()
	for _, player in watchers do
		if player ~= caseoh.Player and player ~= joe.Player then
			achievements:Fire(player, "YOU WEREN'T SUPPOSED TO SEE THAT")
		end
	end
	task.spawn(drive, s)
	return s
end

-- ───────────────────────────── activation ─────────────────────────────

local function expire(r: Reservation)
	local e = r.Ent
	if reservations[e] ~= r then
		return
	end
	reservations[e] = nil
	if present(e) and e.Seq == r.Seq and e.State == "Awakening" then
		CombatService.Fx("AwakenReserveEnd", e.Model)
		CombatService.SetState(e, "Idle")
		CombatService.Awaken(e, true) -- the same press becomes the normal awakening
	end
end

local function intercept(e: Entity): boolean
	if inSession[e] or reservations[e] then
		return true -- duplicate presses are swallowed
	end
	local side = sideOf(e)
	if not I.Enabled or not side or (I.OncePerServer and used) then
		return false
	end
	local now = CombatService.Now()

	-- 1) someone of the other side is already waiting: earliest reservation, then nearest
	local match: Reservation? = nil
	for waiting, r in reservations do
		if
			r.Side == other(side)
			and present(waiting)
			and waiting.Seq == r.Seq
			and waiting.State == "Awakening"
			and now - r.At <= I.Window
			and near(e, waiting)
		then
			if
				not match
				or r.At < match.At
				or (
					r.At == match.At
					and (waiting.Root.Position - e.Root.Position).Magnitude
						< (match.Ent.Root.Position - e.Root.Position).Magnitude
				)
			then
				match = r
			end
		end
	end
	if match then
		CombatService.Fx("AwakenReserveEnd", match.Ent.Model)
		start(match.Ent, e)
		return true
	end

	-- 2) is anyone able to answer? If not, awaken immediately.
	local possible = false
	for _, candidate in CombatService.All() do
		if
			candidate ~= e
			and sideOf(candidate) == other(side)
			and ready(candidate)
			and near(e, candidate)
		then
			possible = true
			break
		end
	end
	if not possible then
		return false
	end
	CombatService.SetState(e, "Awakening")
	e.InvulnUntil = now + I.Window + 0.1
	local r: Reservation = { Ent = e, Side = side, At = now, Seq = e.Seq }
	reservations[e] = r
	CombatService.Fx("AwakenReserve", e.Model, I.Window)
	task.delay(I.Window, expire, r)
	return true
end
CombatService.InterceptAwaken = intercept

-- ───────────────────────────── input ─────────────────────────────

Clash.OnServerEvent:Connect(function(player: Player, id: unknown, down: unknown, seq: unknown)
	if type(id) ~= "string" or type(down) ~= "boolean" or type(seq) ~= "number" then
		return
	end
	local s = sessions[id]
	local e = CombatService.ForPlayer(player)
	if not s or not e or inSession[e] ~= s or not s.Round then
		return
	end
	local p = if s.CaseOh.Ent == e then s.CaseOh else s.Joe
	local t = os.clock()
	p.Tokens = math.min(60, p.Tokens + (t - p.TokenAt) * 60) -- raw packet flood cap
	p.TokenAt = t
	if p.Tokens < 1 then
		return
	end
	p.Tokens -= 1
	if s.State == "ClashCountdown" or s.State == "ClashActive" then
		ClashRules.Accept(s.Round, p.Side, down, seq, CombatService.Now())
	end
end)

-- ───────────────────────────── development (Studio DevTools only; no remote reaches these) ───────

ClashService.Dev = {
	Reset = function()
		used = false
		for _, s in sessions do
			abort(s)
		end
		table.clear(reservations)
	end,
	-- Starts a clash between two entities immediately, bypassing reservation (meters still consumed).
	Start = function(a: Entity, b: Entity): any
		if inSession[a] or inSession[b] or not present(a) or not present(b) then
			return nil
		end
		if not sideOf(a) or not sideOf(b) or sideOf(a) == sideOf(b) then
			return nil
		end
		return start(a, b)
	end,
	SessionOf = function(e: Entity): any
		return inSession[e]
	end,
	Abort = function(e: Entity)
		local s = inSession[e]
		if s then
			abort(s)
		end
	end,
	Used = function(): boolean
		return used
	end,
}

return ClashService
