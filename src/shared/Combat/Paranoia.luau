--!strict
-- Pure per-opponent PARANOIA progression (unit-tested). One State per (Joe, opponent) pair.
local Config = require("./Config")

local P = Config.Joe.Paranoia
local Paranoia = {}

export type State = { Time: number, Away: number }

function Paranoia.New(): State
	return { Time = 0, Away = 0 }
end

-- engaged = inside the radius AND in active combat
function Paranoia.Step(s: State, dt: number, engaged: boolean)
	if engaged then
		s.Away = 0
		s.Time = math.min(s.Time + dt, P.BonusAt)
	else
		s.Away += dt
		if s.Away > P.Grace then
			s.Time = math.max(0, s.Time - dt * P.Decay)
		end
	end
end

-- 0 normal, 1 key rattling, 2 shadow hallucinations, 3 damage bonus
function Paranoia.Stage(s: State): number
	if s.Time >= P.BonusAt - 1e-6 then
		return 3
	elseif s.Time >= P.ShadowsAt then
		return 2
	elseif s.Time >= P.RattleAt then
		return 1
	end
	return 0
end

function Paranoia.Bonus(s: State?): number
	return if s and P.Enabled and Paranoia.Stage(s) == 3 then P.Bonus else 0
end

return Paranoia
