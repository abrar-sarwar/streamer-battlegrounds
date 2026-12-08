--!strict
-- Player settings schema, shared by the settings menu and the server that saves them (pure, Lune-tested).
local Settings = {}

export type Item = {
	Key: string,
	Label: string,
	Default: number,
	Steps: { number },
	Names: { string }?,
}

local percent = { 0, 0.25, 0.5, 0.75, 1 }
local percentNames = { "OFF", "25%", "50%", "75%", "100%" }
local onOff = { "OFF", "ON" }

Settings.Items = {
	{
		Key = "MasterVolume",
		Label = "Master volume",
		Default = 1,
		Steps = percent,
		Names = percentNames,
	},
	{
		Key = "CombatVolume",
		Label = "Combat sounds",
		Default = 1,
		Steps = percent,
		Names = percentNames,
	},
	{
		Key = "UiVolume",
		Label = "Menu sounds",
		Default = 0.75,
		Steps = percent,
		Names = percentNames,
	},
	{
		Key = "SfxVolume",
		Label = "Sound effects",
		Default = 1,
		Steps = percent,
		Names = percentNames,
	},
	{ Key = "MusicVolume", Label = "Music", Default = 0.75, Steps = percent, Names = percentNames },
	{ Key = "VoiceVolume", Label = "Voices", Default = 1, Steps = percent, Names = percentNames },
	{
		Key = "ShakeScale",
		Label = "Camera shake",
		Default = 1,
		Steps = percent,
		Names = percentNames,
	},
	{
		Key = "FxScale",
		Label = "Effect intensity",
		Default = 1,
		Steps = percent,
		Names = percentNames,
	},
	{
		Key = "PerformanceMode",
		Label = "Performance mode",
		Default = 0,
		Steps = { 0, 1 },
		Names = onOff,
	},
	{
		Key = "ReducedFlash",
		Label = "Reduce flashing",
		Default = 0,
		Steps = { 0, 1 },
		Names = onOff,
	},
} :: { Item }

-- Anything from a client or a data store becomes a complete, in-range table.
function Settings.Sanitize(raw: any): { [string]: number }
	local out: { [string]: number } = {}
	for _, item in Settings.Items do
		local v = if type(raw) == "table" then raw[item.Key] else nil
		out[item.Key] = if type(v) == "number" and table.find(item.Steps, v)
			then v
			else item.Default
	end
	return out
end

return table.freeze(Settings)
