--!strict
-- EARTHQUAKE (key 1): he crouches, leaps and slams the ground, a mini earthquake around the landing spot. Fast: the
-- whole windup is Config.CaseOh.Earthquake.Windup (0.45 s) with a visible crouch tell. At impact every grounded enemy
-- inside Radius is hit ONCE (a set pass), ragdolled and knocked outward.
-- COMBO: landing the 4th M1 hit (finisher, uppercut or downslam) opens a ComboWindow; an Earthquake started inside it
-- deals ComboDamageMult x damage and knocks enemies much farther. Blockers block it like any ground attack.
-- Interrupting the caster (stun/ragdoll/death) cancels it; he is hittable throughout.
local CombatService = require("../../Combat/CombatService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

-- keyed by the character Model: the Hit event is delivered through a BindableEvent, which hands listeners a COPY of
-- the entity table, so an Entity key would never match.
local lastFinisher: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local FINISHERS = { M1_4 = true, Uppercut = true, Downslam = true }
CombatService.Hit.Event:Connect(
	function(attacker: CombatService.Entity?, _t: any, spec: any, result: any)
		if attacker and FINISHERS[spec.Kind] and result.Hit and not result.Blocked then
			lastFinisher[attacker.Model] = CombatService.Now()
		end
	end
)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.CaseOh.Earthquake
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", cfg.Windup + cfg.Recovery + 0.6)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- single snapshot: no double application
	local id: string = ability.Id
	local fx = CombatService.Fx
	local combo = CombatService.Now() - (lastFinisher[ent.Model] or -1e9) <= cfg.ComboWindow
	lastFinisher[ent.Model] = nil -- one boosted use per finisher

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup", combo)
		CombatService.TakeControl(ent)
		task.wait(cfg.Crouch)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		CombatService.Push(ent, Vector3.new(0, cfg.JumpSpeed, 0), 0.12) -- leap
		task.wait(0.14)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		CombatService.Push(ent, Vector3.new(0, -cfg.SlamSpeed, 0), 0.2) -- slam down
		local t0 = os.clock()
		local want = cfg.Windup - cfg.Crouch - 0.14
		while alive() and os.clock() - t0 < want do
			local floorY = CombatService.FloorUnder(ent)
			if floorY and ent.Root.Position.Y - floorY < 3.6 and os.clock() - t0 > 0.04 then
				break
			end
			task.wait()
		end
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		-- stop dead on the ground: a lingering downward mover would drive him through the floor and fling him up
		CombatService.Push(ent, Vector3.zero, 0.08, true)
		ent.Root.AssemblyLinearVelocity = Vector3.zero
		local radius: number = if combo then cfg.ComboRadius else cfg.Radius
		local maxHeight: number = if combo then cfg.ComboHeight else cfg.MaxHeight
		local origin = ent.Root.Position
		local floorY = CombatService.FloorUnder(ent) or (origin.Y - 3)
		fx(
			"Ability",
			ent.Model,
			id,
			"Stomp",
			Vector3.new(origin.X, floorY, origin.Z),
			radius,
			combo
		)
		local base: number = ability.Hits[1] * (if combo then cfg.ComboDamageMult else 1)
		for _, target in CombatService.All() do
			if target ~= ent and target.Alive then
				local off = target.Root.Position - origin
				local flat = Vector3.new(off.X, 0, off.Z)
				if flat.Magnitude <= radius and math.abs(off.Y) <= maxHeight then
					local dir = if flat.Magnitude > 1e-3
						then flat.Unit
						else CombatService.FlatLook(ent.Root)
					local falloff = 1 - 0.4 * flat.Magnitude / radius
					CombatService.ApplyHit(ent, target, {
						Base = base,
						Bonus = bonus,
						Direction = dir,
						Kind = id,
						Strength = if combo then 2 else 1.3,
						Ragdoll = if combo then cfg.ComboRagdoll else cfg.Ragdoll,
						Velocity = dir
								* (if combo then cfg.ComboKnockback else cfg.Knockback)
								* falloff
							+ Vector3.new(0, if combo then cfg.ComboLift else cfg.Lift, 0),
						PushTime = 0.3,
					})
				end
			end
		end
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				CFrame.new(origin),
				Vector3.new(radius * 2, 6, radius * 2),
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
