--!strict
-- BACKFLIP BREAKER (key 4): a counter. The caster coils for WINDOW seconds. If an eligible melee hit lands
-- on them in that window it is negated (0 damage, no hitstun), the attacker is staggered, and the caster
-- backflips away with a guard-breaking kick (20 damage, ragdoll). If nothing triggers, the move fails and
-- the caster is left in a long, punishable recovery.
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
local KICK_DELAY = 0.2 -- trigger -> foot connects (matches BackflipKick "Impact")
local KICK_REACH = 13
local FINISH_RECOVERY = 0.65 -- after the kick connects (BackflipKick clip is 0.85 s long)
local RAGDOLL = 1.0
local KNOCKBACK = 26
local HOP_BACK = 15 -- backwards speed
local HOP_UP = 17
local HOP_TIME = 0.3
local STAGGER = 0.45 -- the countered attacker is staggered until the kick connects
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

	local function disarm()
		armed = false
		CombatService.SetCounter(ent, nil)
	end
	local function finish(extra: number)
		disarm()
		if extra > 0 then
			task.wait(extra)
		end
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
		ent.InvulnUntil = math.max(ent.InvulnUntil, CombatService.Now() + KICK_DELAY + 0.25)
		if attacker.Alive and attacker.State ~= "Ragdolled" then
			CombatService.SetState(attacker, "Stunned", STAGGER)
		end
		if CombatService.AddUlt then
			CombatService.AddUlt(ent, Config.Ultimate.Counter)
		end

		-- collision-safe hop: never move further than the free space behind/above us
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local excl: { Instance } = {}
		for model in CombatService.All() do
			table.insert(excl, model)
		end
		params.FilterDescendantsInstances = excl
		local origin = ent.Root.Position
		local back = -face
		local backCast =
			Workspace:Raycast(origin, back * (HOP_BACK * HOP_TIME + SAFE_MARGIN), params)
		local backSpeed = HOP_BACK
		if backCast then
			backSpeed = math.max(0, (backCast.Distance - SAFE_MARGIN) / HOP_TIME)
		end
		local upCast = Workspace:Raycast(origin, Vector3.new(0, HOP_UP * HOP_TIME + 3.5, 0), params)
		local upSpeed = HOP_UP
		if upCast then
			upSpeed = math.max(0, (upCast.Distance - 3.5) / HOP_TIME)
		end
		CombatService.Push(ent, back * backSpeed + Vector3.new(0, upSpeed, 0), HOP_TIME, false)
		fx("Ability", ent.Model, id, "Counter", 1, attacker.Model, face)

		task.wait(KICK_DELAY)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end

		-- downward kick; guard-breaking so a blocking attacker cannot stop it. No-counter kind prevents recursion.
		-- If the attacker died meanwhile the kick still plays out at their last position; only the damage is skipped.
		local gap = attacker.Root.Position - ent.Root.Position
		if gap.Magnitude <= KICK_REACH then
			local dir = Vector3.new(gap.X, 0, gap.Z)
			dir = if dir.Magnitude > 1e-3 then dir.Unit else face
			if attacker.Alive then
				CombatService.ApplyHit(ent, attacker, {
					Base = hits[1],
					Bonus = bonus,
					Direction = dir,
					Kind = id .. "_kick",
					GuardBreak = true,
					Ragdoll = RAGDOLL,
					Velocity = dir * KNOCKBACK + Vector3.new(0, -6, 0),
					PushTime = 0.3,
					Strength = 1.5,
				})
			end
			fx("Ability", ent.Model, id, "Kick", 1, attacker.Root.Position)
		end
		finish(FINISH_RECOVERY)
	end)
end
