--!strict
-- DebrisPool: lightweight, purely cosmetic, client-local destruction effects.
--   * a pre-created pool of anchored Parts (no physics simulation: every rock is CFrame-animated along an analytic
--     tumbling arc; cracks are thin flat Parts that grow along the ground)
--   * one Heartbeat connection that exists only while something is active
--   * groups: every effect belongs to a Group with a hard cap (so one ability can never flood the scene);
--     Retire(group) lets everything finish and sink quickly, Clear(group) removes it at once
--   * small helpers shared by the CaseOh presentation scripts: distance scaling, reduced-shake/flash aware shake,
--     sounds from the CaseohAudio registry (empty Id = skip), pooled-count-limited dust bursts
-- Nothing here is gameplay: damage and hit detection stay on the server.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit = require(script.Parent:WaitForChild("SoundKit") :: ModuleScript) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local CaseohAudio = require(Shared.Cosmetics.CaseohAudio)
local ImpactFrame = require(script.Parent.ImpactFrame)

local player = Players.LocalPlayer

export type Group = { Live: number, Cap: number, Retiring: boolean }
type Rock = {
	Part: BasePart,
	Group: Group,
	T0: number,
	Dur: number,
	Start: Vector3,
	Delta: Vector3,
	Peak: number,
	Axis: Vector3,
	Spin: number,
	Rest: number,
	Size: number,
	Phase: number, -- 1 flight, 2 resting, 3 sinking
	PhaseT: number,
	Rot: CFrame,
}
type Crack = {
	Part: BasePart,
	Group: Group,
	T0: number,
	Origin: Vector3,
	Angle: number,
	Length: number,
	Speed: number,
	Width: number,
	Life: number,
	Fading: number?, -- fade start time
	Grown: boolean,
}

local POOL_SIZE = 96 -- pre-created parts
local HARD_CAP = 150 -- never more parts than this exist
local free: { BasePart } = {}
local total = 0
local rocks: { Rock } = {}
local cracks: { Crack } = {}
local conn: RBXScriptConnection? = nil

local folder = Instance.new("Folder")
folder.Name = "CaseohDebris"
folder.Parent = Workspace

local ROCK_COLORS = {
	Color3.fromRGB(96, 90, 84),
	Color3.fromRGB(78, 73, 70),
	Color3.fromRGB(112, 104, 94),
	Color3.fromRGB(64, 60, 58),
}

local function makePart(): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Slate
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	total += 1
	return p
end
for _ = 1, POOL_SIZE do
	table.insert(free, makePart())
end

local function acquire(): BasePart?
	local p = table.remove(free)
	if p then
		return p
	end
	if total < HARD_CAP then
		return makePart()
	end
	return nil
end

local function release(p: BasePart)
	p.Parent = nil
	p.Transparency = 0
	table.insert(free, p)
end

local DebrisPool = {}

function DebrisPool.NewGroup(cap: number): Group
	return { Live = 0, Cap = cap, Retiring = false }
end

-- ───────────── per-frame step ─────────────
local function step()
	local now = os.clock()
	local i = #rocks
	while i >= 1 do
		local r = rocks[i]
		local p = r.Part
		local done = false
		if not p.Parent then
			done = true -- destroyed from outside (e.g. the Folder was cleared)
		elseif r.Phase == 1 then
			local u = (now - r.T0) / r.Dur
			if u >= 1 then
				u = 1
				r.Phase = if r.Group.Retiring then 3 else 2
				r.PhaseT = now
			end
			-- ease-out horizontally: the rock loses momentum; parabola vertically
			local h = 1 - (1 - u) * (1 - u)
			local pos = r.Start + r.Delta * h + Vector3.new(0, r.Peak * 4 * u * (1 - u), 0)
			p.CFrame = CFrame.new(pos)
				* CFrame.fromAxisAngle(r.Axis, r.Spin * (1 - (1 - u) * (1 - u)))
				* r.Rot
		elseif r.Phase == 2 then
			if r.Group.Retiring or now - r.PhaseT >= r.Rest then
				r.Phase = 3
				r.PhaseT = now
			end
		else
			local k = (now - r.PhaseT) / (if r.Group.Retiring then 0.5 else 0.8)
			if k >= 1 then
				done = true
			else
				p.CFrame = p.CFrame - Vector3.new(0, r.Size * 0.04 * (1 + k), 0)
				p.Transparency = k * k
			end
		end
		if done then
			release(p)
			r.Group.Live -= 1
			table.remove(rocks, i)
		end
		i -= 1
	end

	i = #cracks
	while i >= 1 do
		local c = cracks[i]
		local p = c.Part
		local age = now - c.T0
		local done = not p.Parent
		if not done then
			if not c.Grown then
				local len = math.min(c.Length, c.Speed * age)
				if len >= c.Length then
					c.Grown = true
				end
				len = math.max(len, 0.2)
				p.Size = Vector3.new(c.Width, 0.1, len)
				p.CFrame = CFrame.new(c.Origin)
					* CFrame.Angles(0, c.Angle, 0)
					* CFrame.new(0, 0.06, -len / 2)
			end
			local growTime = c.Length / math.max(c.Speed, 0.01)
			if c.Group.Retiring and not c.Fading then
				c.Fading = now - 0.001
			elseif not c.Fading and age >= growTime + c.Life then
				c.Fading = now
			end
			local f = c.Fading
			if f then
				local k = (now - f) / (if c.Group.Retiring then 0.4 else 1.4)
				if k >= 1 then
					done = true
				else
					p.Transparency = k
				end
			end
		end
		if done then
			release(p)
			c.Group.Live -= 1
			table.remove(cracks, i)
		end
		i -= 1
	end

	if #rocks == 0 and #cracks == 0 and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function ensureConn()
	if not conn then
		conn = RunService.Heartbeat:Connect(step)
	end
end

-- ───────────── public effects ─────────────
export type RockOpts = {
	Start: Vector3, -- ground point the rock erupts from
	Delta: Vector3, -- horizontal travel to the landing point
	Peak: number, -- apex height above the straight line
	Dur: number,
	Size: number, -- longest edge
	Rest: number?, -- seconds on the ground before sinking
}

-- Launches one pooled rock on a tumbling arc. Returns false when the group/pool cap is reached.
function DebrisPool.Rock(group: Group, o: RockOpts): boolean
	if group.Live >= group.Cap then
		return false
	end
	local p = acquire()
	if not p then
		return false
	end
	local rng = Random.new()
	local s = o.Size
	p.Size = Vector3.new(s * (0.7 + rng:NextNumber() * 0.5), s * (0.55 + rng:NextNumber() * 0.5), s)
	p.Color = ROCK_COLORS[rng:NextInteger(1, #ROCK_COLORS)]
	p.Transparency = 0
	p.CFrame = CFrame.new(o.Start - Vector3.new(0, s * 0.5, 0))
	p.Parent = folder
	group.Live += 1
	local axis = Vector3.new(rng:NextNumber() - 0.5, rng:NextNumber() - 0.5, rng:NextNumber() - 0.5)
	table.insert(rocks, {
		Part = p,
		Group = group,
		T0 = os.clock(),
		Dur = o.Dur,
		Start = o.Start,
		Delta = o.Delta,
		Peak = o.Peak,
		Axis = if axis.Magnitude > 0.05 then axis.Unit else Vector3.yAxis,
		Spin = (3 + rng:NextNumber() * 6) * (if rng:NextNumber() < 0.5 then -1 else 1),
		Rest = o.Rest or 2.5,
		Size = s,
		Phase = 1,
		PhaseT = 0,
		Rot = CFrame.Angles(rng:NextNumber() * 3, rng:NextNumber() * 3, rng:NextNumber() * 3),
	})
	ensureConn()
	return true
end

export type CrackOpts = {
	Origin: Vector3, -- ground point at the centre
	Angle: number, -- yaw (radians); the crack grows along -Z of that yaw
	Length: number,
	Speed: number, -- studs/s growth (use the wave speed for fractures that follow the wave)
	Width: number,
	Life: number, -- seconds it stays after it finished growing
}

-- A dark ground crack that grows outward and fades. Pooled flat Part (this is the "decal" substitute: no textures needed).
function DebrisPool.Crack(group: Group, o: CrackOpts): boolean
	if group.Live >= group.Cap then
		return false
	end
	local p = acquire()
	if not p then
		return false
	end
	p.Material = Enum.Material.Slate
	p.Color = Color3.fromRGB(16, 14, 14)
	p.Transparency = 0
	p.Size = Vector3.new(o.Width, 0.1, 0.2)
	p.CFrame = CFrame.new(o.Origin) * CFrame.Angles(0, o.Angle, 0) * CFrame.new(0, 0.06, -0.1)
	p.Parent = folder
	group.Live += 1
	table.insert(cracks, {
		Part = p,
		Group = group,
		T0 = os.clock(),
		Origin = o.Origin,
		Angle = o.Angle,
		Length = o.Length,
		Speed = o.Speed,
		Width = o.Width,
		Life = o.Life,
		Fading = nil,
		Grown = false,
	})
	ensureConn()
	return true
end

-- Flat dark crater disc that grows then fades (not pooled: a handful per ability, tweened, Debris-cleaned).
function DebrisPool.Disc(
	pos: Vector3,
	radius: number,
	growTime: number,
	life: number,
	color: Color3?
)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Slate
	p.Color = color or Color3.fromRGB(38, 34, 32)
	p.Size = Vector3.new(0.12, 1, 1)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = folder
	TweenService
		:Create(p, TweenInfo.new(growTime, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.12, radius * 2, radius * 2),
		})
		:Play()
	task.delay(growTime + life, function()
		if p.Parent then
			TweenService:Create(p, TweenInfo.new(1.2), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(p, growTime + life + 1.4)
	return p
end

-- Lets everything in the group finish quickly (rocks land and sink, cracks fade).
function DebrisPool.Retire(group: Group)
	group.Retiring = true
end

-- Removes everything in the group at once.
function DebrisPool.Clear(group: Group)
	group.Retiring = true
	for i = #rocks, 1, -1 do
		local r = rocks[i]
		if r.Group == group then
			release(r.Part)
			group.Live -= 1
			table.remove(rocks, i)
		end
	end
	for i = #cracks, 1, -1 do
		local c = cracks[i]
		if c.Group == group then
			release(c.Part)
			group.Live -= 1
			table.remove(cracks, i)
		end
	end
end

-- ───────────── shared presentation helpers ─────────────
local function reduced(attr: string, cfgValue: boolean): boolean
	return cfgValue or player:GetAttribute(attr) == true
end

function DebrisPool.ReducedShake(): boolean
	return reduced("ReducedShake", Config.CaseOh.ReducedShake)
end

function DebrisPool.ReducedFlashing(): boolean
	return reduced("ReducedFlashing", Config.CaseOh.ReducedFlashing)
end

-- Distance from the viewer's camera (what the player actually sees) to a point.
function DebrisPool.ViewerDistance(pos: Vector3): number
	local cam = Workspace.CurrentCamera
	return if cam then (cam.CFrame.Position - pos).Magnitude else 0
end

-- 1 near the viewer, falling to `minFactor` by `far` studs (rock/dust counts shrink with distance).
function DebrisPool.ViewerFactor(pos: Vector3, near: number, far: number, minFactor: number): number
	local d = DebrisPool.ViewerDistance(pos)
	if d <= near then
		return 1
	end
	local k = math.clamp((d - near) / math.max(far - near, 1), 0, 1)
	return 1 - k * (1 - minFactor)
end

-- Camera shake scaled by distance to `pos` (nothing beyond maxDist), reduced to 25% with reduced shake.
function DebrisPool.ShakeAt(pos: Vector3, magnitude: number, maxDist: number)
	local d = DebrisPool.ViewerDistance(pos)
	if d >= maxDist then
		return
	end
	local m = magnitude * (1 - d / maxDist) ^ 1.3
	if DebrisPool.ReducedShake() then
		m *= 0.25
	end
	if m > 0.05 then
		ImpactFrame.Shake(m)
	end
end

-- Plays a CaseohAudio registry entry at a world position or on an instance. Returns the Sound (for loops) or nil.
function DebrisPool.Sound(
	name: string,
	where: Vector3 | Instance,
	volumeMul: number?,
	pitchMul: number?,
	life: number?
): Sound?
	local entry = (CaseohAudio :: any)[name]
	if type(entry) ~= "table" or entry.Id == "" then
		return nil
	end
	local parent: Instance
	local holder: Attachment? = nil
	if typeof(where) == "Vector3" then
		holder = Instance.new("Attachment")
		holder.WorldPosition = where
		holder.Parent = Workspace.Terrain
		parent = holder
	else
		parent = where
	end
	local s = Instance.new("Sound")
	s.SoundId = entry.Id
	s.Volume = entry.Volume * (volumeMul or 1)
	s.PlaybackSpeed = entry.Pitch * (pitchMul or 1)
	s.RollOffMaxDistance = 160
	s.RollOffMinDistance = 20
	s.Parent = parent
	SoundKit.Apply(s, "caseoh", SoundKit.KeyOf("caseoh", entry), volumeMul)
	s:Play()
	local l = life or 4
	Debris:AddItem(s, l)
	if holder then
		Debris:AddItem(holder, l)
	end
	return s
end

-- One-shot dust burst (a transparent Part with a ParticleEmitter). At most MAX_DUST alive at once.
local MAX_DUST = 24
local dustAlive = 0
function DebrisPool.Dust(pos: Vector3, scale: number, count: number?, color: Color3?)
	if dustAlive >= MAX_DUST then
		return
	end
	dustAlive += 1
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = pos
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color or Color3.fromRGB(150, 138, 122))
	e.Lifetime = NumberRange.new(1.2, 2.6)
	e.Speed = NumberRange.new(8 * scale, 20 * scale)
	e.SpreadAngle = Vector2.new(70, 70)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, 3, 0)
	e.Drag = 2
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.5 * scale),
		NumberSequenceKeypoint.new(1, 7 * scale),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Enabled = false
	e.Parent = p
	p.Parent = folder
	e:Emit(count or math.floor(14 * scale))
	task.delay(3.2, function()
		dustAlive -= 1
		p:Destroy()
	end)
end

return DebrisPool
