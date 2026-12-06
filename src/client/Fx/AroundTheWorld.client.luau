--!strict
-- Client presentation for AROUND THE WORLD (awakened key 1). Plays clips + self-cleaning FX only.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Clips = require(
	ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Animation"):WaitForChild("Clips")
)
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent
local player = Players.LocalPlayer

local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(255, 215, 90)
local ID = "around_the_world"
local ALL = { "AtwWindup", "AtwOrbit", "AtwStrike", "AtwSlam", "AtwLaunch" }

local cache: { [Model]: { [string]: AnimationTrack } } = setmetatable({}, { __mode = "k" }) :: any

local function getTrack(model: Model, name: string): AnimationTrack?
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
	track.Priority = def.Priority or Enum.AnimationPriority.Action4
	track.Looped = def.Looped == true
	perModel[name] = track
	return track
end

local function play(model: Model, name: string)
	for _, other in ALL do
		if other ~= name then
			local perModel = cache[model]
			local t = perModel and perModel[other]
			if t and t.IsPlaying then
				t:Stop(0.05)
			end
		end
	end
	local t = getTrack(model, name)
	if t then
		t:Play(0.04, 1, 1)
	end
end

local function stopAll(model: Model)
	local perModel = cache[model]
	if perModel then
		for _, t in perModel do
			t:Stop(0.1)
		end
	end
end

local function part(size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Transparency = 0.2
	p.Parent = Workspace
	return p
end

local function ringAt(pos: Vector3, radius: number, color: Color3)
	local p = part(
		Vector3.new(0.4, 2, 2),
		CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		Enum.PartType.Cylinder
	)
	TweenService:Create(p, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, 0.4)
end

local function puff(pos: Vector3, scale: number, color: Color3?)
	local p = part(Vector3.one * 1.5, CFrame.new(pos), color or WHITE, Enum.PartType.Ball)
	p.Material = Enum.Material.SmoothPlastic
	p.Transparency = 0.35
	TweenService:Create(p, TweenInfo.new(0.5), { Size = Vector3.one * 4 * scale, Transparency = 1 })
		:Play()
	Debris:AddItem(p, 0.55)
end

local function trailOn(root: BasePart, seconds: number)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 2, 0), Vector3.new(0, -2, 0)
	a0.Parent, a1.Parent = root, root
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = a0, a1
	t.Lifetime = 0.45
	t.LightEmission = 1
	t.Color = ColorSequence.new(WHITE, GOLD)
	t.Transparency = NumberSequence.new(0.1, 1)
	t.Parent = root
	task.delay(seconds, function()
		t.Enabled = false
		Debris:AddItem(t, 0.6)
		Debris:AddItem(a0, 0.6)
		Debris:AddItem(a1, 0.6)
	end)
end

local function sound(id: string, parent: Instance, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = id -- placeholder built-in
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 2)
end

local shakeLeft = 0
local shakeMag = 0
RunService.RenderStepped:Connect(function(dt)
	if shakeLeft <= 0 then
		return
	end
	shakeLeft -= dt
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		local m = shakeMag * math.max(shakeLeft, 0) / 0.3
		hum.CameraOffset += Vector3.new((math.random() - 0.5) * m, (math.random() - 0.5) * m, 0)
	end
end)
local function shake(mag: number)
	shakeMag = mag
	shakeLeft = 0.3
end

local function involvesMe(model: Model): boolean
	local c = player.Character
	if not c then
		return false
	end
	if model == c then
		return true
	end
	local a = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local b = c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return a ~= nil and b ~= nil and (a.Position - b.Position).Magnitude < 40
end

-- A rubbery stretched arm: a gold bar from the caster's shoulder toward the front, tweened longer.
local function rubberArm(root: BasePart, length: number, down: boolean)
	local origin = root.CFrame * CFrame.new(1.2, 1, -1)
	local target = root.CFrame * CFrame.new(0, if down then -2.5 else 1, -length)
	local len = (target.Position - origin.Position).Magnitude
	local arm =
		part(Vector3.new(0.9, 0.9, 1), CFrame.lookAt(origin.Position, target.Position), WHITE)
	arm.Transparency = 0.1
	TweenService
		:Create(arm, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.9, 0.9, len),
			CFrame = CFrame.lookAt(origin.Position, target.Position) * CFrame.new(0, 0, -len / 2),
		})
		:Play()
	TweenService:Create(
		arm,
		TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.15),
		{
			Transparency = 1,
		}
	):Play()
	Debris:AddItem(arm, 0.5)
	return target.Position
end

Fx.OnClientEvent:Connect(
	function(kind: unknown, model: unknown, id: unknown, stage: unknown, _n: unknown)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or not model:IsA("Model")
		then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			return
		end
		local floorPos = root.Position - Vector3.new(0, 2.8, 0)
		if stage == "Windup" then
			play(model, "AtwWindup")
			ringAt(floorPos, 7, GOLD)
			sound("rbxasset://sounds/swordlunge.wav", root, 0.5, 0.6)
		elseif stage == "Orbit" then
			play(model, "AtwOrbit")
			trailOn(root, 0.7)
			sound("rbxasset://sounds/swordlunge.wav", root, 0.7, 1.4)
			task.spawn(function()
				for _ = 1, 6 do
					if not root.Parent then
						return
					end
					puff(root.Position - Vector3.new(0, 1.5, 0), 0.8, WHITE) -- cloud trail
					task.wait(0.08)
				end
			end)
		elseif stage == "Strike" then
			play(model, "AtwStrike")
			puff(root.Position + root.CFrame.LookVector * 3, 1, GOLD)
			sound("rbxasset://sounds/kerplunk.wav", root, 0.6, 1.2)
		elseif stage == "Slam" then
			play(model, "AtwSlam")
			local hit = rubberArm(root, 12, true)
			task.delay(0.12, function()
				ringAt(Vector3.new(hit.X, floorPos.Y, hit.Z), 9, WHITE)
				puff(Vector3.new(hit.X, floorPos.Y + 1, hit.Z), 1.6, WHITE)
				if involvesMe(model) then
					shake(0.6)
				end
				sound("rbxasset://sounds/bass.wav", root, 0.8, 1)
			end)
		elseif stage == "Launch" then
			play(model, "AtwLaunch")
			task.delay(0.12, function()
				ringAt(floorPos, 11, GOLD)
				puff(root.Position + root.CFrame.LookVector * 3, 2, WHITE)
				if involvesMe(model) then
					shake(1.0)
				end
				sound("rbxasset://sounds/bass.wav", root, 1, 0.8)
			end)
		elseif stage == "Whiff" then
			play(model, "AtwStrike")
			puff(floorPos, 1, WHITE)
		elseif stage == "End" then
			stopAll(model)
		end
	end
)
