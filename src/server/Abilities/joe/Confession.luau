--!strict
-- THE 2011 CONFESSION: short-range key grab. On a real server hit both are held in place (nobody is moved) while
-- the two participants watch the fictional spacecraft scene locally; then the authoritative damage lands.
-- Both are shielded from third parties during it. Death, disconnect or interruption frees the victim.
-- Fx: Windup | Miss | Begin(victim, duration, caseohVariant) | Return(victim) | Finish(victim) | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Confession

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		s.Fx("Windup")
		if not s.Wait(C.Windup) then
			return
		end
		local victim: Cast.Entity? = nil
		local size = Vector3.new(C.Size[1], C.Size[2], C.Size[3])
		for _, e in CombatService.QueryBox(ent, C.GrabReach / 2 + 0.5, size, nil, C.GrabReach + 2) do
			if Cast.Eligible(e) then
				victim = e
				break
			end
		end
		if not victim then
			s.Fx("Miss")
			s.Wait(C.MissRecovery)
			return
		end
		local v: Cast.Entity = victim
		local released = false
		local function release()
			if released then
				return
			end
			released = true
			v.Protected = false
			ent.Protected = false
			for _, e in { v, ent } do
				if e.Root.Parent then
					e.Root.Anchored = false
				end
			end
			if v.Alive and v.State == "Grabbed" then
				CombatService.SetState(v, "Idle")
			end
		end
		s.OnCleanup(release)
		CombatService.SetState(v, "Grabbed")
		for _, e in { v, ent } do
			e.Root.AssemblyLinearVelocity = Vector3.zero
			e.Root.Anchored = true
			e.Protected = true
		end
		local variant = C.CaseOhVariant and v.Streamer ~= nil and (v.Streamer :: any).Id == "caseoh"
		s.Fx("Begin", v.Model, C.Cinematic, variant)
		local t0 = os.clock()
		while os.clock() - t0 < C.Cinematic do
			-- the shield ignores state changes, so only death/removal can end this early
			if not s.Wait(0.1) or not v.Alive or not v.Model.Parent then
				return
			end
		end
		release()
		s.Fx("Return", v.Model)
		local dir = Cast.Flat(v.Root.Position - ent.Root.Position, CombatService.FlatLook(ent.Root))
		local r = CombatService.ApplyHit(ent, v, {
			Base = ability.Hits[1],
			Bonus = s.Bonus,
			Direction = dir,
			Kind = ability.Id,
			Uncounterable = true,
			Strength = 2,
			Ragdoll = C.Ragdoll,
			Velocity = dir * C.Knockback + Vector3.new(0, 18, 0),
			PushTime = 0.35,
		})
		if r.Killed then
			s.Fx("Finish", v.Model)
		end
		s.Wait(C.Recovery)
	end)
end
