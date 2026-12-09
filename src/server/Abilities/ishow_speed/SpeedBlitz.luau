--!strict
-- SPEED BLITZ (key 1): sprinter's "set" crouch and rock-back -> explosive sprint at the target -> he hooks the
-- victim's legs as he passes (TRIP: small damage, they stagger on their feet) and runs on ~12 studs -> plants his lead
-- leg to brake, looks back at them, turns -> sprints back and punches them UP -> leaps after them and spikes them into
-- the floor (long knockdown). Damage budget from streamers/ishow_speed (4 trip + 5 punch + 7 slam = 16). A miss (no
-- target / dodged) plays the dash and a long punishable recovery; a blocked trip ends the move. If the victim dies or
-- the punch does not land, the move ends after the punch; the caster being interrupted ends it early.
local PhysicsService = game:GetService("PhysicsService")
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.55 -- BlitzSet clip: drop into the set pose (~0.35), hold, rock back
local DASH_SPEED = 125
local DASH_FIND_RANGE = 32
local DASH_MAX = 0.7 -- with a target (~85 studs worst case; walls stop it, no teleporting)
local DASH_MAX_MISS = 0.75 -- ~90 studs of straight sprint when there is nobody to hit (walls stop it)
local TRIP_LEAD = 0.07 -- BlitzTrip start -> legs hooked ("Impact" marker)
local TRIP_REACH = 6 -- sideways distance from his path at contact; further = dodged
local PASS_RADIUS = 5.5 -- sideways distance from the sprint line that counts as "passing" someone
local TRIP_STUN = 1.3 -- stagger on their feet long enough for him to brake, turn and come back
local RUN_PAST = 12 -- keeps running this far beyond the victim after the trip
local SKID_SPEED = 35
local BRAKE_TIME = 0.28 -- lead leg planted, sliding, head already looking back (BlitzTurn clip, first part)
local TURN_TIME = 0.3 -- then the root yaws round gradually (no snap); BlitzTurn is BRAKE_TIME + TURN_TIME long
local RETURN_SPEED = 120
local RETURN_MAX = 0.65
local PUNCH_RANGE = 4.2 -- brake when this close on the way back
local PUNCH_IMPACT = 0.2 -- BlitzPunchHeavy start -> fist lands ("Impact" marker); clip is 0.55 s
local PUNCH_REACH = 16 -- victim is mid-ragdoll and tumbling; be generous
local PUNCH_RECOVERY = 0.35
local KNOCKDOWN = 1.2
local LAUNCH_SPEED = 42 -- the punch sends them up
local LAUNCH_RAGDOLL = 1.4
local LEAP_DELAY = 0.12 -- watches them go up for a beat
local LEAP_TIME = 0.32
local SPIKE_IMPACT = 0.14 -- BlitzSpike start -> hands land ("Impact" marker)
local DROP_TIME = 0.24 -- his own fall back to the floor
local WALL_MARGIN = 4 -- studs kept between the sprinting caster and any wall
local SUI_LENGTH = 1.6 -- BlitzSui clip length: skid, crouch, jump+spin, land, hold, recover
local SUI_JUMP_AT = 0.28 -- clip time of the takeoff
local SUI_HEIGHT = 7 -- studs
local SUI_SKID = 38
local BLOCKED_RECOVERY = 0.5

-- The sprint (125 studs/s) must not physically collide with the victim, otherwise the ragdoll is launched across the
-- map and the caster is knocked over ("FallingDown"). Caster and victim parts move to two groups that ignore each
-- other (both still collide with the world); the original groups are restored on every exit path.
local GROUP_CASTER, GROUP_VICTIM = "BlitzCaster", "BlitzVictim"
local groupsReady = false
local function ensureGroups()
	if groupsReady then
		return
	end
	for _, name in { GROUP_CASTER, GROUP_VICTIM } do
		pcall(function()
			PhysicsService:RegisterCollisionGroup(name)
		end)
	end
	PhysicsService:CollisionGroupSetCollidable(GROUP_CASTER, GROUP_VICTIM, false)
	groupsReady = true
end
local function regroup(model: Model, group: string, saved: { [BasePart]: string })
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if saved[d] == nil then
				saved[d] = d.CollisionGroup
			end
			d.CollisionGroup = group
		end
	end
end
local function restoreGroups(saved: { [BasePart]: string })
	for part, group in saved do
		if part.Parent then
			part.CollisionGroup = group
		end
	end
	table.clear(saved)
end

local function yawOf(v: Vector3): number
	return math.atan2(-v.X, -v.Z)
end
-- Trapezoid ease: accelerate over the first quarter, constant speed, decelerate over the last quarter.
local function trapezoid(u: number): number
	local r = 0.25
	if u < r then
		return u * u / (2 * r * (1 - r))
	elseif u <= 1 - r then
		return r / (2 * (1 - r)) + (u - r) / (1 - r)
	end
	return 1 - (1 - u) * (1 - u) / (2 * r * (1 - r))
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 4) -- safety cap; cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	CombatService.TakeControl(ent) -- server simulates the dash so contact checks use real positions
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end
	-- The sprint runs at 125 studs/s through a ragdolled victim: physics must not be able to knock the caster over.
	local hum = ent.Humanoid
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	local savedGroups: { [BasePart]: string } = {}
	ensureGroups()
	regroup(ent.Model, GROUP_CASTER, savedGroups)
	local function cleanup()
		ent.Model:SetAttribute("BlitzCam", nil)
		ent.Root.Anchored = false -- anchored while airborne for the slam
		restoreGroups(savedGroups)
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
		hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
		if not ent.Alive or ent.State == "Ragdolled" then
			return -- an interrupt owns the body now
		end
		local root = ent.Root
		-- upright again (yaw kept), no leftover spin or push
		local look = CombatService.FlatLook(root)
		root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
		root.AssemblyAngularVelocity = Vector3.zero
		local st = hum:GetState()
		if
			st == Enum.HumanoidStateType.FallingDown
			or st == Enum.HumanoidStateType.Ragdoll
			or st == Enum.HumanoidStateType.Physics
			or st == Enum.HumanoidStateType.PlatformStanding
		then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	local function bail()
		cleanup()
		fx("Ability", ent.Model, id, "End")
	end
	-- Running into a wall at 125 studs/s tumbles the character, so the sprint is capped by the free space ahead.
	local worldParams = RaycastParams.new()
	worldParams.FilterType = Enum.RaycastFilterType.Exclude
	worldParams.RespectCanCollide = true
	local function freeAhead(dir: Vector3, dist: number): number
		local excl: { Instance } = {}
		for model in CombatService.All() do
			table.insert(excl, model)
		end
		worldParams.FilterDescendantsInstances = excl
		local r = Workspace:Spherecast(ent.Root.Position, 1.4, dir * dist, worldParams)
		return if r then r.Distance else dist
	end
	local function stopMoving()
		CombatService.Push(ent, Vector3.zero, 0.1, false)
	end
	local function finish(extra: number)
		if extra > 0 then
			task.wait(extra)
		end
		cleanup()
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end

	-- Whiff celebration: brake, jump (server-driven arc, physics gravity), 360 spin is animation-only, land upright,
	-- hold the pose, recover. No damage. Cancellable: every wait re-checks alive().
	local function sui(dir: Vector3)
		local t0 = os.clock()
		local skid = if freeAhead(dir, 10) > WALL_MARGIN + 4 then SUI_SKID else 0
		CombatService.Push(ent, dir * skid, 0.14, true)
		fx("Ability", ent.Model, id, "Sui")
		task.wait(SUI_JUMP_AT)
		if not alive() then
			bail()
			return
		end
		local root = ent.Root
		root.AssemblyLinearVelocity =
			Vector3.new(0, math.sqrt(2 * Workspace.Gravity * SUI_HEIGHT), 0)
		task.wait(0.5)
		local air0 = os.clock()
		while
			alive()
			and os.clock() - air0 < 0.5
			and hum:GetState() == Enum.HumanoidStateType.Freefall
		do
			task.wait()
		end
		if not alive() then
			bail()
			return
		end
		root.AssemblyLinearVelocity = Vector3.zero
		fx("Ability", ent.Model, id, "SuiLand", 1, root.Position - Vector3.new(0, 3, 0))
		finish(math.max(0, SUI_LENGTH - (os.clock() - t0)))
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup")
		task.wait(WINDUP)
		if not alive() then
			bail()
			return
		end

		-- pick the target and face it
		local look = CombatService.FlatLook(ent.Root)
		local victim: CombatService.Entity? =
			CombatService.QueryBox(ent, 16, Vector3.new(10, 6, 32), nil, DASH_FIND_RANGE)[1]
		local dir = look
		if victim then
			local d = flat(victim.Root.Position - ent.Root.Position)
			if d.Magnitude > 1e-3 then
				dir = d.Unit
			end
		end
		if victim then
			regroup(victim.Model, GROUP_VICTIM, savedGroups)
		end
		ent.Root.CFrame = CFrame.lookAt(ent.Root.Position, ent.Root.Position + dir)
		local maxT = if victim then DASH_MAX else DASH_MAX_MISS
		local free = freeAhead(dir, DASH_SPEED * maxT + WALL_MARGIN)
		maxT = math.clamp((free - WALL_MARGIN) / DASH_SPEED, 0.05, maxT)
		CombatService.Push(ent, dir * DASH_SPEED, maxT + 0.1, false)
		fx("Ability", ent.Model, id, "Dash")

		-- sprint; sweep the legs as we pass
		local lastPos = if victim then victim.Root.Position else ent.Root.Position + dir * 20
		local tripStart: number? = nil
		local tripResult: CombatService.HitResult? = nil
		local tripped = false
		local passedFrom: Vector3? = nil
		local t0 = os.clock()
		while os.clock() - t0 < maxT do
			task.wait()
			if not alive() then
				bail()
				return
			end
			if victim and victim.Alive then
				lastPos = victim.Root.Position
			end
			if freeAhead(dir, 10) < WALL_MARGIN + 2 then
				break -- wall right ahead: stop before it
			end
			local here = ent.Root.Position
			if not tripStart then
				if not victim then
					-- run-by: the first enemy he passes close to his path becomes the victim
					local lead = TRIP_LEAD * DASH_SPEED + 0.5
					for _, other in CombatService.All() do
						if other ~= ent and other.Alive then
							local rel = other.Root.Position - here
							local along = rel:Dot(dir)
							local lateral = flat(rel - dir * along).Magnitude
							if along >= -2 and along <= lead and lateral <= PASS_RADIUS then
								victim = other
								lastPos = other.Root.Position
								regroup(other.Model, GROUP_VICTIM, savedGroups)
								break
							end
						end
					end
				end
				if victim and (lastPos - here):Dot(dir) <= TRIP_LEAD * DASH_SPEED + 0.5 then
					tripStart = os.clock()
					fx("Ability", ent.Model, id, "Trip")
				end
			elseif victim and not tripped and os.clock() - tripStart >= TRIP_LEAD then
				tripped = true
				local rel = victim.Root.Position - here
				local along = rel:Dot(dir)
				if
					victim.Alive
					and flat(rel - dir * along).Magnitude <= TRIP_REACH
					and math.abs(along) <= 10
				then
					tripResult = CombatService.ApplyHit(ent, victim, {
						Base = hits[1],
						Bonus = bonus,
						Direction = dir,
						Kind = id .. "_trip",
						Strength = 0.9,
						Hitstun = TRIP_STUN, -- no knockdown: the finisher is what puts them on the floor
					})
				end
				passedFrom = here
			end
			if passedFrom and (here - passedFrom):Dot(dir) >= RUN_PAST then
				break
			end
			if tripped and not tripResult then
				break -- dodged: stop where we are
			end
		end
		stopMoving()

		local trip = tripResult
		if not trip then
			sui(dir) -- no target / dodged: celebrate instead
			return
		end
		if trip.Blocked or not trip.Hit or trip.Applied <= 0 then
			finish(BLOCKED_RECOVERY)
			return
		end
		local target = victim :: CombatService.Entity

		-- brake, skid and turn around
		local skid = if freeAhead(dir, 10) > WALL_MARGIN + 4 then SKID_SPEED else 0
		CombatService.Push(ent, dir * skid, BRAKE_TIME, true)
		-- Work out where we will face when the turn is done (toward the victim's last position), then rotate the
		-- root gradually along an eased curve for the whole clip: no snap, and the camera follows the same curve.
		if target.Alive then
			lastPos = target.Root.Position
		end
		local back = flat(lastPos - ent.Root.Position)
		back = if back.Magnitude > 1e-3 then back.Unit else -dir
		local total = (yawOf(back) - yawOf(dir)) % (2 * math.pi) -- counter-clockwise, about 180 degrees
		if total < math.pi * 0.6 then
			total += math.pi
		end
		local baseRot = CFrame.lookAt(Vector3.zero, dir)
		fx("Ability", ent.Model, id, "Turn")
		task.wait(BRAKE_TIME)
		if not alive() then
			bail()
			return
		end
		ent.Model:SetAttribute("BlitzTurnInfo", Vector3.new(0, TURN_TIME, total))
		ent.Model:SetAttribute("BlitzCam", "turn") -- camera orbits with his spin
		local tt = os.clock()
		while true do
			task.wait()
			if not alive() then
				bail()
				return
			end
			local u = math.clamp((os.clock() - tt) / TURN_TIME, 0, 1)
			ent.Root.CFrame = CFrame.new(ent.Root.Position)
				* CFrame.Angles(0, total * trapezoid(u), 0)
				* baseRot
			if u >= 1 then
				break
			end
		end
		ent.Root.CFrame = CFrame.lookAt(ent.Root.Position, ent.Root.Position + back)

		-- sprint back
		CombatService.Push(ent, back * RETURN_SPEED, RETURN_MAX + 0.1, false)
		ent.Model:SetAttribute("BlitzCam", "follow") -- camera keeps tracking his facing for the run back and the punch
		fx("Ability", ent.Model, id, "Return")
		local r0 = os.clock()
		while os.clock() - r0 < RETURN_MAX do
			task.wait()
			if not alive() then
				bail()
				return
			end
			if target.Alive then
				lastPos = target.Root.Position
			end
			local toward = flat(lastPos - ent.Root.Position)
			if toward.Magnitude <= PUNCH_RANGE then
				break
			end
			back = toward.Unit -- steer at the tumbling victim every frame
			ent.Root.CFrame = CFrame.lookAt(ent.Root.Position, ent.Root.Position + back)
			CombatService.Push(ent, back * RETURN_SPEED, 0.15, false)
		end
		CombatService.Push(ent, Vector3.zero, 0.1, true)

		-- punch: knocks them up into the air
		fx("Ability", ent.Model, id, "Punch")
		task.wait(PUNCH_IMPACT)
		if not alive() then
			bail()
			return
		end
		local punch: CombatService.HitResult? = nil
		if
			target.Alive
			and flat(target.Root.Position - ent.Root.Position).Magnitude <= PUNCH_REACH
		then
			punch = CombatService.ApplyHit(ent, target, {
				Base = hits[2],
				Bonus = bonus,
				Direction = back,
				Kind = id .. "_punch",
				GuardBreak = true,
				Strength = 1.6,
				Ragdoll = LAUNCH_RAGDOLL,
				Velocity = back * 4 + Vector3.new(0, LAUNCH_SPEED, 0),
				PushTime = 0.25,
			})
		end
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				ent.Root.CFrame * CFrame.new(0, 0, -3),
				Vector3.new(7, 6, 7),
				back,
				1
			)
		end
		if not punch or not punch.Hit or not target.Alive or target.State ~= "Ragdolled" then
			finish(PUNCH_RECOVERY)
			return
		end

		-- leap after them
		ent.StateUntil = CombatService.Now() + 2.5 -- the finisher outlasts the cast's safety cap
		task.wait(LEAP_DELAY)
		if not alive() then
			bail()
			return
		end
		ent.Model:SetAttribute("BlitzCam", nil)
		stopMoving()
		fx("Ability", ent.Model, id, "Leap")
		local root = ent.Root
		local from = root.Position
		root.Anchored = true
		local lt = os.clock()
		while true do
			task.wait()
			if not alive() then
				bail()
				return
			end
			local u = math.clamp((os.clock() - lt) / LEAP_TIME, 0, 1)
			local eased = 1 - (1 - u) * (1 - u)
			local over = target.Root.Position - back * 2.6 + Vector3.new(0, 2.6, 0)
			local pos = from:Lerp(over, eased)
			root.CFrame = CFrame.lookAt(pos, pos + back)
			if u >= 1 then
				break
			end
		end

		-- spike them into the floor
		fx("Ability", ent.Model, id, "Spike")
		task.wait(SPIKE_IMPACT)
		if not alive() then
			bail()
			return
		end
		if target.Alive and (target.Root.Position - root.Position).Magnitude <= PUNCH_REACH then
			CombatService.ApplyHit(ent, target, {
				Base = hits[3],
				Bonus = bonus,
				Direction = back,
				Kind = id .. "_slam",
				GuardBreak = true,
				Strength = 2,
				Ragdoll = KNOCKDOWN,
				Velocity = Vector3.new(0, -90, 0),
				Slam = true,
				Crater = true,
			})
		end

		-- his own landing
		local floor = CombatService.FloorUnder(ent)
		local top = root.Position
		local ground = if floor
			then Vector3.new(top.X, floor + hum.HipHeight + root.Size.Y / 2, top.Z)
			else top
		local dt0 = os.clock()
		while true do
			task.wait()
			if not alive() then
				bail()
				return
			end
			local u = math.clamp((os.clock() - dt0) / DROP_TIME, 0, 1)
			local pos = top:Lerp(ground, u * u)
			root.CFrame = CFrame.lookAt(pos, pos + back)
			if u >= 1 then
				break
			end
		end
		root.Anchored = false
		root.AssemblyLinearVelocity = Vector3.zero
		finish(PUNCH_RECOVERY)
	end)
end
