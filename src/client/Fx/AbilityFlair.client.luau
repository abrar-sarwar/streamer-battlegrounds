--!strict
-- A themed layer over every move of every character: gathering energy on windups, a burst on release and a heavy
-- impact where it lands, plus punch, dash and guard accents. It only adds to each ability's own effects, reads the
-- same Fx events, and never touches gameplay.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Lib = script.Parent:WaitForChild("Lib")
local HitFx = require(Lib:WaitForChild("HitFx") :: ModuleScript) :: any
local TexFx = require(Lib:WaitForChild("TexFx") :: ModuleScript) :: any
local Lightning = require(Lib:WaitForChild("Lightning") :: ModuleScript) :: any
local DebrisPool = require(Lib:WaitForChild("DebrisPool") :: ModuleScript) :: any
local Fx = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Fx") :: RemoteEvent

local player = Players.LocalPlayer
local rng = Random.new()
local RGB = Color3.fromRGB
local UP = Vector3.yAxis
local FAR = 220

type Theme = {
	Main: Color3,
	Accent: Color3,
	Dust: Color3,
	Arcs: boolean, -- jagged lightning
	Flames: boolean,
	Heavy: boolean, -- cratering impacts
}

local THEMES: { [string]: Theme } = {
	ishow_speed = {
		Main = RGB(70, 170, 255),
		Accent = RGB(235, 250, 255),
		Dust = RGB(160, 180, 210),
		Arcs = true,
		Flames = false,
		Heavy = false,
	},
	caseoh = {
		Main = RGB(255, 150, 45),
		Accent = RGB(255, 232, 170),
		Dust = RGB(160, 130, 100),
		Arcs = false,
		Flames = false,
		Heavy = true,
	},
	cuffem = {
		Main = RGB(115, 255, 80),
		Accent = RGB(180, 90, 255),
		Dust = RGB(90, 130, 70),
		Arcs = false,
		Flames = true,
		Heavy = false,
	},
	joe = {
		Main = RGB(255, 35, 55),
		Accent = RGB(240, 190, 80),
		Dust = RGB(80, 40, 50),
		Arcs = true,
		Flames = false,
		Heavy = false,
	},
	kai_cenat = {
		Main = RGB(255, 60, 140),
		Accent = RGB(255, 190, 60),
		Dust = RGB(150, 90, 110),
		Arcs = false,
		Flames = true,
		Heavy = false,
	},
}

local STAGES: { [string]: string } = {}
for class, names in
	{
		charge = "Windup Charge Crouch Stance Lift Summon Reload Peak Apex Orient Lock SlamStart Reveal Colossal Begin FinalWind BigWind HeadbuttWind Rage Confusion Sink Pickup Prep Panic Puddle Dive GlassesOff Rumble Buildup Unlock Portals Suspend FinalHold EmergeWind Approach",
		release = "Launch Dash Leap Jump Lunge Kick Punch Throw Run Bark Spike Gatling Barrage Point Fist Orbit Drop Yank Grab Catch Pulse Release Line PointAgain Appear Expand Capture Celebrate Open Close Command FinalLaunch FearPulse Collapse",
		impact = "Impact ArenaImpact Slam Land SuiLand Strike FistHit Finale Finish Counter Trigger Giant Swallow Spit Final Normal Stomp Headbutt Sui Perfect Hit Blast Emerge Shockwave",
	}
do
	for name in string.gmatch(names, "%S+") do
		STAGES[name] = class
	end
end

local function scale(): number
	return (player:GetAttribute("FxScale") :: number?) or 1
end

local function rootOf(model: any): BasePart?
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function themeOf(model: any): Theme?
	if typeof(model) ~= "Instance" then
		return nil
	end
	return THEMES[(model :: Instance):GetAttribute("StreamerId") :: string or ""]
end

local function visible(pos: Vector3): boolean
	local cam = Workspace.CurrentCamera
	return cam ~= nil
		and player:GetAttribute("CinematicCamera") ~= true
		and (cam.CFrame.Position - pos).Magnitude < FAR
end

local last: { [string]: number } = {}
local function ready(key: string, gap: number): boolean
	local now = os.clock()
	if now - (last[key] or 0) < gap then
		return false
	end
	last[key] = now
	return true
end

local function floorBelow(pos: Vector3, model: Instance?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if model then { model } else {}
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(pos + UP, -UP * 14, params)
	return if hit then hit.Position else pos - UP * 3
end

local function neon(size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = Workspace
	return p
end

local function glow(pos: Vector3, color: Color3, range: number, seconds: number)
	local holder = neon(Vector3.one * 0.1, CFrame.new(pos), color)
	holder.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 3
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(seconds), { Brightness = 0 }):Play()
	Debris:AddItem(holder, seconds)
end

-- streaks that fly in toward a point (charging) or out from it (releasing)
local function streaks(pos: Vector3, color: Color3, radius: number, count: number, inward: boolean)
	for _ = 1, math.max(3, math.floor(count * scale())) do
		local dir = rng:NextUnitVector()
		local near, far = pos + dir * radius * 0.2, pos + dir * radius
		local from, to = if inward then far else near, if inward then near else far
		local length = radius * rng:NextNumber(0.2, 0.45)
		local p = neon(Vector3.new(0.14, 0.14, length), CFrame.lookAt(from, from + dir), color)
		TweenService:Create(p, TweenInfo.new(0.24, Enum.EasingStyle.Quad), {
			CFrame = CFrame.lookAt(to, to + dir),
			Size = Vector3.new(0.02, 0.02, length * 0.4),
			Transparency = 1,
		}):Play()
		Debris:AddItem(p, 0.25)
	end
end

local function arcs(pos: Vector3, color: Color3, radius: number, count: number)
	for _ = 1, math.max(2, math.floor(count * scale())) do
		local dir = rng:NextUnitVector()
		Lightning.Bolt(pos + dir * 0.6, pos + dir * radius, 0.28, radius * 0.16, color, 0.09)
	end
end

local function charge(theme: Theme, root: BasePart)
	local pos = root.Position
	streaks(pos, theme.Main, 7, 14, true)
	glow(pos, theme.Main, 16, 0.6)
	TexFx.Glint(pos + UP * 2, 5, theme.Accent, 0.35)
	local ring = neon(
		Vector3.new(0.12, 11, 11),
		CFrame.new(floorBelow(pos, root.Parent) + UP * 0.1) * CFrame.Angles(0, 0, math.pi / 2),
		theme.Main,
		Enum.PartType.Cylinder
	)
	ring.Transparency = 0.8
	TweenService
		:Create(ring, TweenInfo.new(0.35), { Size = Vector3.new(0.12, 2, 2), Transparency = 0.35 })
		:Play()
	Debris:AddItem(ring, 0.36)
	if theme.Arcs then
		arcs(pos, theme.Main, 4, 5)
	end
	if theme.Flames then
		TexFx.Fire(pos - UP, 2.4, theme.Main, 8)
	end
end

local function release(theme: Theme, pos: Vector3, model: Instance?)
	streaks(pos, theme.Accent, 8, 12, false)
	TexFx.Burst(pos, 7, theme.Main, 0.28)
	glow(pos, theme.Main, 18, 0.3)
	TexFx.Shockwave(floorBelow(pos, model), 9, theme.Main, 0.35)
	if theme.Arcs then
		arcs(pos, theme.Accent, 5, 4)
	end
	if theme.Flames then
		TexFx.Fire(pos, 2.2, theme.Main, 6)
	end
end

local function impact(theme: Theme, pos: Vector3, size: number, model: Instance?)
	local k = math.clamp(size, 1, 2.5)
	local ground = floorBelow(pos, model)
	HitFx.Burst(pos + UP, theme.Main, k)
	TexFx.Burst(pos + UP, 9 * k, theme.Accent, 0.35)
	TexFx.Shockwave(ground, 15 * k, theme.Main, 0.45)
	TexFx.Shockwave(ground, 8 * k, theme.Accent, 0.3)
	HitFx.Shockwave(ground + UP * 0.4, 7 * k, theme.Accent)
	TexFx.Smoke(ground + UP, 3 * k, theme.Dust, math.floor(7 * k))
	glow(pos + UP * 2, theme.Main, 22 * k, 0.45)
	streaks(pos + UP, theme.Accent, 9 * k, 16, false)
	if theme.Arcs then
		arcs(pos + UP, theme.Main, 8 * k, 7)
		Lightning.Bolt(ground + UP * 28 * k, ground, 0.7, 2, theme.Main, 0.12)
	end
	if theme.Flames then
		TexFx.Fire(pos + UP, 3.5 * k, theme.Main, math.floor(12 * k))
	end
	if theme.Heavy then
		HitFx.Crater(ground, k)
	end
	DebrisPool.ShakeAt(pos, 0.7 * k, 70)
end

local function stage(model: any, _abilityId: unknown, name: unknown, ...: any)
	local theme = themeOf(model)
	local root = rootOf(model)
	local class = STAGES[name :: string]
	if not theme or not root or not class then
		return
	end
	-- stages pass different extras: use the first world position or target, and a radius when there is one
	local at: Vector3? = nil
	local size = 1.2
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if not at and typeof(value) == "Vector3" and value.Magnitude > 1.5 then
			at = value
		elseif not at and class == "impact" then
			local target = rootOf(value)
			if target then
				at = target.Position
			end
		end
		if name == "ArenaImpact" and type(value) == "number" and value > 5 then
			size = value / 14
		end
	end
	local pos = at or root.Position
	if
		not visible(pos)
		or not ready(
			`{(model :: Model):GetFullName()}{class}`,
			if class == "impact" then 0.12 else 0.2
		)
	then
		return
	end
	if class == "charge" then
		charge(theme, root)
	elseif class == "release" then
		release(theme, root.Position, model)
	else
		impact(theme, pos, size, model)
	end
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	local a, b, c = ...
	if kind == "Ability" then
		stage(a, b, c, select(4, ...))
	elseif kind == "Hit" then
		local _, _, pos, _, strength, attacker = ...
		local theme = themeOf(attacker)
		if not theme or typeof(pos) ~= "Vector3" or not visible(pos) or not ready("hit", 0.05) then
			return
		end
		local k = if type(strength) == "number" then math.clamp(strength, 0.4, 2) else 0.8
		HitFx.Burst(pos + UP, theme.Main, 0.5 + k * 0.5)
		streaks(pos + UP, theme.Accent, 3 + 3 * k, 6, false)
		if k >= 1 then
			TexFx.Glint(pos + UP, 7, theme.Accent, 0.22)
			TexFx.Shockwave(floorBelow(pos, a), 10 * k, theme.Main, 0.35)
			if theme.Arcs then
				arcs(pos + UP, theme.Main, 5, 4)
			end
		end
	elseif kind == "M1" then
		local theme = themeOf(a)
		local root = rootOf(a)
		if theme and root and visible(root.Position) and b == 4 then
			release(theme, root.Position + root.CFrame.LookVector * 3, a)
		end
	elseif kind == "Dash" then
		local theme = themeOf(a)
		local root = rootOf(a)
		if theme and root and visible(root.Position) then
			streaks(root.Position, theme.Main, 5, 8, false)
			TexFx.Smoke(floorBelow(root.Position, a) + UP, 2, theme.Dust, 4)
		end
	elseif kind == "Block" and typeof(b) == "Vector3" and visible(b) then
		TexFx.Glint(b, 4, RGB(220, 235, 255), 0.18)
		streaks(b, RGB(220, 235, 255), 3, 7, false)
	elseif kind == "GuardBreak" and typeof(b) == "Vector3" and visible(b) then
		TexFx.Burst(b, 11, RGB(255, 220, 90), 0.4)
		TexFx.Shockwave(floorBelow(b, a), 18, RGB(255, 220, 90), 0.45)
		streaks(b, RGB(255, 245, 200), 9, 20, false)
		DebrisPool.ShakeAt(b, 1.2, 60)
	end
end)
