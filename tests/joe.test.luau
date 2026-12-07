--!nocheck
-- Run with: lune run tests/joe.test.luau   (pure rules only: no Roblox runtime, not a multiplayer test)
local Config = require("../src/shared/Combat/Config")
local Entitlements = require("../src/shared/Combat/Entitlements")
local Paranoia = require("../src/shared/Combat/Paranoia")
local Clash = require("../src/shared/Combat/ClashRules")
local Projectile = require("../src/shared/Combat/Projectile")
local Validate = require("../src/shared/Streamers/Validate")
local joe = require("../src/shared/Streamers/joe")
local caseoh = require("../src/shared/Streamers/caseoh")

local passed = 0
local function check(cond, msg)
	if not cond then
		error("FAIL: " .. msg, 0)
	end
	passed += 1
end

-- data
check(Validate(joe) == nil, "joe validates: " .. tostring(Validate(joe)))
local want = {
	{ 18, 13 },
	{ 20, 17 },
	{ 26, 22 },
	{ 24, 18 },
	{ 45, 25 },
	{ 35, 22 },
	{ 40, 30 },
	{ 70, 45 },
}
for i, w in want do
	local a = if i <= 4 then joe.Abilities[i] else joe.Awakened[i - 4]
	check(
		a.Damage == w[1] and a.Cooldown == w[2],
		a.Name .. " damage/cooldown match the design table"
	)
end
local ids = {}
for _, s in { joe, caseoh } do
	for _, set in { s.Abilities, s.Awakened } do
		for _, a in set do
			check(not ids[a.Id], "ability ids are unique (cooldowns are keyed by id): " .. a.Id)
			ids[a.Id] = true
		end
	end
end

-- mandatory winner cooldown rule
check(Config.Incident.WinnerCooldownSlot.caseoh == 1, "CaseOh win -> awakened slot 1")
check(Config.Incident.WinnerCooldownSlot.joe == 4, "Joe win -> awakened slot 4")
check(
	caseoh.Awakened[1].Id == "i_got_a_gun" and joe.Awakened[4].Id == "the_confession",
	"slots are the named abilities"
)

-- entitlement
local policy = {
	Public = false,
	Creator = true,
	StudioDefault = true,
	UserIds = { 5 },
	Events = { { StartsAt = 100, EndsAt = 200 } },
}
local function allowed(o)
	local c = { UserId = 1, CreatorUserId = 9, IsStudio = false, UnixTime = 0 }
	for k, v in o do
		c[k] = v
	end
	return Entitlements.Allowed(policy, c)
end
check(not allowed({}), "stranger is refused")
check(allowed({ UserId = 9 }), "creator")
check(allowed({ UserId = 5 }), "listed tester")
check(allowed({ IsStudio = true }), "studio default")
check(not allowed({ IsStudio = true, Override = false }), "revoke beats studio default")
check(not allowed({ UserId = 5, Override = false }), "revoke beats the list")
check(allowed({ Override = true }), "session grant")
check(
	allowed({ GrantUntil = 10, UnixTime = 9 }) and not allowed({ GrantUntil = 10, UnixTime = 10 }),
	"grant expires"
)
check(allowed({ UnixTime = 150 }) and not allowed({ UnixTime = 200 }), "event window")
check(not allowed({ CreatorUserId = 0, UserId = 0 }), "group game: creator rule matches nobody")
check(Entitlements.Allowed(nil, { UserId = 1 }), "unrestricted characters")
check(not Config.Access.joe.Public, "joe ships locked")

-- paranoia
local P = Config.Joe.Paranoia
local p = Paranoia.New()
local function run(seconds, engaged)
	for _ = 1, math.floor(seconds / 0.25 + 0.5) do
		Paranoia.Step(p, 0.25, engaged)
	end
end
run(4.75, true)
check(Paranoia.Stage(p) == 0 and Paranoia.Bonus(p) == 0, "quiet under 5s")
run(0.25, true)
check(Paranoia.Stage(p) == 1, "rattle at 5s")
run(5, true)
check(Paranoia.Stage(p) == 2 and Paranoia.Bonus(p) == 0, "shadows at 10s, still no bonus")
run(5, true)
check(Paranoia.Stage(p) == 3 and Paranoia.Bonus(p) == P.Bonus, "bonus at 15s")
run(60, true)
check(p.Time == P.BonusAt, "progress is capped")
run(P.Grace, false)
check(Paranoia.Stage(p) == 3, "short disengage keeps it")
run(10, false)
check(p.Time == 0 and Paranoia.Bonus(p) == 0, "long disengage resets")

-- projectiles do not tunnel
check(Projectile.SegmentHit(0, 0, 0, 1, 0, 0, 100, 50, 0, 0, 1) == 50, "fast step still hits")
check(Projectile.SegmentHit(0, 0, 0, 1, 0, 0, 100, 50, 5, 0, 1) == nil, "miss")
check(Projectile.SegmentHit(0, 0, 0, 1, 0, 0, 10, 50, 0, 0, 1) == nil, "beyond the segment")

-- clash input rules
local function round(prev)
	return Clash.NewRound(10, 5, 0.15, 14, prev)
end
local r = round()
local seq = { caseoh = 0, joe = 0 }
local function send(side, down, t)
	seq[side] += 1
	return Clash.Accept(r, side, down, seq[side], t)
end
check(not send("joe", true, 9), "early press does not count")
check(not send("joe", true, 10.1), "still held from before the start: no score")
send("joe", false, 10.2)
check(send("joe", true, 10.3), "press after release counts")
check(not send("joe", true, 10.4) and not send("joe", true, 10.5), "holding / key repeat ignored")
send("joe", false, 10.6)
check(not Clash.Accept(r, "joe", true, 1, 10.7), "replayed sequence rejected")
check(not Clash.Accept(r, "joe", true, 1.5 + seq.joe, 10.7), "non-integer sequence rejected")
check(not Clash.Accept(r, "joe", true, 0 / 0, 10.7), "NaN rejected")
check(not Clash.Accept(r, "joe", true, seq.joe + 5000, 10.7), "absurd sequence jump rejected")
check(not Clash.Accept(r, "kai", true, 1, 10.7), "unknown side rejected")
check(send("joe", true, 15.1), "delivery tolerance")
send("joe", false, 15.1)
check(not send("joe", true, 15.2), "late press rejected")
check(r.joe.Score == 2 and r.caseoh.Score == 0, "one side's input never scores the other")

-- rate cap: 200 presses per second for a whole round
r = round()
seq = { caseoh = 0, joe = 0 }
for i = 0, 999 do
	local t = 10 + i * 0.005
	send("caseoh", true, t)
	send("caseoh", false, t)
end
check(
	r.caseoh.Score <= 14 * 5 + 2 and r.caseoh.Score >= 14 * 5 - 2,
	"spam is capped, got " .. r.caseoh.Score
)

-- a legitimate 10 Hz tapper loses nothing
r = round()
seq = { caseoh = 0, joe = 0 }
for i = 0, 49 do
	send("joe", true, 10 + i * 0.1)
	send("joe", false, 10.05 + i * 0.1)
end
check(r.joe.Score == 50, "10 presses/s all count, got " .. r.joe.Score)
check(Clash.RoundWinner(r) == "joe" and Clash.Progress(r) == -1, "joe winning reads negative")
r.caseoh.Score = 50
check(Clash.RoundWinner(r) == nil and Clash.Progress(r) == 0, "exact tie")
r.caseoh.Score = 60
check(Clash.RoundWinner(r) == "caseoh" and Clash.Progress(r) > 0, "caseoh winning reads positive")
r.Closed = true
check(not send("joe", true, 12), "closed round accepts nothing")

-- sudden death + tie policy
local first = round()
Clash.Accept(first, "caseoh", true, 1, 11)
Clash.Accept(first, "joe", true, 1, 11)
local second = round(first)
check(second.caseoh.Score == 0 and second.caseoh.Total == 1, "meter resets, totals carry")
check(
	not Clash.Accept(second, "caseoh", true, 1, 11),
	"old packets cannot replay into sudden death"
)
check(
	Clash.BreakTie(second, 0.2) == "caseoh" and Clash.BreakTie(second, 0.8) == "joe",
	"equal totals: coin flip either way"
)
second.joe.Total += 1
check(Clash.BreakTie(second, 0.2) == "joe", "totals decide before the coin")

print(`joe rules tests passed ({passed} checks)`)
