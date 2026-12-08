--!strict
-- CaseOh HEAVYWEIGHT passive visuals (cosmetic only). Reads the model attribute PassiveTier (0..3) that the server
-- publishes from health. One shared RenderStepped drives footsteps for every CaseOh model near the camera.
--   tier0 ordinary footstep | tier1 heavier step + small dust | tier2 bigger steps/dust + local power feedback
--   tier3 very heavy steps, occasional temporary cracks (12 pooled), faint smoky red-brown ring under him.
-- The tier 2 "heavier walking posture" is intentionally NOT implemented (no safe client-side torso lean without
-- fighting the Animator/Motor6D owners); see report.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local Audio = require(Shared.Cosmetics.CaseohAudio)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("caseoh")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local STREAMER = "caseoh"
local player = Players.LocalPlayer
local RANGE = 70
local RANGE_SQ = RANGE * RANGE
local MAX_CRACKS = 12
local CRACK_LIFE = 3

-- Stride (studs between footfalls) grows with tier; per-tier sound and dust settings.
local STRIDE = { 4.4, 4.8, 5.2, 5.8 }
local STEP_VOL = { 0.6, 0.8, 1.0, 1.3 }
local STEP_PITCH = { 1, 0.95, 0.85, 0.7 }
local DUST_COUNT = { 0, 3, 6, 9 }
local DUST_SIZE = { 0, 2.2, 3.4, 4.6 }

type State = {
	Model: Model,
	Root: BasePart,
	Hum: Humanoid,
	Tier: number,
	Accum: number,
	Steps: number,
	Side: number,
	SoundA: Sound?,
	SoundB: Sound?,
	Emitter: ParticleEmitter?,
	Attach: Attachment?,
	Disc: Part?,
	Conns: { RBXScriptConnection },
}

local tracked: { [Model]: State } = {}

local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end

-- ───────────── crack pool (max 12 live, reused) ─────────────
local crackFolder = Instance.new("Folder")
crackFolder.Name = "CaseohPassiveFx"
crackFolder.Parent = Workspace

type Crack = { Parts: { Part }, Tweens: { Tween }, Token: number }
local crackPool: { Crack } = {}
local crackNext = 1

local function makeCrack(): Crack
	local parts: { Part } = {}
	for _ = 1, 3 do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Slate
		p.Color = Color3.fromRGB(28, 24, 22)
		p.Size = Vector3.new(0.25, 0.05, 2.5)
		p.Transparency = 1
		p.Parent = crackFolder
		table.insert(parts, p)
	end
	return { Parts = parts, Tweens = {}, Token = 0 }
end

local function spawnCrack(pos: Vector3)
	local c = crackPool[crackNext]
	if not c then
		c = makeCrack()
		crackPool[crackNext] = c
	end
	crackNext = crackNext % MAX_CRACKS + 1
	for _, t in c.Tweens do
		t:Cancel()
	end
	table.clear(c.Tweens)
	local base = math.random() * math.pi
	for i, p in c.Parts do
		local a = base + (i - 1) * (math.pi * 2 / 3) + (math.random() - 0.5) * 0.5
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local len = 1.8 + math.random() * 1.8
		p.Size = Vector3.new(0.25, 0.05, len)
		p.CFrame = CFrame.lookAt(pos + Vector3.new(0, 0.08, 0) + dir * (len * 0.5), pos + dir * 5)
		p.Transparency = 0.1
		local tw = TweenService:Create(
			p,
			TweenInfo.new(
				CRACK_LIFE * 0.4,
				Enum.EasingStyle.Linear,
				Enum.EasingDirection.In,
				0,
				false,
				CRACK_LIFE * 0.6
			),
			{ Transparency = 1 }
		)
		table.insert(c.Tweens, tw)
		tw:Play()
	end
end

-- ───────────── per-model setup / teardown ─────────────
local function floorPos(s: State): Vector3
	return s.Root.Position - Vector3.new(0, s.Hum.HipHeight + s.Root.Size.Y * 0.5, 0)
end

local function makeSound(parent: Instance): Sound
	local snd = Instance.new("Sound")
	snd.Name = "CaseohStep"
	snd.RollOffMaxDistance = 90
	snd.Parent = parent
	return snd
end

local function setDust(s: State, on: boolean)
	if on and not s.Emitter then
		local a = Instance.new("Attachment")
		a.Name = "CaseohFeet"
		a.Position = Vector3.new(0, -(s.Hum.HipHeight + s.Root.Size.Y * 0.5) + 0.2, 0)
		a.Parent = s.Root
		local e = Instance.new("ParticleEmitter")
		e.Name = "CaseohDust"
		e.Enabled = false
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(170, 158, 142))
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(3, 7)
		e.SpreadAngle = Vector2.new(180, 20)
		e.Rate = 0
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.2),
			NumberSequenceKeypoint.new(1, 3.2),
		})
		e.LockedToPart = false
		e.Parent = a
		s.Attach = a
		s.Emitter = e
	elseif not on and s.Emitter then
		s.Emitter:Destroy()
		s.Emitter = nil
		if s.Attach then
			s.Attach:Destroy()
			s.Attach = nil
		end
	end
end

local function setDisc(s: State, on: boolean)
	if on and not s.Disc then
		local d = Instance.new("Part")
		d.Name = "CaseohHeavyGlow"
		d.Shape = Enum.PartType.Cylinder
		d.Anchored = true
		d.CanCollide = false
		d.CanQuery = false
		d.CanTouch = false
		d.CastShadow = false
		d.Material = Enum.Material.Neon
		d.Color = Color3.fromRGB(150, 56, 32)
		d.Size = Vector3.new(0.1, 8, 8)
		d.Transparency = 1
		d.Parent = crackFolder
		s.Disc = d
	elseif not on and s.Disc then
		s.Disc:Destroy()
		s.Disc = nil
	end
end

local function applyTier(s: State)
	local raw = s.Model:GetAttribute("PassiveTier")
	local tier = if type(raw) == "number" then math.clamp(math.floor(raw), 0, 3) else 0
	if s.Model:GetAttribute("StreamerId") ~= STREAMER or s.Model:GetAttribute("Alive") == false then
		tier = -1
	end
	s.Tier = tier
	setDust(s, tier >= 1)
	setDisc(s, tier >= 3)
	if tier < 3 then
		s.Steps = 0
	end
end

local function untrack(model: Model)
	local s = tracked[model]
	if not s then
		return
	end
	tracked[model] = nil
	for _, c in s.Conns do
		c:Disconnect()
	end
	setDust(s, false)
	setDisc(s, false)
	if s.SoundA then
		s.SoundA:Destroy()
	end
	if s.SoundB then
		s.SoundB:Destroy()
	end
end

local function track(model: Instance)
	if not model:IsA("Model") or tracked[model] then
		return
	end
	if model:GetAttribute("StreamerId") ~= STREAMER then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not hum then
		return
	end
	local s: State = {
		Model = model,
		Root = root,
		Hum = hum,
		Tier = 0,
		Accum = 0,
		Steps = 0,
		Side = 1,
		SoundA = nil,
		SoundB = nil,
		Emitter = nil,
		Attach = nil,
		Disc = nil,
		Conns = {},
	}
	tracked[model] = s
	s.SoundA = makeSound(root)
	s.SoundB = makeSound(root)
	local function refresh()
		if tracked[model] ~= s then
			return
		end
		if model:GetAttribute("StreamerId") ~= STREAMER then
			untrack(model)
			return
		end
		applyTier(s)
	end
	table.insert(s.Conns, model:GetAttributeChangedSignal("PassiveTier"):Connect(refresh))
	table.insert(s.Conns, model:GetAttributeChangedSignal("StreamerId"):Connect(refresh))
	table.insert(s.Conns, model:GetAttributeChangedSignal("Alive"):Connect(refresh))
	table.insert(
		s.Conns,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				untrack(model)
			end
		end)
	)
	table.insert(s.Conns, hum.Died:Connect(refresh))
	applyTier(s)
end

local function consider(inst: Instance)
	track(inst)
	if inst:IsA("Model") then
		-- StreamerId may be assigned after the tag appears
		inst:GetAttributeChangedSignal("StreamerId"):Connect(function()
			track(inst)
		end)
	end
end

CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(consider)
for _, m in CollectionService:GetTagged("CombatEntity") do
	consider(m)
end

-- ───────────── footsteps (single shared loop) ─────────────
local function step(s: State)
	local tier = s.Tier
	local idx = tier + 1
	s.Side = -s.Side
	s.Steps += 1
	local snd = if s.Side > 0 then s.SoundA else s.SoundB
	local entry = if tier >= 1 then Audio.FootstepHeavy else Audio.Footstep
	if snd and entry.Id ~= "" then
		snd.SoundId = entry.Id
		snd.Volume = entry.Volume * STEP_VOL[idx]
		snd.PlaybackSpeed = entry.Pitch * STEP_PITCH[idx] * (0.95 + math.random() * 0.1)
		snd.TimePosition = 0
		SoundKit.Apply(snd, "caseoh", if tier >= 1 then "FootstepHeavy" else "Footstep")
		snd:Play()
	end
	local e = s.Emitter
	if e and tier >= 1 then
		local att = s.Attach
		if att then
			att.Position =
				Vector3.new(s.Side * 1.0, -(s.Hum.HipHeight + s.Root.Size.Y * 0.5) + 0.2, 0)
		end
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, DUST_SIZE[idx] * 0.4),
			NumberSequenceKeypoint.new(1, DUST_SIZE[idx]),
		})
		e:Emit(DUST_COUNT[idx])
	end
	if tier >= 3 and s.Steps % 4 == 0 then
		spawnCrack(floorPos(s))
	end
end

RunService.RenderStepped:Connect(function(dt)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local camPos = cam.CFrame.Position
	local now = os.clock()
	for _, s in tracked do
		local root = s.Root
		if s.Tier < 0 or not root.Parent then
			continue
		end
		local d = root.Position - camPos
		if d.X * d.X + d.Y * d.Y + d.Z * d.Z > RANGE_SQ then
			s.Accum = 0
			if s.Disc then
				s.Disc.Transparency = 1
			end
			continue
		end
		local vel = root.AssemblyLinearVelocity
		local speed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
		local grounded = s.Hum.FloorMaterial ~= Enum.Material.Air
		if grounded and speed > 2 and s.Hum.Health > 0 then
			s.Accum += speed * dt
			if s.Accum >= STRIDE[s.Tier + 1] then
				s.Accum = 0
				step(s)
			end
		else
			s.Accum = math.min(s.Accum, STRIDE[s.Tier + 1] * 0.5)
		end
		local disc = s.Disc
		if disc then
			local g = floorPos(s)
			disc.CFrame = CFrame.new(g.X, g.Y + 0.12, g.Z) * CFrame.Angles(0, 0, math.pi / 2)
			disc.Transparency = 0.86 + 0.05 * math.sin(now * 2.2)
		end
	end
end)

-- ───────────── local CaseOh power feedback (tier 2+, own heavy attacks only) ─────────────
local HEAVY = { M1_4 = true, Uppercut = true, Downslam = true }
Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind ~= "Hit" then
		return
	end
	local _victim, hitKind, _pos, _dir, strength, attacker = ...
	if typeof(attacker) ~= "Instance" or attacker ~= player.Character then
		return
	end
	if attacker:GetAttribute("StreamerId") ~= STREAMER then
		return
	end
	local raw = attacker:GetAttribute("PassiveTier")
	local tier = if type(raw) == "number" then raw else 0
	if tier < 2 then
		return
	end
	local heavy = (type(hitKind) == "string" and HEAVY[hitKind] == true)
		or (type(strength) == "number" and strength >= 1)
	if not heavy then
		return
	end
	local mag = 0.8 + 0.5 * (tier - 2)
	if reducedShake() then
		mag *= 0.25
	end
	ImpactFrame.Shake(mag)
end)
