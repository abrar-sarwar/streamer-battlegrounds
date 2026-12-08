--!strict
-- Roblox asset ids for uploaded files (ids only; the binaries live under assets/). Empty = not uploaded yet:
-- the game then keeps using built-in stand-in sounds. Never put an id here that was not returned by an upload.
return {
	SoundSheets = {
		combat = "rbxassetid://104766847247245", -- assets/audio/sheets/sb_combat.flac
		movement = "rbxassetid://105135890480735", -- assets/audio/sheets/sb_movement.flac
		abilities = "rbxassetid://108440490305718", -- assets/audio/sheets/sb_abilities.flac
		cinematic = "rbxassetid://119025553918632", -- assets/audio/sheets/sb_cinematic.flac
	} :: { [string]: string },
}
