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
--   "Barrage", seconds, big (boolean: phase 2 ammo)
--   "Reload", seconds (he stops firing and says RELOAD)
--   "Burst", origin (muzzle), aim (flat unit), seed (clients re-derive each bullet direction from it), big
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

	-- BARRAGE (minigun): every tick BulletsPerTick bullets leave the muzzle along his CURRENT facing inside a spread cone.
	-- Directions come from Random.new(seed) and the same seed is sent to clients, so what they draw is what is tested.
	-- Per-victim budget (hits[1] split in TargetHits chunks) caps total damage and HitInterval stops a dense stream from
	-- stacking hits, so standing in the stream costs ~4.5 damage/s and the 65 total needs a full 10 s of being shot.
	local P: any = cfg -- the active ammo profile: cfg for phase 1, cfg.Big for phase 2
	local bulletParams = RaycastParams.new()
	bulletParams.FilterType = Enum.RaycastFilterType.Exclude
	local function wallDistance(origin: Vector3, dir: Vector3): number
		local skip: { Instance } = {}
		for model in CombatService.All() do
			table.insert(skip, model)
		end
		bulletParams.FilterDescendantsInstances = skip
		local r = Workspace:Raycast(origin, dir * P.BulletRange, bulletParams)
		return if r then r.Distance else P.BulletRange
	end

	local dealt: { [CombatService.Entity]: { N: number, Last: number } } = {}
	local perHit: number = hits[1] / cfg.TargetHits

	local function bulletDir(base: Vector3, rng: Random): Vector3
		local yaw = math.rad((rng:NextNumber() * 2 - 1) * P.Spread)
		local pitch = math.rad((rng:NextNumber() * 2 - 1) * cfg.PitchSpread)
		return (CFrame.lookAt(Vector3.zero, base) * CFrame.Angles(pitch, yaw, 0)).LookVector
	end

	local function resolveBurst(origin: Vector3, base: Vector3, seed: number)
		local rng = Random.new(seed)
		local victims = {}
		for _, e in CombatService.All() do
			if e ~= ent and e.Alive then
				table.insert(victims, e)
			end
		end
		if #victims == 0 then
			for _ = 1, P.BulletsPerTick do
				bulletDir(base, rng) -- keep the stream in step with the clients
			end
			return
		end
		for _ = 1, P.BulletsPerTick do
			local dir = bulletDir(base, rng)
			local wall = wallDistance(origin, dir)
			for _, e in victims do
				local v = e.Root.Position + Vector3.new(0, 0.5, 0) - origin
				local t = v:Dot(dir)
				-- point blank: anyone within CloseRange studs in front of him is inside the (thick) stream whatever the
				-- exact bullet angle, so a crowd in his face can never slip through the cone
				local flatOff = Vector3.new(v.X, 0, v.Z)
				local close = flatOff.Magnitude <= cfg.CloseRange
					and (flatOff.Magnitude < 2.5 or base:Dot(flatOff.Unit) > 0.1)
				if close or (t > 0 and t <= wall and (v - dir * t).Magnitude <= P.BulletRadius) then
					local rec = dealt[e]
					if not rec then
						rec = { N = 0, Last = -1e9 }
						dealt[e] = rec
					end
					local now = CombatService.Now()
					if rec.N < P.TargetHits and now - rec.Last >= cfg.HitInterval then
						rec.N += 1
						rec.Last = now
						local flat = Vector3.new(dir.X, 0, dir.Z)
						CombatService.ApplyHit(ent, e, {
							Base = perHit,
							Bonus = bonus,
							Direction = if flat.Magnitude > 1e-3 then flat.Unit else base,
							Kind = id,
							Strength = 0.5,
							Velocity = dir * 12,
							PushTime = 0.1,
							Brake = true,
							Uncounterable = true,
						})
					end
				end
			end
		end
	end

	local function firePhase(big: boolean, seconds: number): boolean
		P = if big then cfg.Big else cfg
		perHit = hits[if big then 2 else 1] / P.TargetHits
		table.clear(dealt)
		fx("Ability", ent.Model, id, "Barrage", seconds, big)
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			task.wait(TICK)
			if not alive() then
				return false
			end
			hold()
			planted()
			-- he keeps aiming: the player's own camera turns the (client-owned) body while he is planted
			local base = CombatService.FlatLook(ent.Root)
			-- the hip-held muzzle is about 7 studs out in front of him (client weapon geometry), so shots start there
			local origin = ent.Root.Position
				+ base * 6.5
				+ CombatService.FlatLook(ent.Root):Cross(Vector3.yAxis) * 1.5
				+ Vector3.new(0, -0.9, 0)
			local seed = math.random(1, 2 ^ 30)
			fx("Ability", ent.Model, id, "Burst", origin, base, seed, big)
			-- hits are resolved from just in front of his BODY, not the muzzle: a victim standing closer than the muzzle
			-- (point blank) is still in the stream
			resolveBurst(ent.Root.Position + base * 0.5 + Vector3.new(0, -0.5, 0), base, seed)
		end
		return true
	end

	local function barrage(): boolean
		if not firePhase(false, cfg.Phase1Time) then
			return false
		end
		-- RELOAD: he stops shooting, says so, and loads the big ammo (he is a sitting duck for ReloadTime)
		fx("Ability", ent.Model, id, "Reload", cfg.ReloadTime)
		if not waitFor(cfg.ReloadTime) then
			return false
		end
		if not firePhase(true, cfg.Phase2Time) then
			return false
		end
		-- finale: a last shockwave knocks nearby enemies away (no damage: the budget belongs to the barrage)
		local origin = ent.Root.Position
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
		ent.Model:SetAttribute("FreeAim", true) -- client keeps turning him with the camera while Casting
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
		ent.Model:SetAttribute("FreeAim", false)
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
		-- minigun phase: hand his body back so the player can sweep the stream by turning the camera
		CombatService.ReleaseControl(ent)
		locked = false
		ent.Model:SetAttribute("FreeAim", true)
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
			ent.Model:SetAttribute("GunErr", tostring(err))
		end
		if locked then
			pcall(CombatService.ReleaseControl, ent)
		end
		ent.Model:SetAttribute("FreeAim", nil)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle") -- also re-derives WalkSpeed
		end
		fx("Ability", ent.Model, id, "End", cancelled)
	end)
end
