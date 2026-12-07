--!strict
-- I GOT A GUN! client presentation (cosmetic only; the server decides aim lock, hitbox and damage).
-- Events (Remotes.Fx "Ability", model, "i_got_a_gun", stage, ...):
--   Reveal(seconds) Charge(seconds, lockAfter, aim) Lock(aim) Peak(seconds) Barrage(seconds, radius) Volley(points, landTime) Finale(origin, radius) End(cancelled)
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
local HULL = Color3.fromRGB(190, 195, 205)
local DARK = Color3.fromRGB(45, 50, 62)
-- Barrel direction relative to the hand: R15 hands point their -Y along the arm, so with the arm raised the
-- weapon's -Z (barrel) lies along the hand's -Y. Tune GRIP if the authored GunCharge pose holds it differently.
local GRIP = CFrame.new(0, -0.5, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
local GRIP_HIDDEN = CFrame.new(0.4, 0.2, 1.8) * GRIP -- weapon starts tucked behind the hip and slides into hand
local MUZZLE = Vector3.new(0, 0, -3.1) -- in handle space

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

	local barrel =
		newPart(Vector3.new(0.5, 0.5, 2.6), DARK, Enum.Material.Metal, Enum.PartType.Cylinder)
	-- cylinders lie along X: rotate so the axis follows the weapon's Z
	weldPart(weapon, handle, barrel, CFrame.new(0, 0.1, -2.0) * CFrame.Angles(0, math.pi / 2, 0))
	for i = 0, 2 do
		local r =
			newPart(Vector3.new(0.18, 1.0, 1.0), CYAN, Enum.Material.Neon, Enum.PartType.Cylinder)
		weldPart(
			weapon,
			handle,
			r,
			CFrame.new(0, 0.1, -1.3 - i * 0.7) * CFrame.Angles(0, math.pi / 2, 0)
		)
	end
	local tank = newPart(Vector3.new(0.9, 0.8, 1.1), DARK, Enum.Material.SmoothPlastic)
	weldPart(weapon, handle, tank, CFrame.new(0, 0.85, 0.5))
	local coil = newPart(Vector3.new(0.12, 0.12, 1.8), CYAN, Enum.Material.Neon)
	weldPart(weapon, handle, coil, CFrame.new(0.4, 0.15, -0.3))
	local coil2 = coil:Clone()
	weldPart(weapon, handle, coil2, CFrame.new(-0.4, 0.15, -0.3))
	local core = newPart(Vector3.one * 0.3, WHITE, Enum.Material.Neon, Enum.PartType.Ball)
	weldPart(weapon, handle, core, CFrame.new(MUZZLE))
	local light = Instance.new("PointLight")
	light.Color = CYAN
	light.Brightness = 0
	light.Range = 6
	light.Shadows = false
	light.Parent = core

	weapon.Parent = run.Model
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
			run.Core.Size = Vector3.one * (0.3 + 3.2 * ease)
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
			run.Weld.C0 = GRIP * CFrame.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0)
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

-- ───────────── barrage (pooled, one RenderStepped loop, no per-frame instance creation) ─────────────
-- Kinds: tracer (a shot flying from the sky dome to its ground point, arrives exactly at the landing time),
-- warn (telegraph ring that closes in), boom (blast sphere), streak (cosmetic sky streaks that fill the screen;
-- they never touch the ground, so they cannot be mistaken for a damaging shot).
local POOL = 150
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
	Size: number,
	Color: Color3,
}
local live: { Fxe } = {}
local loopConn: RBXScriptConnection? = nil
local barrages: { [Model]: { Untill: number, Center: Vector3, Radius: number, Next: number } } = {}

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

local function release(e: Fxe)
	e.Part.Transparency = 1
	e.Part.CFrame = CFrame.new(0, -500, 0)
	table.insert(free, e.Part)
end

local function spawnFx(
	kind: string,
	a: Vector3,
	b: Vector3,
	dur: number,
	size: number,
	color: Color3,
	shape: Enum.PartType
): Fxe?
	ensurePool()
	local p = table.remove(free)
	if not p then
		return nil -- pool exhausted: drop the cosmetic, never allocate more
	end
	p.Shape = shape
	p.Color = color
	local e: Fxe = {
		Kind = kind,
		Part = p,
		T0 = os.clock(),
		Dur = dur,
		A = a,
		B = b,
		Size = size,
		Color = color,
	}
	table.insert(live, e)
	return e
end

local lastShake = 0
local boomCount = 0
local function stepFx(now: number)
	for i = #live, 1, -1 do
		local e = live[i]
		local u = (now - e.T0) / e.Dur
		local p = e.Part
		if u >= 1 then
			if e.Kind == "tracer" then
				-- arrival: blast sphere + warn removal handled by their own entries; spawn the boom here
				local bm = spawnFx("boom", e.B, e.B, 0.38, e.Size, e.Color, Enum.PartType.Ball)
				if bm then
					bm.Part.Transparency = 0.2
				end
				boomCount += 1
				if boomCount % 3 == 0 and distanceTo(e.B) < 90 then
					playSound("GunFire", p, 0.25, 1.5 + math.random() * 0.8)
				end
				if now - lastShake > 0.14 and distanceTo(e.B) < 28 then
					lastShake = now
					shake(e.B, 0.55)
				end
			end
			release(e)
			table.remove(live, i)
		elseif e.Kind == "tracer" then
			local pos = e.A:Lerp(e.B, u * u) -- accelerates into the ground
			local dir = (e.B - e.A).Unit
			p.Size = Vector3.new(0.7, 0.7, 11)
			p.CFrame = CFrame.lookAt(pos, pos + dir)
			p.Transparency = 0.05
		elseif e.Kind == "streak" then
			local pos = e.A:Lerp(e.B, u)
			local dir = (e.B - e.A).Unit
			p.Size = Vector3.new(0.35, 0.35, 16)
			p.CFrame = CFrame.lookAt(pos, pos + dir)
			p.Transparency = 0.2 + 0.8 * u * u
		elseif e.Kind == "warn" then
			local d = e.Size * 2 * (1.7 - 0.7 * u)
			p.Size = Vector3.new(0.15, d, d)
			p.CFrame = CFrame.new(e.A + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			p.Transparency = 0.7 - 0.35 * u
		else -- boom
			local d = e.Size * 2 * (0.4 + 0.9 * math.sqrt(u))
			p.Size = Vector3.one * d
			p.CFrame = CFrame.new(e.A + Vector3.new(0, d * 0.25, 0))
			p.Transparency = 0.2 + 0.8 * u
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
		-- sky streaks around the viewer: fills the screen without any gameplay meaning
		for model, b in barrages do
			if now > b.Untill or not model.Parent then
				barrages[model] = nil
			elseif now >= b.Next then
				b.Next = now + (if reducedFlash() then 0.12 else 0.045)
				local cam = Workspace.CurrentCamera
				if cam and (cam.CFrame.Position - b.Center).Magnitude < b.Radius + 60 then
					local c = cam.CFrame.Position
					local ang = math.random() * math.pi * 2
					local r = 25 + math.random() * 55
					local start = c
						+ Vector3.new(math.cos(ang) * r, 18 + math.random() * 50, math.sin(ang) * r)
					local ang2 = ang + (math.random() - 0.5) * 1.2
					local stop2 = Vector3.new(
						c.X + math.cos(ang2) * r * 0.5,
						c.Y + 4 + math.random() * 22,
						c.Z + math.sin(ang2) * r * 0.5
					)
					local col = if math.random() < 0.5 then CYAN else WHITE
					spawnFx("streak", start, stop2, 0.28, 1, col, Enum.PartType.Block)
				end
			end
		end
		if next(barrages) == nil and #live == 0 and loopConn then
			loopConn:Disconnect()
			loopConn = nil
		end
	end)
end

local function addVolley(points: { Vector3 }, landTime: number)
	if distanceTo(points[1] or Vector3.zero) > 200 then
		return
	end
	ensureLoop()
	local delay = math.max(landTime - Workspace:GetServerTimeNow(), 0.12)
	for _, pt in points do
		local radius = cfg.BlastRadius
		spawnFx("warn", pt, pt, delay, radius, Color3.fromRGB(255, 90, 70), Enum.PartType.Cylinder)
		-- from a random point of the sky dome around the target
		local ang = math.random() * math.pi * 2
		local from = pt
			+ Vector3.new(
				math.cos(ang) * (35 + math.random() * 55),
				55 + math.random() * 55,
				math.sin(ang) * (35 + math.random() * 55)
			)
		local color = if math.random() < 0.5 then CYAN else WHITE
		spawnFx("tracer", from, pt, delay, radius, color, Enum.PartType.Block)
	end
end

local function startBarrage(model: Model, center: Vector3, seconds: number, radius: number)
	ensureLoop()
	barrages[model] =
		{ Untill = os.clock() + seconds + 0.5, Center = center, Radius = radius, Next = 0 }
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
	local core = run.Core
	if core then
		core.Size = Vector3.one * 4.2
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
			core.Size = Vector3.one * 6
			TweenService:Create(core, TweenInfo.new(0.2), { Transparency = 1 }):Play()
		end
	end)
end

stages.Barrage = function(model, root, seconds, radius)
	local run = runs[model]
	local pos = if run then muzzlePos(run) else nil
	if run then
		stop(model, "GunCharge")
		play(model, "GunFire")
		task.delay(0.3, function()
			if runs[model] == run then
				play(model, "GunCharge") -- keeps the weapon raised, shaking, for the whole barrage
			end
		end)
		if run.Light then
			run.Light.Brightness = 10
		end
		restoreFov(run)
	end
	local at = pos or root.Position
	playSound("GunFire", root, 1, 1)
	shake(at, 4)
	if model == player.Character then
		ImpactFrame.FovPunch(if reducedShake() then 2 else 8, 0.4)
	end
	local burst = effectPart(at, Vector3.one * 2, WHITE, Enum.PartType.Ball)
	TweenService:Create(burst, TweenInfo.new(0.3), { Size = Vector3.one * 9, Transparency = 1 })
		:Play()
	Debris:AddItem(burst, 0.35)
	startBarrage(model, root.Position, seconds :: number, radius :: number)
end

stages.Volley = function(_model, _root, points, landTime)
	if type(points) == "table" and type(landTime) == "number" then
		addVolley(points :: { Vector3 }, landTime)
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
