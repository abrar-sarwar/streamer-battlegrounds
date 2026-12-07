--!strict
-- I GOT A GUN! (Awakened slot 1): a long, punishable charge, then one massive beam.
-- Timeline: Reveal (weapon appears) -> Charge (aim may slew slowly, then is FROZEN for the last Gun.AimLock s)
-- -> Peak (Gun.Release s of silence + flash) -> Fire (beam hitbox, hit each target once) -> Recovery -> Idle.
-- Interrupting the caster (stun, ragdoll, grab, death) cancels the whole move before the beam: no damage.
--
-- Fx events (CombatService.Fx("Ability", model, "i_got_a_gun", stage, ...extra)):
--   "Reveal", seconds
--   "Charge", seconds (whole charge), lockAfter (seconds into the charge when the aim freezes), aim (Vector3)
--   "Lock",   aim (Vector3, final direction; the beam goes exactly this way)
--   "Peak",   seconds (silence + flash window before the beam)
--   "Fire",   origin (Vector3), aim (Vector3), length (studs, wall-truncated), width (studs), hitCount
--   "End",    cancelled (boolean)
-- Hitbox = cylinder of diameter BeamWidth (+ BodySlack on the victim) and length `length`, same numbers sent to clients.
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local TICK = 0.05

-- Rotates `from` toward `to` about Y by at most maxStep radians (both flat unit vectors).
local function slew(from: Vector3, to: Vector3, maxStep: number): Vector3
	local angle = math.atan2(from:Cross(to).Y, from:Dot(to))
	local step = math.clamp(angle, -maxStep, maxStep)
	return CFrame.Angles(0, step, 0):VectorToWorldSpace(from)
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.CaseOh.Gun
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 3)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- one snapshot for the whole move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end
	-- Casting is capped to MaxStunTime by SetState; the move is longer, so the safety expiry is renewed while alive.
	local function hold()
		ent.StateUntil = CombatService.Now() + 2.5
	end

	local aim = CombatService.FlatLook(ent.Root)
	local locked = false
	local cancelled = true

	local function planted()
		if ent.Alive then
			ent.Humanoid.WalkSpeed = 0
		end
	end

	-- Waits `seconds`, ticking every TICK; returns false as soon as the caster is interrupted.
	local function waitFor(seconds: number, tick: ((dt: number) -> ())?): boolean
		local t0 = os.clock()
		local last = t0
		while true do
			local remaining = seconds - (os.clock() - t0)
			if remaining <= 0 then
				break
			end
			task.wait(math.min(TICK, remaining))
			local n = os.clock()
			if not alive() then
				return false
			end
			hold()
			planted()
			if tick then
				tick(n - last)
			end
			last = n
		end
		return alive()
	end

	local function steer(dt: number)
		aim = slew(aim, CombatService.FlatLook(ent.Root), math.rad(cfg.AimTurnRate) * dt)
	end
	local function freeze(_dt: number)
		local pos = ent.Root.Position
		ent.Root.CFrame = CFrame.lookAt(pos, pos + aim)
		ent.Root.AssemblyAngularVelocity = Vector3.zero
		local v = ent.Root.AssemblyLinearVelocity
		ent.Root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
	end

	local function fire()
		local origin = ent.Root.Position + aim * 2
		-- the beam stops at solid world geometry (visual and hitbox share this length)
		local skip: { Instance } = {}
		for model in CombatService.All() do
			table.insert(skip, model)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = skip
		params.RespectCanCollide = true
		local length: number = cfg.BeamLength
		local wall = Workspace:Raycast(origin, aim * cfg.BeamLength, params)
		if wall and math.abs(wall.Normal.Y) < 0.7 then
			length = math.max(wall.Distance, 6)
		end
		local width: number = cfg.BeamWidth
		local cf = CFrame.lookAt(origin, origin + aim)
		if CombatService.ShowHitboxes then
			fx("Hitbox", cf * CFrame.new(0, 0, -length / 2), Vector3.new(width, width, length))
		end

		local radius = width / 2 + cfg.BodySlack
		local victims: { CombatService.Entity } = {}
		local seen: { [CombatService.Entity]: boolean } = {}
		for _, e in CombatService.All() do
			if e ~= ent and e.Alive and not seen[e] then
				local p = cf:PointToObjectSpace(e.Root.Position)
				if
					p.Z <= 1
					and p.Z >= -length - 1
					and math.sqrt(p.X * p.X + p.Y * p.Y) <= radius
				then
					seen[e] = true
					table.insert(victims, e)
				end
			end
		end

		fx("Ability", ent.Model, id, "Fire", origin, aim, length, width, #victims)
		CombatService.Push(ent, -aim * cfg.Recoil, 0.18, true)
		for _, v in victims do
			CombatService.ApplyHit(ent, v, {
				Base = hits[1],
				Bonus = bonus,
				Direction = aim,
				Kind = id,
				Strength = 2,
				Ragdoll = cfg.Ragdoll,
				Velocity = aim * cfg.Knockback + Vector3.new(0, 22, 0),
				PushTime = 0.5,
				Uncounterable = true,
			})
		end
		if CombatService.OnBoxImpact then
			CombatService.OnBoxImpact(
				cf * CFrame.new(0, 0, -length / 2),
				Vector3.new(width, width, length),
				aim,
				2
			)
		end
	end

	local function body()
		fx("Ability", ent.Model, id, "Reveal", cfg.Reveal)
		if not waitFor(cfg.Reveal, steer) then
			return
		end
		local lockAfter: number = cfg.Charge - cfg.AimLock
		fx("Ability", ent.Model, id, "Charge", cfg.Charge, lockAfter, aim)
		if not waitFor(lockAfter, steer) then
			return
		end
		-- freeze: the server now owns his body so the player can no longer turn it
		locked = true
		CombatService.TakeControl(ent)
		freeze(0)
		fx("Ability", ent.Model, id, "Lock", aim)
		if not waitFor(cfg.AimLock, freeze) then
			return
		end
		fx("Ability", ent.Model, id, "Peak", cfg.Release)
		if not waitFor(cfg.Release, freeze) then
			return
		end
		if not alive() then
			return
		end
		fire()
		cancelled = false
		waitFor(cfg.Recovery)
	end

	task.spawn(function()
		local ok, err = pcall(body)
		if not ok then
			warn("[IGotAGun] " .. tostring(err))
		end
		if locked then
			pcall(CombatService.ReleaseControl, ent)
		end
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle") -- also re-derives WalkSpeed
		end
		fx("Ability", ent.Model, id, "End", cancelled)
	end)
end
