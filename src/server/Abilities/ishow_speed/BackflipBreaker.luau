--!strict
-- BACKFLIP BREAKER (key 4): a counter. The caster coils for WINDOW seconds. If an eligible melee hit lands
-- on them in that window it is negated (0 damage, no hitstun), the attacker is staggered, and the caster flips with a
-- guard-breaking kick that launches them up, leaps after them and heel-drops them into the floor (8 + 12 damage). If
-- nothing triggers, the move fails and the caster is left in a long, punishable recovery.
--
-- Eligibility rule (documented): ANY incoming hit that has an attacker entity, comes from within
-- TRIGGER_RANGE studs, and is NOT (a) a Backflip Breaker kick (no counter-vs-counter recursion) or
-- (b) a projectile (hit Kind starting with "the_final_goal"; projectiles and other ranged kinds are never
-- countered). Hooks into CombatService.ApplyHit through CombatService.SetCounter.
local CombatService = require("../../Combat/CombatService")
local Workspace = game:GetService("Workspace")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local WINDOW = 0.5 -- allowed 0.4-0.6
local FAIL_RECOVERY = 0.8
local TRIGGER_RANGE = 12
local CROUCH = 0.15 -- trigger -> takeoff (BackflipKick anticipation crouch)
local KICK_DELAY = 0.26 -- trigger -> foot connects (matches BackflipKick "Impact" marker, ~0.11 s into the jump)
local KICK_REACH = 18 -- the caster is already ~5 studs up and back at contact, the staggered attacker stands still
local CLIP_LENGTH = 1.25 -- BackflipKick: crouch, flip, landing crouch, rise to stance
local JUMP_HEIGHT = 7 -- studs
local HOP_DIST = 4 -- studs backwards: he stays under them for the follow-up
local LAUNCH_SPEED = 46 -- the kick sends them up
local LAUNCH_RAGDOLL = 1.6
local LEAP_DELAY = 0.2 -- finishes the flip while they rise
local LEAP_TIME = 0.28
local SPIKE_IMPACT = 0.18 -- BreakerDrop start -> heel lands ("Impact" marker)
local DROP_TIME = 0.24
local KNOCKDOWN = 1.3
local STAGGER = 0.5 -- the countered attacker is staggered until the kick connects
local SAFE_MARGIN = 2.5

local NON_COUNTERABLE_PREFIXES = { "backflip_breaker", "the_final_goal" }

local function counterable(kind: string): boolean
	for _, prefix in NON_COUNTERABLE_PREFIXES do
		if string.sub(kind, 1, #prefix) == prefix then
			return false
		end
	end
	return true
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 3) -- safety cap; cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	CombatService.TakeControl(ent) -- server positions the backflip hop
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	local triggeredBy: CombatService.Entity? = nil
	local armed = true
	CombatService.SetCounter(ent, function(attacker, spec)
		if not armed or triggeredBy or not alive() or not attacker.Alive then
			return false
		end
		if not counterable(spec.Kind) then
			return false
		end
		if (attacker.Root.Position - ent.Root.Position).Magnitude > TRIGGER_RANGE then
			return false
		end
		triggeredBy = attacker
		armed = false
		return true -- negate: no damage, no hitstun
	end)

	-- Flipping at speed must never leave him tumbling: no FallingDown/Ragdoll while casting, upright on every exit.
	local hum = ent.Humanoid
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	local hopMover: LinearVelocity? = nil
	local hopAttachment: Attachment? = nil
	local function clearHop()
		if hopMover then
			hopMover:Destroy()
			hopMover = nil
		end
		if hopAttachment then
			hopAttachment:Destroy()
			hopAttachment = nil
		end
	end
	local function cleanup()
		clearHop()
		ent.Root.Anchored = false -- anchored while airborne for the heel drop
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
		hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
		if not ent.Alive or ent.State == "Ragdolled" then
			return
		end
		local root = ent.Root
		local look = CombatService.FlatLook(root)
		root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
		root.AssemblyAngularVelocity = Vector3.zero
		local st = hum:GetState()
		if
			st == Enum.HumanoidStateType.FallingDown
			or st == Enum.HumanoidStateType.Ragdoll
			or st == Enum.HumanoidStateType.Physics
			or st == Enum.HumanoidStateType.PlatformStanding
		then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	local function disarm()
		armed = false
		CombatService.SetCounter(ent, nil)
	end
	local function finish(extra: number)
		disarm()
		if extra > 0 then
			task.wait(extra)
		end
		cleanup()
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Stance")
		local t0 = os.clock()
		while os.clock() - t0 < WINDOW and not triggeredBy do
			task.wait()
			if not alive() then
				disarm()
				cleanup()
				fx("Ability", ent.Model, id, "End")
				return
			end
		end
		disarm()
		local attacker = triggeredBy :: CombatService.Entity?
		if not attacker then
			fx("Ability", ent.Model, id, "Fail")
			finish(FAIL_RECOVERY) -- whiffed counter: long punishable recovery
			return
		end
		if not alive() then
			cleanup()
			fx("Ability", ent.Model, id, "End")
			return
		end

		-- COUNTER! face the attacker, brief protection, stagger them, hop back.
		local toAttacker = attacker.Root.Position - ent.Root.Position
		toAttacker = Vector3.new(toAttacker.X, 0, toAttacker.Z)
		local face = if toAttacker.Magnitude > 1e-3
			then toAttacker.Unit
			else CombatService.FlatLook(ent.Root)
		ent.Root.CFrame = CFrame.lookAt(ent.Root.Position, ent.Root.Position + face)
		ent.InvulnUntil = math.max(ent.InvulnUntil, CombatService.Now() + KICK_DELAY + 0.3)
		if attacker.Alive and attacker.State ~= "Ragdolled" then
			CombatService.SetState(attacker, "Stunned", STAGGER)
		end
		if CombatService.AddUlt then
			CombatService.AddUlt(ent, Config.Ultimate.Counter)
		end

		fx("Ability", ent.Model, id, "Counter", 1, attacker.Model, face)
		local tCounter = os.clock()

		-- anticipation crouch, then an explosive backwards jump: the flip's height and distance come from real
		-- physics (gravity) and are capped by the free space behind/above us
		task.wait(CROUCH)
		if not alive() then
			cleanup()
			fx("Ability", ent.Model, id, "End")
			return
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local excl: { Instance } = {}
		for model in CombatService.All() do
			table.insert(excl, model)
		end
		params.FilterDescendantsInstances = excl
		local origin = ent.Root.Position
		local back = -face
		local backCast = Workspace:Raycast(origin, back * (HOP_DIST + SAFE_MARGIN), params)
		local dist = HOP_DIST
		if backCast then
			dist = math.clamp(backCast.Distance - SAFE_MARGIN, 0, HOP_DIST)
		end
		local upCast = Workspace:Raycast(origin, Vector3.new(0, JUMP_HEIGHT + 4, 0), params)
		local height = JUMP_HEIGHT
		if upCast then
			height = math.clamp(upCast.Distance - 4, 1.5, JUMP_HEIGHT)
		end
		local g = Workspace.Gravity
		local vy = math.sqrt(2 * g * height)
		local airTime = 2 * vy / g
		ent.Root.AssemblyLinearVelocity = Vector3.new(0, vy, 0)
		-- the Humanoid would kill sideways velocity, so hold only the horizontal plane with a plane-mode mover
		local att = Instance.new("Attachment")
		att.Name = "BackflipHopAttachment"
		att.Parent = ent.Root
		local lv = Instance.new("LinearVelocity")
		lv.Name = "BackflipHop"
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
		lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
		local h = back * (dist / airTime)
		lv.PlaneVelocity = Vector2.new(h.X, h.Z)
		lv.MaxForce = 1e6
		lv.Parent = ent.Root
		hopMover, hopAttachment = lv, att
		task.delay(airTime, clearHop)
		fx("Ability", ent.Model, id, "Jump", 1, origin, back)

		task.wait(math.max(0, KICK_DELAY - (os.clock() - tCounter)))
		if not alive() then
			cleanup()
			fx("Ability", ent.Model, id, "End")
			return
		end

		-- If the attacker died meanwhile the kick still plays out at their last position; only the damage is skipped.
		local gap = attacker.Root.Position - ent.Root.Position
		local launched = false
		if gap.Magnitude <= KICK_REACH then
			local dir = Vector3.new(gap.X, 0, gap.Z)
			dir = if dir.Magnitude > 1e-3 then dir.Unit else face
			if attacker.Alive then
				local kick = CombatService.ApplyHit(ent, attacker, {
					Base = hits[1],
					Bonus = bonus,
					Direction = dir,
					Kind = id .. "_kick",
					GuardBreak = true,
					Ragdoll = LAUNCH_RAGDOLL,
					Velocity = dir * 3 + Vector3.new(0, LAUNCH_SPEED, 0),
					PushTime = 0.25,
					Strength = 1.5,
				})
				launched = kick.Hit and attacker.Alive and attacker.State == "Ragdolled"
			end
			fx("Ability", ent.Model, id, "Kick", 1, attacker.Root.Position)
		end
		if launched then
			local function stopped(): boolean
				if alive() then
					return false
				end
				cleanup()
				fx("Ability", ent.Model, id, "End")
				return true
			end
			ent.StateUntil = CombatService.Now() + 2.5 -- the finisher outlasts the cast's safety cap
			task.wait(LEAP_DELAY)
			if stopped() then
				return
			end
			clearHop()
			local root = ent.Root
			local from = root.Position
			local toward =
				Vector3.new(attacker.Root.Position.X - from.X, 0, attacker.Root.Position.Z - from.Z)
			local dir = if toward.Magnitude > 1e-3 then toward.Unit else face
			-- moves the anchored caster along a path for `seconds`; false if interrupted
			local function glide(seconds: number, at: (u: number) -> Vector3): boolean
				local t = os.clock()
				while true do
					task.wait()
					if stopped() then
						return false
					end
					local u = math.clamp((os.clock() - t) / seconds, 0, 1)
					local pos = at(u)
					root.CFrame = CFrame.lookAt(pos, pos + dir)
					if u >= 1 then
						return true
					end
				end
			end
			root.Anchored = true
			fx("Ability", ent.Model, id, "Leap", 1, from)
			if
				not glide(LEAP_TIME, function(u)
					local over = attacker.Root.Position - dir * 2.4 + Vector3.new(0, 3.2, 0)
					return from:Lerp(over, 1 - (1 - u) * (1 - u))
				end)
			then
				return
			end
			fx("Ability", ent.Model, id, "Drop")
			task.wait(SPIKE_IMPACT)
			if stopped() then
				return
			end
			if
				attacker.Alive
				and (attacker.Root.Position - root.Position).Magnitude <= KICK_REACH
			then
				CombatService.ApplyHit(ent, attacker, {
					Base = hits[2],
					Bonus = bonus,
					Direction = dir,
					Kind = id .. "_drop",
					GuardBreak = true,
					Strength = 2,
					Ragdoll = KNOCKDOWN,
					Velocity = Vector3.new(0, -90, 0),
					Slam = true,
					Crater = true,
				})
				local at = attacker.Root.Position
				local under = CombatService.FloorUnder(attacker) or (at.Y - 3)
				fx("Ability", ent.Model, id, "Slam", 1, Vector3.new(at.X, under, at.Z)) -- the point on the floor
			end
			local floor = CombatService.FloorUnder(ent)
			local top = root.Position
			local ground = if floor
				then Vector3.new(top.X, floor + hum.HipHeight + root.Size.Y / 2, top.Z)
				else top
			if not glide(DROP_TIME, function(u)
				return top:Lerp(ground, u * u)
			end) then
				return
			end
			root.Anchored = false
			root.AssemblyLinearVelocity = Vector3.zero
			fx("Ability", ent.Model, id, "Land", 1, root.Position - Vector3.new(0, 3, 0))
			finish(0.45)
			return
		end

		-- land (never hangs: capped), stop dead, then play the rest of the clip
		local air0 = os.clock()
		task.wait(0.3)
		while
			alive()
			and os.clock() - air0 < 1.0
			and hum:GetState() == Enum.HumanoidStateType.Freefall
		do
			task.wait()
		end
		if not alive() then
			cleanup()
			fx("Ability", ent.Model, id, "End")
			return
		end
		clearHop()
		ent.Root.AssemblyLinearVelocity = Vector3.zero
		fx("Ability", ent.Model, id, "Land", 1, ent.Root.Position - Vector3.new(0, 3, 0))
		finish(math.max(0, CLIP_LENGTH - (os.clock() - tCounter)))
	end)
end
