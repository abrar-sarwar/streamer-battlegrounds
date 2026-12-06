--!strict
-- AROUND THE WORLD (Awakened key 1): 3-stage rubber combo on one target acquired within 35 studs.
--   1 lasso orbit   - circles the target, stretched arms wrap them; opener (Hits[1], blockable gate)
--   2 rocket slam   - arm grabs, slingshot in, overhead slam into the ground (Hits[2])
--   3 gale launch   - spinning windmill launches them with a ragdoll (Hits[3]) + arena-wide impact
-- Round-1 bug (finisher sometimes missing, 20 of 28 dealt): the combo was gated on a 10 stud distance check and
-- relied on hitstun alone, so any counter-strike on the caster (counter dummies, a third party) or drift after the
-- slam knock-down cancelled the finisher. Fixes: caster has super-armor (InvulnUntil) from the moment the opener is
-- committed, the caster is regrouped (bounded, raycast-checked snap) next to the victim before every stage instead
-- of cancelling on distance, and hitstun is longer than every gap in the combo.
-- Whiff / blocked opener = long punishable recovery.
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.4
local DETECT_RANGE = 35
local ORBIT_TIME = 0.75
local ORBIT_SWEEP = math.rad(260) -- how far around the target we circle
local ORBIT_MAX_SPEED = 130
local END_DISTANCE = 5 -- where the orbit lands relative to the target
local STRIKE_TIME = 0.5 -- opener animation length before the slam stage starts
local SLAM_ARM_OUT = 0.3 -- arm shoots out and grabs
local SLAM_SLING = 0.12 -- slingshot dash
local SLAM_HIT_AT = 0.55 -- from the Slam event to the hit
local LAUNCH_GAP = 0.4 -- after the slam hit
local LAUNCH_HIT_AT = 0.7 -- spin windmill, from the Launch event to the hit
local MISS_DASH = 0.3
local MISS_RECOVERY = 1.4
local BLOCKED_RECOVERY = 0.8
local END_RECOVERY = 0.7
local OPENER_STUN = 1.7
local SLAM_STUN = 1.7
local LAUNCH_RAGDOLL = 1.4
local AREA_IMPACT_RADIUS = 120 -- client side radius; the server only sends the position

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 6) -- safety cap; cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	CombatService.TakeControl(ent)
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx
	local armorUntil = 0

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end
	local function dropArmor()
		if armorUntil > 0 and ent.InvulnUntil <= armorUntil + 0.001 then
			ent.InvulnUntil = math.min(ent.InvulnUntil, CombatService.Now())
		end
		armorUntil = 0
	end
	local function finish(extra: number)
		dropArmor()
		if extra > 0 then
			task.wait(extra)
		end
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end

	-- Target acquisition: forward box first, then the nearest combatant inside the radius (no cone, no
	-- line-of-sight requirement: the earlier box-only query silently missed a dummy standing 14 studs away).
	local function acquire(): CombatService.Entity?
		local best: CombatService.Entity? = nil
		local bestScore = math.huge
		local origin = ent.Root.Position
		local look = CombatService.FlatLook(ent.Root)
		for _, e in
			CombatService.QueryBox(
				ent,
				DETECT_RANGE / 2,
				Vector3.new(DETECT_RANGE, 14, DETECT_RANGE),
				nil,
				DETECT_RANGE
			)
		do
			local d = (e.Root.Position - origin).Magnitude
			if d < bestScore then
				bestScore = d
				best = e
			end
		end
		if best then
			return best
		end
		for _, e in CombatService.All() do
			if e ~= ent and e.Alive and e.State ~= "Dead" then
				local off = e.Root.Position - origin
				local d = off.Magnitude
				if d <= DETECT_RANGE then
					local flat = Vector3.new(off.X, 0, off.Z)
					local front = flat.Magnitude < 0.1 or flat.Unit:Dot(look) > -0.3
					local score = if front then d else d * 1.5
					if score < bestScore then
						bestScore = score
						best = e
					end
				end
			end
		end
		return best
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup")
		task.wait(WINDUP)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end

		local victim = acquire()
		if not victim then
			local look = CombatService.FlatLook(ent.Root)
			CombatService.Push(ent, look * 70, MISS_DASH, true)
			fx("Ability", ent.Model, id, "Whiff")
			finish(MISS_DASH + MISS_RECOVERY)
			return
		end
		local target: CombatService.Entity = victim
		-- Last known victim position; frozen once they die so the whole combo plays out anchored on it
		-- (only the CASTER dying/being interrupted ends the move).
		local lastPos = target.Root.Position
		local function tp(): Vector3
			if target.Alive and target.Root.Parent then
				lastPos = target.Root.Position
			end
			return lastPos
		end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local function refreshFilter()
			local list: { Instance } = {}
			for model in CombatService.All() do
				table.insert(list, model)
			end
			rayParams.FilterDescendantsInstances = list
		end
		refreshFilter()

		-- Armor for the whole committed combo (counter-strikes cannot cancel the finisher).
		armorUntil = CombatService.Now() + ORBIT_TIME + 0.5 + 6
		ent.InvulnUntil = math.max(ent.InvulnUntil, armorUntil)

		-- orbit: the radius shrinks from the current distance to END_DISTANCE while we sweep around
		local center = tp()
		local startOffset = ent.Root.Position - center
		local a0 = math.atan2(startOffset.Z, startOffset.X)
		local r0 = math.max(Vector3.new(startOffset.X, 0, startOffset.Z).Magnitude, END_DISTANCE)
		local dir = if math.random() < 0.5 then 1 else -1
		local y = ent.Root.Position.Y

		CombatService.Push(ent, Vector3.zero, ORBIT_TIME + 0.3, false)
		fx("Ability", ent.Model, id, "Orbit", ORBIT_TIME, target.Model, lastPos)
		local t0 = os.clock()
		while true do
			local dt = task.wait()
			local frac = math.min((os.clock() - t0) / ORBIT_TIME, 1)
			if not alive() then -- a dead victim no longer aborts the orbit
				CombatService.Push(ent, Vector3.zero, 0.05, false)
				dropArmor()
				fx("Ability", ent.Model, id, "End")
				return
			end
			center = tp()
			local ease = frac * frac * (3 - 2 * frac) -- smooth in/out sweep
			local ang = a0 + dir * ORBIT_SWEEP * ease
			local r = r0 + (END_DISTANCE - r0) * ease
			local want = center + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
			want = Vector3.new(want.X, y, want.Z)
			local here = ent.Root.Position
			local delta = want - Vector3.new(here.X, y, here.Z)
			local blocked = Workspace:Raycast(here, delta, rayParams) ~= nil -- never tunnel through walls
			local vel = delta / math.max(dt, 1 / 60)
			if vel.Magnitude > ORBIT_MAX_SPEED then
				vel = vel.Unit * ORBIT_MAX_SPEED
			end
			if blocked then
				vel = Vector3.zero
			end
			local mover = ent.Mover
			if mover then
				mover.VectorVelocity = vel
			end
			local flatTo = Vector3.new(center.X, here.Y, center.Z)
			if (flatTo - here).Magnitude > 0.5 then
				ent.Root.CFrame = CFrame.lookAt(here, flatTo)
			end
			if frac >= 1 then
				break
			end
		end
		CombatService.Push(ent, Vector3.zero, 0.08, false)

		-- Snap next to the victim (bounded, never through geometry) so reach never depends on drift.
		local function regroup(): boolean
			local vp = tp()
			local here = ent.Root.Position
			local flat = Vector3.new(vp.X - here.X, 0, vp.Z - here.Z)
			if flat.Magnitude <= END_DISTANCE + 2 and math.abs(vp.Y - here.Y) < 6 then
				return true
			end
			if flat.Magnitude > DETECT_RANGE + 15 then
				return false
			end
			local d = if flat.Magnitude > 0.1 then flat.Unit else CombatService.FlatLook(ent.Root)
			local dest = Vector3.new(vp.X, vp.Y, vp.Z) - d * END_DISTANCE
			local hit = Workspace:Raycast(here, dest - here, rayParams)
			if hit then
				dest = hit.Position - (dest - here).Unit * 1.5
			end
			ent.Root.CFrame = CFrame.lookAt(dest, Vector3.new(vp.X, dest.Y, vp.Z))
			ent.Root.AssemblyLinearVelocity = Vector3.zero
			return (Vector3.new(vp.X, 0, vp.Z) - Vector3.new(dest.X, 0, dest.Z)).Magnitude
				<= END_DISTANCE + 4
		end
		local function faceTarget(): Vector3
			local gap = tp() - ent.Root.Position
			local flatGap = Vector3.new(gap.X, 0, gap.Z)
			local look = if flatGap.Magnitude > 0.1
				then flatGap.Unit
				else CombatService.FlatLook(ent.Root)
			ent.Root.CFrame = CFrame.lookAt(ent.Root.Position, ent.Root.Position + look)
			return look
		end

		if not regroup() then
			finish(MISS_RECOVERY) -- never got into reach (blocked path): whiff
			return
		end
		local look = faceTarget()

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
				-- victim already dead: skip the damage (never hit a corpse) but let the stage play out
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
		local function stageOk(): boolean
			return alive() -- caster-only: a dead victim does not cancel later stages
		end

		-- STAGE 1: opener
		fx("Ability", ent.Model, id, "Strike", 1, target.Model, lastPos)
		task.wait(0.1) -- the lasso whips in
		if not stageOk() then
			finish(0.3)
			return
		end
		local opener = dealt(hits[1], { Tag = "open", Hitstun = OPENER_STUN, Brake = true })
		-- a victim killed by (or during) the opener is not a block: the combo plays on
		if opener.Blocked or (target.Alive and (not opener.Hit or opener.Applied <= 0)) then
			finish(BLOCKED_RECOVERY)
			return
		end

		-- STAGE 2: rocket slingshot slam
		task.wait(STRIKE_TIME - 0.1)
		if not stageOk() then
			finish(0.3)
			return
		end
		regroup()
		look = faceTarget()
		fx("Ability", ent.Model, id, "Slam", 2, target.Model, tp())
		task.wait(SLAM_ARM_OUT)
		if not stageOk() then
			finish(0.3)
			return
		end
		regroup()
		look = faceTarget()
		do -- slingshot in: close to 3 studs
			local gap = Vector3.new(tp().X - ent.Root.Position.X, 0, tp().Z - ent.Root.Position.Z)
			local travel = math.max(gap.Magnitude - 3, 0)
			if travel > 0.5 then
				CombatService.Push(ent, look * (travel / SLAM_SLING), SLAM_SLING, true)
			end
		end
		task.wait(SLAM_HIT_AT - SLAM_ARM_OUT)
		if not stageOk() then
			finish(0.3)
			return
		end
		regroup()
		look = faceTarget()
		dealt(hits[2], {
			Tag = "slam",
			Hitstun = SLAM_STUN,
			Velocity = look * 6 + Vector3.new(0, -40, 0),
			PushTime = 0.2,
			Brake = true,
			Strength = 1.4,
		})
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				CFrame.new(tp() + Vector3.new(0, -1, 0)),
				Vector3.new(9, 4, 9),
				look,
				0.9
			)
		end

		-- STAGE 3: spinning gale launch
		task.wait(LAUNCH_GAP)
		if not stageOk() then
			finish(0.3)
			return
		end
		regroup()
		look = faceTarget()
		fx("Ability", ent.Model, id, "Launch", 3, target.Model, tp())
		task.wait(LAUNCH_HIT_AT)
		if not stageOk() then
			finish(0.3)
			return
		end
		regroup()
		look = faceTarget()
		dealt(hits[3], {
			Tag = "launch",
			Ragdoll = LAUNCH_RAGDOLL,
			Velocity = look * 42 + Vector3.new(0, 60, 0),
			PushTime = 0.3,
			Strength = 1.8,
		})
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				ent.Root.CFrame * CFrame.new(0, 0, -3),
				Vector3.new(9, 6, 9),
				look,
				1
			)
		end
		fx("Ability", ent.Model, id, "ArenaImpact", AREA_IMPACT_RADIUS, tp())
		finish(END_RECOVERY)
	end)
end
