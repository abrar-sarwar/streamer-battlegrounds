--!strict
-- Pure rules of the secret G-clash (unit-tested): input acceptance, scoring, progress, ties.
-- Sides are "caseoh" and "joe". Every time value is SERVER receive time; clients send no timestamps or scores.
local ClashRules = {}

export type Side = "caseoh" | "joe"

export type Input = {
	Score: number, -- this round
	Total: number, -- all rounds
	Held: boolean,
	LastSeq: number,
	Tokens: number,
	TokenAt: number,
}

export type Round = {
	StartsAt: number,
	EndsAt: number,
	Tolerance: number,
	Rate: number, -- max accepted presses per second
	caseoh: Input,
	joe: Input,
	Closed: boolean,
}

local BURST = 2

local function input(total: number, startsAt: number): Input
	return {
		Score = 0,
		Total = total,
		Held = false,
		LastSeq = 0,
		Tokens = BURST,
		TokenAt = startsAt,
	}
end

function ClashRules.NewRound(
	startsAt: number,
	duration: number,
	tolerance: number,
	rate: number,
	previous: Round?
): Round
	local a = input(if previous then previous.caseoh.Total else 0, startsAt)
	local b = input(if previous then previous.joe.Total else 0, startsAt)
	if previous then
		-- sequence numbers keep increasing across rounds, so old packets cannot be replayed
		a.LastSeq, b.LastSeq = previous.caseoh.LastSeq, previous.joe.LastSeq
	end
	return {
		StartsAt = startsAt,
		EndsAt = startsAt + duration,
		Tolerance = tolerance,
		Rate = rate,
		caseoh = a,
		joe = b,
		Closed = false,
	}
end

-- down = press, not down = release. A press counts only after a release, inside the window and under the rate cap.
function ClashRules.Accept(r: Round, side: Side, down: boolean, seq: number, t: number): boolean
	if side ~= "caseoh" and side ~= "joe" then
		return false
	end
	local i: Input = if side == "caseoh" then r.caseoh else r.joe
	if r.Closed or seq ~= seq or seq % 1 ~= 0 or seq <= i.LastSeq or seq > i.LastSeq + 1000 then
		return false
	end
	i.LastSeq = seq
	if not down then
		i.Held = false
		return false
	end
	if i.Held then
		return false -- holding or OS key repeat
	end
	i.Held = true
	if t < r.StartsAt or t > r.EndsAt + r.Tolerance then
		return false
	end
	i.Tokens = math.min(BURST, i.Tokens + math.max(0, t - i.TokenAt) * r.Rate)
	i.TokenAt = math.max(i.TokenAt, t)
	if i.Tokens < 1 then
		return false
	end
	i.Tokens -= 1
	i.Score += 1
	i.Total += 1
	return true
end

-- -1 = Joe is completely winning, 0 = balanced, +1 = CaseOh is completely winning.
function ClashRules.Progress(r: Round): number
	local diff = r.caseoh.Score - r.joe.Score
	return math.clamp(diff / math.max(10, (r.caseoh.Score + r.joe.Score) * 0.35), -1, 1)
end

-- Winner of a finished round, or nil for an exact tie.
function ClashRules.RoundWinner(r: Round): Side?
	if r.caseoh.Score > r.joe.Score then
		return "caseoh"
	elseif r.joe.Score > r.caseoh.Score then
		return "joe"
	end
	return nil
end

-- Documented tie policy after the allowed sudden deaths: total accepted presses across all rounds,
-- then a server coin flip (roll in [0,1)). Neither character is favoured.
function ClashRules.BreakTie(r: Round, roll: number): Side
	if r.caseoh.Total ~= r.joe.Total then
		return if r.caseoh.Total > r.joe.Total then "caseoh" else "joe"
	end
	return if roll < 0.5 then "caseoh" else "joe"
end

return ClashRules
