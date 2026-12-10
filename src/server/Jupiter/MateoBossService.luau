--!strict
-- BOSS MATEO O ALGO, "THE POSSESSED KEYMASTER" (raid boss). A gigantic corrupted ASTRONAUT controlled by Joe's keys.
-- LORE (binding): no katana, no samurai armor, no sword attacks here. His power is keys and gravity; the samurai is
-- the separate playable Mateo (Abilities/mateo). He must never be revealed as "Joe" in this module: the possession
-- is only hinted (a distorted silhouette) until the ending cinematic.
--
-- Server-authoritative: boss health, phases, every attack's timing and damage. Clients only draw telegraphs/FX
-- (JupiterRemotes.Fx "Telegraph" / "Boss" events). Poses are driven through Motor6D.Transform (no animation assets
-- exist yet; see docs/jupiter-2011.md "Blockers"). Boss uses the normal combat pipeline: players hit him with their
-- real moves (ApplyHit), he is Heavy (poise: damage only, never stunned, so no stun-lock) and has HitReach for his size.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Jupiter.JupiterEventConfig)
local EventRules = require(Shared.Jupiter.EventRules)
local BossRules = require(Shared.Jupiter.BossRules)
local CombatService = require("../Combat/CombatService")
local Remotes = require("./JupiterRemotes")
local World = require("./JupiterWorldService")
local Props = require("./Props")
local Infected = require("./KeyInfectedService")
local Objectives = require("./ObjectiveService")

type Entity = CombatService.Entity

export type Context = {
	Running: () -> boolean,
	Alive: () -> { Entity },
	Count: () -> number,
	Revive: () -> (),
}

local B = Config.Boss
local D = B.Damage
local Fx = Remotes.Fx

local MateoBossService = {}

local model: Model? = nil
local ent: Entity? = nil
local motors: { [string]: Motor6D } = {}
local poseTarget: { [string]: CFrame } = {}
local poseCurrent: { [string]: CFrame } = {}
local poseRate = 8
local walking = false
local walkSpeed = 0
local poseToken = 0
local damageBy: { [Player]: number } = {}
local projectiles: {
	{
		Id: number,
		Origin: Vector3,
		Dir: Vector3,
		Speed: number,
		Born: number,
		Life: number,
		Damage: number,
	}
} =
	{}
local projectileId = 100000
local levitating = false

local function now(): number
	return os.clock()
end
local function bossFx(...: any)
	Fx:FireAllClients("Boss", ...)
end
local function floorY(): number
	return World.ArenaCenter.Y + 2
end
local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- ───────────── model ─────────────

local function weld(body: BasePart, instance: Instance)
	local parts = instance:GetDescendants()
	table.insert(parts, instance) -- the instance itself too (GetDescendants excludes it)
	for _, d in parts do
		if d:IsA("BasePart") and d ~= body then
			d.Anchored = false
			d.Massless = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = body
			w.Part1 = d
			w.Parent = d
		end
	end
end

local function block(
	m: Model,
	body: BasePart,
	name: string,
	size: Vector3,
	off: CFrame,
	color: Color3,
	mat: Enum.Material,
	neon: boolean?,
	shape: Enum.PartType?
): Part
	local p = Props.part(
		m,
		name,
		size,
		body.CFrame * off,
		color,
		mat,
		{ Neon = neon, Shape = shape, Deco = true }
	)
	weld(body, p)
	return p
end

-- A hub part joined to `body` by a Motor6D that clients spin locally (tag JupiterMotor, attrs Axis/Speed).
local function spinner(
	m: Model,
	body: BasePart,
	name: string,
	c0: CFrame,
	axis: string,
	speed: number
): BasePart
	local hub = Props.part(
		m,
		name,
		Vector3.one,
		body.CFrame * c0,
		Props.BLACK,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1, Deco = true }
	)
	hub.Massless = true
	hub.Anchored = false -- an anchored hub would pin the whole boss assembly in place
	local mo = Instance.new("Motor6D")
	mo.Name = name .. "Motor"
	mo.Part0 = body
	mo.Part1 = hub
	mo.C0 = c0
	mo:SetAttribute("Axis", axis)
	mo:SetAttribute("Speed", speed)
	CollectionService:AddTag(mo, "JupiterMotor")
	mo.Parent = hub
	return hub
end

local function buildModel(): Model?
	local desc = Instance.new("HumanoidDescription")
	local suit = Color3.fromRGB(226, 224, 218)
	desc.HeadColor, desc.TorsoColor, desc.LeftArmColor, desc.RightArmColor, desc.LeftLegColor, desc.RightLegColor =
		suit, suit, suit, suit, suit, suit
	local ok, m = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not m then
		warn("[Jupiter] boss model failed: " .. tostring(m))
		return nil
	end
	m.Name = "MateoBoss"
	local torso = m:FindFirstChild("UpperTorso") :: BasePart
	local lower = m:FindFirstChild("LowerTorso") :: BasePart
	local head = m:FindFirstChild("Head") :: BasePart
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.Material = Enum.Material.Fabric
			if d.Name:find("Hand") or d.Name:find("Foot") then
				d.Color = Color3.fromRGB(120, 122, 130)
			end
		end
	end
	for _, d in m:GetDescendants() do
		if d:IsA("Decal") or d:IsA("Shirt") or d:IsA("Pants") then
			d.Transparency = 1
		end
	end
	-- the possessed astronaut has lost his helmet: a fat, bald head with a double chin and KEYHOLE eyes
	local SKIN = Color3.fromRGB(222, 182, 150)
	local SKIN_DARK = Color3.fromRGB(204, 162, 132)
	head.Color = SKIN
	head.Material = Enum.Material.SmoothPlastic
	block(
		m,
		head,
		"Skull",
		Vector3.new(2.25, 2.15, 2.2),
		CFrame.new(0, 0.12, 0),
		SKIN,
		Enum.Material.SmoothPlastic,
		false,
		Enum.PartType.Ball
	)
	block(
		m,
		head,
		"Jowl",
		Vector3.new(2.15, 1.15, 1.9),
		CFrame.new(0, -0.7, -0.12),
		SKIN_DARK,
		Enum.Material.SmoothPlastic,
		false,
		Enum.PartType.Ball
	)
	block(
		m,
		head,
		"DoubleChin",
		Vector3.new(1.75, 0.85, 1.55),
		CFrame.new(0, -1.18, -0.2),
		SKIN_DARK,
		Enum.Material.SmoothPlastic,
		false,
		Enum.PartType.Ball
	)
	block(
		m,
		head,
		"Chin",
		Vector3.new(1.3, 0.7, 1.1),
		CFrame.new(0, -1.5, -0.3),
		SKIN,
		Enum.Material.SmoothPlastic,
		false,
		Enum.PartType.Ball
	)
	block(
		m,
		head,
		"SuitCollar",
		Vector3.new(3, 0.5, 3),
		CFrame.new(0, -1.95, 0.1),
		Color3.fromRGB(120, 118, 112),
		Enum.Material.Metal,
		false,
		Enum.PartType.Cylinder
	).CFrame = head.CFrame
		* CFrame.new(0, -1.95, 0.1)
		* CFrame.Angles(0, 0, math.rad(90))
	block(
		m,
		head,
		"Brow",
		Vector3.new(1.9, 0.28, 0.5),
		CFrame.new(0, 0.55, -0.95) * CFrame.Angles(math.rad(-12), 0, 0),
		Props.BLACK,
		Enum.Material.SmoothPlastic
	)
	for _, side in { -1, 1 } do
		-- a glowing golden keyhole (round head over a narrow slot) that burns through each eye
		local round = block(
			m,
			head,
			"Eye",
			Vector3.new(0.18, 0.18, 0.1),
			CFrame.new(side * 0.31, 0.78, -0.96),
			Props.GOLD,
			Enum.Material.Neon,
			true,
			Enum.PartType.Ball
		)
		local slot = block(
			m,
			head,
			"EyeSlot",
			Vector3.new(0.07, 0.2, 0.1),
			CFrame.new(side * 0.31, 0.64, -0.96),
			Props.GOLD,
			Enum.Material.Neon,
			true
		)
		for _, eye in { round, slot } do
			eye:SetAttribute("BossEye", true)
			eye.Transparency = 1 -- lit by the intro: his eyes turn into keyholes
		end
		local l = Instance.new("PointLight")
		l.Color = Props.GOLD
		l.Range = 18
		l.Brightness = 0
		l.Parent = round
	end
	local mouth = block(
		m,
		head,
		"Mouth",
		Vector3.new(0.95, 0.12, 0.3),
		CFrame.new(0, -0.55, -1.0),
		Props.BLACK,
		Enum.Material.SmoothPlastic,
		false,
		Enum.PartType.Ball
	)
	mouth:SetAttribute("BossMouth", true)
	-- the fat belly of the suit
	block(
		m,
		lower,
		"Belly",
		Vector3.new(4.6, 3.6, 3.4),
		CFrame.new(0, 0.55, -0.55),
		Color3.fromRGB(176, 172, 164),
		Enum.Material.Metal,
		false,
		Enum.PartType.Ball
	)
	block(
		m,
		lower,
		"BellySeam",
		Vector3.new(4.5, 0.18, 3.3),
		CFrame.new(0, 0.85, -0.55),
		Props.BLACK,
		Enum.Material.Metal,
		false,
		Enum.PartType.Ball
	)
	-- heavy armor plates over the suit
	block(
		m,
		torso,
		"ChestPlate",
		Vector3.new(2.3, 1.6, 0.5),
		CFrame.new(0, 0.2, -0.75),
		Props.STONE,
		Enum.Material.Metal
	)
	block(
		m,
		torso,
		"ChestGold",
		Vector3.new(1.6, 0.18, 0.3),
		CFrame.new(0, 0.2, -1.05),
		Props.GOLD,
		Enum.Material.Neon,
		true
	)
	for _, side in { -1, 1 } do
		block(
			m,
			torso,
			"Pauldron",
			Vector3.new(1.4, 0.9, 1.5),
			CFrame.new(side * 1.5, 0.85, 0),
			Props.STONE,
			Enum.Material.Metal
		)
		local arm =
			m:FindFirstChild(if side < 0 then "LeftLowerArm" else "RightLowerArm") :: BasePart
		block(
			m,
			arm,
			"Gauntlet",
			Vector3.new(1.3, 1.2, 1.3),
			CFrame.new(0, -0.1, 0),
			Props.BLACK,
			Enum.Material.Metal
		)
		local leg =
			m:FindFirstChild(if side < 0 then "LeftLowerLeg" else "RightLowerLeg") :: BasePart
		block(
			m,
			leg,
			"ShinPlate",
			Vector3.new(1.1, 1.6, 1.2),
			CFrame.new(0, -0.1, -0.1),
			Props.BLACK,
			Enum.Material.Metal
		)
	end
	-- life-support pack on the back with the key ring behind it
	block(
		m,
		torso,
		"BackPack",
		Vector3.new(1.9, 2.2, 1),
		CFrame.new(0, 0.2, 1),
		Color3.fromRGB(54, 54, 60),
		Enum.Material.Metal
	)
	block(
		m,
		lower,
		"Belt",
		Vector3.new(2.1, 0.35, 1.2),
		CFrame.new(0, 0.3, 0),
		Props.GOLD,
		Enum.Material.Metal
	)
	-- black corruption creeping over the suit: revealed phase by phase (BossCrack attr = phase that reveals it)
	for i = 1, 9 do
		local phase = if i <= 3 then 1 else (if i <= 6 then 2 else 3)
		local c = block(
			m,
			if i % 2 == 0 then torso else lower,
			"Corruption",
			Vector3.new(0.12, 0.9 + (i % 3) * 0.4, 0.12),
			CFrame.new(math.cos(i * 1.9) * 0.8, 0.2, -0.78) * CFrame.Angles(0, 0, i * 0.7),
			Props.BLACK,
			Enum.Material.Neon,
			true
		)
		c.Color = Props.BLACK
		c:SetAttribute("BossCrack", phase)
		c.Transparency = if phase == 1 then 0.35 else 1
	end
	-- the supernatural ring of keys behind his back + two orbit rings of keys
	local ring = spinner(m, torso, "KeyRingHub", CFrame.new(0, 0.6, 3.4), "Z", 18)
	for i = 1, 28 do
		-- a thin ring of glowing segments (a solid disc read as a giant gold dartboard)
		local a = (i / 28) * math.pi * 2
		local seg = Props.part(
			m,
			"RingHalo",
			Vector3.new(0.3, 0.3, 2.1),
			ring.CFrame
				* CFrame.new(math.cos(a) * 5.1, math.sin(a) * 5.1, 0)
				* CFrame.Angles(0, 0, a),
			Props.GOLD,
			nil,
			{ Neon = true, Deco = true }
		)
		local at = Vector3.new(math.cos(a) * 5.1, math.sin(a) * 5.1, 0)
		seg.CFrame = ring.CFrame * CFrame.lookAt(at, at + Vector3.new(-math.sin(a), math.cos(a), 0))
		weld(ring, seg)
	end
	for i = 1, 14 do
		local a = (i / 14) * math.pi * 2
		local k = Props.key(
			m,
			"RingKey",
			ring.CFrame
				* CFrame.new(math.cos(a) * 5.4, math.sin(a) * 5.4, 0)
				* CFrame.Angles(0, 0, a - math.pi / 2),
			0.55,
			false
		)
		weld(ring, k)
	end
	local ring2 = spinner(m, torso, "OrbitHubA", CFrame.new(0, 0.2, 0), "Y", -40)
	local ring3 = spinner(m, torso, "OrbitHubB", CFrame.new(0, 1.6, 0), "Y", 55)
	for i = 1, 8 do
		local a = (i / 8) * math.pi * 2
		local k = Props.key(
			m,
			"OrbitKey",
			ring2.CFrame
				* CFrame.new(math.cos(a) * 4.2, 0, math.sin(a) * 4.2)
				* CFrame.Angles(math.rad(90), a, 0),
			0.4,
			false
		)
		weld(ring2, k)
		local k2 = Props.key(
			m,
			"OrbitKey",
			ring3.CFrame
				* CFrame.new(math.cos(a + 0.4) * 3, 0, math.sin(a + 0.4) * 3)
				* CFrame.Angles(math.rad(90), a, 0),
			0.3,
			false
		)
		weld(ring3, k2)
	end
	-- gravity distortion + corrupted energy (enabled by the phases)
	local erupt = Instance.new("ParticleEmitter")
	erupt.Name = "Erupt"
	erupt.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	erupt.Color = ColorSequence.new(Props.GOLD, Props.BLACK)
	erupt.LightEmission = 0.7
	erupt.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0) })
	erupt.Lifetime = NumberRange.new(0.8, 1.6)
	erupt.Rate = 40
	erupt.Speed = NumberRange.new(6, 14)
	erupt.SpreadAngle = Vector2.new(180, 180)
	erupt.Enabled = false
	erupt.Parent = torso
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Particles"
	dust.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	dust.Color = ColorSequence.new(Props.GOLD)
	dust.Size = NumberSequence.new(0.8)
	dust.Rate = 6
	dust.Lifetime = NumberRange.new(1, 2)
	dust.Speed = NumberRange.new(1, 3)
	dust.LightEmission = 1
	dust.Parent = torso
	return m -- scaled in Spawn once parented (ScaleTo on an unparented model is applied twice)
end

-- ───────────── poses (Motor6D.Transform) ─────────────

local function rad(x: number): number
	return math.rad(x)
end
local A = CFrame.Angles

local POSES: { [string]: { [string]: CFrame } } = {
	idle = {},
	raise = {
		RightShoulder = A(rad(165), 0, 0),
		RightElbow = A(rad(10), 0, 0),
		Waist = A(rad(-8), 0, 0),
	},
	slamUp = {
		RightShoulder = A(rad(170), 0, 0),
		LeftShoulder = A(rad(170), 0, 0),
		Waist = A(rad(-18), 0, 0),
		Neck = A(rad(12), 0, 0),
	},
	slamDown = {
		RightShoulder = A(rad(25), 0, 0),
		LeftShoulder = A(rad(25), 0, 0),
		Waist = A(rad(26), 0, 0),
		Neck = A(rad(-10), 0, 0),
	},
	sweepWind = {
		RightShoulder = A(rad(75), 0, rad(70)),
		RightElbow = A(rad(20), 0, 0),
		Waist = A(0, rad(40), 0),
	},
	sweepEnd = { RightShoulder = A(rad(80), 0, rad(-40)), Waist = A(0, rad(-45), 0) },
	reach = {
		RightShoulder = A(rad(95), 0, 0),
		RightElbow = A(rad(5), 0, 0),
		Waist = A(rad(6), 0, 0),
	},
	lookUp = {
		Neck = A(rad(42), 0, 0),
		Waist = A(rad(-14), 0, 0),
		RightShoulder = A(0, 0, rad(25)),
		LeftShoulder = A(0, 0, rad(-25)),
	},
	holdHead = {
		RightShoulder = A(rad(125), 0, 0),
		LeftShoulder = A(rad(125), 0, 0),
		RightElbow = A(rad(115), 0, 0),
		LeftElbow = A(rad(115), 0, 0),
		Neck = A(rad(-18), 0, 0),
		Waist = A(rad(20), 0, 0),
	},
	levitate = {
		RightShoulder = A(0, 0, rad(75)),
		LeftShoulder = A(0, 0, rad(-75)),
		RightKnee = A(rad(-20), 0, 0),
		LeftKnee = A(rad(-10), 0, 0),
		Neck = A(rad(25), 0, 0),
		Waist = A(rad(-10), 0, 0),
	},
	kneel = {
		RightHip = A(rad(-15), 0, 0),
		RightKnee = A(rad(-105), 0, 0),
		LeftHip = A(rad(88), 0, 0),
		LeftKnee = A(rad(-88), 0, 0),
		Waist = A(rad(32), 0, 0),
		Neck = A(rad(-30), 0, 0),
		RightShoulder = A(rad(12), 0, 0),
		LeftShoulder = A(rad(18), 0, 0),
	},
	writeReach = {
		RightHip = A(rad(-15), 0, 0),
		RightKnee = A(rad(-105), 0, 0),
		LeftHip = A(rad(88), 0, 0),
		LeftKnee = A(rad(-88), 0, 0),
		Waist = A(rad(46), 0, 0),
		Neck = A(rad(-35), 0, 0),
		RightShoulder = A(rad(78), 0, 0),
		RightElbow = A(rad(8), 0, 0),
		LeftShoulder = A(rad(14), 0, 0),
	},
	limp = {
		RightHip = A(rad(-15), 0, 0),
		RightKnee = A(rad(-105), 0, 0),
		LeftHip = A(rad(88), 0, 0),
		LeftKnee = A(rad(-88), 0, 0),
		Waist = A(rad(52), 0, 0),
		Neck = A(rad(-40), 0, 0),
		RightShoulder = A(rad(40), 0, 0),
		LeftShoulder = A(rad(8), 0, 0),
	},
	roar = {
		RightShoulder = A(rad(40), 0, rad(40)),
		LeftShoulder = A(rad(40), 0, rad(-40)),
		Neck = A(rad(30), 0, 0),
		Waist = A(rad(-22), 0, 0),
	},
}

local function setPose(name: string, rate: number?)
	table.clear(poseTarget)
	for k, v in POSES[name] or {} do
		poseTarget[k] = v
	end
	poseRate = rate or 8
end

local function startPoseLoop(m: Model, hum: Humanoid)
	poseToken += 1
	local token = poseToken
	task.spawn(function()
		local last = now()
		local cycle = 0
		local prevSign = 1
		while token == poseToken and m.Parent do
			task.wait(1 / 30)
			local t = now()
			local dt = t - last
			last = t
			local speed = if walking then walkSpeed else 0
			cycle += dt * speed * 0.16
			local swing = math.sin(cycle * math.pi * 2)
			local amp = math.clamp(speed / 12, 0, 1)
			local breathe = math.sin(t * 1.4) * 0.02
			local lev = levitating
			for name, mo in motors do
				local goal = poseTarget[name] or CFrame.identity
				if not lev and amp > 0 then
					if name == "RightHip" then
						goal = A(swing * 0.55 * amp, 0, 0)
					elseif name == "LeftHip" then
						goal = A(-swing * 0.55 * amp, 0, 0)
					elseif name == "RightKnee" then
						goal = A(math.max(0, -swing) * 0.7 * amp, 0, 0)
					elseif name == "LeftKnee" then
						goal = A(math.max(0, swing) * 0.7 * amp, 0, 0)
					elseif name == "Waist" and poseTarget.Waist == nil then
						goal = A(0, 0, swing * 0.06 * amp)
					elseif name == "RightShoulder" and poseTarget.RightShoulder == nil then
						goal = A(-swing * 0.35 * amp, 0, 0)
					elseif name == "LeftShoulder" and poseTarget.LeftShoulder == nil then
						goal = A(swing * 0.35 * amp, 0, 0)
					end
				end
				if name == "Waist" and poseTarget.Waist == nil then
					goal = goal * A(breathe, 0, 0)
				end
				local cur = poseCurrent[name] or CFrame.identity
				cur = cur:Lerp(goal, 1 - math.exp(-dt * poseRate))
				poseCurrent[name] = cur
				mo.Transform = cur
			end
			-- heavy footsteps: a camera thump each time the sign of the stride flips
			local sign = if swing >= 0 then 1 else -1
			if amp > 0.3 and sign ~= prevSign and not lev then
				Fx:FireAllClients("Shake", 0.22, 0.35, hum.RootPart and hum.RootPart.Position)
			end
			prevSign = sign
		end
	end)
end

-- ───────────── damage helpers ─────────────

local function bossAlive(): boolean
	return ent ~= nil and ent.Alive and model ~= nil and model.Parent ~= nil
end

local function strike(target: Entity, base: number, kind: string, extra: { [string]: any }?)
	local e = ent
	if not e or not target.Alive then
		return
	end
	local dir = flat(target.Root.Position - e.Root.Position)
	dir = if dir.Magnitude > 0.1 then dir.Unit else Vector3.zAxis
	local spec: any = {
		Base = base * Config.Scaling.BossDamageScale,
		Direction = dir,
		Kind = kind,
		Strength = 1,
		Uncounterable = true,
		Hitstun = 0.5,
		Velocity = dir * 30 + Vector3.new(0, 10, 0),
		PushTime = 0.3,
		Bonus = 0,
	}
	if extra then
		for k, v in extra do
			spec[k] = v
		end
	end
	CombatService.ApplyHit(e, target, spec)
end

local function groundHit(
	center: Vector3,
	radius: number,
	base: number,
	kind: string,
	ctx: Context,
	extra: { [string]: any }?
)
	for _, t in ctx.Alive() do
		local p = t.Root.Position
		if flat(p - center).Magnitude <= radius and p.Y - floorY() < 12 then
			strike(t, base, kind, extra)
		end
	end
end

local function wait(ctx: Context, seconds: number): boolean
	local t0 = now()
	while now() - t0 < seconds do
		if not ctx.Running() or not bossAlive() then
			return false
		end
		task.wait(0.05)
	end
	return ctx.Running() and bossAlive()
end

local function shake(amount: number, seconds: number, pos: Vector3?)
	Fx:FireAllClients("Shake", amount, seconds, pos)
end

local function face(target: Vector3)
	local e = ent
	if not e then
		return
	end
	local p = e.Root.Position
	local look = Vector3.new(target.X, p.Y, target.Z)
	if (look - p).Magnitude > 0.5 then
		e.Root.CFrame = CFrame.lookAt(p, look)
	end
end

local function fireKey(origin: Vector3, dir: Vector3, damage: number, speed: number, life: number)
	if #projectiles >= 30 then
		return
	end
	projectileId += 1
	table.insert(projectiles, {
		Id = projectileId,
		Origin = origin,
		Dir = dir.Unit,
		Speed = speed,
		Born = now(),
		Life = life,
		Damage = damage,
	})
	Fx:FireAllClients("Projectile", projectileId, origin, dir.Unit, speed, life, "key")
end

-- ───────────── target selection ─────────────

local function pickTarget(ctx: Context): Entity?
	local list = ctx.Alive()
	if #list == 0 or not ent then
		return nil
	end
	local mode = BossRules.TargetMode(math.random())
	if mode == "Random" then
		return list[math.random(1, #list)]
	elseif mode == "TopDamage" then
		local best, bestV = nil, -1
		for _, t in list do
			local v = if t.Player then (damageBy[t.Player] or 0) else 0
			if v > bestV then
				best, bestV = t, v
			end
		end
		return best
	end
	local best, bestD = list[1], math.huge
	for _, t in list do
		local d = flat(t.Root.Position - ent.Root.Position).Magnitude
		if d < bestD then
			best, bestD = t, d
		end
	end
	return best
end

-- ───────────── attacks ─────────────

local function mouthOpen(open: boolean)
	local m = model
	if m then
		m:SetAttribute("MouthOpen", open)
	end
	local part = m and m:FindFirstChild("Mouth", true)
	if part and part:IsA("BasePart") then
		TweenService:Create(part, TweenInfo.new(if open then 0.25 else 0.35), {
			Size = if open then Vector3.new(1.05, 0.9, 0.5) else Vector3.new(0.95, 0.12, 0.3),
		}):Play()
	end
end

local attacks: { [string]: (ctx: Context, target: Entity, phase: number) -> () } = {}

attacks.KeyBarrage = function(ctx, target)
	local e = ent :: Entity
	face(target.Root.Position)
	setPose("reach", 12)
	local dir = flat(target.Root.Position - e.Root.Position).Unit
	Fx:FireAllClients("Telegraph", "Cone", e.Root.Position - Vector3.new(0, 14, 0), 90, 0.9, dir)
	if not wait(ctx, 0.9) then
		return
	end
	local origin = e.Root.Position + dir * 8 + Vector3.new(0, 8, 0)
	for i = -2, 2 do
		local d = CFrame.Angles(0, math.rad(i * 9), 0) * dir
		fireKey(origin, d + Vector3.new(0, -0.05, 0), D.KeyBarrage, 70, 2.2)
		if not wait(ctx, 0.08) then
			return
		end
	end
	wait(ctx, 0.3)
end

attacks.KeyFist = function(ctx, target)
	local e = ent :: Entity
	face(target.Root.Position)
	setPose("sweepWind", 6)
	local dir = flat(target.Root.Position - e.Root.Position).Unit
	local reach = B.MeleeReach
	Fx:FireAllClients("Telegraph", "Cone", e.Root.Position - Vector3.new(0, 14, 0), reach, 1.0, dir)
	if not wait(ctx, 1.0) then
		return
	end
	setPose("sweepEnd", 22)
	shake(0.5, 0.4, e.Root.Position)
	for _, t in ctx.Alive() do
		local off = flat(t.Root.Position - e.Root.Position)
		if
			off.Magnitude <= reach
			and off.Magnitude > 0.1
			and dir:Dot(off.Unit) > 0.25
			and t.Root.Position.Y - floorY() < 14
		then
			strike(t, D.KeyFist, "boss_fist", {
				Ragdoll = 0.9,
				Uncounterable = false,
				Velocity = dir * 46 + Vector3.new(0, 14, 0),
			})
		end
	end
	wait(ctx, 0.6)
end

attacks.GravitySlam = function(ctx)
	local e = ent :: Entity
	local radius = 36
	setPose("slamUp", 6)
	local center = flat(e.Root.Position) + Vector3.new(0, floorY(), 0)
	Fx:FireAllClients("Telegraph", "Circle", center + Vector3.new(0, 0.2, 0), radius, 1.5)
	if not wait(ctx, 1.5) then
		return
	end
	setPose("slamDown", 28)
	bossFx("Shockwave", center, radius, 0.6)
	shake(1.1, 0.8, center)
	groundHit(
		center,
		radius,
		D.GravitySlam,
		"boss_slam",
		ctx,
		{ Ragdoll = 1.2, Velocity = Vector3.new(0, 34, 0), Uncounterable = true }
	)
	wait(ctx, 0.4)
end

attacks.JudgmentKey = function(ctx, target)
	local e = ent :: Entity
	face(target.Root.Position)
	bossFx("Dim", 3.2)
	setPose("reach", 8)
	local dir = flat(target.Root.Position - e.Root.Position).Unit
	local origin = flat(e.Root.Position) + Vector3.new(0, floorY(), 0)
	local length, width = 260, 18
	Fx:FireAllClients("Telegraph", "Line", origin + Vector3.new(0, 0.3, 0), length, 2.2, dir, width)
	if not wait(ctx, 2.2) then
		return
	end
	bossFx("Wave", origin, dir, length, width, 520)
	shake(0.9, 0.7, origin)
	for _, t in ctx.Alive() do
		local rel = flat(t.Root.Position - origin)
		local along = rel:Dot(dir)
		local side = (rel - dir * along).Magnitude
		if
			along > 0
			and along < length
			and side <= width / 2
			and t.Root.Position.Y - floorY() < 10
		then
			strike(
				t,
				D.JudgmentKey,
				"boss_judgment",
				{ GuardBreak = true, Ragdoll = 1.6, Velocity = dir * 60 + Vector3.new(0, 20, 0) }
			)
		end
	end
	wait(ctx, 0.5)
end

local function arenaPoint(radius: number): Vector3
	local a = math.random() * math.pi * 2
	local r = math.sqrt(math.random()) * radius
	return World.ArenaCenter + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
end

attacks.ThousandKeyExecution = function(ctx, _, phase)
	local e = ent :: Entity
	setPose("raise", 6)
	bossFx("Dim", 4)
	local alive = ctx.Alive()
	local n = BossRules.ImpactCount(B.ExecutionImpacts, ctx.Count(), B.ExecutionCap)
	local points: { Vector3 } = {}
	for _, t in alive do
		table.insert(points, flat(t.Root.Position) + Vector3.new(0, floorY(), 0))
	end
	while #points < n do
		table.insert(points, arenaPoint(132))
	end
	-- the keys gather above the battlefield, then strike the marked points one after another
	bossFx("KeyRain", points, 0.12, "execution")
	local lead = 1.6
	for _, p in points do
		Fx:FireAllClients("Telegraph", "Circle", Vector3.new(p.X, floorY() + 0.2, p.Z), 9, lead)
	end
	if not wait(ctx, lead) then
		return
	end
	setPose("slamDown", 20)
	local step = if phase >= 3 then 0.08 else 0.12
	for _, p in points do
		groundHit(
			p,
			9,
			D.KeyExecution,
			"boss_execution",
			ctx,
			{ Ragdoll = 0.7, Velocity = Vector3.new(0, 24, 0) }
		)
		shake(0.25, 0.2, p)
		if not wait(ctx, step) then
			return
		end
	end
	wait(ctx, 0.5)
	_ = e
end

-- A few giant keys fall like meteors: marked circles first, then the keys come down one after another.
attacks.MeteorKeys = function(ctx, _, phase)
	local e = ent :: Entity
	setPose("raise", 6)
	local alive = ctx.Alive()
	local n = math.clamp(3 + ctx.Count() + (phase - 1), 3, 8)
	local points: { Vector3 } = {}
	for i = 1, n do
		-- about half land near a participant, the rest scatter around the boss: there is always room to dodge
		local p
		if i % 2 == 1 and #alive > 0 then
			local c = flat(alive[(i % #alive) + 1].Root.Position)
			p = c + Vector3.new(math.random(-9, 9), 0, math.random(-9, 9))
		else
			p = flat(e.Root.Position) + Vector3.new(math.random(-60, 60), 0, math.random(-20, 80))
		end
		table.insert(points, Vector3.new(p.X, floorY(), p.Z))
	end
	bossFx("KeyRain", points, 0.4, "meteor")
	for _, p in points do
		Fx:FireAllClients("Telegraph", "Circle", p + Vector3.new(0, 0.2, 0), 9, 1.8)
	end
	if not wait(ctx, 1.8) then
		return
	end
	setPose("slamDown", 20)
	for _, p in points do
		groundHit(
			p,
			9,
			D.KeyExecution * 0.7,
			"boss_meteor",
			ctx,
			{ Ragdoll = 0.7, Velocity = Vector3.new(0, 24, 0) }
		)
		shake(0.3, 0.25, p)
		if not wait(ctx, 0.4) then
			return
		end
	end
	wait(ctx, 0.4)
end

-- He opens his mouth and a stream of keys pours out toward the players (phase 2+: runner keys come out too).
attacks.KeySpit = function(ctx, target, phase)
	local e = ent :: Entity
	face(target.Root.Position)
	setPose("lookUp", 8)
	mouthOpen(true)
	shake(0.5, 1.2, e.Root.Position)
	if not wait(ctx, 0.9) then
		mouthOpen(false)
		return
	end
	local mouthPart = (model :: Model):FindFirstChild("Mouth", true) :: BasePart?
	local shots = 8 + phase * 2
	for _ = 1, shots do
		local t = target
		local from = if mouthPart
			then mouthPart.Position
			else e.Root.Position + Vector3.new(0, 20, 0)
		local aim = t.Root.Position + t.Root.AssemblyLinearVelocity * 0.35 - from
		local d = (CFrame.Angles(0, math.rad(math.random(-12, 12)), 0) * aim.Unit)
		fireKey(from, d, D.KeyBarrage, 60, 3)
		if not wait(ctx, 0.14) then
			mouthOpen(false)
			return
		end
	end
	if phase >= 2 then
		local room = Config.Scaling.MaxActiveEnemies - Infected.Count()
		local dir = flat(target.Root.Position - e.Root.Position)
		dir = if dir.Magnitude > 0.1 then dir.Unit else Vector3.zAxis
		local mult = EventRules.EnemyHealthMultiplier(Config.Scaling, ctx.Count())
		for i = 1, math.min(2, room) do
			local p = e.Root.Position
				+ dir * (26 + i * 5)
				+ Vector3.new(math.random(-6, 6), 0, math.random(-6, 6))
			Infected.Spawn("runner", Vector3.new(p.X, floorY() + 3, p.Z), mult, false)
		end
	end
	mouthOpen(false)
	wait(ctx, 0.5)
end

attacks.KeymastersArmy = function(ctx)
	local e = ent :: Entity
	setPose("slamUp", 8)
	if not wait(ctx, 0.9) then
		return
	end
	setPose("slamDown", 24)
	shake(0.8, 0.6, e.Root.Position)
	local count = math.clamp(
		B.ArmyBase + math.max(0, ctx.Count() - 1),
		1,
		Config.Scaling.MaxActiveEnemies - Infected.Count()
	)
	local portals = {}
	for i = 1, 4 do
		local a = (i / 4) * math.pi * 2 + math.random() * 0.4
		local pos = e.Root.Position + Vector3.new(math.cos(a) * 70, 0, math.sin(a) * 70)
		pos = Vector3.new(pos.X, floorY(), pos.Z)
		table.insert(portals, pos)
		bossFx("Portal", pos, 3.5)
	end
	if not wait(ctx, 1.2) then
		return
	end
	local mix = { "walker", "runner", "sentinel", "caster", "walker", "brute" }
	local mult = EventRules.EnemyHealthMultiplier(Config.Scaling, ctx.Count())
	for i = 1, count do
		Infected.Spawn(
			mix[(i % #mix) + 1],
			portals[(i % 4) + 1] + Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)),
			mult,
			true
		)
	end
	wait(ctx, 0.6)
end

attacks.OrbitalKeyRain = function(ctx)
	setPose("lookUp", 6)
	bossFx("Dim", 6)
	bossFx("Sky", "Rotate", 7)
	if not wait(ctx, 1.2) then
		return
	end
	local n = BossRules.ImpactCount(B.RainImpacts, ctx.Count(), B.RainCap)
	local points: { Vector3 } = {}
	local alive = ctx.Alive()
	for i = 1, n do
		-- a third of the impacts land near participants, the rest scatter: safe pockets always exist
		local p = if i % 3 == 0 and #alive > 0
			then flat(alive[(i % #alive) + 1].Root.Position) + Vector3.new(
				math.random(-14, 14),
				0,
				math.random(-14, 14)
			)
			else flat(arenaPoint(135))
		table.insert(points, Vector3.new(p.X, floorY(), p.Z))
	end
	for _, p in points do
		Fx:FireAllClients("Telegraph", "Circle", p + Vector3.new(0, 0.2, 0), 18, 1.8)
	end
	bossFx("KeyRain", points, 0.28, "orbital")
	if not wait(ctx, 1.8) then
		return
	end
	for _, p in points do
		bossFx("Crater", p, 18)
		shake(0.5, 0.4, p)
		groundHit(
			p,
			18,
			D.KeyRain,
			"boss_orbital",
			ctx,
			{ Ragdoll = 1.0, Velocity = Vector3.new(0, 30, 0) }
		)
		if not wait(ctx, 0.28) then
			return
		end
	end
	wait(ctx, 0.6)
end

attacks.GravitationalLockdown = function(ctx)
	local e = ent :: Entity
	local center = World.ArenaCenter
	setPose("reach", 6)
	bossFx("Lockdown", center, 190, B.LockdownSeconds)
	bossFx("Dim", B.LockdownSeconds + 1)
	local zone = B.LockdownRadius
	Fx:FireAllClients(
		"Telegraph",
		"Circle",
		center + Vector3.new(0, 2.4, 0),
		zone,
		B.LockdownSeconds + 0.6
	)
	local t0 = now()
	while now() - t0 < B.LockdownSeconds do
		if not ctx.Running() or not bossAlive() then
			return
		end
		for _, t in ctx.Alive() do
			local rel = flat(center - t.Root.Position)
			if rel.Magnitude > 4 then
				-- controlled pull: a short, bounded velocity push toward the centre (no physics forces)
				CombatService.Push(t, rel.Unit * B.LockdownPull, 0.28, false)
			end
		end
		task.wait(0.2)
	end
	setPose("slamUp", 10)
	if not wait(ctx, 0.5) then
		return
	end
	setPose("slamDown", 30)
	bossFx("Shockwave", center, zone, 0.7)
	shake(1.4, 1.0, center)
	groundHit(
		center,
		zone,
		D.Lockdown,
		"boss_lockdown",
		ctx,
		{ GuardBreak = true, Ragdoll = 1.5, Velocity = Vector3.new(0, 40, 0) }
	)
	wait(ctx, 0.5)
	_ = e
end

attacks.TheFinalExpedition = function(ctx)
	local e = ent :: Entity
	local m = model :: Model
	local center = World.ArenaCenter
	local warn = B.FinalWarnSeconds
	-- he rises while the sky darkens and thousands of keys assemble above the arena
	levitating = true
	setPose("levitate", 4)
	e.Humanoid.PlatformStand = true
	local rootCf = e.Root.CFrame
	e.Root.Anchored = true
	bossFx("Dim", warn + 3)
	bossFx("FinalExpedition", center, warn)
	Remotes.Event:FireAllClients(
		"Banner",
		"SEEK SHELTER IMMEDIATELY",
		"GET INSIDE A MARKED SHELTER"
	)
	Remotes.Event:FireAllClients("Transmission", "THE STRUCTURE IS COLLAPSING: ENTER A SHELTER")
	for i = 1, 20 do
		if not ctx.Running() or not bossAlive() then
			e.Root.Anchored = false
			levitating = false
			return
		end
		e.Root.CFrame = rootCf + Vector3.new(0, i * 2, 0)
		task.wait(0.1)
	end
	local alive = warn - 2
	if not wait(ctx, alive) then
		e.Root.Anchored = false
		levitating = false
		return
	end
	-- impact: anyone not under a shelter roof is eliminated; sheltered players are only thrown around
	bossFx("Flash", 0.8)
	shake(2.2, 1.6, center)
	bossFx("Shockwave", center, 230, 1.0)
	local shelters = CollectionService:GetTagged("JupiterShelter")
	for _, t in ctx.Alive() do
		local p = t.Root.Position
		local safe = false
		for _, s in shelters do
			local c = s:GetAttribute("Center") :: Vector3?
			local r = s:GetAttribute("Radius") :: number?
			if c and r and BossRules.InsideShelter(p.X, p.Y, p.Z, c.X, c.Y, c.Z, r) then
				safe = true
				break
			end
		end
		if safe then
			strike(
				t,
				1,
				"boss_final_sheltered",
				{ Hitstun = 0.8, Ragdoll = 0.5, Velocity = Vector3.new(0, 10, 0) }
			)
		else
			strike(t, D.FinalExpedition, "boss_final", { GuardBreak = true, Ragdoll = 2 })
		end
	end
	-- he settles back down
	for i = 20, 0, -2 do
		e.Root.CFrame = rootCf + Vector3.new(0, i * 2, 0)
		task.wait(0.05)
	end
	e.Root.Anchored = false
	e.Humanoid.PlatformStand = false
	levitating = false
	_ = m
end

-- ───────────── projectiles ─────────────

local function updateProjectiles(ctx: Context)
	local t = now()
	for i = #projectiles, 1, -1 do
		local p = projectiles[i]
		local age = t - p.Born
		if age >= p.Life then
			table.remove(projectiles, i)
		else
			local pos = p.Origin + p.Dir * (p.Speed * age)
			for _, tg in ctx.Alive() do
				if (tg.Root.Position + Vector3.new(0, 0.5, 0) - pos).Magnitude <= 4.5 then
					strike(tg, p.Damage, "boss_key", {
						Hitstun = 0.35,
						Velocity = p.Dir * 20 + Vector3.new(0, 4, 0),
						Uncounterable = false,
					})
					table.remove(projectiles, i)
					break
				end
			end
		end
	end
end

-- ───────────── phases ─────────────

local function setPhaseLook(phase: number)
	local m = model
	if not m then
		return
	end
	m:SetAttribute("Phase", phase)
	for _, d in m:GetDescendants() do
		local c = d:GetAttribute("BossCrack")
		if c and d:IsA("BasePart") then
			if (c :: number) <= phase then
				d.Transparency = if phase >= 3 then 0 else 0.15
				if phase >= 3 then
					d.Color = Props.GOLD
				end
			end
		end
	end
	local erupt = m:FindFirstChild("UpperTorso")
		and m.UpperTorso:FindFirstChild("Erupt") :: ParticleEmitter?
	if erupt then
		erupt.Enabled = phase >= 3
	end
end

local function transition(ctx: Context, phase: number)
	local e = ent :: Entity
	e.InvulnUntil = CombatService.Now() + 8
	projectiles = {}
	Remotes.Folder:SetAttribute("BossPhase", phase)
	if phase == 2 then
		setPose("roar", 10)
		bossFx("Phase", 2)
		bossFx("Flash", 0.6)
		shake(1.5, 1.2, e.Root.Position)
		bossFx("Shockwave", flat(e.Root.Position) + Vector3.new(0, floorY(), 0), 90, 0.8)
		setPhaseLook(2)
		Remotes.Event:FireAllClients(
			"Transmission",
			"HIS ARMOR IS CRACKING: GOLDEN CORRUPTION SPREADS"
		)
		wait(ctx, 2.5)
	else
		-- the possession: he stops, grips his helmet, a distorted silhouette stands behind him. NOT named here.
		setPose("holdHead", 5)
		bossFx("Phase", 3)
		bossFx("Possession", B.PossessionSeconds)
		shake(1.0, B.PossessionSeconds, e.Root.Position)
		Remotes.Event:FireAllClients("Transmission", "SOMETHING ELSE IS INSIDE HIM")
		wait(ctx, B.PossessionSeconds * 0.6)
		bossFx("Flash", 0.9)
		setPhaseLook(3)
		wait(ctx, B.PossessionSeconds * 0.4)
	end
	ctx.Revive()
	for _, t in ctx.Alive() do
		CombatService.Heal(t, t.MaxHealth * 0.35)
	end
	e.InvulnUntil = 0
	setPose("idle", 6)
end

-- ───────────── lifecycle ─────────────

-- contribution tracking: damage dealt to the boss per player (connected once)
CombatService.Hit.Event:Connect(function(attacker: Entity?, target: Entity, _spec: any, result: any)
	if target == ent and attacker and attacker.Player then
		damageBy[attacker.Player] = (damageBy[attacker.Player] or 0) + (result.Applied or 0)
	end
end)

function MateoBossService.Entity(): Entity?
	return ent
end

function MateoBossService.Model(): Model?
	return model
end

function MateoBossService.Exists(): boolean
	return model ~= nil and model.Parent ~= nil
end

-- True when `attacker` stands where the boss cannot reasonably be reached (outside the arena or high on scenery):
-- the combat gate vetoes those hits so nobody can cheese him from a safe spot.
function MateoBossService.IsUnreachable(attacker: Entity): boolean
	local p = attacker.Root.Position
	local c = World.ArenaCenter
	return flat(p - c).Magnitude > World.ArenaRadius + B.ArenaUnreachableMargin
		or p.Y - c.Y > B.MaxHeightAboveFloor
end

-- Creates the boss at the back of the Cathedral and registers him (not yet fighting).
function MateoBossService.Spawn(participants: number): boolean
	MateoBossService.Cleanup()
	local m = buildModel()
	if not m then
		return false
	end
	model = m
	local back = World.ArenaCenter + Vector3.new(0, 0, -112)
	m:PivotTo(CFrame.new(back + Vector3.new(0, 16, 0)) * CFrame.Angles(0, math.pi, 0)) -- faces the arena (+Z)
	m.Parent = Workspace
	m:ScaleTo(B.Scale)
	CollectionService:AddTag(m, "MateoModel") -- clients dress him in the Blender head and suit
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.RequiresNeck = false
	hum.WalkSpeed = B.WalkSpeed
	motors = {}
	for _, d in m:GetDescendants() do
		if d:IsA("Motor6D") and d.Name ~= "Root" and not d:GetAttribute("Axis") then
			motors[d.Name] = d
		end
	end
	local e = CombatService.Register(m, {})
	if not e then
		m:Destroy()
		model = nil
		return false
	end
	ent = e
	local hp = EventRules.BossHealth(Config.Scaling, participants)
	e.MaxHealth = hp
	hum.MaxHealth = hp
	CombatService.SetHealth(e, hp)
	e.Heavy = true
	e.HitReach = 5 * B.Scale * 0.9
	e.BaseSpeed = B.WalkSpeed
	CombatService.SetState(e, "Idle")
	e.InvulnUntil = math.huge -- invulnerable until the entrance finishes (cleared by Begin)
	m:SetAttribute("Boss", true)
	m:SetAttribute("Phase", 1)
	pcall(function()
		e.Root:SetNetworkOwner(nil)
	end)
	table.clear(poseTarget)
	table.clear(poseCurrent)
	table.clear(damageBy)
	projectiles = {}
	levitating = false
	startPoseLoop(m, hum)
	setPhaseLook(1)
	Remotes.Folder:SetAttribute("BossName", B.Name)
	Remotes.Folder:SetAttribute("BossTitle", B.Title)
	Remotes.Folder:SetAttribute("BossPhase", 1)
	Remotes.Folder:SetAttribute("BossHealth", 1)
	return true
end

-- The entrance: the boss walks out of the Cathedral dust toward the arena centre while clients run the cinematic.
-- Returns false if the run was cancelled meanwhile.
function MateoBossService.Entrance(ctx: Context): boolean
	local e = ent
	local m = model
	if not e or not m then
		return false
	end
	bossFx("Intro", Workspace:GetServerTimeNow(), B.IntroSeconds)
	local target = World.ArenaCenter + Vector3.new(0, 0, -40)
	if not wait(ctx, 7) then
		return false
	end
	walking, walkSpeed = true, B.WalkSpeed
	e.Humanoid:MoveTo(target)
	local t0 = now()
	while now() - t0 < 8 and (flat(e.Root.Position - target)).Magnitude > 8 do
		if not wait(ctx, 0.2) then
			return false
		end
	end
	walking = false
	e.Humanoid:MoveTo(e.Root.Position)
	for _, d in m:GetDescendants() do
		if d:GetAttribute("BossEye") and d:IsA("BasePart") then
			d.Transparency = 0
			local l = d:FindFirstChildOfClass("PointLight")
			if l then
				l.Brightness = 3
			end
		end
	end
	setPose("raise", 7)
	if not wait(ctx, 3) then
		return false
	end
	setPose("slamDown", 26)
	bossFx("Shockwave", flat(e.Root.Position) + Vector3.new(0, floorY(), 0), 120, 1.0)
	shake(1.8, 1.2, e.Root.Position)
	-- the entrance shockwave shoves everyone back but deals no damage
	for _, t in ctx.Alive() do
		local off = flat(t.Root.Position - e.Root.Position)
		local dir = if off.Magnitude > 0.1 then off.Unit else Vector3.zAxis
		CombatService.ApplyHit(e, t, {
			Base = 0,
			Direction = dir,
			Kind = "boss_entrance",
			Uncounterable = true,
			Strength = 1,
			Ragdoll = 1,
			Velocity = dir * 36 + Vector3.new(0, 14, 0),
			PushTime = 0.3,
		})
	end
	setPose("idle", 5)
	wait(ctx, 2)
	return true
end

-- The fight. Returns "Victory" | "Defeat" | "Stopped".
function MateoBossService.Run(ctx: Context): string
	local e = ent
	local m = model
	if not e or not m then
		return "Stopped"
	end
	e.InvulnUntil = 0
	Objectives.BeginWard(e, ctx.Alive)
	local phase = 1
	local lastUsed: { [string]: number } = {}
	local previous: string? = nil
	local nextAt = now() + 1.5
	local target: Entity? = nil
	local retargetAt = 0
	local lastPublished = -1.0
	while true do
		if not ctx.Running() then
			return "Stopped"
		end
		if not e.Alive then
			return "Victory"
		end
		local alive = ctx.Alive()
		if #alive == 0 then
			return "Defeat"
		end
		local frac = math.clamp(e.Health / e.MaxHealth, 0, 1)
		if math.abs(frac - lastPublished) > 0.002 then
			lastPublished = frac
			Remotes.Folder:SetAttribute("BossHealth", frac)
		end
		local newPhase = BossRules.PhaseFor(frac)
		if newPhase > phase then
			phase = newPhase
			transition(ctx, phase)
			nextAt = now() + 1.5
			continue
		end
		updateProjectiles(ctx)
		if now() >= retargetAt or not target or not target.Alive then
			target = pickTarget(ctx)
			retargetAt = now() + 4
		end
		local t = target
		if not t then
			task.wait(0.1)
			continue
		end
		local d = flat(t.Root.Position - e.Root.Position).Magnitude
		if now() < nextAt then
			-- between attacks: stalk the target (heavy, slow, never faster than WalkSpeed)
			if d > B.MeleeReach * 0.7 then
				walking, walkSpeed = true, B.WalkSpeed
				e.Humanoid:MoveTo(t.Root.Position)
			else
				walking = false
				e.Humanoid:MoveTo(e.Root.Position)
				face(t.Root.Position)
			end
			task.wait(0.1)
			continue
		end
		walking = false
		e.Humanoid:MoveTo(e.Root.Position)
		local pick = BossRules.Choose(phase, now(), lastUsed, previous, function(r)
			for _, a in alive do
				if flat(a.Root.Position - e.Root.Position).Magnitude <= r then
					return true
				end
			end
			return false
		end, math.random)
		if not pick then
			nextAt = now() + 0.5
			continue
		end
		previous = pick
		lastUsed[pick] = now()
		local fn = attacks[pick]
		fn(ctx, t, phase)
		setPose("idle", 6)
		local def = BossRules.Attacks[pick]
		nextAt = now() + def.Recovery + BossRules.GapSeconds(phase) * (0.8 + math.random() * 0.4)
		target = nil
		_ = m
	end
end

-- Dev: set the boss to a health fraction (and let the loop notice the phase change).
function MateoBossService.SetHealthFraction(frac: number)
	if ent and ent.Alive then
		CombatService.SetHealth(ent, ent.MaxHealth * math.clamp(frac, 0.01, 1))
	end
end

-- Developer: a real lethal hit through the combat core, so the fight ends exactly as it does for players.
function MateoBossService.Kill()
	if ent and ent.Alive then
		ent.InvulnUntil = 0
		ent.Protected = false
		CombatService.ApplyHit(
			nil,
			ent,
			{ Base = ent.MaxHealth * 2, Kind = "DevKill", Uncounterable = true }
		)
	end
end

function MateoBossService.Damage(): { [Player]: number }
	return damageBy
end

-- The boss falls: stand still, stop the pose loop's walk, keep the model for the ending cinematic.
function MateoBossService.Freeze()
	walking = false
	table.clear(projectiles)
	if ent then
		ent.Root.Anchored = true
	end
end

function MateoBossService.Cleanup()
	poseToken += 1
	Objectives.EndWard()
	if ent and model then
		CombatService.Unregister(model)
	end
	if model then
		model:Destroy()
	end
	model, ent = nil, nil
	table.clear(motors)
	table.clear(projectiles)
	table.clear(damageBy)
	levitating = false
	walking = false
	Remotes.Folder:SetAttribute("BossHealth", nil)
	Remotes.Folder:SetAttribute("BossName", nil)
	Remotes.Folder:SetAttribute("BossPhase", nil)
end

-- Used by the ending cinematic to pose the fallen boss.
function MateoBossService.Pose(name: string, rate: number?)
	setPose(name, rate)
end

return MateoBossService
