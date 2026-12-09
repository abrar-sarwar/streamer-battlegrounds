--!strict
-- Server-authoritative combat core: entities (players + dummies), state machine, health, ultimate,
-- M1 chain, block, dash, ragdoll recovery, awakening. Clients only send intent through Remotes.Action.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local Damage = require(Shared.Combat.Damage)
local States = require(Shared.Combat.States)
local Types = require(Shared.Streamers.Types)
local Roster = require(Shared.Combat.Roster)
local DashMath = require(Shared.Combat.DashMath)
local ComboGuard = require(Shared.Combat.ComboGuard)

local Remotes = require("./Remotes")

export type Entity = {
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Player: Player?,
	IsDummy: boolean,
	Streamer: Types.Streamer?,
	Health: number,
	MaxHealth: number,
	Ult: number,
	Guard: number,
	State: string,
	StateUntil: number,
	Seq: number, -- bumps on every interrupt; delayed callbacks compare it so stale events do nothing
	LastCombat: number,
	LastGuardUse: number,
	M1Index: number,
	M1LastStart: number,
	NextM1At: number,
	Buffered: boolean,
	UpHeld: boolean,
	LookPitch: number, -- degrees the player's camera looks up (+) / down (-), last value sent with an M1
	Sprinting: boolean,
	BlockReadyAt: number,
	BlockHeld: boolean,
	SwingPending: boolean,
	QueuedSlot: number?,
	QueuedAt: number, -- F is still down: guard comes back as soon as the entity is free
	Chain: ComboGuard.Chain, -- anti-stun-lock bookkeeping
	DashReady: { [string]: number }, -- per dash group (Forward / Side / Back)
	RecoverReadyAt: number,
	InvulnUntil: number,
	Cooldowns: { [string]: number }, -- keyed by ability id, so awakening swaps can't bypass cooldowns
	Awakened: boolean,
	AwakenEndsAt: number,
	Alive: boolean,
	Mover: LinearVelocity?,
	ServerOwned: boolean, -- server simulates this character (validated fast movement)
	AttackSpeed: number, -- fractional M1 speed bonus (0.1 = +10%); set only by server passives (Kai), never by clients
	Tokens: number,
	TokenAt: number,
	Dev: { NoCooldowns: boolean, PassiveEnabled: boolean },
	Brain: any?, -- dummy AI state (Dummies.luau)
	Published: { [string]: any },
	BaseSpeed: number?, -- walk speed override for server-driven enemies (nil = the player walk speed)
	HitReach: number?, -- giant targets: horizontal body radius subtracted from the distance in QueryBox (bosses)
	Heavy: boolean?, -- poise: hits still deal damage but never stun, ragdoll, guard-break-stun or push (bosses, brutes)
	Protected: boolean, -- exclusive cinematic: no outside hits, pushes, state changes or hitbox contact
}

local CombatService = {}
CombatService.Remotes = Remotes
CombatService.DiagHits = 0
-- Generic hooks (set by services; combat core stays character-agnostic):
CombatService.CanSelect = nil :: ((player: Player, id: string) -> boolean)? -- restricted characters
CombatService.TargetBonus = nil :: ((attacker: any, target: any) -> number)? -- per-opponent damage bonus
CombatService.InterceptAwaken = nil :: ((ent: any) -> boolean)? -- true = the awakening press was taken over
-- Damage gate (world events): return false to veto a hit between two entities (e.g. no player-versus-player
-- damage during Jupiter 2011). Only consulted when there is an attacker; environmental damage is never vetoed.
CombatService.CanDamage = nil :: ((attacker: any, target: any) -> boolean)?
CombatService.FlatLook = function(root: BasePart): Vector3
	local l = root.CFrame.LookVector
	local f = Vector3.new(l.X, 0, l.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
end
CombatService.ShowHitboxes = false
-- Optional hook (set by the Combat Lab) so world props can react to strong hits. Presentation/prop only.
CombatService.OnBoxImpact =
	nil :: ((cf: CFrame, size: Vector3, direction: Vector3, strength: number) -> ())?

local entities: { [Model]: Entity } = {}
local abilityRunners: { [string]: (ent: Entity, ability: Types.Ability, ctx: any) -> () } = {}
local streamerCache: { [string]: Types.Streamer } = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end
CombatService.Now = now

local function getStreamer(id: string): Types.Streamer?
	local cached = streamerCache[id]
	if cached then
		return cached
	end
	local mod = Shared.Streamers:FindFirstChild(id)
	if mod and mod:IsA("ModuleScript") then
		local s = require(mod) :: any
		streamerCache[id] = s
		return s
	end
	return nil
end
CombatService.GetStreamer = getStreamer

function CombatService.Get(model: Instance?): Entity?
	if not model then
		return nil
	end
	return entities[model :: Model]
end

-- Optional per-entity hook that sees ability key presses before normal handling (second-press abilities such as
-- Perfect Impact). Return true to consume the press. Weak keys: a stale entry can never keep an entity alive.
local inputHooks: { [Entity]: (slot: number) -> boolean } = setmetatable({}, { __mode = "k" }) :: any
function CombatService.SetInputHook(ent: Entity, fn: ((slot: number) -> boolean)?)
	inputHooks[ent] = fn
end

function CombatService.ForPlayer(player: Player): Entity?
	return player.Character and entities[player.Character]
end

function CombatService.All(): { [Model]: Entity }
	return entities
end

function CombatService.RegisterAbility(
	id: string,
	fn: (ent: Entity, ability: Types.Ability, ctx: any) -> ()
)
	abilityRunners[id] = fn
end

local function fx(kind: string, ...: any)
	Remotes.Fx:FireAllClients(kind, ...)
end
CombatService.Fx = fx

-- ───────────────────────────── helpers ─────────────────────────────

local function flatLook(root: BasePart): Vector3
	local l = root.CFrame.LookVector
	local f = Vector3.new(l.X, 0, l.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
end

local function clearMover(ent: Entity)
	local m = ent.Mover
	if m then
		ent.Mover = nil
		local att = m.Attachment0
		m:Destroy()
		if att then
			att:Destroy()
		end
	end
end

-- Server-created LinearVelocity replicates to the owning client's physics, so it works on players too.
-- brake: stop dead when the push ends (dashes, light hits) instead of sliding on the floor.
function CombatService.Push(ent: Entity, velocity: Vector3, duration: number, brake: boolean?)
	if not ent.Alive or ent.Protected then
		return
	end
	clearMover(ent)
	local att = Instance.new("Attachment")
	att.Name = "CombatPushAttachment"
	att.Parent = ent.Root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatPush"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.MaxForce = 1e7
	lv.VectorVelocity = velocity
	lv.Parent = ent.Root
	ent.Mover = lv
	task.delay(math.min(duration, Config.Safety.MaxStunTime), function()
		if ent.Mover ~= lv then
			return
		end
		if brake then
			-- hold zero horizontal velocity briefly; the constraint brakes owner-simulated characters too
			lv.VectorVelocity = Vector3.new(0, velocity.Y, 0)
			task.delay(0.07, function()
				if ent.Mover == lv then
					clearMover(ent)
				end
			end)
		else
			clearMover(ent)
		end
	end)
end

-- Fast, server-validated movement (dashes into targets, cinematics) must be simulated by the server:
-- a client-owned character is replicated late, so server-side contact checks would use stale positions.
-- Ownership is handed back automatically when the character leaves Casting/Cinematic/Grabbed.
function CombatService.TakeControl(ent: Entity)
	if ent.Player and not ent.ServerOwned and ent.Alive then
		local ok = pcall(function()
			ent.Root:SetNetworkOwner(nil)
		end)
		ent.ServerOwned = ok
	end
end

function CombatService.ReleaseControl(ent: Entity)
	if ent.Player and ent.ServerOwned then
		ent.ServerOwned = false
		pcall(function()
			ent.Root:SetNetworkOwnershipAuto()
		end)
	end
end

-- Passive modifiers are recomputed from health every time (stable base x modifier), never accumulated.
local function passiveFrac(ent: Entity): number
	return ent.Health / ent.MaxHealth
end
local function passiveActive(ent: Entity): Types.Passive?
	local s = ent.Streamer
	if not s or not ent.Dev.PassiveEnabled or not ent.Alive then
		return nil
	end
	return s.Passive
end
local function passiveSpeedMult(ent: Entity): number
	local p = passiveActive(ent)
	local fn = p and p.GetSpeedMultiplier
	return if fn then math.clamp(fn(passiveFrac(ent), ent.Awakened), 0.1, 1.5) else 1
end
local function passiveResistance(ent: Entity): number
	local p = passiveActive(ent)
	local fn = p and p.GetResistance
	return if fn then math.clamp(fn(passiveFrac(ent), ent.Awakened), 0, 0.9) else 0
end
CombatService.PassiveSpeedMult = passiveSpeedMult
CombatService.PassiveResistance = passiveResistance

-- Per-streamer M1 override with fallback to the universal Config.M1 value.
local function m1(ent: Entity, key: string): any
	local st = ent.Streamer
	local o = st and (if ent.Awakened and st.AwakenedM1 then st.AwakenedM1 else st.M1)
	local v = o and (o :: any)[key]
	if v ~= nil then
		return v
	end
	return (Config.M1 :: any)[key]
end

local function applySpeed(ent: Entity)
	local h = ent.Humanoid
	local s = ent.State
	local speed = ent.BaseSpeed or Config.Movement.WalkSpeed -- BaseSpeed: server-driven enemies (Jupiter)
	if
		not ent.Alive
		or s == "Stunned"
		or s == "Ragdolled"
		or s == "Grabbed"
		or s == "Awakening"
		or s == "Cinematic"
		or s == "Dashing" -- the dash mover owns velocity
	then
		speed = 0
	elseif s == "Attacking" or s == "Casting" then
		speed = 6
	elseif s == "Blocking" then
		speed = 5
	elseif ent.Sprinting then
		speed = Config.Movement.SprintSpeed
	end
	if s == "Idle" or s == "Blocking" then
		speed *= passiveSpeedMult(ent) -- walking/running penalty; ability-driven movement is untouched
	end
	h.WalkSpeed = speed
	h.JumpHeight = if speed >= 5
			and (s ~= "Attacking" or ent.M1Index == 3) -- jump out of the 3rd punch to downslam
			and s ~= "Blocking"
			and s ~= "Casting"
		then 7.2
		else 0
end

local function setRagdoll(ent: Entity, on: boolean)
	local h = ent.Humanoid
	h.PlatformStand = on
	if on then
		h.RequiresNeck = false
	end
end

-- Slam pins: a slammed victim falls straight down (no horizontal drift, no upward velocity), is laid flat
-- on the floor and held anchored for the whole knockdown, then stood back up with zero velocity.
local pins: { [Entity]: { Landed: boolean, Yaw: number, FloorY: number } } = {}
local pinRay = RaycastParams.new()
pinRay.FilterType = Enum.RaycastFilterType.Exclude
local LYING_HEIGHT = 1.0 -- root centre above the floor while lying
local PIN_LAND_GAP = 3.6 -- root height above the floor at which a falling victim is laid flat

local function floorUnder(ent: Entity): number?
	-- ignore every fighter: a caster overlapping the victim must not count as "floor"
	local skip: { Instance } = {}
	for model in entities do
		table.insert(skip, model)
	end
	pinRay.FilterDescendantsInstances = skip
	local r = Workspace:Raycast(ent.Root.Position, Vector3.new(0, -60, 0), pinRay)
	return if r then r.Position.Y else nil
end
CombatService.FloorUnder = floorUnder

local function releasePin(ent: Entity, dead: boolean)
	local p = pins[ent]
	if not p then
		return
	end
	pins[ent] = nil
	local root = ent.Root
	if p.Landed then
		root.Anchored = false
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if not dead then
			local up = ent.Humanoid.HipHeight + root.Size.Y / 2
			local pos = root.Position
			root.CFrame = CFrame.new(pos.X, p.FloorY + up, pos.Z) * CFrame.Angles(0, p.Yaw, 0)
		end
	else
		root.AssemblyLinearVelocity = Vector3.new(0, math.min(root.AssemblyLinearVelocity.Y, 0), 0)
	end
end

local function pinVictim(ent: Entity)
	if pins[ent] or not ent.Alive then
		return
	end
	local look = ent.Root.CFrame.LookVector
	pins[ent] = { Landed = false, Yaw = math.atan2(-look.X, -look.Z), FloorY = 0 }
	ent.Root.AssemblyLinearVelocity = Vector3.new(0, -60, 0)
end

local function tickPin(ent: Entity)
	local p = pins[ent]
	if not p then
		return
	end
	if ent.State ~= "Ragdolled" then
		releasePin(ent, ent.State == "Dead")
		return
	end
	local root = ent.Root
	if p.Landed then
		return -- anchored: nothing can move it
	end
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
	local floorY = floorUnder(ent)
	if floorY == nil or root.Position.Y - floorY <= PIN_LAND_GAP then
		local pos = root.Position
		p.Landed = true
		p.FloorY = floorY or (pos.Y - 3)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = CFrame.new(pos.X, p.FloorY + LYING_HEIGHT, pos.Z)
			* CFrame.Angles(0, p.Yaw, 0)
			* CFrame.Angles(math.rad(-90), 0, 0)
		root.Anchored = true
	end
end

local function setState(ent: Entity, state: string, duration: number?)
	if ent.Protected and state ~= "Dead" then
		return -- the protecting system clears Protected before it changes state
	end
	-- An awakened fighter in the middle of a move cannot be stunned or knocked down out of it, whatever caused it
	-- (a hit, a trade, another ability): the move always plays out. Grabs, cinematics and death still apply.
	if
		(state == "Stunned" or state == "Ragdolled")
		and ent.Awakened
		and ent.Alive
		and (ent.State == "Casting" or ent.State == "Attacking")
	then
		return
	end
	local prev = ent.State
	if prev == "Ragdolled" and state ~= "Ragdolled" then
		releasePin(ent, state == "Dead")
	end
	if prev == "Dead" and state ~= "Idle" then
		return
	end
	ent.Model:SetAttribute("DashCancel", nil)
	ent.State = state
	ent.StateUntil = if duration
		then now() + math.min(duration, Config.Safety.MaxStunTime)
		else math.huge
	if States.Interrupts(state) then
		ent.Seq += 1
		ent.Buffered = false
		ent.Sprinting = false
		if state ~= "Dead" then
			clearMover(ent) -- victim movers are re-applied by the hit that caused the state
		end
	end
	if prev == "Ragdolled" and state ~= "Ragdolled" then
		setRagdoll(ent, false)
	end
	if state == "Ragdolled" then
		setRagdoll(ent, true)
	end
	if ent.ServerOwned and state ~= "Casting" and state ~= "Cinematic" and state ~= "Grabbed" then
		CombatService.ReleaseControl(ent)
	end
	applySpeed(ent)
	ent.Model:SetAttribute("State", state)
end
CombatService.SetState = setState

local function toNeutral(ent: Entity)
	local wasRagdoll = ent.State == "Ragdolled"
	setState(ent, "Idle")
	if wasRagdoll then
		ent.InvulnUntil = now() + 0.5 -- get-up protection: no infinite ragdoll chains
		ent.Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

local function passiveBonus(ent: Entity): number
	local s = ent.Streamer
	if not s or not ent.Dev.PassiveEnabled or not ent.Alive then
		return 0
	end
	return s.Passive.GetBonus(ent.Health / ent.MaxHealth, ent.Awakened)
end
CombatService.PassiveBonus = passiveBonus

local function addUlt(ent: Entity, gain: number)
	if ent.Awakened or ent.State == "Awakening" or gain <= 0 then
		return
	end
	if ent.IsDummy and not RunService:IsStudio() then
		return -- dummies only charge ultimate in the controlled dev environment
	end
	ent.Ult = Damage.AddUlt(ent.Ult, gain)
end
CombatService.AddUlt = addUlt -- exposed for counters (ability runners add Hype on a successful counter)

local function publish(ent: Entity)
	local m = ent.Model
	local p = ent.Published
	local hf = math.clamp(ent.Health / ent.MaxHealth, 0, 1)
	if p.HealthFrac ~= hf then
		p.HealthFrac = hf
		m:SetAttribute("HealthFrac", hf)
	end
	local uf = math.clamp(ent.Ult / Config.HypeMax, 0, 1)
	if p.UltFrac ~= uf then
		p.UltFrac = uf
		m:SetAttribute("UltFrac", uf)
	end
	if p.Awakened ~= ent.Awakened then
		p.Awakened = ent.Awakened
		m:SetAttribute("Awakened", ent.Awakened)
	end
	local sm = passiveSpeedMult(ent)
	if p.SpeedMult ~= sm then
		p.SpeedMult = sm
		m:SetAttribute("SpeedMult", sm) -- the owner predicts its dash distance with it
		applySpeed(ent) -- health crossed a passive threshold: re-derive WalkSpeed from the stable base
	end
	local tierFn = ent.Streamer and ent.Streamer.Passive.GetTier
	local tier = if tierFn and ent.Alive then tierFn(hf) else 0
	if p.Tier ~= tier then
		p.Tier = tier
		m:SetAttribute("PassiveTier", tier)
	end
	local gf = math.floor(ent.Guard / Config.Block.Guard * 100 + 0.5) / 100
	if p.GuardFrac ~= gf then
		p.GuardFrac = gf
		m:SetAttribute("GuardFrac", gf)
	end
end

-- ───────────────────────────── damage ─────────────────────────────

export type HitSpec = {
	Base: number,
	Bonus: number?, -- passive snapshot; nil = compute now
	Direction: Vector3?, -- attacker -> target flat direction; nil = from positions
	Hitstun: number?,
	Ragdoll: number?,
	Velocity: Vector3?, -- knockback velocity applied for PushTime
	PushTime: number?,
	GuardBreak: boolean?,
	Brake: boolean?, -- stop dead after the push (light hits); false/nil keeps knockback momentum
	Kind: string, -- "M1_1".."M1_4", "Uppercut", "Downslam", ability ids
	Strength: number?, -- 0..2 presentation weight for hitstop/shake
	Slam: boolean?, -- ragdolled victim drops straight down, lies flat and stays pinned (also implied by Velocity.Y < 0 + Ragdoll)
	Uncounterable: boolean?, -- ignores counter stances (ultimates, grabs already in progress)
	Crater: boolean?, -- slam also fires the Crater fx at the victim's feet
}

export type HitResult = {
	Hit: boolean,
	Blocked: boolean,
	Applied: number,
	Killed: boolean,
	GuardBroken: boolean,
}

local function kill(ent: Entity)
	if not ent.Alive then
		return
	end
	ent.Alive = false
	ent.Protected = false
	ent.Health = 0
	ent.Humanoid.Health = 0
	setState(ent, "Dead")
	ent.Model:SetAttribute("Alive", false)
	ent.Awakened = false
	CombatService.Died:Fire(ent)
end

-- Optional per-entity incoming-hit interceptor (counter stances). Return true to negate the hit entirely
-- (no damage, no reaction). Weak keys: a stale entry can never keep an entity alive.
local counters: { [Entity]: (attacker: Entity, spec: HitSpec) -> boolean } = setmetatable(
	{},
	{ __mode = "k" }
) :: any
function CombatService.SetCounter(ent: Entity, fn: ((attacker: Entity, spec: HitSpec) -> boolean)?)
	counters[ent] = fn
end

function CombatService.ApplyHit(attacker: Entity?, target: Entity, spec: HitSpec): HitResult
	local result: HitResult =
		{ Hit = false, Blocked = false, Applied = 0, Killed = false, GuardBroken = false }
	local t = now()
	if not target.Alive or target.State == "Dead" or target.Protected then
		return result
	end
	local gate = CombatService.CanDamage
	if gate and attacker and attacker ~= target and not gate(attacker, target) then
		return result
	end
	local counter = counters[target]
	if
		counter
		and attacker
		and attacker ~= target
		and not spec.Uncounterable
		and counter(attacker, spec)
	then
		result.Hit = true
		result.Blocked = true -- attackers treat a countered hit like a blocked one (combos stop)
		return result
	end
	local dir = spec.Direction
	if not dir and attacker then
		local d = target.Root.Position - attacker.Root.Position
		d = Vector3.new(d.X, 0, d.Z)
		dir = if d.Magnitude > 1e-3 then d.Unit else flatLook(attacker.Root)
	end
	dir = dir or -flatLook(target.Root)

	-- A blocker only blocks attacks coming from in front of them.
	local facing = flatLook(target.Root)
	local fromFront = facing:Dot(-dir) > Config.Block.FrontDot
	local blocking = target.State == "Blocking" and fromFront

	local bonus = spec.Bonus
	if bonus == nil then
		bonus = if attacker then passiveBonus(attacker) else 0
	end
	local extra = CombatService.TargetBonus
	if extra and attacker and attacker ~= target then
		bonus = (bonus :: number) + extra(attacker, target)
	end

	local r = Damage.Resolve({
		Base = spec.Base,
		Bonus = bonus :: number,
		Health = target.Health,
		Guard = target.Guard,
		Blocked = blocking,
		GuardBreak = spec.GuardBreak == true,
		Invulnerable = t < target.InvulnUntil,
		Resistance = passiveResistance(target),
	})
	result.Hit = true
	result.Blocked = r.Blocked
	result.Applied = r.Applied
	result.GuardBroken = r.GuardBroken
	result.Killed = r.Killed
	target.Guard = r.GuardAfter
	target.LastGuardUse = t

	if t < target.InvulnUntil then
		return result
	end
	if attacker then
		attacker.LastCombat = t
		attacker.Model:SetAttribute("CombatUntil", t + Config.CombatTag.Duration)
	end
	target.LastCombat = t
	target.Model:SetAttribute("CombatUntil", t + Config.CombatTag.Duration)
	CombatService.DiagHits += 1

	local strength = spec.Strength or 0.6
	if r.Blocked and not r.GuardBroken then
		fx("Block", target.Model, target.Root.Position + dir * -1.5, strength)
		return result
	end
	-- Poise: bosses/brutes (Heavy) and any AWAKENED fighter mid-ability take damage but are never interrupted: a hit
	-- cannot cancel an ultimate-kit move (no stun, ragdoll, push or guard-break stun while swinging/casting).
	local armored = target.Heavy
		or (target.Awakened and (target.State == "Casting" or target.State == "Attacking"))
	if r.GuardBroken and not armored then
		setState(target, "Stunned", Config.Block.BreakStun)
		fx("GuardBreak", target.Model, target.Root.Position)
	end

	if r.Applied > 0 then
		target.Health -= r.Applied
		target.Humanoid.Health = math.max(target.Health, 0)
		if attacker then
			addUlt(attacker, Damage.UltGainDealt(r.Applied))
		end
		addUlt(target, Damage.UltGainTaken(r.Applied))
	end

	fx(
		"Hit",
		target.Model,
		spec.Kind,
		target.Root.Position,
		dir,
		strength,
		attacker and attacker.Model
	)

	if r.Killed then
		if attacker then
			addUlt(attacker, Config.Ultimate.Kill)
		end
		kill(target)
		return result
	end

	-- Reactions (a guard break already stunned the target). Heavy targets take damage only.
	local sRagdoll, sHitstun, sVelocity = spec.Ragdoll, spec.Hitstun, spec.Velocity
	if armored then
		sRagdoll, sHitstun, sVelocity = nil, nil, nil
	end
	if sRagdoll and sRagdoll > 0 then
		local granted = ComboGuard.Request(target.Chain, t, sRagdoll)
		if granted > 0 then
			setState(target, "Ragdolled", granted)
		end
	elseif
		sHitstun
		and sHitstun > 0
		and not r.GuardBroken
		and target.State ~= "Ragdolled" -- a light hit never stands a knocked-down fighter back up
	then
		local granted = ComboGuard.Request(target.Chain, t, sHitstun)
		if granted > 0 then
			setState(target, "Stunned", granted)
		end
	end
	local slam = target.State == "Ragdolled"
		and (spec.Slam == true or (sVelocity ~= nil and sVelocity.Y < 0))
	if slam then
		pinVictim(target)
		if spec.Crater then
			local floorY = floorUnder(target) or (target.Root.Position.Y - 3)
			fx(
				"Crater",
				target.Model,
				Vector3.new(target.Root.Position.X, floorY, target.Root.Position.Z),
				strength
			)
		end
	elseif sVelocity then
		CombatService.Push(target, sVelocity, spec.PushTime or 0.25, spec.Brake)
	end
	CombatService.Hit:Fire(attacker, target, spec, result)
	return result
end

-- ───────────────────────────── M1 ─────────────────────────────

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude

local function entityFromPart(part: BasePart): Entity?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local e = entities[model]
		if e then
			return e
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function lineClear(a: Entity, b: Entity): boolean
	rayParams.FilterDescendantsInstances = { a.Model, b.Model }
	local from = a.Root.Position
	local to = b.Root.Position
	return Workspace:Raycast(from, to - from, rayParams) == nil
end

-- Shared server hitbox query: boxes in front of `ent`, filters, dedupes, range + line-of-sight checks.
function CombatService.QueryBox(
	ent: Entity,
	forward: number,
	size: Vector3,
	exclude: { [Entity]: boolean }?,
	maxRange: number? -- defaults to Config.M1.MaxRange; abilities with long reach pass their own
): { Entity }
	local range = maxRange or Config.M1.MaxRange
	-- flat box: camera/root pitch never tilts or shifts the hitbox
	local look = flatLook(ent.Root)
	local cf =
		CFrame.lookAt(ent.Root.Position + look * forward, ent.Root.Position + look * (forward + 1))
	overlap.FilterDescendantsInstances = { ent.Model }
	local found: { [Entity]: boolean } = {}
	local list: { Entity } = {}
	if CombatService.ShowHitboxes then
		fx("Hitbox", cf, size)
	end
	for _, part in Workspace:GetPartBoundsInBox(cf, size, overlap) do
		local e = entityFromPart(part)
		if
			e
			and e ~= ent
			and not found[e]
			and e.Alive
			and not e.Protected
			and not (exclude and exclude[e])
		then
			local off = e.Root.Position - ent.Root.Position
			local reach = if e.HitReach
				then math.max(0, Vector3.new(off.X, 0, off.Z).Magnitude - e.HitReach)
				else off.Magnitude
			if reach <= range and lineClear(ent, e) then
				found[e] = true
				table.insert(list, e)
			end
		end
	end
	return list
end

-- Airborne = Humanoid says so, is in a jump/fall state, or the root is clearly above standing height.
-- (FloorMaterial lags on the server for client-owned characters, so the height check is the reliable one.)
local function isAirborne(ent: Entity): boolean
	local h = ent.Humanoid
	if h.FloorMaterial == Enum.Material.Air then
		return true
	end
	local st = h:GetState()
	if st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall then
		return true
	end
	local floorY = floorUnder(ent)
	return floorY ~= nil and ent.Root.Position.Y - floorY > h.HipHeight + ent.Root.Size.Y / 2 + 1
end

-- Both fighters threw a punch at each other at the same moment: nobody takes damage, both are thrown back.
local function trade(a: Entity, b: Entity)
	local t = now()
	local gap = b.Root.Position - a.Root.Position
	local dir = Vector3.new(gap.X, 0, gap.Z)
	dir = if dir.Magnitude > 1e-3 then dir.Unit else flatLook(a.Root)
	for _, side in { { a, -dir }, { b, dir } } do
		local ent, away = side[1] :: Entity, side[2] :: Vector3
		ent.SwingPending = false
		ent.M1Index = 0
		ent.LastCombat = t
		ent.Model:SetAttribute("CombatUntil", t + Config.CombatTag.Duration)
		setState(ent, "Stunned", Config.Trade.Stun)
		CombatService.Push(ent, away * Config.Trade.Knockback, 0.18, true)
	end
	fx("Trade", a.Model, b.Model, (a.Root.Position + b.Root.Position) / 2)
end

local function tradePartner(ent: Entity, victims: { Entity }): Entity?
	for _, v in victims do
		if
			v.SwingPending
			and v.State == "Attacking"
			and math.abs(v.M1LastStart - ent.M1LastStart) <= Config.Trade.Window
			and flatLook(v.Root):Dot(-flatLook(ent.Root)) > 0.5
		then
			return v
		end
	end
	return nil
end

local function resolveM1(ent: Entity, idx: number, variant: string, seq: number)
	if ent.Seq ~= seq or not ent.Alive then
		return -- interrupted or dead during wind-up
	end
	local size = Vector3.new(Config.M1.HitboxWidth, Config.M1.HitboxHeight, Config.M1.HitboxDepth)
	if idx == 4 and variant == "Normal" and isAirborne(ent) then
		variant = "Downslam" -- the jump reached the server after the swing started
	end
	if variant == "Downslam" then
		-- the caster is in the air above the victim: reach well below the root so the slam always connects
		size = Vector3.new(size.X, size.Y + Config.M1.DownslamReachDown, size.Z)
	end
	local victims = CombatService.QueryBox(
		ent,
		m1(ent, "Reach"),
		size,
		nil,
		if variant == "Downslam" then Config.M1.MaxRange + 4 else nil
	)
	local partner = tradePartner(ent, victims)
	if partner then
		trade(ent, partner)
		return
	end
	ent.SwingPending = false
	local bonus = passiveBonus(ent) -- snapshot at resolution start
	local look = flatLook(ent.Root)
	if idx >= 3 and CombatService.OnBoxImpact then
		CombatService.OnBoxImpact(
			ent.Root.CFrame * CFrame.new(0, 0, -m1(ent, "Reach")),
			size,
			look,
			if idx == 4 then 1 else 0.4
		)
	end
	for _, v in victims do
		local spec: HitSpec = {
			Base = m1(ent, "Damage")[idx],
			Bonus = bonus,
			Direction = look,
			Kind = "M1_" .. idx,
			Strength = 0.5,
		}
		if idx < 4 then
			spec.Hitstun = m1(ent, "Hitstun")[idx]
			spec.Velocity = look * 7
			spec.PushTime = 0.1
			spec.Brake = true
		else
			spec.Strength = 1.2
			if variant == "Uppercut" then
				spec.Kind = "Uppercut"
				spec.Ragdoll = Config.M1.UppercutRagdoll
				spec.Velocity = look * 6 + Vector3.new(0, Config.M1.UppercutLaunch, 0)
				spec.PushTime = 0.3
			elseif variant == "Downslam" then
				spec.Kind = "Downslam"
				spec.Ragdoll = Config.M1.DownslamRagdoll
				spec.Velocity = Vector3.new(0, Config.M1.DownslamVelocity, 0)
				spec.Slam = true
				spec.Crater = true
				spec.PushTime = 0.25
			else
				spec.Ragdoll = m1(ent, "FinisherRagdoll")
				spec.Velocity = look * m1(ent, "FinisherKnockback") + Vector3.new(0, 14, 0)
				spec.PushTime = 0.3
			end
		end
		local result = CombatService.ApplyHit(ent, v, spec)
		if idx == 4 and result.Blocked and ent.Seq == seq then
			ent.NextM1At += Config.Combo.BlockedFinisherPunish
			ent.StateUntil = ent.NextM1At
			ent.M1Index = 0
		elseif idx < 4 and result.Applied > 0 and ent.Seq == seq and ent.State == "Attacking" then
			ent.Model:SetAttribute("DashCancel", true) -- hit confirm: may side/back dash out of recovery
		end
	end
	if #victims == 0 and idx == 4 then
		ent.NextM1At += 0.5 -- whiffed finisher is punishable
		ent.StateUntil = ent.NextM1At
		ent.M1Index = 0
	end
end

function CombatService.TryM1(ent: Entity, upHeld: boolean?, _pitch: number?): boolean
	local t = now()
	if not ent.Alive then
		return false
	end
	if not States.Can(ent.State, "M1") or t < ent.NextM1At then
		-- bounded input buffer: only counts near the end of recovery, never skips recovery
		if ent.State == "Attacking" and t >= ent.NextM1At - Config.M1.BufferWindow then
			ent.Buffered = true
		end
		return false
	end
	if t - ent.M1LastStart > Config.M1.ComboTimeout then
		ent.M1Index = 0
	end
	local idx = ent.M1Index + 1
	if idx > Config.M1ComboLength then
		idx = 1
	end
	ent.M1Index = idx
	ent.M1LastStart = t
	local airborne = isAirborne(ent)
	local variant = "Normal"
	if idx == 4 then
		if airborne then
			variant = "Downslam"
		elseif upHeld then
			variant = "Uppercut" -- jump held on the ground; the downslam is the airborne version
		end
	end
	ent.Buffered = false
	-- attack-speed passives shorten wind-up and recovery; the floor stops any bonus from chaining swings endlessly
	local speedBonus = math.clamp(ent.AttackSpeed, 0, 0.5)
	local recovery: number = m1(ent, "Recovery")[idx]
	local windup: number = m1(ent, "Windup")[idx]
	if speedBonus > 0 then
		recovery = math.min(recovery, math.max(Config.M1.MinRecovery, recovery / (1 + speedBonus)))
		windup = math.max(0.06, windup / (1 + speedBonus))
	end
	ent.Model:SetAttribute("ComboStep", idx)
	setState(ent, "Attacking", recovery)
	ent.NextM1At = t + recovery
	local seq = ent.Seq
	ent.SwingPending = true
	fx("M1", ent.Model, idx, variant)
	task.delay(windup, resolveM1, ent, idx, variant, seq)
	return true
end

-- ───────────────────────────── block / dash / recover ─────────────────────────────

function CombatService.SetBlock(ent: Entity, down: boolean)
	local t = now()
	ent.BlockHeld = down
	if down then
		if
			ent.State == "Blocking"
			or not States.Can(ent.State, "Block")
			or t < ent.BlockReadyAt
		then
			return
		end
		setState(ent, "Blocking")
		ent.Seq += 1
	elseif ent.State == "Blocking" then
		ent.BlockReadyAt = t + Config.Block.ReleaseCooldown
		setState(ent, "Idle")
	end
end

local dashDirs: { [string]: Vector3 } = {
	F = Vector3.new(0, 0, -1),
	B = Vector3.new(0, 0, 1),
	L = Vector3.new(-1, 0, 0),
	R = Vector3.new(1, 0, 0),
}

-- First enemy the dasher is touching (flat distance <= StopDistance, roughly in front).
local function contactEnemy(ent: Entity, dir: Vector3): Entity?
	local best: Entity? = nil
	local bestDist = Config.Dash.StopDistance + 1 -- replication allowance
	for _, e in entities do
		if e ~= ent and e.Alive and not e.Protected then
			local gap = e.Root.Position - ent.Root.Position
			local flatGap = Vector3.new(gap.X, 0, gap.Z)
			local d = flatGap.Magnitude
			if d <= bestDist and (d < 0.6 or flatGap.Unit:Dot(dir) >= 0.2) then
				best, bestDist = e, d
			end
		end
	end
	return best
end

-- Players move their own character (the client predicts the same DashMath curve); the server owns permission,
-- state, cooldown and contact. Entities without a client (dummies, bots) are moved here.
function CombatService.Dash(ent: Entity, dirKey: string): boolean
	local t = now()
	local local_ = dashDirs[dirKey]
	local name = DashMath.Profile(dirKey)
	if
		not local_
		or not name
		or not (States.Can(ent.State, "Dash") or (dirKey ~= "F" and ent.State == "Attacking" and ent.Model:GetAttribute(
			"DashCancel"
		)))
		or t < (ent.DashReady[name] or 0)
	then
		if ent.Player then
			Remotes.Fx:FireClient(ent.Player, "DashRejected")
		end
		return false
	end
	local profile = (Config.Dash :: any)[name]
	local speedMult = passiveSpeedMult(ent)
	ent.DashReady[name] = t + profile.Cooldown - Config.Dash.CooldownLeeway
	setState(ent, "Dashing", profile.Duration + profile.Recovery)
	local seq = ent.Seq
	local dir = ent.Root.CFrame:VectorToWorldSpace(local_)
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	clearMover(ent)

	local lv: LinearVelocity? = nil
	if not ent.Player then
		local att = Instance.new("Attachment")
		att.Name = "CombatPushAttachment"
		att.Parent = ent.Root
		local m = Instance.new("LinearVelocity")
		m.Attachment0 = att
		m.RelativeTo = Enum.ActuatorRelativeTo.World
		m.ForceLimitMode = Enum.ForceLimitMode.PerAxis
		m.MaxAxesForce = Vector3.new(1e6, 0, 1e6)
		m.VectorVelocity = Vector3.zero
		m.Parent = ent.Root
		ent.Mover = m
		lv = m
	end
	fx("Dash", ent.Model, dirKey, dir)

	local elapsed = 0
	local conn: RBXScriptConnection
	local function stopMover()
		if lv and ent.Mover == lv then
			clearMover(ent)
		end
	end
	conn = RunService.Heartbeat:Connect(function(dt: number)
		if not ent.Alive or ent.Seq ~= seq or ent.State ~= "Dashing" then
			conn:Disconnect()
			stopMover()
			return
		end
		if lv then
			lv.VectorVelocity = dir
				* DashMath.Speed(profile.Distance * speedMult, profile.Duration, elapsed, dt)
		end
		elapsed += dt
		if dirKey == "F" then
			local velocity = ent.Root.AssemblyLinearVelocity
			local flat = Vector3.new(velocity.X, 0, velocity.Z)
			local heading = if flat.Magnitude > 10 then flat.Unit else flatLook(ent.Root)
			local victim = contactEnemy(ent, heading)
			if victim then
				conn:Disconnect()
				stopMover()
				CombatService.ApplyHit(ent, victim, {
					Base = Config.Dash.ContactDamage,
					Direction = heading,
					Hitstun = Config.Dash.ContactStun,
					Velocity = heading * 14,
					PushTime = 0.12,
					Brake = true,
					Kind = "dash_lunge",
					Strength = 0.8,
				})
				return
			end
		end
		if elapsed >= profile.Duration then
			conn:Disconnect()
			stopMover()
		end
	end)
	return true
end

function CombatService.Recover(ent: Entity, dirKey: string): boolean
	local t = now()
	if not States.Can(ent.State, "Recover") or t < ent.RecoverReadyAt then
		return false
	end
	local local_ = dashDirs[dirKey] or dashDirs.B
	ent.RecoverReadyAt = t + Config.Recover.Cooldown
	local flat = ent.Root.CFrame:VectorToWorldSpace(local_)
	flat = Vector3.new(flat.X, 0, flat.Z).Unit
	setState(ent, "Dashing", 0.3)
	ent.InvulnUntil = t + 0.15 -- brief, defined window only
	CombatService.Push(ent, flat * Config.Recover.Speed + Vector3.new(0, 8, 0), 0.2)
	ent.Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	fx("Recover", ent.Model)
	return true
end

-- ───────────────────────────── abilities & awakening ─────────────────────────────

local function abilityFor(ent: Entity, slot: number): Types.Ability?
	local s = ent.Streamer
	if not s then
		return nil
	end
	return (if ent.Awakened then s.Awakened else s.Abilities)[slot]
end

function CombatService.ResetCooldowns(ent: Entity)
	table.clear(ent.Cooldowns)
	local p = ent.Player
	if p then
		Remotes.Cooldown:FireClient(p, "*", 0, 0)
	end
end

function CombatService.StartCooldown(ent: Entity, ability: Types.Ability)
	if ent.Dev.NoCooldowns then
		return
	end
	local ready = now() + ability.Cooldown
	ent.Cooldowns[ability.Id] = ready
	if ent.Player then
		Remotes.Cooldown:FireClient(ent.Player, ability.Id, ready, ability.Cooldown)
	end
end

function CombatService.TryAbility(ent: Entity, slot: number): boolean
	local ability = abilityFor(ent, slot)
	if not ability or not ent.Alive then
		return false
	end
	local t = now()
	local confirmed = ent.State == "Attacking" and ent.Model:GetAttribute("DashCancel") == true
	if not (States.Can(ent.State, "Ability") or confirmed) then
		if ent.State == "Attacking" or ent.State == "Dashing" or ent.State == "Casting" then
			ent.QueuedSlot, ent.QueuedAt = slot, t
		end
		return false
	end
	if t < (ent.Cooldowns[ability.Id] or 0) then
		return false
	end
	local runner = abilityRunners[ability.Id]
	if not runner then
		return false -- not implemented yet: no cooldown consumed
	end
	ent.QueuedSlot = nil
	if confirmed then
		ent.Seq += 1
		ent.M1Index = 0
		setState(ent, "Idle")
	end
	runner(ent, ability, { Slot = slot })
	return true
end

function CombatService.EndAwakening(ent: Entity)
	if ent.Awakened then
		ent.Awakened = false
		ent.Ult = 0
		fx("AwakenEnd", ent.Model)
	end
end

function CombatService.Awaken(ent: Entity, force: boolean?): boolean
	if not ent.Streamer or not ent.Alive or ent.Awakened then
		return false
	end
	if not States.Can(ent.State, "Awaken") then
		return false
	end
	if ent.Ult < Config.HypeMax - 1e-6 and not force then
		return false
	end
	if not force and CombatService.InterceptAwaken and CombatService.InterceptAwaken(ent) then
		return true
	end
	ent.Ult = Config.HypeMax
	-- No duration: setState caps timed states at Safety.MaxStunTime (4s), which would end the 10s
	-- transformation early. The delayed callback below owns the exit (and Seq cancels it on interrupts).
	setState(ent, "Awakening")
	local seq = ent.Seq
	local timing = ent.Streamer.Awakening
	local transformTime = if timing then timing.TransformTime else Config.Ultimate.TransformTime
	local popTime = if timing then timing.PopTime else Config.Ultimate.PopTime
	ent.InvulnUntil = now() + transformTime -- explicit, bounded transformation protection
	fx("Awaken", ent.Model, transformTime)
	-- Arena blast at the cinematic's pop: every other entity in range is shoved outward and briefly ragdolled
	-- (a few studs of knockback, not a launch; no damage).
	task.delay(popTime, function()
		if ent.Seq ~= seq or not ent.Alive or ent.State ~= "Awakening" then
			return
		end
		local origin = ent.Root.Position
		for _, other in entities do
			if other ~= ent and other.Alive then
				local off = Vector3.new(
					other.Root.Position.X - origin.X,
					0,
					other.Root.Position.Z - origin.Z
				)
				if off.Magnitude <= Config.Ultimate.BlastRadius then
					local dir = if off.Magnitude > 1e-3 then off.Unit else Vector3.zAxis
					local falloff = 1 - 0.5 * off.Magnitude / Config.Ultimate.BlastRadius
					local streamerDef = ent.Streamer
					local popDamage = if streamerDef and streamerDef.Id == "caseoh"
						then Config.CaseOh.UltBlastDamage * falloff
						else 0
					CombatService.ApplyHit(ent, other, {
						Base = popDamage,
						Direction = dir,
						Kind = "ultimate_pop",
						Uncounterable = true,
						Strength = 1.2,
						Ragdoll = 1.0,
						Velocity = dir * Config.Ultimate.BlastPush * falloff
							+ Vector3.new(0, 12, 0),
						PushTime = 0.25,
					})
				end
			end
		end
	end)
	task.delay(transformTime, function()
		if ent.Seq ~= seq or not ent.Alive or ent.State ~= "Awakening" then
			return
		end
		ent.Awakened = true -- awakened clock starts only after the transformation completes
		ent.AwakenEndsAt = now() + Config.Ultimate.AwakenDuration
		setState(ent, "Idle")
	end)
	return true
end

-- Enter awakened play right now (no transformation): used when a shared cinematic already played it.
-- onCooldown: awakened slot that starts on its full cooldown; the other awakened slots start ready.
function CombatService.BeginAwakened(ent: Entity, onCooldown: number?)
	local streamer = ent.Streamer
	if not streamer or not ent.Alive then
		return
	end
	for _, a in streamer.Awakened do
		ent.Cooldowns[a.Id] = nil
		if ent.Player then
			Remotes.Cooldown:FireClient(ent.Player, a.Id, 0, 0)
		end
	end
	ent.Ult = Config.HypeMax
	ent.Awakened = true
	ent.AwakenEndsAt = now() + Config.Ultimate.AwakenDuration
	local penalty = onCooldown and streamer.Awakened[onCooldown]
	if penalty then
		-- written directly (not StartCooldown) so the dev "no cooldowns" toggle cannot skip the event rule
		local ready = now() + penalty.Cooldown
		ent.Cooldowns[penalty.Id] = ready
		if ent.Player then
			Remotes.Cooldown:FireClient(ent.Player, penalty.Id, ready, penalty.Cooldown)
		end
	end
	publish(ent)
end

-- Authoritative defeat through the normal death path (secret event outcome).
function CombatService.Defeat(ent: Entity)
	ent.Ult = 0
	kill(ent)
end

-- ───────────────────────────── lifecycle ─────────────────────────────

-- Server-internal events: CombatService.Died.Event / CombatService.Hit.Event (fired through the BindableEvent).
local diedBindable = Instance.new("BindableEvent")
local hitBindable = Instance.new("BindableEvent")
CombatService.Died = {
	Event = diedBindable.Event,
	Fire = function(_self: any, e: Entity)
		diedBindable:Fire(e)
	end,
} :: any
CombatService.Hit = {
	Event = hitBindable.Event,
	Fire = function(_self: any, a: Entity?, t: Entity, s: HitSpec, r: HitResult)
		hitBindable:Fire(a, t, s, r)
	end,
} :: any

function CombatService.Register(
	model: Model,
	opts: { IsDummy: boolean?, Player: Player?, StreamerId: string? }
): Entity?
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") then
		return nil
	end
	local streamer = if opts.StreamerId then getStreamer(opts.StreamerId) else nil
	local max = if streamer then streamer.MaxHealth else Config.MaxHealth
	local ent: Entity = {
		Model = model,
		Humanoid = hum,
		Root = root,
		Player = opts.Player,
		IsDummy = opts.IsDummy == true,
		Streamer = streamer,
		Health = max,
		MaxHealth = max,
		Ult = 0,
		Guard = Config.Block.Guard,
		State = "Idle",
		StateUntil = math.huge,
		Seq = 0,
		LastCombat = -1e9,
		LastGuardUse = -1e9,
		M1Index = 0,
		M1LastStart = -1e9,
		NextM1At = 0,
		Buffered = false,
		UpHeld = false,
		LookPitch = 0,
		Sprinting = false,
		BlockReadyAt = 0,
		BlockHeld = false,
		SwingPending = false,
		QueuedSlot = nil,
		QueuedAt = 0,
		Chain = ComboGuard.New(),
		DashReady = {},
		RecoverReadyAt = 0,
		InvulnUntil = 0,
		Cooldowns = {},
		Awakened = false,
		AwakenEndsAt = 0,
		Alive = true,
		Mover = nil,
		ServerOwned = false,
		AttackSpeed = 0,
		Tokens = Config.Safety.MaxActionsPerSecond,
		TokenAt = os.clock(),
		Dev = { NoCooldowns = false, PassiveEnabled = true },
		Brain = nil,
		Published = {},
		Protected = false,
	}
	hum.MaxHealth = max
	hum.Health = max
	hum.BreakJointsOnDeath = false
	entities[model] = ent
	CollectionService:AddTag(model, "CombatEntity")
	model:SetAttribute("Alive", true)
	model:SetAttribute("IsDummy", ent.IsDummy)
	model:SetAttribute("StreamerId", opts.StreamerId or "")
	model:SetAttribute("State", "Idle")
	applySpeed(ent)
	publish(ent)
	hum.Died:Connect(function()
		if ent.Alive then
			kill(ent) -- void death, reset, etc.
		end
	end)
	model.Destroying:Connect(function()
		clearMover(ent)
		entities[model] = nil
	end)
	return ent
end

function CombatService.Unregister(model: Model)
	local e = entities[model]
	if e then
		clearMover(e)
		entities[model] = nil
	end
end

-- Heal helper for dev tools (clamped, only while alive).
function CombatService.SetHealth(ent: Entity, value: number)
	if not ent.Alive then
		return
	end
	ent.Health = math.clamp(value, 1, ent.MaxHealth)
	ent.Humanoid.Health = ent.Health
end

-- Authorised healing (abilities only). Dead entities and non-positive amounts heal nothing; returns the amount applied.
function CombatService.Heal(ent: Entity, amount: number): number
	if not ent.Alive or ent.State == "Dead" or amount ~= amount or amount <= 0 then
		return 0
	end
	local before = ent.Health
	ent.Health = math.min(ent.MaxHealth, ent.Health + amount)
	ent.Humanoid.Health = ent.Health
	return ent.Health - before
end

-- Switch a live entity to another streamer in place: every passive modifier, cooldown, awakening and stance
-- of the previous character is dropped (modifiers are derived from the new streamer's passive only).
function CombatService.SetStreamer(ent: Entity, id: string): boolean
	local streamer = getStreamer(id)
	if not streamer or not ent.Alive or ent.Protected then
		return false
	end
	if ent.Awakened or ent.State == "Awakening" then
		fx("AwakenEnd", ent.Model)
	end
	ent.Seq += 1 -- cancels any in-flight ability/awakening callbacks of the old character
	ent.Streamer = streamer
	ent.MaxHealth = streamer.MaxHealth
	ent.Health = streamer.MaxHealth
	ent.Ult = 0
	ent.Awakened = false
	ent.Guard = Config.Block.Guard
	ent.InvulnUntil = 0
	ent.M1Index = 0
	ent.AttackSpeed = 0
	table.clear(ent.Cooldowns)
	counters[ent] = nil
	inputHooks[ent] = nil
	clearMover(ent)
	ent.Humanoid.MaxHealth = streamer.MaxHealth
	ent.Humanoid.Health = streamer.MaxHealth
	ent.Model:SetAttribute("StreamerId", id)
	ent.Model:SetAttribute("Awakened", false)
	table.clear(ent.Published) -- force every attribute (including PassiveTier) to republish
	setState(ent, "Idle")
	if ent.Player then
		ent.Player:SetAttribute("StreamerId", id)
		Remotes.Cooldown:FireClient(ent.Player, "*", 0, 0)
	end
	publish(ent)
	return true
end

-- ───────────────────────────── remote intake ─────────────────────────────

local validDirs = { F = true, B = true, L = true, R = true }

local function takeToken(ent: Entity): boolean
	local t = os.clock()
	ent.Tokens = math.min(
		Config.Safety.MaxActionsPerSecond,
		ent.Tokens + (t - ent.TokenAt) * Config.Safety.MaxActionsPerSecond
	)
	ent.TokenAt = t
	if ent.Tokens < 1 then
		return false
	end
	ent.Tokens -= 1
	return true
end

Remotes.Action.OnServerEvent:Connect(
	function(player: Player, action: unknown, arg: unknown, arg2: unknown, arg3: unknown)
		local ent = CombatService.ForPlayer(player)
		if not ent or type(action) ~= "string" or not ent.Alive then
			return
		end
		if not takeToken(ent) then
			return
		end
		if action == "M1" then
			local upHeld = type(arg2) == "boolean" and arg2
			ent.UpHeld = upHeld
			if type(arg3) == "number" and arg3 == arg3 then
				ent.LookPitch = math.clamp(arg3, -90, 90) -- intent only: never trusted beyond variant choice
			end
			CombatService.TryM1(ent, upHeld, ent.LookPitch)
		elseif action == "Block" then
			if type(arg) == "boolean" then
				CombatService.SetBlock(ent, arg)
			end
		elseif action == "Dash" then
			if type(arg) == "string" and validDirs[arg] then
				if ent.State == "Ragdolled" then
					CombatService.Recover(ent, arg)
				else
					CombatService.Dash(ent, arg)
				end
			end
		elseif action == "Sprint" then
			if type(arg) == "boolean" then
				ent.Sprinting = arg and States.Can(ent.State, "Sprint")
				applySpeed(ent)
			end
		elseif action == "Ability" then
			if
				type(arg) == "number"
				and arg >= 1
				and arg <= Config.AbilitySlots
				and arg % 1 == 0
			then
				local hook = inputHooks[ent]
				if not (hook and hook(arg)) then
					CombatService.TryAbility(ent, arg)
				end
			end
		elseif action == "Character" then
			-- Character select: allowed only for the known playable ids, and only while idle and not awakened.
			if
				type(arg) == "string"
				and table.find(Roster, arg) ~= nil
				and (CombatService.CanSelect == nil or CombatService.CanSelect(player, arg))
				and ent.State == "Idle"
				and not ent.Awakened
				and ent.Streamer ~= nil
				and ent.Streamer.Id ~= arg
				and now() >= ent.LastCombat + Config.CombatTag.Duration
				and now() >= ((player:GetAttribute("SwitchReadyAt") :: number?) or 0)
			then
				-- switching resets the character: a fresh respawn as the new fighter
				player:SetAttribute("SwitchReadyAt", now() + Config.CharacterSwitch.Cooldown)
				player:SetAttribute("StreamerId", arg)
				task.spawn(function()
					player:LoadCharacter()
				end)
			end
		elseif action == "Awaken" then
			CombatService.Awaken(ent, false)
		end
	end
)

-- ───────────────────────────── tick ─────────────────────────────

RunService.Heartbeat:Connect(function(dt: number)
	local t = now()
	for _, ent in entities do
		if ent.Alive and not ent.Root:IsDescendantOf(Workspace) and ent.Player then
			-- the body fell into the void (parts destroyed) while the Humanoid lived: respawn instead of soft-locking
			kill(ent)
			task.spawn(function()
				task.wait(1)
				if ent.Player and ent.Player.Parent and ent.Player.Character == ent.Model then
					ent.Player:LoadCharacter()
				end
			end)
		elseif ent.Alive then
			-- reconcile Roblox's own regen / stray writes: our Health value is the truth
			local hh = ent.Humanoid.Health
			if hh > ent.Health + 0.01 then
				ent.Humanoid.Health = ent.Health
			elseif hh < ent.Health - 0.01 then
				ent.Health = math.max(hh, 0)
			end

			-- custom regeneration
			if t - ent.LastCombat >= Config.Regen.Delay and ent.Health < ent.MaxHealth then
				ent.Health = math.min(ent.MaxHealth, ent.Health + Config.Regen.PerSecond * dt)
				ent.Humanoid.Health = ent.Health
			end

			-- guard regen
			if ent.State ~= "Blocking" and t - ent.LastGuardUse >= Config.Block.GuardRegenDelay then
				ent.Guard =
					math.min(Config.Block.Guard, ent.Guard + Config.Block.GuardRegenPerSecond * dt)
			end

			-- awakening drain
			if ent.Awakened then
				ent.Ult -= Config.HypeMax / Config.Ultimate.AwakenDuration * dt
				if ent.Ult <= 0 or t >= ent.AwakenEndsAt then
					CombatService.EndAwakening(ent)
				end
			end

			tickPin(ent)

			-- an ability pressed just before becoming free comes out on the first free frame
			if ent.QueuedSlot and ent.State == "Idle" then
				local slot = ent.QueuedSlot :: number
				ent.QueuedSlot = nil
				if t - ent.QueuedAt <= Config.AbilityBuffer then
					CombatService.TryAbility(ent, slot)
				end
			end

			-- state expiry
			if ent.State ~= "Idle" and t >= ent.StateUntil then
				local was = ent.State
				toNeutral(ent)
				if was == "Attacking" and ent.Buffered then
					CombatService.TryM1(ent, ent.UpHeld)
				end
			end
			if ent.BlockHeld and ent.State == "Idle" and t >= ent.BlockReadyAt then
				CombatService.SetBlock(ent, true) -- F held through a stun or dash
			end
			publish(ent)
		end
	end
end)

Players.RespawnTime = 3

return CombatService
