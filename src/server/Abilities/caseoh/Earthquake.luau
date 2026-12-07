--!strict
-- EARTHQUAKE (key 1): close-range ground stomp. Long visible wind-up (foot rises for Windup seconds) so opponents
-- can dash out; at the exact stomp frame every grounded enemy inside Radius is hit ONCE (one pass over a set),
-- ragdolled and knocked outward. Blockers block it like any ground attack (the hit direction is radial, so only a
-- blocker facing the stomp blocks). Interrupting the caster (stun/ragdoll/death) cancels it before the stomp.
local CombatService = require("../../Combat/CombatService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.CaseOh.Earthquake
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", cfg.Windup + cfg.Recovery + 0.5)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- single snapshot: no double application
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup")
		task.wait(cfg.Windup)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		local origin = ent.Root.Position
		local floorY = CombatService.FloorUnder(ent) or (origin.Y - 3)
		fx("Ability", ent.Model, id, "Stomp", Vector3.new(origin.X, floorY, origin.Z), cfg.Radius)
		for _, target in CombatService.All() do
			if target ~= ent and target.Alive then
				local off = target.Root.Position - origin
				local flat = Vector3.new(off.X, 0, off.Z)
				if flat.Magnitude <= cfg.Radius and math.abs(off.Y) <= cfg.MaxHeight then
					local dir = if flat.Magnitude > 1e-3
						then flat.Unit
						else CombatService.FlatLook(ent.Root)
					local falloff = 1 - 0.4 * flat.Magnitude / cfg.Radius
					CombatService.ApplyHit(ent, target, {
						Base = ability.Hits[1],
						Bonus = bonus,
						Direction = dir,
						Kind = id,
						Strength = 1.3,
						Ragdoll = cfg.Ragdoll,
						Velocity = dir * cfg.Knockback * falloff + Vector3.new(0, cfg.Lift, 0),
						PushTime = 0.3,
					})
				end
			end
		end
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				CFrame.new(origin),
				Vector3.new(cfg.Radius * 2, 6, cfg.Radius * 2),
				CombatService.FlatLook(ent.Root),
				1
			)
		end
		task.wait(cfg.Recovery)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end
