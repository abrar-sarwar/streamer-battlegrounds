--!strict
-- HELLO?!: head tilt, sinks into his shadow, rises behind (or beside) a target in range and sight, then strikes
-- after a visible telegraph. Destinations are server-chosen and validated; the client sends nothing but the press.
-- Fx: Confusion(target?) | Sink | Appear(position) | Strike(victim?, position) | Fail(position) | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Hello

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		local target = Cast.Target(ent, C.Range)
		s.Fx("Confusion", target and target.Model)
		if not s.Wait(C.Confusion) then
			return
		end
		s.Fx("Sink")
		CombatService.TakeControl(ent)
		if not s.Wait(C.Sink) then
			return
		end
		local from = ent.Root.Position
		local dest: Vector3? = nil
		if
			target
			and Cast.Eligible(target)
			and (target.Root.Position - from).Magnitude <= C.Range + 8
		then
			local tp = target.Root.Position
			local look = CombatService.FlatLook(target.Root)
			local right = Vector3.new(-look.Z, 0, look.X)
			for _, off in { -look, right, -right } do
				-- sight is checked to the target AND from the target to the spot, so no wall can be crossed
				if Cast.Clear(from, tp) then
					dest = Cast.Destination(ent, tp, tp + off * C.Behind)
					if dest then
						break
					end
				end
			end
		else
			target = nil
		end
		if not target or not dest then
			local step =
				Cast.Destination(ent, from, from + CombatService.FlatLook(ent.Root) * C.FailHop)
			if step then
				Cast.Place(ent, step, step + CombatService.FlatLook(ent.Root))
			end
			s.Fx("Fail", ent.Root.Position)
			s.Wait(C.Recovery)
			return
		end
		Cast.Place(ent, dest, target.Root.Position)
		s.Fx("Appear", dest)
		if not s.Wait(C.Telegraph) then
			return
		end
		-- he does not follow them any further: stepping or dashing away makes the strike whiff
		local hitVictim: Cast.Entity? = nil
		if
			target.Alive
			and (target.Root.Position - ent.Root.Position).Magnitude <= C.StrikeRange
		then
			local dir = Cast.Flat(
				target.Root.Position - ent.Root.Position,
				CombatService.FlatLook(ent.Root)
			)
			local r = CombatService.ApplyHit(ent, target, {
				Base = ability.Hits[1],
				Bonus = s.Bonus,
				Direction = dir,
				Kind = ability.Id,
				Strength = 1.6,
				Ragdoll = C.Ragdoll,
				Velocity = dir * C.Knockback + Vector3.new(0, 14, 0),
				PushTime = 0.3,
			})
			if r.Hit then
				hitVictim = target
			end
		end
		s.Fx(
			"Strike",
			hitVictim and hitVictim.Model,
			ent.Root.Position + CombatService.FlatLook(ent.Root) * 3
		)
		s.Wait(C.Recovery)
	end)
end
