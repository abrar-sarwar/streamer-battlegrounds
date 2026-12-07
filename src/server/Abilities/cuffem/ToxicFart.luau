--!strict
-- TOXIC FART (awakened 2): stomach rumble, ~1 s readable buildup, then a burst (15 + knockback) that leaves a
-- persistent poison zone. The cloud and its damage are owned by CuffemService (server ticks, 4 HP/s, capped at 20 more
-- per target, no stacking between overlapping clouds, never lethal, no ragdoll/stun from poison, Cuffem immune). The
-- client only draws it. Total possible per target: 15 + 20 = 35.
local CombatService = require("../../Combat/CombatService")
local CuffemService = require("../../Combat/CuffemService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Cuffem.Toxic
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		c.Emit("Rumble")
		if not Common.Wait(c, cfg.Rumble) then
			return c.Finish(false)
		end
		c.Emit("Buildup", cfg.Buildup) -- telegraph: opponents can read it and leave
		if not Common.Wait(c, cfg.Buildup) then
			return c.Finish(false)
		end
		local origin = ent.Root.Position
		local floorY = CombatService.FloorUnder(ent) or (origin.Y - 3)
		local ground = Vector3.new(origin.X, floorY, origin.Z)
		c.Emit("Release", ground)
		for _, v in Common.InRadius(ent, origin, cfg.InitialRadius, 10) do
			local dir = Common.DirTo(ent, v.Root.Position)
			CombatService.ApplyHit(ent, v, {
				Base = hits[1],
				Bonus = c.Bonus,
				Direction = dir,
				Kind = c.Id .. "_burst",
				Strength = 1.4,
				Hitstun = cfg.InitialHitstun,
				Velocity = dir * cfg.InitialKnockback + Vector3.new(0, 6, 0),
				PushTime = 0.25,
				Uncounterable = true,
			})
		end
		CuffemService.SpawnCloud(ent, ground)
		c.Emit("Laugh")
		Common.Wait(c, cfg.Recovery)
		c.Finish(false)
	end)
end
