--!strict
-- GANGSTA GANGSTA GANGSTA! (key 1): three punches (straight, left hook, body shot) then one anticipated, much
-- heavier finisher (3 + 3 + 4 + 10 = 20). NOT a grab: each punch is its own validated server hitbox with ordinary
-- hitstun, blockable, and victims are only nudged (never welded). Presentation markers are emitted at the same
-- authoritative times the damage lands, so voice/animation cannot desync from damage.
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Cuffem.Gangsta
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits
	local box = Vector3.new(cfg.Box[1], cfg.Box[2], cfg.Box[3])

	task.spawn(function()
		c.Emit("Windup")
		CombatService.TakeControl(ent)
		CombatService.Push(ent, CombatService.FlatLook(ent.Root) * 16, cfg.Step, true)
		if not Common.Wait(c, cfg.Windup) then
			return c.Finish(false)
		end
		for i = 1, 3 do
			if not c.Alive() then
				return c.Finish(false)
			end
			local look = CombatService.FlatLook(ent.Root)
			c.Emit("Punch", i) -- 1 straight, 2 left hook, 3 body shot (client voice marker Gangsta1/2/3)
			if i == 3 then
				CombatService.Push(ent, look * 22, 0.1, true) -- second aggressive step
			end
			for _, v in CombatService.QueryBox(ent, cfg.Reach, box, nil, 9) do
				CombatService.ApplyHit(ent, v, {
					Base = hits[i],
					Bonus = c.Bonus,
					Direction = look,
					Kind = c.Id .. "_p" .. i,
					Strength = 0.5 + 0.2 * i,
					Hitstun = cfg.Hitstun[i],
					Velocity = look * cfg.Nudge,
					PushTime = 0.08,
					Brake = true,
				})
			end
			if not Common.Wait(c, cfg.PunchGaps[i]) then
				return c.Finish(false)
			end
		end
		-- anticipation: the dominant arm pulls back, then the big one
		c.Emit("FinalWind")
		if not Common.Wait(c, cfg.FinalAnticipation) then
			return c.Finish(false)
		end
		local look = CombatService.FlatLook(ent.Root)
		CombatService.Push(ent, look * 30, 0.1, true)
		c.Emit("Final", ent.Root.Position + look * cfg.Reach)
		for _, v in CombatService.QueryBox(ent, cfg.Reach + 0.6, box, nil, 10) do
			CombatService.ApplyHit(ent, v, {
				Base = hits[4],
				Bonus = c.Bonus,
				Direction = look,
				Kind = c.Id .. "_final",
				Strength = 2.0,
				Ragdoll = cfg.FinalRagdoll,
				Velocity = look * cfg.FinalKnockback + Vector3.new(0, cfg.FinalLift, 0),
				PushTime = 0.35,
			})
		end
		Common.Wait(c, cfg.Recovery)
		c.Finish(false)
	end)
end
