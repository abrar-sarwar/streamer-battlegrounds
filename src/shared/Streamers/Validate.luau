--!strict
local Config = require("../Combat/Config")
local Types = require("./Types")

local function checkSet(id: string, label: string, set: { Types.Ability }): string?
	if #set ~= Config.AbilitySlots then
		return `{id}: expected {Config.AbilitySlots} {label} abilities, got {#set}`
	end
	for i, a in set do
		if a.Damage < 0 or a.Damage > Config.MaxHealth then
			return `{id}.{label}[{i}] ({a.Name}): damage {a.Damage} outside 0..{Config.MaxHealth}`
		end
		if a.Cooldown <= 0 then
			return `{id}.{label}[{i}] ({a.Name}): cooldown must be > 0`
		end
		local sum = 0
		for _, h in a.Hits do
			sum += h
		end
		if math.abs(sum - a.Damage) > 1e-6 then
			return `{id}.{label}[{i}] ({a.Name}): hits sum to {sum}, expected {a.Damage}`
		end
	end
	return nil
end

-- Returns nil when valid, otherwise a message. Run by tests and by the server at startup.
local function validate(s: Types.Streamer): string?
	return checkSet(s.Id, "base", s.Abilities) or checkSet(s.Id, "awakened", s.Awakened)
end

return validate
