--!nocheck
-- Dumps src/shared/Animation/Clips.luau DEFS to JSON so Blender can preview/author against the same data.
-- Usage: lune run tools/dump_clips assets/animations/clips.json
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local function proxy(name: string): any
	return setmetatable({}, {
		__index = function(_, k)
			return proxy(name .. "." .. tostring(k))
		end,
		__tostring = function()
			return name
		end,
	})
end

local env = {
	game = {
		GetService = function()
			return {}
		end,
	},
	Enum = proxy("Enum"),
	Instance = {
		new = function()
			return {}
		end,
	},
	CFrame = {},
	math = math,
	table = table,
	string = string,
	setmetatable = setmetatable,
	tostring = tostring,
	pcall = pcall,
	warn = warn,
	type = type,
	pairs = pairs,
	ipairs = ipairs,
}
local src = fs.readFile("src/shared/Animation/Clips.luau")
local chunk = luau.load(src, { debugName = "Clips", environment = env })
local Clips = chunk()
local out = {}
for name, def in Clips.Defs do
	local frames = {}
	for _, f in def.Frames do
		local pose = {}
		for part, spec in f.Pose do
			pose[part] = { spec[1], spec[2], spec[3], spec[4] or 0, spec[5] or 0, spec[6] or 0 }
		end
		table.insert(frames, { t = f.T, pose = pose, marker = f.Marker })
	end
	out[name] = {
		length = def.Length,
		looped = def.Looped == true,
		priority = tostring(def.Priority or "Action"),
		frames = frames,
	}
end
local path = process.args[1] or "assets/animations/clips.json"
fs.writeFile(path, serde.encode("json", out, true))
print("wrote " .. path)
