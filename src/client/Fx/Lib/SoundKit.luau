--!strict
-- The one place game sounds are played from. Clips are slices of four uploaded sheets (shared/Audio/SoundBank);
-- while a sheet has no asset id the clip's built-in stand-in plays instead. Local presentation only.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bank = require(Shared:WaitForChild("Audio"):WaitForChild("SoundBank") :: ModuleScript) :: any
local AssetIds =
	require(Shared:WaitForChild("Cosmetics"):WaitForChild("AssetIds") :: ModuleScript) :: any

local SoundKit = {}

local rng = Random.new()
local lastTake: { [string]: number } = {}
local live: { [string]: number } = {}
local recent: { [Instance]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any

local function child(parent: Instance, name: string): SoundGroup
	local found = parent:FindFirstChild(name)
	if found and found:IsA("SoundGroup") then
		return found
	end
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Parent = parent
	return g
end

-- Master > SFX > (Combat, Abilities, Movement, Cinematics, Environment), Master > UI. Settings sets the volumes.
function SoundKit.Group(name: string): SoundGroup
	local master = child(SoundService, "Master")
	if name == "Master" then
		return master
	elseif name == "UI" or name == "SFX" or name == "Music" or name == "Voice" then
		return child(master, name)
	end
	return child(child(master, "SFX"), name)
end

local function takeFor(name: string, count: number): number
	if count < 2 then
		return 1
	end
	local pick = rng:NextInteger(1, count - 1)
	if pick >= (lastTake[name] or 0) then
		pick += 1 -- never the same variation twice in a row
	end
	lastTake[name] = pick
	return pick
end

-- Point `sound` at the uploaded slice for `name`. False (sound untouched) while its sheet is not uploaded.
local function use(sound: Sound, name: string, volume: number, pitch: number): boolean
	local clip = Bank.Clips[name]
	local id = clip and AssetIds.SoundSheets[clip.Sheet]
	if not id or id == "" then
		return false
	end
	local region = clip.Regions[takeFor(name, #clip.Regions)]
	local range = NumberRange.new(region[1], region[2])
	sound.SoundId = id
	sound.PlaybackRegionsEnabled = true
	sound.PlaybackRegion = range
	sound.LoopRegion = range
	sound.Volume = clip.Volume * volume * rng:NextNumber(0.92, 1.06)
	sound.PlaybackSpeed = pitch * rng:NextNumber(0.96, 1.04)
	sound.SoundGroup = SoundKit.Group(clip.Group)
	return true
end

-- For scripts with their own character registry: `key` is the registry key (or, for Speed, the built-in file name).
-- Keeps the caller's relative loudness and ignores the pitch that was only there to disguise the stand-in.
function SoundKit.Apply(sound: Sound, namespace: string, key: string, volume: number?)
	local base = string.match(key, "([%w_]+)%.%w+$") or key
	local name = Bank.Map[namespace] and Bank.Map[namespace][base]
	if name then
		use(sound, name, math.clamp(volume or 1, 0, 1.4), 1)
	end
end

local registries: { [string]: string } =
	{ caseoh = "CaseohAudio", kai = "KaiAudio", cuffem = "CuffemAudio", joe = "JoeAudio" }
local keys: { [string]: { [any]: string } } = {}

-- The registry key an entry table was stored under.
function SoundKit.KeyOf(namespace: string, entry: any): string
	local byEntry = keys[namespace]
	if not byEntry then
		byEntry = {}
		local module = Shared.Cosmetics:FindFirstChild(registries[namespace])
		for key, value in require(module :: ModuleScript) :: any do
			byEntry[value] = key
		end
		keys[namespace] = byEntry
	end
	return byEntry[entry] or ""
end

-- Play a clip at a part/attachment, a world position, or flat (nil).
function SoundKit.Play(
	name: string,
	where: (Instance | Vector3)?,
	volume: number?,
	pitch: number?
): Sound?
	local clip = Bank.Clips[name]
	if not clip or (live[name] or 0) >= clip.Max then
		return nil
	end
	local parent: Instance = SoundService
	local holder: Attachment? = nil
	if typeof(where) == "Vector3" then
		holder = Instance.new("Attachment")
		holder.WorldPosition = where
		holder.Parent = Workspace.Terrain
		parent = holder :: Attachment
	elseif typeof(where) == "Instance" then
		parent = where
	end
	-- two events for the same thing in the same instant play once
	local seen = recent[parent] or {}
	recent[parent] = seen
	local now = os.clock()
	if now - (seen[name] or 0) < 0.03 then
		return nil
	end
	seen[name] = now

	local sound = Instance.new("Sound")
	sound.Name = "sb_" .. name
	if not use(sound, name, volume or 1, pitch or 1) then
		if not clip.Fallback then
			if holder then
				holder:Destroy()
			end
			return nil
		end
		sound.SoundId = clip.Fallback
		sound.Volume = clip.Volume * (volume or 1)
		sound.PlaybackSpeed = clip.FallbackPitch * (pitch or 1) * rng:NextNumber(0.96, 1.04)
		sound.SoundGroup = SoundKit.Group(clip.Group)
	end
	sound.Looped = clip.Loop
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = if clip.Group == "Cinematics" then 40 else 14
	sound.RollOffMaxDistance = if clip.Group == "Cinematics" then 300 else 130
	sound.Parent = parent
	sound:Play()

	live[name] = (live[name] or 0) + 1
	sound.Destroying:Once(function()
		live[name] -= 1
		if holder then
			task.defer(holder.Destroy, holder)
		end
	end)
	if not clip.Loop then
		Debris:AddItem(sound, 5)
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	return sound
end

return SoundKit
