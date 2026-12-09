--!strict
-- Speed's transformation: red and black lightning bursting out of his own body, and a heartbeat flashes him white faster
-- and faster until the pop. Cosmetic and local.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ImpactFrame = require(script.Parent.ImpactFrame).For("red_black") -- unthemed: the red and black frames
local TexFx = require(script.Parent.TexFx)
local Ids = require(ReplicatedStorage:WaitForChild("Shared").Cosmetics.AssetIds).Textures

local player = Players.LocalPlayer
local rng = Random.new()
local RED = Color3.fromRGB(255, 20, 45)
local BLACK = Color3.fromRGB(2, 0, 3)
local WHITE = Color3.new(1, 1, 1)

-- seconds between beats at the start and the end. The floor keeps the white flash at about three a second at most.
local SLOW_BEAT, FAST_BEAT = 0.8, 0.34

local function painter(folder: Folder)
	local function part(size: Vector3, color: Color3, transparency: number): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Transparency = transparency
		p.Size = size
		p.Parent = folder
		return p
	end

	-- ── lightning: a sharp forked path, drawn as a bright core over a wider rim of the other colour ──
	local function segment(a: Vector3, b: Vector3, width: number, color: Color3, life: number)
		local p = part(Vector3.new(width, width, (b - a).Magnitude + width * 0.6), color, 0)
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
		Debris:AddItem(p, life)
	end
	local function zap(from: Vector3, to: Vector3, size: number, color: Color3, life: number)
		local cam = Workspace.CurrentCamera
		local eye = if cam then cam.CFrame.Position else from
		local width = size * 0.055
		local rim = if color == BLACK then RED else BLACK
		local length = (to - from).Magnitude
		local function draw(a: Vector3, b: Vector3, w: number, joints: number, sway: number)
			local prev = a
			for n = 1, joints do
				local point = a:Lerp(b, n / joints)
				if n < joints then
					point += rng:NextUnitVector() * sway
				end
				local thin = w * (1 - 0.7 * (n - 1) / joints)
				segment(prev, point, thin, color, life)
				-- the rim sits just behind the core as seen by the camera, so it shows on both sides of it
				local back = ((prev + point) / 2 - eye).Unit * thin
				segment(prev + back, point + back, thin * 2.3, rim, life)
				prev = point
				if w == width and n == math.floor(joints / 2) then
					draw(
						point,
						point + (b - a) * 0.3 + rng:NextUnitVector() * length * 0.25,
						w * 0.55,
						3,
						sway * 0.7
					)
				end
			end
		end
		draw(from, to, width, 6, length * 0.09)
	end

	return part, zap
end

local AwakenStorm = {}

-- The finale: one giant bolt into him, then hollow rings of lightning sweeping out over a wide radius.
function AwakenStorm.Finale(
	root: BasePart,
	groundY: number,
	seconds: number,
	model: Model
): () -> ()
	model:SetAttribute("HairMoment", true) -- the heartbeat's body flash holds off so the hair can be seen
	local calm = player:GetAttribute("ReducedFlashing") == true
	local scale = (player:GetAttribute("FxScale") :: number?) or 1
	local home = Vector3.new(root.Position.X, groundY, root.Position.Z)
	local folder = Instance.new("Folder")
	folder.Name = "AwakenFinale"
	folder.Parent = Workspace
	local part, zap = painter(folder)

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Brightness = if calm then -0.1 else 0.3
	cc.Parent = Lighting
	TweenService:Create(cc, TweenInfo.new(0.35), {
		Brightness = -0.16,
		Contrast = 0.3,
		TintColor = Color3.fromRGB(235, 205, 220),
	}):Play()

	local light = part(Vector3.one, WHITE, 1)
	light.Position = root.Position + Vector3.new(0, 4, 0)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 220, 230)
	glow.Brightness = if calm then 3 else 8
	glow.Range = 60
	glow.Parent = light

	local function bolt(width: number, life: number)
		local top = home + Vector3.new(rng:NextNumber(-8, 8), 140, rng:NextNumber(-8, 8))
		zap(top, root.Position, width, RED, life)
		zap(top + Vector3.new(3, 0, 2), root.Position, width * 0.6, BLACK, life)
		zap(top, root.Position, width * 0.4, WHITE, life)
	end
	bolt(50, 0.45)
	for i, size in { 40, 80, 130 } do
		task.delay((i - 1) * 0.12, function()
			TexFx.Shockwave(home, size, if i == 2 then BLACK else RED, 0.7)
		end)
	end
	TexFx.Burst(root.Position, 34, WHITE, 0.4)
	TexFx.Smoke(home + Vector3.new(0, 1, 0), 5, WHITE, 6)

	local started = os.clock()
	local nextRing, nextStrike = 0, 0.35
	local conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - started
		if t >= seconds - 0.6 then
			return
		end
		if t >= nextRing then
			nextRing = t + 0.07
			local grow = math.min(t / 2, 1)
			-- hollow circles: only the rim is drawn, each at its own height and turning its own way
			for i, def in { { 10, 1, 3 }, { 26, 0.6, -2 }, { 48, 0.4, 1.4 } } do
				local radius = def[1] * (0.45 + 0.55 * grow)
				local count = math.max(8, math.round((8 + i * 5) * scale))
				local color = if i == 2 then BLACK else RED
				local function at(n: number): Vector3
					local a = n / count * math.pi * 2 + t * def[3]
					local r = radius + rng:NextNumber(-1.2, 1.2)
					return home
						+ Vector3.new(
							math.cos(a) * r,
							def[2] + rng:NextNumber(0, 1.2),
							math.sin(a) * r
						)
				end
				for n = 1, count do
					if rng:NextNumber() < 0.8 then
						zap(at(n - 1), at(n), 4 + i * 2, color, 0.09)
					end
				end
			end
		end
		-- nothing strikes him while the camera is on his hair
		if t >= nextStrike and (t < 0.5 or t > 2.7) then
			nextStrike = t + 0.45
			bolt(12, 0.14)
		end
	end)

	local function stop()
		model:SetAttribute("HairMoment", nil)
		conn:Disconnect()
		cc:Destroy()
		folder:Destroy()
	end
	task.delay(seconds - 0.6, function()
		if cc.Parent then
			TweenService
				:Create(cc, TweenInfo.new(0.6), { Brightness = 0, Contrast = 0, TintColor = WHITE })
				:Play()
		end
	end)
	task.delay(seconds, stop)
	return stop
end

function AwakenStorm.Start(
	root: BasePart,
	groundY: number,
	seconds: number,
	mine: boolean,
	onBeat: ((strength: number) -> ())?
): () -> ()
	local model = root.Parent :: Model
	local on = true
	local calm = player:GetAttribute("ReducedFlashing") == true
	local scale = (player:GetAttribute("FxScale") :: number?) or 1
	local home = Vector3.new(root.Position.X, groundY, root.Position.Z)

	local folder = Instance.new("Folder")
	folder.Name = "AwakenStorm"
	folder.Parent = Workspace
	local extras: { Instance } = {}

	local part, zap = painter(folder)

	-- ── painted spike burst, drawn behind him ──
	local function spikes(at: Vector3, studs: number, color: Color3)
		local anchor = part(Vector3.one * 0.05, color, 1)
		anchor.Position = at
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(studs * 0.4, studs * 0.4)
		gui.LightInfluence = 0
		gui.Brightness = 3
		gui.Adornee = anchor
		gui.Parent = anchor
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = Ids.Spikes
		image.ImageColor3 = color
		image.Rotation = rng:NextNumber(0, 360)
		image.Parent = gui
		local info = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		TweenService:Create(gui, info, { Size = UDim2.fromScale(studs, studs) }):Play()
		TweenService:Create(
			image,
			TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ ImageTransparency = 1 }
		):Play()
		Debris:AddItem(anchor, 0.3)
	end

	-- ── body: a red rim that keeps his silhouette readable, flashing white on each beat ──
	local flash = Instance.new("Highlight")
	flash.FillColor = WHITE
	flash.OutlineColor = RED
	flash.FillTransparency = 1
	flash.OutlineTransparency = 0
	flash.DepthMode = Enum.HighlightDepthMode.Occluded
	flash.Parent = model
	table.insert(extras, flash)
	local glow = Instance.new("PointLight")
	glow.Color = RED
	glow.Range = 45
	glow.Brightness = 2
	glow.Parent = root
	table.insert(extras, glow)
	local tint: ColorCorrectionEffect? = nil
	if mine and not calm then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Parent = Lighting
		tint = cc
		table.insert(extras, cc)
	end

	-- direction from the camera through him, so big things sit behind him instead of over him
	local function behind(): Vector3
		local cam = Workspace.CurrentCamera
		local away = if cam then root.Position - cam.CFrame.Position else Vector3.zAxis
		away = Vector3.new(away.X, 0, away.Z)
		return if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
	end

	local circles: { Part } = {}
	for i, def in { { 13, RED }, { 19, BLACK } } do
		local p = part(Vector3.new(def[1] :: number, 0.05, def[1] :: number), RED, 1)
		local decal = Instance.new("Decal")
		decal.Texture = Ids.Shockwave
		decal.Color3 = def[2] :: Color3
		decal.Face = Enum.NormalId.Top
		decal.Parent = p
		p.CFrame = CFrame.new(home + Vector3.new(0, 0.2 + i * 0.05, 0))
		circles[i] = p
	end
	local function growCircles(count: number)
		for i, p in circles do
			local size = (if i == 1 then 11 else 16) + count * (if i == 1 then 2.4 else 3.2)
			TweenService:Create(
				p,
				TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = Vector3.new(size, 0.05, size) }
			):Play()
		end
	end

	local beats = 0
	local startedAt = os.clock()
	local function beat(k: number, interval: number)
		beats += 1
		growCircles(beats)
		local chest = root.Position + Vector3.new(0, 1, 0)
		-- faint while he collapses laughing so you can see him; full white once he is down
		local early = (os.clock() - startedAt) / seconds < 0.4
		flash.FillTransparency = if calm then 0.65 elseif early then 0.7 else 0
		flash.Enabled = model:GetAttribute("HairMoment") ~= true
		TweenService:Create(
			flash,
			TweenInfo.new(interval * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ FillTransparency = 1 }
		):Play()
		glow.Brightness = 9
		TweenService:Create(glow, TweenInfo.new(interval * 0.8), { Brightness = 2 }):Play()
		TexFx.Shockwave(home, 18 + 14 * k, if beats % 2 == 0 then BLACK else RED, 0.5)
		TexFx.Shockwave(home, 12 + 8 * k, RED, 0.35)
		TexFx.Burst(chest + behind() * 3, 8 + 8 * k, RED, 0.35)
		TexFx.Glint(chest - behind() * 3, 8 + 16 * k, RED, 0.22)
		spikes(chest + behind() * 5, 11 + 9 * k, if beats % 2 == 0 then BLACK else RED)
		-- one bolt comes down right on him, with a ring at the point it hits
		local torso = model:FindFirstChild("UpperTorso") :: BasePart?
		local on_him = if torso then torso.Position else root.Position
		local sky = on_him + Vector3.new(rng:NextNumber(-5, 5), 30, rng:NextNumber(-5, 5))
		zap(sky, on_him, 7 + 3 * k, if beats % 2 == 0 then BLACK else RED, 0.2)
		TexFx.Smoke(home + Vector3.new(0, 1, 0), 3 + 2 * k, WHITE, 4)
		-- lightning bursting out of him, reaching further each beat
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
			local reach = 6 + beats * 0.8
			local tip = on_him
				+ Vector3.new(math.cos(a) * reach, rng:NextNumber(0, 6), math.sin(a) * reach)
			zap(on_him, tip, 4 + 2 * k, if i % 2 == 0 then BLACK else RED, 0.18)
		end
		local cc = tint
		if cc then
			cc.Contrast = 0.35
			cc.Saturation = 0.25
			TweenService
				:Create(cc, TweenInfo.new(interval * 0.6), { Contrast = 0.08, Saturation = 0 })
				:Play()
		end
		local s = Instance.new("Sound")
		s.SoundId = "rbxasset://sounds/bass.wav"
		s.Volume = 1.2 + k
		s.PlaybackSpeed = 0.55 + 0.25 * k
		s.Parent = root
		s:Play()
		Debris:AddItem(s, 1.5)
		if onBeat then
			onBeat(k)
		end
	end

	local function finish()
		if not on then
			return
		end
		on = false
		folder:Destroy()
		for _, inst in extras do
			inst:Destroy()
		end
	end

	local started = os.clock()
	local nextBeat, nextArc = 0, 0
	local impacts = { 0.02, 0.5, 0.93 } -- full-screen impact frames: opening, halfway, right before the pop
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - started
		if not on or not root.Parent or t >= seconds then
			conn:Disconnect()
			finish()
			return
		end
		local k = t / seconds
		local center = root.Position

		if impacts[1] and k >= impacts[1] then
			table.remove(impacts, 1)
			if mine then
				ImpactFrame.Flash(0.22, nil, model)
				TexFx.SpeedLines(RED, 0.6)
			end
		end

		for i, p in circles do
			p.CFrame = CFrame.new(p.Position)
				* CFrame.Angles(0, t * (if i == 1 then 4 else -2.5), 0)
		end

		if t >= nextArc and model:GetAttribute("HairMoment") ~= true then
			nextArc = t + 0.08
			local chest = model:FindFirstChild("UpperTorso") :: BasePart?
			local from = if chest then chest.Position else center
			-- short red and black arcs crawling right on him
			for i = 1, math.max(2, math.round((3 + 2 * k) * scale)) do
				local a = from + rng:NextUnitVector() * rng:NextNumber(0.8, 2.2)
				local b = from + rng:NextUnitVector() * rng:NextNumber(2, 3.5 + k)
				zap(a, b, 2.2 + k, if i % 2 == 0 then BLACK else RED, 0.1)
			end
			for i = 1, 2 do
				local dir = rng:NextUnitVector()
				dir = Vector3.new(dir.X, math.abs(dir.Y), dir.Z).Unit
				zap(
					from,
					from + dir * rng:NextNumber(5, 8 + 6 * k),
					2.8 + k,
					if i == 1 then BLACK else RED,
					0.11
				)
			end
			-- a circle of lightning running round him on the floor
			local radius = 5.5 + beats * 0.9
			local turn = t * 5
			for i = 0, 2 do
				local a0 = turn + i * math.pi * 2 / 3
				for step = 0, 2 do
					local p0 = home
						+ Vector3.new(math.cos(a0 + step * 0.35), 0, math.sin(a0 + step * 0.35))
							* radius
					local p1 = home
						+ Vector3.new(
								math.cos(a0 + (step + 1) * 0.35),
								0,
								math.sin(a0 + (step + 1) * 0.35)
							)
							* radius
					zap(
						p0 + Vector3.new(0, 0.5, 0),
						p1 + Vector3.new(0, 0.5, 0),
						3,
						if i == 1 then BLACK else RED,
						0.1
					)
				end
			end
		end
		if t >= nextBeat then
			local interval = SLOW_BEAT + (FAST_BEAT - SLOW_BEAT) * k
			nextBeat = t + interval
			beat(k, interval)
		end
	end)
	return finish
end

return AwakenStorm
