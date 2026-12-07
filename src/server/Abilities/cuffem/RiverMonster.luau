--!strict
-- RIVER MONSTER (awakened 1): a controlled, server-simulated "swim" between a puddle and an emergence. NOT a
-- teleport: the server moves him along the floor at SwimSpeed for at most SwimMax seconds and MaxTravel studs from the
-- dive point, stops at walls (raycast), follows the floor (never below it) and he stays hittable and visible (the
-- client draws a ripple + shell at his position). Steering uses his MoveDirection; pressing the key again releases
-- early. He emerges under the nearest valid enemy within DetectRange (after MinSwim) or at the end of the swim:
-- rising uppercut (20, launches), then a leap and downward slam (15, crater + ragdoll). A miss still completes.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CombatService = require("../../Combat/CombatService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Cuffem.River
	local c = Common.Start(ent, ability, 4)
	local hits = c.Hits
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude

	task.spawn(function()
		local release = false
		CombatService.SetInputHook(ent, function(slot: number): boolean
			if slot == 1 and c.Alive() then
				release = true
				return true
			end
			return false
		end)
		local function done(dance: boolean?)
			CombatService.SetInputHook(ent, nil)
			c.Finish(dance)
		end

		CombatService.TakeControl(ent)
		c.Emit("Puddle", ent.Root.Position)
		if not Common.Wait(c, cfg.PuddleTime) then
			return done(false)
		end
		local origin = ent.Root.Position
		local hipOffset = ent.Root.Position.Y
			- (CombatService.FloorUnder(ent) or (ent.Root.Position.Y - 3))
		c.Emit("Dive", origin)
		if not Common.Wait(c, cfg.DiveTime) then
			return done(false)
		end
		Common.KeepAlive(c, 4)

		-- swim
		local victim: CombatService.Entity? = nil
		local t0 = os.clock()
		local last = t0
		local lastEmit = 0
		c.Emit("Swim")
		while c.Alive() and not victim do
			RunService.Heartbeat:Wait()
			local nowT = os.clock()
			local dt = math.min(nowT - last, 0.1)
			last = nowT
			local age = nowT - t0
			Common.KeepAlive(c, 2)
			if age >= cfg.SwimMax or (release and age >= cfg.MinSwim) then
				break
			end
			local md = ent.Humanoid.MoveDirection
			local flat = Vector3.new(md.X, 0, md.Z)
			if flat.Magnitude < 0.1 then
				flat = CombatService.FlatLook(ent.Root)
			else
				flat = flat.Unit
			end
			local pos = ent.Root.Position
			params.FilterDescendantsInstances = { ent.Model }
			local step = flat * cfg.SwimSpeed * dt
			-- walls: stop if something solid is in the way at body height
			local wall = Workspace:Raycast(pos, flat * (cfg.SwimSpeed * dt + 2.5), params)
			if not wall and (pos + step - origin).Magnitude <= cfg.MaxTravel then
				local next = pos + step
				local floor =
					Workspace:Raycast(next + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
				if floor then
					next = Vector3.new(next.X, floor.Position.Y + hipOffset, next.Z)
					ent.Root.CFrame = CFrame.lookAt(next, next + flat)
					ent.Root.AssemblyLinearVelocity = Vector3.zero
				end
			end
			if nowT - lastEmit >= 0.1 then -- position indicator at 10 Hz (not every frame)
				lastEmit = nowT
				c.Emit("SwimPos", ent.Root.Position)
			end
			if age >= cfg.MinSwim then
				for _, v in Common.InRadius(ent, ent.Root.Position, cfg.DetectRange, 8) do
					if Common.Grabbable(v) then
						victim = v
						break
					end
				end
			end
		end
		CombatService.SetInputHook(ent, nil)
		if not c.Alive() then
			return done(false)
		end

		-- emergence
		c.Emit("EmergeWind", ent.Root.Position)
		if not Common.Wait(c, cfg.EmergeWind) then
			return done(false)
		end
		local look = if victim and Common.Present(victim)
			then Common.DirTo(ent, victim.Root.Position)
			else CombatService.FlatLook(ent.Root)
		Common.Face(ent, ent.Root.Position + look)
		c.Emit("Emerge", ent.Root.Position)
		local box = Vector3.new(cfg.EmergeBox[1], cfg.EmergeBox[2], cfg.EmergeBox[3])
		local struck: CombatService.Entity? = nil
		for _, v in CombatService.QueryBox(ent, 3, box, nil, 10) do
			if Common.Grabbable(v) or v.State == "Blocking" then
				local r = CombatService.ApplyHit(ent, v, {
					Base = hits[1],
					Bonus = c.Bonus,
					Direction = look,
					Kind = c.Id .. "_emerge",
					Strength = 2.0,
					Ragdoll = 1.6,
					Velocity = Vector3.new(look.X * 6, cfg.EmergeKnockLift, look.Z * 6),
					PushTime = 0.35,
					Uncounterable = true,
				})
				if r.Hit and not r.Blocked and not struck and v.Alive then
					struck = v
				end
			end
		end
		if not struck then
			c.Emit("EmergeMiss")
			Common.Wait(c, cfg.MissRecovery)
			return done(false)
		end
		local target: CombatService.Entity = struck
		-- aerial follow-up: leap after them, then the downward strike
		CombatService.Push(ent, Vector3.new(look.X * 10, 46, look.Z * 10), 0.3)
		c.Emit("Leap", target.Model)
		if not Common.Wait(c, cfg.FollowUpDelay) or not Common.Present(target) then
			return done(false)
		end
		if (target.Root.Position - ent.Root.Position).Magnitude <= 20 then
			c.Emit("Slam", target.Model)
			CombatService.ApplyHit(ent, target, {
				Base = hits[2],
				Bonus = c.Bonus,
				Direction = look,
				Kind = c.Id .. "_slam",
				Strength = 2.2,
				Ragdoll = cfg.SlamRagdoll,
				Velocity = Vector3.new(0, -cfg.SlamSpeed, 0),
				Slam = true,
				Crater = true,
				PushTime = 0.25,
				Uncounterable = true,
			})
		end
		CombatService.Push(ent, Vector3.new(0, -60, 0), 0.25)
		Common.Wait(c, cfg.Recovery)
		done(false)
	end)
end
