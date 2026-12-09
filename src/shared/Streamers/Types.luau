--!strict
export type Ability = {
	Id: string,
	Name: string,
	Damage: number, -- total base damage budget per target
	Hits: { number }, -- per-hit breakdown; must sum to Damage
	Cooldown: number, -- seconds
}

export type Passive = {
	Name: string,
	-- Bonus fraction (0.05 = +5%) for a health fraction in [0,1]. Pure function.
	GetBonus: (healthFraction: number, awakened: boolean) -> number,
	-- Optional extra modifiers (all pure, computed from a stable base every time: never multiply current values).
	GetResistance: ((healthFraction: number, awakened: boolean) -> number)?, -- fraction of incoming damage removed
	GetSpeedMultiplier: ((healthFraction: number, awakened: boolean) -> number)?, -- walk/sprint/dash distance scale
	GetTier: ((healthFraction: number) -> number)?, -- 0..n presentation tier (footsteps, dust, cracks)
}

-- Optional per-streamer overrides of the universal M1 chain (any missing field falls back to Config.M1).
export type M1Override = {
	Damage: { number }?,
	Windup: { number }?,
	Recovery: { number }?,
	Hitstun: { number }?,
	FinisherRagdoll: number?,
	FinisherKnockback: number?,
	Reach: number?,
}

-- Optional per-streamer awakening timing (cinematic length and the moment the activation blast goes off).
export type AwakeningTiming = { TransformTime: number, PopTime: number }

export type Streamer = {
	Id: string, -- stable internal id, never changes
	DisplayName: string, -- may change before launch; rights review before launch
	Role: string,
	MaxHealth: number,
	UltimateName: string,
	M1: M1Override?,
	AwakenedM1: M1Override?, -- optional: used instead of M1 while awakened
	Awakening: AwakeningTiming?,
	Passive: Passive,
	Abilities: { Ability }, -- exactly Config.AbilitySlots entries
	Awakened: { Ability }, -- exactly Config.AbilitySlots entries
}

return {}
