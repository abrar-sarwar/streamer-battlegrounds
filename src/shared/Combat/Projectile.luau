--!strict
-- Pure swept-sphere test (unit-tested). Returns the distance along the segment of the closest approach to the
-- point when it is within `radius`, else nil. Direction must be a unit vector.
local Projectile = {}

function Projectile.SegmentHit(
	ox: number,
	oy: number,
	oz: number,
	dx: number,
	dy: number,
	dz: number,
	length: number,
	px: number,
	py: number,
	pz: number,
	radius: number
): number?
	local along = math.clamp((px - ox) * dx + (py - oy) * dy + (pz - oz) * dz, 0, length)
	local cx, cy, cz = ox + dx * along - px, oy + dy * along - py, oz + dz * along - pz
	if cx * cx + cy * cy + cz * cz <= radius * radius then
		return along
	end
	return nil
end

return Projectile
