--!strict
-- Kai Cenat, "The Hype King": chaotic combo fighter. Internal id `kai_cenat` is stable; DisplayName is the in-game
-- parody name ("Ky Senate", per Game Design Decisions.md). Rights review (name, likeness, voice) is required before launch.
-- Passive "Can't Stop Dancing" is NOT health based: Hype lives in KaiService (server) and is derived from landed hits.
-- Its attack-speed and dance numbers live in Config.Kai.Hype and KaiHype.luau; the damage bonus here is always 0.
-- No key-themed abilities: those are reserved for Joe.
local Config = require("../Combat/Config")
local Types = require("./Types")

local K = Config.Kai

local streamer: Types.Streamer = {
	Id = "kai_cenat",
	DisplayName = "Ky Senate",
	Role = "Chaotic combo fighter",
	MaxHealth = 100,
	UltimateName = "BUSTDOWN AVALANCHE",
	M1 = K.M1,
	Awakening = { TransformTime = K.Awakening.TransformTime, PopTime = K.Awakening.PopTime },
	Passive = {
		Name = "CAN'T STOP DANCING",
		GetBonus = function(_frac: number, _awakened: boolean): number
			return 0 -- never stronger because his health is low
		end,
	},
	Abilities = {
		{
			Id = "just_gimme_my_money",
			Name = "JUST GIMME MY MONEY!",
			Damage = 16,
			Hits = { 1.5, 1.5, 1.5, 1.5, 1.5, 1.5, 7 },
			Cooldown = 12,
		},
		{
			Id = "wheres_your_proof",
			Name = "WHERE'S YOUR PROOF?!",
			Damage = 20,
			Hits = { 4, 6, 10 },
			Cooldown = 18,
		},
		{
			Id = "thats_lapis",
			Name = "THAT'S LAPIS!",
			Damage = 25,
			Hits = { 12, 13 },
			Cooldown = 22,
		},
		{ Id = "broken_chair", Name = "BROKEN CHAIR", Damage = 22, Hits = { 22 }, Cooldown = 18 },
	},
	Awakened = {
		{
			Id = "firework_frenzy",
			Name = "FIREWORK FRENZY",
			Damage = 45,
			Hits = { 5, 6, 7, 8, 19 },
			Cooldown = 25,
		},
		{
			Id = "hundred_hour_marathon",
			Name = "100-HOUR MARATHON",
			Damage = 40,
			Hits = { 12, 14, 14 },
			Cooldown = 25,
		},
		{ Id = "dance_domain", Name = "DANCE DOMAIN", Damage = 25, Hits = { 25 }, Cooldown = 30 },
		{
			Id = "chat_clip_that",
			Name = "CHAT, CLIP THAT!",
			Damage = 65,
			Hits = { 12, 8, 10, 35 },
			Cooldown = 45,
		},
	},
}

return streamer
