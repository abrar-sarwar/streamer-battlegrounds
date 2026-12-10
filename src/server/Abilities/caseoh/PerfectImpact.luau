--!strict
-- PERFECT IMPACT (key 4): timing-based heavy punch. First press starts a Config.CaseOh.Perfect.WindupLength wind-up
-- whose cue peaks at a SERVER-decided time. A second press of the same key resolves the punch: inside the perfect
-- window it is a PERFECT hit (24 dmg, guard break, long ragdoll, huge launch), anywhere else (early, late) or with no
-- second press it is the normal punch (12 dmg, moderate knockback). The client only ever sends "key 4 pressed"; the
-- server timestamps the press, credits at most LatencyCompMax of the player's measured one-way ping, and decides.
-- Only the first second press counts (no tap-spamming into the window). Perfect hits are counted per player.
local Players = game:GetService("Players")
local CombatService = require("../../Combat/CombatService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local PerfectImpact = {}
PerfectImpact.Counts = {} :: { [number]: number } -- userId -> successful perfect hits (for future mastery/achievements)

local MIN_SECOND_PRESS = 0.15 -- a bounced double-click on the first press is ignored

local function creditPerfect(ent: CombatService.Entity)
	local p = ent.Player
	if p then
		local n = (PerfectImpact.Counts[p.UserId] or 0) + 1
		PerfectImpact.Counts[p.UserId] = n
		p:SetAttribute("CaseOhPerfectHits", n)
	end
end
Players.PlayerRemoving:Connect(function(p)
	PerfectImpact.Counts[p.UserId] = nil
end)

local runner = function(ent: CombatService.Entity, ability: any, ctx: any)
	local cfg = Config.CaseOh.Perfect
	local slot: number = ctx.Slot
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent)
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	local t0 = CombatService.Now()
	local center = t0 + cfg.WindupLength
	local half = cfg.WindowMs / 2000
	local deadline = center + half + cfg.AutoResolve
	local pressedAt: number? = nil
	local resolved = false

	CombatService.SetInputHook(ent, function(s: number): boolean
		if s ~= slot then
			return false
		end
		if resolved or pressedAt then
			return true -- consumed: only the first second press counts
		end
		local now = CombatService.Now()
		if now - t0 < MIN_SECOND_PRESS then
			return true
		end
		local ping = if ent.Player then ent.Player:GetNetworkPing() else 0
		pressedAt = now - math.clamp(ping, 0, cfg.LatencyCompMax) -- credit latency, capped
		return true
	end)

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup", center, cfg.WindowMs / 1000)
		-- wait for the second press (or the end of the window)
		while alive() and not pressedAt and CombatService.Now() < deadline do
			task.wait(0.01)
		end
		resolved = true
		CombatService.SetInputHook(ent, nil)
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		local perfect = pressedAt ~= nil and math.abs((pressedAt :: number) - center) <= half
		if not perfect then
			-- normal punch: wait until the wind-up has coiled (early presses still finish the animation)
			local wait = (t0 + cfg.WindupLength * 0.85) - CombatService.Now()
			if wait > 0 then
				task.wait(wait)
			end
		end
		if not alive() then
			fx("Ability", ent.Model, id, "End")
			return
		end
		local look = CombatService.FlatLook(ent.Root)
		CombatService.Push(ent, look * 40, 0.14, true) -- step into the punch
		task.wait(0.15)
		local hitAny = false
		if alive() then
			-- the punch is a wide arc: EVERYONE in front of him is hit, and each victim is thrown away from him
			local arc = if perfect then cfg.PerfectArc else cfg.NormalArc
			local size = Vector3.new(arc[1], arc[2], arc[3])
			local forward = cfg.Reach + (if perfect then 2.5 else 0)
			for _, v in CombatService.QueryBox(ent, forward, size, nil, cfg.ArcRange) do
				local off = Vector3.new(
					v.Root.Position.X - ent.Root.Position.X,
					0,
					v.Root.Position.Z - ent.Root.Position.Z
				)
				local away = if off.Magnitude > 0.1 then off.Unit else look
				local dir = (look + away).Unit
				local r = CombatService.ApplyHit(ent, v, {
					Base = if perfect then cfg.PerfectDamage else cfg.NormalDamage,
					Bonus = bonus,
					Direction = dir,
					Kind = id .. (if perfect then "_perfect" else "_normal"),
					Strength = if perfect then 2.2 else 1.2,
					GuardBreak = perfect,
					Ragdoll = if perfect then cfg.PerfectRagdoll else cfg.NormalRagdoll,
					Velocity = dir
							* (if perfect then cfg.PerfectKnockback else cfg.NormalKnockback)
						+ Vector3.new(0, if perfect then 26 else 8, 0),
					PushTime = if perfect then 0.5 else 0.3,
				})
				hitAny = hitAny or (r.Hit and not r.Blocked)
			end
			if perfect and hitAny then
				creditPerfect(ent)
			end
			fx(
				"Ability",
				ent.Model,
				id,
				if perfect then "Perfect" else "Normal",
				ent.Root.Position + look * cfg.Reach,
				hitAny
			)
		end
		task.wait(cfg.Recovery)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end

-- Registered by Register.luau as a plain function; the counter table is exposed for tests/achievements.
return setmetatable(PerfectImpact, {
	__call = function(_, ent: CombatService.Entity, ability: any, ctx: any)
		runner(ent, ability, ctx)
	end,
}) :: any
