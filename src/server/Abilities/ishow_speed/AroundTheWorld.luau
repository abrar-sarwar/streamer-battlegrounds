--!strict
-- AROUND THE WORLD (Awakened key 1): rubbery looping dash that orbits the target (<= 35 studs away),
-- opening hit, stretched slam, launching finisher. Damage budget from streamers/ishow_speed (4 + 16 + 8).
-- Misses whiff a short dash and eat a long recovery. A blocked opener ends the combo.
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.3
local DETECT_RANGE = 35
local ORBIT_TIME = 0.5
local ORBIT_SWEEP = math.rad(200) -- how far around the target we circle
local ORBIT_MAX_SPEED = 120
local END_DISTANCE = 5 -- where the orbit lands relative to the target
local SLAM_DELAY = 0.4
local LAUNCH_DELAY = 0.45
local MISS_DASH = 0.25
local MISS_RECOVERY = 1.0
local BLOCKED_RECOVERY = 0.6
local FOLLOWUP_RANGE = 10

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 5) -- safety cap; cleared explicitly below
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

		local victim: CombatService.Entity? = nil
		local best = math.huge
		for _, e in
			CombatService.QueryBox(
				ent,
				DETECT_RANGE / 2,
				Vector3.new(DETECT_RANGE, 8, DETECT_RANGE),
				nil,
				DETECT_RANGE
			)
		do
			local d = (e.Root.Position - ent.Root.Position).Magnitude
			if d < best then
				best = d
				victim = e
			end
		end

		if not victim then
			local look = CombatService.FlatLook(ent.Root)
			CombatService.Push(ent, look * 70, MISS_DASH, true)
			fx("Ability", ent.Model, id, "Whiff")
			finish(MISS_DASH + MISS_RECOVERY)
			return
		end
		local target: CombatService.Entity = victim

		-- orbit: the radius shrinks from the current distance to END_DISTANCE while we sweep around
		local center = target.Root.Position
		local startOffset = ent.Root.Position - center
		local a0 = math.atan2(startOffset.Z, startOffset.X)
		local r0 = math.max(Vector3.new(startOffset.X, 0, startOffset.Z).Magnitude, END_DISTANCE)
		local dir = if math.random() < 0.5 then 1 else -1
		local y = ent.Root.Position.Y
		local rayParams = RaycastParams.new()
		rayParams.FilterDescendantsInstances = { ent.Model, target.Model }
		rayParams.FilterType = Enum.RaycastFilterType.Exclude

		CombatService.Push(ent, Vector3.zero, ORBIT_TIME + 0.2, false)
		fx("Ability", ent.Model, id, "Orbit")
		local t0 = os.clock()
		while true do
			local dt = task.wait()
			local frac = (os.clock() - t0) / ORBIT_TIME
			if not alive() or not target.Alive then
				CombatService.Push(ent, Vector3.zero, 0.05, false)
				fx("Ability", ent.Model, id, "End")
				return
			end
			frac = math.min(frac, 1)
			center = target.Root.Position
			local ang = a0 + dir * ORBIT_SWEEP * frac
			local r = r0 + (END_DISTANCE - r0) * frac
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
			if frac >= 1 or blocked then
				break
			end
		end
		CombatService.Push(ent, Vector3.zero, 0.08, false)

		local gap = target.Root.Position - ent.Root.Position
		local flatGap = Vector3.new(gap.X, 0, gap.Z)
		if flatGap.Magnitude > END_DISTANCE + 4 then
			finish(MISS_RECOVERY) -- never got into reach (blocked path): whiff
			return
		end
		local look = if flatGap.Magnitude > 0.1
			then flatGap.Unit
			else CombatService.FlatLook(ent.Root)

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
			return CombatService.ApplyHit(ent, target, spec)
		end
		local function canContinue(): boolean
			return alive()
				and target.Alive
				and (target.Root.Position - ent.Root.Position).Magnitude <= FOLLOWUP_RANGE
		end

		fx("Ability", ent.Model, id, "Strike", 1)
		local opener = dealt(hits[1], { Tag = "open", Hitstun = 1.2, Brake = true })
		if opener.Blocked or not opener.Hit or opener.Applied <= 0 then
			finish(BLOCKED_RECOVERY)
			return
		end

		task.wait(SLAM_DELAY)
		if not canContinue() then
			finish(0.3)
			return
		end
		fx("Ability", ent.Model, id, "Slam", 2)
		task.wait(0.12) -- rubber arm reaches the target
		if not canContinue() then
			finish(0.3)
			return
		end
		dealt(hits[2], {
			Tag = "slam",
			Hitstun = 0.9,
			Velocity = look * 6 + Vector3.new(0, -35, 0),
			PushTime = 0.2,
			Brake = true,
			Strength = 1.2,
		})
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				target.Root.CFrame * CFrame.new(0, -1, 0),
				Vector3.new(7, 4, 7),
				look,
				0.8
			)
		end

		task.wait(LAUNCH_DELAY)
		if not canContinue() then
			finish(0.3)
			return
		end
		fx("Ability", ent.Model, id, "Launch", 3)
		task.wait(0.12)
		if canContinue() then
			dealt(hits[3], {
				Tag = "launch",
				Ragdoll = 1.2,
				Velocity = look * 40 + Vector3.new(0, 55, 0),
				PushTime = 0.3,
				Strength = 1.5,
			})
			if CombatService.OnBoxImpact then
				CombatService.OnBoxImpact(
					ent.Root.CFrame * CFrame.new(0, 0, -3),
					Vector3.new(7, 6, 7),
					look,
					1
				)
			end
		end
		finish(0.5)
	end)
end
