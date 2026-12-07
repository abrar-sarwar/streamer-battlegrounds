--!strict
-- THE SMILE: counter stance. The first eligible hit in the window is negated by the shadow, the attacker is held,
-- and he answers with one supernatural punch. Eligibility matches the existing counter rules: attacker in range,
-- not awakened, not a projectile, not Uncounterable (ApplyHit skips those), no chain on the same attacker.
-- Fx: Stance | Trigger(attacker) | Punch(victim, position) | Fail | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Smile

local PROJECTILES = { "the_final_goal", "i_got_a_gun", "the_keys", "i_have_the_keys" }
local COUNTERS = { "lego_brick", "the_smile" }
local immune: { [Cast.Entity]: number } = setmetatable({}, { __mode = "k" }) :: any

local function counterable(kind: string): boolean
	for _, list in { PROJECTILES, COUNTERS } do
		for _, prefix in list do
			if string.sub(kind, 1, #prefix) == prefix then
				return false
			end
		end
	end
	return true
end

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		local attacker: Cast.Entity? = nil
		local armed = false
		s.OnCleanup(function()
			CombatService.SetCounter(ent, nil)
		end)
		CombatService.SetCounter(ent, function(a, spec)
			if not armed or attacker or not s.Alive() or not a.Alive or a.Awakened then
				return false
			end
			if not counterable(spec.Kind) or (immune[a] or 0) > CombatService.Now() then
				return false
			end
			if (a.Root.Position - ent.Root.Position).Magnitude > C.TriggerRange then
				return false
			end
			attacker, armed = a, false
			immune[a] = CombatService.Now() + C.ChainImmunity
			return true
		end)
		s.Fx("Stance")
		if not s.Wait(C.ActivationDelay) then
			return
		end
		armed = true
		local t0 = os.clock()
		while os.clock() - t0 < C.Window and not attacker do
			if not s.Wait(0) then
				return
			end
		end
		armed = false
		CombatService.SetCounter(ent, nil)
		local a = attacker
		if not a then
			s.Fx("Fail")
			s.Wait(C.Recovery) -- punishable
			return
		end
		s.Fx("Trigger", a.Model)
		CombatService.SetState(a, "Stunned", C.Delay + 0.2)
		CombatService.TakeControl(ent)
		Cast.Place(ent, ent.Root.Position, a.Root.Position)
		if not s.Wait(C.Delay) or not a.Alive then
			return
		end
		local dir = Cast.Flat(a.Root.Position - ent.Root.Position, CombatService.FlatLook(ent.Root))
		CombatService.ApplyHit(ent, a, {
			Base = ability.Hits[1],
			Bonus = s.Bonus,
			Direction = dir,
			Kind = ability.Id .. "_punch",
			Strength = 2,
			GuardBreak = true,
			Uncounterable = true,
			Ragdoll = C.Ragdoll,
			Velocity = dir * C.Knockback + Vector3.new(0, C.Lift, 0),
			PushTime = 0.4,
		})
		s.Fx("Punch", a.Model, a.Root.Position)
		s.Wait(C.Recovery * 0.6)
	end)
end
