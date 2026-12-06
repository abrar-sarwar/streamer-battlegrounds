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
}

export type Streamer = {
	Id: string, -- stable internal id, never changes
	DisplayName: string, -- may change before launch; rights review before launch
	Role: string,
	MaxHealth: number,
	UltimateName: string,
	Passive: Passive,
	Abilities: { Ability }, -- exactly Config.AbilitySlots entries
	Awakened: { Ability }, -- exactly Config.AbilitySlots entries
}

return {}
