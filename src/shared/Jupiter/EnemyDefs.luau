--!strict
-- THE KEY INFECTED: stats and the four survival waves. Pure data (Lune-tested). Damage is on the combat scale
-- (player MaxHealth 100, M1 chain 15). Everything is a starting value to tune in playtests.
local EnemyDefs = {}

export type Variant = {
	Id: string,
	Name: string,
	Health: number,
	Speed: number, -- studs/s walk speed
	Scale: number, -- model scale
	Range: number, -- distance at which it starts an attack
	Cooldown: number, -- seconds between attacks
	Windup: number, -- telegraph time before the hit lands
	Damage: number,
	Heavy: boolean, -- poise: takes damage but is never stunned/ragdolled
	Ranged: boolean,
	Blocks: boolean,
	Flies: boolean,
	Radius: number?, -- slam radius (brute)
}

local function v(t: Variant): Variant
	return table.freeze(t)
end

EnemyDefs.Variants = table.freeze({
	walker = v({
		Id = "walker",
		Name = "Key Walker",
		Health = 55,
		Speed = 11,
		Scale = 1,
		Range = 6.5,
		Cooldown = 2.0,
		Windup = 0.55,
		Damage = 7,
		Heavy = false,
		Ranged = false,
		Blocks = false,
		Flies = false,
	}),
	runner = v({
		Id = "runner",
		Name = "Key Runner",
		Health = 32,
		Speed = 22,
		Scale = 0.95,
		Range = 6,
		Cooldown = 1.3,
		Windup = 0.3,
		Damage = 5,
		Heavy = false,
		Ranged = false,
		Blocks = false,
		Flies = false,
	}),
	brute = v({
		Id = "brute",
		Name = "Key Brute",
		Health = 230,
		Speed = 9,
		Scale = 1.8,
		Range = 10,
		Cooldown = 3.2,
		Windup = 0.95,
		Damage = 20,
		Heavy = true,
		Ranged = false,
		Blocks = false,
		Flies = false,
		Radius = 15,
	}),
	caster = v({
		Id = "caster",
		Name = "Key Caster",
		Health = 45,
		Speed = 12,
		Scale = 1.05,
		Range = 70,
		Cooldown = 3.5,
		Windup = 1.0,
		Damage = 12,
		Heavy = false,
		Ranged = true,
		Blocks = false,
		Flies = false,
	}),
	sentinel = v({
		Id = "sentinel",
		Name = "Key Sentinel",
		Health = 150,
		Speed = 10,
		Scale = 1.3,
		Range = 7.5,
		Cooldown = 2.6,
		Windup = 0.7,
		Damage = 13,
		Heavy = false,
		Ranged = false,
		Blocks = true,
		Flies = false,
	}),
	swarm = v({
		Id = "swarm",
		Name = "Key Swarm",
		Health = 40,
		Speed = 26,
		Scale = 0.6,
		Range = 7,
		Cooldown = 2.2,
		Windup = 0.35,
		Damage = 4,
		Heavy = false,
		Ranged = false,
		Blocks = false,
		Flies = true,
	}),
})

EnemyDefs.EliteHealthMult = 2.2
EnemyDefs.EliteDamageMult = 1.3

export type Group = { Type: string, Count: number }
export type Wave = {
	Id: number,
	Name: string,
	Message: string,
	Groups: { Group },
	Threat: number, -- 0..1: lightning/atmosphere intensity
	Corruption: number, -- 0..1: spreading corruption over the landing zone
}

EnemyDefs.Waves = table.freeze({
	{
		Id = 1,
		Name = "FIRST CONTACT",
		Message = "UNKNOWN LIFE FORMS DETECTED",
		Groups = { { Type = "walker", Count = 6 }, { Type = "runner", Count = 2 } },
		Threat = 0.25,
		Corruption = 0.05,
	},
	{
		Id = 2,
		Name = "THE INFECTION SPREADS",
		Message = "THE SIGNAL IS SPREADING",
		Groups = {
			{ Type = "walker", Count = 6 },
			{ Type = "runner", Count = 5 },
			{ Type = "caster", Count = 3 },
		},
		Threat = 0.5,
		Corruption = 0.35,
	},
	{
		Id = 3,
		Name = "THE LOST EXPEDITION",
		Message = "EMERGENCY: THE EXPEDITION IS WITHIN THE SIGNAL",
		Groups = {
			{ Type = "walker", Count = 6 },
			{ Type = "runner", Count = 4 },
			{ Type = "brute", Count = 2 },
			{ Type = "sentinel", Count = 3 },
			{ Type = "caster", Count = 2 },
		},
		Threat = 0.75,
		Corruption = 0.6,
	},
	{
		Id = 4,
		Name = "THE KEY ARMY",
		Message = "DEFEND THE EXPEDITION",
		Groups = {
			{ Type = "walker", Count = 8 },
			{ Type = "runner", Count = 6 },
			{ Type = "brute", Count = 3 },
			{ Type = "caster", Count = 4 },
			{ Type = "sentinel", Count = 3 },
			{ Type = "swarm", Count = 4 },
		},
		Threat = 1,
		Corruption = 0.9,
	},
} :: { Wave })

-- Scaled spawn list for a wave: every group's count scales with participants (capped overall). Returns a flat,
-- order-shuffled list of variant ids (runners and walkers first, heavy units trickle in later).
function EnemyDefs.SpawnList(
	wave: Wave,
	participants: number,
	scaling: {
		EnemyCountPerPlayer: number,
		MaxActiveEnemies: number,
		Difficulty: number,
	},
	rand: (() -> number)?
): { string }
	local list: { string } = {}
	local extra = math.max(0, participants - 1) * scaling.EnemyCountPerPlayer
	for _, g in wave.Groups do
		local n = math.max(1, math.floor(g.Count * (1 + extra) * scaling.Difficulty + 0.5))
		for _ = 1, n do
			table.insert(list, g.Type)
		end
	end
	-- the per-wave total may exceed MaxActiveEnemies; the spawner only ever keeps that many alive at once
	local weight = { walker = 1, runner = 1, swarm = 2, caster = 2, sentinel = 3, brute = 4 }
	local r = rand or math.random
	local keyed = {}
	for i, t in list do
		keyed[i] = { Type = t, Key = (weight[t] or 1) + r() * 2.2 }
	end
	table.sort(keyed, function(a, b)
		return a.Key < b.Key
	end)
	for i, k in keyed do
		list[i] = k.Type
	end
	return list
end

return EnemyDefs
