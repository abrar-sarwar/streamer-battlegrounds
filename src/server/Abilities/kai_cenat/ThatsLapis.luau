--!strict
-- THAT'S LAPIS! (key 3): counter stance. For Config.Kai.Lapis.Window seconds the FIRST eligible melee hit on him is
-- negated; he turns, smashes the lapis block into the attacker (12) and follows with a jumping dropkick (13) that
-- ragdolls. Eligibility (documented): attacker within TriggerRange, hit not Uncounterable (core skips those), not a
-- projectile/zone ability, not a Lapis hit, attacker not countered by Lapis in the last ChainImmunity seconds (no
-- loops). Only the first trigger is honoured (no duplicate sequences). A whiff is a punishable recovery; the stance
-- never grants invulnerability beyond the negated hit.
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local NOT_COUNTERABLE_PREFIX = {
	"the_final_goal",
	"i_got_a_gun",
	"broken_chair",
	"firework_frenzy",
	"dance_domain",
	"thats_lapis",
}
local immune: { [CombatService.Entity]: number } = setmetatable({}, { __mode = "k" }) :: any

local function counterable(kind: string): boolean
	for _, p in NOT_COUNTERABLE_PREFIX do
		if string.sub(kind, 1, #p) == p then
			return false
		end
	end
	return true
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Lapis
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	local triggeredBy: CombatService.Entity? = nil
	local armed = true
	CombatService.SetCounter(ent, function(attacker, spec)
		if not armed or triggeredBy or not c.Alive() or not attacker.Alive then
			return false
		end
		if not counterable(spec.Kind) then
			return false
		end
		if (attacker.Root.Position - ent.Root.Position).Magnitude > cfg.TriggerRange then
			return false
		end
		if (immune[attacker] or 0) > CombatService.Now() then
			return false
		end
		triggeredBy = attacker
		armed = false
		immune[attacker] = CombatService.Now() + cfg.ChainImmunity
		return true
	end)
	local function disarm()
		armed = false
		CombatService.SetCounter(ent, nil)
	end

	task.spawn(function()
		c.Emit("Stance")
		local t0 = os.clock()
		while os.clock() - t0 < cfg.Window and not triggeredBy and c.Alive() do
			task.wait(0.03)
		end
		disarm()
		local attacker = triggeredBy
		if not attacker then
			if c.Alive() then
				c.Emit("Fail")
				Common.Wait(c, cfg.FailRecovery) -- punishable
			end
			return c.Finish(false)
		end

		c.Emit("Trigger", attacker.Model)
		CombatService.SetState(
			attacker,
			"Stunned",
			cfg.TurnTime + cfg.SmashDelay + cfg.DropkickDelay + 0.2
		)
		CombatService.TakeControl(ent)
		Common.Face(ent, attacker.Root.Position)
		if not Common.Wait(c, cfg.TurnTime + cfg.SmashDelay) or not attacker.Alive then
			return c.Finish(false)
		end
		local dir = Common.DirTo(ent, attacker.Root.Position)
		c.Emit("Smash", attacker.Root.Position, attacker.Model)
		CombatService.ApplyHit(ent, attacker, {
			Base = hits[1],
			Bonus = c.Bonus,
			Direction = dir,
			Kind = c.Id .. "_smash",
			Strength = 1.6,
			Uncounterable = true,
			Hitstun = cfg.DropkickDelay + 0.25,
		})
		if not Common.Wait(c, cfg.DropkickDelay) or not attacker.Alive then
			return c.Finish(false)
		end
		dir = Common.DirTo(ent, attacker.Root.Position)
		Common.Face(ent, attacker.Root.Position)
		c.Emit("Dropkick", attacker.Model)
		CombatService.Push(ent, dir * 40 + Vector3.new(0, 14, 0), 0.14)
		task.wait(0.12)
		CombatService.ApplyHit(ent, attacker, {
			Base = hits[2],
			Bonus = c.Bonus,
			Direction = dir,
			Kind = c.Id .. "_dropkick",
			Strength = 2.2,
			Uncounterable = true,
			Ragdoll = cfg.DropkickRagdoll,
			Velocity = dir * cfg.DropkickKnockback + Vector3.new(0, cfg.DropkickLift, 0),
			PushTime = 0.4,
		})
		Common.Wait(c, cfg.Recovery)
		c.Finish(true)
	end)
end
