--!strict
-- Joe sound registry (same pattern as CaseohAudio). All entries are built-in rbxasset:// PLACEHOLDERS, pitched to a
-- metallic identity. Replace Id with an approved upload; nothing else changes. Voice lines are silent hooks: never
-- clone or scrape the streamer's voice.
export type Entry = { Id: string, Volume: number, Pitch: number, Placeholder: boolean }

local function ph(id: string, vol: number, pitch: number): Entry
	return { Id = id, Volume = vol, Pitch = pitch, Placeholder = true }
end
local NONE: Entry = { Id = "", Volume = 0, Pitch = 1, Placeholder = false }

local PING = "rbxasset://sounds/electronicpingshort.wav"
local CLICK = "rbxasset://sounds/clickfast.wav"
local BASS = "rbxasset://sounds/bass.wav"
local WATER = "rbxasset://sounds/impact_water.mp3"
local KER = "rbxasset://sounds/kerplunk.wav"

return table.freeze({
	KeyRattle = ph(CLICK, 0.9, 1.9), -- loud: the key rattle is a signature sound
	KeyCommand = ph(CLICK, 0.8, 0.7), -- I HAVE THE KEYS!: build-up, ends as the final key is sent down
	KeyBoom = ph(BASS, 1.0, 0.6), -- I HAVE THE KEYS!: the explosion when the final key lands
	KeyFull = ph(CLICK, 0.8, 0.7), -- the whole second key recording (Forbidden Door)
	KeyDrop = ph(PING, 0.8, 1.9),
	KeyLaunch = ph("rbxasset://sounds/swordslash.wav", 0.5, 1.5),
	KeyImpact = ph(PING, 0.6, 1.35),
	Lock = ph(CLICK, 1.0, 0.55),
	Unlock = ph(CLICK, 0.8, 0.8),
	DoorRise = ph(BASS, 0.9, 0.35),
	DoorSlam = ph(BASS, 1.1, 0.45),
	DoorKnock = ph(KER, 0.8, 0.4),
	Static = ph(WATER, 0.35, 2.4),
	Drone = ph(BASS, 0.3, 0.22),
	Siren = ph(PING, 0.35, 0.45),
	Shadow = ph(WATER, 0.5, 0.4),
	Snap = ph(CLICK, 0.9, 1.4),
	Punch = ph(KER, 0.7, 0.85),
	Heavy = ph(BASS, 1.0, 0.75),
	Boom = ph(BASS, 1.25, 0.38),
	Press = ph(CLICK, 0.5, 1.2),
	VoiceTypeInChat = NONE,
	VoiceHello = NONE,
	VoiceNeverHadTheKeys = NONE,
	VoiceGun = NONE,
})
