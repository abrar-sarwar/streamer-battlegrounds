--!strict
-- Joe's PARANOIA passive: per-opponent pressure, ticked at a low rate. Cosmetic stages go only to the affected
-- player; the only gameplay effect is the damage bonus at the last stage. Disable with Config.Joe.Paranoia.Enabled.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Combat.Config)
local Paranoia = require(Shared.Combat.Paranoia)
local CombatService = require("./CombatService")

local P = Config.Joe.Paranoia
type Pair = { State: any, Stage: number }
local pairsByJoe: { [CombatService.Entity]: { [CombatService.Entity]: Pair } } = {}

CombatService.TargetBonus = function(attacker: CombatService.Entity, target: CombatService.Entity)
	local t = pairsByJoe[attacker]
	local p = t and t[target]
	if not p or not attacker.Dev.PassiveEnabled then
		return 0
	end
	return Paranoia.Bonus(p.State)
end

local function notify(victim: CombatService.Entity, joe: CombatService.Entity, stage: number)
	if victim.Player then
		CombatService.Remotes.Fx:FireClient(victim.Player, "Paranoia", joe.Model, stage)
	end
end

local function drop(joe: CombatService.Entity, victim: CombatService.Entity)
	local t = pairsByJoe[joe]
	local p = t and t[victim]
	if t and p then
		if p.Stage > 0 then
			notify(victim, joe, 0)
		end
		t[victim] = nil
	end
end

local function isJoe(e: CombatService.Entity): boolean
	return e.Alive and e.Streamer ~= nil and (e.Streamer :: any).Id == "joe"
end

task.spawn(function()
	while P.Enabled do
		task.wait(P.Tick)
		local all = CombatService.All()
		local now = CombatService.Now()
		for joe, t in pairsByJoe do
			if not isJoe(joe) or all[joe.Model] ~= joe then
				for victim in t do
					drop(joe, victim)
				end
				pairsByJoe[joe] = nil
			else
				for victim in t do
					if not victim.Alive or all[victim.Model] ~= victim then
						drop(joe, victim)
					end
				end
			end
		end
		for _, joe in all do
			if not isJoe(joe) then
				continue
			end
			local t = pairsByJoe[joe] or {}
			pairsByJoe[joe] = t
			for _, other in all do
				if other == joe or not other.Alive then
					continue
				end
				local engaged = (other.Root.Position - joe.Root.Position).Magnitude <= P.Radius
					and (
						now - joe.LastCombat <= P.CombatMemory
						or now - other.LastCombat <= P.CombatMemory
					)
				local p = t[other]
				if not p then
					if not engaged then
						continue
					end
					p = { State = Paranoia.New(), Stage = 0 }
					t[other] = p
				end
				Paranoia.Step(p.State, P.Tick, engaged)
				local stage = Paranoia.Stage(p.State)
				if stage ~= p.Stage then
					p.Stage = stage
					notify(other, joe, stage)
				end
				if p.State.Time <= 0 then
					drop(joe, other)
				end
			end
		end
	end
end)

return {}
