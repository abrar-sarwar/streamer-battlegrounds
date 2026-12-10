--!strict
-- What the players actually have to DO on Jupiter. One objective per wave (generators, signal spires, uplink, the
-- breaching cannon) and the boss's Key Ward, which only falls when its locks are turned. Interaction is through
-- server-side ProximityPrompts, so no client remote is involved. The HUD reads the Objective* attributes.
local Workspace = game:GetService("Workspace")

local CombatService = require("../Combat/CombatService")
local Props = require("./Props")
local Remotes = require("./JupiterRemotes")
local World = require("./JupiterWorldService")

export type Objective = {
	Zone: number,
	Update: (alive: { CombatService.Entity }, dt: number) -> boolean, -- true once complete
	Cleanup: () -> (),
}

local ObjectiveService = {}

local V = Vector3.new
local CF = CFrame.new
local GREEN = Color3.fromRGB(90, 255, 150)
local AMBER = Color3.fromRGB(255, 176, 50)
local RED = Color3.fromRGB(255, 60, 44)

local function attr(name: string, value: any)
	Remotes.Folder:SetAttribute(name, value)
end

function ObjectiveService.Show(title: string?, detail: string?, at: Vector3?)
	attr("Objective", title)
	attr("ObjectiveDetail", detail)
	attr("ObjectiveAt", at)
end

local function holder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = World.Folder() or Workspace
	return f
end

local function part(
	f: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material?,
	o: any?
): Part
	return Props.part(f, name, size, cf, color, mat or Enum.Material.Metal, o)
end

local function glow(f: Instance, size: Vector3, cf: CFrame, color: Color3): (Part, PointLight)
	local p = part(f, "Glow", size, cf, color, nil, { Neon = true, Deco = true })
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = 26
	l.Brightness = 2
	l.Parent = p
	return p, l
end

local function paint(p: Part, l: PointLight, color: Color3)
	p.Color = color
	l.Color = color
end

local function fighting(player: Player, alive: { CombatService.Entity }): boolean
	for _, e in alive do
		if e.Player == player then
			return true
		end
	end
	return false
end

local function prompt(on: BasePart, action: string, object: string, hold: number): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = 14
	p.RequiresLineOfSight = false
	p.Parent = on
	return p
end

local function boom(pos: Vector3, size: number)
	Remotes.Fx:FireAllClients("Shake", 0.9, 0.8, pos)
	Remotes.Fx:FireAllClients("Boss", "Shockwave", pos, size, 0.7)
	local e = Instance.new("Explosion")
	e.Position = pos
	e.BlastRadius = size / 3
	e.BlastPressure = 0
	e.DestroyJointRadiusPercent = 0
	e.ExplosionType = Enum.ExplosionType.NoCraters
	e.Parent = Workspace
end

-- ───────────── stage objectives ─────────────

-- 1: restart the two generators that power the next gate
local function generators(): Objective
	local f = holder("Objective_Generators")
	local latest: { CombatService.Entity } = {}
	local on: { [number]: boolean } = {}
	local count = 0
	for i, pos in World.Generators do
		local cf = CF(pos)
		part(
			f,
			"Pad",
			V(14, 0.6, 14),
			cf * CF(0, 0.3, 0),
			Color3.fromRGB(46, 48, 54),
			Enum.Material.DiamondPlate
		)
		part(f, "Body", V(8, 7, 6), cf * CF(0, 4, 0), Color3.fromRGB(104, 100, 78))
		for k = -1, 1 do
			part(
				f,
				"Coil",
				V(7, 1.8, 1.8),
				cf * CF(k * 2.6, 8.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(176, 110, 60),
				nil,
				{ Shape = Enum.PartType.Cylinder, Deco = true }
			)
		end
		local lamp, l = glow(f, V(6, 0.8, 0.4), cf * CF(0, 5.8, 3.2), RED)
		local lamp2, l2 = glow(f, V(6, 0.8, 0.4), cf * CF(0, 5.8, -3.2), RED)
		local console =
			part(f, "Console", V(3, 3, 1), cf * CF(0, 2.4, 3.6), Color3.fromRGB(40, 42, 50))
		local p = prompt(console, "Restart", "GENERATOR " .. i, 3)
		p.Triggered:Connect(function(player)
			if on[i] or not fighting(player, latest) then
				return
			end
			on[i] = true
			count += 1
			p.Enabled = false
			paint(lamp, l, GREEN)
			paint(lamp2, l2, GREEN)
			Remotes.Event:FireAllClients("Transmission", "GENERATOR " .. i .. " ONLINE")
		end)
	end
	return {
		Zone = 1,
		Update = function(alive)
			latest = alive
			local nextAt = if on[1] then World.Generators[2] else World.Generators[1]
			ObjectiveService.Show(
				"POWER THE GATE",
				`Restart the generators  {count}/2`,
				nextAt + V(0, 10, 0)
			)
			return count >= 2
		end,
		Cleanup = function()
			for _, d in f:GetDescendants() do
				if d:IsA("ProximityPrompt") then
					d.Enabled = false
				end
			end
		end,
	}
end

-- 2: plant charges on the three signal spires
local function spires(): Objective
	local f = holder("Objective_Spires")
	local latest: { CombatService.Entity } = {}
	local down: { [number]: boolean } = {}
	local count = 0
	for i, pos in World.Spires do
		local tower = Instance.new("Model")
		tower.Name = "Spire" .. i
		tower.Parent = f
		local cf = CF(pos)
		part(tower, "Root", V(12, 3, 12), cf * CF(0, 1.5, 0), Props.STONE, Enum.Material.Basalt)
		Props.key(tower, "SpireKey", cf * CF(0, 18, 0), 5, true, Props.DARK_GOLD)
		for k = 1, 3 do
			local ring = part(
				tower,
				"Ring",
				V(0.6, 14 - k * 2.6, 14 - k * 2.6),
				cf * CF(0, 8 + k * 8, 0) * CFrame.Angles(0, 0, math.rad(90)),
				RED,
				nil,
				{ Neon = true, Deco = true, Shape = Enum.PartType.Cylinder, Transparency = 0.65 }
			)
			ring.CastShadow = false
		end
		local beam = part(
			f,
			"Beam" .. i,
			V(1.6, 220, 1.6),
			cf * CF(0, 130, 0),
			RED,
			nil,
			{ Neon = true, Deco = true, Transparency = 0.55 }
		)
		local anchor =
			part(tower, "ChargePoint", V(3, 3, 3), cf * CF(0, 4, 6.5), Color3.fromRGB(60, 52, 36))
		local p = prompt(anchor, "Plant charge", "SIGNAL SPIRE", 2.5)
		p.Triggered:Connect(function(player)
			if down[i] or not fighting(player, latest) then
				return
			end
			down[i] = true
			p.Enabled = false
			local charge = glow(f, V(1.8, 1.8, 1.8), anchor.CFrame, AMBER)
			Remotes.Event:FireAllClients("Transmission", "CHARGE PLANTED: GET CLEAR")
			task.delay(3.5, function()
				if not tower.Parent then
					return
				end
				boom(pos + V(0, 12, 0), 60)
				charge:Destroy()
				tower:Destroy()
				beam:Destroy()
				count += 1
			end)
		end)
	end
	return {
		Zone = 2,
		Update = function(alive)
			latest = alive
			local nextAt = World.Spires[1]
			for i, pos in World.Spires do
				if not down[i] then
					nextAt = pos
					break
				end
			end
			ObjectiveService.Show(
				"SILENCE THE SIGNAL",
				`Plant charges on the spires  {count}/3`,
				nextAt + V(0, 14, 0)
			)
			return count >= 3
		end,
		Cleanup = function()
			f:Destroy()
		end,
	}
end

-- 3: hold the ground around the uplink while it calls Earth
local function uplink(): Objective
	local f = holder("Objective_Uplink")
	local cf = CF(World.Uplink)
	local RADIUS = 22
	part(f, "Mast", V(2, 26, 2), cf * CF(0, 13, 0), Color3.fromRGB(120, 124, 132))
	part(f, "Foot", V(8, 2, 8), cf * CF(0, 1, 0), Color3.fromRGB(70, 72, 80))
	part(
		f,
		"Dish",
		V(1.2, 13, 13),
		cf * CF(0, 24, 0) * CFrame.Angles(0, math.rad(90), math.rad(35)),
		Color3.fromRGB(214, 214, 208),
		nil,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	local lamp, l = glow(f, V(2, 2, 2), cf * CF(0, 27.5, 0), AMBER)
	local zone = part(
		f,
		"Zone",
		V(0.3, RADIUS * 2, RADIUS * 2),
		cf * CF(0, 0.45, 0) * CFrame.Angles(0, 0, math.rad(90)),
		AMBER,
		nil,
		{ Neon = true, Deco = true, Shape = Enum.PartType.Cylinder, Transparency = 0.82 }
	)
	local progress = 0
	return {
		Zone = 2,
		Update = function(alive, dt)
			local inside = 0
			for _, e in alive do
				local off = e.Root.Position - World.Uplink
				if V(off.X, 0, off.Z).Magnitude <= RADIUS then
					inside += 1
				end
			end
			if inside > 0 then
				progress = math.min(1, progress + dt * (1 + 0.3 * (inside - 1)) / 45)
			end
			local color = if progress >= 1 then GREEN elseif inside > 0 then AMBER else RED
			zone.Color = color
			paint(lamp, l, color)
			local state = if inside > 0 then "" else "  (get inside the ring)"
			ObjectiveService.Show(
				"HOLD THE UPLINK",
				`Calling Earth  {math.floor(progress * 100)}%{state}`,
				World.Uplink + V(0, 30, 0)
			)
			return progress >= 1
		end,
		Cleanup = function()
			zone.Transparency = 1
		end,
	}
end

-- 4: walk the breaching cannon up the road and blow the cathedral doors
local function cannon(): Objective
	local f = holder("Objective_Cannon")
	local gun = Instance.new("Model")
	gun.Name = "BreachingCannon"
	gun.Parent = f
	local cf = CF(World.CannonStart)
	local army = Color3.fromRGB(96, 92, 72)
	local body = part(gun, "Carriage", V(11, 3, 16), cf * CF(0, 3, 0), army)
	part(gun, "Shield", V(13, 7, 1), cf * CF(0, 7, -4), army)
	part(
		gun,
		"Barrel",
		V(18, 3.4, 3.4),
		cf * CF(0, 8, -8) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(56, 58, 54),
		nil,
		{ Shape = Enum.PartType.Cylinder }
	)
	part(
		gun,
		"MuzzleRing",
		V(2, 4.4, 4.4),
		cf * CF(0, 8, -16) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(40, 40, 40),
		nil,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	for _, x in { -6.4, 6.4 } do
		for _, z in { -5, 0, 5 } do
			part(
				gun,
				"Wheel",
				V(2, 5, 5),
				cf * CF(x, 2.5, z),
				Color3.fromRGB(30, 28, 28),
				Enum.Material.Rubber,
				{ Shape = Enum.PartType.Cylinder, Deco = true }
			)
		end
	end
	local lamp, l = glow(gun, V(2, 1.2, 2), cf * CF(0, 11.2, 0), RED)
	gun.PrimaryPart = body
	local home = gun:GetPivot()
	local travel = World.CannonEnd - World.CannonStart
	local progress = 0
	local fired = false
	local fireAt: number? = nil
	return {
		Zone = 3,
		Update = function(alive, dt)
			local at = World.CannonStart + travel * progress
			local escort = 0
			for _, e in alive do
				local off = e.Root.Position - at
				if V(off.X, 0, off.Z).Magnitude <= 24 then
					escort += 1
				end
			end
			if progress < 1 and escort > 0 then
				progress = math.min(1, progress + dt * (1 + 0.25 * (escort - 1)) / 40)
				gun:PivotTo(home + travel * progress)
				paint(lamp, l, GREEN)
			else
				paint(lamp, l, if progress >= 1 then AMBER else RED)
			end
			if progress >= 1 and not fireAt then
				fireAt = os.clock() + 3
				Remotes.Event:FireAllClients("Transmission", "CANNON IN POSITION: FIRE IN 3")
			end
			if fireAt and not fired and os.clock() >= fireAt then
				fired = true
				local muzzle = World.CannonEnd + V(0, 8, -16)
				boom(muzzle, 30)
				boom(World.ArenaCenter + V(0, 14, World.ArenaRadius + 6), 90)
				World.OpenGate(4)
			end
			if fired then
				local doors = World.ArenaCenter + V(0, 20, World.ArenaRadius)
				ObjectiveService.Show("DOORS BREACHED", "Finish off the keys", doors)
			else
				local state = if progress >= 1
					then "  stand by"
					elseif escort > 0 then ""
					else "  (stay beside it to push)"
				local detail = `Escort the cannon  {math.floor(progress * 100)}%{state}`
				ObjectiveService.Show("BREACH THE CATHEDRAL", detail, at + V(0, 15, 0))
			end
			return fired
		end,
		Cleanup = function() end,
	}
end

local BY_WAVE: { () -> Objective } = { generators, spires, uplink, cannon }
local STAGE_OF_WAVE = { 1, 2, 2, 3 }

function ObjectiveService.StageOf(wave: number): number
	return STAGE_OF_WAVE[wave] or 1
end

function ObjectiveService.Begin(wave: number): Objective
	return (BY_WAVE[wave] or generators)()
end

-- ───────────── the Key Ward ─────────────

local WARD_DOWN_SECONDS = 20

local wardToken = 0

function ObjectiveService.EndWard()
	wardToken += 1
	local folder = World.Folder()
	local f = folder and folder:FindFirstChild("Objective_Ward")
	if f then
		f:Destroy()
	end
	ObjectiveService.Show(nil, nil, nil)
end

-- The boss cannot be damaged while the ward is up. Turning the locks (three; four once he is possessed) drops it for
-- a short window, then it reforms and the locks reset.
function ObjectiveService.BeginWard(
	boss: CombatService.Entity,
	alive: () -> { CombatService.Entity }
)
	ObjectiveService.EndWard()
	local mine = wardToken
	local f = holder("Objective_Ward")

	local scale = boss.Model:GetScale()
	local shield = part(
		f,
		"Ward",
		Vector3.one * 7 * scale,
		boss.Root.CFrame,
		Color3.fromRGB(255, 190, 60),
		Enum.Material.ForceField,
		{ Shape = Enum.PartType.Ball, Deco = true }
	)
	shield.Anchored = false
	shield.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = boss.Root
	weld.Part1 = shield
	weld.Parent = shield

	type Lock = { Prompt: ProximityPrompt, Lamp: Part, Light: PointLight, Turned: boolean }
	local locks: { Lock } = {}
	local turned = 0
	local downUntil = 0
	local function needed(): number
		return if ((boss.Model:GetAttribute("Phase") :: number?) or 1) >= 3 then 4 else 3
	end
	for i, pos in World.Locks do
		local cf = CFrame.lookAt(pos, V(World.ArenaCenter.X, pos.Y, World.ArenaCenter.Z))
		part(
			f,
			"LockBase",
			V(8, 1, 8),
			cf * CF(0, 0.5, 0),
			Color3.fromRGB(46, 44, 56),
			Enum.Material.DiamondPlate
		)
		local pillar =
			part(f, "LockPillar", V(3, 6, 3), cf * CF(0, 3.5, 0), Props.STONE, Enum.Material.Basalt)
		Props.key(f, "LockKey", cf * CF(0, 10, 0), 1.4, false)
		local lamp, l = glow(f, V(3.4, 0.6, 3.4), cf * CF(0, 6.8, 0), RED)
		local p = prompt(pillar, "Turn", "WARD LOCK " .. i, 2)
		local lock: Lock = { Prompt = p, Lamp = lamp, Light = l, Turned = false }
		locks[i] = lock
		p.Triggered:Connect(function(player)
			if
				wardToken ~= mine
				or lock.Turned
				or os.clock() < downUntil
				or not fighting(player, alive())
			then
				return
			end
			lock.Turned = true
			turned += 1
			p.Enabled = false
			paint(lamp, l, GREEN)
		end)
	end

	boss.InvulnUntil = math.huge
	Remotes.Event:FireAllClients("Banner", "HIS KEY WARD HOLDS", "TURN THE LOCKS TO BREAK IT")
	task.spawn(function()
		while wardToken == mine and boss.Alive and boss.Model.Parent do
			local now = os.clock()
			if downUntil > 0 and now >= downUntil then
				downUntil = 0
				turned = 0
				for _, lock in locks do
					lock.Turned = false
					lock.Prompt.Enabled = true
					paint(lock.Lamp, lock.Light, RED)
				end
				Remotes.Event:FireAllClients("Banner", "THE WARD REFORMS", "TURN THE LOCKS AGAIN")
			elseif downUntil == 0 and turned >= needed() then
				downUntil = now + WARD_DOWN_SECONDS
				boss.InvulnUntil = 0
				Remotes.Event:FireAllClients("Banner", "WARD BROKEN", "HIT HIM NOW")
				Remotes.Fx:FireAllClients("Shake", 1, 0.8, boss.Root.Position)
			end
			if downUntil == 0 then
				boss.InvulnUntil = math.huge
				shield.Transparency = 0
				local nextLock = World.Locks[1]
				for i, lock in locks do
					if not lock.Turned then
						nextLock = World.Locks[i]
						break
					end
				end
				ObjectiveService.Show(
					"BREAK HIS WARD",
					`Turn the locks  {turned}/{needed()}`,
					nextLock + V(0, 14, 0)
				)
			else
				shield.Transparency = 1
				ObjectiveService.Show(
					"ATTACK MATEO",
					`Ward down  {math.ceil(downUntil - now)}s`,
					boss.Root.Position + V(0, 6 * scale, 0)
				)
			end
			task.wait(0.15)
		end
		if wardToken == mine then
			ObjectiveService.EndWard()
		end
	end)
end

return ObjectiveService
