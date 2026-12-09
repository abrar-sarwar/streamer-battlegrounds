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
	-- VFX textures, assets/textures/gunfx/*_s41.png (4x4 = 16-frame flipbook)
	-- Speed's ultimate soundtrack (assets/audio/speed). Placeholder One Piece audio: replace before launch.
	SpeedUlt = {
		AfterApple = "rbxassetid://135417103506706",
		Music = "rbxassetid://107728847390801",
		Scene = "rbxassetid://131588460641914",
	},
	Textures = {
		Flare = "rbxassetid://129997708566613",
		Shockwave = "rbxassetid://108296754864574",
		Burst = "rbxassetid://135167459622317", -- 4x4
		Flame = "rbxassetid://108949857837917", -- 4x4
		Smoke = "rbxassetid://126714764982385", -- 4x4
		Spark = "rbxassetid://94831855369840",
		SpeedLines = "rbxassetid://72138492163441",
		-- assets/textures/speedfx (painted, white on transparent, tinted in game)
		Slash = "rbxassetid://122162651728381",
		FlameTongue = "rbxassetid://107224949019640", -- 4x4
		Bolt = "rbxassetid://112086150915853", -- horizontal strip, for beams
		Spikes = "rbxassetid://73479998920897",
	},
}
