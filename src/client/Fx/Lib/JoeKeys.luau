--!strict
-- Original supernatural key model (anchored, massless, non-colliding parts) with a small pool, plus a one-shot
-- sound helper. Cosmetic only. Used by every Joe presentation script.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local SoundKit = require(script.Parent:WaitForChild("SoundKit") :: ModuleScript) :: any

local Audio = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Cosmetics"):WaitForChild("JoeAudio")
)

local GOLD = Color3.fromRGB(150, 122, 62)
local STEEL = Color3.fromRGB(125, 128, 140)
local RED = Color3.fromRGB(190, 20, 30)

local JoeKeys = {}

local pool: { Model } = {}
local MAX_POOL = 80

local function part(model: Model, size: Vector3, cf: CFrame, color: Color3, neon: boolean?): Part
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.Metal
	p.Reflectance = if neon then 0 else 0.15
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Parent = model
	return p
end

-- The key points along -Z (its pivot's look vector); about 2.2 studs long at scale 1.
local function build(): Model
	local m = Instance.new("Model")
	m.Name = "JoeKey"
	local root = part(m, Vector3.new(0.18, 0.18, 1.5), CFrame.new(0, 0, -0.1), GOLD)
	m.PrimaryPart = root
	m.WorldPivot = CFrame.identity
	-- bow: a diamond ring with a red eye
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		part(
			m,
			Vector3.new(0.14, 0.14, 0.52),
			CFrame.new(math.cos(a) * 0.26, math.sin(a) * 0.26, 0.95)
				* CFrame.Angles(0, 0, a)
				* CFrame.Angles(math.rad(90), 0, 0),
			STEEL
		)
	end
	part(m, Vector3.new(0.16, 0.16, 0.16), CFrame.new(0, 0, 0.95), RED, true)
	part(m, Vector3.new(0.3, 0.3, 0.1), CFrame.new(0, 0, 0.55), STEEL)
	-- teeth
	part(m, Vector3.new(0.12, 0.45, 0.16), CFrame.new(0, -0.28, -0.75), GOLD)
	part(m, Vector3.new(0.12, 0.3, 0.14), CFrame.new(0, -0.2, -0.5), GOLD)
	-- engraving glow
	part(m, Vector3.new(0.2, 0.05, 0.8), CFrame.new(0, 0, -0.1), RED, true)
	root.CFrame = CFrame.new(0, 0, -0.1)
	m.PrimaryPart = nil -- pivot stays at the model origin
	return m
end

local base: Model? = nil

function JoeKeys.Get(scale: number?, parent: Instance?): Model
	local into = parent or Workspace
	-- A pooled key may have been destroyed with the folder that held it (its Parent is then locked): drop those.
	local m = table.remove(pool)
	while m do
		local reused = m :: Model
		if pcall(function()
			reused.Parent = into
		end) then
			reused:ScaleTo(scale or 1)
			return reused
		end
		m = table.remove(pool)
	end
	if not base then
		base = build()
	end
	local model = (base :: Model):Clone()
	model:ScaleTo(scale or 1)
	model.Parent = into
	return model
end

function JoeKeys.Release(m: Model?)
	if not m then
		return
	end
	if #pool < MAX_POOL and pcall(function()
		m.Parent = nil
	end) then
		table.insert(pool, m)
	else
		m:Destroy()
	end
end

-- Plays a registry entry at a world position (or flat when nil). Silent entries are skipped.
function JoeKeys.Sound(name: string, at: Vector3?, volumeScale: number?)
	local e = (Audio :: any)[name]
	if not e or e.Id == "" then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = e.Id
	s.Volume = e.Volume * (volumeScale or 1)
	s.PlaybackSpeed = e.Pitch
	s.RollOffMaxDistance = 160
	if at then
		local a = Instance.new("Attachment")
		a.WorldPosition = at
		a.Parent = Workspace.Terrain
		s.Parent = a
		Debris:AddItem(a, 4)
	else
		s.Parent = SoundService
		Debris:AddItem(s, 4)
	end
	SoundKit.Apply(s, "joe", name, volumeScale)
	s:Play()
end

return JoeKeys
