--!strict
-- FALSE REALITY: finger snap, harmless apparitions around the target (client only, never damage), then the real
-- Joe appears in front of them and, after a readable telegraph, releases a burst. Leaving Range during the
-- apparitions, or StrikeRange during the telegraph, escapes it. Blockable from the front.
-- Fx: Snap(target) | Apparitions(target, count, duration) | Appear(position, target) | Touch(position, target?) | Fail | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Reality

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		local target = Cast.Target(ent, C.Range, -0.2)
		if not target then
			s.Fx("Fail")
			s.Wait(C.Recovery)
			return
		end
		s.Fx("Snap", target.Model)
		if not s.Wait(C.Distort) then
			return
		end
		s.Fx("Apparitions", target.Model, C.Clones, C.Apparitions)
		if not s.Wait(C.Apparitions) then
			return
		end
		local from = ent.Root.Position
		local tp = target.Root.Position
		local dest: Vector3? = nil
		if Cast.Eligible(target) and (tp - from).Magnitude <= C.Range and Cast.Clear(from, tp) then
			dest = Cast.Destination(ent, tp, tp + CombatService.FlatLook(target.Root) * C.Front)
				or Cast.Destination(ent, tp, tp + Cast.Flat(from - tp, Vector3.zAxis) * C.Front)
		end
		if not dest then
			s.Fx("Fail")
			s.Wait(C.Recovery)
			return
		end
		CombatService.TakeControl(ent)
		Cast.Place(ent, dest, tp)
		s.Fx("Appear", dest, target.Model)
		if not s.Wait(C.Telegraph) then
			return
		end
		local hit: Cast.Entity? = nil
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
				Strength = 1.8,
				Ragdoll = C.Ragdoll,
				Velocity = dir * C.Knockback + Vector3.new(0, C.Lift, 0),
				PushTime = 0.35,
			})
			if r.Hit and not r.Blocked then
				hit = target
			end
		end
		s.Fx("Touch", ent.Root.Position + CombatService.FlatLook(ent.Root) * 3, hit and hit.Model)
		s.Wait(C.Recovery)
	end)
end
