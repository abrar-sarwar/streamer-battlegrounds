--!strict
-- BEYOND THE LIMIT (key 4, Awakened): the ultimate finisher, three stages, damage from ability.Hits {10,25,45}.
--  1. SLINGSHOT GRAB (Hits[1]): a rubber arm shoots at the target; the only blockable gate. Blocked or missed
--     => the move ends in recovery. On a hit the caster is yanked in (server-simulated push, collision-safe).
--  2. DRUM GATLING (Hits[2]): 12 equal sub-hits (last takes the remainder) over ~1.5s; each re-applies short
--     hitstun so the victim stays locked in, the last one holds them through the next stage's coil.
--  3. COLOSSAL UPPERCUT (Hits[3]): coil, giant fist, sky launch (~70 studs) + 1.8s ragdoll, arena-wide impact.
-- Everything is cancelable via ent.Seq / state checks. Caster armor skipped on purpose (documented gap).
local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.36 -- BtlSling: coil + throw (impact marker at 0.38)
local GRAB_RANGE = 40 -- max studs the rubber arm reaches
local CONTACT_DISTANCE = 4.6
local YANK_SPEED = 130
local YANK_MAX = 0.34
local FOLLOWUP_RANGE = 11
local GATLING_HITS = 12
local GATLING_GAP = 0.125 -- 12 * 0.125 = 1.5s
local COIL = 0.62 -- BtlColossal: gather + coil until the launch frame
local CONTACT = 0.08
local MISS_RECOVERY = 1.0
local BLOCKED_RECOVERY = 0.6
local END_RECOVERY = 0.8
local LAUNCH_HEIGHT_VELOCITY = 120 -- v*0.3s + v^2/2g ~ 36 + 37 = ~72 studs
local ARENA_RADIUS = 250

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 8) -- safety cap; cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	CombatService.TakeControl(ent)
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

		local look = CombatService.FlatLook(ent.Root)
		local victim: CombatService.Entity? = CombatService.QueryBox(
			ent,
			GRAB_RANGE / 2 + 2,
			Vector3.new(9, 8, GRAB_RANGE),
			nil,
			GRAB_RANGE
		)[1]
		if not victim then
			fx("Ability", ent.Model, id, "Whiff")
			finish(MISS_RECOVERY)
			return
		end
		local target: CombatService.Entity = victim
		-- Last known victim position, frozen once they die: the finisher plays out anchored on it
		-- (only the CASTER dying/being interrupted ends the move).
		local lastPos = target.Root.Position
		local function tp(): Vector3
			if target.Alive and target.Root.Parent then
				lastPos = target.Root.Position
			end
			return lastPos
		end

		local function dealt(base: number, extra: { [string]: any }): CombatService.HitResult
			local spec: any = {
				Base = base,
				Bonus = bonus,
				Direction = look,
				Kind = id .. "_" .. (extra.Tag or "hit"),
				Strength = extra.Strength or 0.7,
				Hitstun = extra.Hitstun,
				Ragdoll = extra.Ragdoll,
				Velocity = extra.Velocity,
				PushTime = extra.PushTime,
				Brake = extra.Brake,
			}
			if not target.Alive then
				-- victim already dead: no damage (never hit a corpse) but the stage still plays out
				return {
					Hit = true,
					Blocked = false,
					Applied = 0,
					Killed = false,
					GuardBroken = false,
				}
			end
			return CombatService.ApplyHit(ent, target, spec)
		end
		-- A dead victim never cancels the move; a living one that was knocked out of reach still does.
		local function canContinue(): boolean
			return alive()
				and (not target.Alive or (tp() - ent.Root.Position).Magnitude <= FOLLOWUP_RANGE)
		end

		-- STAGE 1: slingshot grab (blockable gate)
		fx("Ability", ent.Model, id, "Grab", 0, target.Model, lastPos)
		local opener = dealt(hits[1], { Tag = "grab", Hitstun = 1.3, Brake = true, Strength = 1 })
		if opener.Blocked or (target.Alive and (not opener.Hit or opener.Applied <= 0)) then -- killed = play on
			fx("Ability", ent.Model, id, "Blocked")
			finish(BLOCKED_RECOVERY)
			return
		end
		-- yank the caster in; stop at contact distance (physics collision still applies, no teleport)
		local gap = tp() - ent.Root.Position
		local flat = Vector3.new(gap.X, 0, gap.Z)
		if flat.Magnitude > CONTACT_DISTANCE then
			local travel = flat.Magnitude - CONTACT_DISTANCE
			local dur = math.min(travel / YANK_SPEED, YANK_MAX)
			CombatService.Push(ent, flat.Unit * YANK_SPEED, dur, true)
			fx("Ability", ent.Model, id, "Yank", 0, target.Model, lastPos)
			local t0 = os.clock()
			while os.clock() - t0 < dur + 0.08 do
				task.wait()
				if not alive() then -- dead victim: keep yanking toward the last known spot
					fx("Ability", ent.Model, id, "End")
					return
				end
			end
		end
		if not canContinue() then
			finish(0.3)
			return
		end

		-- STAGE 2: drum gatling, 12 equal sub-hits, remainder on the last
		fx("Ability", ent.Model, id, "Barrage", GATLING_HITS, target.Model, tp())
		local each = math.floor(hits[2] / GATLING_HITS)
		local spent = 0
		for i = 1, GATLING_HITS do
			task.wait(GATLING_GAP)
			if not canContinue() then
				fx("Ability", ent.Model, id, "BarrageEnd")
				finish(0.3)
				return
			end
			local base = if i == GATLING_HITS then hits[2] - spent else each
			spent += base
			local last = i == GATLING_HITS
			dealt(base, {
				Tag = "gatling",
				Hitstun = if last then 1.0 else 0.4,
				Brake = true,
				Strength = if i % 4 == 0 then 1.0 else 0.4,
				Velocity = look * 3,
				PushTime = 0.05,
			})
			fx("Ability", ent.Model, id, "Punch", i, target.Model, tp())
		end
		fx("Ability", ent.Model, id, "BarrageEnd")

		-- STAGE 3: colossal uppercut
		if not canContinue() then
			finish(0.3)
			return
		end
		fx("Ability", ent.Model, id, "Colossal")
		task.wait(COIL)
		if not canContinue() then
			finish(0.3)
			return
		end
		CombatService.Push(ent, Vector3.new(0, 38, 0), 0.2, false) -- the leap that carries the fist
		task.wait(CONTACT)
		if canContinue() then
			local pos = tp() -- snapshot before the hit (a kill freezes it here)
			dealt(hits[3], {
				Tag = "colossal",
				Ragdoll = 1.8,
				Velocity = look * 6 + Vector3.new(0, LAUNCH_HEIGHT_VELOCITY, 0),
				PushTime = 0.3,
				Strength = 2,
			})
			fx("Ability", ent.Model, id, "Impact", 0, pos)
			fx("Ability", ent.Model, id, "ArenaImpact", ARENA_RADIUS, pos)
			if CombatService.OnBoxImpact then
				CombatService.OnBoxImpact(
					ent.Root.CFrame * CFrame.new(0, 0, -3),
					Vector3.new(10, 10, 10),
					look,
					1
				)
			end
		end
		finish(END_RECOVERY)
	end)
end
