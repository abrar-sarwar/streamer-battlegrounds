--!strict
-- Cuffem sound registry. Combat code and presentation never hard-code a SoundId: they ask this table.
-- SFX entries use Roblox's built-in rbxasset:// sounds as clearly-labelled placeholders (Placeholder = true).
-- Replace an `Id` with an approved `rbxassetid://...` upload and nothing else changes.
--
-- VOICE LINES and the SOUNDBOARD CLIPS are OPTIONAL and ship EMPTY on purpose: do not clone Cuffem's voice, do not
-- scrape stream audio or upload unlicensed recordings. Empty Id = skipped silently; gameplay never depends on any of
-- them. Profanity: every line that has a strong-language original has a `Clean` variant slot (VoiceMonsterClean);
-- ship only the clean/censored one to Roblox and keep `Display` names configurable. Do not try to evade moderation.
export type Entry = { Id: string, Volume: number, Pitch: number, Placeholder: boolean }

local function ph(id: string, vol: number, pitch: number): Entry
	return { Id = id, Volume = vol, Pitch = pitch, Placeholder = true }
end
local NONE: Entry = { Id = "", Volume = 0, Pitch = 1, Placeholder = false }

return table.freeze({
	-- SFX (placeholders; volumes are conservative, nothing here should ever be startling)
	Punch = ph("rbxasset://sounds/kerplunk.wav", 0.6, 1.4),
	PunchHeavy = ph("rbxasset://sounds/bass.wav", 0.8, 1.0),
	Bass = ph("rbxasset://sounds/bass.wav", 1.0, 0.6),
	BassHuge = ph("rbxasset://sounds/bass.wav", 1.3, 0.4),
	Headbutt = ph("rbxasset://sounds/kerplunk.wav", 0.9, 0.7),
	Kick = ph("rbxasset://sounds/kerplunk.wav", 0.8, 0.9),
	Button1 = ph("rbxasset://sounds/electronicpingshort.wav", 0.5, 1.0),
	Button2 = ph("rbxasset://sounds/electronicpingshort.wav", 0.5, 1.3),
	Button3 = ph("rbxasset://sounds/clickfast.wav", 0.6, 0.8),
	Button4 = ph("rbxasset://sounds/electronicpingshort.wav", 0.5, 1.7),
	SonicPulse = ph("rbxasset://sounds/bass.wav", 0.7, 1.2),
	CounterHit = ph("rbxasset://sounds/kerplunk.wav", 1.0, 0.6),
	GlassesOff = ph("rbxasset://sounds/clickfast.wav", 0.5, 1.5),
	Rumble = ph("rbxasset://sounds/bass.wav", 0.5, 0.35),
	Fart = ph("rbxasset://sounds/bass.wav", 1.0, 0.5),
	Poof = ph("rbxasset://sounds/impact_water.mp3", 0.6, 0.6),
	Splash = ph("rbxasset://sounds/impact_water.mp3", 0.8, 1.0),
	Swim = ph("rbxasset://sounds/impact_water.mp3", 0.3, 0.7),
	Breath = ph("rbxasset://sounds/bass.wav", 0.35, 0.3),
	TransformBuild = ph("rbxasset://sounds/bass.wav", 0.5, 0.3),
	ShellCrack = ph("rbxasset://sounds/glassbreak.wav", 0.7, 0.5),
	Roar = ph("rbxasset://sounds/bass.wav", 1.2, 0.35),
	Fear = ph("rbxasset://sounds/electronicpingshort.wav", 0.7, 0.5),
	GroundPunch = ph("rbxasset://sounds/bass.wav", 0.9, 0.55),
	Debris = ph("rbxasset://sounds/impact_water.mp3", 0.5, 0.5),

	-- OPTIONAL approved voice lines (empty until recorded or licensed)
	VoiceGangsta1 = NONE,
	VoiceGangsta2 = NONE,
	VoiceGangsta3 = NONE,
	VoiceComePunch = NONE, -- "Come punch my head off..."
	VoiceConsequences = NONE, -- "...and deal with the consequences after."
	VoiceImTalking = NONE, -- "GANGSTA, I'M TALKING!"
	VoiceWannaBeMonster = NONE, -- "I WANNA BE A MONSTER!"
	VoiceMonsterClean = NONE, -- clean/censored variant of the monster scream
	VoiceMonsterRaw = NONE, -- NEVER fill this for Roblox publication
	VoicePapaHandsome = NONE, -- "Smile if you think Papa handsome."
	VoiceLaugh = NONE,
	VoiceProvoke = NONE,

	-- OPTIONAL soundboard clips (empty; the Button1-4 placeholders play instead)
	SoundboardClip1 = NONE,
	SoundboardClip2 = NONE,
	SoundboardClip3 = NONE,
	SoundboardClip4 = NONE,

	-- Display names are configurable too (the in-game text of the awakening banner)
	Display = table.freeze({
		AwakenTitle = "I WANNA BE A MONSTER!",
		MonsterLine = "I'M A MONSTER!", -- clean variant of the strong-language meme line
	}),
})
