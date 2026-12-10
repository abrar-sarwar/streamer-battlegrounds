--!strict
-- JUPITER 2011 event state machine. Pure (no Roblox APIs) so every transition rule is Lune-tested.
-- The server owns exactly one machine; nothing else may change the state.
local EventMachine = {}

export type State =
	"Idle"
	| "Warning"
	| "Boarding"
	| "Departure"
	| "JupiterArrival"
	| "Exploration"
	| "SurvivalWave"
	| "BossIntroduction"
	| "BossCombat"
	| "VictoryCinematic"
	| "Defeat"
	| "ReturningToEarth"
	| "SecretKeyActive"
	| "Cleanup"
	| "Cooldown"

export type Machine = {
	State: State,
	Outcome: ("Victory" | "Defeat" | "Aborted")?,
	History: { State },
}

-- Forward edges. Every active state may also fall to Cleanup (error / admin stop), handled in Can().
local edges: { [string]: { [string]: boolean } } = {
	Idle = { Warning = true },
	Warning = { Boarding = true },
	Boarding = { Departure = true },
	Departure = { JupiterArrival = true },
	JupiterArrival = { Exploration = true, ReturningToEarth = true },
	Exploration = { SurvivalWave = true, ReturningToEarth = true },
	SurvivalWave = { BossIntroduction = true, Defeat = true, ReturningToEarth = true },
	BossIntroduction = { BossCombat = true, Defeat = true, ReturningToEarth = true },
	BossCombat = { VictoryCinematic = true, Defeat = true, ReturningToEarth = true },
	VictoryCinematic = { ReturningToEarth = true },
	Defeat = { ReturningToEarth = true },
	ReturningToEarth = { SecretKeyActive = true },
	SecretKeyActive = {},
	Cleanup = { Cooldown = true },
	Cooldown = { Idle = true },
}

-- States where players may be off Earth (a stop must route through ReturningToEarth, not straight to Cleanup).
local offEarth: { [string]: boolean } = {
	JupiterArrival = true,
	Exploration = true,
	SurvivalWave = true,
	BossIntroduction = true,
	BossCombat = true,
	VictoryCinematic = true,
	Defeat = true,
}

function EventMachine.New(): Machine
	return { State = "Idle", Outcome = nil, History = { "Idle" } }
end

function EventMachine.Can(m: Machine, to: State): boolean
	if to == "Cleanup" then
		return m.State ~= "Idle" and m.State ~= "Cleanup" and m.State ~= "Cooldown"
	end
	local row = edges[m.State]
	return row ~= nil and row[to] == true
end

-- Validated transition. Returns (true) or (false, reason); a refused transition changes nothing.
function EventMachine.Go(m: Machine, to: State): (boolean, string?)
	if not EventMachine.Can(m, to) then
		return false, `illegal transition {m.State} -> {to}`
	end
	m.State = to
	table.insert(m.History, to)
	if to == "Idle" then
		m.Outcome = nil
	end
	return true, nil
end

function EventMachine.IsActive(m: Machine): boolean
	return m.State ~= "Idle" and m.State ~= "Cooldown"
end

function EventMachine.PlayersOffEarth(m: Machine): boolean
	return offEarth[m.State] == true
end

-- Where a stop request must go next: players on Jupiter are brought home first.
function EventMachine.StopTarget(m: Machine): State?
	if offEarth[m.State] then
		return "ReturningToEarth"
	end
	if EventMachine.Can(m, "Cleanup") then
		return "Cleanup"
	end
	return nil
end

return EventMachine
