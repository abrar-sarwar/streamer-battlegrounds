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
	-- awakening never changes the stage (no double application)
	near(hw.GetBonus(r[1], true), r[2], `heavyweight awakened bonus @{r[1]}`)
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
near(Config.CaseOh.Perfect.NormalDamage, 12, "perfect impact normal damage")
near(Config.CaseOh.Perfect.PerfectDamage, 24, "perfect impact perfect damage")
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

print(`config/combat tests passed ({passed} checks)`)
