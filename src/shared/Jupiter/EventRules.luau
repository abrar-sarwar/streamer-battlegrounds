--!strict
-- Pure rules for the Jupiter event (Lune-tested): scheduling rolls, eligibility, scaling.
local EventRules = {}

export type Schedule = {
	IntervalMinMinutes: number,
	IntervalMaxMinutes: number,
	Probability: number,
	MinPlayers: number,
}

-- Seconds until the next roll, uniform in the configured range. `r` is a [0,1) random number (injected for tests).
function EventRules.NextIntervalSeconds(s: Schedule, r: number): number
	local lo = math.min(s.IntervalMinMinutes, s.IntervalMaxMinutes)
	local hi = math.max(s.IntervalMinMinutes, s.IntervalMaxMinutes)
	return (lo + (hi - lo) * math.clamp(r, 0, 1)) * 60
end

-- Whether a due roll should start the event right now.
function EventRules.ShouldStart(s: Schedule, eligiblePlayers: number, r: number): boolean
	return eligiblePlayers >= s.MinPlayers and r < s.Probability
end

function EventRules.BossHealth(
	scaling: { BossBaseHealth: number, BossHealthPerPlayer: number },
	participants: number
): number
	return scaling.BossBaseHealth + scaling.BossHealthPerPlayer * math.max(1, participants)
end

-- Enemy count for a wave: base count grows per participant beyond the first, never above the server cap.
function EventRules.EnemyCount(
	base: number,
	participants: number,
	scaling: {
		EnemyCountPerPlayer: number,
		MaxActiveEnemies: number,
		Difficulty: number,
	}
): number
	local extra = math.max(0, participants - 1) * scaling.EnemyCountPerPlayer
	local n = math.floor(base * (1 + extra) * scaling.Difficulty + 0.5)
	return math.clamp(n, 1, scaling.MaxActiveEnemies)
end

function EventRules.EnemyHealthMultiplier(
	scaling: { EnemyHealthPerPlayer: number },
	participants: number
): number
	return 1 + math.max(0, participants - 1) * scaling.EnemyHealthPerPlayer
end

-- Seconds remaining, clamped; the server and clients both derive the display from one absolute end time.
function EventRules.Remaining(endsAt: number, now: number): number
	return math.max(0, endsAt - now)
end

function EventRules.FormatCountdown(seconds: number): string
	local s = math.ceil(math.max(0, seconds))
	return string.format("%02d:%02d", s // 60, s % 60)
end

-- Phase milestones that fire once as the warning countdown crosses them (sorted descending by threshold).
function EventRules.CrossedMilestones(
	prevLeft: number,
	nowLeft: number,
	thresholds: { number }
): { number }
	local out = {}
	for _, t in thresholds do
		if prevLeft > t and nowLeft <= t then
			table.insert(out, t)
		end
	end
	return out
end

return EventRules
