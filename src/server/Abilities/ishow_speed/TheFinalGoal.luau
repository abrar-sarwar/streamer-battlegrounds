--!strict
-- THE FINAL GOAL (key 3): a football rolls in along the ground to his feet and he drives it with an instep kick.
-- Timeline (deterministic): 0 -> ROLL_TIME the ball rolls in (decelerating) and reaches the kicking spot exactly
-- when the foot connects (FinalGoalKick "Impact" at KICK_CONTACT after the Kick stage starts). The ball is an anchored Part moved every Heartbeat with
-- a swept test between positions (no tunnelling); it hits the first enemy entity on its path (blockable via
-- ApplyHit), stops on world geometry, has finite range and is destroyed on hit / range / caster death.
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.56 -- ball rolls in while he coils (FinalGoalDrop clip length)
local KICK_CONTACT = 0.09 -- stage "Kick" start -> foot meets ball (matches FinalGoalKick "Impact")
local ROLL_TIME = WINDUP + KICK_CONTACT -- the ball reaches his foot exactly at contact
local ROLL_AHEAD = 10 -- ball starts this far ahead and ...
local ROLL_SIDE = 11 -- ... this far to his right (about 15 studs away)
local FOOT_AHEAD = 2.6 -- kicking spot in front of the root
local RECOVERY = 0.86 -- after contact: covers the hang time and slow descent (FinalGoalKick is 0.95 s)
local BALL_SPEED = 110 -- studs/s
local MAX_RANGE = 70
local BALL_RADIUS = 1.1
local HIT_RADIUS = 2.6 -- ball centre to target root (covers body width + ball)
local HIT_HALF_HEIGHT = 3.4 -- vertical tolerance around the target root
local LAUNCH_LIFT = 0.4 -- the struck ball leaves slightly above its resting height
local RAGDOLL = 0.9
local KNOCKBACK = 34

local UP = Vector3.new(0, 1, 0)
local BALL_WHITE = Color3.fromRGB(245, 245, 245)
local BALL_BLACK = Color3.fromRGB(25, 25, 25)
local PATCHES = {
	Vector3.new(0, 1, 0),
	Vector3.new(0, -1, 0),
	Vector3.new(1, 0, 0),
	Vector3.new(-1, 0, 0),
	Vector3.new(0, 0, 1),
	Vector3.new(0, 0, -1),
	Vector3.new(0.7, 0.7, 0.7),
	Vector3.new(-0.7, -0.7, 0.7),
}

local function makeBall(): Part
	local ball = Instance.new("Part")
	ball.Name = "FinalGoalBall"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * BALL_RADIUS * 2
	ball.Material = Enum.Material.SmoothPlastic
	ball.Color = BALL_WHITE
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.CastShadow = false
	for _, dir in PATCHES do
		local unit = dir.Unit
		local patch = Instance.new("Part")
		patch.Name = "Patch"
		patch.Shape = Enum.PartType.Ball
		patch.Size = Vector3.new(0.85, 0.85, 0.3)
		patch.Material = Enum.Material.SmoothPlastic
		patch.Color = BALL_BLACK
		patch.CanCollide = false
		patch.CanQuery = false
		patch.CanTouch = false
		patch.CastShadow = false
		patch.Massless = true
		patch.Anchored = false
		patch.CFrame = CFrame.lookAt(unit * BALL_RADIUS * 0.98, unit * BALL_RADIUS * 2)
		patch.Parent = ball
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = ball
		weld.Part1 = patch
		weld.Parent = ball
	end
	return ball
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 3) -- safety cap; cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	task.spawn(function()
		local look = CombatService.FlatLook(ent.Root)
		local right = look:Cross(Vector3.yAxis)
		local ball = makeBall()
		local groundParams = RaycastParams.new()
		groundParams.FilterType = Enum.RaycastFilterType.Exclude
		local excluded: { Instance } = { ball }
		for model in CombatService.All() do
			table.insert(excluded, model)
		end
		groundParams.FilterDescendantsInstances = excluded
		local down = Workspace:Raycast(ent.Root.Position, Vector3.new(0, -8, 0), groundParams)
		local ballY = (if down then down.Position.Y else ent.Root.Position.Y - 3) + BALL_RADIUS
		local function onGround(p: Vector3): Vector3
			return Vector3.new(p.X, ballY, p.Z)
		end
		local spawnPos = onGround(ent.Root.Position + look * ROLL_AHEAD + right * ROLL_SIDE)
		local rollAxis = UP:Cross((onGround(ent.Root.Position + look * FOOT_AHEAD) - spawnPos).Unit)
		local rolled = 0
		local prev = spawnPos
		ball.CFrame = CFrame.new(spawnPos)
		ball.Parent = Workspace
		Debris:AddItem(ball, ROLL_TIME + 2 + MAX_RANGE / BALL_SPEED + 1) -- hard safety net

		fx("Ability", ent.Model, id, "Windup", 1, look, WINDUP)
		local t0 = os.clock()
		local kicked = false
		while true do
			task.wait()
			if not alive() then
				ball:Destroy()
				fx("Ability", ent.Model, id, "End")
				return
			end
			local elapsed = os.clock() - t0
			if not kicked and elapsed >= WINDUP then
				kicked = true
				fx("Ability", ent.Model, id, "Kick")
			end
			local u = math.clamp(elapsed / ROLL_TIME, 0, 1)
			local eased = u * (1.3 - 0.3 * u) -- gentle deceleration, still rolling at contact
			local dest = onGround(ent.Root.Position + look * FOOT_AHEAD)
			local pos = spawnPos:Lerp(dest, eased)
			rolled += (pos - prev).Magnitude
			prev = pos
			ball.CFrame = CFrame.new(pos) * CFrame.fromAxisAngle(rollAxis, rolled / BALL_RADIUS)
			if u >= 1 then
				break
			end
		end
		if not kicked then
			fx("Ability", ent.Model, id, "Kick")
		end

		-- foot meets ball: launch
		look = CombatService.FlatLook(ent.Root) -- aim where the caster faces at the moment of the kick
		local origin = ball.Position + Vector3.new(0, LAUNCH_LIFT, 0)
		local pos = origin
		local travelled = 0
		local hitVictims: { [CombatService.Entity]: boolean } = {}
		fx("Ability", ent.Model, id, "Launch", 1, origin, look)
		local flightAxis = UP:Cross(look)

		local worldParams = RaycastParams.new()
		worldParams.FilterType = Enum.RaycastFilterType.Exclude
		worldParams.RespectCanCollide = true

		local travelledSpin = 0
		local ending = false
		local conn: RBXScriptConnection? = nil
		local function endBall(impactPos: Vector3?, normal: Vector3?, struck: boolean?)
			if ending then
				return
			end
			ending = true
			if conn then
				conn:Disconnect()
			end
			ball:Destroy()
			if impactPos then
				-- n = 2: struck an enemy, n = 1: spent on the world / range
				fx(
					"Ability",
					ent.Model,
					id,
					"Impact",
					if struck then 2 else 1,
					impactPos,
					normal or Vector3.yAxis
				)
			end
		end

		conn = RunService.Heartbeat:Connect(function(dt: number)
			if ending then
				return
			end
			if not ent.Alive or not ball.Parent then
				endBall(nil, nil)
				return
			end
			local step = math.min(BALL_SPEED * dt, MAX_RANGE - travelled)
			if step <= 0 then
				endBall(pos, Vector3.yAxis)
				return
			end
			local delta = look * step
			local nextPos = pos + delta

			-- world geometry (entity models excluded; they are handled by the segment test below)
			local excl: { Instance } = { ball }
			for model in CombatService.All() do
				table.insert(excl, model)
			end
			worldParams.FilterDescendantsInstances = excl
			local worldHit = Workspace:Spherecast(pos, BALL_RADIUS * 0.9, delta, worldParams)
			local limit = if worldHit then worldHit.Distance / step else 1 -- fraction of this step

			-- first valid enemy along [pos, pos + delta * limit]
			local best: CombatService.Entity? = nil
			local bestT = math.huge
			for _, victim in CombatService.All() do
				if victim ~= ent and victim.Alive and not hitVictims[victim] then
					local rel = victim.Root.Position - pos
					local t = math.clamp(rel:Dot(look) / step, 0, limit)
					local closest = pos + delta * t
					local off = victim.Root.Position - closest
					local flat = Vector3.new(off.X, 0, off.Z).Magnitude
					local vert = math.abs(off.Y)
					if flat <= HIT_RADIUS and vert <= HIT_HALF_HEIGHT and t < bestT then
						best = victim
						bestT = t
					end
				end
			end

			if best then
				hitVictims[best] = true
				local contact = pos + delta * bestT
				local spec: any = {
					Base = hits[1],
					Bonus = bonus,
					Direction = look,
					Kind = id .. "_ball", -- projectile: Backflip Breaker deliberately ignores this kind
					Ragdoll = RAGDOLL,
					Velocity = look * KNOCKBACK + Vector3.new(0, 14, 0),
					PushTime = 0.3,
					Strength = 1.3,
				}
				local result = CombatService.ApplyHit(ent, best, spec)
				if result.Hit then
					endBall(contact, -look, true)
					return
				end
			end
			if worldHit then
				endBall(worldHit.Position, worldHit.Normal)
				return
			end

			travelled += step
			pos = nextPos
			travelledSpin += step / BALL_RADIUS
			ball.CFrame = CFrame.new(pos) * CFrame.fromAxisAngle(flightAxis, travelledSpin)
			if travelled >= MAX_RANGE - 1e-3 then
				endBall(pos, Vector3.yAxis)
			end
		end)

		-- the caster's recovery is independent of the ball
		task.wait(RECOVERY)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end
