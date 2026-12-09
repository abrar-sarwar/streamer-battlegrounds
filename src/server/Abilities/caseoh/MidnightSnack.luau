--!strict
-- MIDNIGHT SNACK (awakened slot 4): a cinematic grab with a cartoon finisher (bloodless: the victim is "swallowed"
-- out of sight and either spat out or defeated). Needs a REAL server hitbox connection during the lunge; a miss
-- leaves a punishable recovery. On a connect the victim is Grabbed (cannot act, cannot be double-grabbed), is lifted
-- to the mouth, swallowed (client hides them locally, the server never anchors anyone), then takes Damage (60 base,
-- Uncounterable, one Bonus snapshot: 60 * 1.35 = 81 < 100, so a full-health target is never one-shot). A survivor is
-- spat out forward and ragdolled; a kill flows through the normal death path. CaseOh heals Snack.Heal when the
-- eat actually removed health. Any death/disconnect/interruption on either side aborts, restoring control, state,
-- collision and visibility (the victim is released next to the caster, never inside).
--
-- Fx events (CombatService.Fx("Ability", model, "midnight_snack", stage, 1, a, b)):
--   Windup                    intimidating stance
--   Lunge                     forward lunge (clip SnackLunge)
--   Miss                      failed grab (clip SnackMiss), recovery follows
--   Grab    a=victimModel     connected: hold clip, attacker/victim camera sequence starts (victim and caster only)
--   Lift                      victim hoisted overhead (client struggle, camera dolly)
--   Eat     a=victimModel     mouth opens cartoonishly (clip SnackEat)
--   Swallow a=victimModel     victim hidden locally on every client, gulp, belly bulge
--   Spit    a=victimModel     survivor reappears (client restores visibility/collision), clip SnackSpit
--   Finish  a=victimModel     kill: burp gesture (victim restored at End)
--   End                       everything restored (fired exactly once per cast)
local CombatService = require("../../Combat/CombatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config)

local BLOCKED = { Dead = true, Grabbed = true, Awakening = true, Cinematic = true }

local function eligible(target: CombatService.Entity): boolean
	return target.Alive
		and not BLOCKED[target.State]
		and CombatService.Now() >= target.InvulnUntil
		and target.Root.Parent ~= nil
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local C = Config.CaseOh.Snack
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx
	local hum = ent.Humanoid
	local victim: CombatService.Entity? = nil
	local savedCollide: { [BasePart]: boolean } = {}
	local finished = false
	local ended = false

	local function alive(): boolean
		if ent.Alive and ent.Seq == seq and ent.State == "Casting" and ent.Root.Parent ~= nil then
			ent.StateUntil = CombatService.Now() + 2 -- the sequence outlives the 4 s state cap
			return true
		end
		return false
	end
	local function victimOk(): boolean
		local v = victim
		if v and v.Alive and v.State == "Grabbed" and v.Root.Parent ~= nil and v.Model.Parent then
			v.StateUntil = CombatService.Now() + 2
			return true
		end
		return false
	end
	local function ok(): boolean
		return alive() and victimOk()
	end

	local function restoreCollide()
		for part, was in savedCollide do
			if part.Parent then
				part.CanCollide = was
			end
		end
		table.clear(savedCollide)
	end

	-- puts a released victim next to the caster at floor height (never inside him)
	local function placeBeside(v: CombatService.Entity)
		if not v.Alive or not v.Root.Parent then
			return
		end
		local root = ent.Root
		local look = CombatService.FlatLook(root)
		local floorY = CombatService.FloorUnder(ent)
		local y = if floorY
			then floorY + v.Humanoid.HipHeight + v.Root.Size.Y / 2
			else root.Position.Y
		local pos = root.Position + look * 5
		v.Root.CFrame = CFrame.lookAt(
			Vector3.new(pos.X, y, pos.Z),
			Vector3.new(root.Position.X, y, root.Position.Z)
		)
		v.Root.AssemblyLinearVelocity = Vector3.zero
		v.Root.AssemblyAngularVelocity = Vector3.zero
	end

	local function cleanup(aborted: boolean)
		if finished then
			return
		end
		finished = true
		local v = victim
		if v then
			restoreCollide()
			if v.Alive and v.State == "Grabbed" then
				if aborted then
					placeBeside(v)
				end
				CombatService.SetState(v, "Idle")
			end
			CombatService.ReleaseControl(v)
		end
		CombatService.ReleaseControl(ent)
		if ent.Alive and ent.Root.Parent and ent.State ~= "Ragdolled" then
			ent.Root.AssemblyLinearVelocity = Vector3.zero
		end
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		if not ended then
			ended = true
			fx("Ability", ent.Model, id, "End")
		end
	end

	-- waits `duration`, running step(u) every frame; false when interrupted
	local function run(duration: number, check: () -> boolean, step: ((u: number) -> ())?): boolean
		local t0 = os.clock()
		while true do
			local el = os.clock() - t0
			if el >= duration then
				if step then
					step(1)
				end
				return check()
			end
			if not check() then
				return false
			end
			if step then
				step(el / duration)
			end
			task.wait()
		end
	end

	CombatService.TakeControl(ent)
	hum.WalkSpeed = 0

	task.spawn(function()
		local success, err = xpcall(function()
			-- ── phase 1: stance, lunge, grab attempt ──────────────────────────
			fx("Ability", ent.Model, id, "Windup")
			if not run(C.Windup, alive) then
				return
			end
			local look = CombatService.FlatLook(ent.Root)
			fx("Ability", ent.Model, id, "Lunge")
			CombatService.Push(ent, look * C.LungeSpeed, C.LungeTime, true)
			local size = Vector3.new(C.GrabSize[1], C.GrabSize[2], C.GrabReach + 1)
			local function probe(): CombatService.Entity?
				local best: CombatService.Entity? = nil
				local bestD = math.huge
				for _, e in
					CombatService.QueryBox(ent, (C.GrabReach + 1) / 2, size, nil, C.GrabReach + 3)
				do
					if eligible(e) then
						local d = (e.Root.Position - ent.Root.Position).Magnitude
						if d < bestD then
							best, bestD = e, d
						end
					end
				end
				return best
			end
			local target: CombatService.Entity? = nil
			local lungeStart = os.clock()
			while os.clock() - lungeStart < C.LungeTime do
				task.wait(1 / 30)
				if not alive() then
					return
				end
				target = probe()
				if target then
					break
				end
			end
			if not target then
				target = probe()
			end
			if target then
				-- stop the lunge in place
				CombatService.Push(ent, Vector3.zero, 0.05, true)
			end
			if not target or not eligible(target) then
				fx("Ability", ent.Model, id, "Miss")
				run(C.MissRecovery, alive)
				return
			end

			-- ── phase 2: grab and lift ────────────────────────────────────────
			local v: CombatService.Entity = target
			victim = v
			CombatService.SetState(v, "Grabbed", 3)
			CombatService.TakeControl(v)
			for _, d in v.Model:GetDescendants() do
				if d:IsA("BasePart") and d.CanCollide then
					savedCollide[d] = true
					d.CanCollide = false
				end
			end
			fx("Ability", ent.Model, id, "Grab", 1, v.Model)

			local root = ent.Root
			local head = ent.Model:FindFirstChild("Head")
			local headLocal = if head and head:IsA("BasePart")
				then root.CFrame:PointToObjectSpace(head.Position)
				else Vector3.new(0, 1.5, 0)
			local mouthLocal = headLocal + Vector3.new(0, -0.35, -0.9)
			local startLocal = root.CFrame:PointToObjectSpace(v.Root.Position)
			local holdLow = Vector3.new(0, 0.6, -2.6)
			local holdHigh = mouthLocal + Vector3.new(0, 3.4, -0.5)

			local function place(localPos: Vector3, wobble: number)
				local cf = root.CFrame
				local w = os.clock()
				local jitter = Vector3.new(math.sin(w * 31), 0, math.cos(w * 27)) * 0.12 * wobble
				local face = CFrame.lookAt(Vector3.zero, -cf.LookVector)
				v.Root.CFrame = (face + cf:PointToWorldSpace(localPos + jitter))
					* CFrame.Angles(0, 0, math.sin(w * 26) * 0.35 * wobble)
				v.Root.AssemblyLinearVelocity = Vector3.zero
				v.Root.AssemblyAngularVelocity = Vector3.zero
			end

			fx("Ability", ent.Model, id, "Lift")
			if
				not run(C.LiftTime, ok, function(u: number)
					local p: Vector3
					if u < 0.4 then
						p = startLocal:Lerp(holdLow, u / 0.4)
					else
						p = holdLow:Lerp(holdHigh, (u - 0.4) / 0.6)
					end
					place(p, 0.4 + u)
				end)
			then
				return
			end

			-- ── phase 3: eating ───────────────────────────────────────────────
			fx("Ability", ent.Model, id, "Eat", 1, v.Model)
			local swallowed = false
			if
				not run(C.ChewTime, ok, function(u: number)
					local el = u * C.ChewTime
					if el < C.SwallowAt then
						place(holdHigh:Lerp(mouthLocal, el / C.SwallowAt), 1)
					else
						if not swallowed then
							swallowed = true
							fx("Ability", ent.Model, id, "Swallow", 1, v.Model)
						end
						place(mouthLocal, 0.1)
					end
				end)
			then
				return
			end
			if not swallowed then
				fx("Ability", ent.Model, id, "Swallow", 1, v.Model)
			end

			-- ── phase 4: outcome ──────────────────────────────────────────────
			-- the victim leaves the mouth area first so the knockback starts in front of CaseOh
			restoreCollide()
			local dir = CombatService.FlatLook(root)
			local floorY = CombatService.FloorUnder(ent)
			local spitY = if floorY
				then floorY + v.Humanoid.HipHeight + v.Root.Size.Y / 2 + 0.5
				else root.Position.Y
			local spitPos = root.Position + dir * 3.8
			v.Root.CFrame = CFrame.lookAt(
				Vector3.new(spitPos.X, spitY, spitPos.Z),
				Vector3.new(spitPos.X, spitY, spitPos.Z) + dir
			)
			v.Root.AssemblyLinearVelocity = Vector3.zero
			local result = CombatService.ApplyHit(ent, v, {
				Base = hits[1],
				Bonus = bonus,
				Direction = dir,
				Kind = id,
				Uncounterable = true,
				Strength = 2,
				Ragdoll = C.SpitRagdoll,
				Velocity = dir * C.SpitSpeed + Vector3.new(0, 14, 0),
				PushTime = 0.35,
			})
			if result.Applied > 0 and ent.Alive then
				CombatService.Heal(ent, C.Heal)
			end
			if result.Killed or not v.Alive then
				fx("Ability", ent.Model, id, "Finish", 1, v.Model)
				run(C.FinishTime, alive)
			else
				if v.State == "Grabbed" then
					-- a hit that was fully absorbed leaves no reaction: still spit the victim out
					CombatService.SetState(v, "Ragdolled", C.SpitRagdoll)
					CombatService.Push(v, dir * C.SpitSpeed + Vector3.new(0, 14, 0), 0.35, false)
				end
				fx("Ability", ent.Model, id, "Spit", 1, v.Model)
				run(C.SpitRecovery, alive)
			end
		end, debug.traceback)
		if not success then
			warn("[midnight_snack] " .. tostring(err))
		end
		cleanup(true)
	end)
end
