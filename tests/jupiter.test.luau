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

print(`jupiter tests: {passed} checks passed`)
