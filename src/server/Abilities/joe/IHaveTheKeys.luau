--!strict
-- I HAVE THE KEYS!: portals, suspended arsenal, one command, then a volley and one giant key. Only the server's
-- Volleys + 1 projectiles can damage (cosmetic keys never do). Each victim's volley damage is capped at Hits[1];
-- the giant key adds Hits[2] once. The aim follows his facing at a limited turn rate, so it can be dashed out of.
-- Fx: Portals(count) | Suspend | Command(direction) | Launch(i, origin, direction, speed, range) | Hit(i, pos, victim?)
--     | FinalHold | FinalLaunch(origin, direction, speed, range) | Blast(position, direction, radius) | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Arsenal

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		s.Fx("Portals", C.CosmeticKeys)
		if not s.Wait(C.Portals) then
			return
		end
		s.Fx("Suspend")
		if not s.Wait(C.Suspend) then
			return
		end
		local aim = Cast.Aim(ent, C.MaxPitch)
		s.Fx("Command", aim)
		if not s.Wait(C.Command) then
			return
		end
		local function steer(dt: number)
			local want = Cast.Aim(ent, C.MaxPitch)
			local angle = math.acos(math.clamp(aim:Dot(want), -1, 1))
			if angle > 1e-3 then
				aim = aim:Lerp(want, math.min(1, math.rad(C.MaxTurn) * dt / angle)).Unit
			end
		end
		local function origin(i: number): Vector3
			local look = Cast.Flat(aim, CombatService.FlatLook(ent.Root))
			local right = Vector3.new(-look.Z, 0, look.X)
			return ent.Root.Position
				+ Vector3.new(0, 2 + (i % 2) * 1.5, 0)
				+ right * ((i % 5) - 2) * 2
		end
		local dealt: { [Cast.Entity]: number } = {}
		local per = ability.Hits[1] / (C.Volleys * 0.7) -- landing 70% of the keys reaches the cap
		local rng = Random.new()
		for i = 1, C.Volleys do
			steer(C.Interval)
			local spread = math.rad(C.Spread)
			local dir = (CFrame.lookAt(Vector3.zero, aim) * CFrame.Angles(
				rng:NextNumber(-spread, spread) * 0.4,
				rng:NextNumber(-spread, spread),
				0
			)).LookVector
			local from = origin(i)
			s.Fx("Launch", i, from, dir, C.Speed, C.Range)
			Cast.Fire(ent, from, dir, C.Speed, C.Range, C.Radius, function(pos, v)
				if v then
					local damage = math.min(per, ability.Hits[1] - (dealt[v] or 0))
					if damage > 1e-6 then
						dealt[v] = (dealt[v] or 0) + damage
						CombatService.ApplyHit(ent, v, {
							Base = damage,
							Bonus = s.Bonus,
							Direction = Cast.Flat(dir, Vector3.zAxis),
							Kind = ability.Id,
							Strength = 0.5,
							Hitstun = 0.2,
						})
					end
				end
				s.Fx("Hit", i, pos, v and v.Model)
			end)
			if not s.Wait(C.Interval) then
				return
			end
		end
		s.Fx("FinalHold")
		if not s.Wait(C.FinalHold) then
			return
		end
		steer(C.FinalHold)
		local from = ent.Root.Position + Vector3.new(0, 4, 0)
		local dir = aim
		s.Fx("FinalLaunch", from, dir, C.FinalSpeed, C.Range)
		Cast.Fire(ent, from, dir, C.FinalSpeed, C.Range, C.FinalRadius, function(pos)
			local flat = Cast.Flat(dir, Vector3.zAxis)
			s.Fx("Blast", pos, flat, C.BlastRadius)
			if CombatService.OnBoxImpact then
				CombatService.OnBoxImpact(CFrame.new(pos), Vector3.one * C.BlastRadius, flat, 1.5)
			end
			if not ent.Alive then
				return
			end
			for _, v in CombatService.All() do
				if v ~= ent and v.Alive and (v.Root.Position - pos).Magnitude <= C.BlastRadius then
					if Cast.Clear(pos - dir * 1.5, v.Root.Position) then
						CombatService.ApplyHit(ent, v, {
							Base = ability.Hits[2],
							Bonus = s.Bonus,
							Direction = flat,
							Kind = ability.Id .. "_final",
							Strength = 2,
							Ragdoll = C.Ragdoll,
							Velocity = flat * C.Knockback + Vector3.new(0, 24, 0),
							PushTime = 0.35,
						})
					end
				end
			end
		end)
		s.Wait(C.Recovery)
	end)
end
