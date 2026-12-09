--!strict
-- I GOT A GUN! client presentation (cosmetic only; the server decides aim lock, hitbox and damage).
-- Events (Remotes.Fx "Ability", model, "i_got_a_gun", stage, ...):
--   Reveal(seconds) Charge(seconds, lockAfter, aim) Lock(aim) Peak(seconds) Barrage(seconds, big) Reload(seconds) Burst(origin, aim, seed, big) Finale(origin, radius) End(cancelled)
-- The weapon is a handful of client-side parts welded to the right hand for every viewer, removed on End,
-- death, character change or a safety timeout. Camera: only the caster's FieldOfView narrows (restored on End).
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local SoundKit =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Config = require(Shared.Combat.Config)
local Audio = require(Shared.Cosmetics.CaseohAudio)
local GunParts = require(script.Parent.Lib.MinigunModel)
local HitFx = require(script.Parent.Lib.HitFx)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
local MinigunFx = require(script.Parent.Lib.MinigunFx)
ImpactFrame = ImpactFrame.For("caseoh")
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local ID = "i_got_a_gun"
local player = Players.LocalPlayer
local cfg = Config.CaseOh.Gun

local FLASH = Color3.fromRGB(255, 196, 90)
local FLASH_HOT = Color3.fromRGB(255, 240, 200)
local GOLD = Color3.fromRGB(255, 215, 80)
local BRASS = Color3.fromRGB(235, 180, 70)
local COPPER = Color3.fromRGB(200, 110, 60)
local SMOKE = Color3.fromRGB(150, 145, 140)
-- The gun is carried by the body, not by a moving hand: HOLD is its place in HumanoidRootPart space (right hip,
-- barrel forward) and both arms reach to its grips with IK.
local SCALE = 1.5 -- the model is built this much larger than its part list: a huge gun
local HOLD = CFrame.new(0.8, -0.6, -2.4)
local RIGHT_GRIP = Vector3.new(0, -0.1, 1.97) * SCALE -- spade grip at the back
local LEFT_GRIP = Vector3.new(-0.68, 0.35, 0.9) * SCALE -- side foregrip
local MUZZLE = Vector3.new(0, 0, -4.05) * SCALE
local EJECT = Vector3.new(0.5, 0.15, 0.2) * SCALE
-- Pull-out path, authored in Blender: { fraction of Config Reveal, x, y, z, qx, qy, qz, qw } in root space.
local DRAW = require(Shared.Animation.CaseohGunDraw).Gun
local function drawCFrame(k: { number }): CFrame
	return CFrame.new(k[2], k[3], k[4], k[5], k[6], k[7], k[8])
end

-- ───────────── helpers ─────────────
local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end
local function myRoot(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function distanceTo(pos: Vector3): number
	local r = myRoot()
	return if r then (r.Position - pos).Magnitude else math.huge
end
-- Camera shake scaled by distance (none beyond ~80 studs) and by the reduced-shake option.
local function shake(pos: Vector3, mag: number)
	local d = distanceTo(pos)
	if d > 80 then
		return
	end
	ImpactFrame.Shake(mag * (1 - d / 80) * (if reducedShake() then 0.25 else 1))
end

local function playSound(
	name: string,
	parent: Instance,
	vol: number?,
	pitch: number?,
	looped: boolean?
): Sound?
	local e = (Audio :: any)[name]
	if not e or e.Id == "" then
		return nil
	end
	local s = Instance.new("Sound")
	s.SoundId = e.Id
	s.Volume = e.Volume * (vol or 1)
	s.PlaybackSpeed = e.Pitch * (pitch or 1)
	s.RollOffMaxDistance = 160
	s.Looped = looped == true
	s.Parent = parent
	SoundKit.Apply(s, "caseoh", name, vol)
	s:Play()
	if not looped then
		Debris:AddItem(s, 4)
	end
	return s
end

local function effectPart(pos: Vector3, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = size
	p.Position = pos
	p.Parent = Workspace
	return p
end

-- ───────────── animation (same pattern as Presentation, tolerant of missing clips) ─────────────
local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any
local function getTrack(model: Model, name: string): AnimationTrack?
	local full = Clips.ForStreamer("caseoh", name)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local perModel = cache[model]
	if not perModel then
		perModel = {}
		cache[model] = perModel
	end
	local track = perModel[full]
	if track then
		return track
	end
	local animId = Clips.GetId(full)
	local def = Clips.Defs[full]
	if not animId or not def then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = animId
	track = animator:LoadAnimation(anim)
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	perModel[full] = track
	return track
end
local function play(model: Model, name: string)
	local t = getTrack(model, name)
	if t then
		t:Play(0.08, 1, 1)
	end
end
local function stop(model: Model, name: string)
	local perModel = cache[model]
	local t = perModel and perModel[Clips.ForStreamer("caseoh", name)]
	if t then
		t:Stop(0.15)
	end
end
local CLIPS = { "GunReveal", "GunCharge", "GunFire", "GunLower" }

-- ───────────── per-caster run state ─────────────
type Run = {
	Model: Model,
	Weapon: Model?,
	Handle: BasePart?,
	Weld: Weld?,
	Spin: Weld?,
	SpinBase: CFrame?,
	SpinConn: RBXScriptConnection?,
	Light: PointLight?,
	Muzzle: Attachment?,
	Charge: Sound?,
	Loop: Sound?,
	Conn: RBXScriptConnection?,
	Died: RBXScriptConnection?,
	Objects: { Instance },
	Alive: number, -- live converging effect parts (bounded)
	ChargeStart: number,
	ChargeLen: number,
	Locked: boolean,
	BaseFov: number,
	Fov: boolean,
}
local runs: { [Model]: Run } = {}

local function restoreFov(run: Run)
	if run.Fov then
		run.Fov = false
		local cam = Workspace.CurrentCamera
		if cam and cam.CameraType ~= Enum.CameraType.Scriptable then
			TweenService:Create(cam, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
				FieldOfView = run.BaseFov,
			}):Play()
		end
	end
end

local RECOIL = 0.3 -- caster's camera jitter in studs while firing; also the ceiling for any other shake then

local function recoilCap(model: Model, on: boolean)
	if model == player.Character then
		player:SetAttribute("ShakeCap", if on then RECOIL else nil)
	end
end

local function cleanup(model: Model, fade: boolean?)
	local run = runs[model]
	if not run then
		return
	end
	runs[model] = nil
	MinigunFx.Stop(model)
	recoilCap(model, false)
	if run.Conn then
		run.Conn:Disconnect()
	end
	if run.SpinConn then
		run.SpinConn:Disconnect()
	end
	if run.Died then
		run.Died:Disconnect()
	end
	restoreFov(run)
	if run.Charge then
		run.Charge:Destroy()
	end
	for _, c in CLIPS do
		stop(model, c)
	end
	local weapon = run.Weapon
	if weapon then
		if fade then
			for _, d in weapon:GetDescendants() do
				if d:IsA("BasePart") then
					TweenService:Create(d, TweenInfo.new(0.25), { Transparency = 1 }):Play()
				end
			end
			Debris:AddItem(weapon, 0.3)
		else
			weapon:Destroy()
		end
	end
	for _, o in run.Objects do
		o:Destroy()
	end
end

local function weldPart(parent: Model, handle: BasePart, p: BasePart, offset: CFrame)
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.CFrame = handle.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = p
	w.Parent = p
	p.Parent = parent
end

local function newPart(
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- Muzzle blast layers (built-in textures only): a very short bright core, fast sparks, then slower smoke.
local function muzzleEmitters(muzzle: Attachment)
	local function emitter(name: string, texture: string, props: { [string]: any })
		local e = Instance.new("ParticleEmitter")
		e.Name = name
		e.Texture = "rbxasset://textures/particles/" .. texture
		e.Enabled = false
		e.Rotation = NumberRange.new(0, 360)
		for key, value in props do
			(e :: any)[key] = value
		end
		e.Parent = muzzle
	end
	local function curve(a: number, b: number): NumberSequence
		return NumberSequence.new(a, b)
	end
	emitter("Core", "explosion01_core_main.dds", {
		Color = ColorSequence.new(FLASH_HOT, FLASH),
		LightEmission = 1,
		Brightness = 3,
		Lifetime = NumberRange.new(0.04, 0.07),
		Speed = NumberRange.new(2, 6),
		Size = curve(1.6, 0.4),
		LockedToPart = true,
	})
	emitter("Sparks", "fire_sparks_main.dds", {
		Color = ColorSequence.new(FLASH),
		LightEmission = 1,
		Brightness = 4,
		Lifetime = NumberRange.new(0.08, 0.2),
		Speed = NumberRange.new(18, 38),
		SpreadAngle = Vector2.new(22, 22),
		EmissionDirection = Enum.NormalId.Front,
		Drag = 6,
		Size = curve(0.6, 0),
	})
	emitter("Smoke", "smoke_main.dds", {
		Color = ColorSequence.new(SMOKE),
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(30, 30),
		EmissionDirection = Enum.NormalId.Front,
		Acceleration = Vector3.new(0, 3, 0),
		Drag = 3,
		Size = curve(0.6, 2.4),
		Transparency = curve(0.7, 1),
	})
end

local function emit(run: Run, name: string, count: number)
	local e = run.Muzzle and run.Muzzle:FindFirstChild(name)
	if e and e:IsA("ParticleEmitter") then
		e:Emit(count)
	end
end

-- Six-barrel minigun built from the same part list as the Blender mesh (assets/blender/caseoh_minigun.py).
local function buildWeapon(run: Run, root: BasePart)
	local weapon = Instance.new("Model")
	weapon.Name = "CaseohGun"
	local function anchorPart(name: string, offset: CFrame, from: BasePart): (Part, Weld)
		local p = newPart(Vector3.one * 0.2, Color3.new(), Enum.Material.Metal)
		p.Name = name
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CFrame = from.CFrame * offset
		local w = Instance.new("Weld")
		w.Part0 = from
		w.Part1 = p
		w.C0 = offset
		w.Parent = p
		p.Parent = weapon
		return p, w
	end
	local handle, weld = anchorPart("Handle", drawCFrame(DRAW[1]), root)
	local spinBase = CFrame.new(Vector3.new(0, 0, -2.35) * SCALE)
	local spin, spinWeld = anchorPart("Spin", spinBase, handle)
	for _, spec in GunParts do
		local size, turn = spec.Size * SCALE, CFrame.identity
		if spec.Cylinder then -- Roblox cylinders lie along X; the model's lie along Z
			size, turn =
				Vector3.new(spec.Size.Z, spec.Size.X, spec.Size.Y) * SCALE,
				CFrame.Angles(0, math.pi / 2, 0)
		end
		local p = newPart(
			size,
			spec.Color,
			spec.Material,
			if spec.Cylinder then Enum.PartType.Cylinder else Enum.PartType.Block
		)
		if spec.Spins then
			weldPart(weapon, spin, p, CFrame.new(spec.Offset * SCALE - spinBase.Position) * turn)
		else
			weldPart(weapon, handle, p, CFrame.new(spec.Offset * SCALE) * turn)
		end
	end
	run.Spin = spinWeld
	run.SpinBase = spinBase

	local muzzle = Instance.new("Attachment")
	muzzle.Position = MUZZLE
	muzzle.Parent = handle
	local light = Instance.new("PointLight")
	light.Color = FLASH
	light.Brightness = 0
	light.Range = 12
	light.Shadows = false
	light.Parent = muzzle
	muzzleEmitters(muzzle)
	run.Muzzle = muzzle

	weapon.Parent = run.Model
	local hum = run.Model:FindFirstChildOfClass("Humanoid")
	if hum then
		for _, side in { "Right", "Left" } do
			local right = side == "Right"
			local grip = Instance.new("Attachment")
			grip.Name = side .. "HandTarget"
			grip.Position = if right then RIGHT_GRIP else LEFT_GRIP
			grip.Parent = handle
			-- elbows point out and down so the arms never fold through the torso
			local pole = Instance.new("Attachment")
			pole.Name = "CaseohGun" .. side .. "Elbow"
			pole.Position = Vector3.new(if right then 4 else -4, -2, 1.5)
			pole.Parent = root
			local ik = Instance.new("IKControl")
			ik.Name = "CaseohGun" .. side .. "IK"
			ik.Type = Enum.IKControlType.Position
			ik.ChainRoot = run.Model:FindFirstChild(side .. "UpperArm")
			ik.EndEffector = run.Model:FindFirstChild(side .. "Hand")
			ik.Target = grip
			ik.Pole = pole
			ik.SmoothTime = 0.05
			ik.Weight = 0
			ik.Parent = hum
			table.insert(run.Objects, ik)
			table.insert(run.Objects, pole)
			-- right hand grabs first; the left only catches the gun once it has swung round (as in the Blender draw)
			local reach = if right
				then TweenInfo.new(
					0.22,
					Enum.EasingStyle.Sine,
					Enum.EasingDirection.InOut,
					0,
					false,
					0.08
				)
				else TweenInfo.new(
					0.26,
					Enum.EasingStyle.Sine,
					Enum.EasingDirection.InOut,
					0,
					false,
					0.62
				)
			TweenService:Create(ik, reach, { Weight = 1 }):Play()
		end
	end
	run.Weapon = weapon
	run.Handle = handle
	run.Weld = weld
	run.Light = light
	local started = os.clock()
	local landed = false
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if runs[run.Model] ~= run or not weld.Parent then
			conn:Disconnect()
			return
		end
		local u = math.min((os.clock() - started) / cfg.Reveal, 1)
		for k = 2, #DRAW do
			local from, to = DRAW[k - 1], DRAW[k]
			if u <= to[1] then
				weld.C0 = drawCFrame(from):Lerp(drawCFrame(to), (u - from[1]) / (to[1] - from[1]))
				break
			end
		end
		if u >= 0.8 and not landed then -- the weight hits his arms
			landed = true
			playSound("GunFire", handle, 0.8, 0.45)
			HitFx.Dust(root.Position - Vector3.new(0, 2.8, 0), 1.4)
			shake(root.Position, 2.2)
			MinigunFx.Slam(run.Model, root)
		end
		if u >= 1 then
			weld.C0 = HOLD
			conn:Disconnect()
		end
	end)
end

local function startRun(model: Model): Run?
	cleanup(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not hum then
		return nil
	end
	local cam = Workspace.CurrentCamera
	local run: Run = {
		Model = model,
		Objects = {},
		Alive = 0,
		ChargeStart = 0,
		ChargeLen = 0,
		Locked = false,
		BaseFov = if cam then cam.FieldOfView else 70,
		Fov = false,
	}
	runs[model] = run
	run.Died = hum.Died:Connect(function()
		cleanup(model, true)
	end)
	-- the character was replaced / destroyed
	model.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			cleanup(model)
		end
	end)
	-- safety net if the End event is lost
	task.delay(
		cfg.Reveal + cfg.Charge + cfg.Release + cfg.BarrageTime + cfg.Recovery + 3,
		function()
			if runs[model] == run then
				cleanup(model, true)
			end
		end
	)
	buildWeapon(run, root)
	return run
end

local function muzzlePos(run: Run): Vector3?
	local h = run.Handle
	return if h and h.Parent then h.CFrame:PointToWorldSpace(MUZZLE) else nil
end

local function spinBarrels(run: Run, speed: () -> number)
	local spinWeld, base = run.Spin, run.SpinBase
	if run.SpinConn then
		run.SpinConn:Disconnect()
	end
	if not spinWeld or not base then
		return
	end
	local angle = 0
	run.SpinConn = RunService.RenderStepped:Connect(function(dt)
		angle += dt * speed()
		spinWeld.C0 = base * CFrame.Angles(0, 0, angle)
	end)
end

-- ───────────── recorded sounds + holding-the-gun camera shake ─────────────
local VOICE_AT = 0.2 -- seconds into the draw: the 1.39 s "I got a gun" line ends as the first bullet leaves
local BIG_AMMO_BOOST = 1.6 -- the round after the reload is this much louder
local LOOP_SKIP = 1.0 -- the gunfire recording opens with a quiet spin-up; start where the shooting is loud
local MID_BARRAGE = 2.2 -- seconds into the first firing phase

-- looped sounds are not auto-removed after 4 s: the gunfire has to last as long as he shoots
local function runSound(run: Run, name: string, parent: Instance, looped: boolean?): Sound?
	local s = playSound(name, parent, 1, 1, looped)
	if s then
		table.insert(run.Objects, s) -- cut off if the move is interrupted
	end
	return s
end

local function stopGunLoop(run: Run)
	if run.Loop then
		run.Loop:Destroy()
		run.Loop = nil
	end
end

-- ───────────── charge: the barrels wind up ─────────────
local function startCharge(run: Run, seconds: number)
	run.ChargeStart = os.clock()
	run.ChargeLen = seconds
	local model = run.Model
	play(model, "GunCharge")
	local handle = run.Handle
	if handle then
		run.Charge = playSound("GunCharge", handle, 0.6, 0.6, true)
	end
	local isMe = model == player.Character
	local function progress(): number
		return math.clamp((os.clock() - run.ChargeStart) / run.ChargeLen, 0, 1)
	end
	spinBarrels(run, function()
		return 3 + 35 * progress() ^ 2
	end)
	run.Conn = RunService.RenderStepped:Connect(function()
		local p = progress()
		local ease = p * p
		if run.Charge then
			run.Charge.PlaybackSpeed = 0.6 + 1.1 * p
			run.Charge.Volume = 0.3 + 0.7 * p
		end
		if run.Weld and p > 0.3 then
			local a = 0.05 * ease
			run.Weld.C0 = HOLD * CFrame.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0)
		end
		if isMe then
			local cam = Workspace.CurrentCamera
			if cam and cam.CameraType ~= Enum.CameraType.Scriptable then
				if not run.Fov then
					run.Fov = true
					run.BaseFov = cam.FieldOfView
				end
				cam.FieldOfView = run.BaseFov - cfg.CameraFov * ease
			end
		end
	end)
end

-- ───────────── minigun (pooled parts, one RenderStepped loop, no per-frame instance creation) ─────────────
-- Every server "Burst" carries the muzzle position, the facing and a seed; each bullet direction is re-derived from
-- the seed exactly like the server does, so the tracers drawn are the bullets that were tested.
local POOL = 640
local pool: { Part } = {}
local free: { Part } = {}
local poolFolder: Folder? = nil
type Fxe = {
	Kind: string,
	Part: Part,
	T0: number,
	Dur: number,
	A: Vector3,
	B: Vector3,
	Hit: boolean,
	Scale: number,
}
local live: { Fxe } = {}
local loopConn: RBXScriptConnection? = nil
local firing: { [Model]: number } = {}
local bulletParams = RaycastParams.new()
bulletParams.FilterType = Enum.RaycastFilterType.Exclude

local function ensurePool()
	if poolFolder and poolFolder.Parent then
		return
	end
	local f = Instance.new("Folder")
	f.Name = "CaseohBarrageFx"
	f.Parent = Workspace
	poolFolder = f
	table.clear(pool)
	table.clear(free)
	table.clear(live)
	for _ = 1, POOL do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = Vector3.one * 0.2
		p.CFrame = CFrame.new(0, -500, 0)
		p.Parent = f
		table.insert(pool, p)
		table.insert(free, p)
	end
end

local function spawnFx(
	kind: string,
	a: Vector3,
	b: Vector3,
	dur: number,
	color: Color3,
	shape: Enum.PartType,
	hit: boolean
): Fxe?
	ensurePool()
	local p = table.remove(free)
	if not p then
		return nil -- pool exhausted: drop the cosmetic, never allocate more
	end
	p.Shape = shape
	p.Color = color
	p.Material = if kind == "bullet" or kind == "casing"
		then Enum.Material.Metal
		else Enum.Material.Neon
	local e: Fxe =
		{ Kind = kind, Part = p, T0 = os.clock(), Dur = dur, A = a, B = b, Hit = hit, Scale = 1 }
	table.insert(live, e)
	return e
end

local function stepFx(now: number)
	for i = #live, 1, -1 do
		local e = live[i]
		local u = (now - e.T0) / e.Dur
		local p = e.Part
		if u >= 1 then
			if e.Kind == "bullet" and e.Hit then
				local sp = spawnFx("spark", e.B, e.B, 0.12, FLASH, Enum.PartType.Ball, false)
				if sp then
					sp.Scale = e.Scale
				end
			end
			p.Transparency = 1
			p.CFrame = CFrame.new(0, -500, 0)
			table.insert(free, p)
			table.remove(live, i)
		elseif e.Kind == "bullet" or e.Kind == "tip" or e.Kind == "streak" then
			local dir = (e.B - e.A).Unit
			local travel = (e.B - e.A).Magnitude * u
			-- a brass slug with a copper nose and a short thin wake behind it
			local length, width, back = 3.4, 1.3, 0
			if e.Kind == "tip" then
				length, width, back = 1.4, 0.9, -2.35
			elseif e.Kind == "streak" then
				length, width, back = 8, 0.3, 5.8
			end
			local pos = e.A + dir * (travel - back * e.Scale)
			if e.Kind == "streak" then
				p.Size = Vector3.new(width, width, length) * e.Scale
				p.CFrame = CFrame.lookAt(pos, pos + dir)
				p.Transparency = 0.55
			else -- cylinders lie along X
				p.Size = Vector3.new(length, width, width) * e.Scale
				p.CFrame = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, math.pi / 2, 0)
				p.Transparency = 0
			end
		elseif e.Kind == "casing" then
			local t = u * e.Dur
			local pos = e.A + e.B * t + Vector3.new(0, -40 * t * t, 0)
			p.Size = Vector3.new(1, 0.36, 0.36) * e.Scale
			p.CFrame = CFrame.new(pos) * CFrame.Angles(t * 17, t * 11, t * 23)
			p.Transparency = 0
		elseif e.Kind == "flash" then
			p.Size = Vector3.new(0.5, 0.5, 1.7 - u) * e.Scale
			p.CFrame = CFrame.lookAt(e.A, e.B)
				* CFrame.new(0, 0, -0.6)
				* CFrame.Angles(0, 0, math.random() * math.pi)
			p.Transparency = 0.1 + 0.8 * u
		else -- spark
			p.Size = Vector3.one * (0.4 + 1.2 * u) * e.Scale
			p.CFrame = CFrame.new(e.A)
			p.Transparency = 0.1 + 0.9 * u
		end
	end
end

local function ensureLoop()
	if loopConn then
		return
	end
	loopConn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		stepFx(now)
		for model, untilT in firing do
			if now > untilT or not model.Parent then
				firing[model] = nil
			end
		end
		if next(firing) == nil and #live == 0 and loopConn then
			loopConn:Disconnect()
			loopConn = nil
		end
	end)
end

local burstCount = 0
local function burst(model: Model, origin: Vector3, base: Vector3, seed: number, big: boolean)
	local P = if big then cfg.Big else cfg
	local scale = if big then cfg.Big.Scale else 1
	if distanceTo(origin) > 220 then
		return
	end
	ensureLoop()
	firing[model] = os.clock() + 1
	local run = runs[model]
	-- the tracers leave the actual weapon muzzle on this client (the server origin is the fallback)
	local muzzle = (if run then muzzlePos(run) else nil) or origin
	local skip: { Instance } = {}
	for _, pl in Players:GetPlayers() do
		if pl.Character then
			table.insert(skip, pl.Character)
		end
	end
	bulletParams.FilterDescendantsInstances = skip
	local rng = Random.new(seed)
	for _ = 1, P.BulletsPerTick do
		local yaw = math.rad((rng:NextNumber() * 2 - 1) * P.Spread)
		local pitch = math.rad((rng:NextNumber() * 2 - 1) * cfg.PitchSpread)
		local dir = (CFrame.lookAt(Vector3.zero, base) * CFrame.Angles(pitch, yaw, 0)).LookVector
		local hitPos = muzzle + dir * P.BulletRange
		local hit = false
		local r = Workspace:Raycast(muzzle, dir * P.BulletRange, bulletParams)
		if r then
			hitPos = r.Position
			hit = true
		end
		local dur = math.max((hitPos - muzzle).Magnitude / cfg.BulletSpeed, 0.05)
		for _, piece in
			{
				{ "bullet", BRASS, Enum.PartType.Cylinder },
				{ "tip", COPPER, Enum.PartType.Cylinder },
				{ "streak", FLASH_HOT, Enum.PartType.Block },
			}
		do
			local bf = spawnFx(
				piece[1] :: string,
				muzzle,
				hitPos,
				dur,
				piece[2] :: Color3,
				piece[3] :: Enum.PartType,
				hit and piece[1] == "bullet"
			)
			if bf then
				bf.Scale = scale
			end
		end
	end
	local f = spawnFx("flash", muzzle, muzzle + base, 0.06, FLASH, Enum.PartType.Block, false)
	if f then
		f.Scale = scale
	end
	if run then
		emit(run, "Core", 2)
		emit(run, "Sparks", 4)
		emit(run, "Smoke", 1)
	end
	local handle = if run then run.Handle else nil
	if handle then
		local side = handle.CFrame.RightVector * (6 + math.random() * 4)
		local out = side + Vector3.new(0, 7 + math.random() * 4, 0)
		local port = handle.CFrame:PointToWorldSpace(EJECT)
		spawnFx("casing", port, out, 0.8, BRASS, Enum.PartType.Cylinder, false)
	end
	if run and run.Light then
		run.Light.Brightness = 2 + math.random() * 2
	end
	burstCount += 1
	if burstCount % 2 == 0 and run and run.Handle and not run.Loop then
		playSound("GunFire", run.Handle, 0.22, 2.4 + math.random() * 0.8) -- rattle
	end
	if model == player.Character then
		ImpactFrame.Shake(if reducedShake() then RECOIL * 0.25 else RECOIL)
	end
end

-- ───────────── stages ─────────────
local stages: { [string]: (model: Model, root: BasePart, a: any, b: any, c: any, d: any, e: any) -> () } =
	{}

stages.Reveal = function(model)
	if not startRun(model) then
		return
	end
	play(model, "GunReveal")
	local run = runs[model]
	task.delay(VOICE_AT, function()
		local handle = run and run.Handle
		if run and runs[model] == run and handle then
			runSound(run, "GunVoice", handle)
		end
	end)
end

stages.Charge = function(model, root, seconds)
	local run = runs[model]
	if run then
		startCharge(run, seconds :: number)
		MinigunFx.Charge(model, root, function()
			return muzzlePos(run)
		end, seconds :: number)
	end
end

stages.Lock = function(model)
	local run = runs[model]
	if run then
		run.Locked = true
		local pos = muzzlePos(run)
		if pos then
			shake(pos, 1.0)
		end
	end
end

stages.Peak = function(model, root, seconds)
	local run = runs[model]
	if not run then
		return
	end
	MinigunFx.Peak(model, root, function()
		return muzzlePos(run)
	end, seconds :: number)
	-- silence: the charge sound cuts out; the flash lands at the end of the window
	if run.Charge then
		run.Charge:Destroy()
		run.Charge = nil
	end
	if run.Conn then
		run.Conn:Disconnect()
		run.Conn = nil
	end
	-- recoil while the barrage is firing
	run.Conn = RunService.RenderStepped:Connect(function()
		if not run.Weld then
			return
		end
		local amt = if firing[model] then 0.08 else 0
		run.Weld.C0 = HOLD
			* CFrame.new(
				(math.random() - 0.5) * amt,
				(math.random() - 0.5) * amt,
				math.random() * amt
			)
	end)
end

stages.Barrage = function(model, root, seconds, big)
	local run = runs[model]
	local pos = if run then muzzlePos(run) else nil
	if run then
		stop(model, "GunCharge")
		play(model, "GunFire")
		task.delay(0.25, function()
			if runs[model] == run then
				play(model, "GunCharge") -- keeps the weapon raised and shaking for the whole barrage
			end
		end)
		restoreFov(run)
		spinBarrels(run, function()
			return 38
		end)
	end
	local at = pos or root.Position
	MinigunFx.Barrage(model, root, big == true)
	recoilCap(model, true)
	if run then
		stopGunLoop(run)
		local loop = runSound(run, "GunLoop", root, true) -- restarts after every reload
		if loop then
			loop.TimePosition = LOOP_SKIP
			if big then
				loop.Volume *= BIG_AMMO_BOOST
			end
		end
		run.Loop = loop
		if not big then
			task.delay(MID_BARRAGE, function()
				if runs[model] == run and run.Loop then
					runSound(run, "GunMidVoice", root)
				end
			end)
		end
	end
	if not (run and run.Loop) then
		playSound("GunFire", root, 1, 1)
	end
	shake(at, if model == player.Character then RECOIL else 4)
	ImpactFrame.At(at, 30, 1.2)
	if model == player.Character then
		ImpactFrame.FovPunch(if reducedShake() then 2 else 8, 0.4)
	end
	ensureLoop()
	firing[model] = os.clock() + (seconds :: number) + 1
	if big and run and run.Light then
		run.Light.Range = 22
	end
end

stages.Reload = function(model, root, seconds)
	local run = runs[model]
	local secs = seconds :: number
	MinigunFx.Calm(model)
	recoilCap(model, false)
	local recorded = false
	if run then
		stopGunLoop(run)
		recorded = runSound(run, "GunReload", root) ~= nil
	end
	if run then
		if run.SpinConn then
			run.SpinConn:Disconnect()
			run.SpinConn = nil
		end
		stop(model, "GunCharge")
		play(model, "GunLower")
		task.delay(secs * 0.55, function()
			if runs[model] == run then
				play(model, "GunReveal") -- racking the new belt
			end
		end)
		if run.Light then
			run.Light.Brightness = 0
		end
		emit(run, "Smoke", 10)
	end
	if not recorded then
		playSound("GunFire", root, 0.9, 0.5)
		task.delay(secs * 0.6, function()
			playSound("GunFire", root, 0.9, 0.7)
		end)
	end
	local function label(size: UDim2): TextLabel
		local tl = Instance.new("TextLabel")
		tl.Size = size
		tl.BackgroundTransparency = 1
		tl.Text = "RELOAD!"
		tl.TextScaled = true
		tl.Font = Enum.Font.GothamBlack
		tl.TextColor3 = GOLD
		tl.TextStrokeTransparency = 0
		tl.TextStrokeColor3 = Color3.fromRGB(120, 30, 0)
		return tl
	end
	-- floating RELOAD! over his head (everyone sees it)
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromScale(14, 4)
		bb.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
		bb.AlwaysOnTop = true
		bb.Adornee = head
		label(UDim2.fromScale(1, 1)).Parent = bb
		bb.Parent = head
		Debris:AddItem(bb, secs + 0.2)
	end
	-- screen banner for the caster
	if model == player.Character then
		shake(root.Position, 2)
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if pg then
			local gui = Instance.new("ScreenGui")
			gui.Name = "CaseohReloadBanner"
			gui.IgnoreGuiInset = true
			gui.ResetOnSpawn = false
			gui.DisplayOrder = 81
			local t = label(UDim2.fromScale(0.5, 0.14))
			t.AnchorPoint = Vector2.new(0.5, 0.5)
			t.Position = UDim2.fromScale(0.5, 0.3)
			t.Parent = gui
			gui.Parent = pg
			TweenService:Create(t, TweenInfo.new(secs, Enum.EasingStyle.Quad), {
				Size = UDim2.fromScale(0.75, 0.21),
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
			Debris:AddItem(gui, secs + 0.2)
		end
	end
end

stages.Burst = function(model, _root, origin, aim, seed, big)
	if typeof(origin) == "Vector3" and typeof(aim) == "Vector3" and type(seed) == "number" then
		burst(model, origin, aim, seed, big == true)
	end
end

stages.Finale = function(model, _root, origin, radius)
	local run = runs[model]
	if run then
		stopGunLoop(run)
	end
	recoilCap(model, false)
	local o = origin :: Vector3
	local r = radius :: number
	MinigunFx.Finale(model, o, r)
	if distanceTo(o) < r + 80 then
		ImpactFrame.At(o + Vector3.new(0, 2, 0), r + 20, 2)
		shake(o, 5)
		for k = 1, 3 do
			local ring = effectPart(
				o + Vector3.new(0, 0.5, 0),
				Vector3.new(0.4, 4, 4),
				SMOKE,
				Enum.PartType.Cylinder
			)
			ring.CFrame = CFrame.new(o + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			ring.Transparency = 0.3
			TweenService:Create(
				ring,
				TweenInfo.new(0.5 + 0.12 * k, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Size = Vector3.new(0.4, r * 2 * (0.5 + 0.25 * k), r * 2 * (0.5 + 0.25 * k)),
					Transparency = 1,
				}
			):Play()
			Debris:AddItem(ring, 1.2)
		end
		playSound("GunFire", workspace.Terrain, 1.2, 0.5)
	end
end

stages.End = function(model)
	local run = runs[model]
	if run then
		cleanup(model, true)
	end
end

Fx.OnClientEvent:Connect(
	function(
		kind: unknown,
		model: unknown,
		id: unknown,
		stage: unknown,
		a: any,
		b: any,
		c: any,
		d: any,
		e: any
	)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or type(stage) ~= "string"
			or not (model :: Instance):IsA("Model")
		then
			return
		end
		local m = model :: Model
		if m:GetAttribute("StreamerId") ~= "caseoh" then
			return
		end
		local root = m:FindFirstChild("HumanoidRootPart")
		local handler = stages[stage]
		if handler and root and root:IsA("BasePart") then
			handler(m, root, a, b, c, d, e)
		end
	end
)
