--!strict
-- Pure damage pipeline (no Roblox APIs) so it can be unit-tested with Lune.
-- Order of operations: passive bonus -> invulnerability -> guard -> health clamp.
local Config = require("./Config")

local Damage = {}

export type Input = {
	Base: number,
	Bonus: number, -- passive bonus fraction, snapshotted by the caller at attack start
	Health: number,
	Guard: number,
	Blocked: boolean, -- target is blocking AND the attack came from the front
	GuardBreak: boolean,
	Invulnerable: boolean,
	Resistance: number?, -- target passive damage resistance fraction (0.15 = takes 15% less); nil = 0
}

export type Result = {
	Final: number, -- damage after passive bonus, before defences
	Applied: number, -- health actually removed
	GuardAfter: number,
	GuardBroken: boolean,
	Blocked: boolean, -- true if the guard absorbed the hit
	Killed: boolean,
}

function Damage.Resolve(i: Input): Result
	local final = i.Base * (1 + i.Bonus) * (1 - math.clamp(i.Resistance or 0, 0, 0.9))
	local r: Result = {
		Final = final,
		Applied = 0,
		GuardAfter = i.Guard,
		GuardBroken = false,
		Blocked = false,
		Killed = false,
	}
	if i.Invulnerable or i.Health <= 0 then
		return r
	end
	if i.Blocked then
		if i.GuardBreak then
			r.GuardAfter = 0
			r.GuardBroken = true
			-- guard-breaking hit goes through at full damage
		else
			r.Blocked = true
			r.GuardAfter = math.max(0, i.Guard - final)
			r.GuardBroken = r.GuardAfter <= 0
			return r
		end
	end
	r.Applied = math.min(final, i.Health)
	r.Killed = i.Health - r.Applied <= 0
	return r
end

-- Ultimate gained from one resolved hit. Uses applied damage only (blocked/invulnerable hits give nothing).
function Damage.UltGainDealt(applied: number): number
	return applied * Config.Ultimate.PerDamageDealt
end

function Damage.UltGainTaken(applied: number): number
	return applied * Config.Ultimate.PerDamageTaken
end

function Damage.AddUlt(current: number, gain: number): number
	return math.clamp(current + gain, 0, Config.HypeMax)
end

return Damage
