--!strict
-- Cooperative survival: four escalating waves of Key Infected. Pure orchestration; the event service gives it a
-- context (who is alive, how to revive, whether the run was cancelled) so this module never owns event state.
-- Returns "Cleared" | "Defeat" | "Stopped".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Jupiter.JupiterEventConfig)
local EnemyDefs = require(Shared.Jupiter.EnemyDefs)
local EventRules = require(Shared.Jupiter.EventRules)
local CombatService = require("../Combat/CombatService")
local Remotes = require("./JupiterRemotes")
local World = require("./JupiterWorldService")
local Infected = require("./KeyInfectedService")
local Objectives = require("./ObjectiveService")

export type Context = {
	Running: () -> boolean, -- false once the run was cancelled or a stop requested
	Alive: () -> { CombatService.Entity }, -- participants currently able to fight
	Count: () -> number, -- participants in the event (alive or spectating)
	Revive: () -> (), -- bring spectators back
	Restart: () -> number?, -- dev: jump to this wave (consumed when read)
	Warp: (zone: number) -> (), -- bring anyone still behind up to the stage entrance
	Abort: () -> boolean, -- dev: stop the waves and go to the boss
}

local SurvivalWaveService = {}

local pendingRestart: number? = nil

local function attr(name: string, value: any)
	Remotes.Folder:SetAttribute(name, value)
end

local function announce(title: string, sub: string)
	Remotes.Event:FireAllClients("Banner", title, sub)
end

-- Enemies burst from the ground in a ring 38 to 62 studs around a random living player (so the fight starts right
-- where the players are standing instead of after a minute's walk); the fixed spawn points are only a fallback.
local ringParams = RaycastParams.new()
ringParams.FilterType = Enum.RaycastFilterType.Exclude

local function pickSpawn(alive: { CombatService.Entity }, stage: number): Vector3
	local zone = World.Zones[stage]
	local function inStage(p: Vector3): boolean
		local rel = p - World.Origin
		return math.abs(rel.X) < zone.HalfWidth - 6
			and rel.Z < zone.ZStart - 6
			and rel.Z > zone.ZEnd + 6
	end
	if #alive > 0 then
		local anchor = alive[math.random(1, #alive)].Root.Position
		local filter = {}
		for _, e in alive do
			table.insert(filter, e.Model)
		end
		ringParams.FilterDescendantsInstances = filter
		for _ = 1, 8 do
			local a = math.random() * math.pi * 2
			local r = 32 + math.random() * 26
			local from = anchor + Vector3.new(math.cos(a) * r, 40, math.sin(a) * r)
			local hit = Workspace:Raycast(from, Vector3.new(0, -120, 0), ringParams)
			if
				hit
				and hit.Normal.Y > 0.7
				and math.abs(hit.Position.Y - anchor.Y) < 8
				and inStage(hit.Position)
			then
				return hit.Position + Vector3.new(0, 3, 0)
			end
		end
	end
	-- fallback: the far end of the current stage
	return World.Origin + Vector3.new(math.random(-30, 30), 3, zone.ZEnd + math.random(14, 40))
end

local function sleep(ctx: Context, seconds: number): boolean
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if not ctx.Running() then
			return false
		end
		task.wait(0.1)
	end
	return ctx.Running()
end

-- A giant key falls out of the sky onto (near) a random participant: marked circle, then the impact. Not a lot, but
-- enough to keep players moving.
local function meteor(alive: { CombatService.Entity })
	if #alive == 0 then
		return
	end
	local victim = alive[math.random(1, #alive)]
	local c = victim.Root.Position
	local ground = Vector3.new(
		c.X + math.random(-10, 10),
		c.Y - victim.Root.Size.Y / 2 - victim.Humanoid.HipHeight,
		c.Z + math.random(-10, 10)
	)
	Remotes.Fx:FireAllClients("Telegraph", "Circle", ground + Vector3.new(0, 0.2, 0), 9, 1.8)
	Remotes.Fx:FireAllClients("Boss", "KeyRain", { ground }, 0.4, "meteor")
	task.delay(2.0, function()
		Remotes.Fx:FireAllClients("Shake", 0.45, 0.4, ground)
		for _, e in alive do
			if e.Alive and (e.Root.Position - ground).Magnitude <= 9 then
				local off =
					Vector3.new(e.Root.Position.X - ground.X, 0, e.Root.Position.Z - ground.Z)
				local dir = if off.Magnitude > 0.1 then off.Unit else Vector3.zAxis
				CombatService.ApplyHit(nil, e, {
					Base = 9,
					Direction = dir,
					Kind = "key_meteor",
					Uncounterable = true,
					Strength = 1,
					Hitstun = 0.5,
					Ragdoll = 0.6,
					Velocity = dir * 26 + Vector3.new(0, 22, 0),
					PushTime = 0.3,
				})
			end
		end
	end)
end

local function runWave(ctx: Context, wave: EnemyDefs.Wave): string
	local S = Config.Survival
	attr("Wave", wave.Id)
	attr("Threat", wave.Threat)
	attr("Corruption", wave.Corruption)
	announce("WAVE " .. wave.Id, wave.Name)
	Remotes.Event:FireAllClients("Transmission", wave.Message)
	-- push forward: open the way, mark it, and wait for the squad to get there
	local stage = Objectives.StageOf(wave.Id)
	for g = 1, stage do
		World.OpenGate(g)
	end
	World.SetCheckpoint(stage)
	local entrance = World.Origin + Vector3.new(0, 0, World.Zones[stage].ZStart - 20)
	Objectives.Show(
		"ADVANCE",
		"Move into " .. World.Zones[stage].Name,
		entrance + Vector3.new(0, 10, 0)
	)
	local waited = os.clock()
	while os.clock() - waited < 45 do
		if not ctx.Running() then
			return "Stopped"
		end
		if ctx.Abort() then
			return "Aborted"
		end
		local arrived = false
		for _, e in ctx.Alive() do
			if e.Root.Position.Z < entrance.Z + 14 then
				arrived = true
			end
		end
		if arrived and os.clock() - waited >= S.IntermissionSeconds then
			break
		end
		task.wait(0.2)
	end
	ctx.Warp(stage)
	local objective = Objectives.Begin(wave.Id)
	local function finish(result: string): string
		objective.Cleanup()
		Objectives.Show(nil, nil, nil)
		return result
	end
	local list = EnemyDefs.SpawnList(wave, ctx.Count(), Config.Scaling)
	local healthMult = EventRules.EnemyHealthMultiplier(Config.Scaling, ctx.Count())
	local index = 1
	local started = os.clock()
	local nextMeteor = os.clock() + 9
	local nextReinforce = 0
	local last = os.clock()
	attr("Remaining", #list)
	while true do
		if not ctx.Running() then
			return finish("Stopped")
		end
		local alive = ctx.Alive()
		if #alive == 0 then
			return finish("Defeat")
		end
		if ctx.Abort() then
			return finish("Aborted")
		end
		local jump = ctx.Restart()
		if jump then
			pendingRestart = jump
			return finish("Restart")
		end
		local now = os.clock()
		local complete = objective.Update(alive, now - last)
		last = now
		if os.clock() >= nextMeteor then
			nextMeteor = os.clock() + 11 + math.random() * 7
			meteor(alive)
		end
		-- trickle enemies in, never above the server cap
		if index <= #list then
			local spawned = 0
			while
				spawned < S.SpawnBatch
				and index <= #list
				and Infected.Count() < Config.Scaling.MaxActiveEnemies
			do
				local en = Infected.Spawn(list[index], pickSpawn(alive, stage), healthMult, false)
				if en then
					spawned += 1
				end
				index += 1 -- a failed spawn (model error) is skipped, never retried forever
			end
		end
		local remaining = (#list - index + 1) + Infected.Count()
		attr("Remaining", remaining)
		if complete and remaining <= 0 then
			break
		end
		-- the war does not stop while the job is unfinished
		if not complete and index > #list and Infected.Count() < 6 and now >= nextReinforce then
			nextReinforce = now + 8
			for k = 1, 3 do
				Infected.Spawn(
					if k == 1 then "runner" else "walker",
					pickSpawn(alive, stage),
					healthMult,
					false
				)
			end
		end
		if complete and index > #list and os.clock() - started > S.MaxWaveSeconds then
			warn("[Jupiter] wave timeout: dissolving unreachable stragglers")
			Infected.DissolveAll()
			break
		end
		task.wait(S.SpawnInterval)
	end
	attr("Remaining", 0)
	return finish("Cleared")
end

-- The last infected stop moving and stand frozen, facing the Cathedral; the world goes quiet.
local function silence()
	attr("Threat", 0)
	attr("Corruption", 1)
	Remotes.Event:FireAllClients("Silence")
	local cathedral = World.ArenaCenter
	local n = Config.Survival.FrozenWatchers
	for i = 1, n do
		local a = (i / n) * math.pi
		local pos = World.Origin + Vector3.new(math.cos(a) * 44, 4, -640 - math.sin(a) * 50)
		Infected.SpawnFrozen(if i % 4 == 0 then "brute" else "walker", pos, cathedral)
	end
end

function SurvivalWaveService.Run(ctx: Context, firstWave: number?): string
	local S = Config.Survival
	local i = firstWave or 1
	if not sleep(ctx, S.StartDelay) then
		return "Stopped"
	end
	while i <= #EnemyDefs.Waves do
		local result = runWave(ctx, EnemyDefs.Waves[i])
		if result == "Restart" then
			Infected.DissolveAll()
			i = pendingRestart or i
			pendingRestart = nil
			continue
		end
		if result ~= "Cleared" then
			Infected.DissolveAll()
			return result
		end
		if i < #EnemyDefs.Waves then
			-- recovery window: revive the fallen, heal everyone
			announce("WAVE " .. i .. " CLEARED", "RECOVER")
			ctx.Revive()
			for _, e in ctx.Alive() do
				CombatService.Heal(e, e.MaxHealth * S.RecoveryHealFraction)
			end
			if not sleep(ctx, S.RecoverySeconds) then
				return "Stopped"
			end
		end
		i += 1
	end
	ctx.Revive()
	silence()
	attr("Wave", 0)
	return "Cleared"
end

return SurvivalWaveService
