--!strict
-- Roblox asset ids for uploaded files (ids only; the binaries live under assets/). Empty = not uploaded yet:
-- the game then keeps using built-in stand-in sounds. Never put an id here that was not returned by an upload.
return {
	SoundSheets = {
		combat = "", -- assets/audio/sheets/sb_combat.flac
		movement = "", -- assets/audio/sheets/sb_movement.flac
		abilities = "", -- assets/audio/sheets/sb_abilities.flac
		cinematic = "", -- assets/audio/sheets/sb_cinematic.flac
	} :: { [string]: string },
}
