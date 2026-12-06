--!strict
-- REALITY BREAKER (Awakened key 2), three stages (Hits = {15, 20, 20}, read from ability.Hits):
--   1. Rubber fist: ~0.35s coil telegraph, then a fist stretches to the nearest target (aim locked at launch)
--      and keeps pushing through them. Dodgeable (target leaves the locked point). Blocked/missed ends the move.
--   2. Gatling: the caster RUNS up to the victim and unloads rapid alternating stretched punches. The stage
--      damage is split into equal sub-hits (last one takes the remainder). Light hitstun per punch.
--   3. Giant fist drops from the sky (shadow telegraph), ragdolls + launches, then the ARENA IMPACT frame.
-- Server is authoritative; the client only plays animation/FX. Creates no Instances (nothing to clean up).
local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.35
local FIST_TRAVEL = 0.15 -- fist launch to contact
local AIM_RANGE = 35
local AIM_BOX = Vector3.new(14, 8, 38)
local DODGE_RADIUS = 6 -- victim must still be within this of the locked aim point when the fist lands
local OPENER_STUN = 1.3 -- outlasts the run-up
local RUN_SPEED = 95
local RUN_MAX = 0.4
local CONTACT_DISTANCE = 4.6
local GATLING_PUNCHES = 9
local GATLING_GAP = 0.13
local PUNCH_STUN = 0.4
local GIANT_FORM = 0.3
local GIANT_FALL = 0.35
local HITSTOP = 0.12
local MISS_RECOVERY = 0.95
local BLOCKED_RECOVERY = 0.55
local FINAL_RECOVERY = 0.6

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4) -- safety cap; cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end
	local function finish(extra: number)
		if extra > 0 then
			task.wait(extra)
		end
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup")
		task.wait(WINDUP)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end

		-- STAGE 1: lock the aim on the nearest target in range, launch the fist.
		local look = CombatService.FlatLook(ent.Root)
		local victim: CombatService.Entity? = nil
		local best = math.huge
		for _, e in CombatService.QueryBox(ent, 19, AIM_BOX, nil, AIM_RANGE) do
			local d = (e.Root.Position - ent.Root.Position).Magnitude
			if d < best then
				best = d
				victim = e
			end
		end
		local lockPos: Vector3 = if victim
			then victim.Root.Position
			else ent.Root.Position + look * AIM_RANGE
		fx("Ability", ent.Model, id, "Fist", victim and victim.Model, lockPos)
		task.wait(FIST_TRAVEL)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		-- Victim died while the fist was in flight (third party): the move still plays out. Otherwise a dodge
		-- (victim left the locked point) is a whiff as before.
		if not victim then
			finish(MISS_RECOVERY)
			return
		end
		local target: CombatService.Entity = victim
		-- Last known position of the victim; frozen once they die so the finish plays out anchored on it.
		local lastPos = lockPos
		local function tp(): Vector3
			if target.Alive and target.Root.Parent then
				lastPos = target.Root.Position
			end
			return lastPos
		end
		if target.Alive and (tp() - lockPos).Magnitude > DODGE_RADIUS then
			finish(MISS_RECOVERY) -- whiff / dodged: long punishable recovery
			return
		end
		local aim = flat(tp() - ent.Root.Position)
		if target.Alive then -- dead victim: skip the damage but keep every later stage
			local opener = CombatService.ApplyHit(ent, target, {
				Base = hits[1],
				Bonus = bonus,
				Direction = aim,
				Kind = id .. "_fist",
				Hitstun = OPENER_STUN,
				Velocity = aim * 26, -- carry-through shove
				PushTime = 0.22,
				Strength = 1.2,
			})
			if opener.Blocked or (target.Alive and (not opener.Hit or opener.Applied <= 0)) then -- killed = play on
				finish(BLOCKED_RECOVERY)
				return
			end
		end
		tp()
		fx("Ability", ent.Model, id, "FistHit", target.Model, lastPos)

		-- STAGE 2: run up to the victim, then gatling.
		-- Only the CASTER dying/being interrupted ends the move; a dead victim no longer cancels it.
		local function reachable(): boolean
			return alive()
		end
		task.wait(0.12)
		tp()
		if not reachable() then
			finish(0.2)
			return
		end
		CombatService.TakeControl(ent)
		fx("Ability", ent.Model, id, "Run", target.Model)
		local t0 = os.clock()
		while os.clock() - t0 < RUN_MAX do
			local gap = tp() - ent.Root.Position
			local dir = flat(gap)
			if Vector3.new(gap.X, 0, gap.Z).Magnitude <= CONTACT_DISTANCE then
				break
			end
			CombatService.Push(ent, dir * RUN_SPEED, 0.1, false)
			task.wait()
			if not reachable() then
				CombatService.Push(ent, Vector3.zero, 0.05, true)
				finish(0.2)
				return
			end
		end
		CombatService.Push(ent, Vector3.zero, 0.08, true) -- stop at the victim
		if target.Alive and (tp() - ent.Root.Position).Magnitude > 9 then
			finish(0.4) -- could not catch up (wall / knocked away); a dead victim is anchored, so play on
			return
		end

		fx("Ability", ent.Model, id, "Gatling", target.Model, GATLING_PUNCHES)
		local per = math.floor(hits[2] / GATLING_PUNCHES * 1000) / 1000
		local dealt = 0
		for i = 1, GATLING_PUNCHES do
			if not reachable() then
				finish(0.2)
				return
			end
			local gap = tp() - ent.Root.Position
			if Vector3.new(gap.X, 0, gap.Z).Magnitude > CONTACT_DISTANCE + 1.5 then
				CombatService.Push(ent, flat(gap) * 40, 0.1, true) -- keep glued to the victim
			end
			local amount = if i == GATLING_PUNCHES then hits[2] - dealt else per
			dealt += amount
			local last = i == GATLING_PUNCHES
			if target.Alive then -- ApplyHit rejects corpses; skip it so we never hit one, visuals still play
				local r = CombatService.ApplyHit(ent, target, {
					Base = amount,
					Bonus = bonus,
					Direction = flat(gap),
					Kind = id .. "_gatling",
					Hitstun = if last then 1.0 else PUNCH_STUN, -- last one outlasts the slam telegraph
					Brake = true,
					Strength = 0.5,
				})
				if r.Blocked then
					finish(BLOCKED_RECOVERY)
					return
				end
			end
			tp()
			fx("Ability", ent.Model, id, "Punch", i, target.Model, lastPos)
			task.wait(GATLING_GAP)
		end

		-- STAGE 3: giant fist from the sky.
		if not reachable() then
			finish(0.2)
			return
		end
		CombatService.Push(ent, Vector3.zero, 0.05, true)
		local slamPos = tp()
		fx("Ability", ent.Model, id, "Giant", target.Model, slamPos)
		task.wait(GIANT_FORM + GIANT_FALL)
		if not reachable() then
			finish(0.2)
			return
		end
		local dir = flat(tp() - ent.Root.Position)
		-- Victim already dead: no damage, but the slam + arena impact still land on the last known spot.
		local landed = not target.Alive
		if target.Alive then
			local slam = CombatService.ApplyHit(ent, target, {
				Base = hits[3],
				Bonus = bonus,
				Direction = dir,
				Kind = id .. "_giant",
				GuardBreak = true,
				Ragdoll = 1.5,
				Velocity = dir * 55 + Vector3.new(0, 32, 0),
				PushTime = 0.35,
				Strength = 2,
			})
			landed = slam.Hit and not slam.Blocked
		end
		local impactPos = if target.Alive then target.Root.Position else lastPos
		if landed then
			fx("Ability", ent.Model, id, "ArenaImpact", impactPos)
			if CombatService.OnBoxImpact then
				CombatService.OnBoxImpact(CFrame.new(impactPos), Vector3.new(16, 8, 16), dir, 2)
			end
		end
		fx("Ability", ent.Model, id, "HitStop", target.Model, HITSTOP)
		task.wait(HITSTOP)
		finish(FINAL_RECOVERY)
	end)
end
