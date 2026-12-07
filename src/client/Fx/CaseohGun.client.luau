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

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Config = require(Shared.Combat.Config)
local Audio = require(Shared.Cosmetics.CaseohAudio)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local ID = "i_got_a_gun"
local player = Players.LocalPlayer
local cfg = Config.CaseOh.Gun

local CYAN = Color3.fromRGB(90, 220, 255)
local WHITE = Color3.fromRGB(235, 250, 255)
local ORANGE = Color3.fromRGB(255, 120, 30)
local GOLD = Color3.fromRGB(255, 215, 80)
local HULL = Color3.fromRGB(190, 195, 205)
local DARK = Color3.fromRGB(45, 50, 62)
-- Barrel direction relative to the hand: R15 hands point their -Y along the arm, so with the arm raised the
-- weapon's -Z (barrel) lies along the hand's -Y. Tune GRIP if the authored GunCharge pose holds it differently.
local GRIP = CFrame.new(0, -0.5, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
local GRIP_HIDDEN = CFrame.new(0.4, 0.2, 1.8) * GRIP -- weapon starts tucked behind the hip and slides into hand
local MUZZLE = Vector3.new(0, 0.1, -4.3) -- in handle space (front of the barrel cluster)

-- ───────────── helpers ─────────────
local function reducedShake(): boolean
	return Config.CaseOh.ReducedShake == true or player:GetAttribute("ReducedShake") == true
end
local function reducedFlash(): boolean
	return Config.CaseOh.ReducedFlashing == true or player:GetAttribute("ReducedFlashing") == true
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
	Core: Part?,
	Light: PointLight?,
	Charge: Sound?,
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

local function cleanup(model: Model, fade: boolean?)
	local run = runs[model]
	if not run then
		return
	end
	runs[model] = nil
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

-- Fictional astronaut-tech rifle: hull, long barrel with emitter rings, glowing coil strips and a muzzle core.
local function buildWeapon(run: Run, hand: BasePart)
	local weapon = Instance.new("Model")
	weapon.Name = "CaseohGun"
	local handle = newPart(Vector3.new(0.7, 0.9, 2.2), HULL, Enum.Material.Metal)
	handle.Name = "Handle"
	handle.Anchored = false
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.CFrame = hand.CFrame * GRIP_HIDDEN
	handle.Parent = weapon
	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = handle
	weld.C0 = GRIP_HIDDEN
	weld.Parent = handle

	-- MINIGUN: a chunky receiver, a ring of 6 barrels that spins while it fires, shroud rings, a drum magazine
	-- underneath and a rear grip. The barrel cluster hangs off a hidden "Spin" part on a Weld whose C0 is rotated each frame.
	local spin = newPart(Vector3.new(0.2, 0.2, 0.2), DARK, Enum.Material.Metal)
	spin.Transparency = 1
	spin.Name = "Spin"
	local spinBase = CFrame.new(0, 0.1, -2.6)
	weldPart(weapon, handle, spin, spinBase)
	-- weldPart used a WeldConstraint for the cluster root; swap it for a motorised Weld we can turn
	local fixed = spin:FindFirstChildOfClass("WeldConstraint")
	if fixed then
		fixed:Destroy()
	end
	local spinWeld = Instance.new("Weld")
	spinWeld.Part0 = handle
	spinWeld.Part1 = spin
	spinWeld.C0 = spinBase
	spinWeld.Parent = spin
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		local barrel =
			newPart(Vector3.new(3.1, 0.34, 0.34), DARK, Enum.Material.Metal, Enum.PartType.Cylinder)
		weldPart(
			weapon,
			spin,
			barrel,
			CFrame.new(math.cos(a) * 0.42, math.sin(a) * 0.42, 0) * CFrame.Angles(0, math.pi / 2, 0)
		)
	end
	for _, z in { -1.3, 0.5, 1.45 } do
		local ring =
			newPart(Vector3.new(0.22, 1.5, 1.5), HULL, Enum.Material.Metal, Enum.PartType.Cylinder)
		weldPart(weapon, spin, ring, CFrame.new(0, 0, z) * CFrame.Angles(0, math.pi / 2, 0))
	end
	local hub =
		newPart(Vector3.new(0.5, 0.5, 3.0), HULL, Enum.Material.Metal, Enum.PartType.Cylinder)
	weldPart(weapon, spin, hub, CFrame.Angles(0, math.pi / 2, 0))
	local drum = newPart(
		Vector3.new(1.3, 1.3, 1.3),
		DARK,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	weldPart(weapon, handle, drum, CFrame.new(0, -0.95, 0.2) * CFrame.Angles(0, 0, math.pi / 2))
	local belt =
		newPart(Vector3.new(0.18, 0.18, 1.2), Color3.fromRGB(230, 190, 70), Enum.Material.Metal)
	weldPart(weapon, handle, belt, CFrame.new(0.3, -0.5, -0.5))
	local grip = newPart(Vector3.new(0.32, 0.9, 0.4), DARK, Enum.Material.SmoothPlastic)
	weldPart(weapon, handle, grip, CFrame.new(0, -0.8, 0.9))
	local stripL = newPart(Vector3.new(0.1, 0.12, 1.6), CYAN, Enum.Material.Neon)
	weldPart(weapon, handle, stripL, CFrame.new(0.52, 0.2, 0.1))
	local stripR = stripL:Clone()
	weldPart(weapon, handle, stripR, CFrame.new(-0.52, 0.2, 0.1))
	-- carry handle on the upper left (left hand) and the rear grip (right hand); the IK targets sit on them.
	-- Position (not Transform) IK: the left arm reaches this spot reliably, forward/high spots it cannot.
	local carry = newPart(Vector3.new(0.28, 0.28, 1.3), DARK, Enum.Material.Metal)
	weldPart(weapon, handle, carry, CFrame.new(-0.3, 0.8, 0.5))
	for _, z in { -0.05, 1.05 } do
		local post = newPart(Vector3.new(0.24, 0.5, 0.24), DARK, Enum.Material.Metal)
		weldPart(weapon, handle, post, CFrame.new(-0.3, 0.6, z))
	end
	local rAtt = Instance.new("Attachment")
	rAtt.Name = "RightHandTarget"
	rAtt.CFrame = CFrame.new(0, -1.0, 0.9)
	rAtt.Parent = handle
	local lAtt = Instance.new("Attachment")
	lAtt.Name = "LeftHandTarget"
	lAtt.CFrame = CFrame.new(-0.3, 0.7, 0.5)
	lAtt.Parent = handle
	run.Spin = spinWeld
	run.SpinBase = spinBase
	local core = newPart(Vector3.one * 0.3, WHITE, Enum.Material.Neon, Enum.PartType.Ball)
	weldPart(weapon, handle, core, CFrame.new(MUZZLE))
	local light = Instance.new("PointLight")
	light.Color = CYAN
	light.Brightness = 0
	light.Range = 6
	light.Shadows = false
	light.Parent = core

	weapon.Parent = run.Model
	-- both hands follow the grips (IKControl on the humanoid); weight eases in so the reveal is not a snap
	local hum = run.Model:FindFirstChildOfClass("Humanoid")
	if hum then
		for _, side in { "Right", "Left" } do
			local ik = Instance.new("IKControl")
			ik.Name = "CaseohGun" .. side .. "IK"
			ik.Type = Enum.IKControlType.Position
			ik.ChainRoot = run.Model:FindFirstChild(side .. "UpperArm")
			ik.EndEffector = run.Model:FindFirstChild(side .. "Hand")
			ik.Target = handle:FindFirstChild(side .. "HandTarget")
			ik.SmoothTime = 0.08
			ik.Weight = 0
			ik.Parent = hum
			table.insert(run.Objects, ik)
			TweenService:Create(ik, TweenInfo.new(cfg.Reveal), { Weight = 1 }):Play()
		end
	end
	run.Weapon = weapon
	run.Handle = handle
	run.Weld = weld
	run.Core = core
	run.Light = light
	-- reveal: the weapon slides out from his side while fading in
	for _, d in weapon:GetDescendants() do
		if d:IsA("BasePart") then
			local target = d.Transparency
			d.Transparency = 1
			TweenService:Create(d, TweenInfo.new(cfg.Reveal * 0.7), { Transparency = target })
				:Play()
		end
	end
	TweenService:Create(
		weld,
		TweenInfo.new(cfg.Reveal, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ C0 = GRIP }
	):Play()
end

local function startRun(model: Model): Run?
	cleanup(model)
	local hand = model:FindFirstChild("RightHand") or model:FindFirstChild("Right Arm")
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hand or not hand:IsA("BasePart") or not hum then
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
	buildWeapon(run, hand)
	return run
end

-- The animation alone cannot be trusted to aim the weapon (it pointed ~60 degrees off). While the gun is raised its
-- weld is recomputed every frame so the barrel lies exactly along the caster's facing, held at the right hand.
local function aimedC0(run: Run, jitter: Vector3): CFrame?
	local weld = run.Weld
	local hand = if weld then weld.Part0 else nil
	local root = run.Model:FindFirstChild("HumanoidRootPart")
	if not weld or not hand or not root or not root:IsA("BasePart") then
		return nil
	end
	local lv = root.CFrame.LookVector
	local flat = Vector3.new(lv.X, 0, lv.Z)
	if flat.Magnitude < 1e-3 then
		return nil
	end
	local fwd = flat.Unit
	-- Heavy-style hold on the lower RIGHT side: at the right hip, low, barrel forward, barrel level, drum hanging under it (not tied to the hand)
	local right = fwd:Cross(Vector3.yAxis)
	local rp = root.Position + fwd * 1.0 + Vector3.new(0, -0.55, 0) + right * 1.15
	local target = CFrame.lookAt(rp, rp + fwd) * CFrame.new(jitter)
	return hand.CFrame:Inverse() * target
end

-- ───────────── charge visuals ─────────────
local function muzzleCF(run: Run): CFrame?
	local h = run.Handle
	if not h or not h.Parent then
		return nil
	end
	return h.CFrame * CFrame.new(MUZZLE)
end
local function muzzlePos(run: Run): Vector3?
	local cf = muzzleCF(run)
	return if cf then cf.Position else nil
end

-- Small neon mote that flies into the charge point and vanishes (bounded by run.Alive).
local function mote(
	run: Run,
	from: Vector3,
	to: Vector3,
	size: number,
	color: Color3,
	seconds: number
)
	if run.Alive >= 36 then
		return
	end
	run.Alive += 1
	local p = effectPart(from, Vector3.one * size, color, Enum.PartType.Ball)
	TweenService
		:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = to,
			Size = Vector3.one * (size * 0.3),
			Transparency = 0.6,
		})
		:Play()
	Debris:AddItem(p, seconds + 0.05)
	task.delay(seconds, function()
		run.Alive -= 1
	end)
end

local function chargeRing(run: Run, pos: Vector3, look: Vector3, radius: number)
	if run.Alive >= 36 then
		return
	end
	run.Alive += 1
	local p =
		effectPart(pos, Vector3.new(0.12, radius * 2, radius * 2), CYAN, Enum.PartType.Cylinder)
	p.CFrame = CFrame.lookAt(pos, pos + look) * CFrame.Angles(0, math.pi / 2, 0)
	p.Transparency = 0.35
	TweenService:Create(p, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = Vector3.new(0.1, 0.8, 0.8),
		Transparency = 0.9,
	}):Play()
	Debris:AddItem(p, 0.55)
	task.delay(0.5, function()
		run.Alive -= 1
	end)
end

local function startCharge(run: Run, seconds: number)
	run.ChargeStart = os.clock()
	run.ChargeLen = seconds
	local model = run.Model
	play(model, "GunCharge")
	local hand = run.Handle
	if hand then
		run.Charge = playSound("GunCharge", hand, 0.6, 0.6, true)
	end
	local isMe = model == player.Character
	local nextMote, nextRing, nextDust, nextShake = 0, 0, 0, 0
	run.Conn = RunService.RenderStepped:Connect(function()
		local p = math.clamp((os.clock() - run.ChargeStart) / run.ChargeLen, 0, 1)
		local mcf = muzzleCF(run)
		if not mcf then
			return
		end
		local pos = mcf.Position
		local look = mcf.LookVector -- the weapon's -Z is the barrel, which LookVector follows
		local ease = p * p
		if run.Core then
			run.Core.Size = Vector3.one * (0.3 + 1.5 * ease)
		end
		if run.Light then
			run.Light.Brightness = 0.5 + 7 * ease
			run.Light.Range = 6 + 18 * ease
		end
		if run.Charge then
			run.Charge.PlaybackSpeed = 0.6 + 1.1 * p
			run.Charge.Volume = 0.3 + 0.7 * p
		end
		-- subtle arm recoil/tremble that grows with the charge
		if run.Weld then
			local a = 0.02 + 0.1 * ease
			local jitter = Vector3.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0)
			run.Weld.C0 = aimedC0(run, jitter) or (GRIP * CFrame.new(jitter))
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
		local now = os.clock()
		if now >= nextMote then
			nextMote = now + 0.14 - 0.09 * p
			local dirv = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5)
			if dirv.Magnitude > 0.05 then
				mote(
					run,
					pos + dirv.Unit * (7 - 3 * p),
					pos,
					0.35,
					if math.random() < 0.5 then CYAN else WHITE,
					0.45
				)
			end
		end
		if now >= nextRing then
			nextRing = now + 0.55 - 0.35 * p
			chargeRing(run, pos + look * 0.6, look, 4.2 - 1.2 * p)
		end
		if now >= nextDust then
			nextDust = now + 0.12
			local ground = run.Model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if ground then
				local a = math.random() * math.pi * 2
				local r = 8 + math.random() * 8
				local from = ground.Position + Vector3.new(math.cos(a) * r, -2.4, math.sin(a) * r)
				mote(
					run,
					from,
					pos + Vector3.new(0, -0.5, 0),
					0.5,
					Color3.fromRGB(190, 190, 195),
					0.9
				)
			end
		end
		if now >= nextShake and p > 0.3 then
			nextShake = now + 0.25
			shake(pos, 0.3 + 0.9 * ease)
		end
	end)
end

-- ───────────── minigun (pooled parts, one RenderStepped loop, no per-frame instance creation) ─────────────
-- Every server "Burst" carries the muzzle position, the facing and a seed; each bullet direction is re-derived from
-- the seed exactly like the server does, so the tracers drawn are the bullets that were tested.
local POOL = 160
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
		p.Material = Enum.Material.Neon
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
				local sp = spawnFx("spark", e.B, e.B, 0.16, WHITE, Enum.PartType.Ball, false)
				if sp then
					sp.Scale = e.Scale
					sp.Part.Transparency = 0.1
				end
			end
			p.Transparency = 1
			p.CFrame = CFrame.new(0, -500, 0)
			table.insert(free, p)
			table.remove(live, i)
		elseif e.Kind == "bullet" then
			local pos = e.A:Lerp(e.B, u)
			local dir = (e.B - e.A).Unit
			p.Size = Vector3.new(1.9, 1.9, 22) * e.Scale
			p.CFrame = CFrame.lookAt(pos, pos + dir)
			p.Transparency = 0
		elseif e.Kind == "flash" then
			p.Size = Vector3.one * (3.4 - 1.8 * u) * e.Scale
			p.CFrame = CFrame.new(e.A)
			p.Transparency = 0.35 + 0.65 * u
		else -- spark
			p.Size = Vector3.one * (2 + 5 * u) * e.Scale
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
	for n = 1, P.BulletsPerTick do
		local yaw = math.rad((rng:NextNumber() * 2 - 1) * P.Spread)
		local pitch = math.rad((rng:NextNumber() * 2 - 1) * P.Spread * 0.6)
		local dir = (CFrame.lookAt(Vector3.zero, base) * CFrame.Angles(pitch, yaw, 0)).LookVector
		local hitPos = muzzle + dir * P.BulletRange
		local hit = false
		local r = Workspace:Raycast(muzzle, dir * P.BulletRange, bulletParams)
		if r then
			hitPos = r.Position
			hit = true
		end
		local dist = (hitPos - muzzle).Magnitude
		local even = n % 2 == 0
		local col = if big then (if even then ORANGE else GOLD) else (if even then CYAN else WHITE)
		local bf = spawnFx(
			"bullet",
			muzzle,
			hitPos,
			math.max(dist / cfg.BulletSpeed, 0.05),
			col,
			Enum.PartType.Block,
			hit
		)
		if bf then
			bf.Scale = scale
		end
	end
	local f = spawnFx(
		"flash",
		muzzle,
		muzzle,
		0.07,
		Color3.fromRGB(255, 240, 170),
		Enum.PartType.Ball,
		false
	)
	if f then
		f.Scale = scale
		f.Part.Transparency = 0.35
	end
	if run and run.Light then
		run.Light.Brightness = 3 + math.random() * 4
	end
	burstCount += 1
	if burstCount % 2 == 0 and run and run.Handle then
		playSound("GunFire", run.Handle, 0.22, 2.4 + math.random() * 0.8) -- rattle
	end
	if model == player.Character then
		shake(muzzle, 0.35)
	end
end

local function screenFlash(strong: boolean)
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "CaseohGunFlash"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 80
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = if strong then WHITE else CYAN
	f.BackgroundTransparency = if strong then 0.35 else 0.9 -- reduced flashing: a soft tint instead of a flash
	f.Parent = gui
	gui.Parent = pg
	TweenService
		:Create(f, TweenInfo.new(if strong then 0.3 else 0.5), { BackgroundTransparency = 1 })
		:Play()
	Debris:AddItem(gui, 0.7)
end

-- ───────────── stages ─────────────
local stages: { [string]: (model: Model, root: BasePart, a: any, b: any, c: any, d: any, e: any) -> () } =
	{}

stages.Reveal = function(model, root)
	if not startRun(model) then
		return
	end
	play(model, "GunReveal")
	local pos = root.Position
	local flash =
		effectPart(pos + Vector3.new(0, 0.5, 0), Vector3.one * 1.5, CYAN, Enum.PartType.Ball)
	flash.Transparency = 0.5
	TweenService:Create(flash, TweenInfo.new(0.4), { Size = Vector3.one * 5, Transparency = 1 })
		:Play()
	Debris:AddItem(flash, 0.5)
end

stages.Charge = function(model, _root, seconds)
	local run = runs[model]
	if run then
		startCharge(run, seconds :: number)
	end
end

stages.Lock = function(model)
	local run = runs[model]
	if run then
		run.Locked = true
		local pos = muzzlePos(run)
		if pos then
			chargeRing(run, pos, (run.Handle :: BasePart).CFrame.LookVector, 5)
			shake(pos, 1.0)
		end
	end
end

stages.Peak = function(model, root, seconds)
	local run = runs[model]
	if not run then
		return
	end
	-- silence: the charge sound cuts out and the surrounding motes stop; the flash lands at the end of the window
	if run.Charge then
		run.Charge:Destroy()
		run.Charge = nil
	end
	if run.Conn then
		run.Conn:Disconnect()
		run.Conn = nil
	end
	-- keep the barrel glued to his facing for the rest of the move (recoil jitter while the barrage is firing)
	run.Conn = RunService.RenderStepped:Connect(function()
		local amt = if firing[model] then 0.07 else 0
		local jitter = Vector3.new(
			(math.random() - 0.5) * amt,
			(math.random() - 0.5) * amt,
			(math.random() - 0.5) * amt
		)
		local c0 = aimedC0(run, jitter)
		if c0 and run.Weld then
			run.Weld.C0 = c0
		end
	end)
	local core = run.Core
	if core then
		core.Size = Vector3.one * 2.0
	end
	local dur = math.max((seconds :: number) or cfg.Release, 0.05)
	task.delay(math.max(dur - 0.05, 0), function()
		if runs[model] ~= run then
			return
		end
		if model == player.Character or distanceTo(root.Position) < 80 then
			screenFlash(not reducedFlash())
		end
		if core then
			core.Size = Vector3.one * 2.8
			TweenService:Create(core, TweenInfo.new(0.2), { Transparency = 1 }):Play()
		end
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
		if run.Light then
			run.Light.Brightness = 10
			run.Light.Color = if big then ORANGE else CYAN
		end
		restoreFov(run)
	end
	local at = pos or root.Position
	playSound("GunFire", root, 1, 1)
	shake(at, 4)
	if model == player.Character then
		ImpactFrame.FovPunch(if reducedShake() then 2 else 8, 0.4)
	end
	local flashBall =
		effectPart(at, Vector3.one * 2, if big then ORANGE else WHITE, Enum.PartType.Ball)
	local flashSize = if big then 22 else 9
	TweenService
		:Create(flashBall, TweenInfo.new(0.3), { Size = Vector3.one * flashSize, Transparency = 1 })
		:Play()
	Debris:AddItem(flashBall, 0.35)
	ensureLoop()
	firing[model] = os.clock() + (seconds :: number) + 1
	if run and run.Spin and run.SpinBase and not run.SpinConn then
		local angle = 0
		local spinWeld, base = run.Spin, run.SpinBase
		run.SpinConn = RunService.RenderStepped:Connect(function(dt)
			angle += dt * 38 -- rad/s: a blur of barrels
			spinWeld.C0 = base * CFrame.Angles(0, 0, angle)
		end)
	end
end

stages.Reload = function(model, root, seconds)
	local run = runs[model]
	local secs = seconds :: number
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
			run.Light.Color = ORANGE
			run.Light.Brightness = 8
		end
	end
	playSound("GunFire", root, 0.9, 0.5)
	task.delay(secs * 0.6, function()
		playSound("GunFire", root, 0.9, 0.7)
	end)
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

stages.Finale = function(_model, _root, origin, radius)
	local o = origin :: Vector3
	local r = radius :: number
	if distanceTo(o) < r + 80 then
		screenFlash(not reducedFlash())
		shake(o, 5)
		for k = 1, 3 do
			local ring = effectPart(
				o + Vector3.new(0, 0.5, 0),
				Vector3.new(0.4, 4, 4),
				CYAN,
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
