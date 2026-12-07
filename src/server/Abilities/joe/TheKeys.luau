--!strict
-- THE KEYS!: summons five keys and sends them one after another along his aim. Server swept projectiles, no homing,
-- walls stop them. The fifth is larger and knocks back. Keys already in the air keep flying if he is interrupted.
-- Fx: Summon(count) | Orient(direction) | Launch(i, origin, direction, speed, range) | Hit(i, position, victim?) | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Keys

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		local count = #ability.Hits
		s.Fx("Summon", count)
		if not s.Wait(C.Summon) then
			return
		end
		s.Fx("Orient", Cast.Aim(ent, C.MaxPitch))
		if not s.Wait(C.Orient) then
			return
		end
		for i = 1, count do
			local final = i == count
			local dir = Cast.Aim(ent, C.MaxPitch)
			local origin = ent.Root.Position
				+ Vector3.new(0, 1, 0)
				+ CombatService.FlatLook(ent.Root) * 2
			s.Fx("Launch", i, origin, dir, C.Speed, C.Range)
			Cast.Fire(
				ent,
				origin,
				dir,
				C.Speed,
				C.Range,
				C.Radius * (if final then 1.4 else 1),
				function(pos, v)
					if v then
						local flat = Cast.Flat(dir, Vector3.zAxis)
						CombatService.ApplyHit(ent, v, {
							Base = ability.Hits[i],
							Bonus = s.Bonus,
							Direction = flat,
							Kind = ability.Id,
							Strength = if final then 1.4 else 0.4,
							Hitstun = if final then nil else C.Hitstun,
							Ragdoll = if final then C.Ragdoll else nil,
							Velocity = if final
								then flat * C.Knockback + Vector3.new(0, 12, 0)
								else nil,
							PushTime = 0.3,
						})
					end
					s.Fx("Hit", i, pos, v and v.Model)
				end
			)
			if not s.Wait(C.Interval) then
				return
			end
		end
		s.Wait(C.Recovery)
	end)
end
