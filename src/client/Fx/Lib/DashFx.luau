--!strict
-- Dash presentation: thin white speed lines, ground dust and a wind sound. Pooled parts, no per-dash allocation
-- after warm-up. Reads the local player's "FxScale" setting (0..1) to thin or disable the lines.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local DashFx = {}

local folder = Instance.new("Folder")
folder.Name = "DashFx"
folder.Parent = Workspace

local POOL_MAX = 60
local free: { Part } = {}
local made = 0

local function take(): Part?
	local p = table.remove(free)
	if p then
		return p
	end
	if made >= POOL_MAX then
		return nil
	end
	made += 1
	p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function give(p: Part)
	p.Parent = nil
	table.insert(free, p)
end

local function scale(): number
	local v = player:GetAttribute("FxScale")
	return if type(v) == "number" then math.clamp(v, 0, 1) else 1
end

local rng = Random.new()

local function streak(root: BasePart, dir: Vector3)
	local p = take()
	if not p then
		return
	end
	local right = dir:Cross(Vector3.yAxis)
	-- a ring around the body, never across the middle of the screen
	local side = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(1.3, 3.2)
	local pos = root.Position
		+ right * side
		+ Vector3.new(0, rng:NextNumber(-2, 2.2), 0)
		- dir * rng:NextNumber(0, 3)
	local len = rng:NextNumber(3, 6)
	p.Material = Enum.Material.Neon
	p.Color = Color3.new(1, 1, 1)
	p.Shape = Enum.PartType.Block
	p.Size = Vector3.new(0.07, 0.07, len)
	p.CFrame = CFrame.lookAt(pos, pos + dir)
	p.Transparency = 0.25
	p.Parent = folder
	local t = TweenService:Create(p, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
		CFrame = CFrame.lookAt(pos - dir * 3, pos),
		Size = Vector3.new(0.02, 0.02, len * 0.5),
		Transparency = 1,
	})
	t.Completed:Once(function()
		give(p)
	end)
	t:Play()
end

function DashFx.Dust(pos: Vector3, dir: Vector3, count: number)
	for _ = 1, math.ceil(count * scale()) do
		local p = take()
		if not p then
			return
		end
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.fromRGB(205, 205, 210)
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * rng:NextNumber(0.7, 1.2)
		p.CFrame = CFrame.new(
			pos + Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0, 0.4), rng:NextNumber(-1, 1))
		)
		p.Transparency = 0.55
		p.Parent = folder
		local t = TweenService:Create(p, TweenInfo.new(0.35, Enum.EasingStyle.Quad), {
			Position = p.Position - dir * rng:NextNumber(1, 3) + Vector3.new(0, 0.8, 0),
			Size = p.Size * 2.2,
			Transparency = 1,
		})
		t.Completed:Once(function()
			give(p)
		end)
		t:Play()
	end
end

local function wind(root: BasePart, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxasset://sounds/swordlunge.wav" -- built-in placeholder until a licensed whoosh is chosen
	s.Volume = 0.4
	s.PlaybackSpeed = pitch
	s.RollOffMaxDistance = 90
	s.SoundGroup = SoundService:FindFirstChild("SFX") :: SoundGroup?
	s.PlayOnRemove = false
	s.Parent = root
	s.Ended:Once(function()
		s:Destroy()
	end)
	s:Play()
end

-- Emits lines for `duration` seconds while `alive` stays true.
function DashFx.Play(root: BasePart, dir: Vector3, duration: number, alive: (() -> boolean)?)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	flat = flat.Unit
	wind(root, 1.35)
	DashFx.Dust(root.Position - Vector3.new(0, 2.7, 0), flat, 5)
	local t = 0
	local carry = 0
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt)
		t += dt
		if t > duration or not root.Parent or (alive and not alive()) then
			conn:Disconnect()
			return
		end
		carry += dt * 55 * scale() -- lines per second, frame-rate independent
		while carry >= 1 do
			carry -= 1
			streak(root, flat)
		end
	end)
end

return DashFx
