--!strict
-- JUST GIMME MY MONEY! (key 1): rapid punch barrage into a jumping stomp. NOT a grab: every punch is its own
-- validated server hitbox with ordinary hitstun, blockable, and the victim is only nudged (never welded). The stomp
-- always lands in front of Kai, damages whoever is inside ITS box, and completes even when every punch missed.
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Money
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		c.Emit("Windup")
		CombatService.TakeControl(ent)
		local look = CombatService.FlatLook(ent.Root)
		CombatService.Push(ent, look * 26, cfg.Step, true) -- short step toward the opponent
		if not Common.Wait(c, cfg.Step) then
			return c.Finish(false)
		end

		-- punch barrage: alternating hands, accelerating
		local box = Vector3.new(cfg.PunchBox[1], cfg.PunchBox[2], cfg.PunchBox[3])
		for i = 1, cfg.PunchCount do
			if not c.Alive() then
				return c.Finish(false)
			end
			local u = (i - 1) / math.max(1, cfg.PunchCount - 1)
			local gap = cfg.PunchStart + (cfg.PunchEnd - cfg.PunchStart) * u
			look = CombatService.FlatLook(ent.Root)
			c.Emit("Punch", i, i % 2 == 1)
			for _, v in CombatService.QueryBox(ent, cfg.PunchReach, box, nil, 9) do
				CombatService.ApplyHit(ent, v, {
					Base = hits[i],
					Bonus = c.Bonus,
					Direction = look,
					Kind = c.Id .. "_p" .. i,
					Strength = 0.5 + 0.1 * i,
					Hitstun = cfg.PunchStun,
					Velocity = look * cfg.PunchNudge,
					PushTime = 0.08,
					Brake = true,
				})
			end
			if not Common.Wait(c, gap) then
				return c.Finish(false)
			end
		end

		-- jump: crouch, leap forward and up, hang, then drop onto the spot in front of him
		c.Emit("Crouch")
		if not Common.Wait(c, cfg.CrouchTime) then
			return c.Finish(false)
		end
		look = CombatService.FlatLook(ent.Root)
		-- aim the leap so he lands just in front of the nearest enemy ahead (the punches push victims back, so a
		-- fixed-speed leap used to carry him past them); empirically ~0.39 studs of travel per unit of speed
		local hv = 18
		for _, v in Common.InRadius(ent, ent.Root.Position, 22, 9) do
			local off = v.Root.Position - ent.Root.Position
			local flat = Vector3.new(off.X, 0, off.Z)
			if flat.Magnitude > 0.1 and look:Dot(flat.Unit) > 0.3 then
				hv = math.clamp((flat.Magnitude - 3.5) / 0.39, 0, 40)
				break
			end
		end
		CombatService.Push(ent, look * hv + Vector3.new(0, cfg.JumpSpeed, 0), 0.16)
		c.Emit("Jump")
		if not Common.Wait(c, cfg.AirTime) then
			return c.Finish(false)
		end
		CombatService.Push(ent, look * (hv * 0.67) + Vector3.new(0, -cfg.SlamSpeed, 0), 0.3)
		local t0 = os.clock()
		while c.Alive() and os.clock() - t0 < 0.5 do
			local floorY = CombatService.FloorUnder(ent)
			if floorY and ent.Root.Position.Y - floorY < 3.6 and os.clock() - t0 > 0.04 then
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
		local floorY = CombatService.FloorUnder(ent) or (ent.Root.Position.Y - 3)
		local landPos = Vector3.new(ent.Root.Position.X, floorY, ent.Root.Position.Z) + look * 3
		c.Emit("Land", landPos)
		local lbox = Vector3.new(cfg.LandBox[1], cfg.LandBox[2], cfg.LandBox[3])
		for _, v in CombatService.QueryBox(ent, cfg.LandReach, lbox, nil, 11) do
			CombatService.ApplyHit(ent, v, {
				Base = hits[#hits],
				Bonus = c.Bonus,
				Direction = look,
				Kind = c.Id .. "_stomp",
				Strength = 1.6,
				Ragdoll = cfg.LandRagdoll,
				Velocity = look * cfg.LandKnockback + Vector3.new(0, cfg.LandLift, 0),
				PushTime = 0.3,
			})
		end
		if Common.Wait(c, cfg.Recovery) then
			c.Finish(true)
		else
			c.Finish(false)
		end
	end)
end
