--!strict
-- THE FORBIDDEN DOOR: a locked doorway rises, opens and pulls. The pull drift is applied by each affected client
-- (so dashing still works); capture is decided ONLY by the server from positions (CaptureRadius while pulling,
-- GripRadius when it shuts), so ignoring the drift does not help. Captives are held where they stand (never moved
-- off the map), hidden by clients, protected from outside damage, then thrown out and damaged. Every exit path
-- (death, interrupt, disconnect) frees them. One door per victim: a held player cannot be captured again.
-- Fx: Summon(cframe) | Unlock | Open(radius, v0, v1, duration) | Capture(victim) | Close | Lock |
--     Release(victims, position) | Collapse | End
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatService = require("../../Combat/CombatService")
local Cast = require("./Cast")
local C = require(ReplicatedStorage:WaitForChild("Shared").Combat.Config).Joe.Door

local held: { [Cast.Entity]: boolean } = setmetatable({}, { __mode = "k" }) :: any

return function(ent: Cast.Entity, ability: any)
	Cast.Run(ent, ability, function(s)
		local look = CombatService.FlatLook(ent.Root)
		local from = ent.Root.Position
		local ahead = Cast.Destination(ent, from, from + look * C.Distance) or from + look * 6
		local floorY = (CombatService.FloorUnder(ent) or from.Y - 3)
		local door = Vector3.new(ahead.X, floorY, ahead.Z)
		local centre = Vector3.new(ahead.X, from.Y, ahead.Z)
		local captives: { Cast.Entity } = {}

		local function free(v: Cast.Entity)
			held[v] = nil
			v.Protected = false
			if v.Root.Parent then
				v.Root.Anchored = false
			end
			if v.Alive and v.State == "Grabbed" then
				CombatService.SetState(v, "Idle")
			end
		end
		s.OnCleanup(function()
			for _, v in captives do
				if held[v] then
					free(v)
				end
			end
			table.clear(captives)
		end)

		local function capture(v: Cast.Entity)
			if #captives >= C.MaxCaptured or held[v] then
				return
			end
			held[v] = true
			CombatService.SetState(v, "Grabbed")
			v.Root.AssemblyLinearVelocity = Vector3.zero
			v.Root.Anchored = true
			v.Protected = true
			table.insert(captives, v)
			s.Fx("Capture", v.Model)
		end
		local function inReach(v: Cast.Entity, radius: number): boolean
			if v == ent or not Cast.Eligible(v) then
				return false
			end
			local off = v.Root.Position - centre
			return Vector3.new(off.X, 0, off.Z).Magnitude <= radius
				and math.abs(off.Y) <= 10
				and Cast.Clear(centre, v.Root.Position)
		end

		s.Fx("Summon", CFrame.lookAt(door, door - look))
		if not s.Wait(C.Summon) then
			return
		end
		s.Fx("Unlock")
		if not s.Wait(C.Unlock) then
			return
		end
		s.Fx("Open", C.PullRadius, C.PullSpeedStart, C.PullSpeedEnd, C.Pull, centre)
		local t0 = os.clock()
		while os.clock() - t0 < C.Pull do
			local u = (os.clock() - t0) / C.Pull
			for _, v in CombatService.All() do
				if inReach(v, C.CaptureRadius) then
					capture(v)
				elseif v.IsDummy and inReach(v, C.PullRadius) and v.State ~= "Ragdolled" then
					-- server-simulated dummies have no client to drift them
					local dir = Cast.Flat(centre - v.Root.Position, look)
					local speed = C.PullSpeedStart + (C.PullSpeedEnd - C.PullSpeedStart) * u
					CombatService.Push(v, dir * speed, 0.1, true)
				end
			end
			if not s.Wait(0.05) then
				return
			end
		end
		for _, v in CombatService.All() do
			if inReach(v, C.GripRadius) then
				capture(v)
			end
		end
		s.Fx("Close")
		if not s.Wait(0.4) then
			return
		end
		s.Fx("Lock")
		if not s.Wait(C.Locked) then
			return
		end
		local models = {}
		local out = table.clone(captives)
		for _, v in out do
			table.insert(models, v.Model)
		end
		s.Fx("Release", models, centre)
		for i, v in out do
			free(v)
			if v.Alive then
				local base = Cast.Flat(v.Root.Position - centre, -look)
				local dir = CFrame.Angles(0, (i - 1) * 0.35, 0):VectorToWorldSpace(base)
				CombatService.ApplyHit(ent, v, {
					Base = ability.Hits[1],
					Bonus = s.Bonus,
					Direction = dir,
					Kind = ability.Id,
					Uncounterable = true,
					Strength = 2,
					Ragdoll = C.Ragdoll,
					Velocity = dir * C.Eject + Vector3.new(0, C.Lift, 0),
					PushTime = 0.35,
				})
			end
		end
		table.clear(captives)
		s.Wait(C.Recovery)
		s.Fx("Collapse")
	end)
end
