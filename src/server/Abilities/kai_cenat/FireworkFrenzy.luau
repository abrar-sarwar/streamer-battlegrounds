--!strict
-- FIREWORK FRENZY (awakened 1): Kai spots a pile of fictional fireworks ahead, panics and runs away from it; the
-- server then fires FIVE scripted blasts (5 + 6 + 7 + 8 + 19 = 45) at server-chosen positions around the pile.
-- Every blast hits each fighter at most once, so the 45 total per opponent is a hard cap; blasts are hit only if
-- the target is inside that blast's radius AND has a clear line from the blast (no damage through walls). The warning
-- (a ground ring over the whole area) shows for FirstBlastAt seconds before the first blast, so it can be left.
-- No physics objects exist on the server: the pile, rockets and smoke are client cosmetics driven by these events.
local Workspace = game:GetService("Workspace")
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

local function clear(from: Vector3, to: Vector3): boolean
	local skip: { Instance } = {}
	for model in CombatService.All() do
		table.insert(skip, model)
	end
	losParams.FilterDescendantsInstances = skip
	return Workspace:Raycast(from, to - from, losParams) == nil
end

local function groundAt(pos: Vector3): Vector3?
	losParams.FilterDescendantsInstances = {}
	local r = Workspace:Raycast(pos + Vector3.new(0, 30, 0), Vector3.new(0, -80, 0), losParams)
	return if r then r.Position else nil
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Firework
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits

	task.spawn(function()
		CombatService.TakeControl(ent)
		local look = CombatService.FlatLook(ent.Root)
		local pile = groundAt(ent.Root.Position + look * cfg.PileDistance)
			or (ent.Root.Position + look * cfg.PileDistance - Vector3.new(0, 3, 0))
		c.Emit("Reveal", pile, cfg.Radius)
		if not Common.Wait(c, cfg.Reveal) then
			return c.Finish(false)
		end
		-- panic run away from the pile, stopping short of walls
		local away = Common.DirTo(ent, ent.Root.Position + (ent.Root.Position - pile))
		local wallParams = RaycastParams.new()
		wallParams.FilterDescendantsInstances = { ent.Model }
		wallParams.FilterType = Enum.RaycastFilterType.Exclude
		local room = Workspace:Raycast(ent.Root.Position, away * (cfg.FleeDistance + 4), wallParams)
		local dist = if room then math.max(0, room.Distance - 4) else cfg.FleeDistance
		c.Emit("Panic", away)
		CombatService.Push(ent, away * (dist / cfg.Flee), cfg.Flee, true)
		Common.Wait(c, cfg.Flee)
		Common.KeepAlive(c, 4)
		c.Emit("Launch", pile)
		if not Common.Wait(c, math.max(0, cfg.FirstBlastAt - cfg.Reveal - cfg.Flee) + 0.2) then
			return c.Finish(false)
		end

		-- blast positions: server-chosen, ring around the pile, escalating outward, all on valid ground
		local rng = Random.new(math.floor(os.clock() * 1000) % 100000)
		local started = rng:NextNumber(0, math.pi * 2)
		for i = 1, cfg.Blasts do
			if not c.Alive() then
				return c.Finish(false)
			end
			local final = i == cfg.Blasts
			local radius: number = if final then cfg.FinalRadius else cfg.BlastRadius
			local at = pile
			if not final then
				local ang = started + (i - 1) * 2.4
				local r = (cfg.Radius - cfg.BlastRadius) * (0.25 + 0.7 * (i / cfg.Blasts))
				at = groundAt(pile + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)) or pile
			end
			c.Emit("Blast", i, at, radius, final)
			local base: number = hits[i]
			for _, v in Common.InRadius(ent, at, radius, 16) do
				if v.State ~= "Dead" and clear(at + Vector3.new(0, 3, 0), v.Root.Position) then
					local off = Vector3.new(v.Root.Position.X - at.X, 0, v.Root.Position.Z - at.Z)
					local dir = if off.Magnitude > 1e-3 then off.Unit else Vector3.zAxis
					local spec: any = {
						Base = base,
						Bonus = c.Bonus,
						Direction = dir,
						Kind = c.Id .. "_b" .. i,
						Strength = if final then 2.4 else 1.1,
						Uncounterable = true,
					}
					if final then
						spec.Ragdoll = cfg.FinalRagdoll
						spec.Velocity = dir * cfg.FinalKnockback + Vector3.new(0, cfg.FinalLift, 0)
						spec.PushTime = 0.4
					else
						spec.Hitstun = cfg.HitstunPerBlast
						spec.Velocity = Vector3.new(0, 16, 0) + dir * 8
						spec.PushTime = 0.22
					end
					CombatService.ApplyHit(ent, v, spec)
				end
			end
			if not Common.Wait(c, if i == cfg.Blasts - 1 then cfg.FinalPause else cfg.BlastGap) then
				return c.Finish(false)
			end
		end
		c.Emit("Celebrate")
		Common.Wait(c, cfg.Recovery)
		c.Finish(true)
	end)
end
