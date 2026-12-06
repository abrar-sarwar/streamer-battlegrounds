--!strict
-- SPEED BLITZ (key 1): crouch wind-up -> explosive dash -> on contact: opening hit, two rapid punches,
-- spinning kick finisher. Damage budget comes from streamers/ishow_speed (4 + 3 + 3 + 6 = 16).
-- Misses play the full dash and then a long, punishable recovery. Blocked openers end the combo.
local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.28
local DASH_SPEED = 105
local DASH_MAX = 0.3 -- ~31 studs; physics collision stops it at walls (no teleporting)
local PUNCH_GAP = 0.13
local KICK_DELAY = 0.2
local MISS_RECOVERY = 0.7
local BLOCKED_RECOVERY = 0.5
local CONTACT_DISTANCE = 4.8 -- brake when the target is this close (flat distance between roots)
local FOLLOWUP_RANGE = 9 -- victim must stay this close for the combo to continue

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 3) -- safety cap; cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	CombatService.TakeControl(ent) -- server simulates the dash so contact checks use real positions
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

		-- Detect a target from far out, then keep dashing only until we are in punching range, so the
		-- dash never bulldozes (and shoves out of range) the person we are trying to combo.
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
		CombatService.Push(ent, Vector3.zero, 0.08, false) -- stop where we are
		if not reached then
			victim = nil -- never got into range: counts as a miss
		end

		if not victim then
			finish(MISS_RECOVERY) -- whiff: no combo, long recovery
			return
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
			return CombatService.ApplyHit(ent, victim :: CombatService.Entity, spec)
		end

		-- opening contact (the only hit that can be blocked and stop the whole move)
		local opener = dealt(hits[1], { Tag = "open", Hitstun = 1.0, Brake = true })
		if opener.Blocked or not opener.Hit or opener.Applied <= 0 then
			finish(BLOCKED_RECOVERY)
			return
		end

		local function canContinue(): boolean
			local v = victim :: CombatService.Entity
			return alive()
				and v.Alive
				and (v.Root.Position - ent.Root.Position).Magnitude <= FOLLOWUP_RANGE
		end

		for i = 2, 3 do
			task.wait(PUNCH_GAP)
			if not canContinue() then
				finish(0.2)
				return
			end
			fx("Ability", ent.Model, id, "Punch", i)
			dealt(hits[i], { Tag = "punch" .. i, Hitstun = 0.5, Brake = true, Strength = 0.6 })
		end

		task.wait(KICK_DELAY)
		if not canContinue() then
			finish(0.2)
			return
		end
		fx("Ability", ent.Model, id, "Kick")
		task.wait(0.08) -- kick contact point inside the spin
		if canContinue() then
			dealt(hits[4], {
				Tag = "kick",
				Ragdoll = 1.3,
				Velocity = look * 55 + Vector3.new(0, 16, 0),
				PushTime = 0.3,
				Strength = 1.4,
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
		finish(0.35)
	end)
end
