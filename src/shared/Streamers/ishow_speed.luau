--!strict
-- IShowSpeed: rushdown / high mobility. Internal id `ishow_speed` is stable; DisplayName may change.
-- Rights review (name, likeness, voice) is required before launch; dev uses generic placeholder audio.
local Types = require("./Types")

-- CRASHOUT: outgoing damage rises as health falls. Pure, snapshotted by the server at attack start.
local STAGES = {
	{ Above = 0.75, Bonus = 0 },
	{ Above = 0.50, Bonus = 0.05 },
	{ Above = 0.25, Bonus = 0.10 },
	{ Above = 0.10, Bonus = 0.20 },
	{ Above = 0, Bonus = 0.30 },
}
local AWAKENED_CAP = 0.15

local function getBonus(healthFraction: number, awakened: boolean): number
	if healthFraction ~= healthFraction or healthFraction <= 0 then
		return 0 -- NaN or dead: passive disabled
	end
	local bonus = 0
	for _, stage in STAGES do
		if healthFraction > stage.Above then
			bonus = stage.Bonus
			break
		end
	end
	if awakened then
		bonus = math.min(bonus, AWAKENED_CAP)
	end
	return bonus
end

local streamer: Types.Streamer = {
	Id = "ishow_speed",
	DisplayName = "IShowSpeed",
	Role = "Rushdown",
	MaxHealth = 100,
	UltimateName = "LIMITLESS FREEDOM",
	Passive = { Name = "CRASHOUT", GetBonus = getBonus },
	Abilities = {
		{
			Id = "speed_blitz",
			Name = "SPEED BLITZ",
			Damage = 16,
			Hits = { 4, 5, 7 }, -- trip 4, launching punch 5, air slam 7
			Cooldown = 12,
		},
		{
			Id = "primal_bark",
			Name = "PRIMAL BARK",
			Damage = 12,
			Hits = { 2, 3, 7 },
			Cooldown = 15,
		},
		{
			Id = "the_final_goal",
			Name = "THE FINAL GOAL",
			Damage = 18,
			Hits = { 18 },
			Cooldown = 17,
		},
		{
			Id = "backflip_breaker",
			Name = "BACKFLIP BREAKER",
			Damage = 20,
			Hits = { 8, 12 }, -- launching flip kick 8, air heel drop 12
			Cooldown = 20,
		},
	},
	Awakened = {
		{
			Id = "around_the_world",
			Name = "AROUND THE WORLD",
			Damage = 45,
			Hits = { 6, 24, 15 },
			Cooldown = 15,
		},
		{
			Id = "reality_breaker",
			Name = "REALITY BREAKER",
			Damage = 55,
			Hits = { 15, 20, 20 },
			Cooldown = 18,
		},
		{ Id = "world_cup", Name = "WORLD CUP", Damage = 60, Hits = { 60 }, Cooldown = 22 },
		{
			Id = "beyond_the_limit",
			Name = "BEYOND THE LIMIT",
			Damage = 80,
			Hits = { 10, 25, 45 },
			Cooldown = 30,
		},
	},
}

return streamer
