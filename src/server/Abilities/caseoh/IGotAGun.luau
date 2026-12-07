--!strict
-- I GOT A GUN! (Awakened slot 1): a punishable charge, then a 10 s BARRAGE of shots raining from everywhere.
-- Timeline: Reveal (weapon appears) -> Charge (aim may slew slowly, then is FROZEN for the last Gun.AimLock s)
-- -> Peak (silence + flash) -> Barrage (Volley events, blasts, Finale knock-away) -> Recovery -> Idle.
-- Interrupting the caster (stun, ragdoll, grab, death) cancels the move; shots already in flight still land.
--
-- Fx events (CombatService.Fx("Ability", model, "i_got_a_gun", stage, ...extra)):
--   "Reveal", seconds
--   "Charge", seconds (whole charge), lockAfter (seconds into the charge when the aim freezes), aim (Vector3)
--   "Lock",   aim (Vector3, final direction; the beam goes exactly this way)
--   "Peak",   seconds (silence + flash window before the beam)
--   "Barrage", seconds, arenaRadius
--   "Volley", points ({Vector3}, ground blast centres), landServerTime
--   "Finale", origin (Vector3), radius
--   "End",    cancelled (boolean)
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

	-- BARRAGE: for BarrageTime seconds volleys of shots are telegraphed at ground points all over the arena and land
	-- ShotDelay later. Targets are chosen when the volley is fired (never tracked afterwards), so every shot is
	-- dodgeable. Each victim's budget (hits[1] split in TargetHits chunks) caps total damage; HitInterval prevents
	-- a single overlapping blast cluster from stacking hits.
	local groundParams = RaycastParams.new()
	groundParams.FilterType = Enum.RaycastFilterType.Exclude
	local function groundAt(x: number, y: number, z: number): Vector3
		local skip: { Instance } = {}
		for model in CombatService.All() do
			table.insert(skip, model)
		end
		groundParams.FilterDescendantsInstances = skip
		local r =
			Workspace:Raycast(Vector3.new(x, y + 40, z), Vector3.new(0, -120, 0), groundParams)
		return if r then r.Position else Vector3.new(x, y - 3, z)
	end

	local dealt: { [CombatService.Entity]: { N: number, Last: number } } = {}
	local perHit: number = hits[1] / cfg.TargetHits
	local function land(points: { Vector3 })
		for _, pt in points do
			for _, e in CombatService.All() do
				if e ~= ent and e.Alive then
					local off = e.Root.Position - pt
					local flat = Vector3.new(off.X, 0, off.Z)
					if
						flat.Magnitude <= cfg.BlastRadius + cfg.BodySlack
						and math.abs(off.Y) <= 9
					then
						local rec = dealt[e]
						if not rec then
							rec = { N = 0, Last = -1e9 }
							dealt[e] = rec
						end
						local now = CombatService.Now()
						if rec.N < cfg.TargetHits and now - rec.Last >= cfg.HitInterval then
							rec.N += 1
							rec.Last = now
							local dir = if flat.Magnitude > 1e-3 then flat.Unit else aim
							CombatService.ApplyHit(ent, e, {
								Base = perHit,
								Bonus = bonus,
								Direction = dir,
								Kind = id,
								Strength = 0.5,
								Velocity = dir * 14,
								PushTime = 0.12,
								Brake = true,
								Uncounterable = true,
							})
						end
					end
				end
			end
		end
	end

	local function barrage(): boolean
		local origin = ent.Root.Position
		fx("Ability", ent.Model, id, "Barrage", cfg.BarrageTime, cfg.ArenaRadius)
		local t0 = os.clock()
		local nextVolley = t0
		while os.clock() - t0 < cfg.BarrageTime do
			task.wait(TICK)
			if not alive() then
				return false
			end
			hold()
			planted()
			freeze(0)
			if os.clock() >= nextVolley then
				nextVolley += cfg.VolleyInterval
				local enemies: { CombatService.Entity } = {}
				for _, e in CombatService.All() do
					if
						e ~= ent
						and e.Alive
						and (e.Root.Position - origin).Magnitude <= cfg.ArenaRadius
					then
						table.insert(enemies, e)
					end
				end
				local pts: { Vector3 } = {}
				for n = 1, cfg.ShotsPerVolley do
					local x, z
					if n == 1 and #enemies > 0 then
						local at = enemies[math.random(1, #enemies)].Root.Position -- snapshot: lands where he WAS
						x, z = at.X, at.Z
					else
						local ang = math.random() * math.pi * 2
						local rad = math.sqrt(math.random()) * cfg.ArenaRadius
						rad = math.max(rad, 8)
						x, z = origin.X + math.cos(ang) * rad, origin.Z + math.sin(ang) * rad
					end
					table.insert(pts, groundAt(x, origin.Y, z))
				end
				fx("Ability", ent.Model, id, "Volley", pts, CombatService.Now() + cfg.ShotDelay)
				task.delay(cfg.ShotDelay, land, pts)
			end
		end
		-- finale: one last wave knocks everyone near him down and away (no damage: the budget is spent by the barrage)
		fx("Ability", ent.Model, id, "Finale", origin, cfg.FinaleRadius)
		for _, e in CombatService.All() do
			if e ~= ent and e.Alive then
				local off = e.Root.Position - origin
				local flat = Vector3.new(off.X, 0, off.Z)
				if flat.Magnitude <= cfg.FinaleRadius then
					local dir = if flat.Magnitude > 1e-3 then flat.Unit else aim
					CombatService.ApplyHit(ent, e, {
						Base = 0,
						Direction = dir,
						Kind = id .. "_finale",
						Strength = 2,
						Ragdoll = cfg.FinaleRagdoll,
						Velocity = dir * cfg.FinaleKnockback + Vector3.new(0, 18, 0),
						PushTime = 0.4,
						Uncounterable = true,
					})
				end
			end
		end
		return true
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
		cancelled = false -- the barrage is under way: from here on it only ends by finishing or by the caster being stopped
		if barrage() then
			waitFor(cfg.Recovery)
		else
			cancelled = true
		end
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
