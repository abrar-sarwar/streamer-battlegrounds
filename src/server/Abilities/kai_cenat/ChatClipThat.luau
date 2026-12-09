--!strict
-- CHAT, CLIP THAT! (awakened 4): lunge (validated box; a whiff is a long punishable recovery and NO cinematic), then
-- a scripted cinematic on the connected target: six jabs (12), a spinning strike (8), an aerial kick (10) and the final
-- blow (35) = 65, hard-capped by the Hits table. Authority: target acquisition, damage, death and release are all
-- server side. The "clip" is purely client presentation (a hidden-then-restored LOCAL transparency); the server
-- never hides, deletes or anchors the victim's character. The victim is `Cinematic` (cannot act, cannot be re-grabbed)
-- for at most Config.Safety.MaxStunTime windows we renew explicitly, with a hard 9 s watchdog; every exit path
-- (death, disconnect, interrupt, error) restores the victim.
local RunService = game:GetService("RunService")
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local inClip: { [CombatService.Entity]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local WATCHDOG = 9

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Clip
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		CombatService.TakeControl(ent)
		c.Emit("Lunge")
		local look = CombatService.FlatLook(ent.Root)
		CombatService.Push(ent, look * 70, cfg.LungeTime, true)
		local box = Vector3.new(cfg.LungeBox[1], cfg.LungeBox[2], cfg.LungeBox[3])
		local victim: CombatService.Entity? = nil
		local t0 = os.clock()
		while c.Alive() and os.clock() - t0 < cfg.LungeTime + 0.05 and not victim do
			local best = math.huge
			for _, v in CombatService.QueryBox(ent, cfg.LungeReach, box, nil, 10) do
				local d = (v.Root.Position - ent.Root.Position).Magnitude
				if Common.Grabbable(v) and not inClip[v] and d < best then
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
		inClip[target] = true
		CombatService.TakeControl(target)
		CombatService.SetState(target, "Cinematic", 4)
		local startedAt = os.clock()
		c.Emit("Connect", target.Model)

		local function ok(): boolean
			return c.Alive()
				and Common.Present(target)
				and target.State == "Cinematic"
				and os.clock() - startedAt < WATCHDOG
		end
		local function renew()
			local t = CombatService.Now()
			ent.StateUntil = t + 3
			target.StateUntil = t + 3 -- explicit renewal (the one-shot cap is 4 s); the watchdog bounds it
		end
		-- keep the victim planted in front of Kai at `dist`, with optional raise (m) and sway
		local function place(dist: number, raise: number, spin: number)
			local base = ent.Root.CFrame
			local pos = base:PointToWorldSpace(Vector3.new(0, raise, -dist))
			target.Root.CFrame = CFrame.lookAt(pos, Vector3.new(base.X, pos.Y, base.Z))
				* CFrame.Angles(0, spin, 0)
			target.Root.AssemblyLinearVelocity = Vector3.zero
			target.Root.AssemblyAngularVelocity = Vector3.zero
		end
		local function step(seconds: number, dist: number, raise: number, spin: number): boolean
			local s0 = os.clock()
			while os.clock() - s0 < seconds do
				if not ok() then
					return false
				end
				renew()
				place(dist, raise, spin)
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
			-- rapid jabs
			local each = hits[1] / cfg.ComboPunches
			for i = 1, cfg.ComboPunches do
				c.Emit("Jab", i)
				hit(each, "jab" .. i, 0.6 + 0.08 * i)
				if not target.Alive or not step(cfg.PunchGap, 3.2 + 0.05 * (i % 2), 0, 0) then
					return
				end
			end
			-- spinning strike
			c.Emit("Spin")
			if not step(cfg.SpinAt, 3.4, 0, 0) then
				return
			end
			hit(hits[2], "spin", 1.4)
			if not target.Alive then
				return
			end
			-- aerial kick: both airborne
			c.Emit("Kick")
			CombatService.Push(ent, Vector3.new(0, 30, 0), 0.15)
			if not step(cfg.KickAt, 3.3, 3, 0) then
				return
			end
			hit(hits[3], "kick", 1.7)
			if not target.Alive or not step(0.35, 3.3, 1, 0) then
				return
			end
			-- livestream transition + wind-up
			c.Emit("Livestream", cfg.TransitionTime + cfg.WindUp)
			if not step(cfg.TransitionTime + cfg.WindUp, 3.6, 0, 0) then
				return
			end
			final = true
		end)
		if not success then
			warn("[chat_clip_that]", err)
		end

		local lethal = false
		if final and ok() then
			-- the impact + clip: release the victim into the normal hit pipeline for the final blow
			local dir = CombatService.FlatLook(ent.Root)
			c.Emit("Impact", target.Root.Position, target.Model)
			CombatService.SetState(target, "Idle")
			CombatService.ReleaseControl(target)
			local r = CombatService.ApplyHit(ent, target, {
				Base = hits[4],
				Bonus = c.Bonus,
				Direction = dir,
				Kind = c.Id .. "_final",
				Strength = 2.6,
				Uncounterable = true,
				Ragdoll = cfg.FinalRagdoll,
				Velocity = dir * cfg.FinalKnockback + Vector3.new(0, 18, 0),
				PushTime = 0.4,
			})
			lethal = r.Killed
			c.Emit("Clip", target.Model, lethal)
			Common.Wait(c, cfg.ClipTime)
			c.Emit("ClipEnd", target.Model, lethal)
		end
		inClip[target] = nil
		if target.State == "Cinematic" then
			CombatService.SetState(target, "Idle")
		end
		CombatService.ReleaseControl(target)
		if not final then
			c.Emit("Abort", target.Model)
		end
		if final then
			Common.Wait(c, cfg.Recovery)
		end
		c.Finish(lethal)
	end)
end
