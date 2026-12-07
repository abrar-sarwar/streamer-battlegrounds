--!strict
-- Anti-stun-lock rules (pure, Lune-tested). Tracks how long a victim has been kept in hitstun/ragdoll without
-- a real break. Past the cap, hits still damage and push but no longer stun, so the victim gets to act.
local Config = require("./Config")

local ComboGuard = {}

export type Chain = { Started: number, Until: number, Spent: number }

function ComboGuard.New(): Chain
	return { Started = 0, Until = -1e9, Spent = 0 }
end

-- Returns the crowd-control duration actually granted (0 = none) and updates the chain.
-- A request overlapping the current stun only costs the time it adds.
function ComboGuard.Request(chain: Chain, now: number, duration: number): number
	if chain.Spent >= Config.Combo.MaxStunChain - 1e-6 then
		if now < chain.Until + Config.Combo.Immunity then
			return 0 -- guaranteed time to act, however often the attacker keeps hitting
		end
		chain.Until = -1e9
	end
	if now > chain.Until + Config.Combo.ResetGap then
		chain.Started, chain.Spent, chain.Until = now, 0, now
	end
	local left = Config.Combo.MaxStunChain - chain.Spent
	local current = math.max(chain.Until, now)
	local added = math.max(0, math.min(now + duration - current, left))
	chain.Spent += added
	chain.Until = current + added
	return math.max(0, math.min(duration, chain.Until - now))
end

return table.freeze(ComboGuard)
