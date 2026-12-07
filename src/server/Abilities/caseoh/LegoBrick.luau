--!strict
-- 1x1 LEGO BRICK (key 3): defensive counter. He braces for Window seconds. The FIRST eligible melee hit in that window
-- is negated, the attacker is held in place, he turns, winds up and delivers one devastating punch (25 damage,
-- guard break, ragdoll, big knockback). Nothing in the window = the stance drops and a short punishable recovery follows.
-- Eligibility (documented): the hit has an attacker within TRIGGER_RANGE, is not Uncounterable (ApplyHit skips those:
-- ultimates, in-progress grabs), the attacker is not awakened (awakened moves are never countered by the normal
-- moveset), is not a projectile ability, and was not countered by a Lego Brick within the last ChainImmunity seconds
-- (no counter chains). Multiple attackers cannot trigger duplicate sequences (only the first trigger is honoured).
local CombatService = require("../../Combat/CombatService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local TRIGGER_RANGE = 14
local PROJECTILE_PREFIXES = { "the_final_goal", "i_got_a_gun" }
local immune: { [CombatService.Entity]: number } = setmetatable({}, { __mode = "k" }) :: any

local function counterable(kind: string): boolean
	for _, prefix in PROJECTILE_PREFIXES do
		if string.sub(kind, 1, #prefix) == prefix then
			return false
		end
	end
	return string.sub(kind, 1, 8) ~= "lego_bri" -- no counter-vs-counter recursion
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.CaseOh.Lego
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent)
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	local triggeredBy: CombatService.Entity? = nil
	local armed = true
	CombatService.SetCounter(ent, function(attacker, spec)
		if not armed or triggeredBy or not alive() or not attacker.Alive or attacker.Awakened then
			return false
		end
		if not counterable(spec.Kind) then
			return false
		end
		if (attacker.Root.Position - ent.Root.Position).Magnitude > TRIGGER_RANGE then
			return false
		end
		if (immune[attacker] or 0) > CombatService.Now() then
			return false
		end
		triggeredBy = attacker
		armed = false
		immune[attacker] = CombatService.Now() + cfg.ChainImmunity
		return true -- negate: no damage, no hitstun
	end)
	local function disarm()
		armed = false
		CombatService.SetCounter(ent, nil)
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Stance")
		local t0 = os.clock()
		while os.clock() - t0 < cfg.Window and not triggeredBy and alive() do
			task.wait(0.03)
		end
		disarm()
		local attacker = triggeredBy
		if not attacker then
			if alive() then
				fx("Ability", ent.Model, id, "Fail")
				task.wait(cfg.Recovery) -- punishable
			end
			if ent.Seq == seq and ent.State == "Casting" then
				CombatService.SetState(ent, "Idle")
			end
			fx("Ability", ent.Model, id, "End")
			return
		end

		-- Triggered: hold the attacker, turn toward them, wind back, punch.
		fx("Ability", ent.Model, id, "Trigger", attacker.Model)
		CombatService.SetState(attacker, "Stunned", cfg.PunchDelay + 0.15)
		local from = ent.Root.Position
		local to = Vector3.new(attacker.Root.Position.X, from.Y, attacker.Root.Position.Z)
		if (to - from).Magnitude > 0.5 then
			CombatService.TakeControl(ent)
			ent.Root.CFrame = CFrame.lookAt(from, to)
		end
		task.wait(cfg.PunchDelay)
		if not alive() or not attacker.Alive then
			CombatService.ReleaseControl(ent)
			if ent.Seq == seq and ent.State == "Casting" then
				CombatService.SetState(ent, "Idle")
			end
			fx("Ability", ent.Model, id, "End")
			return
		end
		local dirv = Vector3.new(
			attacker.Root.Position.X - ent.Root.Position.X,
			0,
			attacker.Root.Position.Z - ent.Root.Position.Z
		)
		local dir = if dirv.Magnitude > 1e-3 then dirv.Unit else CombatService.FlatLook(ent.Root)
		local result = CombatService.ApplyHit(ent, attacker, {
			Base = ability.Hits[1],
			Bonus = bonus,
			Direction = dir,
			Kind = id .. "_punch",
			Strength = 2,
			GuardBreak = true,
			Uncounterable = true,
			Ragdoll = cfg.Ragdoll,
			Velocity = dir * cfg.Knockback + Vector3.new(0, cfg.Lift, 0),
			PushTime = 0.4,
		})
		fx("Ability", ent.Model, id, "Punch", attacker.Root.Position, attacker.Model, result.Hit)
		task.wait(cfg.Recovery * 0.6)
		CombatService.ReleaseControl(ent)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end
