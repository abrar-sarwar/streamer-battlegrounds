--!strict
-- GANGSTA OR MONSTA?! (awakened 4): lunge (validated box; a miss is a long punishable recovery and NO cinematic),
-- then on the connected target: he reverts to normal form (PRESENTATION ONLY via CuffemService.SetFormOverride; his
-- authoritative awakening, timer, ability bar and cooldowns are never touched), five gangsta punches, a gradual
-- transformation back, a four-hit monster rampage and a charged final punch. 6 + 12 + 17 + 30 = 65. The victim is
-- `Cinematic` with explicit renewals, a hard watchdog, and is released on every exit (death, disconnect, interrupt,
-- error). Whatever happens, the form override is cleared at the end and the form re-derives from the awakening state.
local RunService = game:GetService("RunService")
local CombatService = require("../../Combat/CombatService")
local CuffemService = require("../../Combat/CuffemService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local inCinematic: { [CombatService.Entity]: boolean } = setmetatable({}, { __mode = "k" }) :: any

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Cuffem.Monsta
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		CombatService.TakeControl(ent)
		c.Emit("Lunge")
		local look = CombatService.FlatLook(ent.Root)
		CombatService.Push(ent, look * cfg.LungeSpeed, cfg.LungeTime, true)
		local box = Vector3.new(cfg.CatchBox[1], cfg.CatchBox[2], cfg.CatchBox[3])
		local victim: CombatService.Entity? = nil
		local t0 = os.clock()
		while c.Alive() and os.clock() - t0 < cfg.LungeTime + 0.05 and not victim do
			local best = math.huge
			for _, v in CombatService.QueryBox(ent, cfg.CatchReach * 0.5, box, nil, cfg.CatchReach) do
				local d = (v.Root.Position - ent.Root.Position).Magnitude
				if Common.Grabbable(v) and not inCinematic[v] and d < best then
					victim, best = v, d
				end
			end
			task.wait()
		end
		if not victim then
			c.Emit("Miss")
			Common.Wait(c, cfg.MissRecovery)
			return c.Finish(false)
		end
		local target: CombatService.Entity = victim
		inCinematic[target] = true
		CombatService.TakeControl(target)
		CombatService.SetState(target, "Cinematic", 4)
		local startedAt = os.clock()
		c.Emit("Connect", target.Model)

		local function ok(): boolean
			return c.Alive()
				and Common.Present(target)
				and target.State == "Cinematic"
				and os.clock() - startedAt < cfg.Watchdog
		end
		local function renew()
			local t = CombatService.Now()
			ent.StateUntil = t + 3
			target.StateUntil = t + 3
		end
		local function place(dist: number, raise: number)
			local base = ent.Root.CFrame
			local pos = base:PointToWorldSpace(Vector3.new(0, raise, -dist))
			target.Root.CFrame = CFrame.lookAt(pos, Vector3.new(base.X, pos.Y, base.Z))
			target.Root.AssemblyLinearVelocity = Vector3.zero
			target.Root.AssemblyAngularVelocity = Vector3.zero
		end
		local function step(seconds: number, dist: number, raise: number): boolean
			local s0 = os.clock()
			while os.clock() - s0 < seconds do
				if not ok() then
					return false
				end
				renew()
				place(dist, raise)
				RunService.Heartbeat:Wait()
			end
			return ok()
		end
		local function hit(base: number, tag: string, strength: number)
			CombatService.ApplyHit(ent, target, {
				Base = base,
				Bonus = c.Bonus,
				Direction = CombatService.FlatLook(ent.Root),
				Kind = c.Id .. "_" .. tag,
				Strength = strength,
				Uncounterable = true,
			})
		end

		local final = false
		local success, err = pcall(function()
			hit(hits[1], "catch", 1.0)
			-- phase 2: back to normal (cosmetic), the camera circles both
			c.Emit("Revert", cfg.RevertTime)
			CuffemService.SetFormOverride(ent, "Normal")
			if not step(cfg.RevertTime, 3.2, 0) then
				return
			end
			-- phase 3: the gangsta combination (right, hook, body, uppercut, forward strike) = 12
			local each = hits[2] / 5
			for i, tag in { "Right", "Hook", "Body", "Upper", "Forward" } do
				c.Emit("Gangsta", i, tag)
				hit(each, "g" .. i, 0.8 + 0.2 * i)
				if
					not target.Alive
					or not step(cfg.GangstaGap, 3.1, if tag == "Upper" then 0.8 else 0)
				then
					return
				end
			end
			-- phase 4: transformation begins again (staged on the client from this one event)
			c.Emit("Transform", cfg.TransformTime)
			if not step(cfg.TransformTime * 0.5, 3.3, 0) then
				return
			end
			CuffemService.SetFormOverride(ent, "Monster")
			if not step(cfg.TransformTime * 0.5, 3.4, 0) then
				return
			end
			-- phase 5: monster rampage = 17 (body, wide swing, headbutt, downward strike)
			local rampage = { 4, 4, 4, 5 }
			for i, tag in { "Body", "Wide", "Headbutt", "Down" } do
				c.Emit("Rampage", i, tag)
				hit(rampage[i], "r" .. i, 1.2 + 0.25 * i)
				if not target.Alive or not step(cfg.RampageGap, 3.3, 0) then
					return
				end
			end
			-- phase 6: charge
			c.Emit("FinalWind", cfg.FinalWind)
			if not step(cfg.FinalWind, 3.6, 0) then
				return
			end
			final = true
		end)
		if not success then
			warn("[gangsta_or_monsta]", err)
		end

		local lethal = false
		if final and ok() then
			local dir = CombatService.FlatLook(ent.Root)
			c.Emit("Impact", target.Root.Position, target.Model)
			CombatService.SetState(target, "Idle")
			CombatService.ReleaseControl(target)
			local r = CombatService.ApplyHit(ent, target, {
				Base = hits[4],
				Bonus = c.Bonus,
				Direction = dir,
				Kind = c.Id .. "_final",
				Strength = 3.0,
				Uncounterable = true,
				Ragdoll = cfg.FinalRagdoll,
				Velocity = dir * cfg.FinalKnockback + Vector3.new(0, cfg.FinalLift, 0),
				PushTime = 0.5,
			})
			lethal = r.Killed
			c.Emit("FinalDone", target.Model, lethal)
		end
		inCinematic[target] = nil
		if target.State == "Cinematic" then
			CombatService.SetState(target, "Idle")
		end
		CombatService.ReleaseControl(target)
		-- presentation cleanup: restore the form from the authoritative awakening state
		CuffemService.SetFormOverride(ent, nil)
		if not final then
			c.Emit("Abort", target.Model)
		else
			Common.Wait(c, cfg.Recovery)
		end
		c.Finish(false)
	end)
end
