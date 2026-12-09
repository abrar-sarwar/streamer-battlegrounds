--!strict
-- BOSS MATEO, "THE POSSESSED KEYMASTER": phase thresholds, attack tables and damage rules. Pure (Lune-tested).
-- LORE (binding): this is a gigantic possessed ASTRONAUT. No katana, no samurai armor, no sword attacks: his
-- powers are Joe's keys and gravity. The samurai is the separate PLAYABLE Mateo (src/server/Abilities/mateo).
local BossRules = {}

export type AttackId =
	"KeyBarrage"
	| "KeyFist"
	| "MeteorKeys"
	| "KeySpit"
	| "GravitySlam"
	| "JudgmentKey"
	| "ThousandKeyExecution"
	| "KeymastersArmy"
	| "OrbitalKeyRain"
	| "GravitationalLockdown"
	| "TheFinalExpedition"

BossRules.Phase2At = 0.70 -- health fraction below which phase 2 starts
BossRules.Phase3At = 0.35

BossRules.PhaseNames =
	table.freeze({ "THE FALLEN ASTRONAUT", "THE FALSE KEYMASTER", "THE POSSESSION" })

function BossRules.PhaseFor(frac: number): number
	if frac <= BossRules.Phase3At then
		return 3
	elseif frac <= BossRules.Phase2At then
		return 2
	end
	return 1
end

export type AttackDef = {
	Weight: number,
	Cooldown: number, -- seconds before it can be chosen again
	Recovery: number, -- boss stands vulnerable this long afterwards
	MinPhase: number,
	NeedsTargetInRange: number?, -- melee: only when a participant is within this many studs
	Lethal: boolean, -- can one-shot a full-health player on a direct hit
}

local function a(t: AttackDef): AttackDef
	return table.freeze(t)
end

BossRules.Attacks = table.freeze({
	KeyBarrage = a({ Weight = 4, Cooldown = 5, Recovery = 1.2, MinPhase = 1, Lethal = false }),
	KeyFist = a({
		Weight = 5,
		Cooldown = 4,
		Recovery = 1.8,
		MinPhase = 1,
		NeedsTargetInRange = 40,
		Lethal = false,
	}),
	GravitySlam = a({
		Weight = 4,
		Cooldown = 8,
		Recovery = 2.4,
		MinPhase = 1,
		NeedsTargetInRange = 34,
		Lethal = false,
	}),
	MeteorKeys = a({ Weight = 5, Cooldown = 9, Recovery = 1.6, MinPhase = 1, Lethal = false }),
	KeySpit = a({ Weight = 4, Cooldown = 11, Recovery = 2.2, MinPhase = 1, Lethal = false }),
	JudgmentKey = a({ Weight = 3, Cooldown = 14, Recovery = 3, MinPhase = 1, Lethal = true }),
	ThousandKeyExecution = a({
		Weight = 4,
		Cooldown = 18,
		Recovery = 3,
		MinPhase = 2,
		Lethal = true,
	}),
	KeymastersArmy = a({ Weight = 3, Cooldown = 40, Recovery = 2.5, MinPhase = 2, Lethal = false }),
	OrbitalKeyRain = a({ Weight = 3, Cooldown = 24, Recovery = 3, MinPhase = 2, Lethal = true }),
	GravitationalLockdown = a({
		Weight = 3,
		Cooldown = 30,
		Recovery = 3.5,
		MinPhase = 3,
		Lethal = true,
	}),
	TheFinalExpedition = a({ Weight = 2, Cooldown = 60, Recovery = 5, MinPhase = 3, Lethal = true }),
} :: { [string]: AttackDef })

-- Phase speed-up: later phases attack more often (shorter idle gaps between attacks).
function BossRules.GapSeconds(phase: number): number
	return ({ 2.6, 2.0, 1.3 })[math.clamp(phase, 1, 3)]
end

-- Picks the next attack. `now` and `lastUsed` are in seconds; `inRange(r)` says whether a target is within r studs;
-- `rand` returns [0,1). Never repeats the previous attack twice in a row. Returns nil when nothing is eligible.
function BossRules.Choose(
	phase: number,
	now: number,
	lastUsed: { [string]: number },
	previous: string?,
	inRange: (number) -> boolean,
	rand: () -> number
): string?
	local pool: { { Id: string, W: number } } = {}
	local total = 0
	for id, def in BossRules.Attacks do
		local ready = now - (lastUsed[id] or -1e9) >= def.Cooldown
		local ranged = def.NeedsTargetInRange == nil or inRange(def.NeedsTargetInRange)
		if def.MinPhase <= phase and ready and ranged and id ~= previous then
			-- the newest mechanics of a phase are favoured so each phase shows its own kit
			local w = def.Weight * (if def.MinPhase == phase and phase > 1 then 1.6 else 1)
			table.insert(pool, { Id = id, W = w })
			total += w
		end
	end
	if #pool == 0 then
		return nil
	end
	table.sort(pool, function(x, y)
		return x.Id < y.Id -- deterministic order so a given `rand` always yields the same choice
	end)
	local roll = rand() * total
	for _, e in pool do
		roll -= e.W
		if roll <= 0 then
			return e.Id
		end
	end
	return pool[#pool].Id
end

-- Count of marked impact points for Thousand Key Execution / Orbital Key Rain, scaled by participants and capped.
function BossRules.ImpactCount(base: number, participants: number, cap: number): number
	return math.clamp(base + math.max(0, participants - 1) * 2, base, cap)
end

-- A shelter protects a player when they stand within its radius horizontally and below its roof.
function BossRules.InsideShelter(
	px: number,
	py: number,
	pz: number,
	cx: number,
	cy: number,
	cz: number,
	radius: number
): boolean
	local dx, dz = px - cx, pz - cz
	return dx * dx + dz * dz <= radius * radius and py < cy + 20 and py > cy - 8
end

-- Target choice weights: nearest 50 %, random 30 %, top damage dealer 20 %. `roll` in [0,1).
function BossRules.TargetMode(roll: number): "Nearest" | "Random" | "TopDamage"
	if roll < 0.5 then
		return "Nearest"
	elseif roll < 0.8 then
		return "Random"
	end
	return "TopDamage"
end

return BossRules
