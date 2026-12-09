--!strict
-- Kai's server-side passive: "Can't Stop Dancing". Owns the Hype points of every Kai entity.
-- Authority: only the server ever writes Hype; clients see the published attributes KaiHype (level 0..4) and
-- KaiHypePts. Hype comes ONLY from valid landed hits (see credit()), is budgeted per ability use, rate-limited per
-- target, lost when Kai takes damage, decays out of combat, and is wiped by death / respawn / character switch.
-- Dance recovery is a real vulnerability: Kai stays in `Attacking` (cannot act) for the dance and any real hit
-- interrupts it and costs extra Hype. Hits are keyed by Model because Hit.Event hands listeners entity copies.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatService = require("./CombatService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local KaiHype = require(Shared.Combat.KaiHype)

local H = Config.Kai.Hype
local KAI = "kai_cenat"

type Rec = {
	Points: number,
	Uses: { [string]: number }, -- ability key -> points granted this use
	UseAt: { [string]: number },
	TargetGains: { [Model]: { number } }, -- recent gain timestamps per target
	DanceUntil: number,
	Suppress: number,
	Variant: number,
	LastLevel: number,
}

local KaiService = {}
local recs: { [Model]: Rec } = setmetatable({}, { __mode = "k" }) :: any

local function isKai(ent: CombatService.Entity): boolean
	return ent.Streamer ~= nil and ent.Streamer.Id == KAI
end

local function getRec(ent: CombatService.Entity): Rec
	local r = recs[ent.Model]
	if not r then
		r = {
			Points = 0,
			Uses = {},
			UseAt = {},
			TargetGains = setmetatable({}, { __mode = "k" }) :: any,
			DanceUntil = 0,
			Suppress = 0,
			Variant = 0,
			LastLevel = 0,
		}
		recs[ent.Model] = r
	end
	return r
end

-- Maps a HitSpec.Kind to its Hype budget key ("M1_3" -> "m1", "thats_lapis_smash" -> "thats_lapis").
local function keyFor(kind: string): string?
	if string.sub(kind, 1, 3) == "M1_" or kind == "Uppercut" or kind == "Downslam" then
		return "m1"
	end
	for key in H.MaxPerUse do
		if kind == key or string.sub(kind, 1, #key + 1) == key .. "_" then
			return key
		end
	end
	return nil
end
KaiService.KeyFor = keyFor

function KaiService.Level(ent: CombatService.Entity): number
	local r = recs[ent.Model]
	return if r and isKai(ent) then KaiHype.Level(r.Points) else 0
end

function KaiService.Points(ent: CombatService.Entity): number
	local r = recs[ent.Model]
	return if r then r.Points else 0
end

-- Abilities call this at the start of each use so a new use gets a fresh Hype budget.
function KaiService.BeginUse(ent: CombatService.Entity, key: string)
	local r = getRec(ent)
	r.Uses[key] = 0
	r.UseAt[key] = CombatService.Now()
end

function KaiService.Reset(ent: CombatService.Entity)
	recs[ent.Model] = nil
	ent.AttackSpeed = 0
	ent.Model:SetAttribute("KaiHype", 0)
	ent.Model:SetAttribute("KaiHypePts", 0)
end

-- Dev only (callers gate on Studio): jump straight to a level's threshold.
function KaiService.SetLevel(ent: CombatService.Entity, level: number)
	local row = H.Levels[math.clamp(level, 0, #H.Levels - 1) + 1]
	getRec(ent).Points = row.MinPoints
end

-- Dance Domain and similar sequences own Kai's timing: no passive dance recoveries while suppressed.
function KaiService.Suppress(ent: CombatService.Entity, on: boolean)
	local r = getRec(ent)
	r.Suppress = math.max(0, r.Suppress + (if on then 1 else -1))
end

-- Starts a mandatory dance recovery (vulnerable). Returns its duration (0 = none). `extend` = he is mid-recovery of
-- an M1 finisher and the dance is appended to it.
function KaiService.Dance(ent: CombatService.Entity, extend: boolean?): number
	if not ent.Alive or not isKai(ent) then
		return 0
	end
	local r = getRec(ent)
	if r.Suppress > 0 then
		return 0
	end
	local level = KaiHype.Level(r.Points)
	local dur = KaiHype.DanceDuration(level)
	if dur <= 0 then
		return 0
	end
	local t = CombatService.Now()
	if extend and ent.State == "Attacking" then
		ent.StateUntil = math.max(ent.StateUntil, t) + dur
		ent.NextM1At = math.max(ent.NextM1At, t) + dur
	else
		if not (ent.State == "Idle" or ent.State == "Casting" or ent.State == "Attacking") then
			return 0
		end
		CombatService.SetState(ent, "Attacking", dur)
		ent.NextM1At = t + dur
	end
	r.Variant = r.Variant % H.DanceVariants + 1
	-- when extending a finisher, the dance starts when the swing recovery ends
	local startIn = if extend then math.max(0, ent.NextM1At - dur - t) else 0
	r.DanceUntil = t + startIn + dur
	CombatService.Fx("KaiDance", ent.Model, level, r.Variant, dur, startIn, ent.Awakened)
	return dur
end

local function credit(attacker: CombatService.Entity, target: CombatService.Entity, kind: string)
	local r = getRec(attacker)
	local key = keyFor(kind)
	if not key then
		return
	end
	local t = CombatService.Now()
	if target.IsDummy and not (RunService:IsStudio() and H.DummyHypeInStudio) then
		return
	end
	-- stale use (ability never called BeginUse, or M1 swing long ago): open a fresh budget
	local at = r.UseAt[key]
	if at == nil or t - at > (if key == "m1" then 0.12 else 8) then
		r.Uses[key] = 0
		r.UseAt[key] = t
	end
	local granted = r.Uses[key] or 0
	local gain = KaiHype.Grant(key, granted, attacker.Awakened)
	if gain <= 0 then
		return
	end
	-- per-target rate limit (hit-farming a dummy or a downed player)
	local list = r.TargetGains[target.Model]
	if not list then
		list = {}
		r.TargetGains[target.Model] = list
	end
	for i = #list, 1, -1 do
		if t - list[i] > 1 then
			table.remove(list, i)
		end
	end
	if #list >= H.PerTargetPerSecond then
		return
	end
	table.insert(list, t)
	r.Uses[key] = granted + gain
	r.Points = KaiHype.Add(r.Points, gain)
end

CombatService.Hit.Event:Connect(function(attackerCopy: any, targetCopy: any, spec: any, result: any)
	if not result.Hit then
		return
	end
	local attacker = if attackerCopy then CombatService.Get(attackerCopy.Model) else nil
	local target = CombatService.Get(targetCopy.Model)
	if not target then
		return
	end
	-- Kai got hit for real: lose Hype, and a mid-dance hit interrupts the dance.
	if isKai(target) and not result.Blocked and result.Applied > 0 and attacker ~= target then
		local r = getRec(target)
		local t = CombatService.Now()
		local wasDancing = t < r.DanceUntil
		r.Points = KaiHype.LoseOnDamage(r.Points, wasDancing)
		if wasDancing then
			r.DanceUntil = 0
			CombatService.Fx("KaiDanceCancel", target.Model)
			if target.State == "Attacking" then
				CombatService.SetState(target, "Stunned", 0.3) -- punished: dance is over
			end
		end
	end
	-- Kai landed a valid, unblocked, damaging hit on a different live target.
	if
		attacker
		and attacker ~= target
		and isKai(attacker)
		and attacker.Alive
		and not result.Blocked
		and result.Applied > 0
		and spec.Base ~= nil
		and spec.Base > 0
	then
		credit(attacker, target, spec.Kind)
		-- finishing a complete M1 chain with a real hit opens the dance recovery
		if
			keyFor(spec.Kind) == "m1"
			and (spec.Kind == "M1_4" or spec.Kind == "Uppercut" or spec.Kind == "Downslam")
		then
			KaiService.Dance(attacker, true)
		end
	end
end)

-- Housekeeping: decay, attack speed, published attributes, wipe on switch/death.
RunService.Heartbeat:Connect(function(dt: number)
	local t = CombatService.Now()
	for model, ent in CombatService.All() do
		local r = recs[model]
		if not isKai(ent) or not ent.Alive then
			if r then
				KaiService.Reset(ent)
			end
		elseif r then
			r.Points = KaiHype.Decay(r.Points, t - ent.LastCombat, dt)
			local level = KaiHype.Level(r.Points)
			ent.AttackSpeed = KaiHype.AttackSpeedBonus(level)
			if level ~= r.LastLevel then
				r.LastLevel = level
				model:SetAttribute("KaiHype", level)
			end
			model:SetAttribute("KaiHypePts", math.floor(r.Points * 10) / 10)
		elseif model:GetAttribute("KaiHype") == nil then
			model:SetAttribute("KaiHype", 0)
			model:SetAttribute("KaiHypePts", 0)
		end
	end
end)

return KaiService
