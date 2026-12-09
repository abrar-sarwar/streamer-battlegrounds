--!strict
-- Speed Blitz electricity: arcs that build up around him while he is set, then a lightning trail while he runs.
-- Local and cosmetic; one effect per fighter, replaced or cut with Stop.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Lightning = require(script.Parent.Lightning)

local SpeedLightning = {}

local rng = Random.new()
local BLUE = Color3.fromRGB(60, 150, 255)
local WHITE = Color3.fromRGB(215, 245, 255)
local running: { [Model]: () -> () } = setmetatable({}, { __mode = "k" }) :: any

local function fxScale(): number
	return (Players.LocalPlayer:GetAttribute("FxScale") :: number?) or 1
end

function SpeedLightning.Stop(model: Model)
	local stop = running[model]
	if stop then
		running[model] = nil
		stop()
	end
end

local function light(root: BasePart, brightness: number, range: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = BLUE
	l.Brightness = brightness
	l.Range = range
	l.Parent = root
	return l
end

-- Arcs climb off the ground into him, thicker and faster the longer he holds the set position.
function SpeedLightning.Charge(model: Model, root: BasePart, seconds: number)
	SpeedLightning.Stop(model)
	local on = true
	local glow = light(root, 0, 6)
	TweenService:Create(glow, TweenInfo.new(seconds), { Brightness = 3, Range = 18 }):Play()
	running[model] = function()
		on = false
		glow:Destroy()
	end
	Debris:AddItem(glow, seconds + 0.2)
	task.spawn(function()
		local t0 = os.clock()
		while on and root.Parent and os.clock() - t0 < seconds do
			local k = (os.clock() - t0) / seconds
			for _ = 1, math.max(1, math.round((1 + 3 * k) * fxScale())) do
				local angle = rng:NextNumber(0, math.pi * 2)
				local reach = rng:NextNumber(3, 4 + 4 * k)
				local ground = root.Position
					+ Vector3.new(math.cos(angle) * reach, -2.9, math.sin(angle) * reach)
				local into = root.Position + Vector3.new(0, rng:NextNumber(-1.5, 1.5), 0)
				Lightning.Bolt(ground, into, 0.35 + 0.55 * k, 0.6 + k, nil, 0.1)
				-- and a short arc crawling over his body
				local a = root.Position + rng:NextUnitVector() * (2 + 1.5 * k)
				Lightning.Bolt(a, a + rng:NextUnitVector() * 3, 0.25 + 0.35 * k, 0.5, WHITE, 0.1)
			end
			task.wait(0.07)
		end
	end)
end

-- A glowing ribbon plus jagged bolts left along the path he actually runs. `limit` is a safety cut-off.
function SpeedLightning.Run(model: Model, root: BasePart, limit: number)
	SpeedLightning.Stop(model)
	local on = true
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 1.4, 0)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -2, 0)
	bottom.Parent = root
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(WHITE, BLUE)
	trail.Transparency = NumberSequence.new(0.05, 1)
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Lifetime = 0.45
	trail.Parent = root
	local glow = light(root, 2.5, 14)
	running[model] = function()
		on = false
		glow:Destroy()
		trail.Enabled = false -- what is already drawn fades out
		Debris:AddItem(trail, 0.5)
		Debris:AddItem(top, 0.5)
		Debris:AddItem(bottom, 0.5)
	end
	local mine = running[model]
	task.spawn(function()
		local t0 = os.clock()
		local last = root.Position
		while on and root.Parent and os.clock() - t0 < limit do
			task.wait(0.04)
			local now = root.Position
			if (now - last).Magnitude > 0.8 then
				for _, height in { -2.2, -0.4, 1.2 } do
					if rng:NextNumber() <= fxScale() then
						local off = Vector3.new(0, height, 0)
						Lightning.Bolt(last + off, now + off, 0.38, 1.3, nil, 0.28)
					end
				end
				last = now
			end
		end
		if running[model] == mine then
			SpeedLightning.Stop(model)
		end
	end)
end

return SpeedLightning
