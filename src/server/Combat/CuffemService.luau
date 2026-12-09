--!strict
-- Cuffem's server-side systems: the passive "Running My Mouth" (provocation), the reusable Fear and Poison statuses,
-- and the authoritative appearance form. Everything here is server-owned; clients only get Fx events and attributes
-- (CuffemForm = "Normal" | "Monster", CuffemBonus = bool). Hits are keyed by Model because Hit.Event hands
-- listeners entity copies.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatService = require("./CombatService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local Rules = require(Shared.Combat.CuffemRules)

local P = Config.Cuffem.Passive
local T = Config.Cuffem.Toxic
local ID = "cuffem"

type Rec = {
	Bonus: number,
	BonusUntil: number,
	CounterBoost: boolean,
	CooldownUntil: number,
	NearSince: number?,
	LastAttack: number,
	TauntSeq: number?, -- Seq of the entity when the provocation began
	TauntUntil: number,
	Variant: number,
	FearImmuneUntil: number,
	Override: string?, -- temporary presentation form during GANGSTA OR MONSTA?!
}

type Cloud = {
	Owner: Model,
	Origin: Vector3,
	Born: number,
	Ends: number,
	NextTick: number,
	Totals: { [Model]: number },
	Id: number,
}

local CuffemService = {}
local recs: { [Model]: Rec } = setmetatable({}, { __mode = "k" }) :: any
local clouds: { Cloud } = {}
local lastPoisonTick: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local cloudId = 0
local lastScan = 0

local function isCuffem(ent: CombatService.Entity): boolean
	return ent.Streamer ~= nil and ent.Streamer.Id == ID
end
CuffemService.IsCuffem = isCuffem

local function getRec(ent: CombatService.Entity): Rec
	local r = recs[ent.Model]
	if not r then
		r = {
			Bonus = 0,
			BonusUntil = 0,
			CounterBoost = false,
			CooldownUntil = 0,
			NearSince = nil,
			LastAttack = CombatService.Now(),
			TauntSeq = nil,
			TauntUntil = 0,
			Variant = 0,
			FearImmuneUntil = 0,
			Override = nil,
		}
		recs[ent.Model] = r
	end
	return r
end

-- The next offensive ability consumes the provocation bonus (never stacks, expires).
function CuffemService.ConsumeBonus(ent: CombatService.Entity): number
	local r = recs[ent.Model]
	if not r or not isCuffem(ent) then
		return 0
	end
	local b = if CombatService.Now() <= r.BonusUntil then r.Bonus else 0
	r.Bonus, r.BonusUntil = 0, 0
	ent.Model:SetAttribute("CuffemBonus", false)
	return b
end

-- DEAL WITH THE CONSEQUENCES asks for the extra counter knockback multiplier (1 = none).
function CuffemService.ConsumeCounterBoost(ent: CombatService.Entity): number
	local r = recs[ent.Model]
	if not r or not r.CounterBoost then
		return 1
	end
	local on = CombatService.Now() <= r.BonusUntil
	r.CounterBoost = false
	return if on then 1 + P.CounterKnockbackBonus else 1
end

function CuffemService.Reset(ent: CombatService.Entity)
	recs[ent.Model] = nil
	ent.Model:SetAttribute("CuffemBonus", false)
	ent.Model:SetAttribute("CuffemForm", "Normal")
end

-- Presentation-only appearance override (GANGSTA OR MONSTA?!). nil restores the authoritative form.
function CuffemService.SetFormOverride(ent: CombatService.Entity, form: string?)
	local r = getRec(ent)
	r.Override = form
	ent.Model:SetAttribute("CuffemForm", form or (if ent.Awakened then "Monster" else "Normal"))
	CombatService.Fx(
		"CuffemForm",
		ent.Model,
		form or (if ent.Awakened then "Monster" else "Normal")
	)
end

-- ───────────── Fear (reusable): short, capped, never stackable, brief immunity afterwards ─────────────
local FEAR_BLOCKED =
	{ Dead = true, Grabbed = true, Awakening = true, Cinematic = true, Ragdolled = true }
function CuffemService.Fear(
	source: CombatService.Entity,
	target: CombatService.Entity,
	requested: number
): number
	if target == source or not target.Alive or FEAR_BLOCKED[target.State] then
		return 0
	end
	local r = getRec(target)
	local t = CombatService.Now()
	local dur = Rules.FearDuration(requested, t, r.FearImmuneUntil)
	if dur <= 0 then
		return 0
	end
	r.FearImmuneUntil = t + dur + Config.Cuffem.Fear.ImmunityAfter
	CombatService.SetState(target, "Stunned", dur)
	CombatService.Fx("CuffemFear", target.Model, dur, source.Model)
	return dur
end

-- ───────────── Poison clouds (reusable zone): authoritative damage, presentation is client-side ─────────────
function CuffemService.SpawnCloud(owner: CombatService.Entity, origin: Vector3): number
	-- soft cap: the oldest cloud expires early so spam cannot pile up
	while #clouds >= T.MaxActiveClouds do
		local old = table.remove(clouds, 1)
		if old then
			CombatService.Fx("CuffemCloudEnd", old.Id)
		end
	end
	cloudId += 1
	local t = CombatService.Now()
	table.insert(clouds, {
		Owner = owner.Model,
		Origin = origin,
		Born = t,
		Ends = t + T.Duration,
		NextTick = t + T.TickInterval,
		Totals = setmetatable({}, { __mode = "k" }) :: any,
		Id = cloudId,
	})
	CombatService.Fx(
		"CuffemCloud",
		cloudId,
		origin,
		T.Duration,
		T.Radius,
		T.StartRadius,
		owner.Model
	)
	return cloudId
end

function CuffemService.ClearCloudsOf(model: Model)
	for i = #clouds, 1, -1 do
		if clouds[i].Owner == model then
			CombatService.Fx("CuffemCloudEnd", clouds[i].Id)
			table.remove(clouds, i)
		end
	end
end

local function tickClouds(t: number)
	for i = #clouds, 1, -1 do
		local c = clouds[i]
		if t >= c.Ends then
			CombatService.Fx("CuffemCloudEnd", c.Id)
			table.remove(clouds, i)
		elseif t >= c.NextTick then
			c.NextTick = t + T.TickInterval
			local radius = Rules.CloudRadius(t - c.Born)
			local owner = CombatService.Get(c.Owner)
			for model, e in CombatService.All() do
				if model ~= c.Owner and e.Alive and not (owner and e == owner) then
					local off = e.Root.Position - c.Origin
					if
						Vector3.new(off.X, 0, off.Z).Magnitude <= radius
						and math.abs(off.Y) <= radius * 0.6
						and CombatService.Now() >= e.InvulnUntil
						and e.State ~= "Dead"
					then
						-- overlapping clouds do not stack: one poison tick per victim per interval
						local last = lastPoisonTick[model] or -1
						if t - last >= T.TickInterval * 0.9 then
							local total = c.Totals[model] or 0
							local dmg, newTotal = Rules.PoisonTick(total, T.TickInterval, e.Health)
							if dmg > 0 then
								lastPoisonTick[model] = t
								c.Totals[model] = newTotal
								local behind = CombatService.FlatLook(e.Root) -- from behind: poison is never "blocked"
								CombatService.ApplyHit(owner, e, {
									Base = dmg,
									Bonus = 0,
									Direction = behind,
									Kind = "toxic_poison",
									Strength = 0,
									Uncounterable = true,
								})
								CombatService.Fx("CuffemPoisoned", model, c.Id)
							end
						end
					end
				end
			end
		end
	end
end

-- ───────────── Passive: Running My Mouth ─────────────
local function validTarget(me: CombatService.Entity, e: CombatService.Entity): boolean
	if e == me or not e.Alive or e.Model.Parent == nil then
		return false
	end
	if e.IsDummy and not RunService:IsStudio() then
		return false
	end
	if
		e.State == "Dead"
		or e.State == "Grabbed"
		or e.State == "Cinematic"
		or e.State == "Awakening"
	then
		return false
	end
	return CombatService.Now() >= e.InvulnUntil
end

local function cancelTaunt(ent: CombatService.Entity, r: Rec)
	if r.TauntSeq ~= nil then
		r.TauntSeq = nil
		r.TauntUntil = 0
		CombatService.Fx("CuffemProvokeCancel", ent.Model)
	end
end

local function scanPassive(ent: CombatService.Entity, r: Rec, t: number)
	-- finish a running provocation
	if r.TauntSeq ~= nil then
		if ent.Seq ~= r.TauntSeq and ent.State ~= "Attacking" then
			cancelTaunt(ent, r)
		elseif t >= r.TauntUntil then
			r.TauntSeq = nil
			r.Bonus = Rules.GrantBonus(r.Bonus)
			r.BonusUntil = t + P.BonusDuration
			r.CounterBoost = true
			ent.Model:SetAttribute("CuffemBonus", true)
			CombatService.Fx("CuffemProvokeDone", ent.Model)
		end
		return
	end
	-- expire an unused bonus
	if r.Bonus > 0 and t > r.BonusUntil then
		r.Bonus, r.CounterBoost = 0, false
		ent.Model:SetAttribute("CuffemBonus", false)
	end
	local busy = ent.State ~= "Idle" or ent.Awakened
	local near = false
	if not busy then
		for _, e in CombatService.All() do
			if
				validTarget(ent, e)
				and (e.Root.Position - ent.Root.Position).Magnitude <= P.StandRange
			then
				near = true
				break
			end
		end
	end
	if near then
		r.NearSince = r.NearSince or t
	else
		r.NearSince = nil
	end
	if Rules.CanProvoke(P.Enabled, t, r.LastAttack, r.NearSince, r.CooldownUntil, busy) then
		r.CooldownUntil = t + P.Cooldown
		r.NearSince = nil
		r.Variant = r.Variant % 4 + 1
		CombatService.SetState(ent, "Attacking", P.TauntTime)
		ent.NextM1At = t + P.TauntTime
		r.TauntSeq = ent.Seq
		r.TauntUntil = t + P.TauntTime
		CombatService.Fx("CuffemProvoke", ent.Model, P.TauntTime, r.Variant)
	end
end

CombatService.Hit.Event:Connect(function(attackerCopy: any, targetCopy: any, spec: any, result: any)
	if not result.Hit then
		return
	end
	local attacker = if attackerCopy then CombatService.Get(attackerCopy.Model) else nil
	local target = CombatService.Get(targetCopy.Model)
	if attacker and attacker ~= target and isCuffem(attacker) and spec.Kind ~= "toxic_poison" then
		getRec(attacker).LastAttack = CombatService.Now()
	end
	-- a real hit while he is talking ends the provocation: he lowered his guard and pays for it
	if
		target
		and isCuffem(target)
		and not result.Blocked
		and result.Applied > 0
		and attacker ~= target
	then
		local r = recs[target.Model]
		if r and r.TauntSeq ~= nil then
			cancelTaunt(target, r)
			if target.State == "Attacking" then
				CombatService.SetState(target, "Stunned", 0.3)
			end
		end
	end
end)

-- Using any ability counts as attacking (cancels the "idle near enemy" timer).
function CuffemService.NoteAction(ent: CombatService.Entity)
	if isCuffem(ent) then
		local r = getRec(ent)
		r.LastAttack = CombatService.Now()
		r.NearSince = nil
	end
end

RunService.Heartbeat:Connect(function()
	local t = CombatService.Now()
	tickClouds(t)
	if t - lastScan < 0.1 then
		return
	end
	lastScan = t
	for model, ent in CombatService.All() do
		local r = recs[model]
		if not isCuffem(ent) or not ent.Alive then
			if r then
				CuffemService.Reset(ent)
				CuffemService.ClearCloudsOf(model)
			end
		else
			local rec = getRec(ent)
			scanPassive(ent, rec, t)
			-- authoritative form: monster only while awakened (override is presentation-only and self-heals)
			local form = if ent.Awakened then (rec.Override or "Monster") else "Normal"
			if not ent.Awakened then
				rec.Override = nil
			end
			if model:GetAttribute("CuffemForm") ~= form then
				model:SetAttribute("CuffemForm", form)
			end
		end
	end
end)

return CuffemService
