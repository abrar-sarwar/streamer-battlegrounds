--!strict
-- Shared scaffolding for Joe's ability runners: one cast session with interruption-safe cleanup, plus the target,
-- destination and projectile checks they need. The server decides everything here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CombatService = require("../../Combat/CombatService")
local Projectile = require(ReplicatedStorage:WaitForChild("Shared").Combat.Projectile)

local Cast = {}

export type Entity = CombatService.Entity

export type Session = {
	Ent: Entity,
	Id: string,
	Bonus: number,
	Alive: () -> boolean,
	Wait: (seconds: number) -> boolean, -- false when the cast was interrupted
	Fx: (stage: string, ...any) -> (),
	OnCleanup: (fn: () -> ()) -> (),
}

-- Runs `body` as an ability cast. Cleanup always runs and "End" fires exactly once.
function Cast.Run(ent: Entity, ability: any, body: (s: Session) -> ())
	local seq = ent.Seq
	local cleanups: { () -> () } = {}
	CombatService.SetState(ent, "Casting", 4)
	CombatService.StartCooldown(ent, ability)

	local function alive(): boolean
		if ent.Alive and ent.Seq == seq and ent.State == "Casting" and ent.Root.Parent ~= nil then
			ent.StateUntil = CombatService.Now() + 2 -- long sequences outlive the 4 s state cap
			return true
		end
		return false
	end
	local session: Session = {
		Ent = ent,
		Id = ability.Id,
		Bonus = CombatService.PassiveBonus(ent),
		Alive = alive,
		Wait = function(seconds: number): boolean
			local t0 = os.clock()
			repeat
				if not alive() then
					return false
				end
				task.wait()
			until os.clock() - t0 >= seconds
			return alive()
		end,
		Fx = function(stage: string, ...: any)
			CombatService.Fx("Ability", ent.Model, ability.Id, stage, ...)
		end,
		OnCleanup = function(fn)
			table.insert(cleanups, fn)
		end,
	}

	task.spawn(function()
		local ok, err = xpcall(body, debug.traceback, session)
		if not ok then
			warn(`[{ability.Id}] {err}`)
		end
		for i = #cleanups, 1, -1 do
			local cleaned, why = pcall(cleanups[i])
			if not cleaned then
				warn(`[{ability.Id}] cleanup: {why}`)
			end
		end
		CombatService.ReleaseControl(ent)
		if ent.Seq == seq and ent.State == "Casting" then
			CombatService.SetState(ent, "Idle")
		end
		session.Fx("End")
	end)
end

function Cast.Flat(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else fallback
end

-- Only the map: fighters never count as walls or floor.
local function mapParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local skip: { Instance } = {}
	for model in CombatService.All() do
		table.insert(skip, model)
	end
	params.FilterDescendantsInstances = skip
	return params
end
Cast.MapParams = mapParams

function Cast.Clear(from: Vector3, to: Vector3): boolean
	return Workspace:Raycast(from, to - from, mapParams()) == nil
end

function Cast.Eligible(e: Entity): boolean
	return e.Alive
		and not e.Protected
		and e.State ~= "Dead"
		and e.State ~= "Grabbed"
		and e.State ~= "Awakening"
		and e.State ~= "Cinematic"
		and CombatService.Now() >= e.InvulnUntil
end

-- Nearest eligible enemy in range with line of sight, preferring what he is facing.
function Cast.Target(ent: Entity, range: number, minDot: number?): Entity?
	local look = CombatService.FlatLook(ent.Root)
	local best: Entity? = nil
	local bestScore = math.huge
	for _, e in CombatService.All() do
		if e ~= ent and Cast.Eligible(e) then
			local off = e.Root.Position - ent.Root.Position
			local d = off.Magnitude
			local dot = look:Dot(Cast.Flat(off, look))
			if
				d <= range
				and dot >= (minDot or -1)
				and Cast.Clear(ent.Root.Position, e.Root.Position)
			then
				local score = d * (1.5 - 0.5 * dot)
				if score < bestScore then
					best, bestScore = e, score
				end
			end
		end
	end
	return best
end

-- A standing position at `wanted`, or nil: needs floor under it, no wall between it and `from`, and room for a body.
function Cast.Destination(ent: Entity, from: Vector3, wanted: Vector3): Vector3?
	local params = mapParams()
	if Workspace:Raycast(from, wanted - from, params) then
		return nil
	end
	local floor = Workspace:Raycast(wanted + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), params)
	if not floor then
		return nil
	end
	local up = ent.Humanoid.HipHeight + ent.Root.Size.Y / 2
	local pos = Vector3.new(wanted.X, floor.Position.Y + up, wanted.Z)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
	overlap.RespectCanCollide = true
	if #Workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(2, 3.5, 2), overlap) > 0 then
		return nil
	end
	return pos
end

function Cast.Place(ent: Entity, pos: Vector3, lookAt: Vector3)
	ent.Root.CFrame = CFrame.lookAt(pos, Vector3.new(lookAt.X, pos.Y, lookAt.Z))
	ent.Root.AssemblyLinearVelocity = Vector3.zero
end

-- Aim = his facing, with a clamped upward/downward pitch from the client's camera (intent only).
function Cast.Aim(ent: Entity, maxPitch: number): Vector3
	local look = CombatService.FlatLook(ent.Root)
	local pitch = math.rad(math.clamp(ent.LookPitch, -maxPitch, maxPitch))
	return (look * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)).Unit
end

-- Server projectile: swept segment tests every frame (no tunnelling, no physics parts, no homing).
-- onEnd(position, directHit) fires exactly once, at a victim, a wall, max range, or when `keepGoing` fails.
function Cast.Fire(
	ent: Entity,
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	radius: number,
	onEnd: (position: Vector3, victim: Entity?) -> ()
)
	task.spawn(function()
		local pos = origin
		local travelled = 0
		while travelled < range do
			local dt = task.wait()
			local step = math.min(speed * dt, range - travelled)
			local nextPos = pos + direction * step
			local wall = Workspace:Raycast(pos, nextPos - pos, mapParams())
			local limit = if wall then (wall.Position - pos).Magnitude else step
			local victim: Entity? = nil
			local best = math.huge
			for _, e in CombatService.All() do
				if e ~= ent and e.Alive and not e.Protected then
					local p = e.Root.Position
					local along = Projectile.SegmentHit(
						pos.X,
						pos.Y,
						pos.Z,
						direction.X,
						direction.Y,
						direction.Z,
						limit,
						p.X,
						p.Y,
						p.Z,
						radius
					)
					if along and along < best then
						victim, best = e, along
					end
				end
			end
			if victim then
				onEnd(pos + direction * best, victim)
				return
			end
			if wall then
				onEnd(wall.Position, nil)
				return
			end
			pos = nextPos
			travelled += step
		end
		onEnd(pos, nil)
	end)
end

return Cast
