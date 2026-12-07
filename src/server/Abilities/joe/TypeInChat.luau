--!strict
-- TYPE IN CHAT!: point, fake chat bubble, four fast punches (normal melee hitboxes), pause, heavy fifth punch.
-- No grab: the victim can walk out between hits once hitstun ends. The first punch is blockable like any melee.
-- Fx: Windup | Punch(i 1..4) | Pause | Final(victim?, position) | Calm | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Chat

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		local size = Vector3.new(C.Size[1], C.Size[2], C.Size[3])
		local function swing(i: number, spec: any): { Cast.Entity }
			local victims = CombatService.QueryBox(ent, C.Reach, size)
			local look = CombatService.FlatLook(ent.Root)
			for _, v in victims do
				local hit = table.clone(spec)
				hit.Base = ability.Hits[i]
				hit.Bonus = s.Bonus
				hit.Direction = look
				if hit.Knockback then
					hit.Velocity = look * hit.Knockback + Vector3.new(0, 14, 0)
				end
				CombatService.ApplyHit(ent, v, hit)
			end
			return victims
		end
		s.Fx("Windup")
		if not s.Wait(C.Windup) then
			return
		end
		for i = 1, 4 do
			s.Fx("Punch", i)
			CombatService.Push(ent, CombatService.FlatLook(ent.Root) * C.Step, 0.1, true)
			if not s.Wait(C.Gap * 0.5) then
				return
			end
			swing(i, { Kind = ability.Id, Hitstun = C.Hitstun, Strength = 0.6 })
			if not s.Wait(C.Gap * 0.5) then
				return
			end
		end
		s.Fx("Pause")
		if not s.Wait(C.Pause) then
			return
		end
		local victims = swing(5, {
			Kind = ability.Id .. "_final",
			Ragdoll = C.Ragdoll,
			Knockback = C.Knockback,
			PushTime = 0.3,
			Strength = 1.8,
		})
		s.Fx(
			"Final",
			victims[1] and victims[1].Model,
			ent.Root.Position + CombatService.FlatLook(ent.Root) * C.Reach
		)
		if s.Wait(0.2) then
			s.Fx("Calm")
			s.Wait(C.Recovery)
		end
	end)
end
