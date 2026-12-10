--!strict
-- Joe's keys: the faced brass key (JoeKeyMesh) with a small pool, living faces, plus a one-shot sound helper.
-- Cosmetic only. Used by every Joe presentation script. Callers aim a key's pivot (-Z is the tip); the key then
-- rolls on its own shaft to keep its face to the camera.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local JoeKeyMesh = require(script.Parent:WaitForChild("JoeKeyMesh") :: ModuleScript) :: any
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

-- (lid drop, brow tilt in degrees, upper lip rise, lower lip drop, mouth width, mouth height), sculpt units
local FACES: { [string]: { number } } = {
	Neutral = { 0, 0, 0, 0, 0, 0 },
	Singing = { -0.02, -6, 0.03, 0.15, 0.7, 4 },
	Screaming = { -0.05, 14, 0.07, 0.27, 0.95, 7.5 },
	Angry = { -0.025, 24, 0.03, 0.05, 1, 1.4 },
	Sleeping = { 0.055, -8, 0, 0.015, 0.4, 0.6 },
	Demonic = { -0.06, 28, 0.06, 0.2, 1.1, 5 },
}

type Live = { Pose: { number }, Last: Vector3, Seed: number, Parts: { [string]: BasePart } }

local base: Model? = nil
local sculpted = false
local pieces: { any } = {}
local live: { [Model]: Live } = {}
local rng = Random.new()

task.spawn(function()
	local ok, built = pcall(JoeKeyMesh.Build)
	if not ok then
		warn("[JoeKeys] faced key unavailable, using the plain one:", built)
		return
	end
	local m = Instance.new("Model")
	m.Name = "JoeKey"
	m.WorldPivot = CFrame.identity
	for _, piece in built do
		piece.Part.Parent = m
	end
	pieces = built
	base = m
	sculpted = true
	for _, old in pool do
		old:Destroy() -- plain keys made while the faces were still being sculpted
	end
	table.clear(pool)
end)

local function track(m: Model)
	if not sculpted or not m:FindFirstChild("Body") then
		return
	end
	local parts: { [string]: BasePart } = {}
	for _, piece in pieces do
		parts[piece.Name] = m:FindFirstChild(piece.Name) :: BasePart
	end
	live[m] = {
		Pose = { 0, 0, 0, 0, 0, 0 },
		Last = m:GetPivot().Position,
		Seed = rng:NextNumber(0, 100),
		Parts = parts,
	}
end

-- Holds a key on one expression ("Neutral", "Singing", ...). nil lets it act on its own again.
function JoeKeys.Express(m: Model, face: string?)
	m:SetAttribute("Face", face)
end

local function animate(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	local moved: { BasePart } = {}
	local frames: { CFrame } = {}
	local unit = JoeKeyMesh.Unit
	for m, state in live do
		if not m.Parent then
			live[m] = nil
			continue
		end
		local pivot = m:GetPivot()
		local scale = m:GetScale()
		local speed = (pivot.Position - state.Last).Magnitude / math.max(dt, 1 / 240)
		state.Last = pivot.Position
		-- what face: told, else screaming in flight, else resting with a few notes now and then
		local name = m:GetAttribute("Face") :: string?
		if not name then
			if speed > 30 then
				name = "Screaming"
			elseif math.noise(now * 0.35, state.Seed) > 0.28 then
				name = if math.sin(now * 7 + state.Seed) > -0.2 then "Singing" else "Neutral"
			else
				name = "Neutral"
			end
		end
		local goal = FACES[name :: string] or FACES.Neutral
		local pose = state.Pose
		local ease = 1 - math.exp(-dt * 18)
		for i = 1, 6 do
			pose[i] += (goal[i] - pose[i]) * ease
		end
		-- roll on the shaft until the face (+Y) is toward the camera
		local toEye = pivot:PointToObjectSpace(eye)
		local roll = if math.abs(toEye.X) + math.abs(toEye.Y) > 0.01
			then math.atan2(-toEye.X, toEye.Y)
			else 0
		local still = math.clamp(1 - speed / 12, 0, 1)
		local turn = pivot
			* CFrame.new(0, math.sin(now * 2.1 + state.Seed) * 0.09 * still * scale, 0)
			* CFrame.Angles(0, 0, roll + math.sin(now * 1.3 + state.Seed) * 0.16 * still)

		local lid, brow, up, low, width, height =
			pose[1], pose[2], pose[3], pose[4], pose[5], pose[6]
		for _, piece in pieces do
			local face = state.Parts[piece.Name]
			local offset = piece.Offset * scale
			local extra = CFrame.identity
			local u = unit * scale
			if piece.Name == "LidL" or piece.Name == "LidR" then
				offset += Vector3.new(0, 0, -lid * u)
			elseif piece.Name == "BrowL" or piece.Name == "BrowR" then
				local side = if piece.Name == "BrowL" then 1 else -1
				extra = CFrame.Angles(0, math.rad(side * brow), 0)
			elseif piece.Name == "LipUpper" then
				offset += Vector3.new(0, 0, up * u)
			elseif piece.Name == "LipLower" then
				offset += Vector3.new(0, 0, -low * u)
			elseif piece.Name == "Mouth" then
				local open = height > 0.15
				face.Transparency = if open then 0 else 1
				if open then
					local size = piece.Part.Size * scale
					face.Size = Vector3.new(size.X * width, size.Y, size.Z * height)
					offset += Vector3.new(0, 0.012 * u, -(low - up) / 2 * u)
				end
			end
			table.insert(moved, face)
			table.insert(frames, turn * CFrame.new(offset) * extra)
		end
	end
	if #moved > 0 then
		Workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- deferred so it runs after every script has aimed its keys this frame
RunService.RenderStepped:Connect(function(dt)
	task.defer(animate, dt)
end)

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
			reused:SetAttribute("Face", nil)
			track(reused)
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
	track(model)
	return model
end

-- True once the faced mesh has been sculpted (it never is when the place disallows the mesh APIs).
function JoeKeys.Sculpted(): boolean
	return sculpted
end

-- A key that is never tracked: no living face, no per-frame cost. For the many scenery keys (Jupiter's wastelands).
-- Its parts stay Anchored; callers that need it to follow a moving body re-anchor and weld it themselves.
function JoeKeys.GetStatic(scale: number?, parent: Instance?): Model
	if not base then
		base = build()
	end
	local model = (base :: Model):Clone()
	model:ScaleTo(scale or 1)
	model.Parent = parent or Workspace
	return model
end

function JoeKeys.Release(m: Model?)
	if not m then
		return
	end
	live[m] = nil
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
