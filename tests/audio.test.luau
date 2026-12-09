-- Sound library consistency: every registry key has a clip, every clip has regions inside its sheet.
local Bank = require("../src/shared/Audio/SoundBank")
local AssetIds = require("../src/shared/Cosmetics/AssetIds")

local checks = 0
local function check(ok: any, what: string)
	checks += 1
	if not ok then
		error("FAIL: " .. what, 2)
	end
end

for name, clip in Bank.Clips do
	check(AssetIds.SoundSheets[clip.Sheet] ~= nil, name .. " sheet is listed in AssetIds")
	check(#clip.Regions > 0, name .. " has a variation")
	for _, r in clip.Regions do
		check(r[1] >= 0 and r[2] > r[1], name .. " region is ordered")
	end
end
for _, pair in
	{
		{ "caseoh", "CaseohAudio" },
		{ "kai", "KaiAudio" },
		{ "cuffem", "CuffemAudio" },
		{ "joe", "JoeAudio" },
	}
do
	-- registries use table.freeze and plain strings only, so Lune can load them
	local registry = (require)("../src/shared/Cosmetics/" .. pair[2])
	for key, entry in registry do
		if entry.Placeholder then
			check(Bank.Map[pair[1]][key], pair[1] .. "." .. key .. " is mapped")
		end
	end
	for key, clip in Bank.Map[pair[1]] do
		check(registry[key] ~= nil, pair[1] .. "." .. key .. " exists in the registry")
		check(Bank.Clips[clip], clip .. " exists")
	end
end
print(`audio tests passed ({checks} checks)`)
