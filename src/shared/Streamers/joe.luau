--!strict
-- Joe, "The Keeper of the Keys": supernatural control. Restricted character (Config.Access.joe).
-- All powers, the villain persona and the Jupiter Incident are FICTIONAL meme lore, never real events.
-- Rights review (name, likeness, voice, villain portrayal) is required before launch. Tunables: Config.Joe.
local Config = require("../Combat/Config")
local Types = require("./Types")

local function ability(id: string, name: string, cooldown: number, hits: { number }): Types.Ability
	local total = 0
	for _, h in hits do
		total += h
	end
	return { Id = id, Name = name, Damage = total, Hits = hits, Cooldown = cooldown }
end

local streamer: Types.Streamer = {
	Id = "joe",
	DisplayName = "Joe",
	Role = "Supernatural control",
	MaxHealth = 100,
	UltimateName = "THE KEEPER OF THE KEYS",
	M1 = Config.Joe.M1,
	Awakening = {
		TransformTime = Config.Joe.Awakening.TransformTime,
		PopTime = Config.Joe.Awakening.PopTime,
	},
	-- PARANOIA is per opponent, so the self-health bonus is always 0; ParanoiaService supplies the real bonus.
	Passive = {
		Name = "PARANOIA",
		GetBonus = function()
			return 0
		end,
	},
	Abilities = {
		ability("type_in_chat", "TYPE IN CHAT!", 13, { 3, 3, 3, 3, 6 }),
		ability("hello", "HELLO?!", 17, { 20 }),
		ability("the_smile", "THE SMILE", 22, { 26 }),
		ability("the_keys", "THE KEYS!", 18, { 4, 4, 4, 4, 8 }),
	},
	Awakened = {
		-- barrage budget (10 projectiles share the first entry), then the giant key
		ability("i_have_the_keys", "I HAVE THE KEYS!", 25, { 28, 17 }),
		ability("false_reality", "FALSE REALITY", 22, { 35 }),
		ability("forbidden_door", "THE FORBIDDEN DOOR", 30, { 40 }),
		ability("the_confession", "THE 2011 CONFESSION", 45, { 70 }),
	},
}

return streamer
