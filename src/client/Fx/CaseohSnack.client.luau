--!strict
-- MIDNIGHT SNACK client presentation (CaseOh awakened slot 4). Cosmetic only; the server owns the grab, the damage,
-- the victim's position and state. Event contract (src/server/Abilities/caseoh/MidnightSnack.luau):
--   Windup | Lunge | Miss | Grab(victim) | Lift | Eat(victim) | Swallow(victim) | Spit(victim) | Finish(victim) | End
-- Local-only effects, all restored on End, death, respawn, destruction or after Config.CaseOh.Snack.SafetyRestore s:
--   * a dedicated camera sequence ONLY for the attacker and the victim (CinematicCamera attribute while Scriptable;
--     CameraType Custom, Subject Humanoid and FOV are restored on every exit path)
--   * the swallowed victim is made invisible and non-colliding on this client only (saved values restored exactly)
--   * a cartoon mouth and belly bulge built from local neutral parts welded to the caster
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Config = require(Shared.Combat.Config)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
ImpactFrame = ImpactFrame.For("caseoh")
local DebrisPool = require(script.Parent.Lib.DebrisPool)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local ID = "midnight_snack"
local player = Players.LocalPlayer
local C = Config.CaseOh.Snack
local CAM_NAME = "CaseohSnackCamera"

type Saved = { Transparency: number, CanCollide: boolean? }
type Run = {
	Model: Model,
	Victim: Model?,
	Tracks: { AnimationTrack },
	Gen: number,
	Hidden: { [Instance]: Saved },
	HiddenGuis: { [BillboardGui]: boolean },
	Extras: { Instance },
	Mouth: BasePart?,
	Belly: BasePart?,
	Conns: { RBXScriptConnection },
	Shot: number,
	CamStart: number,
}
local runs: { [Model]: Run } = {}
local trackCache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

-- ───────────── animation (tolerates missing clips) ─────────────
local function getTrack(model: Model, name: string): AnimationTrack?
	local clip = Clips.ForStreamer("caseoh", name)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local def = Clips.Defs[clip]
	if not hum or not def then
		return nil
	end
	local per = trackCache[model]
	if not per then
		per = {}
		trackCache[model] = per
	end
	local cached = per[clip]
	if cached then
		return cached
	end
	local animId = Clips.GetId(clip)
	if not animId then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = animId
	local track = animator:LoadAnimation(anim)
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	per[clip] = track
	return track
end

local function stopTracks(run: Run)
	for _, t in run.Tracks do
		pcall(function()
			t:Stop(0.15)
		end)
	end
	table.clear(run.Tracks)
end

local function playChain(run: Run, first: string, loop: string?)
	stopTracks(run)
	run.Gen += 1
	local gen = run.Gen
	local t = getTrack(run.Model, first)
	if t then
		t:Play(0.08, 1, 1)
		table.insert(run.Tracks, t)
	end
	if loop then
		local after = if t then math.max(t.Length - 0.05, 0.05) else 0
		task.delay(after, function()
			if run.Gen ~= gen or runs[run.Model] ~= run then
				return
			end
			local l = getTrack(run.Model, loop)
			if l then
				l:Play(0.12, 1, 1)
				table.insert(run.Tracks, l)
			end
		end)
	end
end

-- ───────────── local visibility of the swallowed victim ─────────────
local function hideVictim(run: Run, victim: Model)
	for _, d in victim:GetDescendants() do
		if d:IsA("BasePart") then
			if not run.Hidden[d] then
				run.Hidden[d] = { Transparency = d.Transparency, CanCollide = d.CanCollide }
			end
			d.Transparency = 1
			d.CanCollide = false
		elseif d:IsA("Decal") or d:IsA("Texture") then
			if not run.Hidden[d] then
				run.Hidden[d] = { Transparency = d.Transparency }
			end
			d.Transparency = 1
		elseif d:IsA("BillboardGui") then
			if run.HiddenGuis[d] == nil then
				run.HiddenGuis[d] = d.Enabled
			end
			d.Enabled = false
		end
	end
end

local function showVictim(run: Run)
	for inst, s in run.Hidden do
		if inst.Parent then
			if inst:IsA("BasePart") then
				inst.Transparency = s.Transparency
				if s.CanCollide ~= nil then
					inst.CanCollide = s.CanCollide
				end
			elseif inst:IsA("Decal") or inst:IsA("Texture") then
				inst.Transparency = s.Transparency
			end
		end
	end
	table.clear(run.Hidden)
	for gui, was in run.HiddenGuis do
		if gui.Parent then
			gui.Enabled = was
		end
	end
	table.clear(run.HiddenGuis)
end

-- ───────────── camera sequence (attacker + victim only) ─────────────
local camRun: Run? = nil
local savedFov = 70

local function camRestore()
	camRun = nil
	pcall(function()
		RunService:UnbindFromRenderStep(CAM_NAME)
	end)
	pcall(function()
		local cam = Workspace.CurrentCamera
		if cam and player:GetAttribute("CinematicCamera") == true then
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			cam.CameraType = Enum.CameraType.Custom
			if hum then
				cam.CameraSubject = hum
			end
			cam.FieldOfView = savedFov
		end
		player:SetAttribute("CinematicCamera", false)
	end)
end

local function shotTarget(run: Run, root: BasePart, t: number): (CFrame, number, number)
	local cf = root.CFrame
	local head = run.Model:FindFirstChild("Head")
	local headPos = if head and head:IsA("BasePart")
		then head.Position
		else cf.Position + Vector3.new(0, 2, 0)
	if run.Shot == 1 then -- grab / lift: low, wide, in front of him (absurd scale)
		local pos = cf:PointToWorldSpace(Vector3.new(3.2, -0.6, -10))
		return CFrame.lookAt(pos, cf:PointToWorldSpace(Vector3.new(0, 3.2, -1.2))), 62, 0
	elseif run.Shot == 2 then -- eat: dolly in on the face
		local k = math.clamp(t / 1.2, 0, 1)
		local pos = cf:PointToWorldSpace(Vector3.new(2.6 - 1.2 * k, 2.4 + 0.6 * k, -7.5 + 3.4 * k))
		return CFrame.lookAt(pos, headPos), 72 - 24 * k, math.sin(t * 9) * 0.02
	elseif run.Shot == 3 then -- gulp: pull back wide, slight dutch tilt
		local pos = cf:PointToWorldSpace(Vector3.new(-6, 3.2, -11))
		return CFrame.lookAt(pos, cf:PointToWorldSpace(Vector3.new(0, 2.2, 0))), 76, 0.12
	end
	local pos = cf:PointToWorldSpace(Vector3.new(7, 2.2, -6)) -- spit / burp: side view
	return CFrame.lookAt(pos, cf:PointToWorldSpace(Vector3.new(0, 2.6, -2))), 66, 0
end

local function camStart(run: Run)
	local mine = player.Character
	if not mine or (mine ~= run.Model and mine ~= run.Victim) then
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam or camRun then
		return
	end
	camRun = run
	savedFov = cam.FieldOfView
	run.CamStart = os.clock()
	local shotStart = os.clock()
	local lastShot = run.Shot
	player:SetAttribute("CinematicCamera", true)
	cam.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(CAM_NAME, Enum.RenderPriority.Camera.Value + 2, function(dt)
		local ok = pcall(function()
			local root = run.Model:FindFirstChild("HumanoidRootPart")
			local hum = mine:FindFirstChildOfClass("Humanoid")
			if
				camRun ~= run
				or not root
				or not root:IsA("BasePart")
				or not mine.Parent
				or (hum and hum.Health <= 0)
				or os.clock() - run.CamStart > C.SafetyRestore + 1
			then
				camRestore()
				return
			end
			if run.Shot ~= lastShot then
				lastShot = run.Shot
				shotStart = os.clock()
			end
			local target, fov, roll = shotTarget(run, root, os.clock() - shotStart)
			local a = 1 - math.exp(-dt * 9)
			cam.CFrame = cam.CFrame:Lerp(target * CFrame.Angles(0, 0, roll), a)
			cam.FieldOfView += (fov - cam.FieldOfView) * a
		end)
		if not ok then
			camRestore()
		end
	end)
end

-- ───────────── caster cosmetics ─────────────
local function localPart(
	parent: Instance,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Material = material
	p.Color = color
	p.Size = size
	p.Parent = parent
	return p
end

local function weld(a: BasePart, b: BasePart, offset: CFrame)
	b.CFrame = a.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

local function openMouth(run: Run, open: boolean)
	local head = run.Model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local mouth = run.Mouth
	if not mouth then
		mouth = localPart(
			run.Model,
			Vector3.new(0.9, 0.25, 0.3),
			Color3.fromRGB(28, 6, 10),
			Enum.Material.SmoothPlastic
		)
		weld(head, mouth, CFrame.new(0, -0.28, -0.52))
		local tongue = localPart(
			mouth,
			Vector3.new(0.5, 0.2, 0.2),
			Color3.fromRGB(226, 88, 112),
			Enum.Material.SmoothPlastic
		)
		weld(head, tongue, CFrame.new(0, -0.4, -0.58))
		run.Mouth = mouth
		table.insert(run.Extras, mouth)
	end
	local size = if open then Vector3.new(1.7, 1.6, 0.5) else Vector3.new(0.9, 0.2, 0.3)
	TweenService:Create(
		mouth,
		TweenInfo.new(if open then 0.3 else 0.18, Enum.EasingStyle.Back),
		{ Size = size }
	):Play()
end

local function belly(run: Run, on: boolean)
	local torso = run.Model:FindFirstChild("UpperTorso") or run.Model:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then
		return
	end
	local b = run.Belly
	if not b then
		b = localPart(run.Model, Vector3.new(0.2, 0.2, 0.2), torso.Color, torso.Material)
		weld(torso, b, CFrame.new(0, -0.3, -0.5))
		run.Belly = b
		table.insert(run.Extras, b)
	end
	local size = if on then Vector3.new(2.3, 2.0, 1.2) else Vector3.new(0.2, 0.2, 0.2)
	TweenService
		:Create(b, TweenInfo.new(if on then 0.22 else 1.0, Enum.EasingStyle.Back), { Size = size })
		:Play()
end

-- ───────────── lifecycle ─────────────
local function cleanup(model: Model)
	local run = runs[model]
	if not run then
		return
	end
	runs[model] = nil
	run.Gen += 1
	stopTracks(run)
	showVictim(run)
	for _, e in run.Extras do
		e:Destroy()
	end
	table.clear(run.Extras)
	for _, c in run.Conns do
		c:Disconnect()
	end
	if camRun == run then
		camRestore()
	end
end

local function begin(model: Model): Run
	cleanup(model)
	local run: Run = {
		Model = model,
		Victim = nil,
		Tracks = {},
		Gen = 0,
		Hidden = {},
		HiddenGuis = {},
		Extras = {},
		Mouth = nil,
		Belly = nil,
		Conns = {},
		Shot = 1,
		CamStart = 0,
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
	return run
end

local function involved(run: Run): boolean
	local mine = player.Character
	return mine ~= nil and (mine == run.Model or mine == run.Victim)
end

local function punch(run: Run, pos: Vector3, shake: number)
	DebrisPool.ShakeAt(pos, shake, 70)
	if involved(run) and not DebrisPool.ReducedFlashing() then
		ImpactFrame.Hit(0.8, run.Victim)
	end
end

local function asModel(v: unknown): Model?
	if typeof(v) == "Instance" and v:IsA("Model") then
		return v
	end
	return nil
end

-- ───────────── stages ─────────────
local stages: { [string]: (run: Run, root: BasePart, a: any) -> () } = {}

stages.Windup = function(_run, root)
	local feet = root.Position - Vector3.new(0, 2.8, 0)
	DebrisPool.Dust(feet, 0.9, 8)
	DebrisPool.Sound("Grab", root, 0.8, 0.8, 2)
	DebrisPool.ShakeAt(feet, 0.8, 40)
end

stages.Lunge = function(run, root)
	playChain(run, "SnackLunge", nil)
	DebrisPool.Sound("SnackWhoosh", root, 1, 1, 2)
	DebrisPool.Dust(root.Position - Vector3.new(0, 2.8, 0), 1.2, 10)
end

stages.Miss = function(run, root)
	playChain(run, "SnackMiss", nil)
	DebrisPool.Sound("SnackMiss", root, 1, 1, 2)
	DebrisPool.Dust(root.Position - Vector3.new(0, 2.8, 0), 1.4, 12)
end

stages.Grab = function(run, root, victim)
	local vm = asModel(victim)
	run.Victim = vm
	run.Shot = 1
	playChain(run, "SnackHold", "SnackHoldL")
	DebrisPool.Sound("Grab", root, 1, 1, 2)
	punch(run, root.Position, 2)
	camStart(run)
	-- safety: whatever happens, this client is back to normal after SafetyRestore seconds
	task.delay(C.SafetyRestore, function()
		if runs[run.Model] == run then
			cleanup(run.Model)
		end
	end)
end

stages.Lift = function(run, root)
	run.Shot = 1
	DebrisPool.ShakeAt(root.Position, 0.8, 40)
end

stages.Eat = function(run, root, victim)
	run.Shot = 2
	run.Victim = asModel(victim) or run.Victim
	playChain(run, "SnackEat", nil)
	openMouth(run, true)
	DebrisPool.Sound("Grab", root, 0.7, 0.6, 2)
end

stages.Swallow = function(run, root, victim)
	local vm = asModel(victim) or run.Victim
	run.Victim = vm
	run.Shot = 3
	if vm then
		hideVictim(run, vm)
	end
	openMouth(run, false)
	belly(run, true)
	DebrisPool.Sound("Gulp", root, 1, 1, 2)
	punch(run, root.Position, 2.5)
end

stages.Spit = function(run, root, victim)
	run.Shot = 4
	local vm = asModel(victim) or run.Victim
	run.Victim = vm
	showVictim(run)
	playChain(run, "SnackSpit", nil)
	openMouth(run, true)
	task.delay(0.45, function()
		if runs[run.Model] == run then
			openMouth(run, false)
		end
	end)
	belly(run, false)
	DebrisPool.Sound("Spit", root, 1, 1, 2)
	local front = root.Position + root.CFrame.LookVector * 4 - Vector3.new(0, 2.4, 0)
	DebrisPool.Dust(front, 1.3, 12)
	punch(run, front, 3)
end

stages.Finish = function(run, root)
	run.Shot = 4
	playChain(run, "SnackBurp", nil)
	belly(run, false)
	openMouth(run, false)
	DebrisPool.Sound("Burp", root, 1, 1, 2)
	punch(run, root.Position, 2)
end

Fx.OnClientEvent:Connect(
	function(kind: unknown, model: unknown, id: unknown, stage: unknown, _n: unknown, a: any)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or type(stage) ~= "string"
		then
			return
		end
		if not model:IsA("Model") or model:GetAttribute("StreamerId") ~= "caseoh" then
			return
		end
		if stage == "End" then
			cleanup(model)
			return
		end
		local handler = stages[stage]
		local root = model:FindFirstChild("HumanoidRootPart")
		if not handler or not root or not root:IsA("BasePart") then
			return
		end
		local run = runs[model]
		if stage == "Windup" or not run then
			run = begin(model)
		end
		local ok, err = pcall(handler, run, root, a)
		if not ok then
			warn("[CaseohSnack] " .. tostring(err))
			cleanup(model)
		end
	end
)

-- respawn / character change: the local camera and any hidden victim are always handed back
player.CharacterRemoving:Connect(function(char)
	if camRun then
		camRestore()
	end
	cleanup(char)
end)
player.CharacterAdded:Connect(function()
	if camRun then
		camRestore()
	end
end)
