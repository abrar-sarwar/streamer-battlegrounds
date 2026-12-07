--!strict
-- WORLD CUP (key 3, Awakened): golden-glow telegraph -> kick launches a giant football that rolls forward as a
-- server-simulated swept projectile (a virtual ball: the server owns position/hits, clients draw it from the
-- Launch/Stop events). One hit of Hits[1] per enemy; shockwaves are purely visual (no extra damage).
-- Victim death never affects this move: the ball only targets by position, skips dead entities (no corpse hits)
-- and flies/ends/sends "Stop" + ArenaImpact on its own; only the CASTER dying cancels the kick before launch.
-- Timeline: golden windup + ground lane (leg stretches back) -> overhead scissor kick -> giant ball flies.
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local CombatService = require("../../Combat/CombatService")

local WINDUP = 0.9 -- clear telegraph (glow + ground lane); the kick animation starts at the end of it
local KICK_IMPACT = 0.3 -- from the Kick event to the foot meeting the ball
local BALL_SPEED = 70
local BALL_RANGE = 70
local BALL_RADIUS = 5 -- ~10 stud ball
local ARENA_RADIUS = 150 -- client side radius; the server only sends the position
local HIT_HALF = Vector3.new(5.5, 5.5, 5.5) -- ~11 stud wide hitbox, centred on the ball each step
local HIT_SLACK = 1.5 -- entity root is a point; pad it so limbs count
local BALL_HEIGHT = 2 -- ball centre above the caster root
local RECOVERY = 0.9
local RAGDOLL = 1.6
local KNOCKBACK = 65
local KNOCKUP = 26

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude
castParams.RespectCanCollide = true

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 3) -- safety cap, cleared explicitly below
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- snapshot once for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end

	-- The ball. Lives on its own task so the caster's recovery overlaps its flight. It only dies with the
	-- caster, on a wall, or at max range (an interrupt after the kick does not recall a ball already kicked).
	local function flyBall(origin: Vector3, look: Vector3)
		local pos = origin
		local travelled = 0
		local hitSet: { [CombatService.Entity]: boolean } = {}
		local stopReason = "Range"
		fx("Ability", ent.Model, id, "Launch", 0, origin, look)
		local last = os.clock()
		while true do
			RunService.Heartbeat:Wait()
			if not ent.Alive then
				stopReason = "Dead"
				break
			end
			local t = os.clock()
			local dt = math.min(t - last, 0.1)
			last = t
			local step = math.min(BALL_SPEED * dt, BALL_RANGE - travelled)

			-- wall check: sphere sweep that ignores every combatant's character
			local exclude: { Instance } = {}
			for model in CombatService.All() do
				table.insert(exclude, model)
			end
			castParams.FilterDescendantsInstances = exclude
			local wall = Workspace:Spherecast(pos, BALL_RADIUS * 0.6, look * step, castParams)
			if wall then
				pos += look * math.max(wall.Distance - 0.5, 0)
				stopReason = "Wall"
				break
			end
			pos += look * step
			travelled += step

			local cf = CFrame.lookAt(pos, pos + look)
			for _, e in CombatService.All() do
				if e ~= ent and e.Alive and not hitSet[e] then
					local p = cf:PointToObjectSpace(e.Root.Position)
					if
						math.abs(p.X) <= HIT_HALF.X + HIT_SLACK
						and math.abs(p.Y) <= HIT_HALF.Y + HIT_SLACK + 1
						and math.abs(p.Z) <= HIT_HALF.Z + HIT_SLACK
					then
						hitSet[e] = true -- once per victim, regardless of block result
						CombatService.ApplyHit(ent, e, {
							Base = hits[1],
							Bonus = bonus,
							Direction = look,
							Kind = id,
							Ragdoll = RAGDOLL,
							Velocity = look * KNOCKBACK + Vector3.new(0, KNOCKUP, 0),
							PushTime = 0.35,
							Strength = 1.6,
						})
						if CombatService.OnBoxImpact then
							CombatService.OnBoxImpact(cf, HIT_HALF * 2, look, 1)
						end
						fx("Ability", ent.Model, id, "ArenaImpact", ARENA_RADIUS, pos, 1)
					end
				end
			end
			if travelled >= BALL_RANGE - 1e-3 then
				break
			end
		end
		-- visual-only end shockwave (no damage)
		fx("Ability", ent.Model, id, "Stop", 0, pos, stopReason)
		fx("Ability", ent.Model, id, "ArenaImpact", ARENA_RADIUS, pos, 0)
	end

	task.spawn(function()
		fx("Ability", ent.Model, id, "Windup")
		task.wait(WINDUP)
		if not alive() then
			fx("Ability", ent.Model, id, "Cancel")
			return
		end
		local look = CombatService.FlatLook(ent.Root)
		local origin = ent.Root.Position + look * 4 + Vector3.new(0, BALL_HEIGHT - 1, 0)
		fx("Ability", ent.Model, id, "Kick")
		task.wait(KICK_IMPACT)
		if not alive() then
			-- interrupted during the swing: the ball is not kicked (no free projectile from a stunned caster)
			fx("Ability", ent.Model, id, "Cancel")
			return
		end
		look = CombatService.FlatLook(ent.Root)
		origin = ent.Root.Position + look * 5 + Vector3.new(0, BALL_HEIGHT - 1, 0)
		task.spawn(flyBall, origin, look)
		task.wait(RECOVERY)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end
