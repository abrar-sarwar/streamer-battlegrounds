--!strict
-- THE KEY INFECTED: corrupted astronauts possessed by Joe's keys. Server-simulated combat entities that reuse the
-- whole CombatService pipeline (ApplyHit, hitstun, ragdoll, block, death). One AI loop (10 Hz) drives every enemy;
-- the only per-enemy instances are the model itself. Hard cap: Config.Scaling.MaxActiveEnemies, enforced at spawn.
--
-- Variants (see shared/Jupiter/EnemyDefs): walker, runner, brute (poise + slam), caster (ranged keys), sentinel
-- (blocks, wards allies), swarm (flying cloud of keys). Elite flag = tougher variants for "Keymaster's Army".
-- Presentation (telegraphs, projectiles) is sent to clients through JupiterRemotes.Fx; the server only judges hits.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Jupiter.JupiterEventConfig)
local EnemyDefs = require(Shared.Jupiter.EnemyDefs)
local CombatService = require("../Combat/CombatService")
local Remotes = require("./JupiterRemotes")
local Props = require("./Props")

type Entity = CombatService.Entity
type Def = EnemyDefs.Variant

type Enemy = {
	Ent: Entity,
	Def: Def,
	Elite: boolean,
	Target: Entity?,
	RetargetAt: number,
	NextAttackAt: number,
	Busy: boolean, -- inside a telegraph/attack
	LastPos: Vector3,
	StuckFor: number,
	Stucks: number,
	LastHurtBy: Entity?,
	LastHurtAt: number,
	BornAt: number,
}

local KeyInfectedService = {}

local Fx = Remotes.Fx
local live: { [Model]: Enemy } = {}
local liveCount = 0
local folder: Folder? = nil
local templates: { [string]: Model } = {}
local projectiles: {
	{
		Id: number,
		Origin: Vector3,
		Dir: Vector3,
		Speed: number,
		Born: number,
		Life: number,
		Damage: number,
		Owner: Entity,
		Radius: number,
	}
} =
	{}
local nextProjectile = 0
local loopToken = 0
local contributions: { [Player]: number } = {} -- damage dealt to infected, per player (assists/summary only)
local killCredit: { [Player]: number } = {}
local onClearedCallbacks: { () -> () } = {}
local MAX_PROJECTILES = 24

local function now(): number
	return os.clock()
end

-- ───────────── model building ─────────────

local function weldTo(body: BasePart, model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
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

local function attachKey(model: Model, body: BasePart, offset: CFrame, scale: number)
	local k = Props.key(model, "InfectionKey", body.CFrame * offset, scale, false)
	weldTo(body, k)
end

local function attachBlock(
	model: Model,
	body: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	neon: boolean
)
	local p = Props.part(
		model,
		name,
		size,
		body.CFrame * offset,
		color,
		Enum.Material.Metal,
		{ Neon = neon, Deco = true }
	)
	weldTo(body, p)
	return p
end

local function dress(model: Model, def: Def, elite: boolean)
	local torso = (
		model:FindFirstChild("UpperTorso") or model:FindFirstChild("HumanoidRootPart")
	) :: BasePart
	local head = model:FindFirstChild("Head") :: BasePart
	local gold = if elite then Color3.fromRGB(255, 120, 40) else Props.GOLD
	if def.Id == "swarm" then
		-- the body is only a hit anchor; the enemy is a cloud of orbiting keys
		for _, d in model:GetDescendants() do
			if (d:IsA("BasePart") and d.Name ~= "HumanoidRootPart") or d:IsA("Decal") then
				d.Transparency = 1
			end
		end
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
		for i = 1, 12 do
			local a = (i / 12) * math.pi * 2
			local r = 2 + (i % 3)
			attachKey(
				model,
				root,
				CFrame.new(math.cos(a) * r, math.sin(a * 2) * 1.5, math.sin(a) * r)
					* CFrame.Angles(a, a * 2, 0),
				0.9 + (i % 3) * 0.3
			)
		end
		return
	end
	-- damaged suit: dark with scorched panels, pale broken helmet shell, glowing eyes
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			d.Color = if elite then Color3.fromRGB(34, 22, 26) else Color3.fromRGB(46, 46, 54)
			d.Material = Enum.Material.Metal
		end
	end
	for _, side in { -1, 1 } do
		attachBlock(
			model,
			head,
			"Eye",
			Vector3.new(0.28, 0.14, 0.1),
			CFrame.new(side * 0.25, 0.05, -0.55),
			gold,
			true
		)
	end
	local shell = attachBlock(
		model,
		head,
		"HelmetShell",
		Vector3.new(1.7, 1.7, 1.7),
		CFrame.new(0, 0.05, 0),
		Color3.fromRGB(200, 196, 186),
		false
	)
	shell.Shape = Enum.PartType.Ball
	shell.Material = Enum.Material.Glass
	shell.Transparency = 0.62
	attachBlock(
		model,
		head,
		"Crack",
		Vector3.new(1.5, 0.08, 0.1),
		CFrame.new(0, 0.3, -0.8) * CFrame.Angles(0, 0, 0.5),
		Props.BLACK,
		false
	)
	-- keys erupting from the body
	local n = if def.Id == "brute" then 6 elseif elite then 5 else 3
	for i = 1, n do
		local side = if i % 2 == 0 then 1 else -1
		attachKey(
			model,
			torso,
			CFrame.new(side * 0.6, 0.6 - i * 0.12, 0.7)
				* CFrame.Angles(math.rad(-70 + i * 12), 0, math.rad(side * (10 + i * 8))),
			if def.Id == "brute" then 0.5 else 0.32
		)
	end
	attachBlock(
		model,
		torso,
		"Corruption",
		Vector3.new(1.9, 0.12, 1.2),
		CFrame.new(0, 0.4, -0.55),
		Props.GOLD,
		true
	)
	-- floating metallic fragments
	for i = 1, 3 do
		attachBlock(
			model,
			torso,
			"Fragment",
			Vector3.new(0.4, 0.4, 0.15),
			CFrame.new(math.cos(i * 2.1) * 2.2, 1 + i * 0.5, math.sin(i * 2.1) * 2.2)
				* CFrame.Angles(i, i * 2, 0),
			Color3.fromRGB(70, 66, 60),
			false
		)
	end
	if def.Id == "caster" then
		for i = -1, 1 do
			attachKey(
				model,
				torso,
				CFrame.new(i * 1.4, 3, 0) * CFrame.Angles(0, 0, math.rad(i * 20)),
				0.55
			)
		end
	elseif def.Id == "sentinel" then
		local arm = (model:FindFirstChild("LeftLowerArm") or torso) :: BasePart
		attachBlock(
			model,
			arm,
			"KeyShield",
			Vector3.new(0.4, 3.6, 2.6),
			CFrame.new(-0.5, 0, -0.5),
			Props.DARK_GOLD,
			false
		)
		attachBlock(
			model,
			arm,
			"ShieldRim",
			Vector3.new(0.45, 3.8, 0.2),
			CFrame.new(-0.5, 0, -1.8),
			Props.GOLD,
			true
		)
	end
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(gold)
	pe.Size = NumberSequence.new(0.35)
	pe.Lifetime = NumberRange.new(0.6, 1.2)
	pe.Rate = 4
	pe.Speed = NumberRange.new(1, 3)
	pe.LightEmission = 1
	pe.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.Parent = torso
end

local function getTemplate(def: Def, elite: boolean): Model?
	local key = def.Id .. (if elite then "_e" else "")
	local t = templates[key]
	if t then
		return t
	end
	local desc = Instance.new("HumanoidDescription")
	local c = Color3.fromRGB(46, 46, 54)
	desc.HeadColor, desc.TorsoColor, desc.LeftArmColor, desc.RightArmColor, desc.LeftLegColor, desc.RightLegColor =
		c, c, c, c, c, c
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("[Jupiter] could not build enemy template: " .. tostring(model))
		return nil
	end
	model.Name = def.Name
	dress(model, def, elite)
	-- scaled after parenting (clones): ScaleTo on an unparented model is applied a second time on parenting
	templates[key] = model
	return model
end

-- ───────────── lifecycle ─────────────

local function ensureFolder(): Folder
	local f = folder
	if f and f.Parent then
		return f
	end
	f = Instance.new("Folder")
	f.Name = "JupiterEnemies"
	f.Parent = Workspace
	folder = f
	return f
end

function KeyInfectedService.Count(): number
	return liveCount
end

function KeyInfectedService.Contributions(): { [Player]: number }
	return contributions
end

function KeyInfectedService.OnCleared(fn: () -> ())
	table.insert(onClearedCallbacks, fn)
end

-- Spawns one enemy at `pos` (ground position). Returns nil when the cap is reached or the model failed.
function KeyInfectedService.Spawn(
	variant: string,
	pos: Vector3,
	healthMult: number?,
	elite: boolean?
): Enemy?
	if liveCount >= Config.Scaling.MaxActiveEnemies then
		return nil
	end
	local def = EnemyDefs.Variants[variant]
	if not def then
		return nil
	end
	local isElite = elite == true
	local template = getTemplate(def, isElite)
	if not template then
		return nil
	end
	local model = template:Clone()
	model:PivotTo(CFrame.new(pos + Vector3.new(0, -7, 0)))
	model.Parent = ensureFolder()
	model:ScaleTo(def.Scale)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.RequiresNeck = false
	hum.WalkSpeed = def.Speed
	if def.Flies then
		hum.HipHeight += 4
	end
	local ent = CombatService.Register(model, {})
	if not ent then
		model:Destroy()
		return nil
	end
	local hp = def.Health * (healthMult or 1) * (if isElite then EnemyDefs.EliteHealthMult else 1)
	ent.MaxHealth = hp
	ent.Humanoid.MaxHealth = hp
	CombatService.SetHealth(ent, hp)
	ent.Heavy = def.Heavy
	ent.BaseSpeed = def.Speed
	CombatService.SetState(ent, "Idle") -- re-applies speed with BaseSpeed
	ent.InvulnUntil = CombatService.Now() + 1.4 -- emerging
	model:SetAttribute("Infected", true)
	model:SetAttribute("Variant", variant)
	model:SetAttribute("Elite", isElite)
	CollectionService:AddTag(model, "KeyInfected")
	pcall(function()
		ent.Root:SetNetworkOwner(nil)
	end)
	local en: Enemy = {
		Ent = ent,
		Def = def,
		Elite = isElite,
		Target = nil,
		RetargetAt = 0,
		NextAttackAt = now() + 1.6,
		Busy = true,
		LastPos = pos,
		StuckFor = 0,
		Stucks = 0,
		LastHurtBy = nil,
		LastHurtAt = -1e9,
		BornAt = now(),
	}
	live[model] = en
	liveCount += 1
	Fx:FireAllClients("Spawn", pos)
	-- keys burst from the ground: rise out of it over 1.2 s (platform stand so the humanoid does not fight it)
	task.spawn(function()
		hum.PlatformStand = true
		for i = 1, 8 do
			if not model.Parent or not ent.Alive then
				return
			end
			model:PivotTo(
				CFrame.new(pos + Vector3.new(0, -7 + i * 0.9, 0))
					* CFrame.Angles(0, math.random() * 6.28, 0)
			)
			task.wait(0.15)
		end
		hum.PlatformStand = false
		en.Busy = false
	end)
	return en
end

local function despawn(en: Enemy, instant: boolean?)
	local model = en.Ent.Model
	if live[model] then
		live[model] = nil
		liveCount -= 1
	end
	CombatService.Unregister(model)
	if instant then
		model:Destroy()
		return
	end
	Fx:FireAllClients("Death", en.Ent.Root.Position, en.Def.Id)
	task.delay(2.5, function()
		if model.Parent then
			model:Destroy()
		end
	end)
	if liveCount <= 0 then
		for _, fn in onClearedCallbacks do
			task.spawn(fn)
		end
	end
end

function KeyInfectedService.ClearAll()
	for _, en in live do
		despawn(en, true)
	end
	table.clear(live)
	liveCount = 0
	table.clear(projectiles)
	table.clear(contributions)
	table.clear(killCredit)
	for _, t in templates do
		t:Destroy()
	end
	table.clear(templates)
	if folder then
		folder:Destroy()
		folder = nil
	end
	local stale = Workspace:FindFirstChild("JupiterEnemies")
	if stale then
		stale:Destroy()
	end
	loopToken += 1
end

-- ───────────── targeting ─────────────

local participantsFn: () -> { Entity } = function()
	return {}
end
function KeyInfectedService.SetTargetProvider(fn: () -> { Entity })
	participantsFn = fn
end

local function dist(a: Vector3, b: Vector3): number
	return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

local function pickTarget(en: Enemy, targets: { Entity }): Entity?
	local pos = en.Ent.Root.Position
	local best, bestD = nil, math.huge
	for _, t in targets do
		local d = dist(pos, t.Root.Position)
		-- sticky: keep the current target unless someone is clearly closer
		if t == en.Target then
			d *= 0.7
		end
		-- retaliate against whoever hurt this enemy recently
		if t == en.LastHurtBy and now() - en.LastHurtAt < 3 then
			d *= 0.6
		end
		if d < bestD then
			best, bestD = t, d
		end
	end
	return best
end

-- ───────────── attacks ─────────────

local function faceTarget(en: Enemy, to: Vector3)
	local root = en.Ent.Root
	local p = root.Position
	local flat = Vector3.new(to.X, p.Y, to.Z)
	if (flat - p).Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(p, flat)
	end
end

local function inCone(from: BasePart, target: Vector3, range: number, dot: number): boolean
	local off = target - from.Position
	off = Vector3.new(off.X, 0, off.Z)
	if off.Magnitude > range then
		return false
	end
	if off.Magnitude < 1.5 then
		return true
	end
	local look = from.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z).Unit
	return look:Dot(off.Unit) >= dot
end

local function dmg(en: Enemy, mult: number?): number
	return en.Def.Damage
		* (mult or 1)
		* (if en.Elite then EnemyDefs.EliteDamageMult else 1)
		* Config.Scaling.BossDamageScale
end

local function hitTarget(
	en: Enemy,
	t: Entity,
	base: number,
	kind: string,
	extra: { [string]: any }?
)
	if not t.Alive then
		return
	end
	local dir = t.Root.Position - en.Ent.Root.Position
	dir = Vector3.new(dir.X, 0, dir.Z)
	dir = if dir.Magnitude > 0.1 then dir.Unit else Vector3.zAxis
	local spec: any = {
		Base = base,
		Direction = dir,
		Kind = kind,
		Strength = 0.7,
		Hitstun = 0.35,
		Velocity = dir * 18 + Vector3.new(0, 4, 0),
		PushTime = 0.2,
		Bonus = 0,
	}
	if extra then
		for k, v in extra do
			spec[k] = v
		end
	end
	CombatService.ApplyHit(en.Ent, t, spec)
end

local function targetsNear(pos: Vector3, radius: number, targets: { Entity }): { Entity }
	local out = {}
	for _, t in targets do
		if
			t.Alive
			and dist(pos, t.Root.Position) <= radius
			and math.abs(pos.Y - t.Root.Position.Y) < 14
		then
			table.insert(out, t)
		end
	end
	return out
end

-- one telegraphed attack; aborts quietly if the enemy is stunned/killed during the windup
local function windup(en: Enemy, seconds: number): boolean
	local seq = en.Ent.Seq
	local t0 = now()
	while now() - t0 < seconds do
		task.wait(0.05)
		local e = en.Ent
		if not e.Alive or e.Seq ~= seq or e.State == "Stunned" or e.State == "Ragdolled" then
			return false
		end
	end
	return en.Ent.Alive
end

local function fireProjectile(
	en: Enemy,
	from: Vector3,
	dir: Vector3,
	damage: number,
	speed: number,
	life: number
)
	if #projectiles >= MAX_PROJECTILES then
		return
	end
	nextProjectile += 1
	table.insert(projectiles, {
		Id = nextProjectile,
		Origin = from,
		Dir = dir.Unit,
		Speed = speed,
		Born = now(),
		Life = life,
		Damage = damage,
		Owner = en.Ent,
		Radius = 3,
	})
	Fx:FireAllClients("Projectile", nextProjectile, from, dir.Unit, speed, life, "key")
end

local function attack(en: Enemy, target: Entity, targets: { Entity })
	local def, ent = en.Def, en.Ent
	en.Busy = true
	local root = ent.Root
	faceTarget(en, target.Root.Position)
	local seq = ent.Seq
	if def.Id == "brute" then
		if math.random() < 0.45 then
			-- ground slam: circle telegraph around the brute
			Fx:FireAllClients(
				"Telegraph",
				"Circle",
				root.Position - Vector3.new(0, 2.5, 0),
				def.Radius or 14,
				def.Windup + 0.25
			)
			if windup(en, def.Windup + 0.25) then
				Fx:FireAllClients("Shake", 0.5, 0.4)
				for _, t in targetsNear(root.Position, def.Radius or 14, targets) do
					hitTarget(en, t, dmg(en, 0.85), "infected_slam", {
						Ragdoll = 0.9,
						Velocity = Vector3.new(0, 30, 0)
							+ (t.Root.Position - root.Position).Unit * 14,
						PushTime = 0.3,
					})
				end
			end
		else
			Fx:FireAllClients(
				"Telegraph",
				"Cone",
				root.Position - Vector3.new(0, 2.5, 0),
				def.Range,
				def.Windup,
				root.CFrame.LookVector
			)
			if windup(en, def.Windup) then
				for _, t in targetsNear(root.Position, def.Range, targets) do
					if inCone(root, t.Root.Position, def.Range, 0.2) then
						hitTarget(en, t, dmg(en), "infected_punch", {
							Ragdoll = 0.7,
							Velocity = root.CFrame.LookVector * 40 + Vector3.new(0, 10, 0),
							PushTime = 0.25,
						})
					end
				end
			end
		end
	elseif def.Ranged then
		-- retreat is handled by movement; here: summon keys (telegraph) then launch a volley of two
		Fx:FireAllClients(
			"Telegraph",
			"Line",
			root.Position,
			60,
			def.Windup,
			(target.Root.Position - root.Position).Unit
		)
		if windup(en, def.Windup) then
			local origin = root.Position + Vector3.new(0, 3, 0)
			local aim = (
				target.Root.Position
				+ target.Root.AssemblyLinearVelocity * 0.25
				+ Vector3.new(0, 1, 0)
			) - origin
			fireProjectile(en, origin, aim, dmg(en), 62, 1.6)
			task.wait(0.18)
			if ent.Alive and ent.Seq == seq then
				fireProjectile(
					en,
					origin,
					aim + Vector3.new(math.random(-4, 4), 0, math.random(-4, 4)),
					dmg(en),
					62,
					1.6
				)
			end
		end
	elseif def.Flies then
		-- swarm: three quick strikes from changing angles
		Fx:FireAllClients(
			"Telegraph",
			"Circle",
			target.Root.Position - Vector3.new(0, 2.5, 0),
			6,
			def.Windup
		)
		if windup(en, def.Windup) then
			for _ = 1, 3 do
				if not ent.Alive or ent.Seq ~= seq then
					break
				end
				local a = math.random() * 6.28
				root.CFrame = CFrame.new(
					target.Root.Position + Vector3.new(math.cos(a) * 4, 1.5, math.sin(a) * 4),
					target.Root.Position
				)
				for _, t in targetsNear(root.Position, def.Range, targets) do
					hitTarget(
						en,
						t,
						dmg(en),
						"infected_swarm",
						{ Hitstun = 0.2, Velocity = Vector3.zero }
					)
				end
				task.wait(0.22)
			end
		end
	elseif def.Blocks then
		-- shield bash: guard breaks
		CombatService.SetBlock(ent, false)
		Fx:FireAllClients(
			"Telegraph",
			"Cone",
			root.Position - Vector3.new(0, 2.5, 0),
			def.Range,
			def.Windup,
			root.CFrame.LookVector
		)
		if windup(en, def.Windup) then
			for _, t in targetsNear(root.Position, def.Range, targets) do
				if inCone(root, t.Root.Position, def.Range, 0.1) then
					hitTarget(en, t, dmg(en), "infected_bash", {
						GuardBreak = true,
						Velocity = root.CFrame.LookVector * 32 + Vector3.new(0, 6, 0),
						PushTime = 0.22,
					})
				end
			end
		end
	else
		-- walker / runner melee; the runner lunges as it swings
		if def.Id == "runner" then
			CombatService.Push(ent, root.CFrame.LookVector * 30, 0.22, true)
		end
		Fx:FireAllClients(
			"Telegraph",
			"Cone",
			root.Position - Vector3.new(0, 2.5, 0),
			def.Range,
			def.Windup,
			root.CFrame.LookVector
		)
		if windup(en, def.Windup) then
			for _, t in targetsNear(root.Position, def.Range, targets) do
				if inCone(root, t.Root.Position, def.Range, 0.1) then
					hitTarget(en, t, dmg(en), "infected_swing")
				end
			end
		end
	end
	en.NextAttackAt = now() + def.Cooldown * (0.85 + math.random() * 0.4)
	en.Busy = false
end

-- ───────────── AI loop ─────────────

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function steer(en: Enemy, goal: Vector3): Vector3
	-- cheap obstacle avoidance: if a wall is right ahead, try the sides
	local root = en.Ent.Root
	local origin = root.Position + Vector3.new(0, 1, 0)
	local toGoal = Vector3.new(goal.X - origin.X, 0, goal.Z - origin.Z)
	if toGoal.Magnitude < 4 then
		return goal
	end
	local dir = toGoal.Unit
	rayParams.FilterDescendantsInstances = { en.Ent.Model, folder }
	local probe = 9 * en.Def.Scale
	if Workspace:Raycast(origin, dir * probe, rayParams) == nil then
		return goal
	end
	for _, ang in { 40, -40, 80, -80, 130, -130 } do
		local d = CFrame.Angles(0, math.rad(ang), 0) * dir
		if Workspace:Raycast(origin, d * probe, rayParams) == nil then
			return origin + d * 20
		end
	end
	return goal
end

local function think(en: Enemy, targets: { Entity }, dt: number)
	local ent, def = en.Ent, en.Def
	if not ent.Alive or en.Busy then
		return
	end
	if ent.State ~= "Idle" and ent.State ~= "Blocking" then
		return -- hit-stunned / ragdolled: nothing to decide
	end
	local root = ent.Root
	local pos = root.Position
	if pos.Y < Config.World.Origin.Y - 120 then
		root.CFrame = CFrame.new(
			Vector3.new(Config.World.Origin.X, Config.World.Origin.Y + 8, Config.World.Origin.Z)
		)
	end
	if now() >= en.RetargetAt or not en.Target or not en.Target.Alive then
		en.Target = pickTarget(en, targets)
		en.RetargetAt = now() + 1.5
	end
	local target = en.Target
	if not target then
		return
	end
	local d = dist(pos, target.Root.Position)
	local hum = ent.Humanoid
	-- stuck detection: barely moving while far from the target
	if d > def.Range * 0.9 and (pos - en.LastPos).Magnitude < 0.4 * dt * def.Speed then
		en.StuckFor += dt
	else
		en.StuckFor = 0
	end
	en.LastPos = pos
	if en.StuckFor > 1.2 then
		en.StuckFor = 0
		en.Stucks += 1
		hum.Jump = true
		if en.Stucks >= 3 then
			-- permanently stuck: put it beside its target instead of letting it idle forever
			en.Stucks = 0
			local a = math.random() * 6.28
			root.CFrame = CFrame.new(
				target.Root.Position + Vector3.new(math.cos(a) * 26, 3, math.sin(a) * 26)
			)
		end
	end
	if def.Ranged then
		-- keep 28-45 studs away: back off when too close, approach when too far
		if d < 26 then
			local away =
				Vector3.new(pos.X - target.Root.Position.X, 0, pos.Z - target.Root.Position.Z)
			if away.Magnitude > 0.1 then
				hum:MoveTo(pos + away.Unit * 20)
			end
		elseif d > 45 then
			hum:MoveTo(steer(en, target.Root.Position))
		else
			hum:MoveTo(pos)
			faceTarget(en, target.Root.Position)
		end
	else
		if d > def.Range * 0.8 then
			hum:MoveTo(steer(en, target.Root.Position))
		else
			hum:MoveTo(pos)
		end
		if def.Blocks and d < def.Range * 3 and ent.State ~= "Blocking" then
			CombatService.SetBlock(ent, true) -- sentinels advance behind their guard
		end
	end
	if now() >= en.NextAttackAt and d <= def.Range then
		task.spawn(attack, en, target, targets)
	end
end

local function updateProjectiles(dt: number, targets: { Entity })
	local t = now()
	for i = #projectiles, 1, -1 do
		local p = projectiles[i]
		local age = t - p.Born
		if age >= p.Life then
			table.remove(projectiles, i)
		else
			local pos = p.Origin + p.Dir * (p.Speed * age)
			for _, tg in targets do
				if
					tg.Alive
					and (tg.Root.Position + Vector3.new(0, 0.5, 0) - pos).Magnitude
						<= p.Radius + 1.5
				then
					local fake: Enemy =
						{ Ent = p.Owner, Def = EnemyDefs.Variants.caster, Elite = false } :: any
					hitTarget(
						fake,
						tg,
						p.Damage,
						"infected_key",
						{ Hitstun = 0.3, Velocity = p.Dir * 16 + Vector3.new(0, 3, 0) }
					)
					table.remove(projectiles, i)
					break
				end
			end
		end
	end
	_ = dt
end

-- Sentinel ward: allies near a living sentinel take less damage (CombatService.TargetBonus hook, negative bonus).
local function refreshWards()
	for _, en in live do
		en.Ent.Model:SetAttribute("Warded", false)
	end
	for _, s in live do
		if s.Def.Blocks and s.Ent.Alive then
			for _, a in live do
				if
					a ~= s
					and a.Ent.Alive
					and (a.Ent.Root.Position - s.Ent.Root.Position).Magnitude < 24
				then
					a.Ent.Model:SetAttribute("Warded", true)
				end
			end
		end
	end
end

function KeyInfectedService.Start()
	CombatService.TargetBonus = function(_attacker: any, target: any): number
		if target.Model:GetAttribute("Warded") then
			return -0.35
		end
		return 0
	end
	CombatService.Hit.Event:Connect(
		function(attacker: Entity?, target: Entity, _spec: any, result: any)
			local en = live[target.Model]
			if en and attacker and attacker.Player then
				en.LastHurtBy, en.LastHurtAt = attacker, now()
				contributions[attacker.Player] = (contributions[attacker.Player] or 0)
					+ (result.Applied or 0)
				if result.Killed then
					killCredit[attacker.Player] = (killCredit[attacker.Player] or 0) + 1
				end
			end
		end
	)
	CombatService.Died.Event:Connect(function(ent: Entity)
		local en = live[ent.Model]
		if en then
			despawn(en, false)
		end
	end)
	local token = loopToken
	task.spawn(function()
		local last = now()
		local wardClock = 0
		while true do
			task.wait(0.1)
			local t = now()
			local dt = t - last
			last = t
			if liveCount > 0 or #projectiles > 0 then
				local targets = participantsFn()
				for _, en in live do
					think(en, targets, dt)
				end
				updateProjectiles(dt, targets)
				wardClock += dt
				if wardClock > 0.5 then
					wardClock = 0
					refreshWards()
				end
			end
			_ = token
		end
	end)
end

-- A motionless infected, standing and facing `lookAt` (the world goes quiet after the last wave). Not a combat
-- entity: it cannot be hit and never moves; ClearAll removes it.
function KeyInfectedService.SpawnFrozen(variant: string, pos: Vector3, lookAt: Vector3)
	local def = EnemyDefs.Variants[variant]
	local template = if def then getTemplate(def, false) else nil
	if not def or not template then
		return
	end
	local model = template:Clone()
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = 0
	end
	model:PivotTo(CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z)))
	model.Parent = ensureFolder()
	model:ScaleTo(def.Scale)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "HumanoidRootPart" then
			d.Anchored = true
		end
	end
	model:SetAttribute("Frozen", true)
end

function KeyInfectedService.KillCredit(): { [Player]: number }
	return killCredit
end

-- Despawns stragglers that cannot be reached (wave timeout): they dissolve instead of blocking progress.
function KeyInfectedService.DissolveAll()
	for _, en in table.clone(live) do
		despawn(en, false)
		en.Ent.Alive = false
	end
end

return KeyInfectedService
