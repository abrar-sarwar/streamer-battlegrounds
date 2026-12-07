--!strict
-- AVALANCHE (awakened slot 3): crouch, a huge jump toward where he faces, a telegraphed fall, a crater impact
-- (ImpactDamage, radial knockback) and then a progressively expanding debris wave (WaveDamage) that travels at
-- WaveSpeed up to WaveRadius. The wave is a ring band checked ~20 Hz, so victims are hit when it actually reaches
-- them (far players can run or jump over it: WaveHeight). Each victim is hit once by the impact and once by the wave.
-- Damage budget: caseoh.luau Hits = { ImpactDamage, WaveDamage }. Hits are Uncounterable and use ONE Bonus snapshot.
-- The caster stays hittable; any interrupting state (stun/ragdoll/death) aborts the jump cleanly. After the landing
-- the wave runs on its own thread (it stops only if the caster dies or leaves).
--
-- Fx events (CombatService.Fx("Ability", model, "avalanche", stage, 1, a, b, c)):
--   Crouch                         stance, dust gathers
--   Launch  a=landingFloorPos b=originPos c=etaSeconds    jump + ground telegraph visible to everyone
--   Apex    a=position             brief scale-of-arena emphasis (caster camera only)
--   Fall    a=landingFloorPos b=fallSeconds               descent clip + descending rumble
--   Impact  a=floorPos             crater, impact frame, wave visuals start (client derives rings from Config)
--   End                            everything cleaned up (fired once the wave and its cosmetic tail are done)
local CombatService = require("../../Combat/CombatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config)

local BLOCKED = { Dead = true, Awakening = true, Cinematic = true }

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local C = Config.CaseOh.Avalanche
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx
	local hum = ent.Humanoid

	local function alive(): boolean
		if ent.Alive and ent.Seq == seq and ent.State == "Casting" and ent.Root.Parent ~= nil then
			ent.StateUntil = CombatService.Now() + 2 -- the whole cast outlives the 4 s state cap
			return true
		end
		return false
	end

	local function exclusions(): { Instance }
		local excl: { Instance } = {}
		for model in CombatService.All() do
			table.insert(excl, model)
		end
		return excl
	end

	local landedAndWaving = false -- once true, the wave thread owns the final End
	local finished = false
	local function cleanup()
		if finished then
			return
		end
		finished = true
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
		hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
		CombatService.ReleaseControl(ent)
		if ent.Alive and ent.State ~= "Ragdolled" and ent.Root.Parent then
			local root = ent.Root
			local look = CombatService.FlatLook(root)
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
		end
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
	end

	CombatService.TakeControl(ent)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum.WalkSpeed = 0

	task.spawn(function()
		local ok, err = xpcall(function()
			-- ── phase 1: crouch ───────────────────────────────────────────────
			fx("Ability", ent.Model, id, "Crouch")
			local t0 = os.clock()
			while os.clock() - t0 < C.Crouch do
				task.wait()
				if not alive() then
					return
				end
			end

			-- ── phase 2: jump toward where he faces ───────────────────────────
			local root = ent.Root
			local origin = root.Position
			local look = CombatService.FlatLook(root)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = exclusions()

			local reach = C.TargetRange
			local wall = Workspace:Raycast(origin, look * (reach + 4), params)
			if wall then
				reach = math.clamp(wall.Distance - 4, 0, reach)
			end
			local aim = origin + look * reach
			local down = Workspace:Raycast(
				Vector3.new(aim.X, origin.Y + 8, aim.Z),
				Vector3.new(0, -400, 0),
				params
			)
			local floorY = if down then down.Position.Y else origin.Y - 3
			local restUp = hum.HipHeight + root.Size.Y / 2
			local landY = floorY + restUp
			local landFloor = Vector3.new(aim.X, floorY, aim.Z)
			local landRoot = Vector3.new(aim.X, landY, aim.Z)

			local height = C.JumpHeight
			local ceiling = Workspace:Raycast(origin, Vector3.new(0, height + 10, 0), params)
			if ceiling then
				height = math.max(14, ceiling.Distance - 8)
			end
			local rise, hang, fall = C.Rise, C.HangTime, C.Fall
			local total = rise + hang + fall

			fx("Ability", ent.Model, id, "Launch", 1, landFloor, origin, total)
			local apexSent, fallSent = false, false
			local startY = origin.Y
			local flightStart = os.clock()
			local faceCf = CFrame.lookAt(Vector3.zero, look)
			while true do
				local t = os.clock() - flightStart
				if t >= total then
					break
				end
				local u = t / total
				local h = u * u * (3 - 2 * u)
				local yOff: number
				if t < rise then
					yOff = height * math.sin((t / rise) * math.pi / 2)
				elseif t < rise + hang then
					yOff = height
					if not apexSent then
						apexSent = true
						fx("Ability", ent.Model, id, "Apex", 1, root.Position)
					end
				else
					local k = (t - rise - hang) / fall
					yOff = height * (1 - k * k)
					if not fallSent then
						fallSent = true
						fx("Ability", ent.Model, id, "Fall", 1, landFloor, fall)
					end
				end
				local base = Vector3.new(
					origin.X + (landRoot.X - origin.X) * h,
					startY + (landY - startY) * h,
					origin.Z + (landRoot.Z - origin.Z) * h
				)
				root.CFrame = faceCf + base + Vector3.new(0, yOff, 0)
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				task.wait()
				if not alive() then
					return
				end
			end

			-- ── phase 4: impact ───────────────────────────────────────────────
			root.CFrame = faceCf + landRoot
			root.AssemblyLinearVelocity = Vector3.zero
			fx("Ability", ent.Model, id, "Impact", 1, landFloor)
			for model, victim in CombatService.All() do
				if victim == ent or not model.Parent or not victim.Alive then
					continue
				end
				if BLOCKED[victim.State] then
					continue
				end
				local gap = flat(victim.Root.Position - landFloor)
				if
					gap.Magnitude > C.ImpactRadius
					or victim.Root.Position.Y - floorY > C.WaveHeight + 4
				then
					continue
				end
				local dir = if gap.Magnitude > 1e-3 then gap.Unit else look
				CombatService.ApplyHit(ent, victim, {
					Base = hits[1],
					Bonus = bonus,
					Direction = dir,
					Kind = id .. "_impact",
					Uncounterable = true,
					GuardBreak = true,
					Strength = 2,
					Ragdoll = C.ImpactRagdoll,
					Velocity = dir * C.Knockback + Vector3.new(0, 24, 0),
					PushTime = 0.3,
				})
			end

			-- ── phase 5: the wave (own thread; caster recovery runs in parallel) ──
			landedAndWaving = true
			task.spawn(function()
				local ok2, err2 = xpcall(function()
					local waveHit: { [CombatService.Entity]: boolean } = {}
					local tStart = os.clock()
					local duration = (C.WaveRadius + C.WaveWidth) / C.WaveSpeed
					while true do
						local t = os.clock() - tStart
						if t >= duration or not ent.Alive or not ent.Model.Parent then
							break
						end
						local front = C.WaveSpeed * t
						local back = front - C.WaveWidth
						for model, victim in CombatService.All() do
							if
								victim == ent
								or waveHit[victim]
								or not model.Parent
								or not victim.Alive
							then
								continue
							end
							if BLOCKED[victim.State] then
								continue
							end
							local vp = victim.Root.Position
							local gap = flat(vp - landFloor)
							local d = gap.Magnitude
							if d > front or d < back or d < 1 then
								continue
							end
							if vp.Y - floorY > C.WaveHeight then
								continue -- jumped over it
							end
							waveHit[victim] = true
							local dir = gap.Unit
							CombatService.ApplyHit(ent, victim, {
								Base = hits[2],
								Bonus = bonus,
								Direction = dir,
								Kind = id .. "_wave",
								Uncounterable = true,
								Strength = 1.2,
								Ragdoll = C.WaveRagdoll,
								Velocity = dir * C.WaveKnockback + Vector3.new(0, 16, 0),
								PushTime = 0.35,
							})
						end
						task.wait(0.05)
					end
					task.wait(C.Tail)
				end, debug.traceback)
				if not ok2 then
					warn("[avalanche wave] " .. tostring(err2))
				end
				fx("Ability", ent.Model, id, "End")
			end)

			-- caster recovery (punishable) while the wave travels
			local r0 = os.clock()
			while os.clock() - r0 < C.Recovery do
				task.wait()
				if not alive() then
					return
				end
			end
		end, debug.traceback)
		if not ok then
			warn("[avalanche] " .. tostring(err))
		end
		cleanup()
		if not landedAndWaving then
			fx("Ability", ent.Model, id, "End")
		end
	end)
end
