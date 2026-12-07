--!strict
-- Shared plumbing for Kai's ability runners: the cast context (interrupt checks, cooldown, Hype budget, finish +
-- dance recovery) and a few small server helpers. Presentation never lives here, only authoritative timing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local KaiService = require("../../Combat/KaiService")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config)

local Common = {}

export type Ctx = {
	Ent: CombatService.Entity,
	Seq: number,
	Id: string,
	Hits: { number },
	Bonus: number,
	Fx: (...any) -> (),
	Alive: () -> boolean,
	Finish: (dance: boolean?) -> (),
	Emit: (...any) -> (), -- fx("Ability", model, id, ...)
}

-- Begins a cast: Casting state, cooldown, Hype budget. `maxTime` bounds the Casting state (the state cap is 4 s, so
-- long sequences call KeepAlive to renew it while they are still valid).
function Common.Start(ent: CombatService.Entity, ability: any, maxTime: number?): Ctx
	CombatService.SetState(ent, "Casting", maxTime or 4)
	CombatService.StartCooldown(ent, ability)
	KaiService.BeginUse(ent, ability.Id)
	local seq = ent.Seq
	local id: string = ability.Id
	local fx = CombatService.Fx
	local ctx: Ctx
	ctx = {
		Ent = ent,
		Seq = seq,
		Id = id,
		Hits = ability.Hits,
		Bonus = CombatService.PassiveBonus(ent),
		Fx = fx,
		Alive = function(): boolean
			return ent.Alive
				and ent.Seq == seq
				and ent.State == "Casting"
				and ent.Model.Parent ~= nil
		end,
		Emit = function(...: any)
			fx("Ability", ent.Model, id, ...)
		end,
		Finish = function(dance: boolean?)
			if ent.Seq == seq and ent.State == "Casting" then
				CombatService.SetState(ent, "Idle")
				if dance and ent.Alive then
					KaiService.Dance(ent)
				end
			end
			fx("Ability", ent.Model, id, "End")
		end,
	}
	return ctx
end

-- Renews the Casting timer (setState caps a single timed state at Safety.MaxStunTime).
function Common.KeepAlive(ctx: Ctx, seconds: number)
	local ent = ctx.Ent
	if ctx.Alive() then
		ent.StateUntil = CombatService.Now() + math.min(seconds, Config.Safety.MaxStunTime)
	end
end

function Common.Present(e: CombatService.Entity): boolean
	return e.Alive and e.Model.Parent ~= nil and e.Root.Parent ~= nil
end

local BLOCKED_STATES = { Dead = true, Grabbed = true, Awakening = true, Cinematic = true }
function Common.Grabbable(v: CombatService.Entity): boolean
	return v.Alive and not BLOCKED_STATES[v.State] and CombatService.Now() >= v.InvulnUntil
end

-- Flat unit direction from `ent` to a point (falls back to its look vector).
function Common.DirTo(ent: CombatService.Entity, pos: Vector3): Vector3
	local d = Vector3.new(pos.X - ent.Root.Position.X, 0, pos.Z - ent.Root.Position.Z)
	return if d.Magnitude > 1e-3 then d.Unit else CombatService.FlatLook(ent.Root)
end

function Common.Face(ent: CombatService.Entity, pos: Vector3)
	local from = ent.Root.Position
	local to = Vector3.new(pos.X, from.Y, pos.Z)
	if (to - from).Magnitude > 0.4 then
		ent.Root.CFrame = CFrame.lookAt(from, to)
	end
end

-- Entity within a flat radius of `origin` (alive, not the caster), nearest first.
function Common.InRadius(
	ent: CombatService.Entity,
	origin: Vector3,
	radius: number,
	maxHeight: number?
): { CombatService.Entity }
	local list: { CombatService.Entity } = {}
	for _, e in CombatService.All() do
		if e ~= ent and e.Alive then
			local off = e.Root.Position - origin
			if
				Vector3.new(off.X, 0, off.Z).Magnitude <= radius
				and math.abs(off.Y) <= (maxHeight or 14)
			then
				table.insert(list, e)
			end
		end
	end
	table.sort(list, function(a, b)
		return (a.Root.Position - origin).Magnitude < (b.Root.Position - origin).Magnitude
	end)
	return list
end

-- Wait that bails out the moment the cast is interrupted. Returns false when it was.
function Common.Wait(ctx: Ctx, seconds: number): boolean
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if not ctx.Alive() then
			return false
		end
		task.wait()
	end
	return ctx.Alive()
end

return Common
