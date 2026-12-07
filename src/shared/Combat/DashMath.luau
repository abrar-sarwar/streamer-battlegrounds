--!strict
-- Pure dash curve (no Roblox APIs, Lune-tested). A dash has a fixed distance and duration: a short linear
-- acceleration, then a smooth ease-out. Velocity is derived from position, so travel never depends on frame rate.
local DashMath = {}

local ACCEL = 0.15 -- fraction of the dash spent accelerating
local FALLOFF = 0.85 -- speed lost by the end, as a fraction of peak
local AREA = ACCEL / 2 + (1 - ACCEL) * (1 - FALLOFF / 3)

-- Fraction of the total distance covered at time fraction u (0..1, clamped).
function DashMath.Progress(u: number): number
	u = math.clamp(u, 0, 1)
	if u <= ACCEL then
		return (u * u / (2 * ACCEL)) / AREA
	end
	local w = (u - ACCEL) / (1 - ACCEL)
	return (ACCEL / 2 + (1 - ACCEL) * (w - FALLOFF * w * w * w / 3)) / AREA
end

-- Average speed (studs/s) over the step [elapsed, elapsed + dt].
function DashMath.Speed(distance: number, duration: number, elapsed: number, dt: number): number
	if dt <= 0 then
		return 0
	end
	local a = DashMath.Progress(elapsed / duration)
	local b = DashMath.Progress((elapsed + dt) / duration)
	return distance * (b - a) / dt
end

-- Which profile (Config.Dash key) and cooldown group a direction uses.
function DashMath.Profile(dirKey: string): string?
	if dirKey == "F" then
		return "Forward"
	elseif dirKey == "B" then
		return "Back"
	elseif dirKey == "L" or dirKey == "R" then
		return "Side"
	end
	return nil
end

-- Direction from held movement keys. No input = forward.
function DashMath.FromKeys(w: boolean, a: boolean, s: boolean, d: boolean): string
	if w and not s then
		return "F"
	elseif s and not w then
		return "B"
	elseif a and not d then
		return "L"
	elseif d and not a then
		return "R"
	end
	return "F"
end

return table.freeze(DashMath)
