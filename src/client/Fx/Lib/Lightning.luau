--!strict
-- Crackling lightning made of short neon segments that are re-jagged many times a second. Presentation only.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Lightning = {}

local rng = Random.new()
local BLUE = Color3.fromRGB(0, 80, 255)
local CORE = Color3.fromRGB(90, 215, 255)

local function segment(a: Vector3, b: Vector3, width: number, color: Color3, life: number)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.new(width, width, (b - a).Magnitude)
	p.CFrame = CFrame.lookAt((a + b) / 2, b)
	p.Parent = Workspace
	Debris:AddItem(p, life)
end

-- One jagged bolt from `from` to `to`.
function Lightning.Bolt(from: Vector3, to: Vector3, width: number, jitter: number, color: Color3?)
	local prev = from
	for i = 1, 9 do
		local point = from:Lerp(to, i / 9)
		if i < 9 then
			point += rng:NextUnitVector() * jitter
		end
		segment(
			prev,
			point,
			width * (1 - i * 0.085),
			color or (if i % 2 == 0 then CORE else BLUE),
			0.06
		)
		prev = point
	end
end

-- Bolts wrapping `anchor` for `seconds`: arcs around the body plus strikes into the ground.
function Lightning.Aura(anchor: BasePart, seconds: number, radius: number, groundDrop: number)
	local scale = (Players.LocalPlayer:GetAttribute("FxScale") :: number?) or 1
	local light = Instance.new("PointLight")
	light.Color = BLUE
	light.Brightness = 1.5
	light.Range = radius * 3
	light.Parent = anchor
	Debris:AddItem(light, seconds)
	task.spawn(function()
		local started = os.clock()
		while os.clock() - started < seconds and anchor.Parent do
			local grow = 0.5 + 0.5 * math.min(1, (os.clock() - started) / seconds)
			local at = anchor.Position
			for _ = 1, math.max(2, math.floor(11 * grow * scale)) do
				local a = rng:NextUnitVector() * radius * (0.6 + 0.4 * grow)
				local b = a + rng:NextUnitVector() * radius * 1.3 + Vector3.new(0, radius * 0.35, 0)
				Lightning.Bolt(at + a, at + b, 0.26 * grow, radius * 0.17)
			end
			if groundDrop > 0 then
				local angle = rng:NextNumber(0, math.pi * 2)
				local reach = rng:NextNumber(radius, radius * 2.2) * grow
				local foot = at - Vector3.new(0, groundDrop, 0)
				Lightning.Bolt(
					foot,
					foot + Vector3.new(math.cos(angle) * reach, 0.1, math.sin(angle) * reach),
					0.18,
					0.7
				)
			end
			task.wait(0.045)
		end
	end)
end

return Lightning
