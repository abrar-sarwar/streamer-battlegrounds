--!strict
-- THE FINAL GOAL client presentation: roll-in set-up clip, the instep kick, impact frames and hit effects.
-- The ball itself is a server Part (replicated); nothing here decides damage. Every effect self-cleans.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Clips = require(Shared.Animation.Clips)
local ImpactFrame = require(script.Parent.Lib.ImpactFrame)
local KickFrame = require(script.Parent.Lib.KickFrame)
local HitFx = require(script.Parent.Lib.HitFx)
local Lightning = require(script.Parent.Lib.Lightning)
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent

local ID = "the_final_goal"
local player = Players.LocalPlayer

-- ───────────── animation playback (same pattern as Presentation) ─────────────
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
	local animId = Clips.GetId(name)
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
	track = animator:LoadAnimation(anim)
	local def = Clips.Defs[name]
	track.Priority = def.Priority or Enum.AnimationPriority.Action
	track.Looped = def.Looped == true
	perModel[name] = track
	return track
end

local function play(model: Model, name: string)
	local t = getTrack(model, name)
	if t then
		t:Play(0.04, 1, 1)
	end
end

-- Visual hit-stop on the caster's clip (server timing is untouched).
local function hitstop(model: Model, name: string, seconds: number)
	local perModel = cache[model]
	local t = perModel and perModel[name]
	if t and t.IsPlaying then
		t:AdjustSpeed(0.05)
		task.delay(seconds, function()
			if t.IsPlaying then
				t:AdjustSpeed(1)
			end
		end)
	end
end

local function stop(model: Model, name: string)
	local perModel = cache[model]
	local t = perModel and perModel[name]
	if t then
		t:Stop(0.1)
	end
end

-- ───────────── effects ─────────────
local function sound(soundId: string, parent: Instance, volume: number, pitch: number)
	local s = Instance.new("Sound") -- placeholder built-in sounds until licensed audio is chosen
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.RollOffMaxDistance = 120
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 2)
end

local BLUE = Color3.fromRGB(60, 150, 255)
local RED = Color3.fromRGB(255, 45, 45)

-- Blue charge on the kicker: outline plus lightning around the body.
local function charge(model: Model, root: BasePart, seconds: number)
	Lightning.Aura(root, seconds, 5, 2.8)
	local h = Instance.new("Highlight")
	h.Name = "FinalGoalCharge"
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.FillColor = BLUE
	h.FillTransparency = 0.85
	h.OutlineColor = Color3.fromRGB(180, 225, 255)
	h.Parent = model
	Debris:AddItem(h, seconds)
end

-- The struck ball (a server part) drags a red trail and keeps crackling until it is gone.
local function dressBall(origin: Vector3): BasePart?
	local ball: BasePart? = nil
	for _, child in Workspace:GetChildren() do
		if
			child.Name == "FinalGoalBall"
			and child:IsA("BasePart")
			and (child.Position - origin).Magnitude < 25
		then
			ball = child
		end
	end
	if not ball then
		return nil
	end
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 1.2, 0), Vector3.new(0, -1.2, 0)
	a0.Parent, a1.Parent = ball, ball
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 160, 60), RED)
	trail.Transparency = NumberSequence.new(0, 1)
	trail.WidthScale = NumberSequence.new(1.4, 0)
	trail.Lifetime = 0.35
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = ball
	Lightning.Aura(ball, 1, 2.2, 0)
	return ball
end

local function nearMe(pos: Vector3, range: number): boolean
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	return r ~= nil and (r.Position - pos).Magnitude <= range
end

-- ───────────── stages ─────────────
local stages: { [string]: (model: Model, root: BasePart, a: any, b: any, n: any) -> () } = {}

stages.Windup = function(model, root)
	play(model, "FinalGoalDrop")
	HitFx.Dust(root.Position - Vector3.new(0, 2.8, 0), 1)
	charge(model, root, 0.75)
	if model == player.Character then
		ImpactFrame.Shake(0.8)
	end
	sound("rbxasset://sounds/clickfast.wav", root, 0.4, 0.7)
end

stages.Kick = function(model, root)
	stop(model, "FinalGoalDrop")
	play(model, "FinalGoalKick")
	local foot = model:FindFirstChild("RightFoot")
	if foot and foot:IsA("BasePart") then
		Lightning.Aura(foot, 0.35, 2.2, 0)
	end
	sound("rbxasset://sounds/swordslash.wav", root, 0.5, 0.7)
end

-- Foot meets ball: a split-second impact frame for the kicker, then the ball flies with its trail.
stages.Launch = function(model, root, origin)
	local o = origin :: Vector3
	HitFx.Dust(o - Vector3.new(0, 1.2, 0), 1.2)
	sound("rbxasset://sounds/bass.wav", root, 1, 1.1)
	hitstop(model, "FinalGoalKick", 0.22)
	local ball = dressBall(o)
	if model == player.Character then
		KickFrame.Play(o, model, ball, 0.22)
		ImpactFrame.Shake(5)
		ImpactFrame.FovPunch(16, 0.5)
	elseif nearMe(o, 40) then
		ImpactFrame.Shake(1.6)
	end
end

-- n = 2: the ball hit an enemy; n = 1: spent on the world.
stages.Impact = function(model, root, pos, normal, n)
	local p = pos :: Vector3
	local nn = normal :: Vector3
	HitFx.Impact(p, -nn, 2, RED)
	HitFx.Dust(p, 1.6)
	sound("rbxasset://sounds/kerplunk.wav", root, 0.8, 0.8)
	if n ~= 2 then
		return
	end
	HitFx.Crater(p - Vector3.new(0, 1.5, 0), 1.6)
	for _ = 1, 10 do
		Lightning.Bolt(p, p + Random.new():NextUnitVector() * 9, 0.35, 1.4)
	end
	if nearMe(p, 45) then
		ImpactFrame.Flash(0.4, nil, model)
		ImpactFrame.Shake(5)
	end
end

stages.End = function(model)
	stop(model, "FinalGoalDrop")
	stop(model, "FinalGoalKick")
end

Fx.OnClientEvent:Connect(
	function(kind: unknown, model: unknown, id: unknown, stage: unknown, n: unknown, a: any, b: any)
		if
			kind ~= "Ability"
			or id ~= ID
			or typeof(model) ~= "Instance"
			or type(stage) ~= "string"
		then
			return
		end
		if not model:IsA("Model") then
			return
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		local handler = stages[stage]
		if handler and root and root:IsA("BasePart") then
			handler(model, root, a, b, n)
		elseif stage == "End" then
			stages.End(model, model :: any, nil, nil, nil)
		end
	end
)
