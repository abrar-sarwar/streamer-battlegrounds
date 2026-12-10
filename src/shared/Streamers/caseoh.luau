--!strict
-- CaseOh, "The Heavyweight": heavy brawler / tank. Internal id `caseoh` is stable; DisplayName may change.
-- Rights review (name, likeness, voice) is required before launch. All tunables live in Config.CaseOh.
-- The 2011 Jupiter Incident is fictional meme lore, not a real mission. No key-themed abilities: those are reserved for Joe.
local Config = require("../Combat/Config")
local Types = require("./Types")

local HW = Config.CaseOh.Heavyweight

-- HEAVYWEIGHT: the stage is derived from the health fraction alone, so every modifier is recomputed from the
-- stable base each time (no accumulation) and healing reverses it exactly. Awakening does not change the stage.
local function stage(frac: number)
	if frac ~= frac then
		return HW[1] -- NaN: neutral
	end
	for _, row in HW do
		if frac > row.Above then
			return row
		end
	end
	return HW[#HW]
end

local function getBonus(frac: number, awakened: boolean): number
	if frac <= 0 then
		return 0 -- dead: passive disabled
	end
	return stage(frac).Bonus + (if awakened then Config.CaseOh.AwakenedBonus else 0) -- Jupiter 2011: hits harder
end

local function getResistance(frac: number, _awakened: boolean): number
	if frac <= 0 then
		return 0
	end
	return stage(frac).Resistance
end

local function getSpeedMultiplier(frac: number, _awakened: boolean): number
	return 1 - stage(frac).Speed
end

local function getTier(frac: number): number
	return stage(frac).Tier
end

local streamer: Types.Streamer = {
	Id = "caseoh",
	DisplayName = "CaseOh",
	Role = "Heavy brawler",
	MaxHealth = 100,
	UltimateName = "THE 2011 JUPITER INCIDENT",
	M1 = Config.CaseOh.M1,
	Awakening = {
		TransformTime = Config.CaseOh.Awakening.TransformTime,
		PopTime = Config.CaseOh.Awakening.PopTime,
	},
	Passive = {
		Name = "HEAVYWEIGHT",
		GetBonus = getBonus,
		GetResistance = getResistance,
		GetSpeedMultiplier = getSpeedMultiplier,
		GetTier = getTier,
	},
	Abilities = {
		{ Id = "earthquake", Name = "EARTHQUAKE", Damage = 18, Hits = { 18 }, Cooldown = 15 },
		{
			Id = "youre_banned",
			Name = "YOU'RE BANNED!",
			Damage = 22,
			Hits = Config.CaseOh.Banned.Hits,
			Cooldown = 20,
		},
		{ Id = "lego_brick", Name = "1x1 LEGO BRICK", Damage = 25, Hits = { 25 }, Cooldown = 22 },
		-- Damage is the perfect-hit budget; the normal hit (Config.CaseOh.Perfect.NormalDamage) is 14.
		{
			Id = "perfect_impact",
			Name = "PERFECT IMPACT",
			Damage = 42,
			Hits = { 42 },
			Cooldown = 18,
		},
	},
	Awakened = {
		{
			Id = "i_got_a_gun",
			Name = "I GOT A GUN!",
			Damage = 100,
			Hits = { 35, 65 },
			Cooldown = 25,
		},
		{ Id = "the_cow", Name = "THE COW!", Damage = 30, Hits = { 30 }, Cooldown = 20 },
		{
			Id = "avalanche",
			Name = "AVALANCHE",
			Damage = Config.CaseOh.Avalanche.ImpactDamage + Config.CaseOh.Avalanche.WaveDamage,
			Hits = { Config.CaseOh.Avalanche.ImpactDamage, Config.CaseOh.Avalanche.WaveDamage },
			Cooldown = 30,
		},
		{
			Id = "midnight_snack",
			Name = "MIDNIGHT SNACK",
			Damage = 60,
			Hits = { 60 },
			Cooldown = 45,
		},
	},
}

return streamer
