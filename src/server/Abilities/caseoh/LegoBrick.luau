--!strict
-- 1x1 LEGO BRICK (key 3): defensive counter. He braces for Window seconds. The first eligible melee hit starts the
-- sequence: that hit is negated, the attacker is held, and CaseOh SIZES UP. EVERY eligible attacker who swings at him
-- from then until the brick lands is negated and held too, and then a giant 1x1 brick drops on all of them at once
-- (25 damage each, guard break, ragdoll, big knockback). CaseOh takes no damage at all from the trigger to the end.
-- Nothing in the window = the stance drops and a short punishable recovery follows.
-- Eligibility: the attacker is within TRIGGER_RANGE, the hit is not Uncounterable (ApplyHit skips those: in-progress
-- grabs), is not a projectile ability or a Lego Brick, and the attacker was not bricked in the last ChainImmunity s.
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

	local victims: { CombatService.Entity } = {}
	local armed = true
	local baseScale = ent.Model:GetScale()
	local function setScale(k: number)
		pcall(function()
			ent.Model:ScaleTo(baseScale * k)
		end)
	end
	local function holdVictim(v: CombatService.Entity)
		table.insert(victims, v)
		immune[v] = CombatService.Now() + cfg.ChainImmunity
		CombatService.SetState(v, "Stunned", cfg.PunchDelay + cfg.SizeUp + cfg.BrickFall + 0.6)
	end
	CombatService.SetCounter(ent, function(attacker, spec)
		if not armed or not alive() or not attacker.Alive or table.find(victims, attacker) then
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
		holdVictim(attacker)
		ent.InvulnUntil = math.huge -- nobody damages him from the first trigger to the end of the move
		return true -- negate: no damage, no hitstun
	end)
	local function finish()
		armed = false
		CombatService.SetCounter(ent, nil)
		ent.InvulnUntil = 0
		setScale(1)
		CombatService.ReleaseControl(ent)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Stance")
		local t0 = os.clock()
		while os.clock() - t0 < cfg.Window and #victims == 0 and alive() do
			task.wait(0.03)
		end
		if #victims == 0 then
			armed = false
			CombatService.SetCounter(ent, nil)
			if alive() then
				fx("Ability", ent.Model, id, "Fail")
				task.wait(cfg.Recovery) -- punishable
			end
			finish()
			return
		end

		-- Triggered: he turns to the first attacker and sizes up; late attackers are caught by the counter meanwhile.
		fx("Ability", ent.Model, id, "Trigger", victims[1].Model)
		fx("Ability", ent.Model, id, "SizeUp", cfg.PunchDelay + cfg.SizeUp, cfg.SizeScale)
		local from = ent.Root.Position
		local first = victims[1].Root.Position
		CombatService.TakeControl(ent)
		if (Vector3.new(first.X, from.Y, first.Z) - from).Magnitude > 0.5 then
			ent.Root.CFrame = CFrame.lookAt(from, Vector3.new(first.X, from.Y, first.Z))
		end
		local grow = cfg.PunchDelay + cfg.SizeUp
		local g0 = os.clock()
		while os.clock() - g0 < grow and ent.Alive and ent.Seq == seq do
			local u = math.clamp((os.clock() - g0) / grow, 0, 1)
			setScale(1 + (cfg.SizeScale - 1) * u * u * (3 - 2 * u))
			task.wait(0.04)
		end
		armed = false -- the brick is falling: no more joiners
		if not alive() then
			finish()
			return
		end
		-- the brick drops on every held attacker at once
		local targets: { CombatService.Entity } = {}
		for _, v in victims do
			if v.Alive then
				table.insert(targets, v)
				fx("Ability", ent.Model, id, "Brick", v.Root.Position, v.Model)
			end
		end
		task.wait(cfg.BrickFall)
		if alive() then
			for _, v in targets do
				if v.Alive then
					local dirv = Vector3.new(
						v.Root.Position.X - ent.Root.Position.X,
						0,
						v.Root.Position.Z - ent.Root.Position.Z
					)
					local dir = if dirv.Magnitude > 1e-3
						then dirv.Unit
						else CombatService.FlatLook(ent.Root)
					local result = CombatService.ApplyHit(ent, v, {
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
					fx("Ability", ent.Model, id, "Punch", v.Root.Position, v.Model, result.Hit)
				end
			end
		end
		task.wait(cfg.Recovery * 0.6)
		finish()
	end)
end
