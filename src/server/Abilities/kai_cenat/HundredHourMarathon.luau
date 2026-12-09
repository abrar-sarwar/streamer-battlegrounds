--!strict
-- 100-HOUR MARATHON (awakened 2): knight armor + sword (cosmetic, no defensive bonus: nothing on the server changes
-- his resistance), horizontal swing (12), reverse swing (14), forward roll (NO invulnerability), then a telegraphed
-- overhead slam (14, large FORWARD shockwave). Swings use forward-only server boxes: nothing behind Kai is hit.
-- Total 40, capped by the Hits table. Cleanup (armor, sword) is the client's AwakenEnd/End path plus a watchdog.
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Marathon
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		CombatService.TakeControl(ent)
		c.Emit("Armor")
		if not Common.Wait(c, cfg.Armor) then
			return c.Finish(false)
		end
		local box = Vector3.new(cfg.Box[1], cfg.Box[2], cfg.Box[3])

		local function swing(n: number, spec: any)
			local look = CombatService.FlatLook(ent.Root)
			c.Emit("Swing", n)
			if not Common.Wait(c, if n == 1 then cfg.Swing1At else cfg.Swing2At) then
				return false
			end
			look = CombatService.FlatLook(ent.Root)
			CombatService.Push(ent, look * 14, 0.12, true) -- committed step into the swing
			for _, v in CombatService.QueryBox(ent, cfg.Reach, box, nil, 12) do
				spec.Direction = look
				spec.Base = hits[n]
				spec.Bonus = c.Bonus
				spec.Kind = c.Id .. "_s" .. n
				CombatService.ApplyHit(ent, v, table.clone(spec))
			end
			return true
		end

		if not swing(1, { Strength = 1.5, Hitstun = cfg.Swing1Stun }) then
			return c.Finish(false)
		end
		if
			not swing(2, {
				Strength = 1.9,
				Ragdoll = cfg.Swing2Ragdoll,
				Velocity = CombatService.FlatLook(ent.Root) * 16 + Vector3.new(0, 6, 0),
				PushTime = 0.2,
			})
		then
			return c.Finish(false)
		end

		-- forward roll (a normal movement push: no invulnerability, collides like any dash)
		c.Emit("Roll")
		local look = CombatService.FlatLook(ent.Root)
		CombatService.Push(ent, look * (cfg.RollDistance / cfg.RollTime), cfg.RollTime, true)
		if not Common.Wait(c, cfg.RollTime) then
			return c.Finish(false)
		end
		Common.KeepAlive(c, 4) -- the Casting state is capped at 4 s; the whole combo plus slam runs longer

		-- telegraphed overhead slam
		look = CombatService.FlatLook(ent.Root)
		local floorY = CombatService.FloorUnder(ent) or (ent.Root.Position.Y - 3)
		local center = Vector3.new(ent.Root.Position.X, floorY, ent.Root.Position.Z) + look * 6
		c.Emit("SlamWarn", center, cfg.SlamRadius, cfg.SlamWarning)
		if not Common.Wait(c, cfg.SlamWarning) then
			return c.Finish(false)
		end
		CombatService.Push(ent, Vector3.new(0, 44, 0), 0.12)
		task.wait(0.2)
		if not c.Alive() then
			return c.Finish(false)
		end
		CombatService.Push(ent, look * 8 + Vector3.new(0, -90, 0), 0.25)
		local t0 = os.clock()
		while c.Alive() and os.clock() - t0 < 0.45 do
			local fy = CombatService.FloorUnder(ent)
			if fy and ent.Root.Position.Y - fy < 3.6 and os.clock() - t0 > 0.04 then
				break
			end
			task.wait()
		end
		if not c.Alive() then
			return c.Finish(false)
		end
		CombatService.Push(ent, Vector3.zero, 0.08, true)
		ent.Root.AssemblyLinearVelocity = Vector3.zero
		look = CombatService.FlatLook(ent.Root)
		local origin = ent.Root.Position
		local gy = CombatService.FloorUnder(ent) or (origin.Y - 3)
		local impact = Vector3.new(origin.X, gy, origin.Z) + look * 5
		c.Emit("Slam", impact, look, cfg.SlamRadius)
		for _, v in Common.InRadius(ent, impact, cfg.SlamRadius, 12) do
			local rel = v.Root.Position - origin
			if rel:Dot(look) > -1.5 then -- directional: nothing behind him
				local off = Vector3.new(rel.X, 0, rel.Z)
				local dir = if off.Magnitude > 1e-3 then off.Unit else look
				CombatService.ApplyHit(ent, v, {
					Base = hits[3],
					Bonus = c.Bonus,
					Direction = dir,
					Kind = c.Id .. "_slam",
					Strength = 2.4,
					Ragdoll = cfg.SlamRagdoll,
					Velocity = dir * cfg.SlamKnockback + Vector3.new(0, cfg.SlamLift, 0),
					PushTime = 0.4,
				})
			end
		end
		Common.Wait(c, cfg.Recovery)
		c.Emit("Unequip")
		c.Finish(true)
	end)
end
