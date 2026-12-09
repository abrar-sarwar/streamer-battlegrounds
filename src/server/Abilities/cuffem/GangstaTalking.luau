--!strict
-- GANGSTA, I'M TALKING! (key 4): points, advances aggressively, and grabs by the shoulders (unblockable, dodgeable,
-- server-validated box). A miss never starts the sequence and is a punishable 0.85 s recovery. On success: pull
-- (6), repeat the line, headbutt (8), release, forward kick (10, ragdoll). 6 + 8 + 10 = 24. The victim is only
-- positioned while Grabbed (4 s state cap); nothing is anchored and every exit path releases them.
local RunService = game:GetService("RunService")
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local held: { [CombatService.Entity]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local HOLD = Vector3.new(0, 0, -2.4) -- shoulders-distance in front of him

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Cuffem.Talking
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		c.Emit("Point") -- first "GANGSTA, I'M TALKING!"
		CombatService.TakeControl(ent)
		if not Common.Wait(c, cfg.Windup) then
			return c.Finish(false)
		end
		local look = CombatService.FlatLook(ent.Root)
		c.Emit("Dash")
		-- aim the advance so he stops just short of the nearest enemy ahead instead of running through them
		local dashSpeed = cfg.Dash
		for _, v in Common.InRadius(ent, ent.Root.Position, cfg.Dash * cfg.DashTime + 6, 9) do
			local off = v.Root.Position - ent.Root.Position
			local flat = Vector3.new(off.X, 0, off.Z)
			if flat.Magnitude > 0.1 and look:Dot(flat.Unit) > 0.5 then
				dashSpeed = math.clamp((flat.Magnitude - 2.4) / cfg.DashTime, 0, cfg.Dash)
				break
			end
		end
		CombatService.Push(ent, look * dashSpeed, cfg.DashTime, true)
		if not Common.Wait(c, cfg.DashTime + 0.04) then
			return c.Finish(false)
		end
		local size = Vector3.new(cfg.GrabSize[1], cfg.GrabSize[2], cfg.GrabSize[3])
		local victim: CombatService.Entity? = nil
		local best = math.huge
		for _, v in CombatService.QueryBox(ent, cfg.GrabReach, size, nil, 10) do
			local d = (v.Root.Position - ent.Root.Position).Magnitude
			if Common.Grabbable(v) and not held[v] and d < best then
				victim, best = v, d
			end
		end
		if not victim then
			c.Emit("Miss")
			Common.Wait(c, cfg.MissRecovery)
			return c.Finish(false)
		end
		local target: CombatService.Entity = victim
		held[target] = true
		CombatService.TakeControl(target)
		CombatService.SetState(target, "Grabbed", 4)
		Common.Face(ent, target.Root.Position)
		c.Emit("Grab", target.Model)

		local function ok(): boolean
			return c.Alive() and Common.Present(target) and target.State == "Grabbed"
		end
		-- keeps the victim at his shoulders for `dur` seconds, easing in from where they were
		local function hold(dur: number, shake: boolean): boolean
			local t0 = os.clock()
			while true do
				if not ok() then
					return false
				end
				local age = os.clock() - t0
				local u = math.clamp(age / math.max(dur, 0.01), 0, 1)
				local base = ent.Root.CFrame
				local wobble = if shake
					then Vector3.new(math.sin(age * 40) * 0.12, 0, 0)
					else Vector3.zero
				local pos = base:PointToWorldSpace(HOLD + wobble)
				local goal =
					CFrame.lookAt(pos, Vector3.new(base.Position.X, pos.Y, base.Position.Z))
				target.Root.CFrame = target.Root.CFrame:Lerp(goal, math.min(1, 0.35 + u))
				target.Root.AssemblyLinearVelocity = Vector3.zero
				target.Root.AssemblyAngularVelocity = Vector3.zero
				if age >= dur then
					return true
				end
				RunService.Heartbeat:Wait()
			end
		end

		local completed = false
		local success, err = pcall(function()
			if not hold(cfg.PullTime, false) then
				return
			end
			local look2 = CombatService.FlatLook(ent.Root)
			CombatService.ApplyHit(ent, target, { -- the pull itself (no reaction: he stays held)
				Base = hits[1],
				Bonus = c.Bonus,
				Direction = look2,
				Kind = c.Id .. "_pull",
				Strength = 0.8,
				Uncounterable = true,
			})
			c.Emit("Line") -- second "GANGSTA, I'M TALKING!"
			if not target.Alive or not hold(cfg.LineTime, true) then
				return
			end
			c.Emit("HeadbuttWind")
			if not hold(cfg.HeadbuttDelay, false) then
				return
			end
			completed = true
		end)
		if not success then
			warn("[gangsta_talking]", err)
		end
		held[target] = nil
		-- release, then the headbutt resolves through the normal pipeline and the kick follows
		if target.State == "Grabbed" then
			CombatService.SetState(target, "Idle")
		end
		CombatService.ReleaseControl(target)
		if not completed or not c.Alive() or not target.Alive then
			return c.Finish(false)
		end
		local dir = Common.DirTo(ent, target.Root.Position)
		c.Emit("Headbutt", target.Model)
		CombatService.ApplyHit(ent, target, {
			Base = hits[2],
			Bonus = c.Bonus,
			Direction = dir,
			Kind = c.Id .. "_headbutt",
			Strength = 1.5,
			Uncounterable = true,
			Hitstun = cfg.KickDelay + 0.2,
			Velocity = dir * 8,
			PushTime = 0.1,
			Brake = true,
		})
		if not Common.Wait(c, cfg.KickDelay) or not target.Alive then
			return c.Finish(false)
		end
		dir = Common.DirTo(ent, target.Root.Position)
		Common.Face(ent, target.Root.Position)
		c.Emit("Kick", target.Model)
		CombatService.ApplyHit(ent, target, {
			Base = hits[3],
			Bonus = c.Bonus,
			Direction = dir,
			Kind = c.Id .. "_kick",
			Strength = 2.0,
			Uncounterable = true,
			Ragdoll = cfg.KickRagdoll,
			Velocity = dir * cfg.KickKnockback + Vector3.new(0, cfg.KickLift, 0),
			PushTime = 0.4,
		})
		c.Emit("PointAgain") -- recovery: keeps pointing and arguing
		Common.Wait(c, cfg.Recovery)
		c.Finish(false)
	end)
end
