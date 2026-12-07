--!strict
-- BROKEN CHAIR (key 4): Kai reveals a wrecked gaming chair, picks it up, steps and throws it. The server simulates a
-- swept-sphere projectile (no unrestricted physics, no tunnelling: each step is a Spherecast + a closest-point test
-- against every fighter along the segment). First fighter or wall wins; one hit total (22, guard break, ragdoll).
-- The client builds the chair and fragments cosmetically from the Release/Impact events; fragments carry no damage.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude

-- Distance from point p to segment a-b.
local function segDist(p: Vector3, a: Vector3, b: Vector3): (number, number)
	local ab = b - a
	local len2 = ab:Dot(ab)
	local u = if len2 > 1e-6 then math.clamp((p - a):Dot(ab) / len2, 0, 1) else 0
	return (p - (a + ab * u)).Magnitude, u
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Chair
	local c = Common.Start(ent, ability, 4)

	task.spawn(function()
		c.Emit("Reveal") -- chair appears beside him (client)
		local t0 = os.clock()
		while os.clock() - t0 < cfg.ReleaseAt do
			if not c.Alive() then
				return c.Finish(false)
			end
			local left = cfg.ReleaseAt - (os.clock() - t0)
			if left < 0.55 and left > 0.5 then
				c.Emit("Pickup")
			end
			task.wait()
		end
		if not c.Alive() then
			return c.Finish(false)
		end
		-- aim: facing direction at release; pitch intent from the client is clamped and only tilts the throw
		local look = CombatService.FlatLook(ent.Root)
		local pitch = math.rad(math.clamp(ent.LookPitch, -25, 25))
		local dir = (look * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)).Unit
		local origin = ent.Root.Position + Vector3.new(0, 1.5, 0) + look * 2
		c.Emit("Release", origin, dir, cfg.Speed, cfg.Range)

		local travelled = 0
		local pos = origin
		local hit: CombatService.Entity? = nil
		local hitPos: Vector3? = nil
		local wall = false
		local last = os.clock()
		while travelled < cfg.Range and not hit and not wall do
			RunService.Heartbeat:Wait()
			local now = os.clock()
			local step = math.min(cfg.Speed * math.min(now - last, 0.1), cfg.Range - travelled)
			last = now
			if step <= 0 then
				break
			end
			local nextPos = pos + dir * step
			wallParams.FilterDescendantsInstances = {
				ent.Model,
				table.unpack((function()
					local skip: { Instance } = {}
					for model in CombatService.All() do
						table.insert(skip, model)
					end
					return skip
				end)()),
			}
			local ray = Workspace:Spherecast(pos, cfg.Radius * 0.6, dir * step, wallParams)
			local endPos = if ray then ray.Position else nextPos
			-- nearest fighter along the segment wins (character hit beats a wall behind it)
			local bestU = math.huge
			for _, e in CombatService.All() do
				if e ~= ent and e.Alive then
					local d, u = segDist(e.Root.Position + Vector3.new(0, 0.5, 0), pos, endPos)
					if d <= cfg.Radius + 1.5 and u < bestU then
						bestU, hit = u, e
					end
				end
			end
			if hit then
				hitPos = pos + (endPos - pos) * math.min(bestU, 1)
			elseif ray then
				wall = true
				hitPos = ray.Position
			end
			travelled += step
			pos = nextPos
		end
		local finalPos = hitPos or pos
		if hit then
			local victim: CombatService.Entity = hit
			local hdir = Common.DirTo(ent, victim.Root.Position)
			local r = CombatService.ApplyHit(ent, victim, {
				Base = c.Hits[1],
				Bonus = c.Bonus,
				Direction = dir * Vector3.new(1, 0, 1),
				Kind = c.Id,
				Strength = 1.8,
				GuardBreak = true,
				Ragdoll = cfg.Ragdoll,
				Velocity = hdir * cfg.Knockback + Vector3.new(0, cfg.Lift, 0),
				PushTime = 0.35,
			})
			c.Emit("Impact", finalPos, "hit", r.Hit and not r.Blocked)
		else
			c.Emit("Impact", finalPos, if wall then "wall" else "expire", false)
		end
		Common.Wait(c, cfg.Recovery)
		c.Finish(true)
	end)
end
