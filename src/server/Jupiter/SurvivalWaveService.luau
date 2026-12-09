--!strict
-- Cooperative survival: four escalating waves of Key Infected. Pure orchestration; the event service gives it a
-- context (who is alive, how to revive, whether the run was cancelled) so this module never owns event state.
-- Returns "Cleared" | "Defeat" | "Stopped".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Jupiter.JupiterEventConfig)
local EnemyDefs = require(Shared.Jupiter.EnemyDefs)
local EventRules = require(Shared.Jupiter.EventRules)
local CombatService = require("../Combat/CombatService")
local Remotes = require("./JupiterRemotes")
local World = require("./JupiterWorldService")
local Infected = require("./KeyInfectedService")

export type Context = {
	Running: () -> boolean, -- false once the run was cancelled or a stop requested
	Alive: () -> { CombatService.Entity }, -- participants currently able to fight
	Count: () -> number, -- participants in the event (alive or spectating)
	Revive: () -> (), -- bring spectators back
	Restart: () -> number?, -- dev: jump to this wave (consumed when read)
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

local function pickSpawn(alive: { CombatService.Entity }): Vector3
	local points = World.EnemySpawns
	local ok: { Vector3 } = {}
	for _, p in points do
		local far = true
		for _, e in alive do
			local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(
				e.Root.Position.X,
				0,
				e.Root.Position.Z
			)).Magnitude
			if d < Config.Survival.SpawnMinDistance then
				far = false
				break
			end
		end
		if far then
			table.insert(ok, p)
		end
	end
	local pool = if #ok > 0 then ok else points
	local base = pool[math.random(1, #pool)]
	return base + Vector3.new(math.random(-12, 12), 0, math.random(-12, 12))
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

local function runWave(ctx: Context, wave: EnemyDefs.Wave): string
	local S = Config.Survival
	attr("Wave", wave.Id)
	attr("Threat", wave.Threat)
	attr("Corruption", wave.Corruption)
	announce("WAVE " .. wave.Id, wave.Name)
	Remotes.Event:FireAllClients("Transmission", wave.Message)
	if not sleep(ctx, S.IntermissionSeconds) then
		return "Stopped"
	end
	local list = EnemyDefs.SpawnList(wave, ctx.Count(), Config.Scaling)
	local healthMult = EventRules.EnemyHealthMultiplier(Config.Scaling, ctx.Count())
	local index = 1
	local started = os.clock()
	attr("Remaining", #list)
	while true do
		if not ctx.Running() then
			return "Stopped"
		end
		local alive = ctx.Alive()
		if #alive == 0 then
			return "Defeat"
		end
		if ctx.Abort() then
			return "Aborted"
		end
		local jump = ctx.Restart()
		if jump then
			pendingRestart = jump
			return "Restart"
		end
		-- trickle enemies in, never above the server cap
		if index <= #list then
			local spawned = 0
			while
				spawned < S.SpawnBatch
				and index <= #list
				and Infected.Count() < Config.Scaling.MaxActiveEnemies
			do
				local en = Infected.Spawn(list[index], pickSpawn(alive), healthMult, false)
				if en then
					spawned += 1
				end
				index += 1 -- a failed spawn (model error) is skipped, never retried forever
			end
		end
		local remaining = (#list - index + 1) + Infected.Count()
		attr("Remaining", remaining)
		if remaining <= 0 then
			break
		end
		if index > #list and os.clock() - started > S.MaxWaveSeconds then
			warn("[Jupiter] wave timeout: dissolving unreachable stragglers")
			Infected.DissolveAll()
			break
		end
		task.wait(S.SpawnInterval)
	end
	attr("Remaining", 0)
	return "Cleared"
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
		local pos = World.Origin + Vector3.new(math.cos(a) * 70 - 0, 4, -120 - math.sin(a) * 60)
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
