--!strict
-- Cuffem, "The Monsta": disrespectful aggressive brawler. Internal id `cuffem` is stable; DisplayName is a placeholder
-- parody name (rights review of name, likeness and voice is required before launch, see CLAUDE.md).
-- Passive "Running My Mouth" is NOT health based and is NOT a meter: it is a short, vulnerable provocation handled by
-- CuffemService (server). GetBonus is therefore always 0; the provocation bonus is consumed by the ability starter.
-- No key-themed abilities: those are reserved for Joe.
local Config = require("../Combat/Config")
local Types = require("./Types")

local C = Config.Cuffem

local streamer: Types.Streamer = {
	Id = "cuffem",
	DisplayName = "Cuffin",
	Role = "Disruptive brawler",
	MaxHealth = 100,
	UltimateName = "I WANNA BE A MONSTER!",
	M1 = C.M1,
	AwakenedM1 = C.AwakenedM1,
	Awakening = { TransformTime = C.Awakening.TransformTime, PopTime = C.Awakening.PopTime },
	Passive = {
		Name = "RUNNING MY MOUTH",
		GetBonus = function(_frac: number, _awakened: boolean): number
			return 0
		end,
	},
	Abilities = {
		{
			Id = "gangsta_x3",
			Name = "GANGSTA GANGSTA GANGSTA!",
			Damage = 20,
			Hits = { 3, 3, 4, 10 },
			Cooldown = 13,
		},
		{
			Id = "soundboard",
			Name = "SOUNDBOARD",
			Damage = 22,
			Hits = { 4, 4, 4, 10 },
			Cooldown = 18,
		},
		{
			Id = "deal_with_consequences",
			Name = "DEAL WITH THE CONSEQUENCES",
			Damage = 28,
			Hits = { 7, 5, 6, 10 },
			Cooldown = 23,
		},
		{
			Id = "gangsta_talking",
			Name = "GANGSTA, I'M TALKING!",
			Damage = 24,
			Hits = { 6, 8, 10 },
			Cooldown = 20,
		},
	},
	Awakened = {
		{
			Id = "river_monster",
			Name = "RIVER MONSTER",
			Damage = 35,
			Hits = { 20, 15 },
			Cooldown = 22,
		},
		{ Id = "toxic_fart", Name = "TOXIC FART", Damage = 35, Hits = { 15, 20 }, Cooldown = 25 },
		{
			Id = "papa_handsome",
			Name = "SMILE IF YOU THINK PAPA HANDSOME",
			Damage = 30,
			Hits = { 30 },
			Cooldown = 28,
		},
		{
			Id = "gangsta_or_monsta",
			Name = "GANGSTA OR MONSTA?!",
			Damage = 65,
			Hits = { 6, 12, 17, 30 },
			Cooldown = 45,
		},
	},
}

return streamer
