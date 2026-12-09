--!strict
-- SOUNDBOARD (key 2): Cuffem stays planted, pulls out a physical soundboard, mashes escalating sonic pulses (each a
-- validated flat-radius hitbox that grows toward Config.Cuffem.Soundboard.Radius) and ends with a bass-heavy final
-- pulse that ragdolls. 4 + 4 + 4 + 10 = 22; a per-target tally enforces the damage cap. Cosmetic particles never
-- damage anyone. Escapable: leaving the radius before a pulse resolves avoids it.
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Cuffem.Soundboard
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits
	local dealt: { [CombatService.Entity]: number } = {}

	local function pulse(radius: number, dmg: number, kind: string, final: boolean)
		local origin = ent.Root.Position
		for _, v in Common.InRadius(ent, origin, math.min(radius, cfg.Radius), 8) do
			local room = cfg.DamageCapPerTarget - (dealt[v] or 0)
			local base = math.min(dmg, room)
			if base > 0 and CombatService.Now() >= v.InvulnUntil then
				dealt[v] = (dealt[v] or 0) + base
				local dir = Common.DirTo(ent, v.Root.Position)
				if final then
					CombatService.ApplyHit(ent, v, {
						Base = base,
						Bonus = c.Bonus,
						Direction = dir,
						Kind = kind,
						Strength = 2.0,
						Ragdoll = cfg.FinalRagdoll,
						Velocity = dir * cfg.FinalKnockback + Vector3.new(0, cfg.FinalLift, 0),
						PushTime = 0.35,
						Uncounterable = true,
					})
				else
					CombatService.ApplyHit(ent, v, {
						Base = base,
						Bonus = c.Bonus,
						Direction = dir,
						Kind = kind,
						Strength = 0.8,
						Hitstun = cfg.PulseHitstun,
						Velocity = dir * 14,
						PushTime = 0.1,
						Brake = true,
					})
				end
			end
		end
	end

	task.spawn(function()
		c.Emit("Reveal")
		if not Common.Wait(c, cfg.Reveal) then
			return c.Finish(false)
		end
		for i = 1, cfg.Pulses do
			local radius = cfg.PulseRadii[i] or cfg.Radius
			c.Emit("Pulse", i, radius) -- button i lights up, ring expands to `radius`
			pulse(radius, hits[i], c.Id .. "_pulse" .. i, false)
			if not Common.Wait(c, cfg.PulseGap) then
				return c.Finish(false)
			end
		end
		c.Emit("FinalWind")
		if not Common.Wait(c, cfg.FinalWind) then
			return c.Finish(false)
		end
		c.Emit("Final", cfg.Radius, ent.Root.Position)
		pulse(cfg.Radius, hits[4], c.Id .. "_final", true)
		c.Emit("Laugh")
		Common.Wait(c, cfg.Recovery)
		c.Finish(false)
	end)
end
