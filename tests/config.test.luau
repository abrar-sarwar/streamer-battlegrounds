--!nocheck
-- Run with: lune run tests/config.test.luau   (from repo root)
-- Behavioural tests: the real modules are required and executed, not string-matched.
local Config = require("../src/shared/Combat/Config")
local Damage = require("../src/shared/Combat/Damage")
local States = require("../src/shared/Combat/States")
local Validate = require("../src/shared/Streamers/Validate")
local speed = require("../src/shared/Streamers/ishow_speed")
local caseoh = require("../src/shared/Streamers/caseoh")

local passed = 0
local function check(cond, msg)
	if not cond then
		error("FAIL: " .. msg, 0)
	end
	passed += 1
end
local function near(a, b, msg)
	check(math.abs(a - b) < 1e-6, `{msg} (got {a}, want {b})`)
end

-- Config
check(Config.MaxHealth == 100, "MaxHealth must be 100")
check(Config.M1ComboLength == 4 and #Config.M1.Damage == 4, "M1 combo is 4 hits")
near(
	Config.M1.Damage[1] + Config.M1.Damage[2] + Config.M1.Damage[3] + Config.M1.Damage[4],
	15,
	"M1 chain total"
)

-- Streamer data
check(Validate(speed) == nil, "ishow_speed validates: " .. tostring(Validate(speed)))
check(speed.Id == "ishow_speed" and speed.DisplayName == "IShowSpeed", "stable id + display name")
check(#speed.Abilities == 4 and #speed.Awakened == 4, "4 base + 4 awakened abilities")
local bad = table.clone(speed)
bad.Abilities = { table.unpack(speed.Abilities, 1, 3) }
check(Validate(bad) ~= nil, "Validate rejects 3 abilities")

-- Crashout thresholds (boundaries belong to the lower-bonus stage: "above 75%" etc.)
local P = speed.Passive.GetBonus
near(P(1.0, false), 0, "100% -> 0")
near(P(0.76, false), 0, "76% -> 0")
near(P(0.75, false), 0.05, "75% -> +5%")
near(P(0.51, false), 0.05, "51% -> +5%")
near(P(0.50, false), 0.10, "50% -> +10%")
near(P(0.26, false), 0.10, "26% -> +10%")
near(P(0.25, false), 0.20, "25% -> +20%")
near(P(0.11, false), 0.20, "11% -> +20%")
near(P(0.10, false), 0.30, "10% -> +30%")
near(P(0.01, false), 0.30, "1% -> +30%")
near(P(0, false), 0, "0 -> disabled")
near(P(-1, false), 0, "negative -> disabled")
near(P(0 / 0, false), 0, "NaN -> disabled")
near(P(0.05, true), 0.15, "awakened cap 15%")
near(P(0.30, true), 0.10, "awakened below cap unchanged")
-- Spec examples: Speed Blitz 16 -> 20.8, Backflip 20 -> 26, Beyond the Limit 40 -> 46 (awakened cap)
near(16 * (1 + P(0.05, false)), 20.8, "Blitz at critical health")
near(20 * (1 + P(0.05, false)), 26, "Backflip at critical health")
near(40 * (1 + P(0.05, true)), 46, "Beyond the Limit at awakened cap")
-- Healing lowers the bonus automatically
check(P(0.9, false) < P(0.4, false), "bonus decreases as health regenerates")

-- Damage pipeline
local function resolve(o)
	local i = {
		Base = 10,
		Bonus = 0,
		Health = 100,
		Guard = 40,
		Blocked = false,
		GuardBreak = false,
		Invulnerable = false,
	}
	for k, v in o do
		i[k] = v
	end
	return Damage.Resolve(i)
end
near(resolve({}).Applied, 10, "plain hit")
near(resolve({ Bonus = 0.3 }).Applied, 13, "passive applied exactly once")
near(resolve({ Health = 4 }).Applied, 4, "applied clamps to remaining health")
check(resolve({ Health = 4 }).Killed, "kill flagged")
near(resolve({ Invulnerable = true }).Applied, 0, "invulnerable takes nothing")
near(resolve({ Health = 0 }).Applied, 0, "dead takes nothing")
local blocked = resolve({ Blocked = true })
near(blocked.Applied, 0, "blocked hit does no damage")
near(blocked.GuardAfter, 30, "guard absorbs damage")
check(blocked.Blocked and not blocked.GuardBroken, "block flagged, guard intact")
local broken = resolve({ Blocked = true, Guard = 5 })
check(broken.GuardBroken and broken.Applied == 0, "guard breaks when depleted, no damage")
local gb = resolve({ Blocked = true, GuardBreak = true })
near(gb.Applied, 10, "guard-break hit goes through")
check(gb.GuardBroken, "guard-break hit breaks guard")

-- Ultimate: uses applied damage, clamps, no overflow
near(Damage.UltGainDealt(10), 6, "0.60 per damage dealt")
near(Damage.UltGainTaken(10), 2.5, "0.25 per damage taken")
near(Damage.AddUlt(95, 50), 100, "ult clamps at max")
near(Damage.AddUlt(5, -50), 0, "ult clamps at zero")
near(Damage.UltGainDealt(resolve({ Blocked = true }).Applied), 0, "blocked hit gives no ult")

-- State machine
check(States.Can("Idle", "M1"), "idle can M1")
check(not States.Can("Stunned", "M1"), "stunned cannot M1")
check(not States.Can("Dead", "Ability"), "dead cannot cast")
check(States.Can("Ragdolled", "Recover"), "ragdolled can recover")
check(not States.Can("Idle", "Recover"), "recover only while ragdolled")
check(States.Can("Blocking", "Dash"), "can dash out of block")
check(not States.Can("Awakening", "Dash"), "no dash during transformation")
check(not States.Can("Idle", "Nonsense"), "unknown action denied")

-- CaseOh data + Heavyweight passive (thresholds are strict: 75% exactly is still the +10% row)
check(Validate(caseoh) == nil, "caseoh validates: " .. tostring(Validate(caseoh)))
check(caseoh.Id == "caseoh" and #caseoh.Abilities == 4 and #caseoh.Awakened == 4, "caseoh slots")
local hw = caseoh.Passive
local rows = {
	{ 1.0, 0, 0, 1 },
	{ 0.76, 0, 0, 1 },
	{ 0.75, 0.10, 0.05, 0.9 },
	{ 0.51, 0.10, 0.05, 0.9 },
	{ 0.50, 0.20, 0.10, 0.8 },
	{ 0.26, 0.20, 0.10, 0.8 },
	{ 0.25, 0.35, 0.15, 0.7 },
	{ 0.01, 0.35, 0.15, 0.7 },
}
for _, r in rows do
	near(hw.GetBonus(r[1], false), r[2], `heavyweight bonus @{r[1]}`)
	near(hw.GetResistance(r[1], false), r[3], `heavyweight resistance @{r[1]}`)
	near(hw.GetSpeedMultiplier(r[1], false), r[4], `heavyweight speed @{r[1]}`)
	-- awakening never changes the stage; it adds the flat Jupiter-2011 bonus on top (no double application)
	near(
		hw.GetBonus(r[1], true),
		r[2] + Config.CaseOh.AwakenedBonus,
		`heavyweight awakened bonus @{r[1]}`
	)
end
near(hw.GetBonus(0, false), 0, "dead: passive off")
near(hw.GetBonus(0 / 0, false), 0, "NaN health: neutral")
check(
	hw.GetTier(1) == 0 and hw.GetTier(0.6) == 1 and hw.GetTier(0.4) == 2 and hw.GetTier(0.1) == 3,
	"tiers"
)
-- healing reverses exactly (pure function of health, nothing accumulates)
near(hw.GetSpeedMultiplier(0.2, false), 0.7, "low-health penalty")
near(hw.GetSpeedMultiplier(0.9, false), 1, "healed back: penalty gone")
-- speed is always derived from the stable base value
near(
	Config.Movement.WalkSpeed * hw.GetSpeedMultiplier(0.1, false),
	22 * 0.7,
	"walk speed from stable base"
)

-- Resistance + bonus in the damage pipeline
local function res(over)
	local i = {
		Base = 20,
		Bonus = 0,
		Health = 100,
		Guard = 40,
		Blocked = false,
		GuardBreak = false,
		Invulnerable = false,
	}
	for k, v in over do
		i[k] = v
	end
	return Damage.Resolve(i)
end
near(res({ Resistance = 0.15 }).Applied, 17, "15% resistance")
near(res({ Bonus = 0.35 }).Applied, 27, "+35% bonus")
near(
	res({ Bonus = 0.35, Resistance = 0.15 }).Applied,
	20 * 1.35 * 0.85,
	"bonus and resistance compose once"
)
near(res({ Resistance = 5 }).Applied, 2, "resistance clamped to 90%")
near(res({}).Applied, 20, "no resistance field = unchanged (Speed)")
-- awakened budgets never one-shot a full-health target even at the highest Heavyweight bonus
for _, a in caseoh.Awakened do
	-- the gun is a 12 s dodgeable channel split in two budgets; each phase alone must stay under a one-shot
	local burst = if a.Id == "i_got_a_gun" then math.max(table.unpack(a.Hits)) else a.Damage
	check(burst * 1.35 < 100, `{a.Name} cannot one-shot from full health`)
end
near(Config.CaseOh.Perfect.NormalDamage, 14, "perfect impact normal damage")
near(Config.CaseOh.Perfect.PerfectDamage, 42, "perfect impact perfect damage")
near(Config.CaseOh.Perfect.WindowMs, 150, "perfect window")

-- Gun barrage: per-victim budget is exactly the ability damage, and the stream cannot out-run it
local g = Config.CaseOh.Gun
local gunAbility
for _, a in caseoh.Awakened do
	if a.Id == "i_got_a_gun" then
		gunAbility = a
	end
end
check(gunAbility ~= nil, "gun ability exists")
near(
	gunAbility.Hits[1] + gunAbility.Hits[2],
	gunAbility.Damage,
	"gun phase budgets sum to ability damage"
)
check(
	gunAbility.Hits[2] / g.Big.TargetHits > gunAbility.Hits[1] / g.TargetHits * 1.5,
	"big ammo hits much harder per bullet"
)
near(g.Phase1Time + g.Phase2Time, g.BarrageTime, "phases add up to the barrage time")
check(
	g.Phase2Time >= 5 and g.BarrageTime >= 10,
	"barrage lasts at least 10 s with 5+ s of big ammo"
)
check(g.TargetHits * g.HitInterval <= g.Phase1Time + 0.5, "phase 1 budget can land within its time")
check(
	g.Big.TargetHits * g.HitInterval <= g.Phase2Time + 0.5,
	"phase 2 budget can land within its time"
)

-- ───────────── Kai Cenat: data + Can't Stop Dancing ─────────────
local kai = require("../src/shared/Streamers/kai_cenat")
local KaiHype = require("../src/shared/Combat/KaiHype")
check(Validate(kai) == nil, "kai_cenat validates: " .. tostring(Validate(kai)))
check(
	kai.Id == "kai_cenat" and #kai.Abilities == 4 and #kai.Awakened == 4,
	"kai has 4 + 4 abilities"
)
local want = {
	{ "just_gimme_my_money", 16, 12 },
	{ "wheres_your_proof", 20, 18 },
	{ "thats_lapis", 25, 22 },
	{ "broken_chair", 22, 18 },
}
for i, w in want do
	check(kai.Abilities[i].Id == w[1], "kai slot " .. i .. " id")
	near(kai.Abilities[i].Damage, w[2], w[1] .. " damage")
	near(kai.Abilities[i].Cooldown, w[3], w[1] .. " cooldown")
end
local wantA = {
	{ "firework_frenzy", 45, 25 },
	{ "hundred_hour_marathon", 40, 25 },
	{ "dance_domain", 25, 30 },
	{ "chat_clip_that", 65, 45 },
}
for i, w in wantA do
	check(kai.Awakened[i].Id == w[1], "kai awakened slot " .. i .. " id")
	near(kai.Awakened[i].Damage, w[2], w[1] .. " damage")
	near(kai.Awakened[i].Cooldown, w[3], w[1] .. " cooldown")
	check(kai.Awakened[i].Damage < 100, w[1] .. " cannot one-shot a full-health target")
end
-- health must never make Kai stronger
near(kai.Passive.GetBonus(0.05, false), 0, "no low-health bonus")
near(kai.Passive.GetBonus(1, true), 0, "no awakened damage bonus")

-- thresholds
local lv = KaiHype.Level
check(lv(0) == 0 and lv(4) == 0, "0-4 -> level 0")
check(lv(5) == 1 and lv(9) == 1, "5-9 -> level 1")
check(lv(10) == 2 and lv(14) == 2, "10-14 -> level 2")
check(lv(15) == 3 and lv(19) == 3, "15-19 -> level 3")
check(lv(20) == 4 and lv(10000) == 4, "20+ -> level 4 (clamped)")
check(lv(0 / 0) == 0 and lv(-5) == 0, "NaN / negative points -> level 0")
near(KaiHype.AttackSpeedBonus(0), 0, "L0 speed")
near(KaiHype.AttackSpeedBonus(1), 0.05, "L1 speed")
near(KaiHype.AttackSpeedBonus(4), 0.20, "L4 speed")
check(KaiHype.AttackSpeedBonus(99) <= Config.Kai.Hype.AttackSpeedCap, "attack speed hard-capped")
near(KaiHype.DanceDuration(0), 0, "L0 no dance")
near(KaiHype.DanceDuration(1), 0.15, "L1 dance")
near(KaiHype.DanceDuration(2), 0.30, "L2 dance")
near(KaiHype.DanceDuration(3), 0.50, "L3 dance")
near(KaiHype.DanceDuration(4), 0.75, "L4 dance")

-- per-use budgets: a 7-tick ability cannot max Hype
local pts, granted = 0, 0
for _ = 1, 7 do
	local g = KaiHype.Grant("just_gimme_my_money", granted, false)
	granted += g
	pts = KaiHype.Add(pts, g)
end
near(pts, Config.Kai.Hype.MaxPerUse.just_gimme_my_money, "money ability capped at its budget")
check(KaiHype.Level(pts) == 0, "one ability use alone does not reach level 1")
granted = 0
for _ = 1, 5 do
	granted += KaiHype.Grant("chat_clip_that", granted, true)
end
near(
	granted,
	Config.Kai.Hype.MaxPerUse.chat_clip_that * Config.Kai.Hype.AwakenedGainMultiplier,
	"awakened budget scales by 1.5"
)
near(KaiHype.Grant("m1", 0, true), 1.5, "awakened hit worth 1.5")
near(KaiHype.Grant("not_an_ability", 0, false), 1, "unknown key falls back to one hit")
near(
	KaiHype.Add(Config.Kai.Hype.MaxPoints, 5),
	Config.Kai.Hype.MaxPoints,
	"points never exceed MaxPoints"
)

-- loss + decay
near(KaiHype.LoseOnDamage(10, false), 7, "damage costs 3")
near(KaiHype.LoseOnDamage(10, true), 5, "hit while dancing costs 5")
near(KaiHype.LoseOnDamage(1, true), 0, "loss floors at 0")
near(KaiHype.Decay(10, 2, 1), 10, "no decay inside combat delay")
near(KaiHype.Decay(10, 5, 1), 10 - Config.Kai.Hype.DecayPerSecond, "decay after delay")
near(KaiHype.Decay(0.5, 9, 1), 0, "decay floors at 0")

-- attack speed cannot chain endlessly: recovery floor, and never longer than base
for i = 1, 4 do
	local base = Config.Kai.M1.Recovery[i]
	local scaled = KaiHype.ScaleRecovery(base, 0.20)
	check(scaled >= Config.M1.MinRecovery, "recovery floor " .. i)
	check(scaled <= base, "bonus never slows recovery " .. i)
end
near(KaiHype.ScaleRecovery(0.34, 0), 0.34, "no bonus = base recovery")
near(KaiHype.ScaleRecovery(0.1, 0.2), 0.1, "base below the floor is left alone")
-- worst case full chain at L4 (swing recovery + finisher dance) is not faster than the base chain by more than the cap
local base, fast = 0, 0
for i = 1, 4 do
	base += Config.Kai.M1.Recovery[i]
	fast += KaiHype.ScaleRecovery(Config.Kai.M1.Recovery[i], 0.20)
end
check(fast + KaiHype.DanceDuration(4) > base * 0.8, "L4 chain + dance is not a free speed-up")
-- awakened never raises the attack speed cap
check(
	KaiHype.AttackSpeedBonus(KaiHype.Level(Config.Kai.Hype.MaxPoints * 1.5)) <= 0.20,
	"awakened keeps the attack speed cap"
)
-- per-ability hype keys exist for every ability
for _, a in kai.Abilities do
	check(Config.Kai.Hype.MaxPerUse[a.Id] ~= nil, a.Id .. " has a Hype budget")
end
for _, a in kai.Awakened do
	check(Config.Kai.Hype.MaxPerUse[a.Id] ~= nil, a.Id .. " has a Hype budget")
end
check(Config.Kai.Domain.CcImmunity > 0, "dance domain has a crowd-control immunity window")
check(
	Config.Kai.Awakening.TransformTime >= 6 and Config.Kai.Awakening.TransformTime <= 8,
	"awakening is 6-8 s"
)

-- ───────────── Cuffem ─────────────
local Rules = require("../src/shared/Combat/CuffemRules")
local cuffem = require("../src/shared/Streamers/cuffem")
local CF = Config.Cuffem
check(Validate(cuffem) == nil, "cuffem validates: " .. tostring(Validate(cuffem)))
check(
	cuffem.Id == "cuffem" and #cuffem.Abilities == 4 and #cuffem.Awakened == 4,
	"cuffem has 4+4 abilities"
)
local expect = {
	{ cuffem.Abilities[1], 20, 13 },
	{ cuffem.Abilities[2], 22, 18 },
	{ cuffem.Abilities[3], 28, 23 },
	{ cuffem.Abilities[4], 24, 20 },
	{ cuffem.Awakened[1], 35, 22 },
	{ cuffem.Awakened[2], 35, 25 },
	{ cuffem.Awakened[3], 30, 28 },
	{ cuffem.Awakened[4], 65, 45 },
}
for _, e in expect do
	check(e[1].Damage == e[2] and e[1].Cooldown == e[3], "cuffem ability budget " .. e[1].Id)
end
check(
	cuffem.Abilities[1].Hits[1] == 3 and cuffem.Abilities[1].Hits[4] == 10,
	"gangsta distribution 3/3/4/10"
)
check(cuffem.Passive.GetBonus(0.01, true) == 0, "cuffem never stronger at low health")
check(CF.Passive.DamageBonus == 0.15, "ProvocationDamageBonus default 0.15")
check(
	Rules.GrantBonus(Rules.GrantBonus(0)) == CF.Passive.DamageBonus,
	"provocation bonus does not stack"
)
check(not Rules.CanProvoke(false, 100, 0, 0, 0, false), "passive disabled by config flag")
check(not Rules.CanProvoke(true, 100, 99, 0, 0, false), "no provoke right after attacking")
check(Rules.CanProvoke(true, 100, 0, 0, 0, false), "provoke after idling near an enemy")
check(not Rules.CanProvoke(true, 100, 0, 0, 120, false), "internal cooldown blocks")
check(not Rules.CanProvoke(true, 100, 0, nil, 0, false), "needs a valid nearby enemy")
check(not Rules.CanProvoke(true, 100, 0, 0, 0, true), "not while grabbing/casting")
local total, applied = 0, 0
for _ = 1, 100 do
	local d, t = Rules.PoisonTick(total, 0.5, 100)
	total, applied = t, applied + d
end
check(applied <= CF.Toxic.MaxPoisonPerTarget + 1e-6, "poison capped per target")
check(CF.Toxic.MaxPoisonPerTarget + 15 == 35, "toxic fart max total 35")
local d0 = Rules.PoisonTick(0, 1, 3)
check(d0 <= 2 + 1e-6, "poison never lethal (floor)")
check(Rules.FearDuration(99, 0, 0) == CF.Fear.MaxPerTarget, "fear clamped")
check(Rules.FearDuration(1, 1, 5) == 0, "fear immunity after fear")
check(
	Rules.CloudRadius(0) == CF.Toxic.StartRadius and Rules.CloudRadius(9) == CF.Toxic.Radius,
	"cloud radius bounds"
)
check(CF.Soundboard.Radius == 18 and CF.Toxic.Radius == 25, "radius defaults per brief")
check(
	CF.Consequences.FailRecovery == 0.8 and CF.Consequences.Window == 1.5,
	"counter timings per brief"
)
-- Dash: fixed distance whatever the frame rate, no acceleration spike, direction mapping
do
	local DashMath = require("../src/shared/Combat/DashMath")
	near(DashMath.Progress(0), 0, "dash starts at 0")
	near(DashMath.Progress(1), 1, "dash ends at full distance")
	near(DashMath.Progress(5), 1, "dash never overshoots")
	for _, name in { "Forward", "Side", "Back" } do
		local p = Config.Dash[name]
		for _, fps in { 20, 30, 60, 144, 240 } do
			local travelled, t, peak = 0, 0, 0
			while t < p.Duration do
				local v = DashMath.Speed(p.Distance, p.Duration, t, 1 / fps)
				travelled += v / fps
				peak = math.max(peak, v)
				t += 1 / fps
			end
			near(travelled, p.Distance, `{name} distance at {fps} fps`)
			check(peak < 120, `{name} peak speed stays controlled at {fps} fps`)
		end
		check(p.Cooldown > p.Duration + p.Recovery, `{name} dashes cannot overlap`)
	end
	check(DashMath.FromKeys(false, false, false, false) == "F", "no input dashes forward")
	check(DashMath.FromKeys(true, true, false, false) == "F", "W+A is a forward dash")
	check(DashMath.FromKeys(false, true, false, false) == "L", "A is a left dash")
	check(DashMath.FromKeys(false, false, false, true) == "R", "D is a right dash")
	check(DashMath.FromKeys(false, false, true, false) == "B", "S is a back dash")
	check(DashMath.Profile("X") == nil, "unknown direction rejected")
end

-- Anti-stun-lock
do
	local ComboGuard = require("../src/shared/Combat/ComboGuard")
	local c = ComboGuard.New()
	local t, free, longestFree, stunnedUntil = 0, 0, 0, 0
	while t < 12 do -- a hit every 0.3 s forever
		local got = ComboGuard.Request(c, t, 0.45)
		stunnedUntil = math.max(stunnedUntil, t + got)
		if t >= stunnedUntil then
			free += 0.1
			longestFree = math.max(longestFree, free)
		else
			free = 0
		end
		for _ = 1, 2 do -- sample between hits
			t += 0.1
			if t >= stunnedUntil then
				free += 0.1
				longestFree = math.max(longestFree, free)
			end
		end
		t += 0.1
	end
	check(longestFree >= 1, `endless hits leave a real escape window (got {longestFree})`)
	local e = ComboGuard.New()
	near(ComboGuard.Request(e, 0, 99), Config.Combo.MaxStunChain, "one request is capped")
	check(ComboGuard.Request(e, Config.Combo.MaxStunChain + 0.5, 1) == 0, "immune after the cap")
	near(
		ComboGuard.Request(e, Config.Combo.MaxStunChain + Config.Combo.Immunity + 0.1, 1),
		1,
		"then vulnerable again"
	)
	local d = ComboGuard.New()
	near(ComboGuard.Request(d, 0, 0.5), 0.5, "first stun granted in full")
	ComboGuard.Request(d, 0.1, 0.5)
	near(d.Spent, 0.6, "overlap only costs the added time")
	local full = Config.Dash.ContactStun
	for i = 1, 3 do
		full += Config.M1.Hitstun[i]
	end
	check(
		full + Config.M1.FinisherRagdoll < Config.Combo.MaxStunChain,
		"dash + full M1 chain fits the cap"
	)
end

-- Settings are whitelisted
do
	local Settings = require("../src/shared/Combat/Settings")
	local d = Settings.Sanitize(nil)
	local bad = Settings.Sanitize({ SfxVolume = 99, MusicVolume = "x", ShakeScale = 0, Evil = 1 })
	check(bad.SfxVolume == d.SfxVolume and bad.MusicVolume == d.MusicVolume, "bad values fall back")
	check(bad.ShakeScale == 0 and bad.Evil == nil, "valid value kept, unknown key dropped")
end

print(`config/combat tests passed ({passed} checks)`)
