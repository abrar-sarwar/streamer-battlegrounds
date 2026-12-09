--!strict
-- WHERE'S YOUR PROOF?! (key 2): close-range grab; the victim is held like a computer (flat, screen toward Kai) and
-- slammed three times (4 + 6 + 10 = 20). Server-authoritative grab box, dodgeable initiation, a miss is punishable.
-- Grabbed is also capped by the 4 s state limit and every exit path releases the victim (death, disconnect,
-- interrupt, script error). Nothing is anchored by this module.
local RunService = game:GetService("RunService")
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local held: { [CombatService.Entity]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- victim root offsets relative to Kai's root; tilt is the pitch of the "screen" (-90 = flat face-up)
local HOLD = Vector3.new(0, 0.6, -3.0) -- held out in front like a laptop
local HIGH = Vector3.new(0, 3.4, -1.8) -- raised overhead for the big slam
local LOW = Vector3.new(0, -1.7, -3.3)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Proof
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		c.Emit("Windup")
		if not Common.Wait(c, cfg.Windup) then
			return c.Finish(false)
		end
		local size = Vector3.new(cfg.GrabSize[1], cfg.GrabSize[2], cfg.GrabSize[3])
		local victim: CombatService.Entity? = nil
		local best = math.huge
		for _, v in CombatService.QueryBox(ent, cfg.GrabReach, size, nil, 8) do
			local d = (v.Root.Position - ent.Root.Position).Magnitude
			if Common.Grabbable(v) and not held[v] and d < best then
				victim, best = v, d
			end
		end
		if not victim then
			c.Emit("Miss")
			Common.Wait(c, cfg.MissRecovery)
			c.Finish(false)
			return
		end
		local target: CombatService.Entity = victim
		held[target] = true
		CombatService.TakeControl(ent)
		CombatService.TakeControl(target)
		CombatService.SetState(target, "Grabbed", 4)
		c.Emit("Grab", target.Model)

		local function ok(): boolean
			return c.Alive() and Common.Present(target) and target.State == "Grabbed"
		end
		local function move(
			from: Vector3,
			to: Vector3,
			dur: number,
			tiltFrom: number,
			tiltTo: number
		): boolean
			local t0 = os.clock()
			while true do
				if not ok() then
					return false
				end
				local u = math.clamp((os.clock() - t0) / dur, 0, 1)
				local e = u * u * (3 - 2 * u)
				local base = ent.Root.CFrame
				local pos = base:PointToWorldSpace(from:Lerp(to, e))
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
		local function hold(dur: number, tilt: number): boolean
			local t0 = os.clock()
			while os.clock() - t0 < dur do
				if not move(HOLD, HOLD, 0.0166, tilt, tilt) then
					return false
				end
			end
			return true
		end
		local function strike(n: number, final: boolean)
			local pos = target.Root.Position
			c.Emit("Slam", n, pos)
			local look = CombatService.FlatLook(ent.Root)
			if final then
				CombatService.SetState(target, "Idle") -- hand the victim to the normal hit pipeline for the ragdoll
				CombatService.ApplyHit(ent, target, {
					Base = hits[n],
					Bonus = c.Bonus,
					Direction = look,
					Kind = c.Id .. "_slam" .. n,
					Strength = 2.2,
					Uncounterable = true,
					Ragdoll = cfg.Ragdoll,
					Velocity = Vector3.new(0, -90, 0),
					Slam = true,
					Crater = true,
					PushTime = 0.25,
				})
			else
				CombatService.ApplyHit(ent, target, {
					Base = hits[n],
					Bonus = c.Bonus,
					Direction = look,
					Kind = c.Id .. "_slam" .. n,
					Strength = 1.2 + 0.4 * n,
					Uncounterable = true,
				})
			end
		end

		local completed = false
		local success, err = pcall(function()
			local from = ent.Root.CFrame:PointToObjectSpace(target.Root.Position)
			if not move(from, HOLD, cfg.Lift, 0, -75) or not hold(cfg.Slam1At, -75) then
				return
			end
			c.Emit("Rage")
			if not move(HOLD, LOW, 0.2, -75, -90) then
				return
			end
			strike(1, false)
			if not target.Alive or not move(LOW, HIGH, cfg.Gap, -90, -60) then
				return
			end
			if not move(HIGH, LOW, 0.2, -60, -90) then
				return
			end
			strike(2, false)
			if not target.Alive or not move(LOW, HIGH, cfg.Gap + cfg.Slam3Wind, -90, -40) then
				return
			end
			c.Emit("BigWind")
			if not move(HIGH, LOW, 0.16, -40, -90) then
				return
			end
			completed = true
		end)
		if not success then
			warn("[wheres_your_proof]", err)
		end
		held[target] = nil
		if completed and ok() then
			strike(3, true)
		end
		if target.State == "Grabbed" then
			CombatService.SetState(target, "Idle")
		end
		CombatService.ReleaseControl(target)
		if completed and Common.Wait(c, cfg.Recovery) then
			c.Finish(true)
		else
			c.Finish(false)
		end
	end)
end
