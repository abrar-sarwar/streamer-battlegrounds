--!strict
-- Joe base presentation: Type In Chat, Hello, The Smile, The Keys, Paranoia cosmetics and his normal / awakened
-- appearance. Cosmetic only; stage contracts live in the headers of src/server/Abilities/joe. Everything is local,
-- bounded and removed on End, death, respawn, removal or a safety timeout. The appearance is driven purely by the
-- model attributes StreamerId / Awakened, so every awakening path works.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local DebrisPool = require(script.Parent.Lib.DebrisPool)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("joe")
local JoeKeys = require(script.Parent.Lib.JoeKeys)
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer

local BLACK = Color3.fromRGB(8, 4, 8)
local DARK_RED = Color3.fromRGB(110, 6, 14)
local SAFETY = 8 -- seconds before any cast is force-cleaned
local MAX_TRANSIENT = 60
local MAX_FLYING = 30
local ORBIT_KEYS = 8
local CULL = 130 -- studs from the camera

local folder = Instance.new("Folder")
folder.Name = "JoeBaseFx"
folder.Parent = Workspace

-- ───────────── small helpers ─────────────
local transient = 0

local function part(size: Vector3, color: Color3, transparency: number, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = size
	p.Transparency = transparency
	p.Parent = parent or folder
	return p
end

local function weld(base: BasePart, p: Part, offset: CFrame)
	p.Anchored = false
	p.CFrame = base.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = p
	w.Parent = p
end

-- A part that tweens to `goal` and removes itself; silently dropped over the cap.
local function burst(p: Part, seconds: number, goal: { [string]: any })
	if transient >= MAX_TRANSIENT then
		p:Destroy()
		return
	end
	transient += 1
	TweenService:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad), goal):Play()
	task.delay(seconds, function()
		transient -= 1
		p:Destroy()
	end)
end

local function disc(
	pos: Vector3,
	from: number,
	to: number,
	color: Color3,
	seconds: number,
	t: number
)
	local p = part(Vector3.new(0.12, from, from), color, t)
	p.Shape = Enum.PartType.Cylinder
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	burst(p, seconds, { Size = Vector3.new(0.12, to, to), Transparency = 1 })
end

local function sphere(pos: Vector3, from: number, to: number, color: Color3, seconds: number)
	local p = part(Vector3.one * from, color, 0.35)
	p.Shape = Enum.PartType.Ball
	p.Position = pos
	burst(p, seconds, { Size = Vector3.one * to, Transparency = 1 })
end

local function rootOf(model: Model): BasePart?
	local r = model:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

local function headOf(model: Model): BasePart?
	local h = model:FindFirstChild("Head")
	return if h and h:IsA("BasePart") then h else nil
end

local function asModel(v: unknown): Model?
	return if typeof(v) == "Instance" and v:IsA("Model") then v else nil
end

local function dead(model: Model): boolean
	local hum = model:FindFirstChildOfClass("Humanoid")
	return not model:IsDescendantOf(Workspace)
		or model:GetAttribute("Alive") == false
		or (hum ~= nil and hum.Health <= 0)
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

local function floorAt(model: Model, pos: Vector3): Vector3
	rayParams.FilterDescendantsInstances = { model, folder }
	local hit = Workspace:Raycast(pos, Vector3.new(0, -14, 0), rayParams)
	return if hit then hit.Position else pos - Vector3.new(0, 3, 0)
end

local function near(pos: Vector3, radius: number): boolean
	local c = player.Character
	local r = c and rootOf(c)
	return r ~= nil and (r.Position - pos).Magnitude <= radius
end

local function impactFrame(strength: number, focus: Instance?, pos: Vector3)
	DebrisPool.ShakeAt(pos, strength * 2, 60)
	if near(pos, 40) and not DebrisPool.ReducedFlashing() and not DebrisPool.ReducedShake() then
		ImpactFrame.Hit(strength, focus)
	end
end

-- ───────────── animation (tolerates missing clips) ─────────────
local trackCache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

local function play(model: Model, name: string): AnimationTrack?
	local ok, track = pcall(function(): AnimationTrack?
		local clip = Clips.ForStreamer("joe", name)
		local def = Clips.Defs[clip]
		local hum = model:FindFirstChildOfClass("Humanoid")
		if not def or not hum then
			return nil
		end
		local per = trackCache[model]
		if not per then
			per = {}
			trackCache[model] = per
		end
		local t = per[clip]
		if not t then
			local id = Clips.GetId(clip)
			local animator = hum:FindFirstChildOfClass("Animator")
			if not id or not animator then
				return nil
			end
			local anim = Instance.new("Animation")
			anim.AnimationId = id
			t = animator:LoadAnimation(anim)
			t.Priority = def.Priority or Enum.AnimationPriority.Action
			t.Looped = def.Looped == true
			per[clip] = t
		end
		t:Play(0.08)
		return t
	end)
	return if ok then track else nil
end

-- ───────────── cast sessions ─────────────
type Run = {
	Model: Model,
	Ability: string,
	Tracks: { AnimationTrack },
	Extras: { Instance },
	Keys: { [number]: Model }, -- summoned keys still hovering
	Conns: { RBXScriptConnection },
	Hidden: { [Instance]: any },
	Aim: Vector3?,
	Pool: Part?,
	Muffled: boolean,
	Risen: boolean,
}
local runs: { [Model]: Run } = {}
local hiddenModels: { [Model]: boolean } = {}

local muffles = 0
local savedReverb = SoundService.AmbientReverb

local function muffle(run: Run, on: boolean)
	if run.Muffled == on then
		return
	end
	run.Muffled = on
	if on then
		if muffles == 0 then
			savedReverb = SoundService.AmbientReverb
			SoundService.AmbientReverb = Enum.ReverbType.UnderWater
		end
		muffles += 1
	else
		muffles -= 1
		if muffles == 0 then
			SoundService.AmbientReverb = savedReverb
		end
	end
end

local function hide(run: Run)
	hiddenModels[run.Model] = true
	for _, d in run.Model:GetDescendants() do
		if run.Hidden[d] ~= nil then
			continue
		end
		if d:IsA("BasePart") or d:IsA("Decal") then
			run.Hidden[d] = (d :: any).Transparency;
			(d :: any).Transparency = 1
		elseif d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Highlight") then
			run.Hidden[d] = (d :: any).Enabled;
			(d :: any).Enabled = false
		end
	end
end

local function show(run: Run)
	hiddenModels[run.Model] = nil
	for inst, was in run.Hidden do
		if type(was) == "number" then
			(inst :: any).Transparency = was
		else
			(inst :: any).Enabled = was
		end
	end
	table.clear(run.Hidden)
end

local function releaseHeld(run: Run)
	for _, k in run.Keys do
		JoeKeys.Release(k)
	end
	table.clear(run.Keys)
end

local function cleanup(model: Model)
	local run = runs[model]
	if not run then
		return
	end
	runs[model] = nil
	show(run)
	muffle(run, false)
	releaseHeld(run)
	for _, t in run.Tracks do
		pcall(function()
			t:Stop(0.15)
		end)
	end
	for _, c in run.Conns do
		c:Disconnect()
	end
	for _, e in run.Extras do
		e:Destroy()
	end
end

local function begin(model: Model, ability: string): Run
	cleanup(model)
	local run: Run = {
		Model = model,
		Ability = ability,
		Tracks = {},
		Extras = {},
		Keys = {},
		Conns = {},
		Hidden = {},
		Aim = nil,
		Pool = nil,
		Muffled = false,
		Risen = false,
	}
	runs[model] = run
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		table.insert(
			run.Conns,
			hum.Died:Connect(function()
				cleanup(model)
			end)
		)
	end
	table.insert(
		run.Conns,
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(Workspace) then
				cleanup(model)
			end
		end)
	)
	task.delay(SAFETY, function()
		if runs[model] == run then
			cleanup(model)
		end
	end)
	return run
end

local function clip(run: Run, name: string)
	local t = play(run.Model, name)
	if t then
		table.insert(run.Tracks, t)
	end
end

-- ───────────── flying keys (outlive their cast: the server projectiles do too) ─────────────
type Flying = {
	Owner: Model,
	Index: number,
	Key: Model,
	Origin: Vector3,
	Dir: Vector3,
	Speed: number,
	Range: number,
	T0: number,
}
local flying: { Flying } = {}

local function dropFlying(i: number)
	JoeKeys.Release(flying[i].Key)
	table.remove(flying, i)
end

local function clearFlying(model: Model)
	for i = #flying, 1, -1 do
		if flying[i].Owner == model then
			dropFlying(i)
		end
	end
end

-- ───────────── stages ─────────────
type Stage = (run: Run, root: BasePart, ...any) -> ()
local abilities: { [string]: { [string]: Stage } } = {}

local function chatBubble(run: Run)
	local head = headOf(run.Model)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if not head or not gui then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "JoeChatBubble"
	board.Adornee = head
	board.Size = UDim2.fromOffset(170, 42)
	board.StudsOffset = Vector3.new(0, 3, 0)
	board.MaxDistance = 100
	board.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(245, 245, 245)
	label.TextColor3 = BLACK
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 17
	label.Text = "TYPE IN CHAT!"
	label.Parent = board
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = label
	board.Parent = gui
	table.insert(run.Extras, board)
	task.delay(1.4, function()
		board:Destroy()
	end)
end

abilities.type_in_chat = {
	Windup = function(run)
		clip(run, "ChatPoint")
		chatBubble(run)
		JoeKeys.Sound("VoiceTypeInChat")
	end,
	Punch = function(run, root, i)
		local n = if type(i) == "number" then i else 1
		clip(run, `ChatPunch{n}`)
		local side = if n % 2 == 0 then -0.8 else 0.8
		local at = root.CFrame:PointToWorldSpace(Vector3.new(side, 0.6, -3.2))
		sphere(
			at,
			0.5,
			if DebrisPool.ReducedFlashing() then 1.4 else 2.4,
			Color3.fromRGB(235, 225, 215),
			0.14
		)
		JoeKeys.Sound("Punch", at)
	end,
	Pause = function(run)
		clip(run, "ChatPullback")
	end,
	Final = function(run, root, victim, position)
		clip(run, "ChatFinal")
		local at = if typeof(position) == "Vector3" then position else root.Position
		sphere(at, 1, 9, BLACK, 0.35)
		disc(floorAt(run.Model, at), 2, 14, DARK_RED, 0.4, 0.3)
		JoeKeys.Sound("Heavy", at)
		local vm = asModel(victim)
		if vm then
			impactFrame(1.2, vm, at)
		end
	end,
	Calm = function(run)
		clip(run, "Calm")
	end,
}

local function pool(run: Run, pos: Vector3)
	local at = floorAt(run.Model, pos) + Vector3.new(0, 0.08, 0)
	local p = run.Pool
	if not p then
		p = part(Vector3.new(0.1, 1, 1), BLACK, 0.1)
		p.Shape = Enum.PartType.Cylinder
		run.Pool = p
		table.insert(run.Extras, p)
	end
	local shadow = p :: Part
	shadow.Size = Vector3.new(0.1, 1, 1)
	shadow.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	TweenService:Create(shadow, TweenInfo.new(0.25), { Size = Vector3.new(0.1, 7, 7) }):Play()
	JoeKeys.Sound("Shadow", at)
end

local function rise(run: Run)
	show(run)
	muffle(run, false)
	local p = run.Pool
	if p then
		TweenService
			:Create(p, TweenInfo.new(0.5), { Size = Vector3.new(0.1, 0.5, 0.5), Transparency = 1 })
			:Play()
	end
end

abilities.hello = {
	Confusion = function(run)
		clip(run, "HelloTilt")
		JoeKeys.Sound("VoiceHello")
	end,
	Sink = function(run, root)
		clip(run, "ShadowSink")
		pool(run, root.Position)
		-- muffled ambience only for those close enough to feel it
		if player.Character == run.Model or near(root.Position, 45) then
			muffle(run, true)
		end
		task.delay(0.25, function()
			if runs[run.Model] == run and not run.Risen then
				hide(run)
			end
		end)
	end,
	Appear = function(run, _root, position)
		run.Risen = true
		if typeof(position) ~= "Vector3" then
			return
		end
		pool(run, position)
		rise(run)
		clip(run, "ShadowRise")
		JoeKeys.Sound("KeyRattle", position)
	end,
	Strike = function(run, _root, victim, position)
		clip(run, "HelloStrike")
		if typeof(position) == "Vector3" then
			sphere(position, 1, 6, BLACK, 0.25)
			JoeKeys.Sound("Punch", position)
			local vm = asModel(victim)
			if vm then
				impactFrame(0.7, vm, position)
			end
		end
	end,
	Fail = function(run, _root, position)
		run.Risen = true
		if typeof(position) == "Vector3" then
			pool(run, position)
		end
		rise(run)
	end,
}

local function smileFace(run: Run)
	local head = headOf(run.Model)
	if not head then
		return
	end
	for i = -3, 3 do
		local tooth =
			part(Vector3.new(0.14, 0.12, 0.06), Color3.fromRGB(240, 236, 224), 0, run.Model)
		weld(head, tooth, CFrame.new(i * 0.12, -0.3 + (i * i) * 0.022, -head.Size.Z / 2 - 0.04))
		table.insert(run.Extras, tooth)
	end
end

abilities.the_smile = {
	Stance = function(run, root)
		clip(run, "SmileStance")
		smileFace(run)
		if near(root.Position, 28) then
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "JoeSmileDim"
			cc.Parent = Lighting
			TweenService:Create(cc, TweenInfo.new(0.4), { Brightness = -0.09, Contrast = 0.08 })
				:Play()
			table.insert(run.Extras, cc)
		end
	end,
	Trigger = function(run, root, attacker)
		clip(run, "SmileTrigger")
		local am = asModel(attacker)
		local ar = am and rootOf(am)
		local toward = if ar then ar.Position else root.Position + root.CFrame.LookVector * 5
		local mid = root.Position:Lerp(toward, 0.35)
		-- the shadow rises to intercept the hit
		for i = -2, 2 do
			local look = CFrame.lookAt(mid, Vector3.new(toward.X, mid.Y, toward.Z))
			local p = part(Vector3.new(0.7, 0.5, 0.3), BLACK, 0.1)
			p.CFrame = look * CFrame.new(i * 0.75, -2.6, 0) * CFrame.Angles(0, 0, i * 0.12)
			burst(p, 0.65, {
				Size = Vector3.new(0.5, 7 - math.abs(i), 0.2),
				Transparency = 1,
				CFrame = p.CFrame * CFrame.new(0, 2.6, 0),
			})
		end
		JoeKeys.Sound("Shadow", mid)
	end,
	Punch = function(run, root, victim, position)
		clip(run, "SmilePunch")
		local at = if typeof(position) == "Vector3" then position else root.Position
		sphere(at, 2, 14, DARK_RED, 0.4)
		disc(floorAt(run.Model, at), 3, 24, DARK_RED, 0.5, 0.2)
		JoeKeys.Sound("Boom", at)
		impactFrame(1.5, asModel(victim), at)
	end,
}

abilities.the_keys = {
	Summon = function(run, root, count)
		clip(run, "KeysSummon")
		releaseHeld(run)
		local n = math.clamp(if type(count) == "number" then count else 5, 1, 6)
		for i = 1, n do
			local key = JoeKeys.Get(if i == n then 2 else 1.1, folder)
			key:PivotTo(root.CFrame)
			run.Keys[i] = key
		end
		JoeKeys.Sound("KeyRattle", root.Position)
	end,
	Orient = function(run, _root, direction)
		clip(run, "KeysCommand")
		if typeof(direction) == "Vector3" and direction.Magnitude > 0 then
			run.Aim = direction.Unit
		end
	end,
	Launch = function(run, _root, i, origin, direction, speed, range)
		if
			type(i) ~= "number"
			or typeof(origin) ~= "Vector3"
			or typeof(direction) ~= "Vector3"
			or direction.Magnitude == 0
			or type(speed) ~= "number"
			or type(range) ~= "number"
		then
			return
		end
		local key = run.Keys[i] or JoeKeys.Get(1.1, folder)
		run.Keys[i] = nil
		if #flying >= MAX_FLYING then
			dropFlying(1)
		end
		local dir = direction.Unit
		key:PivotTo(CFrame.lookAt(origin, origin + dir))
		table.insert(flying, {
			Owner = run.Model,
			Index = i,
			Key = key,
			Origin = origin,
			Dir = dir,
			Speed = speed,
			Range = range,
			T0 = os.clock(),
		})
		JoeKeys.Sound("KeyLaunch", origin)
		if next(run.Keys) == nil then
			clip(run, "KeysLower")
		end
	end,
}

local function onKeyHit(model: Model, i: unknown, position: unknown)
	for n = #flying, 1, -1 do
		if flying[n].Owner == model and flying[n].Index == i then
			dropFlying(n)
		end
	end
	if typeof(position) == "Vector3" then
		sphere(position, 0.6, 4, DARK_RED, 0.22)
		JoeKeys.Sound("KeyImpact", position)
		DebrisPool.ShakeAt(position, 0.8, 35)
	end
end

local function onAbility(model: Model, id: string, stage: string, ...: any)
	local stages = abilities[id]
	if not stages then
		return
	end
	if stage == "End" then
		local run = runs[model]
		if run and run.Ability == id then
			cleanup(model)
		end
		return
	end
	if id == "the_keys" and stage == "Hit" then
		local i, position = ...
		onKeyHit(model, i, position)
		return
	end
	local handler = stages[stage]
	local root = rootOf(model)
	if not handler or not root or dead(model) then
		return
	end
	local run = runs[model]
	if not run or run.Ability ~= id then
		run = begin(model, id)
	end
	local ok, err = pcall(handler, run :: Run, root, ...)
	if not ok then
		warn("[JoeBase] " .. tostring(err))
		cleanup(model)
	end
end

-- ───────────── Paranoia (affected player only) ─────────────
local paranoiaToken = 0
local paranoiaStage = 0
local figures: { Instance } = {}

local function clearFigures()
	for _, f in figures do
		f:Destroy()
	end
	table.clear(figures)
end

local function figure()
	local c = player.Character
	local root = c and rootOf(c)
	local cam = Workspace.CurrentCamera
	if not root or not cam then
		return
	end
	clearFigures()
	local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis
	local side = if math.random() < 0.5 then -1 else 1
	local dir = CFrame.Angles(0, side * math.rad(math.random(30, 60)), 0):VectorToWorldSpace(look)
	local base = root.Position + dir * math.random(14, 22)
	for _, d in
		{
			{ Vector3.new(1.8, 3.8, 0.5), 0 },
			{ Vector3.new(1.2, 1.2, 0.5), 2.6 },
		}
	do
		local p = part(d[1] :: Vector3, BLACK, 0.55)
		p.CFrame = CFrame.lookAt(base, Vector3.new(root.Position.X, base.Y, root.Position.Z))
			* CFrame.new(0, d[2] :: number, 0)
		TweenService
			:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 1,
			})
			:Play()
		table.insert(figures, p)
		task.delay(0.95, function()
			p:Destroy()
		end)
	end
end

local function paranoia(joe: Model?, stage: number)
	if stage == paranoiaStage then
		return
	end
	paranoiaStage = stage
	paranoiaToken += 1
	clearFigures()
	if stage <= 0 or not joe then
		return
	end
	local token = paranoiaToken
	task.spawn(function()
		local t0 = os.clock()
		while token == paranoiaToken and os.clock() - t0 < 60 and not dead(joe) do
			local c = player.Character
			if not c or dead(c) then
				break
			end
			JoeKeys.Sound("KeyRattle", nil, if paranoiaStage >= 3 then 0.8 else 0.5)
			if paranoiaStage >= 2 then
				figure()
			end
			task.wait(2.5 + math.random() * 2)
		end
		if token == paranoiaToken then
			paranoiaStage = 0
			clearFigures()
		end
	end)
end

-- ───────────── appearance (attribute driven) ─────────────
type Look = {
	Awakened: boolean,
	Extras: { Instance },
	Orbit: { Model },
	Shadow: Part?,
	HipKey: Model?,
	Flicker: Model?,
	NextFlicker: number,
}
local looks: { [Model]: Look } = {}

local function releaseLook(look: Look)
	for _, k in look.Orbit do
		JoeKeys.Release(k)
	end
	table.clear(look.Orbit)
	JoeKeys.Release(look.HipKey)
	JoeKeys.Release(look.Flicker)
	look.HipKey = nil
	look.Flicker = nil
end

local function removeLook(model: Model)
	local look = looks[model]
	if not look then
		return
	end
	looks[model] = nil
	releaseLook(look)
	for _, e in look.Extras do
		e:Destroy()
	end
end

local function addLook(model: Model, awakened: boolean)
	local head, root = headOf(model), rootOf(model)
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	if not head or not root or not torso or not torso:IsA("BasePart") then
		return
	end
	local look: Look = {
		Awakened = awakened,
		Extras = {},
		Orbit = {},
		Shadow = nil,
		HipKey = nil,
		Flicker = nil,
		NextFlicker = os.clock() + math.random(8, 20),
	}
	looks[model] = look
	local function add(inst: Instance)
		table.insert(look.Extras, inst)
	end
	-- casual look: a plain lowered hood
	local hood =
		part(Vector3.new(torso.Size.X * 0.7, 0.55, 0.55), Color3.fromRGB(44, 46, 54), 0, model)
	hood.Material = Enum.Material.Fabric
	weld(torso, hood, CFrame.new(0, torso.Size.Y / 2 - 0.1, torso.Size.Z / 2 + 0.15))
	add(hood)
	if not awakened then
		return
	end
	for _, x in { -0.22, 0.22 } do
		local eye = part(Vector3.new(0.3, 0.2, 0.06), Color3.new(0, 0, 0), 0, model)
		weld(head, eye, CFrame.new(x, 0.14, -head.Size.Z / 2 - 0.03))
		add(eye)
	end
	local aura = Instance.new("ParticleEmitter")
	aura.Name = "JoeAura"
	aura.Color = ColorSequence.new(BLACK, DARK_RED)
	aura.LightEmission = 0
	aura.Rate = 14
	aura.Lifetime = NumberRange.new(0.6, 1)
	aura.Speed = NumberRange.new(1, 2.5)
	aura.Size = NumberSequence.new(1.1, 0)
	aura.Transparency = NumberSequence.new(0.55, 1)
	aura.Parent = torso
	add(aura)
	local shadow = part(Vector3.new(0.08, 8, 8), BLACK, 0.35)
	shadow.Shape = Enum.PartType.Cylinder
	look.Shadow = shadow
	add(shadow)
end

local function wantsLook(model: Model): boolean
	return model:GetAttribute("StreamerId") == "joe" and not dead(model)
end

local function consider(model: Instance)
	if not model:IsA("Model") or not wantsLook(model) then
		return
	end
	local awakened = model:GetAttribute("Awakened") == true
	local look = looks[model]
	if look and look.Awakened == awakened then
		return
	end
	removeLook(model)
	addLook(model, awakened)
end

-- Fighters are player characters, or models directly in Workspace / one folder down (dummies).
local function scan()
	for model in looks do
		if not wantsLook(model) then
			removeLook(model)
		end
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			consider(p.Character)
		end
	end
	for _, child in Workspace:GetChildren() do
		if child:IsA("Folder") then
			for _, m in child:GetChildren() do
				consider(m)
			end
		else
			consider(child)
		end
	end
end

task.spawn(function()
	while true do
		local ok, err = pcall(scan)
		if not ok then
			warn("[JoeBase] " .. tostring(err))
		end
		task.wait(0.25)
	end
end)

local function stepLook(model: Model, look: Look, now: number)
	local root = rootOf(model)
	if not root or not wantsLook(model) then
		removeLook(model)
		return
	end
	local hidden = hiddenModels[model] == true
	local visible = not hidden and DebrisPool.ViewerDistance(root.Position) <= CULL
	if look.Shadow then
		look.Shadow.Transparency = if visible then 0.35 else 1
	end
	if not visible then
		releaseLook(look)
		return
	end
	if look.Awakened then
		for i = 1, ORBIT_KEYS do
			local key = look.Orbit[i]
			if not key then
				key = JoeKeys.Get(0.8, folder)
				look.Orbit[i] = key
			end
			local a = now * 1.3 + i * math.pi * 2 / ORBIT_KEYS
			local pos = root.Position
				+ Vector3.new(math.cos(a) * 4, 0.6 + math.sin(now * 2 + i) * 0.7, math.sin(a) * 4)
			key:PivotTo(CFrame.new(pos) * CFrame.Angles(math.rad(90), now * 2 + i, 0))
		end
		local shadow = look.Shadow
		if shadow then
			shadow.Size =
				Vector3.new(0.08, 8 + math.sin(now * 2.3) * 1.8, 8 + math.cos(now * 3.1) * 2.4)
			shadow.CFrame = CFrame.new(floorAt(model, root.Position) + Vector3.new(0, 0.06, 0))
				* CFrame.Angles(0, math.sin(now * 0.7) * 2, 0)
				* CFrame.Angles(0, 0, math.rad(90))
		end
		return
	end
	local hip = look.HipKey
	if not hip then
		hip = JoeKeys.Get(0.4, folder)
		look.HipKey = hip
	end
	(hip :: Model):PivotTo(
		root.CFrame * CFrame.new(1.15, -1, 0) * CFrame.Angles(math.rad(-90), 0, 0)
	)
	if now >= look.NextFlicker then
		look.NextFlicker = now + math.random(12, 28)
		if DebrisPool.ReducedFlashing() then
			return
		end
		local key = JoeKeys.Get(0.9, folder)
		look.Flicker = key
		key:PivotTo(root.CFrame * CFrame.new(1.8, 1.6, -0.8) * CFrame.Angles(0, 0, math.rad(30)))
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum and hum.MoveDirection.Magnitude == 0 and model:GetAttribute("State") == "Idle" then
			play(model, "KeyExamine")
		end
		task.delay(0.35, function()
			if look.Flicker == key then
				look.Flicker = nil
				JoeKeys.Release(key)
			end
		end)
	end
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for model, look in looks do
		stepLook(model, look, now)
	end
	for _, run in runs do
		local root = rootOf(run.Model)
		if not root then
			continue
		end
		local n = 5
		for i, key in run.Keys do
			local x = (i - (n + 1) / 2) * 1.8
			local pos = root.CFrame:PointToWorldSpace(
				Vector3.new(x, 2.6 - math.abs(x) * 0.2 + math.sin(now * 3 + i) * 0.25, 0.6)
			)
			local aim = run.Aim
			if aim then
				key:PivotTo(CFrame.lookAt(pos, pos + aim) * CFrame.Angles(0, 0, now * 5 + i))
			else
				key:PivotTo(
					CFrame.new(pos) * CFrame.Angles(now * (1 + i * 0.3), now * 2 + i, now * 1.5)
				)
			end
		end
	end
	for i = #flying, 1, -1 do
		local f = flying[i]
		local travelled = (now - f.T0) * f.Speed
		if travelled >= f.Range or now - f.T0 > 3 then
			dropFlying(i)
		else
			local pos = f.Origin + f.Dir * travelled
			f.Key:PivotTo(CFrame.lookAt(pos, pos + f.Dir) * CFrame.Angles(0, 0, now * 14))
		end
	end
end)

-- ───────────── events ─────────────
Fx.OnClientEvent:Connect(function(kind: unknown, model: unknown, ...: any)
	local m = asModel(model)
	if not m then
		return
	end
	if kind == "Paranoia" then
		local stage = ...
		if type(stage) == "number" then
			paranoia(m, stage)
		end
	elseif kind == "Ability" and m:GetAttribute("StreamerId") == "joe" then
		local id, stage = ...
		if type(id) == "string" and type(stage) == "string" then
			onAbility(m, id, stage, select(3, ...))
		end
	end
end)

player.CharacterRemoving:Connect(function(char)
	cleanup(char)
	clearFlying(char)
	removeLook(char)
	paranoia(nil, 0)
end)
Players.PlayerRemoving:Connect(function(p)
	local char = p.Character
	if char then
		cleanup(char)
		clearFlying(char)
		removeLook(char)
	end
end)
