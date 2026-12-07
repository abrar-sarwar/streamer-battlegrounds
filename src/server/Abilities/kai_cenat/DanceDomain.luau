--!strict
-- DANCE DOMAIN (awakened 3): Kai plants his feet, a ground ring shows the maximum radius, the floor expands over
-- Expansion seconds (escape window), then the server captures every ELIGIBLE fighter still inside the radius
-- (alive, not dead/awakening/cinematic, not already in a domain, not inside the post-release crowd-control immunity).
-- Captured fighters are Stunned (no attack, dash or block) and the clients play the synchronized dance on them;
-- nobody is pulled in. After Duration + FinalBeat the shockwave hits every fighter STILL captured (25, ragdoll) and
-- all are released with CcImmunity seconds of immunity (no chained domains). Every exit path releases everyone:
-- Kai interrupted/dead/disconnected, victim dead/left, state ended. There are no teams in the project yet, so every
-- other fighter is an opponent; add a team check in `eligible` when teams land.
local CombatService = require("../../Combat/CombatService")
local KaiService = require("../../Combat/KaiService")
local Common = require("./Common")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Combat.Config)

local capturedBy: { [CombatService.Entity]: CombatService.Entity } = setmetatable(
	{},
	{ __mode = "k" }
) :: any
local immuneUntil: { [CombatService.Entity]: number } = setmetatable({}, { __mode = "k" }) :: any
local BAD_STATES = { Dead = true, Awakening = true, Cinematic = true, Grabbed = true }

local function eligible(v: CombatService.Entity): boolean
	return v.Alive
		and not BAD_STATES[v.State]
		and not capturedBy[v]
		and CombatService.Now() >= (immuneUntil[v] or 0)
end

return function(ent: CombatService.Entity, ability: any, _ctx: any)
	local cfg = Config.Kai.Domain
	local c = Common.Start(ent, ability, 4)
	KaiService.Suppress(ent, true) -- the domain owns his timing: no passive dance recoveries in here

	task.spawn(function()
		local captured: { CombatService.Entity } = {}
		local released = false
		local function releaseAll()
			if released then
				return
			end
			released = true
			local models: { Model } = {}
			for _, v in captured do
				capturedBy[v] = nil
				immuneUntil[v] = CombatService.Now() + cfg.CcImmunity
				table.insert(models, v.Model)
				if v.Alive and v.State == "Stunned" then
					CombatService.SetState(v, "Idle")
				end
			end
			c.Emit("Release", models)
			KaiService.Suppress(ent, false)
		end

		local ok, err = pcall(function()
			CombatService.TakeControl(ent)
			local origin = ent.Root.Position
			local floorY = CombatService.FloorUnder(ent) or (origin.Y - 3)
			local center = Vector3.new(origin.X, floorY, origin.Z)
			c.Emit("Prep", center, cfg.Radius)
			if not Common.Wait(c, cfg.Prep) then
				return
			end
			c.Emit("Expand", center, cfg.Radius, cfg.Expansion)
			Common.KeepAlive(c, 4)
			if not Common.Wait(c, cfg.Expansion) then
				return
			end
			-- capture: only fighters inside the final radius right now, nearest first, capped
			local total = cfg.Duration + cfg.FinalBeat
			for _, v in Common.InRadius(ent, center, cfg.Radius, 14) do
				if #captured >= cfg.MaxCaptured then
					break
				end
				if eligible(v) then
					capturedBy[v] = ent
					table.insert(captured, v)
					CombatService.SetState(v, "Stunned", total + 0.1)
				end
			end
			local models: { Model } = {}
			for _, v in captured do
				table.insert(models, v.Model)
			end
			c.Emit("Capture", models, CombatService.Now(), cfg.Duration, cfg.FinalBeat)
			Common.KeepAlive(c, total + 0.5)

			local t0 = os.clock()
			while os.clock() - t0 < total do
				if not c.Alive() then
					return
				end
				for i = #captured, 1, -1 do
					local v = captured[i]
					if not Common.Present(v) or v.State ~= "Stunned" then
						capturedBy[v] = nil
						immuneUntil[v] = CombatService.Now() + cfg.CcImmunity
						table.remove(captured, i) -- hit out of it, killed, or left: released individually
						c.Emit("DropOne", v.Model)
					end
				end
				task.wait(0.05)
			end
			-- final beat shockwave
			local still = table.clone(captured)
			c.Emit("Shockwave", center, cfg.Radius)
			for _, v in still do
				if Common.Present(v) then
					local off =
						Vector3.new(v.Root.Position.X - center.X, 0, v.Root.Position.Z - center.Z)
					local dir = if off.Magnitude > 1e-3
						then off.Unit
						else CombatService.FlatLook(ent.Root)
					CombatService.SetState(v, "Idle")
					CombatService.ApplyHit(ent, v, {
						Base = c.Hits[1],
						Bonus = c.Bonus,
						Direction = dir,
						Kind = c.Id,
						Strength = 2,
						Uncounterable = true,
						Ragdoll = cfg.Ragdoll,
						Velocity = dir * cfg.Knockback + Vector3.new(0, cfg.Lift, 0),
						PushTime = 0.4,
					})
				end
			end
		end)
		if not ok then
			warn("[dance_domain]", err)
		end
		releaseAll()
		if c.Alive() then
			Common.Wait(c, cfg.Recovery)
		end
		c.Finish(false)
	end)
end
