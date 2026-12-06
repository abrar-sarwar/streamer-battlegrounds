--!strict
-- PRIMAL BARK (key 2): three increasingly intense barks in a forward area. Barks 1-2 give brief hitstun
-- (shorter than the gap between barks, so no stun-lock); bark 3 breaks guard and launches.
-- Damage budget: streamers/ishow_speed (2 + 3 + 7 = 12). Interrupting the caster (stun/ragdoll) cancels it.
local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.3
local BARK_GAP = 0.42
local AREA_FORWARD = 8
local AREA_SIZE = Vector3.new(13, 6, 15)
local RANGE = 16
local RECOVERY = 0.45

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- one snapshot for all three barks
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup")
		task.wait(WINDUP)
		for i = 1, 3 do
			if not alive() then
				fx("Ability", ent.Model, id, "End")
				return
			end
			local look = CombatService.FlatLook(ent.Root)
			fx("Ability", ent.Model, id, "Bark", i)
			task.wait(0.12) -- shout reaches the area
			if not alive() then
				fx("Ability", ent.Model, id, "End")
				return
			end
			local final = i == 3
			for _, victim in CombatService.QueryBox(ent, AREA_FORWARD, AREA_SIZE, nil, RANGE) do
				CombatService.ApplyHit(ent, victim, {
					Base = hits[i],
					Bonus = bonus,
					Direction = look,
					Kind = id .. "_" .. i,
					Strength = if final then 1.4 else 0.5,
					Hitstun = if final then nil else 0.3,
					Ragdoll = if final then 1.1 else nil,
					GuardBreak = final,
					Velocity = if final then look * 62 + Vector3.new(0, 20, 0) else look * 9,
					PushTime = if final then 0.3 else 0.12,
					Brake = not final,
				})
			end
			if final and CombatService.OnBoxImpact then
				CombatService.OnBoxImpact(
					ent.Root.CFrame * CFrame.new(0, 0, -AREA_FORWARD),
					AREA_SIZE,
					look,
					1
				)
			end
			if not final then
				task.wait(BARK_GAP - 0.12)
			end
		end
		task.wait(RECOVERY)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end
