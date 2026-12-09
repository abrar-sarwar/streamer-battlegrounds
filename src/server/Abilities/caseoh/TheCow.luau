--!strict
-- THE COW! (Awakened slot 2): a cartoon cow charges along a line, scooping up to Cow.MaxCarried enemies and
-- launching them at the final impact. Server-authoritative: the cow is only a position along a ray (no physics
-- object). Clients build and animate the cow from the same speed curve; nothing here depends on that.
--
-- Fx events (CombatService.Fx("Ability", model, "the_cow", stage, ...extra)):
--   "Point",  dir (Vector3)                                  caster points
--   "Summon", groundPos (Vector3), dir (Vector3)             cow appears (clients build the model)
--   "Scrape", seconds                                        cow lowers its head and scrapes the ground
--   "Charge", groundPos, dir, runStart (server time), stopS  run begins; stopS = studs the cow can run (wall-truncated)
--   "Catch",  victimModel (Model)                            a victim was scooped up
--   "Impact", groundPos (Vector3), carriedCount (number)     the cow stopped (wall or max distance); launch follows
--   "End"                                                    cow is gone, everything released
-- Speed curve (clients repeat it): v(s) = StartSpeed + (EndSpeed - StartSpeed) * s / Distance, so
-- s(t) = A * (exp(k t) - 1), A = StartSpeed * Distance / (EndSpeed - StartSpeed), k = (EndSpeed - StartSpeed) / Distance.
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local SCRAPE_APPEAR = 0.2 -- Summon -> Scrape
local HOLD_AFTER_IMPACT = 0.12 -- brief beat of the pile-up before the launch is applied (Cow.CarryTime also holds)
local WALL_PAD = 3.5 -- cow nose ahead of its centre
local CARRY_SLOTS = {
	Vector3.new(0, 0, 0),
	Vector3.new(-2.4, 0, 0.6),
	Vector3.new(2.4, 0, 0.6),
	Vector3.new(0, 0, 2.4),
}

local function distanceAt(cfg: any, t: number): number
	local a: number, b: number, d: number = cfg.StartSpeed, cfg.EndSpeed, cfg.Distance
	if b <= a then
		return math.min(a * t, d)
	end
	local k = (b - a) / d
	return math.min(a * d / (b - a) * (math.exp(k * t) - 1), d)
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.CaseOh.Cow
	local seq = ent.Seq
	CombatService.SetState(ent, "Casting", 3)
	CombatService.StartCooldown(ent, ability)
	local bonus = CombatService.PassiveBonus(ent) -- one snapshot for every hit of the move
	local hits: { number } = ability.Hits
	local id: string = ability.Id
	local fx = CombatService.Fx
	local dir = CombatService.FlatLook(ent.Root)

	local function alive(): boolean
		return ent.Alive and ent.Seq == seq and ent.State == "Casting"
	end
	local function hold()
		ent.StateUntil = CombatService.Now() + 2.5
	end

	local carried: { CombatService.Entity } = {}
	local seen: { [CombatService.Entity]: boolean } = {}
	local took = false

	local function waitFor(seconds: number): boolean
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			task.wait(math.min(0.05, seconds - (os.clock() - t0)))
			if not alive() then
				return false
			end
			hold()
		end
		return alive()
	end

	local function rayParams(): RaycastParams
		local skip: { Instance } = {}
		for model in CombatService.All() do
			table.insert(skip, model)
		end
		local p = RaycastParams.new()
		p.FilterType = Enum.RaycastFilterType.Exclude
		p.FilterDescendantsInstances = skip
		p.RespectCanCollide = true
		return p
	end

	local function groundY(params: RaycastParams, pos: Vector3, fallback: number): number
		local r = Workspace:Raycast(pos + Vector3.new(0, 5, 0), Vector3.new(0, -20, 0), params)
		return if r then r.Position.Y else fallback
	end

	-- Distance (studs) the cow can run from `from` along dir before a steep wall; Distance if none.
	local function wallDistance(params: RaycastParams, from: Vector3): number
		local center = from + Vector3.new(0, cfg.CenterHeight, 0)
		local r = Workspace:Raycast(center, dir * (cfg.Distance + WALL_PAD), params)
		if r and math.abs(r.Normal.Y) < 0.7 then
			return math.clamp(r.Distance - WALL_PAD, 0, cfg.Distance)
		end
		return cfg.Distance
	end

	local function drop(v: CombatService.Entity)
		if v.State == "Grabbed" and v.Alive then
			CombatService.SetState(v, "Idle")
		end
		pcall(CombatService.ReleaseControl, v)
	end

	local function holdPositions(base: Vector3, gy: number)
		local right = Vector3.new(-dir.Z, 0, dir.X) -- dir rotated to its right-hand side
		local i = 1
		while i <= #carried do
			local v = carried[i]
			if not v.Alive or v.State ~= "Grabbed" then
				drop(v)
				table.remove(carried, i)
			else
				local slot = CARRY_SLOTS[i]
				local pos = base + dir * (WALL_PAD - 0.4 + slot.Z) + right * slot.X
				local up = v.Humanoid.HipHeight + v.Root.Size.Y / 2 + 0.6
				v.Root.CFrame = CFrame.lookAt(
					Vector3.new(pos.X, gy + up, pos.Z),
					Vector3.new(base.X, gy + up, base.Z)
				)
				v.Root.AssemblyLinearVelocity = Vector3.zero
				v.Root.AssemblyAngularVelocity = Vector3.zero
				i += 1
			end
		end
	end

	local function body()
		CombatService.TakeControl(ent)
		took = true
		local rootPos = ent.Root.Position
		ent.Root.CFrame = CFrame.lookAt(rootPos, rootPos + dir)
		fx("Ability", ent.Model, id, "Point", dir)
		if not waitFor(cfg.Point) then
			return
		end

		local params = rayParams()
		local startFlat = ent.Root.Position + dir * cfg.SpawnAhead
		local gy = groundY(params, startFlat, ent.Root.Position.Y - 3)
		local start = Vector3.new(startFlat.X, gy, startFlat.Z)
		fx("Ability", ent.Model, id, "Summon", start, dir)
		if not waitFor(SCRAPE_APPEAR) then
			return
		end
		fx("Ability", ent.Model, id, "Scrape", cfg.Scrape)
		if not waitFor(cfg.Scrape) then
			return
		end

		local stopS = wallDistance(params, start)
		local runStart = CombatService.Now()
		fx("Ability", ent.Model, id, "Charge", start, dir, runStart, stopS)
		local t0 = os.clock()
		local s = 0
		local ground = gy
		local cow = start
		local catchShare: number = math.min(cfg.CatchDamage, hits[1])
		local launchShare: number = hits[1] - catchShare
		while true do
			task.wait(cfg.Tick)
			if not alive() then
				return
			end
			hold()
			local want = math.min(distanceAt(cfg, os.clock() - t0), stopS)
			-- authoritative wall check each step (props may have changed since the first ray)
			local center = start + dir * s + Vector3.new(0, cfg.CenterHeight, 0)
			local ahead = (want - s) + WALL_PAD
			local r = Workspace:Raycast(center, dir * ahead, params)
			local blocked = false
			if r and math.abs(r.Normal.Y) < 0.7 then
				want = math.max(s, r.Distance - WALL_PAD)
				blocked = true
			end
			s = want
			local flat = start + dir * s
			ground = groundY(params, flat, ground)
			cow = Vector3.new(flat.X, ground, flat.Z)

			-- validated cow collision box (cow-local test around the cow position)
			local boxCenter = cow + Vector3.new(0, cfg.CenterHeight, 0)
			local cf = CFrame.lookAt(boxCenter, boxCenter + dir)
			if CombatService.ShowHitboxes then
				fx("Hitbox", cf, Vector3.new(cfg.Width, cfg.Height, cfg.Length))
			end
			for _, e in CombatService.All() do
				if e ~= ent and e.Alive and not seen[e] and #carried < cfg.MaxCarried then
					local p = cf:PointToObjectSpace(e.Root.Position)
					if
						math.abs(p.X) <= cfg.Width / 2 + cfg.BodySlack
						and math.abs(p.Z) <= cfg.Length / 2 + cfg.BodySlack
						and math.abs(p.Y) <= cfg.Height / 2 + cfg.BodySlack
					then
						seen[e] = true
						local res = CombatService.ApplyHit(ent, e, {
							Base = catchShare,
							Bonus = bonus,
							Direction = dir,
							Kind = id .. "_catch",
							Strength = 1,
							Uncounterable = true,
						})
						if res.Hit and not res.Blocked and not res.Killed and e.Alive then
							CombatService.SetState(e, "Grabbed", 3.5)
							CombatService.TakeControl(e)
							table.insert(carried, e)
							fx("Ability", ent.Model, id, "Catch", e.Model)
						end
					end
				end
			end
			holdPositions(cow, ground)
			if blocked or s >= stopS - 0.01 then
				break
			end
		end

		-- final impact: the cow stops, victims are held for the pile-up, then launched
		fx("Ability", ent.Model, id, "Impact", cow, #carried)
		if not waitFor(math.max(cfg.CarryTime, HOLD_AFTER_IMPACT)) then
			return
		end
		holdPositions(cow, ground)
		local launched = table.clone(carried)
		table.clear(carried)
		for _, v in launched do
			if v.Alive and v.State == "Grabbed" then
				local pos = v.Root.Position
				local away = Vector3.new(pos.X - cow.X, 0, pos.Z - cow.Z)
				local side = if away.Magnitude > 0.5 then away.Unit * 12 else Vector3.zero
				CombatService.ReleaseControl(v)
				CombatService.ApplyHit(ent, v, {
					Base = launchShare,
					Bonus = bonus,
					Direction = dir,
					Kind = id .. "_launch",
					Strength = 1.8,
					Ragdoll = cfg.Ragdoll,
					Velocity = dir * cfg.Launch + side + Vector3.new(0, cfg.Lift, 0),
					PushTime = 0.45,
					Uncounterable = true,
				})
				-- a victim that somehow survived the hit without changing state is still released
				if v.Alive and v.State == "Grabbed" then
					CombatService.SetState(v, "Ragdolled", cfg.Ragdoll)
				end
			end
		end
		waitFor(0.5) -- caster recovery
	end

	task.spawn(function()
		local ok, err = pcall(body)
		if not ok then
			warn("[TheCow] " .. tostring(err))
		end
		for _, v in carried do
			drop(v)
		end
		table.clear(carried)
		if took then
			pcall(CombatService.ReleaseControl, ent)
		end
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		fx("Ability", ent.Model, id, "End")
	end)
end
