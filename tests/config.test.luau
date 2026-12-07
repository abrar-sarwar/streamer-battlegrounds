--!nocheck
-- Run with: lune run tests/config.test.luau   (from repo root)
-- Behavioural tests: the real modules are required and executed, not string-matched.
local Config = require("../src/shared/Combat/Config")
local Damage = require("../src/shared/Combat/Damage")
local States = require("../src/shared/Combat/States")
local Validate = require("../src/shared/Streamers/Validate")
local speed = require("../src/shared/Streamers/ishow_speed")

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

print(`config/combat tests passed ({passed} checks)`)
