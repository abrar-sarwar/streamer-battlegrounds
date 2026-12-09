--!strict
-- DEAL WITH THE CONSEQUENCES (key 3): taunting counter stance. For Config.Cuffem.Consequences.Window seconds the FIRST
-- eligible melee hit on him is negated (he takes no damage); after a dramatic pause he retaliates with a right hook,
-- two body punches and an uppercut that ragdolls (7 + 5 + 6 + 10 = 28). Eligibility (documented): attacker within
-- TriggerRange, hit not Uncounterable (the core skips those), not a projectile/zone/poison, attacker not countered by
-- this ability in the last ChainImmunity seconds (no loops). Only the first trigger is honoured. A whiff is a 0.8 s
-- punishable recovery and the stance never grants invulnerability beyond the one negated hit.
local CombatService = require("../../Combat/CombatService")
local CuffemService = require("../../Combat/CuffemService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local NOT_COUNTERABLE_PREFIX = {
	"deal_with_consequences",
	"toxic_poison",
	"soundboard",
	"the_final_goal",
	"i_got_a_gun",
	"broken_chair",
	"firework_frenzy",
	"dance_domain",
	"ultimate",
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
	local cfg = Config.Cuffem.Consequences
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits
	local boost = 1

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
				c.Emit("Fail") -- looks confused / frustrated
				Common.Wait(c, cfg.FailRecovery) -- punishable
			end
			return c.Finish(false)
		end

		boost = CuffemService.ConsumeCounterBoost(ent)
		c.Emit("Trigger", attacker.Model) -- the incoming punch visibly snaps his head back
		local total = cfg.Pause + cfg.GapHook + cfg.GapBody + cfg.GapBody2 + cfg.GapUpper + 0.4
		CombatService.SetState(
			attacker,
			"Stunned",
			math.min(total, Config.Safety.MaxStunTime - 0.2)
		)
		CombatService.TakeControl(ent)
		Common.Face(ent, attacker.Root.Position)
		Common.KeepAlive(c, 4)
		c.Emit("Pause") -- "...and deal with the consequences after."
		if not Common.Wait(c, cfg.Pause) or not attacker.Alive then
			return c.Finish(false)
		end

		local function strike(i: number, kind: string, spec: { [string]: any })
			local dir = Common.DirTo(ent, attacker.Root.Position)
			Common.Face(ent, attacker.Root.Position)
			CombatService.Push(ent, dir * 22, 0.1, true)
			c.Emit(kind, attacker.Model)
			local s: any = {
				Base = hits[i],
				Bonus = c.Bonus,
				Direction = dir,
				Kind = c.Id .. "_" .. kind:lower(),
				Strength = 1.0 + 0.3 * i,
				Uncounterable = true,
			}
			for k, v in spec do
				s[k] = v
			end
			CombatService.ApplyHit(ent, attacker, s)
		end
		local stun = 0.55
		strike(1, "Hook", {
			Hitstun = stun,
			Velocity = Common.DirTo(ent, attacker.Root.Position) * 10,
			PushTime = 0.1,
		})
		if not Common.Wait(c, cfg.GapHook) or not attacker.Alive then
			return c.Finish(false)
		end
		strike(2, "Body1", { Hitstun = stun })
		if not Common.Wait(c, cfg.GapBody) or not attacker.Alive then
			return c.Finish(false)
		end
		strike(3, "Body2", { Hitstun = stun })
		if not Common.Wait(c, cfg.GapBody2 + cfg.GapUpper) or not attacker.Alive then
			return c.Finish(false)
		end
		local dir = Common.DirTo(ent, attacker.Root.Position)
		strike(4, "Upper", {
			Ragdoll = cfg.UpperRagdoll,
			Velocity = dir * cfg.UpperKnockback * boost + Vector3.new(0, cfg.UpperLift, 0),
			PushTime = 0.4,
		})
		Common.Wait(c, cfg.Recovery)
		c.Finish(false)
	end)
end
