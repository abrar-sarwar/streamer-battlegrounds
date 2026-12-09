--!nocheck
-- Run with: lune run tests/jupiter.test.luau   (pure rules only: no Roblox runtime, not a multiplayer test)
local Config = require("../src/shared/Jupiter/JupiterEventConfig")
local Machine = require("../src/shared/Jupiter/EventMachine")
local Rules = require("../src/shared/Jupiter/EventRules")

local passed = 0
local function check(cond, msg)
	if not cond then
		error("FAIL: " .. msg, 0)
	end
	passed += 1
end

-- happy path: full victory run
local m = Machine.New()
for _, s in
	{
		"Warning",
		"Boarding",
		"Departure",
		"JupiterArrival",
		"Exploration",
		"SurvivalWave",
		"BossIntroduction",
		"BossCombat",
		"VictoryCinematic",
		"ReturningToEarth",
		"SecretKeyActive",
		"Cleanup",
		"Cooldown",
		"Idle",
	}
do
	local ok, why = Machine.Go(m, s)
	check(ok, "victory path " .. s .. " " .. tostring(why))
end

-- defeat path
m = Machine.New()
for _, s in
	{
		"Warning",
		"Boarding",
		"Departure",
		"JupiterArrival",
		"Exploration",
		"SurvivalWave",
		"Defeat",
		"ReturningToEarth",
		"Cleanup",
	}
do
	check(Machine.Go(m, s), "defeat path " .. s)
end
check(not Machine.Go(m, "Idle"), "Cleanup cannot jump to Idle (must pass Cooldown)")
check(Machine.Go(m, "Cooldown") and Machine.Go(m, "Idle"), "cooldown then idle")

-- illegal transitions change nothing
m = Machine.New()
local ok, why = Machine.Go(m, "BossCombat")
check(not ok and m.State == "Idle" and why ~= nil, "Idle -> BossCombat refused")
Machine.Go(m, "Warning")
check(not Machine.Go(m, "BossIntroduction"), "cannot skip to boss from Warning")
check(not Machine.Go(m, "Warning"), "no re-entering Warning (duplicate event)")
check(#m.History == 2, "refused transitions are not recorded")

-- nothing may boss twice: BossIntroduction only reachable from SurvivalWave
for _, from in { "Idle", "Warning", "Boarding", "Exploration", "BossCombat", "Cooldown" } do
	local x = Machine.New()
	x.State = from
	check(not Machine.Can(x, "BossIntroduction"), "BossIntroduction unreachable from " .. from)
end

-- stop routing: off-Earth states must go home first; early states can cleanup directly
for _, s in
	{
		"JupiterArrival",
		"Exploration",
		"SurvivalWave",
		"BossIntroduction",
		"BossCombat",
		"VictoryCinematic",
		"Defeat",
	}
do
	local x = Machine.New()
	x.State = s
	check(
		Machine.StopTarget(x) == "ReturningToEarth",
		"stop from " .. s .. " returns players first"
	)
	check(Machine.PlayersOffEarth(x), s .. " counts as off Earth")
end
for _, s in { "Warning", "Boarding", "Departure", "ReturningToEarth", "SecretKeyActive" } do
	local x = Machine.New()
	x.State = s
	check(Machine.StopTarget(x) == "Cleanup", "stop from " .. s .. " cleans up")
end
for _, s in { "Idle", "Cooldown", "Cleanup" } do
	local x = Machine.New()
	x.State = s
	check(Machine.StopTarget(x) == nil, "nothing to stop in " .. s)
	check(not Machine.Can(x, "Cleanup"), "no cleanup from " .. s)
end
check(
	Machine.IsActive({ State = "Warning", History = {} }) and not Machine.IsActive(Machine.New()),
	"IsActive"
)

-- scheduling
local s = Config.Schedule
check(
	s.IntervalMinMinutes == 45 and s.IntervalMaxMinutes == 90 and s.MinPlayers == 2,
	"brief defaults"
)
check(Config.Warning.Seconds == 30, "30 s warning")
check(s.AutoSchedule == false, "auto schedule stays off until the event is finished")
check(Rules.NextIntervalSeconds(s, 0) == 45 * 60, "interval lower bound")
check(Rules.NextIntervalSeconds(s, 1) == 90 * 60, "interval upper bound")
check(Rules.NextIntervalSeconds(s, 0.5) == 67.5 * 60, "interval midpoint")
check(
	Rules.NextIntervalSeconds(
		{ IntervalMinMinutes = 90, IntervalMaxMinutes = 45, Probability = 1, MinPlayers = 2 },
		0
	) == 45 * 60,
	"swapped range tolerated"
)
check(not Rules.ShouldStart(s, 1, 0), "below minimum players")
check(Rules.ShouldStart(s, 2, 0.99), "at minimum players")
check(
	not Rules.ShouldStart(
		{ IntervalMinMinutes = 1, IntervalMaxMinutes = 1, Probability = 0.25, MinPlayers = 2 },
		5,
		0.5
	),
	"probability gate"
)

-- scaling
check(Rules.BossHealth(Config.Scaling, 1) == 6500, "boss health 1 player")
check(Rules.BossHealth(Config.Scaling, 4) == 11000, "boss health 4 players")
check(Rules.BossHealth(Config.Scaling, 0) == 6500, "boss health never below one participant")
check(Rules.EnemyCount(10, 1, Config.Scaling) == 10, "enemy count solo")
check(Rules.EnemyCount(10, 5, Config.Scaling) == 34, "enemy count scales")
check(
	Rules.EnemyCount(100, 10, Config.Scaling) == Config.Scaling.MaxActiveEnemies,
	"enemy count capped"
)
check(Rules.EnemyHealthMultiplier(Config.Scaling, 1) == 1, "solo enemy health")
check(Rules.EnemyHealthMultiplier(Config.Scaling, 5) == 2, "5 players double enemy health")

-- countdown
check(
	Rules.FormatCountdown(30) == "00:30" and Rules.FormatCountdown(0) == "00:00",
	"countdown format"
)
check(
	Rules.FormatCountdown(9.2) == "00:10" and Rules.FormatCountdown(-3) == "00:00",
	"countdown rounds up and clamps"
)
check(Rules.Remaining(10, 12) == 0 and Rules.Remaining(10, 4) == 6, "remaining clamps")
local crossed = Rules.CrossedMilestones(10.4, 9.9, { 10, 5 })
check(#crossed == 1 and crossed[1] == 10, "milestone 10 crossed once")
check(#Rules.CrossedMilestones(9.9, 9.5, { 10, 5 }) == 0, "milestone not re-fired")
check(#Rules.CrossedMilestones(10.2, 4.9, { 10, 5 }) == 2, "a long frame crosses both milestones")

-- enemies and waves
local Enemy = require("../src/shared/Jupiter/EnemyDefs")
for _, id in { "walker", "runner", "brute", "caster", "sentinel", "swarm" } do
	local d = Enemy.Variants[id]
	check(
		d and d.Health > 0 and d.Speed > 0 and d.Damage > 0 and d.Windup > 0,
		"variant " .. id .. " is complete"
	)
	check(d.Damage < 100, id .. " cannot one-shot a 100 HP player")
end
check(Enemy.Variants.brute.Heavy and not Enemy.Variants.walker.Heavy, "only brutes are poise-heavy")
check(
	Enemy.Variants.caster.Ranged and Enemy.Variants.sentinel.Blocks and Enemy.Variants.swarm.Flies,
	"role flags"
)
check(#Enemy.Waves == 4, "four waves")
local seen = {}
for i, w in Enemy.Waves do
	check(w.Id == i, "wave ids are sequential")
	check(
		w.Threat >= (Enemy.Waves[i - 1] and Enemy.Waves[i - 1].Threat or 0),
		"threat never drops across waves"
	)
	for _, g in w.Groups do
		check(Enemy.Variants[g.Type] ~= nil and g.Count > 0, "wave group refers to a real variant")
		seen[g.Type] = i
	end
end
check(
	seen.brute == 4 and seen.sentinel == 4 and seen.caster == 4 and seen.swarm == 4,
	"wave 4 uses every enemy type"
)
local w1 = Enemy.Waves[1]
local solo = Enemy.SpawnList(w1, 1, Config.Scaling, function()
	return 0.5
end)
check(#solo == 8, "wave 1 solo = 6 walkers + 2 runners")
local five = Enemy.SpawnList(w1, 5, Config.Scaling, function()
	return 0.5
end)
check(
	#five > #solo and #five == math.floor(6 * 3.4 + 0.5) + math.floor(2 * 3.4 + 0.5),
	"wave 1 scales with 5 players"
)
local hasBrute = false
for _, t in Enemy.SpawnList(Enemy.Waves[3], 1, Config.Scaling) do
	hasBrute = hasBrute or t == "brute"
end
check(hasBrute, "wave 3 brings brutes")

-- boss rules
local Boss = require("../src/shared/Jupiter/BossRules")
check(
	Boss.PhaseFor(1) == 1 and Boss.PhaseFor(0.71) == 1 and Boss.PhaseFor(0.70) == 2,
	"phase 1 -> 2 at 70%"
)
check(
	Boss.PhaseFor(0.36) == 2 and Boss.PhaseFor(0.35) == 3 and Boss.PhaseFor(0.01) == 3,
	"phase 2 -> 3 at 35%"
)
local function inR(_)
	return true
end
local function never(_)
	return false
end
for id, def in Boss.Attacks do
	check(
		def.Cooldown > 0 and def.Recovery > 0 and def.Weight > 0,
		id .. " has a cooldown, a recovery window and weight"
	)
end
check(
	Boss.Attacks.TheFinalExpedition.MinPhase == 3
		and Boss.Attacks.GravitationalLockdown.MinPhase == 3,
	"phase 3 kit"
)
check(
	Boss.Attacks.ThousandKeyExecution.MinPhase == 2
		and Boss.Attacks.KeymastersArmy.MinPhase == 2
		and Boss.Attacks.OrbitalKeyRain.MinPhase == 2,
	"phase 2 kit"
)
check(
	Boss.Attacks.KeyBarrage.MinPhase == 1
		and Boss.Attacks.KeyFist.MinPhase == 1
		and Boss.Attacks.GravitySlam.MinPhase == 1
		and Boss.Attacks.JudgmentKey.MinPhase == 1,
	"phase 1 kit"
)
check(
	Boss.Attacks.Katana == nil and Boss.Attacks.SamuraisJudgment == nil,
	"the boss has no sword attacks (lore: that is playable Mateo)"
)
local last = {}
local seenP1 = {}
for i = 1, 200 do
	local pick = Boss.Choose(1, i * 20, {}, nil, inR, function()
		return (i % 97) / 97
	end)
	check(pick ~= nil and Boss.Attacks[pick].MinPhase <= 1, "phase 1 only picks phase 1 attacks")
	seenP1[pick] = true
end
check(seenP1.KeyBarrage and seenP1.KeyFist, "phase 1 variety")
check(Boss.Choose(1, 100, {}, "KeyBarrage", inR, function()
	return 0
end) ~= "KeyBarrage", "never repeats the previous attack")
check(Boss.Choose(1, 100, {}, nil, never, function()
	return 0.99
end) ~= "KeyFist", "melee needs a target in range")
local allUsed = {}
for id in Boss.Attacks do
	allUsed[id] = 99
end
check(Boss.Choose(3, 100, allUsed, nil, inR, function()
	return 0
end) == nil, "nothing is picked while everything is on cooldown")
local seen3 = {}
for i = 1, 400 do
	local pick = Boss.Choose(3, i * 100, last, nil, inR, function()
		return (i * 37 % 101) / 101
	end)
	seen3[pick] = true
end
check(
	seen3.TheFinalExpedition and seen3.GravitationalLockdown and seen3.KeyBarrage,
	"phase 3 can use its whole kit"
)
check(
	Boss.GapSeconds(1) > Boss.GapSeconds(2) and Boss.GapSeconds(2) > Boss.GapSeconds(3),
	"later phases attack faster"
)
check(
	Boss.ImpactCount(12, 1, 30) == 12
		and Boss.ImpactCount(12, 6, 30) == 22
		and Boss.ImpactCount(12, 20, 30) == 30,
	"impact count scales and caps"
)
check(
	Boss.InsideShelter(0, 5, 0, 0, 4, 0, 15)
		and not Boss.InsideShelter(20, 5, 0, 0, 4, 0, 15)
		and not Boss.InsideShelter(0, 60, 0, 0, 4, 0, 15),
	"shelter geometry"
)
check(
	Boss.TargetMode(0.1) == "Nearest"
		and Boss.TargetMode(0.6) == "Random"
		and Boss.TargetMode(0.9) == "TopDamage",
	"target modes"
)
local D = Config.Boss.Damage
check(
	D.JudgmentKey > 100 and D.Lockdown > 100 and D.FinalExpedition > 1000,
	"lethal attacks one-shot a 100 HP player"
)
check(
	D.KeyBarrage < 30 and D.KeyFist < 100 and D.GravitySlam < 100,
	"basic attacks do not one-shot a full-health player"
)
check(Config.Boss.LockdownPull < 22, "the lockdown pull is slower than a player's walk speed")

print(`jupiter tests: {passed} checks passed`)
