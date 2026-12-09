--!strict
-- Pure, Lune-testable rules for Cuffem's passive (provocation), poison and fear. No Roblox instances in here.
local Config = require("./Config")

local R = {}

-- Can a provocation start? All inputs are plain data supplied by CuffemService.
function R.CanProvoke(
	enabled: boolean,
	now: number,
	lastAttackAt: number,
	nearEnemySince: number?,
	cooldownUntil: number,
	busy: boolean
): boolean
	local P = Config.Cuffem.Passive
	if not enabled or busy or now < cooldownUntil or nearEnemySince == nil then
		return false
	end
	return now - math.max(lastAttackAt, nearEnemySince) >= P.IdleTime
end

-- Bonus never stacks: granting while one is pending keeps the larger (equal) value.
function R.GrantBonus(current: number): number
	return math.max(current, Config.Cuffem.Passive.DamageBonus)
end

-- Poison damage for one tick. Returns (damage to apply, new total). Never exceeds the per-target cap, never lethal.
function R.PoisonTick(total: number, dt: number, health: number): (number, number)
	local P = Config.Cuffem.Toxic
	local room =
		math.max(0, math.min(P.MaxPoisonPerTarget, Config.Cuffem.Poison.MaxTotalPerTarget) - total)
	local dmg = math.min(P.PoisonPerSecond * dt, room, math.max(0, health - P.PoisonMinHealth))
	return dmg, total + dmg
end

-- Fear: clamped to the global max; zero while the post-fear immunity runs.
function R.FearDuration(requested: number, now: number, immuneUntil: number): number
	if now < immuneUntil then
		return 0
	end
	return math.clamp(requested, 0, Config.Cuffem.Fear.MaxPerTarget)
end

-- Radius of a cloud `age` seconds after release (expands, then holds).
function R.CloudRadius(age: number): number
	local T = Config.Cuffem.Toxic
	local k = math.clamp(age / 1.2, 0, 1)
	return T.StartRadius + (T.Radius - T.StartRadius) * (1 - (1 - k) * (1 - k))
end

return R
