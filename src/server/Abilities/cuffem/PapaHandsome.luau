--!strict
-- SMILE IF YOU THINK PAPA HANDSOME (awakened 3): a long, readable windup (adjust glasses, remove them, tilt), then a
-- monster-smile reveal that frightens opponents inside a frontal cone (brief, capped, followed by immunity, so no
-- fear loops), then a double-handed shockwave strike (30, ragdoll) on opponents inside a shorter cone. Opponents can
-- step out of the cone or behind him at any point before the reveal resolves. Glasses are restored on every exit
-- (presentation handles the restore from the End/Abort event; there is no server-side state to leak).
local CombatService = require("../../Combat/CombatService")
local CuffemService = require("../../Combat/CuffemService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local function inCone(
	ent: CombatService.Entity,
	v: CombatService.Entity,
	length: number,
	halfDeg: number
): boolean
	local off = v.Root.Position - ent.Root.Position
	local flat = Vector3.new(off.X, 0, off.Z)
	if flat.Magnitude > length or math.abs(off.Y) > 10 then
		return false
	end
	if flat.Magnitude < 1.5 then
		return true
	end
	return CombatService.FlatLook(ent.Root):Dot(flat.Unit) >= math.cos(math.rad(halfDeg))
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Cuffem.Papa
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		c.Emit("Approach") -- "Smile if you think Papa handsome" (looks harmless on purpose)
		if not Common.Wait(c, cfg.Approach) then
			return c.Finish(false)
		end
		c.Emit("GlassesOff") -- main visual buildup
		if not Common.Wait(c, cfg.GlassesRemove) then
			return c.Finish(false)
		end
		c.Emit("Reveal", cfg.ConeLength, cfg.ConeHalfAngleDeg)
		if not Common.Wait(c, cfg.Reveal) then
			return c.Finish(false)
		end
		-- fear pulse
		c.Emit("FearPulse")
		for _, v in CombatService.All() do
			if v ~= ent and v.Alive and inCone(ent, v, cfg.ConeLength, cfg.ConeHalfAngleDeg) then
				CuffemService.Fear(ent, v, cfg.FearTime)
			end
		end
		CombatService.Push(ent, Vector3.zero, 0.01, true)
		if not Common.Wait(c, cfg.StrikeDelay) then
			return c.Finish(false)
		end
		-- double-handed strike
		local look = CombatService.FlatLook(ent.Root)
		c.Emit("Strike", ent.Root.Position + look * 4)
		for _, v in CombatService.All() do
			if v ~= ent and v.Alive and inCone(ent, v, cfg.StrikeLength, cfg.ConeHalfAngleDeg) then
				local dir = Common.DirTo(ent, v.Root.Position)
				CombatService.ApplyHit(ent, v, {
					Base = hits[1],
					Bonus = c.Bonus,
					Direction = dir,
					Kind = c.Id .. "_strike",
					Strength = 2.0,
					Ragdoll = cfg.StrikeRagdoll,
					Velocity = dir * cfg.StrikeKnockback + Vector3.new(0, cfg.StrikeLift, 0),
					PushTime = 0.35,
					Uncounterable = true,
				})
			end
		end
		c.Emit("GlassesOn")
		Common.Wait(c, cfg.Recovery)
		c.Finish(false)
	end)
end
