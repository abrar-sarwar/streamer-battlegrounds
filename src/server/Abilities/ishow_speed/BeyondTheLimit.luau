--!strict
-- BEYOND THE LIMIT (key 4, Awakened): the finisher barrage. Total 40 = 5 (gap-closing grab) + 15 (rapid jab
-- flurry, ONE damage application drawn as 6 visual jabs) + 20 (huge launching uppercut, ragdoll).
-- The grab is the only blockable gate: if it is blocked or whiffs the move ends in a long recovery.
-- Once the grab lands the rest is a guaranteed combo (victim is held in hitstun between hits), but the whole
-- move is finite (~2s) and the final hit ragdolls, so there is no stun-lock beyond the move itself.
-- No armor: skipped on purpose to keep the move simple and readable (documented gap).
local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.3
local DASH_SPEED = 105
local DASH_MAX = 0.3 -- ~31 studs, physics collision stops it at walls
local CONTACT_DISTANCE = 4.6
local FOLLOWUP_RANGE = 10
local FLURRY_START = 0.3 -- grab -> first jab
local FLURRY_JABS = 6
local JAB_GAP = 0.075
local UPPERCUT_WINDUP = 0.34 -- crouch + coil
local UPPERCUT_CONTACT = 0.1
local MISS_RECOVERY = 0.9
local BLOCKED_RECOVERY = 0.6
local END_RECOVERY = 0.75

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4) -- safety cap; cleared explicitly below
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
		CombatService.Push(ent, look * DASH_SPEED, DASH_MAX, true)
		fx("Ability", ent.Model, id, "Dash")

		local victim: CombatService.Entity? = nil
		local reached = false
		local t0 = os.clock()
		while os.clock() - t0 < DASH_MAX do
			task.wait()
			if not alive() then
				fx("Ability", ent.Model, id, "End")
				return
			end
			if not victim then
				victim = CombatService.QueryBox(ent, 7, Vector3.new(5, 6, 16), nil, 15)[1]
			end
			if victim then
				local gap = victim.Root.Position - ent.Root.Position
				if Vector3.new(gap.X, 0, gap.Z).Magnitude <= CONTACT_DISTANCE then
					reached = true
					break
				end
			end
		end
		CombatService.Push(ent, Vector3.zero, 0.08, false)
		if not reached or not victim then
			fx("Ability", ent.Model, id, "Whiff")
			finish(MISS_RECOVERY)
			return
		end
		local target: CombatService.Entity = victim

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
		-- Re-tighten spacing without teleporting: a short push toward the victim if they drifted away.
		local function closeIn()
			local gap = target.Root.Position - ent.Root.Position
			local flat = Vector3.new(gap.X, 0, gap.Z)
			if flat.Magnitude > CONTACT_DISTANCE + 0.8 then
				CombatService.Push(ent, flat.Unit * 60, 0.06, true)
			end
		end

		-- HIT 1: grab / opener (blockable gate for the whole move)
		fx("Ability", ent.Model, id, "Grab")
		local opener = dealt(hits[1], { Tag = "grab", Hitstun = 1.3, Brake = true })
		if opener.Blocked or not opener.Hit or opener.Applied <= 0 then
			fx("Ability", ent.Model, id, "Blocked")
			finish(BLOCKED_RECOVERY)
			return
		end

		-- HIT 2: flurry (six visual jabs, one damage application of 15 on the last jab)
		task.wait(FLURRY_START)
		if not canContinue() then
			finish(0.3)
			return
		end
		closeIn()
		fx("Ability", ent.Model, id, "Flurry", FLURRY_JABS)
		task.wait(JAB_GAP * (FLURRY_JABS - 1) + 0.04)
		if not canContinue() then
			finish(0.3)
			return
		end
		dealt(hits[2], { Tag = "flurry", Hitstun = 0.95, Brake = true, Strength = 1.0 })
		fx("Ability", ent.Model, id, "FlurryEnd")

		-- HIT 3: the launching uppercut slam
		task.wait(0.05)
		if not canContinue() then
			finish(0.3)
			return
		end
		closeIn()
		fx("Ability", ent.Model, id, "Uppercut")
		task.wait(UPPERCUT_WINDUP)
		if not canContinue() then
			finish(0.3)
			return
		end
		CombatService.Push(ent, Vector3.new(0, 34, 0), 0.22, false) -- the leap that carries the uppercut
		task.wait(UPPERCUT_CONTACT)
		if canContinue() then
			dealt(hits[3], {
				Tag = "uppercut",
				Ragdoll = 1.5,
				Velocity = look * 14 + Vector3.new(0, 62, 0),
				PushTime = 0.38,
				Strength = 2,
			})
			fx("Ability", ent.Model, id, "Burst", 0, target.Root.Position)
			if CombatService.OnBoxImpact then
				CombatService.OnBoxImpact(
					ent.Root.CFrame * CFrame.new(0, 0, -3),
					Vector3.new(9, 9, 9),
					look,
					1
				)
			end
		end
		finish(END_RECOVERY)
	end)
end
