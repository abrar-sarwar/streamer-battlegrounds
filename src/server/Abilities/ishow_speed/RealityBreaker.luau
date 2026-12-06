--!strict
-- REALITY BREAKER (Awakened key 2): ~0.55s visible charge (glow + ground cracks), then a wide reality-crack
-- shockwave in front (~16 studs deep) that breaks guard, launches and ragdolls everything inside once.
-- Single hit of 25. Dodgeable during the charge; whiffs recover for ~0.6s either way.
local CombatService = require("../../Combat/CombatService")

local CHARGE = 0.55
local RECOVERY = 0.6
local BOX_FORWARD = 8
local BOX_SIZE = Vector3.new(14, 8, 16) -- covers 0..16 studs ahead
local MAX_RANGE = 17

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 3)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent)
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Charge")
		task.wait(CHARGE)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end

		local look = CombatService.FlatLook(ent.Root)
		local victims = CombatService.QueryBox(ent, BOX_FORWARD, BOX_SIZE, nil, MAX_RANGE) -- once per victim
		fx("Ability", ent.Model, id, "Break")
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				ent.Root.CFrame * CFrame.new(0, 0, -BOX_FORWARD),
				BOX_SIZE,
				look,
				1.5
			)
		end
		for _, v in victims do
			CombatService.ApplyHit(ent, v, {
				Base = hits[1],
				Bonus = bonus,
				Direction = look,
				Kind = id,
				GuardBreak = true,
				Ragdoll = 1.4,
				Velocity = look * 65 + Vector3.new(0, 24, 0),
				PushTime = 0.3,
				Strength = 1.8,
			})
		end

		task.wait(RECOVERY)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end
