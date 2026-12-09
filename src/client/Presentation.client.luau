--!strict
-- Client presentation: plays animations and effects in response to server events. Never decides damage.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local SoundKit = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("SoundKit") :: ModuleScript
) :: any

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local ImpactFrame =
	require(script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("ImpactFrame"))
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local Config = require(Shared.Combat.Config)
local DashMath = require(Shared.Combat.DashMath)
local Lib = script.Parent:WaitForChild("Fx"):WaitForChild("Lib")
local DashFx = require(Lib:WaitForChild("DashFx"))
local DashController = require(Lib:WaitForChild("DashController"))
local TexFx = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("TexFx") :: ModuleScript
) :: any
local SpeedLightning = require(
	script.Parent:WaitForChild("Fx"):WaitForChild("Lib"):WaitForChild("SpeedLightning") :: ModuleScript
) :: any
local HitFx = require(Lib:WaitForChild("HitFx"))

local player = Players.LocalPlayer
local devState = { Markers = false }

-- ───────────── animation playback ─────────────
local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

local function getTrack(model: Model, name: string): AnimationTrack?
	name = Clips.ForStreamer(model:GetAttribute("StreamerId"), name)
	if model:GetAttribute("CuffemForm") == "Monster" and Clips.Defs[name .. "_Monster"] then
		name ..= "_Monster" -- Cuffem's awakened form has its own M1 chain
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local perModel = cache[model]
	if not perModel then
		perModel = {}
		cache[model] = perModel
	end
	local track = perModel[name]
	if track then
		return track
	end
	local id = Clips.GetId(name)
	if not id then
		return nil
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	track = animator:LoadAnimation(anim)
	local def = Clips.Defs[name]
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	perModel[name] = track
	if devState.Markers then
		track:GetMarkerReachedSignal("Impact"):Connect(function()
			print(`[marker] {model.Name} {name} Impact @ {os.clock()}`)
		end)
	end
	return track
end

-- Fades: actions blend in quickly but out slowly, so clip-to-clip changes cross-fade and never pop to the default pose.
local FADE_IN = 0.03
local FADE_OUT = 0.16
local baseSpeed: { [AnimationTrack]: number } = setmetatable({}, { __mode = "k" }) :: any

local function play(model: Model, name: string, speed: number?, fadeIn: number?)
	local t = getTrack(model, name)
	if t then
		baseSpeed[t] = speed or 1
		t:Play(fadeIn or FADE_IN, 1, speed or 1)
	end
	return t
end

local function stop(model: Model, name: string)
	local perModel = cache[model]
	local t = perModel and perModel[Clips.ForStreamer(model:GetAttribute("StreamerId"), name)]
	if t then
		t:Stop(FADE_OUT)
	end
end

local function stopAllActions(model: Model)
	local perModel = cache[model]
	if perModel then
		for name, t in perModel do
			if name ~= "Block" then
				t:Stop(FADE_OUT)
			end
		end
	end
end

-- Visual hit-stop: briefly slows the clips on the given models (never gates server timing).
local function hitstop(models: { Model }, seconds: number)
	for _, m in models do
		local perModel = cache[m]
		if perModel then
			for _, t in perModel do
				if t.IsPlaying then
					local restore = baseSpeed[t] or 1
					t:AdjustSpeed(0.04)
					task.delay(seconds, function()
						if t.IsPlaying then
							t:AdjustSpeed(restore)
						end
					end)
				end
			end
		end
	end
end

-- ───────────── effects (cheap, self-cleaning) ─────────────
local dust = HitFx.Dust

-- Camera feedback: bounded, only for events involving the local player.
local shakeMag = 0
local SHAKE_CAP = 2.6
local leanOffset = Vector3.zero -- camera-space push along the attack direction; springs back to zero
RunService.RenderStepped:Connect(function(dt)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		leanOffset = leanOffset:Lerp(Vector3.zero, math.min(1, dt * 9))
		local base = (
			if player:GetAttribute("CombatLock") == true
				then Vector3.new(1.9, 0.5, 0)
				else Vector3.zero
		) + leanOffset
		shakeMag = math.min(shakeMag, SHAKE_CAP)
		local add = player:GetAttribute("ShakeAdd")
		if type(add) == "number" and add > 0 then
			shakeMag = math.max(shakeMag, add)
			player:SetAttribute("ShakeAdd", 0)
		end
		local cap = player:GetAttribute("ShakeCap") -- set while holding CaseOh's minigun: a steady buzz, no jolts
		if type(cap) == "number" then
			shakeMag = math.min(shakeMag, cap)
		end
		if shakeMag > 0.01 then
			hum.CameraOffset = base
				+ Vector3.new(
						(math.random() - 0.5) * shakeMag,
						(math.random() - 0.5) * shakeMag,
						0
					)
					* ((player:GetAttribute("ShakeScale") :: number?) or 1)
			shakeMag = math.max(0, shakeMag - dt * 5)
		elseif hum.CameraOffset ~= base then
			hum.CameraOffset = hum.CameraOffset:Lerp(base, math.min(1, dt * 10))
		end
	end
end)

local function involvesMe(...: Model?): boolean
	local c = player.Character
	for _, m in { ... } do
		if m == c then
			return true
		end
	end
	return false
end

-- ───────────── Fx events ─────────────
local hitboxFolder = Instance.new("Folder")
hitboxFolder.Name = "HitboxViz"
hitboxFolder.Parent = Workspace

local ring: (pos: Vector3, radius: number, color: Color3) -> () -- defined with the ability helpers below
local handlers: { [string]: (...any) -> () } = {}

handlers.M1 = function(model: Model, idx: number, variant: string)
	stopAllActions(model)
	local clip = "M1_" .. idx
	if idx == 4 and variant ~= "Normal" then
		clip = variant
	end
	play(model, clip)
	-- the strike leaves a trail: right, left, right, then the finisher
	HitFx.Swing(
		model,
		if idx == 2 then "LeftHand" else "RightHand",
		if idx == 4 then 0.35 else 0.18
	)
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		SoundKit.Play(if idx == 4 then "m1_swing_heavy" else "m1_swing", root)
	end
end

handlers.Hit = function(
	victim: Model,
	kind: string,
	pos: Vector3,
	dir: Vector3,
	strength: number,
	attacker: Model?
)
	local heavy = strength >= 1
	local abilityHit = string.find(kind, "speed_blitz", 1, true) == 1
		or string.find(kind, "primal_bark", 1, true) == 1
		or string.find(kind, "the_final_goal", 1, true) == 1
		or string.find(kind, "backflip_breaker", 1, true) == 1
	HitFx.Impact(
		pos + Vector3.new(0, 1, 0),
		dir,
		strength,
		if heavy and not abilityHit then Color3.fromRGB(255, 232, 170) else nil
	)
	local root = victim:FindFirstChild("HumanoidRootPart")
	if root then
		local clip = if kind == "Uppercut"
			then "uppercut"
			elseif kind == "Downslam" then "downslam"
			elseif kind == "M1_4" then "m1_finisher"
			elseif kind == "M1_1" then "m1_hit_1"
			elseif kind == "M1_2" then "m1_hit_2"
			elseif kind == "M1_3" then "m1_hit_3"
			elseif heavy then "m1_finisher"
			else "hit_light"
		SoundKit.Play(clip, root)
	end
	stop(victim, "Block")
	play(victim, if heavy then "Stagger" else "Flinch")
	local list: { Model } = { victim }
	if attacker then
		table.insert(list, attacker)
	end
	-- Heavy hits (finishers, uppercut, downslam, guard-break class strength) freeze longer, shake harder and lean the camera.
	local finisher = kind == "M1_4" or kind == "Uppercut" or kind == "Downslam" or heavy
	hitstop(list, if finisher then 0.09 + 0.03 * math.min(strength, 2) else 0.045 + 0.02 * strength)
	if involvesMe(victim, attacker) then
		shakeMag = math.max(
			shakeMag,
			math.min(SHAKE_CAP, if finisher then 1.5 + 0.6 * strength else 0.65 + 0.5 * strength)
		)
		if finisher then
			ImpactFrame.Hit(strength, attacker or victim) -- red/black impact frame on the fighter + shake on heavy hits
		end
		local cam = Workspace.CurrentCamera
		if cam and dir.Magnitude > 0.01 then
			local d = cam.CFrame:VectorToObjectSpace(dir.Unit)
			local push = (if finisher then 0.7 else 0.3) * math.min(strength + 0.5, 2)
			leanOffset = Vector3.new(
				math.clamp(d.X * push, -1.2, 1.2),
				math.clamp(-0.15 * push, -0.3, 0),
				math.clamp(d.Z * push * 0.8, -1.2, 1.2)
			)
		end
	end
	if kind == "speed_blitz_punch" then
		if involvesMe(victim, attacker) then
			ImpactFrame.Flash(0.3, nil, victim) -- red/black impact frame
			ImpactFrame.FovPunch(9, 0.3)
		end
	elseif kind == "speed_blitz_slam" then
		-- slam: shockwave on the ground under the victim and a big dust cloud
		local params = RaycastParams.new() -- they are still in the air: find the ground below them
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = if attacker then { victim, attacker } else { victim }
		local below = Workspace:Raycast(pos, Vector3.new(0, -60, 0), params)
		local floor = if below
			then below.Position + Vector3.new(0, 0.2, 0)
			else pos - Vector3.new(0, 2.4, 0)
		pos = floor + Vector3.new(0, 3, 0)
		ring(floor, 14, Color3.fromRGB(240, 240, 245))
		dust(floor, 2.6)
		TexFx.Burst(pos, 18, Color3.fromRGB(120, 190, 255), 0.45)
		TexFx.Shockwave(floor, 34, Color3.fromRGB(150, 210, 255), 0.6)
		if involvesMe(victim, attacker) then
			ImpactFrame.Flash(0.3, nil, victim)
			ImpactFrame.FovPunch(12, 0.35)
		end
	elseif kind == "speed_blitz_trip" then
		dust(pos - Vector3.new(0, 2.5, 0), 1.4)
	end
	if kind == "Downslam" and root then
		dust(root.Position - Vector3.new(0, 2.5, 0), 1.5)
	end
end

handlers.Crater = function(model: Model, pos: Vector3, strength: number)
	SoundKit.Play("ground_slam", pos)
	HitFx.Crater(pos, strength)
	local me = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if involvesMe(model) or (me and (me.Position - pos).Magnitude < 40) then
		shakeMag = math.max(shakeMag, 2.4)
	end
end

handlers.Block = function(model: Model, pos: Vector3, strength: number)
	HitFx.Impact(pos + Vector3.new(0, 1.5, 0), nil, 0.3, Color3.fromRGB(150, 200, 255))
	local root = model:FindFirstChild("HumanoidRootPart")
	if root then
		SoundKit.Play("block", root)
	end
	if involvesMe(model) then
		shakeMag = math.max(shakeMag, 0.1 * (1 + strength))
	end
end

handlers.Trade = function(a: Model, b: Model, pos: Vector3)
	for _, m in { a, b } do
		stopAllActions(m)
		play(m, "Stagger")
	end
	hitstop({ a, b }, 0.14)
	HitFx.Impact(pos + Vector3.new(0, 1, 0), nil, 2)
	HitFx.Shockwave(pos - Vector3.new(0, 2.5, 0), 9)
	local root = a:FindFirstChild("HumanoidRootPart")
	if root then
		SoundKit.Play("clash", root)
	end
	if involvesMe(a, b) then
		ImpactFrame.Hit(1.6, if a == player.Character then b else a)
	end
end

handlers.GuardBreak = function(model: Model, pos: Vector3)
	local guardRoot = model:FindFirstChild("HumanoidRootPart")
	if guardRoot then
		SoundKit.Play("guard_break", guardRoot)
	end
	HitFx.Impact(pos + Vector3.new(0, 1.5, 0), nil, 1.8, Color3.fromRGB(255, 120, 80))
	HitFx.Shockwave(pos - Vector3.new(0, 2.5, 0), 7)
	stop(model, "Block")
	play(model, "Stagger")
	hitstop({ model }, 0.12)
	if involvesMe(model) then
		shakeMag = math.max(shakeMag, 1.1)
	end
end

local function dashPresentation(model: Model, dirKey: string, dir: Vector3, duration: number)
	stopAllActions(model)
	local name = "Dash" .. dirKey
	local def = Clips.Defs[Clips.ForStreamer(model:GetAttribute("StreamerId"), name)]
	play(model, name, if def then def.Length / (duration + 0.08) else 1, 0.05)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		DashFx.Play(root, dir, duration, function()
			local st = model:GetAttribute("State")
			return st == "Idle" or st == "Dashing" or st == "Blocking"
		end)
	end
end

handlers.Dash = function(model: Model, dirKey: string, dir: Vector3?)
	if model == player.Character or not dir then
		return -- the owner already presented its own predicted dash
	end
	local name = DashMath.Profile(dirKey)
	if name then
		dashPresentation(model, dirKey, dir, (Config.Dash :: any)[name].Duration)
	end
end

handlers.DashRejected = function()
	DashController.Cancel()
end

DashController.Bind(function(model: Model, dirKey: string, dir: Vector3, duration: number)
	dashPresentation(model, dirKey, dir, duration)
	if dirKey == "F" then
		ImpactFrame.FovPunch(5 * ((player:GetAttribute("ShakeScale") :: number?) or 1), duration)
	end
end)

handlers.Recover = function(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		dust(root.Position - Vector3.new(0, 2.6, 0), 1.1)
	end
end

handlers.Hitbox = function(cf: CFrame, size: Vector3)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 0.7
	p.Color = Color3.fromRGB(255, 60, 60)
	p.Material = Enum.Material.Neon
	p.Size = size
	p.CFrame = cf
	p.Parent = hitboxFolder
	Debris:AddItem(p, 0.2)
end

-- Awakening presentation lives in src/client/Awakening.client.luau.

-- ───────────── ability presentation ─────────────
function ring(pos: Vector3, radius: number, color: Color3)
	HitFx.Shockwave(pos, radius, color)
end

local R15_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"RightUpperArm",
	"LeftLowerArm",
	"RightLowerArm",
	"LeftUpperLeg",
	"RightUpperLeg",
	"LeftLowerLeg",
	"RightLowerLeg",
}
-- Short-lived neon silhouette of the character's current pose.
local function ghost(model: Model, color: Color3)
	local folder = Instance.new("Folder")
	folder.Name = "Afterimage"
	for _, n in R15_PARTS do
		local src = model:FindFirstChild(n)
		if src and src:IsA("BasePart") then
			local g = Instance.new("Part")
			g.Anchored = true
			g.CanCollide = false
			g.CanQuery = false
			g.CanTouch = false
			g.Material = Enum.Material.Neon
			g.Color = color
			g.Transparency = 0.45
			g.Size = src.Size
			g.CFrame = src.CFrame
			g.Parent = folder
			TweenService:Create(g, TweenInfo.new(0.3), { Transparency = 1 }):Play()
		end
	end
	folder.Parent = Workspace
	Debris:AddItem(folder, 0.35)
end

local abilityFx: { [string]: (model: Model, stage: string, n: number?) -> () } = {}

abilityFx.speed_blitz = function(model, stage)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local floorPos = root.Position - Vector3.new(0, 2.8, 0)
	-- dust kicked up at the feet while sprinting (self-cleaning, bounded)
	local function sprintDust(seconds: number)
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < seconds do
				dust(root.Position - Vector3.new(0, 2.8, 0), 0.9)
				task.wait(0.07)
			end
		end)
	end
	if stage == "Windup" then
		stopAllActions(model)
		play(model, "BlitzSet", 1, 0.1)
		dust(floorPos, 1.0)
		SoundKit.Play("speed_charge", root)
		SpeedLightning.Charge(model, root, 0.62)
		task.delay(0.43, function() -- rock back: loading
			dust(root.Position - Vector3.new(0, 2.8, 0), 1.3)
		end)
	elseif stage == "Dash" then
		stop(model, "BlitzSet")
		play(model, "BlitzRun", 1, 0.08)
		dust(floorPos, 2.2)
		sprintDust(0.6)
		SpeedLightning.Run(model, root, 1.5)
		SoundKit.Play("speed_whoosh", root)
		task.spawn(function()
			for _ = 1, 4 do
				ghost(model, Color3.fromRGB(205, 225, 255))
				task.wait(0.06)
			end
		end)
	elseif stage == "Trip" then
		play(model, "BlitzTrip", 1, 0.04)
		SoundKit.Play("m1_swing", root)
	elseif stage == "Turn" then
		SpeedLightning.Stop(model)
		stop(model, "BlitzTrip")
		stop(model, "BlitzRun")
		play(model, "BlitzTurn", 1, 0.05)
		dust(floorPos, 2.4)
		sprintDust(0.25)
		SoundKit.Play("speed_whoosh", root, 0.8)
	elseif stage == "Return" then
		stop(model, "BlitzTurn")
		play(model, "BlitzRun", 1, 0.06)
		dust(floorPos, 1.8)
		sprintDust(0.45)
		SpeedLightning.Run(model, root, 1.5)
		SoundKit.Play("speed_whoosh", root)
	elseif stage == "Punch" then
		SpeedLightning.Stop(model)
		stop(model, "BlitzRun")
		play(model, "BlitzPunchHeavy", 1, 0.04)
		SoundKit.Play("m1_swing_heavy", root)
	elseif stage == "Leap" then
		stop(model, "BlitzPunchHeavy")
		play(model, "BlitzLeap", 1, 0.04)
		dust(floorPos, 2.4)
		ring(floorPos, 9, Color3.fromRGB(240, 240, 245))
		SoundKit.Play("speed_whoosh", root)
	elseif stage == "Spike" then
		stop(model, "BlitzLeap")
		play(model, "BlitzSpike", 1, 0.03)
		SoundKit.Play("m1_swing_heavy", root)
	elseif stage == "Sui" then
		SpeedLightning.Stop(model)
		stop(model, "BlitzRun")
		play(model, "BlitzSui", 1, 0.05)
		dust(floorPos, 2.2)
		SoundKit.Play("speed_whoosh", root, 0.8)
	elseif stage == "SuiLand" then
		-- landing: ground ring, dust and the "SIUUU" text pop above his head
		local ground = root.Position - Vector3.new(0, 2.8, 0)
		ring(ground, 10, Color3.fromRGB(240, 240, 245))
		dust(ground, 2.4)
		SoundKit.Play("speed_boom", root)
		if involvesMe(model) then
			shakeMag = math.max(shakeMag, 1.0)
		end
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(260, 90)
		gui.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
		gui.AlwaysOnTop = true
		gui.Adornee = root
		local scale = Instance.new("UIScale")
		scale.Scale = 0.1
		scale.Parent = gui
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "SIUUU"
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeColor3 = Color3.new(0, 0, 0)
		label.TextStrokeTransparency = 0
		label.Parent = gui
		gui.Parent = root
		TweenService:Create(
			scale,
			TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
		task.delay(1.0, function()
			TweenService
				:Create(
					label,
					TweenInfo.new(0.3),
					{ TextTransparency = 1, TextStrokeTransparency = 1 }
				)
				:Play()
		end)
		Debris:AddItem(gui, 1.4)
	elseif stage == "End" then
		SpeedLightning.Stop(model)
		stop(model, "BlitzSui")
		stop(model, "BlitzRun")
		stop(model, "BlitzSet")
		stop(model, "BlitzTrip")
		stop(model, "BlitzTurn")
		stop(model, "BlitzPunchHeavy")
		stop(model, "BlitzLeap")
	end
end

-- Expanding vertical "sound ring" facing `look`.
local function soundRing(pos: Vector3, look: Vector3, radius: number, color: Color3, life: number)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.new(0.3, 2, 2)
	p.CFrame = CFrame.lookAt(pos, pos + look) * CFrame.Angles(0, math.pi / 2, 0)
	p.Transparency = 0.6
	p.Parent = Workspace
	TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, radius * 2, radius * 2),
		Transparency = 1,
		CFrame = CFrame.lookAt(pos + look * 6, pos + look * 7) * CFrame.Angles(0, math.pi / 2, 0),
	}):Play()
	Debris:AddItem(p, life + 0.05)
end

abilityFx.primal_bark = function(model, stage, n)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local look = root.CFrame.LookVector
	local head = root.Position + Vector3.new(0, 1.2, 0) + look * 1.5
	if stage == "Windup" then
		stopAllActions(model)
		play(model, "BarkLean")
		dust(root.Position - Vector3.new(0, 2.8, 0), 1.0)
	elseif stage == "Bark" then
		local i = n or 1
		stop(model, "BarkLean")
		play(model, if i == 3 then "BarkFinal" else "BarkShout", 1, 0.03)
		SoundKit.Play("pulse", root, 0.7 + 0.2 * i, 0.9 + 0.15 * i)
		local gold, red = Color3.fromRGB(235, 240, 255), Color3.fromRGB(255, 255, 255)
		if i < 3 then
			soundRing(head, look, 5 + 2 * i, if i == 1 then gold else red, 0.35)
		else
			for k = 0, 2 do
				task.delay(k * 0.06, function()
					soundRing(head, look, 10 + k * 3, if k == 1 then red else gold, 0.45)
				end)
			end
			dust(root.Position - Vector3.new(0, 2.8, 0) + look * 3, 2)
			if involvesMe(model) then
				shakeMag = math.max(shakeMag, 1.6)
				ImpactFrame.FovPunch(6, 0.25)
			end
		end
	elseif stage == "End" then
		stop(model, "BarkLean")
	end
end

handlers.Ability = function(model: Model, id: string, stage: string, n: number?)
	local f = abilityFx[id]
	if f then
		f(model, stage, n)
	end
end

handlers.DevState = function(s: { Markers: boolean })
	devState.Markers = s.Markers
	player:SetAttribute("DevHitboxes", false)
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	local h = type(kind) == "string" and handlers[kind]
	if h then
		h(...)
	end
end)

-- ───────────── Crashout presentation: red outline grows as health drops (cosmetic only) ─────────────
local function crashoutLevel(frac: number): number
	if frac <= 0 then
		return 0
	elseif frac <= 0.10 then
		return 4
	elseif frac <= 0.25 then
		return 3
	elseif frac <= 0.50 then
		return 2
	elseif frac <= 0.75 then
		return 1
	end
	return 0
end

local OUTLINE_T = { 1, 0.75, 0.55, 0.3, 0 }
local function updateCrashout(model: Model)
	if model:GetAttribute("StreamerId") ~= "ishow_speed" or model:GetAttribute("IsDummy") then
		return
	end
	local lvl = crashoutLevel(model:GetAttribute("HealthFrac") or 1)
	local h = model:FindFirstChild("CrashoutGlow") :: Highlight?
	if lvl == 0 then
		if h then
			h:Destroy()
		end
		return
	end
	if not h then
		h = Instance.new("Highlight")
		h.Name = "CrashoutGlow"
		h.FillTransparency = 1
		h.OutlineColor = Color3.fromRGB(255, 40, 40)
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
	end
	(h :: Highlight).OutlineTransparency = OUTLINE_T[lvl + 1]
	if lvl == 4 then
		(h :: Highlight).FillColor = Color3.fromRGB(255, 40, 40);
		(h :: Highlight).FillTransparency = 0.82
	else
		(h :: Highlight).FillTransparency = 1
	end
end

local function watch(model: Instance)
	if model:IsA("Model") then
		-- the guard pose is held for exactly as long as the server says the fighter is blocking
		model:GetAttributeChangedSignal("State"):Connect(function()
			if model:GetAttribute("State") == "Blocking" then
				stopAllActions(model)
				play(model, "Block", 1, 0.05)
			else
				stop(model, "Block")
			end
		end)
		model:GetAttributeChangedSignal("HealthFrac"):Connect(function()
			updateCrashout(model)
		end)
		model:GetAttributeChangedSignal("Alive"):Connect(function()
			if model:GetAttribute("Alive") == false then
				local h = model:FindFirstChild("CrashoutGlow")
				if h then
					h:Destroy()
				end
			end
		end)
		updateCrashout(model)
	end
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, m in CollectionService:GetTagged("CombatEntity") do
	watch(m)
end
