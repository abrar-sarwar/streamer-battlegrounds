--!strict
-- Kai sound registry. Combat code and presentation never hard-code a SoundId: they ask this table.
-- SFX entries use Roblox's built-in rbxasset:// sounds as clearly-labelled placeholders (Placeholder = true).
-- Replace an `Id` with an approved `rbxassetid://...` upload and nothing else changes.
--
-- VOICE LINES and the AWAKENING MUSIC are OPTIONAL and ship EMPTY on purpose: do not clone Kai's voice, do not scrape
-- stream audio, and do not upload "Bustdown Rollie Avalanche" or any commercial recording without a licence. Empty Id =
-- skipped silently; gameplay never depends on any of them. Beat timing comes from Config.Kai.Awakening (Bpm,
-- BeatMarkers), not from the audio asset.
export type Entry = { Id: string, Volume: number, Pitch: number, Placeholder: boolean }

local function ph(id: string, vol: number, pitch: number): Entry
	return { Id = id, Volume = vol, Pitch = pitch, Placeholder = true }
end
local NONE: Entry = { Id = "", Volume = 0, Pitch = 1, Placeholder = false }

return table.freeze({
	-- SFX (placeholders)
	Punch = ph("rbxasset://sounds/kerplunk.wav", 0.6, 1.5),
	PunchHeavy = ph("rbxasset://sounds/bass.wav", 0.8, 1.1),
	Jump = ph("rbxasset://sounds/electronicpingshort.wav", 0.5, 1.2),
	Stomp = ph("rbxasset://sounds/bass.wav", 1.0, 0.7),
	Slam = ph("rbxasset://sounds/bass.wav", 1.0, 0.6),
	SlamBig = ph("rbxasset://sounds/bass.wav", 1.3, 0.45),
	LapisShatter = ph("rbxasset://sounds/glassbreak.wav", 0.9, 1.3),
	ChairPickup = ph("rbxasset://sounds/clickfast.wav", 0.7, 0.6),
	ChairThrow = ph("rbxasset://sounds/impact_water.mp3", 0.5, 1.8),
	ChairBreak = ph("rbxasset://sounds/glassbreak.wav", 1.0, 0.6),
	DanceStep = ph("rbxasset://sounds/action_footsteps_plastic.mp3", 0.4, 1.4),
	AwakenBuild = ph("rbxasset://sounds/bass.wav", 0.5, 0.5),
	BassDrop = ph("rbxasset://sounds/bass.wav", 1.4, 0.35),
	Stage = ph("rbxasset://sounds/electronicpingshort.wav", 0.5, 1.8),
	FireworkLaunch = ph("rbxasset://sounds/impact_water.mp3", 0.6, 2.2),
	FireworkBoom = ph("rbxasset://sounds/bass.wav", 1.0, 0.8),
	FireworkFinal = ph("rbxasset://sounds/bass.wav", 1.4, 0.5),
	SwordSwing = ph("rbxasset://sounds/impact_water.mp3", 0.6, 1.2),
	SwordHit = ph("rbxasset://sounds/kerplunk.wav", 0.9, 0.6),
	ArmorUp = ph("rbxasset://sounds/electronicpingshort.wav", 0.7, 0.7),
	DomainPulse = ph("rbxasset://sounds/bass.wav", 0.7, 0.9),
	DomainFinal = ph("rbxasset://sounds/bass.wav", 1.3, 0.4),
	LiveBlip = ph("rbxasset://sounds/electronicpingshort.wav", 0.6, 1.4),
	ClipImpact = ph("rbxasset://sounds/bass.wav", 1.5, 0.4),
	ClipConfirm = ph("rbxasset://sounds/electronicpingshort.wav", 0.9, 2.0),

	-- OPTIONAL approved voice lines (empty until recorded or licensed)
	VoiceJustGimmeMyMoney = NONE,
	VoiceWheresYourProof = NONE,
	VoiceThatsLapis = NONE,
	VoiceChairReaction = NONE,
	VoiceFireworkPanic = NONE,
	VoiceChatClipThat = NONE,

	-- OPTIONAL music (empty until licensed; Volume is the full-volume level the awakening ducks/fades from)
	AwakeningMusic = { Id = "", Volume = 0.35, Pitch = 1, Placeholder = false } :: Entry,
})
