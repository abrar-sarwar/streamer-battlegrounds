--!strict
-- Joe's awakened moves, client presentation only (the server owns targets, projectiles, damage and holds). Stage
-- contracts: headers of src/server/Abilities/joe/{IHaveTheKeys,FalseReality,ForbiddenDoor,Confession}.luau.
-- Everything that touches the local camera, screen, visibility or movement is undone on End, death, respawn, model
-- removal, any handler error, or a safety timer.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Config = require(Shared.Combat.Config)
local Lib = script.Parent:WaitForChild("Lib")
local DebrisPool = require(Lib:WaitForChild("DebrisPool") :: ModuleScript) :: any
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("joe")
local JoeKeys = require(Lib:WaitForChild("JoeKeys") :: ModuleScript) :: any
local ShipScene = require(Lib:WaitForChild("ShipScene") :: ModuleScript) :: any
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local J = Config.Joe
local V3 = Vector3.new
local RGB = Color3.fromRGB
local BLACK = RGB(6, 3, 8)
local DARKRED = RGB(105, 6, 14)
local CAM_NAME = "JoeConfessionCamera"
local MAX_COSMETIC = 48

type Run = {
	Model: Model,
	Id: string,
	Dead: boolean,
	Folder: Folder,
	Keys: { Model },
	Tracks: { AnimationTrack },
	Conns: { RBXScriptConnection },
	Cleanups: { () -> () },
	Hidden: { [Instance]: any },
	Data: { [string]: any },
}
type Flight = { Key: Model, From: Vector3, Dir: Vector3, Speed: number, Range: number, T0: number }

local runs: { [Model]: Run } = {}
local flights: { [string]: Flight } = {}
local cosmeticAlive = 0
local trackCache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

local world = Instance.new("Folder")
world.Name = "JoeAwakenedFx"
world.Parent = Workspace

-- ───────────── helpers ─────────────
local function part(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function tween(inst: Instance, seconds: number, goal: { [string]: any })
	TweenService:Create(inst, TweenInfo.new(seconds, Enum.EasingStyle.Quad), goal):Play()
end

local function burst(pos: Vector3, radius: number, color: Color3, seconds: number, alpha: number?)
	local p =
		part(world, V3(1, 1, 1), CFrame.new(pos), color, Enum.Material.Neon, Enum.PartType.Ball)
	p.Transparency = alpha or (if DebrisPool.ReducedFlashing() then 0.6 else 0.15)
	tween(p, seconds, { Size = V3(1, 1, 1) * radius * 2, Transparency = 1 })
	Debris:AddItem(p, seconds + 0.1)
end

local function rootOf(model: Instance?): BasePart?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function asModel(v: unknown): Model?
	return if typeof(v) == "Instance" and v:IsA("Model") then v else nil
end

local function involved(run: Run, other: Model?): boolean
	local mine = player.Character
	return mine ~= nil and (mine == run.Model or mine == other)
end

local function play(run: Run, name: string)
	pcall(function()
		local clip = Clips.ForStreamer("joe", name)
		local def = Clips.Defs[clip]
		local hum = run.Model:FindFirstChildOfClass("Humanoid")
		local id = def and Clips.GetId(clip)
		if not hum or not def or not id then
			return
		end
		local per = trackCache[run.Model] or {}
		trackCache[run.Model] = per
		local track = per[clip]
		if not track then
			local animator = hum:FindFirstChildOfClass("Animator")
			if not animator then
				return
			end
			local anim = Instance.new("Animation")
			anim.AnimationId = id
			track = animator:LoadAnimation(anim)
			track.Priority = def.Priority or Enum.AnimationPriority.Action
			track.Looped = def.Looped == true
			per[clip] = track
		end
		for _, t in run.Tracks do
			t:Stop(0.1)
		end
		table.clear(run.Tracks)
		track:Play(0.1)
		table.insert(run.Tracks, track)
	end)
end

local function overlay(name: string, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")
	return gui
end

local function sheet(gui: Instance, color: Color3, alpha: number): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = alpha
	f.BorderSizePixel = 0
	f.Parent = gui
	return f
end

-- ───────────── local visibility ─────────────
local function hide(run: Run, model: Model)
	for _, d in model:GetDescendants() do
		if run.Hidden[d] ~= nil then
			continue
		end
		if d:IsA("BasePart") or d:IsA("Decal") then
			local i = d :: any
			run.Hidden[d] = i.Transparency
			i.Transparency = 1
		elseif d:IsA("BillboardGui") then
			run.Hidden[d] = d.Enabled
			d.Enabled = false
		end
	end
end

local function unhide(run: Run)
	for inst, was in run.Hidden do
		local i = inst :: any
		if inst:IsA("BillboardGui") then
			i.Enabled = was
		else
			i.Transparency = was
		end
	end
	table.clear(run.Hidden)
end

-- ───────────── lifecycle ─────────────
local function cleanup(run: Run)
	if run.Dead then
		return
	end
	run.Dead = true
	if runs[run.Model] == run then
		runs[run.Model] = nil
	end
	unhide(run)
	for i = #run.Cleanups, 1, -1 do
		local ok, err = pcall(run.Cleanups[i])
		if not ok then
			warn("[JoeAwakened] cleanup: " .. tostring(err))
		end
	end
	for _, c in run.Conns do
		c:Disconnect()
	end
	for _, t in run.Tracks do
		pcall(function()
			t:Stop(0.15)
		end)
	end
	for _, k in run.Keys do
		JoeKeys.Release(k)
	end
	run.Folder:Destroy()
end

local function begin(model: Model, id: string, safety: number): Run
	local old = runs[model]
	if old then
		cleanup(old)
	end
	local folder = Instance.new("Folder")
	folder.Name = id
	folder.Parent = world
	local run: Run = {
		Model = model,
		Id = id,
		Dead = false,
		Folder = folder,
		Keys = {},
		Tracks = {},
		Conns = {},
		Cleanups = {},
		Hidden = {},
		Data = {},
	}
	runs[model] = run
	table.insert(
		run.Conns,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				cleanup(run)
			end
		end)
	)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		table.insert(
			run.Conns,
			hum.Died:Connect(function()
				cleanup(run)
			end)
		)
	end
	task.delay(safety, cleanup, run)
	return run
end

local function each(run: Run, fn: (dt: number) -> ())
	table.insert(
		run.Conns,
		RunService.Heartbeat:Connect(function(dt)
			local ok, err = pcall(fn, dt)
			if not ok then
				warn("[JoeAwakened] " .. tostring(err))
				cleanup(run)
			end
		end)
	)
end

-- ───────────── flying keys (outlive the cast: the server's projectiles do too) ─────────────
local function endFlight(id: string)
	local f = flights[id]
	if f then
		flights[id] = nil
		JoeKeys.Release(f.Key)
	end
end

local function fly(
	id: string,
	key: Model,
	from: Vector3,
	dir: Vector3,
	speed: number,
	range: number
)
	endFlight(id)
	flights[id] =
		{ Key = key, From = from, Dir = dir, Speed = speed, Range = range, T0 = os.clock() }
	key:PivotTo(CFrame.lookAt(from, from + dir))
end

RunService.Heartbeat:Connect(function()
	for id, f in flights do
		local d = (os.clock() - f.T0) * f.Speed
		if d >= f.Range or not f.Key.Parent then
			endFlight(id)
		else
			local p = f.From + f.Dir * d
			f.Key:PivotTo(CFrame.lookAt(p, p + f.Dir) * CFrame.Angles(0, 0, d * 0.1))
		end
	end
end)

-- ───────────── stages ─────────────
type Handler = (model: Model, root: BasePart, run: Run?, ...any) -> ()
local handlers: { [string]: { [string]: Handler } } = {}

-- I HAVE THE KEYS! ----------------------------------------------------------
local arsenal: { [string]: Handler } = {}
handlers.i_have_the_keys = arsenal

-- slots relative to the caster: an arc overhead, then two rows at his sides
local function slot(i: number, n: number): Vector3
	local arc = math.ceil(n / 2)
	if i <= arc then
		local a = math.rad(8 + 164 * (i - 1) / math.max(arc - 1, 1))
		return V3(math.cos(a) * 11, 2 + math.sin(a) * 9, 3.5)
	end
	local j = i - arc - 1
	local side = if j % 2 == 0 then -1 else 1
	local column = math.floor(j / 2)
	return V3(
		side * (3.5 + column % 3 * 2.2),
		if column < 3 then 3 else 5.5,
		2 + math.floor(column / 3) * 2
	)
end

arsenal.Portals = function(model, root, _, count)
	local run = begin(model, "i_have_the_keys", 12)
	play(run, "Portals")
	local C = J.Arsenal
	local near = DebrisPool.ViewerFactor(root.Position, 40, 160, 0.4)
	local n = math.floor((tonumber(count) or C.CosmeticKeys) * near)
	n = math.max(0, math.min(n, MAX_COSMETIC - cosmeticAlive))
	local slots: { { any } } = {}
	local aim = root.CFrame.LookVector
	run.Data.Aim = aim
	run.Data.Slots = slots
	local base = CFrame.lookAt(root.Position, root.Position + V3(aim.X, 0, aim.Z))
	local function add(offset: Vector3, scale: number): { any }
		local pos = base:PointToWorldSpace(offset)
		local facing = base.Rotation
		local discs = {}
		for k, size in { 1.25, 1 } do
			local disc = part(
				run.Folder,
				V3(0.1 + k * 0.03, 0.2, 0.2),
				CFrame.new(pos)
					* facing
					* CFrame.new(0, 0, 0.4 - k * 0.04)
					* CFrame.Angles(0, math.pi / 2, 0),
				if k == 1 then DARKRED else BLACK,
				if k == 1 then Enum.Material.Neon else Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
			disc.Transparency = if k == 1 then 0.4 else 0.6 -- see-through: the key must show through from behind
			local d = size * scale * 1.5
			tween(disc, 0.35, { Size = V3(disc.Size.X, d, d) })
			table.insert(discs, disc)
		end
		local key = JoeKeys.Get(scale, run.Folder)
		local start = CFrame.new(pos) * facing * CFrame.Angles(math.rad(-90), 0, 0)
		key:PivotTo(start)
		table.insert(run.Keys, key)
		return { Key = key, Offset = offset, From = start, Discs = discs }
	end
	for i = 1, n do
		table.insert(slots, add(slot(i, n), 1.6))
	end
	cosmeticAlive += n
	table.insert(run.Cleanups, function()
		cosmeticAlive -= n
	end)
	run.Data.Huge = add(V3(0, 13, 4), 6)
	JoeKeys.Sound("KeyRattle", root.Position)
	JoeKeys.Sound("Shadow", root.Position)

	local t0 = os.clock()
	each(run, function(dt)
		local t = os.clock() - t0
		local frame =
			CFrame.lookAt(root.Position, root.Position + V3(run.Data.Aim.X, 0, run.Data.Aim.Z))
		local emerge = math.clamp(t / C.Portals, 0, 1)
		-- the portals melt away as the keys come through, so the keys stay in view
		local fade = math.clamp((t - 0.1) / 0.6, 0, 1)
		local function dissolve(s: { any })
			for _, disc in s.Discs do
				if disc.Parent then
					disc.Transparency = 0.45 + 0.55 * fade
				end
			end
		end
		local function place(s: { any }, phase: number, forward: number)
			local key: Model = s.Key
			if not key.Parent or s.Gone then
				return
			end
			local pos = frame:PointToWorldSpace(
				s.Offset + V3(0, math.sin(t * 3 + phase) * 0.15, 1.5 - 1.5 * emerge - forward)
			)
			local want = if run.Data.Commanded
				then CFrame.lookAt(pos, pos + run.Data.Aim)
				else CFrame.new(pos) * s.From.Rotation
			local current = key:GetPivot()
			key:PivotTo(
				CFrame.new(pos) * current.Rotation:Lerp(want.Rotation, 1 - math.exp(-dt * 12))
			)
		end
		for i, s in slots do
			place(s, i, 0)
			dissolve(s)
		end
		place(run.Data.Huge, 0, if run.Data.Final then 3 else 0)
		dissolve(run.Data.Huge)
	end)
end

-- The key-command build-up is 2.385 s long. The final key is released 3.2 s after Suspend (0.7 Command wait + 0.5 +
-- ten launches 0.14 apart + 0.6 hold), so it starts 0.815 s after Suspend and ends as that key is sent down. The
-- explosion part of the recording plays on Blast, when the key lands.
local KEY_COMMAND_DELAY = 0.815
arsenal.Suspend = function(_, root, run)
	if run then
		task.delay(KEY_COMMAND_DELAY, function()
			if root.Parent then
				JoeKeys.Sound("KeyCommand", root.Position)
			end
		end)
	end
end

arsenal.Command = function(_, root, run, direction)
	if run and typeof(direction) == "Vector3" then
		run.Data.Aim = direction
		run.Data.Commanded = true
		play(run, "Command")
		JoeKeys.Sound("Unlock", root.Position)
	end
end

arsenal.Launch = function(model, _, run, i, origin, direction, speed, range)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local name = model:GetFullName()
	fly(`{name}#{i}`, JoeKeys.Get(2.4, world), origin, direction, speed, range)
	JoeKeys.Sound("KeyLaunch", origin)
	if run and run.Data.Slots then
		run.Data.Aim = direction
		-- two cosmetic keys leave with every real one
		local sent = 0
		for _, s in run.Data.Slots do
			if sent < 2 and not s.Gone and s.Key.Parent then
				s.Gone = true
				sent += 1
				local key: Model = s.Key
				local at = table.find(run.Keys, key)
				if at then
					table.remove(run.Keys, at)
				end
				fly(
					`{name}#c{i}_{sent}`,
					key,
					key:GetPivot().Position,
					direction,
					speed,
					range * 0.6
				)
			end
		end
	end
end

arsenal.Hit = function(model, _, _, i, pos)
	endFlight(`{model:GetFullName()}#{i}`)
	if typeof(pos) == "Vector3" then
		burst(pos, 3, DARKRED, 0.25)
		DebrisPool.Dust(pos, 0.5, 4, RGB(60, 20, 24))
		JoeKeys.Sound("KeyImpact", pos)
		DebrisPool.ShakeAt(pos, 0.6, 50)
	end
end

arsenal.FinalHold = function(_, root, run)
	if run then
		run.Data.Final = true
		play(run, "Command")
		JoeKeys.Sound("Drone", root.Position, 2)
	end
end

arsenal.FinalLaunch = function(model, _, run, origin, direction, speed, range)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	if run and run.Data.Huge then
		run.Data.Huge.Gone = true
		run.Data.Huge.Key.Parent = nil
		play(run, "KeysLower")
	end
	fly(`{model:GetFullName()}#final`, JoeKeys.Get(7, world), origin, direction, speed, range)
	JoeKeys.Sound("KeyLaunch", origin, 1.6)
	JoeKeys.Sound("Heavy", origin)
end

arsenal.Blast = function(model, _, _, pos, _direction, radius)
	endFlight(`{model:GetFullName()}#final`)
	if typeof(pos) ~= "Vector3" then
		return
	end
	local r = tonumber(radius) or J.Arsenal.BlastRadius
	burst(pos, r, DARKRED, 0.6)
	burst(pos, r * 0.6, BLACK, 0.9, 0.2)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { world, model }
	params.RespectCanCollide = true
	local floor = Workspace:Raycast(pos + V3(0, 2, 0), V3(0, -30, 0), params)
	if floor then
		local group = DebrisPool.NewGroup(34)
		for i = 1, 10 do
			DebrisPool.Crack(group, {
				Origin = floor.Position,
				Angle = i / 10 * math.pi * 2 + math.random() * 0.4,
				Length = r * (0.7 + math.random() * 0.6),
				Speed = r * 4,
				Width = 0.4 + math.random() * 0.5,
				Life = 3,
			})
			local a = math.random() * math.pi * 2
			DebrisPool.Rock(group, {
				Start = floor.Position,
				Delta = V3(math.cos(a), 0, math.sin(a)) * r * math.random(),
				Peak = 3 + math.random() * 6,
				Dur = 0.7,
				Size = 0.6 + math.random(),
			})
		end
		DebrisPool.Disc(floor.Position, r * 0.6, 0.2, 3, RGB(34, 6, 10))
		DebrisPool.Dust(floor.Position, 2, 20, RGB(70, 26, 30))
	end
	JoeKeys.Sound("KeyBoom", pos)
	JoeKeys.Sound("Boom", pos, 0.4)
	DebrisPool.ShakeAt(pos, 5, 120)
	if not DebrisPool.ReducedFlashing() and DebrisPool.ViewerDistance(pos) < r * 3 then
		ImpactFrame.Hit(1.6)
	end
end

-- FALSE REALITY --------------------------------------------------------------
local reality: { [string]: Handler } = {}
handlers.false_reality = reality

local function distort(run: Run, seconds: number)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "JoeRealityCC"
	cc.Parent = Lighting
	tween(cc, 0.2, { Saturation = -0.8, Contrast = 0.15, TintColor = RGB(220, 205, 235) })
	local gui = overlay("JoeReality", 60)
	local bars = {}
	if not DebrisPool.ReducedFlashing() then
		for _ = 1, 5 do
			local f = sheet(gui, RGB(190, 20, 40), 0.85)
			table.insert(bars, f)
		end
	end
	local alive = true
	local function stop()
		if alive then
			alive = false
			cc:Destroy()
			gui:Destroy()
		end
	end
	table.insert(run.Cleanups, stop)
	task.delay(seconds, stop)
	local nextAt = 0
	each(run, function()
		if alive and os.clock() >= nextAt then
			nextAt = os.clock() + 0.12
			for _, f in bars do
				f.Visible = math.random() < 0.4
				f.Position = UDim2.fromScale(math.random() * 0.1 - 0.05, math.random())
				f.Size = UDim2.fromScale(1, 0.004 + math.random() * 0.012)
			end
		end
	end)
end

reality.Snap = function(model, root, _, target)
	local run = begin(model, "false_reality", 7)
	run.Data.Target = asModel(target)
	play(run, "Snap")
	JoeKeys.Sound("Snap", root.Position)
	if involved(run, run.Data.Target) then
		JoeKeys.Sound("Static")
		distort(run, J.Reality.Distort + J.Reality.Apparitions)
	end
end

-- a frozen dark copy of his body; it never carries the key glint the real one has
local function shadowOf(run: Run, root: BasePart, alpha: number): { { any } }
	local pieces = {}
	for _, d in run.Model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.9 and d ~= root and d.Archivable then
			local c = d:Clone()
			for _, child in c:GetChildren() do
				if not child:IsA("SpecialMesh") then
					child:Destroy()
				else
					child.TextureId = ""
				end
			end
			if c:IsA("MeshPart") then
				c.TextureID = ""
			end
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.CastShadow = false
			c.Color = BLACK
			c.Material = Enum.Material.SmoothPlastic
			c.Transparency = alpha
			c.Parent = run.Folder
			table.insert(pieces, { c, root.CFrame:ToObjectSpace(d.CFrame) })
			if #pieces >= 20 then
				break
			end
		end
	end
	return pieces
end

reality.Apparitions = function(_, root, run, target, count, duration)
	local victim = rootOf(asModel(target))
	if not run or not victim then
		return
	end
	local full = involved(run, asModel(target))
	local n = math.min(tonumber(count) or J.Reality.Clones, if full then 6 else 2)
	local total = tonumber(duration) or J.Reality.Apparitions
	local clones = {}
	for i = 1, n do
		table.insert(clones, {
			Angle = i / n * math.pi * 2 + 0.4,
			Pieces = shadowOf(run, root, if full then 0.4 else 0.65),
		})
	end
	JoeKeys.Sound("Shadow", victim.Position)
	local t0 = os.clock()
	each(run, function()
		local u = (os.clock() - t0) / total
		for _, clone in clones do
			local dir = V3(math.cos(clone.Angle), 0, math.sin(clone.Angle))
			-- they close in, then fold into the floor well before touching
			local sink = math.clamp((u - 0.7) / 0.3, 0, 1)
			local pos = victim.Position + dir * (11 - 6 * math.min(u / 0.7, 1)) - V3(0, sink * 5, 0)
			local cf = CFrame.lookAt(pos, V3(victim.Position.X, pos.Y, victim.Position.Z))
			for _, p in clone.Pieces do
				p[1].CFrame = cf * p[2]
				if u >= 1 then
					p[1].Transparency = 1
				end
			end
		end
	end)
end

reality.Appear = function(_, root, run, position)
	if not run or typeof(position) ~= "Vector3" then
		return
	end
	play(run, "TouchForehead")
	-- the tell of the real one: a bright key in his hand
	local key = JoeKeys.Get(1.2, run.Folder)
	table.insert(run.Keys, key)
	local light = Instance.new("PointLight")
	light.Color = RGB(255, 60, 60)
	light.Range = 12
	light.Brightness = 3
	local glint = part(
		run.Folder,
		V3(0.35, 0.35, 0.35),
		root.CFrame,
		RGB(255, 225, 150),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	light.Parent = glint
	each(run, function()
		local cf = root.CFrame * CFrame.new(1.4, 0.4, -1)
		key:PivotTo(cf * CFrame.Angles(math.rad(80), 0, os.clock() * 2))
		glint.CFrame = cf
	end)
	burst(position, 4, BLACK, 0.3, 0.3)
	JoeKeys.Sound("KeyRattle", position)
end

reality.Touch = function(model, _, run, position, target)
	if typeof(position) ~= "Vector3" then
		return
	end
	burst(position, 7, DARKRED, 0.4)
	burst(position, 4, BLACK, 0.5, 0.25)
	JoeKeys.Sound("Heavy", position)
	DebrisPool.ShakeAt(position, 2.5, 60)
	local hit = asModel(target)
	local mine = player.Character
	if hit and (mine == model or mine == hit) and not DebrisPool.ReducedFlashing() then
		ImpactFrame.Hit(1.2, hit)
	end
	if run then
		play(run, "TouchForehead")
	end
end

reality.Fail = function(_, root, run)
	if run then
		burst(root.Position, 4, BLACK, 0.4, 0.4)
		cleanup(run)
	end
end

-- THE FORBIDDEN DOOR ---------------------------------------------------------
local door: { [string]: Handler } = {}
handlers.forbidden_door = door

-- parts are stored relative to a moving group so the whole thing can rise, shake and sink
local function add(
	list: { { any } },
	run: Run,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	mat: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = part(run.Folder, size, offset + V3(0, -500, 0), color, mat, shape)
	table.insert(list, { p, offset })
	return p
end

door.Summon = function(model, _, _, cframe)
	if typeof(cframe) ~= "CFrame" then
		return
	end
	local D = J.Door
	local run =
		begin(model, "forbidden_door", D.Summon + D.Unlock + D.Pull + D.Locked + D.Recovery + 4)
	play(run, "DoorSummon")
	local frame: { { any } } = {}
	local locks: { { any } } = {}
	local leaves: { { any } } = {}
	local STONE, IRON, CHAIN = RGB(38, 32, 36), RGB(26, 24, 28), RGB(110, 108, 112)
	for _, x in { -8, 8 } do
		add(frame, run, V3(3, 20, 3.4), CFrame.new(x, 10, 0), STONE, Enum.Material.Slate)
		add(
			frame,
			run,
			V3(1.4, 5, 1.4),
			CFrame.new(x, 22, 0) * CFrame.Angles(0, math.pi / 4, 0),
			STONE,
			Enum.Material.Slate
		)
		add(frame, run, V3(0.2, 15, 0.2), CFrame.new(x, 10, -1.8), DARKRED, Enum.Material.Neon)
	end
	add(frame, run, V3(19, 3, 3.6), CFrame.new(0, 20.5, 0), STONE, Enum.Material.Slate)
	add(
		frame,
		run,
		V3(8, 8, 3),
		CFrame.new(0, 21, 0) * CFrame.Angles(0, 0, math.pi / 4),
		STONE,
		Enum.Material.Slate
	)
	add(
		frame,
		run,
		V3(2, 2, 0.3),
		CFrame.new(0, 22.5, -1.7),
		DARKRED,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	local void =
		add(frame, run, V3(13, 19, 0.2), CFrame.new(0, 9.5, 0.9), RGB(0, 0, 0), Enum.Material.Neon)
	for _, side in { -1, 1 } do
		local hinge = V3(side * 6.5, 0, 0)
		local function leaf(size: Vector3, offset: Vector3, color: Color3, mat: Enum.Material)
			local p = part(run.Folder, size, CFrame.new(0, -500, 0), color, mat)
			table.insert(leaves, { p, side, hinge, offset - hinge })
		end
		leaf(V3(6.45, 19, 1), V3(side * 3.25, 9.5, 0), IRON, Enum.Material.CorrodedMetal)
		for _, y in { 3, 9.5, 16 } do
			leaf(V3(6.4, 0.9, 1.4), V3(side * 3.25, y, 0), STONE, Enum.Material.Metal)
			for _, x in { 1, 5.4 } do
				leaf(V3(0.5, 0.5, 1.8), V3(side * x, y, 0), CHAIN, Enum.Material.Metal)
			end
		end
	end
	for _, tilt in { -1, 1 } do
		for i = -7, 7 do
			add(
				locks,
				run,
				if i % 2 == 0 then V3(1.2, 0.7, 0.25) else V3(1.2, 0.25, 0.7),
				CFrame.new(i * 0.95, 10 + i * 0.95 * tilt * 0.75, -1.3)
					* CFrame.Angles(0, 0, math.atan(0.75 * tilt)),
				CHAIN,
				Enum.Material.Metal
			)
		end
	end
	add(
		locks,
		run,
		V3(3.4, 3.2, 1.2),
		CFrame.new(0, 9.4, -1.8),
		RGB(130, 104, 52),
		Enum.Material.Metal
	)
	for _, x in { -1.1, 1.1 } do
		add(locks, run, V3(0.55, 2.2, 0.55), CFrame.new(x, 11.8, -1.8), CHAIN, Enum.Material.Metal)
	end
	add(locks, run, V3(2.75, 0.55, 0.55), CFrame.new(0, 12.9, -1.8), CHAIN, Enum.Material.Metal)
	add(
		locks,
		run,
		V3(0.5, 1.1, 0.2),
		CFrame.new(0, 9.2, -2.45),
		RGB(255, 20, 30),
		Enum.Material.Neon
	)

	run.Data.Locks = locks
	run.Data.Open = 0
	run.Data.OpenGoal = 0
	local t0 = os.clock()
	local rings: { Part } = {}
	for _ = 1, 3 do
		local r = part(
			run.Folder,
			V3(0.1, 1, 1),
			CFrame.new(0, -500, 0),
			DARKRED,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		r.Transparency = 1
		table.insert(rings, r)
	end
	each(run, function(dt)
		local t = os.clock() - t0
		local rise = math.clamp(t / D.Summon, 0, 1)
		local base = cframe * CFrame.new(0, -24 * (1 - rise), 0)
		if run.Data.Shaking and not DebrisPool.ReducedShake() then
			base *= CFrame.new(math.noise(t * 30, 1) * 0.5, 0, math.noise(t * 28, 5) * 0.5)
		end
		local goal: number = run.Data.OpenGoal
		run.Data.Open += (goal - run.Data.Open) * (1 - math.exp(-dt * 7))
		for _, list in { frame, run.Data.Locks :: { { any } } } do
			for _, p in list do
				p[1].CFrame = base * p[2]
			end
		end
		for _, p in leaves do
			-- hinged at the jambs, swinging away from him
			p[1].CFrame = base
				* CFrame.new(p[3])
				* CFrame.Angles(0, p[2] * run.Data.Open * math.rad(105), 0)
				* CFrame.new(p[4])
		end
		for i, r in rings do
			local u = (t * 0.9 + i / 3) % 1
			r.Transparency = if run.Data.Open > 0.5 then 0.35 + 0.6 * u else 1
			local d = 12 * (1 - u) + 0.5
			r.Size = V3(0.05, d, d)
			r.CFrame = base * CFrame.new(0, 9.5, 0.7 - i * 0.03) * CFrame.Angles(0, math.pi / 2, 0)
		end
		void.Transparency = 0
	end)
	JoeKeys.Sound("DoorRise", cframe.Position)
	DebrisPool.Dust(cframe.Position, 2.5, 24, RGB(60, 40, 46))
	DebrisPool.ShakeAt(cframe.Position, 3, 90)
end

local function showLocks(run: Run, shown: boolean)
	for _, p in run.Data.Locks or {} do
		tween(p[1], 0.25, { Transparency = if shown then 0 else 1 })
	end
end

door.Unlock = function(_, root, run)
	if not run or not run.Data.Locks then
		return
	end
	play(run, "DoorUnlock")
	local key = JoeKeys.Get(2.5, run.Folder)
	table.insert(run.Keys, key)
	local lock: Part = run.Data.Locks[#run.Data.Locks][1]
	local seat = lock.CFrame * CFrame.new(0, 0, -2.6) * CFrame.Angles(0, math.pi, 0)
	key:PivotTo(seat)
	JoeKeys.Sound("KeyFull", root.Position) -- the second key recording, whole
	task.delay(J.Door.Unlock * 0.6, function()
		if not run.Dead then
			key:PivotTo(seat * CFrame.Angles(0, 0, math.rad(90)))
			JoeKeys.Sound("Unlock", lock.Position)
			showLocks(run, false)
			key.Parent = nil
		end
	end)
end

local function inPull(centre: Vector3, root: BasePart, radius: number): Vector3?
	local off = centre - root.Position
	local flat = V3(off.X, 0, off.Z)
	if flat.Magnitude > radius or flat.Magnitude < 1 or math.abs(off.Y) > 10 then
		return nil
	end
	local skip: { Instance } = { world }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(skip, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	-- line of sight; other fighters (dummies) are not walls
	for _ = 1, 4 do
		params.FilterDescendantsInstances = skip
		local hit = Workspace:Raycast(centre, root.Position - centre, params)
		if not hit then
			break
		end
		local m = hit.Instance:FindFirstAncestorOfClass("Model")
		if not m or not m:FindFirstChildOfClass("Humanoid") then
			return nil
		end
		table.insert(skip, m)
	end
	if Workspace:Raycast(root.Position, flat.Unit * 1.8, params) then
		return nil
	end
	return flat.Unit
end

door.Open = function(model, _, run, radius, v0, v1, duration, centre)
	if not run or typeof(centre) ~= "Vector3" then
		return
	end
	run.Data.OpenGoal = 1
	JoeKeys.Sound("DoorSlam", centre)
	JoeKeys.Sound("Drone", centre, 2.5)
	DebrisPool.ShakeAt(centre, 2.5, 90)
	local r = tonumber(radius) or J.Door.PullRadius
	local total = tonumber(duration) or J.Door.Pull
	local floorY = centre.Y - 2.8
	local marks: { Part } = {}
	for i = 1, 40 do
		local a = i / 40 * math.pi * 2
		local pos = V3(centre.X + math.cos(a) * r, floorY, centre.Z + math.sin(a) * r)
		local p = part(
			run.Folder,
			V3(0.4, 0.15, r * 0.12),
			CFrame.lookAt(pos, V3(centre.X, floorY, centre.Z)) * CFrame.Angles(0, math.pi / 2, 0),
			RGB(200, 20, 40),
			Enum.Material.Neon
		)
		table.insert(marks, p)
	end
	local wisps: { Part } = {}
	for _ = 1, 16 do
		table.insert(
			wisps,
			part(
				run.Folder,
				V3(0.18, 0.18, 2.4),
				CFrame.new(0, -500, 0),
				RGB(80, 10, 30),
				Enum.Material.Neon
			)
		)
	end
	local t0 = os.clock()
	local active = true
	run.Data.StopPull = function()
		active = false
		for _, p in marks do
			p:Destroy()
		end
		for _, p in wisps do
			p:Destroy()
		end
	end
	each(run, function(dt)
		if not active then
			return
		end
		local t = os.clock() - t0
		if t >= total then
			run.Data.StopPull()
			return
		end
		for i, w in wisps do
			local u = (t * 0.8 + i / #wisps) % 1
			local a = i * 2.4
			local pos = V3(
				centre.X + math.cos(a) * r * (1 - u),
				floorY + 0.5 + u * 4,
				centre.Z + math.sin(a) * r * (1 - u)
			)
			w.CFrame = CFrame.lookAt(pos, centre)
			w.Transparency = 0.3 + 0.6 * (1 - u)
		end
		local mine = player.Character
		local root = rootOf(mine)
		if not mine or mine == model or not root or root.Anchored then
			return
		end
		local hum = mine:FindFirstChildOfClass("Humanoid")
		local state = mine:GetAttribute("State")
		if
			not hum
			or hum.Health <= 0
			or state == "Grabbed"
			or state == "Dead"
			or state == "Cinematic"
			or state == "Awakening"
		then
			return
		end
		local dir = inPull(centre, root, r)
		if dir then
			local a, b = tonumber(v0) or J.Door.PullSpeedStart, tonumber(v1) or J.Door.PullSpeedEnd
			-- plain extra displacement: walking and dashing still add on top and win
			root.CFrame += dir * (a + (b - a) * t / total) * math.min(dt, 1 / 20)
		end
	end)
end

door.Capture = function(_, _, run, victim)
	local vm = asModel(victim)
	local root = rootOf(vm)
	if not run or not vm or not root then
		return
	end
	burst(root.Position, 4, BLACK, 0.4, 0.2)
	JoeKeys.Sound("Shadow", root.Position)
	hide(run, vm)
	if vm == player.Character and not run.Data.Void then
		local gui = overlay("JoeDoorVoid", 70)
		tween(sheet(gui, BLACK, 1), 0.3, { BackgroundTransparency = 0.2 })
		run.Data.Void = gui
		table.insert(run.Cleanups, function()
			gui:Destroy()
		end)
	end
end

door.Close = function(_, _, run)
	if not run then
		return
	end
	if run.Data.StopPull then
		run.Data.StopPull()
	end
	run.Data.OpenGoal = 0
	run.Data.Shaking = true
	play(run, "DoorClose")
end

door.Lock = function(_, root, run)
	if not run then
		return
	end
	play(run, "DoorLock")
	showLocks(run, true)
	JoeKeys.Sound("DoorSlam", root.Position)
	JoeKeys.Sound("Lock", root.Position)
	task.delay(0.6, function()
		if not run.Dead then
			JoeKeys.Sound("DoorKnock", root.Position)
		end
	end)
	DebrisPool.ShakeAt(root.Position, 2, 70)
end

door.Release = function(_, _, run, _victims, position)
	if not run then
		return
	end
	unhide(run)
	if run.Data.Void then
		run.Data.Void:Destroy()
		run.Data.Void = nil
	end
	run.Data.Shaking = false
	run.Data.OpenGoal = 1
	showLocks(run, false)
	if typeof(position) == "Vector3" then
		burst(position, 10, DARKRED, 0.5)
		JoeKeys.Sound("Boom", position)
		DebrisPool.ShakeAt(position, 4, 100)
	end
end

door.Collapse = function(_, _, run)
	if not run then
		return
	end
	unhide(run)
	if run.Data.StopPull then
		run.Data.StopPull()
	end
	-- leave a sinking copy behind so End cannot cut the animation
	local husk = Instance.new("Folder")
	husk.Parent = world
	for _, p in run.Folder:GetChildren() do
		if p:IsA("BasePart") then
			p.Parent = husk
			tween(p, 0.8, { CFrame = p.CFrame - V3(0, 24, 0), Transparency = 1 })
		end
	end
	Debris:AddItem(husk, 0.9)
	cleanup(run)
end

-- THE 2011 CONFESSION --------------------------------------------------------
local confession: { [string]: Handler } = {}
handlers.the_confession = confession

local camRun: Run? = nil
local savedFov = 70

local function camRestore()
	if not camRun then
		return
	end
	camRun = nil
	pcall(RunService.UnbindFromRenderStep, RunService, CAM_NAME)
	pcall(function()
		local cam = Workspace.CurrentCamera
		if cam then
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			cam.CameraType = Enum.CameraType.Custom
			if hum then
				cam.CameraSubject = hum
			end
			cam.FieldOfView = savedFov
		end
	end)
	player:SetAttribute("CinematicCamera", false)
end

local function caption(gui: Instance, text: string, y: number, height: number): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromScale(0.5, y)
	l.Size = UDim2.fromScale(0.85, height)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Michroma
	l.Text = text
	l.TextScaled = true
	l.TextColor3 = RGB(235, 232, 228)
	l.TextStrokeTransparency = 0.4
	l.ZIndex = 5
	l.Visible = false
	l.Parent = gui
	return l
end

-- timeline on an 11 s base: { start, shot }
local CUTS: { { any } } = {
	{ 1.2, "Corridor" },
	{ 2.8, "Speed" },
	{ 3.7, "Unknown" },
	{ 4.6, "CaseOh" },
	{ 5.7, "Joe" },
	{ 6.8, "Door" },
	{ 8.5, "Jupiter" },
	{ 8.9, "CaseOh" },
	{ 9.3, "Joe" },
}

local function cinematic(run: Run, duration: number, variant: boolean)
	local cam = Workspace.CurrentCamera
	if not cam or camRun or player:GetAttribute("CinematicCamera") == true then
		return
	end
	local scene = ShipScene.Create({ CaseOhVariant = variant })
	local gui = overlay("JoeConfession", 800)
	table.insert(run.Cleanups, function()
		if camRun == run then
			camRestore()
		end
		gui:Destroy()
		scene:Destroy()
	end)
	local black = sheet(gui, Color3.new(0, 0, 0), 1)
	black.ZIndex = 2
	local bars = {}
	for _ = 1, 8 do
		local f = sheet(gui, RGB(200, 200, 210), 0.7)
		f.ZIndex = 3
		f.Visible = false
		table.insert(bars, f)
	end
	local line = caption(gui, '"You never had the keys."', 0.82, 0.05)
	local title = caption(gui, "YOU NEVER HAD THE KEYS.", 0.5, 0.08)

	camRun = run
	savedFov = cam.FieldOfView
	player:SetAttribute("CinematicCamera", true)
	local scale = duration / 11
	local t0 = os.clock()
	local shot = ""
	local shotAt = 0
	local locked, voiced = false, false
	JoeKeys.Sound("Drone", nil, 2)
	JoeKeys.Sound("Siren")
	RunService:BindToRenderStep(CAM_NAME, Enum.RenderPriority.Camera.Value + 3, function(dt)
		local ok, err = pcall(function()
			local elapsed = os.clock() - t0
			local t = elapsed / scale
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if elapsed > duration + 1 or not hum or hum.Health <= 0 then
				cleanup(run)
				return
			end
			scene:Step(dt)
			local name = ""
			for _, c in CUTS do
				if t >= c[1] then
					name = c[2]
				end
			end
			if name ~= shot then
				shot = name
				shotAt = t
				if name ~= "" then
					JoeKeys.Sound("Static", nil, 0.6)
				end
			end
			if name ~= "" then
				cam.CameraType = Enum.CameraType.Scriptable
				local cf, fov = scene:Shot(name)
				local push = math.min(t - shotAt, 2)
				if not DebrisPool.ReducedShake() then
					cf *= CFrame.Angles(
						math.noise(t * 3, 1) * 0.012,
						math.noise(t * 3, 9) * 0.012,
						0
					)
				end
				cam.CFrame = cf * CFrame.new(0, 0, -push * 0.7)
				cam.FieldOfView = fov
			end
			scene:Run((t - 6.8) / 1.4)
			if t >= 8 and not locked then
				locked = true
				scene:Lock()
			end
			-- darken, then glitch, then reveal; blackout at the end
			local alpha = 1
			if t < 1.2 then
				alpha = 1 - math.clamp(t / 0.9, 0, 1)
			elseif t < 1.8 then
				alpha = math.clamp((t - 1.2) / 0.6, 0, 1)
			elseif t >= 9.9 then
				alpha = 0
			end
			black.BackgroundTransparency = alpha
			local glitch = not DebrisPool.ReducedFlashing()
				and ((t > 0.7 and t < 1.6) or (t - shotAt < 0.12 and t < 9.9))
			for _, f in bars do
				f.Visible = glitch
				if glitch then
					f.Position = UDim2.fromScale(0, math.random())
					f.Size = UDim2.fromScale(1, 0.003 + math.random() * 0.015)
				end
			end
			line.Visible = t >= 9.3 and t < 9.9
			title.Visible = t >= 10
			if t >= 9.3 and not voiced then
				voiced = true
				JoeKeys.Sound("VoiceNeverHadTheKeys")
			end
		end)
		if not ok then
			warn("[JoeAwakened] confession: " .. tostring(err))
			cleanup(run)
		end
	end)
end

local function shroud(run: Run, root: BasePart, victim: BasePart, duration: number)
	local mid = (root.Position + victim.Position) / 2
	local dome = part(
		run.Folder,
		V3(1, 1, 1),
		CFrame.new(mid),
		BLACK,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	dome.Transparency = 0.45
	tween(dome, 0.8, { Size = V3(1, 1, 1) * 15 })
	for _ = 1, 8 do
		table.insert(run.Keys, JoeKeys.Get(1.5, run.Folder))
	end
	local t0 = os.clock()
	each(run, function()
		local t = os.clock() - t0
		for i, key in run.Keys do
			local a = i / #run.Keys * math.pi * 2 + t * 0.9
			local pos = mid
				+ V3(math.cos(a) * 8.5, math.sin(t * 2 + i) * 1.5 + 1, math.sin(a) * 8.5)
			key:PivotTo(CFrame.lookAt(pos, mid))
		end
		if t > duration then
			cleanup(run)
		end
	end)
end

confession.Windup = function(model, root)
	local run = begin(model, "the_confession", J.Confession.Cinematic + 5)
	play(run, "GrabKey")
	JoeKeys.Sound("KeyRattle", root.Position)
end

confession.Miss = function(_, root, run)
	if run then
		play(run, "GrabMiss")
		JoeKeys.Sound("KeyDrop", root.Position)
	end
end

confession.Begin = function(model, root, run, victim, duration, variant)
	local vm = asModel(victim)
	local vroot = rootOf(vm)
	if not vm or not vroot then
		return
	end
	local total = tonumber(duration) or J.Confession.Cinematic
	local r = run or begin(model, "the_confession", total + 5)
	r.Data.Victim = vm
	play(r, "ConfessionHold")
	JoeKeys.Sound("Lock", root.Position)
	-- safety: never longer than the hold itself
	task.delay(total + 1.5, cleanup, r)
	if involved(r, vm) then
		cinematic(r, total, variant == true)
	else
		shroud(r, root, vroot, total)
	end
end

confession.Return = function(_, root, run)
	if run then
		cleanup(run)
	end
	burst(root.Position, 6, DARKRED, 0.4)
	JoeKeys.Sound("Heavy", root.Position)
end

confession.Finish = function(_, _, _, victim)
	local vroot = rootOf(asModel(victim))
	if vroot then
		burst(vroot.Position, 9, BLACK, 0.8, 0.2)
		JoeKeys.Sound("DoorSlam", vroot.Position)
	end
end

-- ───────────── dispatch ─────────────
Fx.OnClientEvent:Connect(
	function(kind: unknown, model: unknown, id: unknown, stage: unknown, ...: any)
		if kind ~= "Ability" or type(id) ~= "string" or type(stage) ~= "string" then
			return
		end
		local set = handlers[id]
		local caster = asModel(model)
		if not set or not caster then
			return
		end
		local run = runs[caster]
		if run and run.Id ~= id then
			run = nil
		end
		if stage == "End" then
			if run then
				-- an interrupted door still gets to sink
				if id == "forbidden_door" then
					pcall(door.Collapse, caster, rootOf(caster) :: BasePart, run)
				end
				cleanup(run)
			end
			return
		end
		local handler = set[stage]
		local root = rootOf(caster)
		if not handler or not root then
			return
		end
		local ok, err = pcall(handler, caster, root, run, ...)
		if not ok then
			warn(`[JoeAwakened] {id}.{stage}: {err}`)
			local broken = runs[caster]
			if broken then
				cleanup(broken)
			end
		end
	end
)

-- respawn: anything holding the local screen, camera or hidden bodies is handed back
player.CharacterRemoving:Connect(function(char)
	for model, run in table.clone(runs) do
		if
			model == char
			or run.Data.Victim == char
			or run.Data.Target == char
			or run.Data.Void
			or camRun == run
		then
			cleanup(run)
		end
	end
end)
