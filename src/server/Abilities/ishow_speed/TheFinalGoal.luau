--!strict
-- THE FINAL GOAL (key 3): drop a football, then a bicycle kick launches it as a server-owned projectile.
-- Wind-up is readable (telegraph line + ball drop). The ball is an anchored Part moved every Heartbeat with
-- a swept test between positions (no tunnelling); it hits the first enemy entity on its path (blockable via
-- ApplyHit), stops on world geometry, has finite range and is destroyed on hit / range / caster death.
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.45 -- ball drop + crouch (telegraph)
local KICK_CONTACT = 0.2 -- stage "Kick" start -> foot meets ball (matches FinalGoalKick "Impact")
local RECOVERY = 0.5 -- after the ball leaves; the kick clip finishes inside this
local BALL_SPEED = 85 -- studs/s
local MAX_RANGE = 70
local BALL_RADIUS = 1.1
local HIT_RADIUS = 2.6 -- ball centre to target root (covers body width + ball)
local HIT_HALF_HEIGHT = 3.4 -- vertical tolerance around the target root
local LAUNCH_HEIGHT = -0.4 -- launch height relative to the caster root
local RAGDOLL = 0.9
local KNOCKBACK = 34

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
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.9, 0)
	a1.Position = Vector3.new(0, -0.9, 0)
	a0.Parent, a1.Parent = ball, ball
	local trail = Instance.new("Trail")
	trail.Name = "Trail"
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.3
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 240, 160), Color3.fromRGB(255, 120, 40))
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Enabled = false
	trail.Parent = ball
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
		local ball = makeBall()
		-- start the ball above the foot spot in front of the caster; it drops during the wind-up
		local dropFrom = ent.Root.Position + look * 2.6 + Vector3.new(0, 2.2, 0)
		local dropTo = ent.Root.Position + look * 2.8 + Vector3.new(0, LAUNCH_HEIGHT, 0)
		ball.CFrame = CFrame.new(dropFrom)
		ball.Parent = Workspace
		Debris:AddItem(ball, WINDUP + KICK_CONTACT + 2 + MAX_RANGE / BALL_SPEED + 1) -- hard safety net

		fx("Ability", ent.Model, id, "Windup", 1, look, WINDUP)
		local t0 = os.clock()
		while os.clock() - t0 < WINDUP do
			task.wait()
			if not alive() then
				ball:Destroy()
				fx("Ability", ent.Model, id, "End")
				return
			end
			local a = math.clamp((os.clock() - t0) / (WINDUP * 0.6), 0, 1)
			-- accelerating fall, then it rests at kicking height
			local pos = dropFrom:Lerp(dropTo, a * a)
			ball.CFrame = CFrame.new(pos) * CFrame.Angles(a * 2, 0, 0)
		end
		ball.CFrame = CFrame.new(dropTo)

		fx("Ability", ent.Model, id, "Kick")
		task.wait(KICK_CONTACT)
		if not alive() then
			ball:Destroy()
			fx("Ability", ent.Model, id, "End")
			return
		end

		-- launch
		look = CombatService.FlatLook(ent.Root) -- aim where the caster faces at the moment of the kick
		local origin = ent.Root.Position + look * 2.8 + Vector3.new(0, LAUNCH_HEIGHT, 0)
		local pos = origin
		local travelled = 0
		local spin = 0
		local hitVictims: { [CombatService.Entity]: boolean } = {}
		local trail = ball:FindFirstChild("Trail") :: Trail?
		if trail then
			trail.Enabled = true
		end
		fx("Ability", ent.Model, id, "Launch", 1, origin, look)

		local worldParams = RaycastParams.new()
		worldParams.FilterType = Enum.RaycastFilterType.Exclude
		worldParams.RespectCanCollide = true

		local ending = false
		local conn: RBXScriptConnection? = nil
		local function endBall(impactPos: Vector3?, normal: Vector3?)
			if ending then
				return
			end
			ending = true
			if conn then
				conn:Disconnect()
			end
			ball:Destroy()
			if impactPos then
				fx("Ability", ent.Model, id, "Impact", 1, impactPos, normal or Vector3.yAxis)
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
					endBall(contact, -look)
					return
				end
			end
			if worldHit then
				endBall(worldHit.Position, worldHit.Normal)
				return
			end

			travelled += step
			pos = nextPos
			spin += dt * 14
			ball.CFrame = CFrame.new(pos)
				* CFrame.Angles(spin, 0, 0)
				* CFrame.Angles(0, 0, spin * 0.3)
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
