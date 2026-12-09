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
function Lightning.Bolt(
	from: Vector3,
	to: Vector3,
	width: number,
	jitter: number,
	color: Color3?,
	life: number?
)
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
			life or 0.06
		)
		prev = point
	end
end

-- A few arcs wrapping `anchor` for up to `seconds`. Returns a function that switches it off early.
function Lightning.Aura(anchor: BasePart, seconds: number, radius: number): () -> ()
	local on = true
	local scale = (Players.LocalPlayer:GetAttribute("FxScale") :: number?) or 1
	local light = Instance.new("PointLight")
	light.Color = BLUE
	light.Brightness = 0.8
	light.Range = radius * 3
	light.Parent = anchor
	Debris:AddItem(light, seconds)
	task.spawn(function()
		local started = os.clock()
		while on and os.clock() - started < seconds and anchor.Parent do
			local grow = 0.5 + 0.5 * math.min(1, (os.clock() - started) / seconds)
			local at = anchor.Position
			for _ = 1, math.max(1, math.floor(4 * grow * scale)) do
				local a = rng:NextUnitVector() * radius
				local b = a + rng:NextUnitVector() * radius * 0.8
				Lightning.Bolt(at + a, at + b, 0.14 * grow, radius * 0.12)
			end
			task.wait(0.07)
		end
	end)
	return function()
		on = false
		light:Destroy()
	end
end

return Lightning
