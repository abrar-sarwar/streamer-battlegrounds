--!strict
-- Kai's "Can't Stop Dancing" passive as pure functions (no Roblox APIs, unit-tested with Lune).
-- State is a single number of Hype points; every modifier is recomputed from it each time, never accumulated.
local Config = require("./Config")

local H = Config.Kai.Hype

local KaiHype = {}

function KaiHype.Clamp(points: number): number
	if points ~= points then
		return 0
	end
	return math.clamp(points, 0, H.MaxPoints)
end

-- 0..4 from points (first matching row from the top).
function KaiHype.Level(points: number): number
	points = KaiHype.Clamp(points)
	local level = 0
	for i, row in H.Levels do
		if points >= row.MinPoints then
			level = i - 1
		end
	end
	return level
end

-- Attack speed bonus fraction for a level, hard-capped. Awakening never raises the cap.
function KaiHype.AttackSpeedBonus(level: number): number
	local row = H.Levels[math.clamp(level, 0, #H.Levels - 1) + 1]
	return math.min(row.AttackSpeed, H.AttackSpeedCap)
end

-- Seconds of forced dance recovery at a level (0 at level 0).
function KaiHype.DanceDuration(level: number): number
	local row = H.Levels[math.clamp(level, 0, #H.Levels - 1) + 1]
	return row.Dance
end

-- Points granted by `hits` valid hits of one ability use, respecting that ability's per-use budget.
-- `already` is what the use has granted so far; returns the points to add (never negative).
function KaiHype.Grant(abilityKey: string, already: number, awakened: boolean): number
	local cap: number = (H.MaxPerUse :: any)[abilityKey] or 1
	local mult = if awakened then H.AwakenedGainMultiplier else 1
	local wanted = H.PerHit * mult
	-- the budget is expressed in un-multiplied hits; awakened scales what each hit is worth, not the cap
	local room = math.max(0, cap * (if awakened then H.AwakenedGainMultiplier else 1) - already)
	return math.min(wanted, room)
end

function KaiHype.Add(points: number, gain: number): number
	return KaiHype.Clamp(points + math.max(gain, 0))
end

function KaiHype.LoseOnDamage(points: number, wasDancing: boolean): number
	local loss = H.LossOnDamage + (if wasDancing then H.LossOnDanceHit else 0)
	return KaiHype.Clamp(points - loss)
end

-- Out-of-combat decay over dt seconds, given seconds since his last combat event.
function KaiHype.Decay(points: number, sinceCombat: number, dt: number): number
	if sinceCombat < H.DecayDelay then
		return points
	end
	return KaiHype.Clamp(points - H.DecayPerSecond * dt)
end

-- A swing recovery with the attack-speed bonus applied, never below the floor and never longer than the base.
function KaiHype.ScaleRecovery(base: number, bonus: number): number
	local scaled = base / (1 + math.clamp(bonus, 0, H.AttackSpeedCap))
	return math.min(base, math.max(Config.M1.MinRecovery, scaled))
end

return table.freeze(KaiHype)
