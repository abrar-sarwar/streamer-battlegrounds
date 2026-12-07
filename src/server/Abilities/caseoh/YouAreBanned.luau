--!strict
-- YOU'RE BANNED! (key 2): close-range grab and punish. A short reach is validated by a server hitbox. A miss is a
-- long, punishable recovery. On a connect the victim is Grabbed (cannot act, cannot be double-grabbed), pulled to
-- chest height, slammed, lifted, slammed again and thrown (Hits 6 + 8 + 8 = 22). The victim's root is driven by the
-- server each step (visible motion, not a teleport between poses). Every exit path (death, disconnect, interrupt,
-- error) releases the victim: Grabbed is also capped by the 4 s state limit, nothing is ever anchored.
local RunService = game:GetService("RunService")
local CombatService = require("../../Combat/CombatService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local held: { [CombatService.Entity]: boolean } = {} -- duplicate-grab guard (victims currently being held)

local BLOCKED_STATES = { Dead = true, Grabbed = true, Awakening = true, Cinematic = true }

local function grabbable(v: CombatService.Entity): boolean
	return v.Alive
		and not BLOCKED_STATES[v.State]
		and not held[v]
		and CombatService.Now() >= v.InvulnUntil
end

local function present(e: CombatService.Entity): boolean
	return e.Alive and e.Model.Parent ~= nil and e.Root.Parent ~= nil
end

-- Victim root pose relative to the caster root while held: lerped between keyed offsets so it visibly moves.
local HOLD = Vector3.new(0, 0.9, -3.1)
local FLOOR = Vector3.new(0, -1.9, -3.5) -- victim lying near the ground in front of him
local HIGH = Vector3.new(0, 2.6, -2.4)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.CaseOh.Banned
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent)
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end
	local function finish()
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup")
		task.wait(cfg.Windup)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		local size = Vector3.new(cfg.GrabSize[1], cfg.GrabSize[2], cfg.GrabSize[3])
		local victim: CombatService.Entity? = nil
		local best = math.huge
		for _, v in CombatService.QueryBox(ent, cfg.GrabReach, size, nil, 9) do
			local d = (v.Root.Position - ent.Root.Position).Magnitude
			if grabbable(v) and d < best then
				victim, best = v, d
			end
		end
		if not victim then
			fx("Ability", ent.Model, id, "Miss")
			task.wait(cfg.MissRecovery) -- punishable
			finish()
			return
		end

		local target: CombatService.Entity = victim
		held[target] = true
		CombatService.TakeControl(ent)
		CombatService.TakeControl(target)
		CombatService.SetState(target, "Grabbed", 4) -- capped: even a script error releases within 4 s
		fx("Ability", ent.Model, id, "Grab", target.Model)

		local function ok(): boolean
			return alive() and present(target) and target.State == "Grabbed"
		end
		-- Drive the victim's root along a path for `dur` seconds: from -> to offsets (caster-relative), with tilt.
		local function move(
			from: Vector3,
			to: Vector3,
			dur: number,
			tiltFrom: number,
			tiltTo: number
		): boolean
			local t0 = os.clock()
			while true do
				local u = math.clamp((os.clock() - t0) / dur, 0, 1)
				if not ok() then
					return false
				end
				local e = u * u * (3 - 2 * u)
				local off = from:Lerp(to, e)
				local base = ent.Root.CFrame
				local pos = base:PointToWorldSpace(off)
				local face =
					CFrame.lookAt(pos, Vector3.new(base.Position.X, pos.Y, base.Position.Z))
				target.Root.CFrame = face
					* CFrame.Angles(math.rad(tiltFrom + (tiltTo - tiltFrom) * e), 0, 0)
				target.Root.AssemblyLinearVelocity = Vector3.zero
				target.Root.AssemblyAngularVelocity = Vector3.zero
				if u >= 1 then
					return true
				end
				RunService.Heartbeat:Wait()
			end
		end
		local function hold(dur: number): boolean
			local t0 = os.clock()
			while os.clock() - t0 < dur do
				if not move(HOLD, HOLD, 0.0166, 0, 0) then
					return false
				end
				RunService.Heartbeat:Wait()
			end
			return true
		end
		local function strike(n: number, base: number)
			local pos = target.Root.Position
			fx("Ability", ent.Model, id, "Slam", n, pos)
			CombatService.Fx(
				"Crater",
				target.Model,
				Vector3.new(pos.X, (CombatService.FloorUnder(target) or pos.Y - 2), pos.Z),
				1
			)
			CombatService.ApplyHit(ent, target, {
				Base = base,
				Bonus = bonus,
				Direction = CombatService.FlatLook(ent.Root),
				Kind = id .. "_" .. n,
				Strength = 1.8,
				Uncounterable = true, -- the grab is already in progress
			})
		end

		local function sequence(): boolean
			-- pull closer (the victim slides from where he was caught to chest height)
			local pulled =
				move(ent.Root.CFrame:PointToObjectSpace(target.Root.Position), HOLD, cfg.Pull, 0, 0)
			if not pulled or not hold(cfg.Slam1At) then
				return false
			end
			fx("Ability", ent.Model, id, "SlamStart")
			if not move(HOLD, FLOOR, 0.26, 0, -80) then
				return false
			end
			strike(1, hits[1])
			if not target.Alive then
				return false
			end
			task.wait(cfg.Gap * 0.35)
			fx("Ability", ent.Model, id, "Lift")
			if not move(FLOOR, HIGH, cfg.Gap * 0.65, -80, -20) then
				return false
			end
			if not move(HIGH, FLOOR, 0.24, -20, -80) then
				return false
			end
			strike(2, hits[2])
			if not target.Alive then
				return false
			end
			task.wait(cfg.Gap * 0.3)
			if not move(FLOOR, HOLD, cfg.Gap * 0.4, -80, 0) then
				return false
			end
			return true
		end

		local okSeq = false
		local success, err = pcall(function()
			okSeq = sequence()
		end)
		if not success then
			warn("[youre_banned]", err)
		end

		-- throw (only if everyone is still valid), else just release
		held[target] = nil
		if okSeq and ok() then
			fx("Ability", ent.Model, id, "Throw", target.Model)
			local look = CombatService.FlatLook(ent.Root)
			CombatService.ApplyHit(ent, target, {
				Base = hits[3],
				Bonus = bonus,
				Direction = look,
				Kind = id .. "_throw",
				Strength = 2.2,
				Uncounterable = true,
				Ragdoll = cfg.ThrowRagdoll,
				Velocity = look * cfg.ThrowSpeed + Vector3.new(0, 14, 0),
				PushTime = 0.45,
			})
		end
		if target.State == "Grabbed" then
			CombatService.SetState(target, "Idle")
		end
		CombatService.ReleaseControl(target)
		if okSeq then
			task.wait(0.5)
		end
		finish()
	end)
end
