--!strict
-- CaseOh sound registry. Combat code and presentation never hard-code a SoundId: they ask this table.
-- Entries marked placeholder use Roblox's built-in rbxasset:// sounds (pitched/layered to differ from Speed).
-- Replace an `Id` with an approved `rbxassetid://...` upload and nothing else changes. Voice lines are OPTIONAL hooks
-- (empty Id = skipped silently); do not clone or scrape CaseOh's voice: record or license approved lines first.
export type Entry = { Id: string, Volume: number, Pitch: number, Placeholder: boolean }

local function ph(id: string, vol: number, pitch: number): Entry
	return { Id = id, Volume = vol, Pitch = pitch, Placeholder = true }
end
local NONE: Entry = { Id = "", Volume = 0, Pitch = 1, Placeholder = false }

return table.freeze({
	-- movement
	Footstep = ph("rbxasset://sounds/action_footsteps_plastic.mp3", 0.5, 0.55),
	FootstepHeavy = ph("rbxasset://sounds/bass.wav", 0.55, 1.15),
	-- combat
	Punch = ph("rbxasset://sounds/kerplunk.wav", 0.7, 0.7),
	PunchHeavy = ph("rbxasset://sounds/bass.wav", 0.8, 0.9),
	Slam = ph("rbxasset://sounds/bass.wav", 1.0, 0.55),
	Grab = ph("rbxasset://sounds/clickfast.wav", 0.8, 0.5),
	PerfectCue = ph("rbxasset://sounds/electronicpingshort.wav", 0.7, 1.6),
	PerfectImpact = ph("rbxasset://sounds/bass.wav", 1.2, 0.4),
	-- awakening
	Alarm = ph("rbxasset://sounds/electronicpingshort.wav", 0.5, 0.5),
	RadioStatic = ph("rbxasset://sounds/impact_water.mp3", 0.4, 2.2),
	Breathing = ph("rbxasset://sounds/impact_water.mp3", 0.3, 0.35),
	AwakenBoom = ph("rbxasset://sounds/bass.wav", 1.3, 0.35),
	AwakenRumble = ph("rbxasset://sounds/bass.wav", 0.35, 0.26),
	AwakenGlitch = ph("rbxasset://sounds/clickfast.wav", 0.6, 1.8),
	-- awakened moves
	GunCharge = ph("rbxasset://sounds/electronicpingshort.wav", 0.6, 0.6),
	GunFire = ph("rbxasset://sounds/bass.wav", 1.3, 0.5),
	CowMoo = ph("rbxasset://sounds/impact_water.mp3", 0.9, 0.5),
	CowHoof = ph("rbxasset://sounds/kerplunk.wav", 0.6, 0.6),
	AvalancheRumble = ph("rbxasset://sounds/bass.wav", 0.9, 0.3),
	Debris = ph("rbxasset://sounds/kerplunk.wav", 0.7, 0.45),
	Gulp = ph("rbxasset://sounds/impact_water.mp3", 1.0, 0.8),
	-- Avalanche / Midnight Snack presentation
	AvalancheCrack = ph("rbxasset://sounds/kerplunk.wav", 0.6, 0.35),
	AvalancheLaunch = ph("rbxasset://sounds/bass.wav", 1.0, 0.45),
	AvalancheImpact = ph("rbxasset://sounds/bass.wav", 1.4, 0.3),
	SnackWhoosh = ph("rbxasset://sounds/swordlunge.wav", 0.8, 0.5),
	SnackMiss = ph("rbxasset://sounds/clickfast.wav", 0.7, 0.4),
	Burp = ph("rbxasset://sounds/impact_water.mp3", 1.0, 0.4),
	Spit = ph("rbxasset://sounds/impact_water.mp3", 0.9, 1.5),
	-- optional voice lines (hooks only)
	VoiceBanned = NONE,
	VoiceGun = NONE,
	VoiceCow = NONE,
	-- I GOT A GUN! recordings (assets/audio/caseoh/*.mp3). Uploaded 2026-12-08 to the owner's account.
	-- These are real-voice recordings: they need a rights review before launch.
	GunVoice = { Id = "rbxassetid://128319450644117", Volume = 1.4, Pitch = 1, Placeholder = false }, -- voice_got_a_gun, 1.6 s
	GunLoop = { Id = "rbxassetid://96402252983008", Volume = 2.4, Pitch = 1, Placeholder = false }, -- gun_fire, 12.5 s
	GunMidVoice = {
		Id = "rbxassetid://85939349916637",
		Volume = 1.4,
		Pitch = 1,
		Placeholder = false,
	}, -- voice_mid_barrage, 3.2 s
	GunReload = {
		Id = "rbxassetid://123802717660519",
		Volume = 1.2,
		Pitch = 1,
		Placeholder = false,
	}, -- reload, 1.4 s
})
