--!strict
-- Kai awakened-moveset presentation: FIREWORK FRENZY, 100-HOUR MARATHON, DANCE DOMAIN, CHAT, CLIP THAT!
-- Cosmetic only. The server owns every damage tick, capture, release, death and respawn; each effect here is built
-- from a server Fx event, owned by a per-caster scope (KaiFx.Scope) and destroyed on End/Abort/death/AwakenEnd, with
-- watchdogs on everything that touches a camera, a transparency or an animation.
--   Fx "Ability"(model, id, phase, ...)  ids: firework_frenzy, hundred_hour_marathon, dance_domain, chat_clip_that
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local Lib = script.Parent:WaitForChild("Lib")
local KaiFx = require(Lib:WaitForChild("KaiFx") :: ModuleScript) :: any
local DebrisPool = require(Lib:WaitForChild("DebrisPool") :: ModuleScript) :: any
local ImpactFrame = require(Lib:WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("kai_cenat")

local player = Players.LocalPlayer
local rng = Random.new()
local PURPLE, BLUE, GOLD, PINK = KaiFx.PURPLE, KaiFx.BLUE, KaiFx.GOLD, KaiFx.PINK
local BEAT = 60 / Config.Kai.Awakening.Bpm
local BAR = BEAT * 4
local RAINBOW = {
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(255, 190, 60),
	Color3.fromRGB(90, 255, 140),
	Color3.fromRGB(70, 170, 255),
	Color3.fromRGB(190, 90, 255),
	Color3.fromRGB(255, 100, 200),
}
local crackGroup = DebrisPool.NewGroup(28)

local function part(model: Model, name: string): BasePart?
	local p = model:FindFirstChild(name)
	return if p and p:IsA("BasePart") then p else nil
end
local function isMine(model: Model): boolean
	return model == player.Character
end
local function plain(
	size: Vector3,
	color: Color3,
	cf: CFrame,
	mat: Enum.Material?,
	parent: Instance?
): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Size, p.Color, p.CFrame = size, color, cf
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Parent = parent or KaiFx.Folder
	return p
end
local function weld(a: BasePart, b: BasePart, c0: CFrame)
	b.Anchored = false
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0 = a, b, c0
	w.Parent = b
end
-- Fires fn(beatIndex) on every beat until the scope is cleaned.
local function onBeat(key: Instance, fn: (number) -> ())
	local s = KaiFx.Scope(key)
	local last = -1
	table.insert(
		s.Conns,
		RunService.Heartbeat:Connect(function()
			local i = math.floor(Workspace:GetServerTimeNow() / BEAT)
			if i ~= last then
				last = i
				fn(i)
			end
		end)
	)
end

local handlers: { [string]: (model: Model, phase: string, ...any) -> () } = {}

-- ═════════════════════════ FIREWORK FRENZY ═════════════════════════
handlers.firework_frenzy = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	if phase == "Reveal" then
		local pile, radius = ...
		local p = pile :: Vector3
		KaiFx.Play(model, "FireworkNotice", 1, 0.05)
		-- the pile: a heap of fictional, stylised firework tubes (cosmetic, anchored, capped)
		for i = 1, 14 do
			local c = RAINBOW[(i % #RAINBOW) + 1]
			local tube = plain(
				Vector3.new(0.7, rng:NextNumber(2.6, 4.2), 0.7),
				c,
				CFrame.new(p + Vector3.new(rng:NextNumber(-3, 3), 1.3, rng:NextNumber(-3, 3)))
					* CFrame.Angles(
						rng:NextNumber(-0.6, 0.6),
						rng:NextNumber(0, 6),
						rng:NextNumber(-0.6, 0.6)
					),
				Enum.Material.Neon,
				KaiFx.Folder
			)
			tube.Shape = Enum.PartType.Cylinder
			tube.Size = Vector3.new(rng:NextNumber(2.6, 4.2), 0.8, 0.8)
			KaiFx.Own(model, tube)
		end
		KaiFx.Own(model, KaiFx.Telegraph(p, radius :: number, GOLD, 1.3)) -- the area that is about to blow
		KaiFx.Own(
			model,
			KaiFx.Telegraph(p, (radius :: number) * 0.55, Color3.fromRGB(255, 80, 80), 1.3)
		)
		KaiFx.Sound("Stage", p, 1, 1.3, 2)
		if root then
			KaiFx.Sound("VoiceFireworkPanic", root, 1, 1, 3)
		end
	elseif phase == "Panic" then
		KaiFx.Stop(model, "FireworkNotice", 0.05)
		KaiFx.Play(model, "FireworkPanic", 1, 0.06)
		if isMine(model) then
			ImpactFrame.FovPunch(7, 0.45) -- the camera briefly follows the run
		end
	elseif phase == "Launch" then
		local p = (...) :: Vector3
		KaiFx.Stop(model, "FireworkPanic", 0.15)
		for i = 1, 6 do -- rockets: neon streaks with a trail going up, popping into coloured bursts
			local c = RAINBOW[i]
			local r = plain(
				Vector3.new(0.5, 1.6, 0.5),
				c,
				CFrame.new(p + Vector3.new(rng:NextNumber(-3, 3), 1, rng:NextNumber(-3, 3))),
				Enum.Material.Neon
			)
			local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
			a0.Position, a1.Position = Vector3.new(0, 0.8, 0), Vector3.new(0, -0.8, 0)
			a0.Parent, a1.Parent = r, r
			local tr = Instance.new("Trail")
			tr.Attachment0, tr.Attachment1 = a0, a1
			tr.Lifetime = 0.5
			tr.Color = ColorSequence.new(c, GOLD)
			tr.LightEmission = 1
			tr.Transparency = NumberSequence.new(0, 1)
			tr.Parent = r
			local top = r.Position
				+ Vector3.new(
					rng:NextNumber(-12, 12),
					rng:NextNumber(22, 34),
					rng:NextNumber(-12, 12)
				)
			TweenService:Create(
				r,
				TweenInfo.new(0.7 + i * 0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Position = top }
			):Play()
			task.delay(0.7 + i * 0.05, function()
				KaiFx.Burst(top, c, 16, 30, 0.9, 0.9)
				KaiFx.Sound("FireworkBoom", top, 0.5, 1.2 + 0.1 * i, 2)
			end)
			Debris:AddItem(r, 1.0 + i * 0.05)
		end
		KaiFx.Sound("FireworkLaunch", p, 1, 1, 2)
	elseif phase == "Blast" then
		local i, at, radius, final = ...
		local p = at :: Vector3
		local k = DebrisPool.ViewerFactor(p, 40, 140, 0.4)
		for n = 1, if final then 5 else 2 do
			KaiFx.Burst(
				p + Vector3.new(rng:NextNumber(-3, 3), 2 + n * 2, rng:NextNumber(-3, 3)),
				RAINBOW[((i :: number) + n) % #RAINBOW + 1],
				math.floor((if final then 40 else 22) * k),
				if final then 60 else 34,
				1.1,
				1.0
			)
		end
		KaiFx.Ring(
			p,
			radius :: number,
			RAINBOW[(i :: number) % #RAINBOW + 1],
			if final then 0.9 else 0.5,
			0.1,
			if final then 0.5 else 0.3
		)
		DebrisPool.Dust(
			p,
			if final then 9 else 4,
			math.floor((if final then 26 else 10) * k),
			Color3.fromRGB(150, 140, 160)
		) -- smoke
		KaiFx.Sound(
			if final then "FireworkFinal" else "FireworkBoom",
			p,
			if final then 1.2 else 0.9,
			0.9 + 0.05 * (i :: number),
			3
		)
		KaiFx.Shake(p, if final then 3.4 else 1.2, 110) -- localized: scales with distance
		if final then
			KaiFx.Fragments(p + Vector3.new(0, 2, 0), GOLD, 12, 22, 1.0)
			KaiFx.Flash(GOLD, 0.2, 0.25)
			DebrisPool.Disc(p, 10, 0.15, 5, Color3.fromRGB(40, 28, 60))
			for n = 1, math.floor(7 * k + 0.5) do
				DebrisPool.Crack(crackGroup, {
					Origin = p,
					Angle = n * 0.9,
					Length = rng:NextNumber(6, 12),
					Speed = 60,
					Width = 0.5,
					Life = 3.5,
				})
			end
			KaiFx.Cleanup(model) -- the pile is spent
		end
	elseif phase == "Celebrate" then
		KaiFx.Stop(model, "FireworkPanic", 0.1)
		KaiFx.Play(model, "FireworkCelebrate", 1, 0.08)
	elseif phase == "End" then
		KaiFx.Stop(model, "FireworkPanic", 0.1)
		KaiFx.Cleanup(model)
	end
end

-- ═════════════════════════ 100-HOUR MARATHON ═════════════════════════
local STEEL = Color3.fromRGB(96, 104, 124)
local TRIM = Color3.fromRGB(210, 170, 70)
local function dressArmor(model: Model)
	local function add(onto: string, size: Vector3, color: Color3, c0: CFrame, mat: Enum.Material?)
		local host = part(model, onto)
		if host then
			local p = plain(size, color, host.CFrame * c0, mat or Enum.Material.Metal, model)
			p.Name = "KaiArmor"
			weld(host, p, c0)
			KaiFx.Own(model, p)
		end
	end
	add("UpperTorso", Vector3.new(2.3, 1.9, 1.3), STEEL, CFrame.new(0, 0, -0.1)) -- chestplate
	add("UpperTorso", Vector3.new(2.1, 0.25, 1.35), TRIM, CFrame.new(0, 0.6, -0.1))
	add("RightUpperArm", Vector3.new(1.35, 0.8, 1.35), STEEL, CFrame.new(0, 0.5, 0)) -- shoulder plates
	add("LeftUpperArm", Vector3.new(1.35, 0.8, 1.35), STEEL, CFrame.new(0, 0.5, 0))
	add("RightLowerArm", Vector3.new(1.15, 1.1, 1.15), STEEL, CFrame.new(0, 0, 0)) -- gauntlets
	add("LeftLowerArm", Vector3.new(1.15, 1.1, 1.15), STEEL, CFrame.new(0, 0, 0))
	add("RightFoot", Vector3.new(1.3, 0.9, 1.7), STEEL, CFrame.new(0, 0.2, -0.1)) -- heavy boots
	add("LeftFoot", Vector3.new(1.3, 0.9, 1.7), STEEL, CFrame.new(0, 0.2, -0.1))
	add("Head", Vector3.new(1.45, 0.45, 1.45), STEEL, CFrame.new(0, 0.7, 0)) -- open-faced helmet cap: face stays visible
	add("Head", Vector3.new(0.18, 0.5, 1.5), TRIM, CFrame.new(0, 1.0, 0))
	-- the sword: original oversized blade with a gold guard
	local hand = part(model, "RightHand")
	if hand then
		local grip = plain(
			Vector3.new(0.35, 1.5, 0.35),
			Color3.fromRGB(70, 40, 30),
			hand.CFrame,
			Enum.Material.Wood,
			model
		)
		grip.Name = "KaiSword"
		weld(hand, grip, CFrame.new(0, 0, -0.2) * CFrame.Angles(math.rad(-90), 0, 0))
		local guard =
			plain(Vector3.new(2.2, 0.35, 0.5), TRIM, grip.CFrame, Enum.Material.Metal, model)
		weld(grip, guard, CFrame.new(0, 0.85, 0))
		local blade = plain(
			Vector3.new(0.7, 8.5, 0.22),
			Color3.fromRGB(200, 210, 230),
			grip.CFrame,
			Enum.Material.Metal,
			model
		)
		weld(grip, blade, CFrame.new(0, 5.2, 0))
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, -4, 0), Vector3.new(0, 4.2, 0)
		a0.Parent, a1.Parent = blade, blade
		local tr = Instance.new("Trail")
		tr.Name = "KaiSwordTrail"
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Lifetime = 0.22
		tr.Enabled = false
		tr.LightEmission = 0.8
		tr.Color = ColorSequence.new(PURPLE, GOLD)
		tr.Transparency = NumberSequence.new(0.2, 1)
		tr.Parent = blade
		for _, p in { grip, guard, blade } do
			KaiFx.Own(model, p)
		end
	end
	KaiFx.Burst(
		(part(model, "UpperTorso") or part(model, "HumanoidRootPart") :: BasePart).Position,
		GOLD,
		22,
		20,
		0.7,
		0.6
	)
end
local function swordTrail(model: Model, on: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("Trail") and d.Name == "KaiSwordTrail" then
			d.Enabled = on
		end
	end
end

handlers.hundred_hour_marathon = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	if phase == "Armor" then
		dressArmor(model)
		KaiFx.Play(model, "MarathonArmor", 1, 0.06)
		if root then
			KaiFx.Sound("ArmorUp", root, 1.2, 0.7, 3) -- exaggerated fantasy sting (placeholder)
			KaiFx.Flash(GOLD, 0.1, 0.2)
		end
	elseif phase == "Swing" then
		local n = (...) :: number
		KaiFx.Play(model, if n == 1 then "MarathonSwing1" else "MarathonSwing2", 1, 0.03)
		swordTrail(model, true)
		task.delay(if n == 1 then 0.45 else 0.55, function()
			swordTrail(model, false)
		end)
		if root then
			local at = root.Position + root.CFrame.LookVector * 7
			task.delay(if n == 1 then 0.35 else 0.55, function()
				KaiFx.Sound("SwordSwing", root, 1, 0.9 + 0.1 * n, 1.5)
				KaiFx.Sound("SwordHit", at, 1, 1, 1.5)
				KaiFx.Burst(at, GOLD, 12, 26, 0.7, 0.4)
				KaiFx.Shake(at, 0.6 + 0.4 * n, 70)
			end)
		end
	elseif phase == "Roll" then
		KaiFx.Play(model, "MarathonRoll", 1, 0.03)
		if root then
			DebrisPool.Dust(root.Position - Vector3.new(0, 2.5, 0), 3, 8)
		end
	elseif phase == "SlamWarn" then
		local center, radius, secs = ...
		KaiFx.Own(
			model,
			KaiFx.Telegraph(
				center :: Vector3,
				radius :: number,
				Color3.fromRGB(255, 170, 60),
				secs :: number
			)
		)
		KaiFx.Play(model, "MarathonSlamUp", 1, 0.05)
		if isMine(model) then
			ImpactFrame.FovPunch(-8, 0.5) -- camera emphasises the sword silhouette
		end
	elseif phase == "Slam" then
		local impact, look, radius = ...
		local p = impact :: Vector3
		KaiFx.Play(model, "MarathonSlamDown", 1, 0.02)
		local f = DebrisPool.ViewerFactor(p, 40, 140, 0.4)
		KaiFx.Ring(p, radius :: number, GOLD, 0.7, 0.1, 0.5)
		KaiFx.Ring(p, (radius :: number) * 0.6, PURPLE, 0.5)
		DebrisPool.Disc(p, 6, 0.1, 6, Color3.fromRGB(40, 28, 60)) -- crater
		DebrisPool.Dust(p, 6, math.floor(20 * f))
		local yaw = math.atan2(-(look :: Vector3).X, -(look :: Vector3).Z)
		for n = 1, math.floor(8 * f + 0.5) do -- directional ground cracks fanning forward
			DebrisPool.Crack(crackGroup, {
				Origin = p,
				Angle = yaw + (n - 4.5) * 0.28,
				Length = rng:NextNumber(10, 18),
				Speed = 70,
				Width = 0.5,
				Life = 4,
			})
		end
		for n = 1, math.floor(6 * f + 0.5) do
			DebrisPool.Rock(crackGroup, {
				Start = p,
				Delta = (look :: Vector3) * rng:NextNumber(6, 18)
					+ Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6)),
				Peak = rng:NextNumber(5, 10),
				Dur = 0.8,
				Size = rng:NextNumber(1.2, 2.2),
				Rest = 1.2,
			})
			_ = n
		end
		KaiFx.Sound("SlamBig", p, 1.3, 0.9, 3)
		ImpactFrame.At(p + Vector3.new(0, 2, 0), 70, 1.8)
		KaiFx.Shake(p, 3, 110)
		KaiFx.Flash(GOLD, 0.12, 0.2)
	elseif phase == "Unequip" then
		-- armour breaks away in a short burst, sword vanishes; he is back in his awakened look
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and (d.Name == "KaiArmor" or d.Name == "KaiSword") then
				KaiFx.Burst(d.Position, GOLD, 2, 14, 0.5, 0.5)
			end
		end
		KaiFx.Cleanup(model)
	elseif phase == "End" then
		swordTrail(model, false)
		KaiFx.Cleanup(model)
	end
end

-- ═════════════════════════ DANCE DOMAIN ═════════════════════════
local dancers: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function domainClip(model: Model): string
	local id = model:GetAttribute("StreamerId")
	local name = "DomainDance_" .. tostring(id)
	return if require(Shared.Animation.Clips).Defs["kai_cenat_" .. name]
		then name
		else "DomainDance_universal"
end
local function stopDancer(model: Model)
	if dancers[model] then
		dancers[model] = nil
		KaiFx.Stop(model, domainClip(model), 0.15)
		KaiFx.Stop(model, "DomainFinal", 0.1)
	end
end
local function startDancer(model: Model, total: number)
	if
		KaiFx.Dist(
			(part(model, "HumanoidRootPart") or model.PrimaryPart or Workspace.Terrain :: any).Position
		) > 180
	then
		return
	end
	dancers[model] = true
	local t = KaiFx.Play(model, domainClip(model), 1, 0.1)
	if t then
		t.TimePosition = Workspace:GetServerTimeNow() % BAR -- same bar, same server clock: everyone is in sync
	end
	task.delay(total + 1.5, function() -- watchdog: nobody dances forever on this client
		stopDancer(model)
	end)
end

handlers.dance_domain = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	if phase == "Prep" then
		local center, radius = ...
		local c = center :: Vector3
		KaiFx.Play(model, "DomainPrep", 1, 0.08)
		KaiFx.Own(model, KaiFx.Telegraph(c, radius :: number, PURPLE, 1.6)) -- maximum radius indicator
		-- speakers materialise around him (capped at 4)
		for i = 1, 4 do
			local ang = i * math.pi / 2 + math.pi / 4
			local sp = c + Vector3.new(math.cos(ang) * 8, 0, math.sin(ang) * 8)
			local box = plain(
				Vector3.new(3.4, 6, 2.8),
				Color3.fromRGB(24, 20, 40),
				CFrame.lookAt(sp + Vector3.new(0, 3, 0), c + Vector3.new(0, 3, 0))
			)
			box.Transparency = 0.6
			TweenService:Create(box, TweenInfo.new(0.5), { Transparency = 0 }):Play()
			local cone = plain(
				Vector3.new(2.2, 2.2, 0.5),
				if i % 2 == 0 then BLUE else PURPLE,
				box.CFrame * CFrame.new(0, 0.5, -1.45),
				Enum.Material.Neon
			)
			cone.Shape = Enum.PartType.Cylinder
			cone.CFrame = cone.CFrame * CFrame.Angles(0, math.rad(90), 0)
			KaiFx.Own(model, box)
			KaiFx.Own(model, cone)
		end
		KaiFx.Sound("Stage", c, 1, 1, 2)
	elseif phase == "Expand" then
		local center, radius, secs = ...
		local c = center :: Vector3
		-- the dance floor spreads outward: alternating neon rings that grow to full radius with gold accent lines
		local scope = KaiFx.Scope(model)
		local rings: { Part } = {}
		for i = 1, 5 do
			local r = plain(
				Vector3.new(0.25 + i * 0.01, 1, 1),
				if i % 2 == 0 then PURPLE else BLUE,
				CFrame.new(c + Vector3.new(0, 0.15 + i * 0.02, 0))
					* CFrame.Angles(0, 0, math.rad(90)),
				Enum.Material.Neon
			)
			r.Shape = Enum.PartType.Cylinder
			r.Transparency = 0.5 + i * 0.05
			TweenService:Create(
				r,
				TweenInfo.new(secs :: number, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Size = Vector3.new(
						r.Size.X,
						(radius :: number) * 2 * (1 - (i - 1) * 0.17),
						(radius :: number) * 2 * (1 - (i - 1) * 0.17)
					),
				}
			):Play()
			table.insert(rings, r)
			table.insert(scope.Items, r)
		end
		KaiFx.Ring(c, radius :: number, GOLD, secs :: number, 0.05, 0.3)
		onBeat(model, function(i)
			for n, r in rings do
				if r.Parent then
					r.Color = RAINBOW[(i + n) % #RAINBOW + 1]
					r.Transparency = 0.35
					TweenService
						:Create(r, TweenInfo.new(BEAT * 0.9), { Transparency = 0.6 + n * 0.04 })
						:Play()
				end
			end
			if root then
				KaiFx.Sound("DomainPulse", c, 0.6, 1, 1)
			end
		end)
	elseif phase == "Capture" then
		local models, _, duration, finalBeat = ...
		local total = (duration :: number) + (finalBeat :: number)
		startDancer(model, total) -- Kai is the centrepiece
		for _, m in models :: { Instance } do
			if typeof(m) == "Instance" and m:IsA("Model") then
				startDancer(m, total)
			end
		end
		task.delay(duration :: number, function()
			if dancers[model] then
				KaiFx.Stop(model, domainClip(model), 0.05)
				KaiFx.Play(model, "DomainFinal", 1, 0.05)
				for _, m in models :: { Instance } do
					if typeof(m) == "Instance" and m:IsA("Model") and dancers[m] then
						KaiFx.Stop(m, domainClip(m), 0.05)
						KaiFx.Play(m, "DomainFinal", 1, 0.05) -- everyone follows the final synchronized movement
					end
				end
			end
		end)
	elseif phase == "DropOne" then
		local m = ...
		if typeof(m) == "Instance" and m:IsA("Model") then
			stopDancer(m)
		end
	elseif phase == "Shockwave" then
		local center, radius = ...
		local c = center :: Vector3
		KaiFx.Ring(c, radius :: number, PURPLE, 0.8, 0.05, 0.6)
		KaiFx.Ring(c, (radius :: number) * 0.8, BLUE, 0.7, 0.05, 0.4)
		KaiFx.Ring(c, (radius :: number) * 0.6, GOLD, 0.6, 0.05, 0.3)
		KaiFx.Burst(c + Vector3.new(0, 3, 0), Color3.new(1, 1, 1), 36, 46, 0.9, 1.0)
		KaiFx.Burst(c + Vector3.new(0, 3, 0), PINK, 24, 36, 0.8, 0.9)
		KaiFx.Sound("DomainFinal", c, 1.4, 1, 3)
		KaiFx.Shake(c, 3, 120)
		KaiFx.Flash(PURPLE, 0.2, 0.25)
		-- floor lights off, speakers away
		local s = KaiFx.Scope(model)
		for _, i in s.Items do
			if i:IsA("BasePart") then
				TweenService:Create(i, TweenInfo.new(0.5), { Transparency = 1 }):Play()
			end
		end
	elseif phase == "Release" then
		local models = ...
		stopDancer(model)
		for _, m in models :: { Instance } do
			if typeof(m) == "Instance" and m:IsA("Model") then
				stopDancer(m)
			end
		end
	elseif phase == "End" then
		stopDancer(model)
		task.delay(0.6, function()
			KaiFx.Cleanup(model)
		end)
	end
end

-- ═════════════════════════ CHAT, CLIP THAT! ═════════════════════════
local clipUi: ScreenGui? = nil
local chatList: Frame? = nil
local viewers: TextLabel? = nil
local savedLabel: TextLabel? = nil
local clipFrame: Frame? = nil
local captureCam: { Type: Enum.CameraType, Fov: number }? = nil
local uiToken = 0
local CHAT_NAMES = { "viewer_", "xX_", "chatter", "hype", "clip_", "gg_" }
local CHAT_COLORS = {
	Color3.fromRGB(255, 140, 140),
	Color3.fromRGB(140, 200, 255),
	Color3.fromRGB(190, 255, 160),
	Color3.fromRGB(255, 220, 130),
	Color3.fromRGB(220, 170, 255),
}

local function destroyUi()
	uiToken += 1
	if clipUi then
		clipUi:Destroy()
	end
	clipUi, chatList, viewers, savedLabel, clipFrame = nil, nil, nil, nil, nil
end

local function restoreCamera()
	local cam = Workspace.CurrentCamera
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	if cam and captureCam then
		cam.CameraType = Enum.CameraType.Custom
		if hum then
			cam.CameraSubject = hum
		end
		cam.FieldOfView = captureCam.Fov
	end
	captureCam = nil
end

-- A fictional, original streaming overlay: LIVE badge, viewer count, scrolling PREDETERMINED chat (never real chat).
local function buildUi()
	destroyUi()
	local gui = Instance.new("ScreenGui")
	gui.Name = "KaiLivestream"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 35
	gui.Parent = player:WaitForChild("PlayerGui")
	clipUi = gui
	local bars = { 0, 1 } -- letterbox
	for _, b in bars do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, b)
		bar.Position = UDim2.fromScale(0, b)
		bar.Size = UDim2.fromScale(1, 0.07)
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BackgroundTransparency = 0.2
		bar.BorderSizePixel = 0
		bar.Parent = gui
	end
	local live = Instance.new("Frame")
	live.Position = UDim2.new(0, 24, 0.09, 0)
	live.Size = UDim2.fromOffset(170, 34)
	live.BackgroundColor3 = Color3.fromRGB(20, 14, 34)
	live.BackgroundTransparency = 0.15
	live.Parent = gui
	Instance.new("UICorner", live).CornerRadius = UDim.new(0, 8)
	local dot = Instance.new("Frame")
	dot.Position = UDim2.fromOffset(10, 10)
	dot.Size = UDim2.fromOffset(14, 14)
	dot.BackgroundColor3 = Color3.fromRGB(255, 50, 70)
	dot.Parent = live
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
	local lt = Instance.new("TextLabel")
	lt.BackgroundTransparency = 1
	lt.Position = UDim2.fromOffset(32, 0)
	lt.Size = UDim2.fromOffset(46, 34)
	lt.Font = Enum.Font.GothamBlack
	lt.Text = "LIVE"
	lt.TextColor3 = Color3.new(1, 1, 1)
	lt.TextSize = 16
	lt.TextXAlignment = Enum.TextXAlignment.Left
	lt.Parent = live
	local v = Instance.new("TextLabel")
	v.BackgroundTransparency = 1
	v.Position = UDim2.fromOffset(82, 0)
	v.Size = UDim2.fromOffset(84, 34)
	v.Font = Enum.Font.GothamBold
	v.Text = "12.4K"
	v.TextColor3 = Color3.fromRGB(220, 200, 255)
	v.TextSize = 15
	v.TextXAlignment = Enum.TextXAlignment.Left
	v.Parent = live
	viewers = v
	local chat = Instance.new("Frame")
	chat.AnchorPoint = Vector2.new(1, 0.5)
	chat.Position = UDim2.new(1, -20, 0.5, 0)
	chat.Size = UDim2.fromScale(0.22, 0.5)
	chat.BackgroundColor3 = Color3.fromRGB(16, 12, 28)
	chat.BackgroundTransparency = 0.3
	chat.ClipsDescendants = true
	chat.Parent = gui
	Instance.new("UICorner", chat).CornerRadius = UDim.new(0, 10)
	local lay = Instance.new("UIListLayout")
	lay.VerticalAlignment = Enum.VerticalAlignment.Bottom
	lay.Padding = UDim.new(0, 3)
	lay.Parent = chat
	chatList = chat
	local saved = Instance.new("TextLabel")
	saved.AnchorPoint = Vector2.new(0.5, 0.5)
	saved.Position = UDim2.fromScale(0.5, 0.78)
	saved.Size = UDim2.fromScale(0.5, 0.12)
	saved.BackgroundTransparency = 1
	saved.Font = Enum.Font.GothamBlack
	saved.Text = "CLIP SAVED"
	saved.TextScaled = true
	saved.TextColor3 = GOLD
	saved.TextTransparency = 1
	saved.Parent = gui
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Color = Color3.fromRGB(30, 10, 60)
	st.Parent = saved
	savedLabel = saved
	-- clip selection frame (rectangle with handles) that closes in on the target
	local cf = Instance.new("Frame")
	cf.AnchorPoint = Vector2.new(0.5, 0.5)
	cf.Position = UDim2.fromScale(0.5, 0.45)
	cf.Size = UDim2.fromScale(0.9, 0.78)
	cf.BackgroundTransparency = 1
	cf.Visible = false
	cf.Parent = gui
	local cs = Instance.new("UIStroke")
	cs.Thickness = 3
	cs.Color = Color3.new(1, 1, 1)
	cs.Parent = cf
	local timeline = Instance.new("Frame")
	timeline.AnchorPoint = Vector2.new(0.5, 0)
	timeline.Position = UDim2.new(0.5, 0, 1, 10)
	timeline.Size = UDim2.new(1, 0, 0, 16)
	timeline.BackgroundColor3 = Color3.fromRGB(30, 24, 50)
	timeline.Parent = cf
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = PURPLE
	fill.BorderSizePixel = 0
	fill.Parent = timeline
	clipFrame = cf
end

local function pushChat(text: string)
	if not chatList then
		return
	end
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, -10, 0, 22)
	l.Font = Enum.Font.GothamBold
	l.TextSize = 15
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.RichText = true
	local nc = CHAT_COLORS[rng:NextInteger(1, #CHAT_COLORS)]
	l.Text = string.format(
		'<font color="#%s">%s%d</font>: %s',
		nc:ToHex(),
		CHAT_NAMES[rng:NextInteger(1, #CHAT_NAMES)],
		rng:NextInteger(10, 99),
		text
	)
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Parent = chatList
	local kids = chatList:GetChildren()
	local count = 0
	for _, k in kids do
		if k:IsA("TextLabel") then
			count += 1
		end
	end
	if count > 14 then
		for _, k in kids do
			if k:IsA("TextLabel") then
				k:Destroy()
				break
			end
		end
	end
end

local function startChat(seconds: number)
	local token = uiToken
	local lines: { string } = Config.Kai.Clip.ChatLines
	task.spawn(function()
		local t0 = os.clock()
		local n = 0
		while token == uiToken and os.clock() - t0 < seconds do
			pushChat(lines[(n % #lines) + 1])
			n += 1
			if viewers then
				viewers.Text = string.format("%.1fK", 12.4 + n * 0.37)
			end
			task.wait(0.13)
		end
	end)
end

-- Local clone of the victim for the "clip" (parts + animator only; no scripts, no collision, anchored root).
local function cloneForClip(src: Model): Model?
	local oldArchivable = src.Archivable
	src.Archivable = true
	local c = src:Clone()
	src.Archivable = oldArchivable
	if not c then
		return nil
	end
	for _, d in c:GetDescendants() do
		if d:IsA("BaseScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			d.Anchored = d.Name == "HumanoidRootPart"
			d.LocalTransparencyModifier = 0
		end
	end
	c.Name = "KaiClipClone"
	return c
end

local hiddenVictims: { [Model]: boolean } = {}
local function setVictimHidden(model: Model, hide: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = if hide then 1 else 0
		end
	end
	hiddenVictims[model] = if hide then true else nil
end

local function worldFrame(center: Vector3, scope: Instance): { Part }
	local bars: { Part } = {}
	local w, h = 5.5, 8
	local defs = {
		{ Vector3.new(w, 0.25, 0.25), Vector3.new(0, h / 2, 0) },
		{ Vector3.new(w, 0.25, 0.25), Vector3.new(0, -h / 2, 0) },
		{ Vector3.new(0.25, h, 0.25), Vector3.new(w / 2, 0, 0) },
		{ Vector3.new(0.25, h, 0.25), Vector3.new(-w / 2, 0, 0) },
	}
	local cam = Workspace.CurrentCamera
	for _, d in defs do
		local look = if cam
			then Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
			else Vector3.zAxis
		local base = CFrame.lookAt(
			center,
			center + (if look.Magnitude > 0.01 then look.Unit else Vector3.zAxis)
		)
		local b = plain(d[1], Color3.new(1, 1, 1), base * CFrame.new(d[2]), Enum.Material.Neon)
		KaiFx.Own(scope, b)
		table.insert(bars, b)
	end
	return bars
end

local clipRuns: { [Model]: { Victim: Model?, Clone: Model?, Local: boolean } } = setmetatable(
	{},
	{ __mode = "k" }
) :: any

local function clipEndAll(model: Model)
	local r = clipRuns[model]
	clipRuns[model] = nil
	if r then
		if r.Victim then
			setVictimHidden(r.Victim, false)
		end
		if r.Clone then
			r.Clone:Destroy()
		end
		if r.Local then
			restoreCamera()
			destroyUi()
		end
	end
	KaiFx.Cleanup(model)
end

handlers.chat_clip_that = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	local run = clipRuns[model]
	if phase == "Lunge" then
		KaiFx.Play(model, "ClipLunge", 1, 0.03)
		if root then
			KaiFx.Burst(root.Position, PURPLE, 10, 30, 0.6, 0.3)
			KaiFx.Sound("PunchHeavy", root, 0.8, 1.3, 1)
		end
	elseif phase == "Miss" or phase == "Abort" then
		clipEndAll(model)
	elseif phase == "Connect" then
		local target = (...) :: Model
		local involved = isMine(model) or isMine(target)
		clipRuns[model] = { Victim = target, Clone = nil, Local = involved }
		if involved then
			local cam = Workspace.CurrentCamera
			if cam then
				captureCam = { Type = cam.CameraType, Fov = cam.FieldOfView }
				cam.CameraType = Enum.CameraType.Scriptable
			end
			buildUi()
			startChat(8)
			-- camera loop: orbit shots around the pair; always restores (watchdog + attribute checks)
			local t0 = os.clock()
			local scope = KaiFx.Scope(model)
			table.insert(
				scope.Conns,
				RunService.RenderStepped:Connect(function()
					local c = Workspace.CurrentCamera
					local tr = part(target, "HumanoidRootPart")
					if
						not c
						or not root
						or not tr
						or os.clock() - t0 > 11
						or model:GetAttribute("Alive") == false
					then
						clipEndAll(model)
						return
					end
					if c.CameraType ~= Enum.CameraType.Scriptable then
						return
					end
					local r2 = clipRuns[model]
					local mid = (root.Position + tr.Position) / 2 + Vector3.new(0, 2.6, 0)
					local el = os.clock() - t0
					local focus = mid
					local dist = 13
					local ang = 0.9 + el * 0.55
					local fov = 62
					if r2 and r2.Clone then -- clipping interface: pull back + frame the floating clip
						focus = (
							r2.Clone.PrimaryPart
							or r2.Clone:FindFirstChild("HumanoidRootPart") :: BasePart
						).Position
						dist, fov = 15, 55
					elseif el > 2.9 then -- livestream transition: pulls slightly back
						dist, fov = 17, 66
					end
					if KaiFx.ReducedMotion() then
						ang = 0.9
					end
					local dir = root.CFrame.LookVector
					c.CFrame = CFrame.lookAt(
						focus
							+ (dir * math.cos(ang) + root.CFrame.RightVector * math.sin(ang)) * dist
							+ Vector3.new(0, 3.2, 0),
						focus
					)
					c.FieldOfView = fov
				end)
			)
			KaiFx.OnCleanup(model, restoreCamera)
		end
	elseif phase == "Jab" then
		KaiFx.Play(model, "ClipJab", 1, 0.02)
		local n = (...) :: number
		if root then
			KaiFx.Sound("Punch", root, 0.7, 1 + 0.05 * n, 1)
			if run and run.Victim then
				local tr = part(run.Victim, "HumanoidRootPart")
				if tr then
					KaiFx.Burst(tr.Position + Vector3.new(0, 1, 0), GOLD, 5, 18, 0.5, 0.3)
					KaiFx.Shake(tr.Position, 0.5, 70)
				end
			end
		end
		if n == 6 then
			KaiFx.Stop(model, "ClipJab", 0.05)
		end
	elseif phase == "Spin" then
		KaiFx.Stop(model, "ClipJab", 0.04)
		KaiFx.Play(model, "ClipSpin", 1, 0.03)
	elseif phase == "Kick" then
		KaiFx.Play(model, "ClipKick", 1, 0.03)
		if root then
			KaiFx.Sound("PunchHeavy", root, 1, 1, 1.5)
		end
	elseif phase == "Livestream" then
		local secs = (...) :: number
		KaiFx.Play(model, "ClipFinal", 0.9 / (secs :: number) * 1.4, 0.1)
		if run and run.Local and clipUi then
			KaiFx.Sound("LiveBlip", clipUi, 1, 1, 1)
		end
	elseif phase == "Impact" then
		local pos, target = ...
		local p = pos :: Vector3
		-- impact frame: purple/gold flash, silhouettes outlined, the two fighters' clips hold for a beat (local only)
		KaiFx.Sound("ClipImpact", p, 1.5, 1, 3)
		ImpactFrame.At(p, 70, 2)
		if root then
			KaiFx.Sound("VoiceChatClipThat", root, 1, 1, 3)
		end
		KaiFx.Shake(p, 3.5, 120)
		KaiFx.Flash(PINK, 0.3, 0.22)
		KaiFx.Burst(p + Vector3.new(0, 2, 0), Color3.new(1, 1, 1), 30, 50, 1.0, 0.7)
		KaiFx.Ring(p, 16, PURPLE, 0.5, 0.1, 0.4)
		if not KaiFx.ReducedFlash() then
			for i, m in { model, target :: Model } do
				local hl = Instance.new("Highlight")
				hl.FillTransparency = 0.6
				hl.FillColor = if i == 1 then PURPLE else GOLD
				hl.OutlineColor = Color3.new(1, 1, 1)
				hl.DepthMode = Enum.HighlightDepthMode.Occluded
				hl.Parent = m
				Debris:AddItem(hl, 0.45)
			end
			local frozen: { AnimationTrack } = {}
			for _, m in { model, target :: Model } do
				local animator = m:FindFirstChildWhichIsA("Animator", true)
				if animator then
					for _, tk in (animator :: Animator):GetPlayingAnimationTracks() do
						tk:AdjustSpeed(0)
						table.insert(frozen, tk)
					end
				end
			end
			task.delay(
				0.22,
				function() -- freeze the PRESENTATION only (local); the server never pauses
					for _, tk in frozen do
						if tk.IsPlaying then
							tk:AdjustSpeed(1)
						end
					end
				end
			)
		end
	elseif phase == "Clip" then
		local target, lethal = ...
		local victim = target :: Model
		local vroot = part(victim, "HumanoidRootPart")
		if not vroot or not run then
			return
		end
		-- the "clip": a local clone floats inside a closing frame; the real character is hidden LOCALLY and restored
		local clone = cloneForClip(victim)
		local center = vroot.Position + Vector3.new(0, 4, 0)
		if clone then
			local cr = clone:FindFirstChild("HumanoidRootPart") :: BasePart?
			if cr then
				clone.PrimaryPart = cr
				cr.CFrame = CFrame.new(center) * CFrame.Angles(0, math.rad(20), 0)
				clone.Parent = KaiFx.Folder
				KaiFx.Own(model, clone)
				run.Clone = clone
				local hum = clone:FindFirstChildOfClass("Humanoid")
				local animator = hum and hum:FindFirstChildOfClass("Animator")
				if hum and not animator then
					animator = Instance.new("Animator")
					animator.Parent = hum
				end
				KaiFx.Play(clone, "ClipVictim", 1, 0.05)
			end
		end
		setVictimHidden(victim, true)
		task.delay(Config.Kai.Clip.ClipTime + 3.5, function() -- watchdog: nobody stays invisible
			if hiddenVictims[victim] then
				setVictimHidden(victim, false)
			end
		end)
		local frame = worldFrame(center, model)
		for _, b in frame do
			local goal = (b.Position - center) * 0.8 + center
			TweenService:Create(
				b,
				TweenInfo.new(Config.Kai.Clip.CaptureAt, Enum.EasingStyle.Quad),
				{ Position = goal }
			):Play()
		end
		KaiFx.Sound("ClipConfirm", center, 1.1, 1, 2)
		KaiFx.Burst(center, GOLD, 12, 20, 0.6, 0.5)
		-- billboard for spectators too ("simplified floating clipping effect")
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(180, 46)
		bb.StudsOffset = Vector3.new(0, 6, 0)
		bb.AlwaysOnTop = true
		bb.Adornee = vroot
		bb.Parent = vroot
		KaiFx.Own(model, bb)
		local tl = Instance.new("TextLabel")
		tl.Size = UDim2.fromScale(1, 1)
		tl.BackgroundTransparency = 0.2
		tl.BackgroundColor3 = Color3.fromRGB(20, 14, 34)
		tl.Font = Enum.Font.GothamBlack
		tl.TextColor3 = GOLD
		tl.TextScaled = true
		tl.Text = "CLIP SAVED"
		tl.Parent = bb
		Instance.new("UICorner", tl).CornerRadius = UDim.new(0, 8)
		if run.Local then
			if clipFrame then
				clipFrame.Visible = true
				TweenService:Create(
					clipFrame,
					TweenInfo.new(Config.Kai.Clip.CaptureAt + 0.3, Enum.EasingStyle.Quad),
					{ Size = UDim2.fromScale(0.5, 0.6) }
				):Play()
				local fill = clipFrame:FindFirstChild("Fill", true)
				if fill then
					TweenService:Create(
						fill,
						TweenInfo.new(Config.Kai.Clip.CaptureAt + 0.3),
						{ Size = UDim2.fromScale(0.3, 1), Position = UDim2.fromScale(0.35, 0) }
					):Play()
				end
			end
			if savedLabel then
				TweenService:Create(savedLabel, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
			end
		end
		KaiFx.Play(model, "ClipSwipe", 1, 0.05)
		task.delay(0.45, function() -- Kai swipes the clip away
			local r2 = clipRuns[model]
			if not r2 or not r2.Clone or not root then
				return
			end
			local cr = r2.Clone.PrimaryPart
			if cr and cr.Parent then
				local goal = root.Position + root.CFrame.LookVector * 2 + Vector3.new(0, 3, 0)
				TweenService
					:Create(
						cr,
						TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
						{
							CFrame = CFrame.new(goal + root.CFrame.RightVector * 12)
								* CFrame.Angles(0, 2, 0.6),
						}
					)
					:Play()
				for _, b in frame do
					TweenService:Create(b, TweenInfo.new(0.5), { Transparency = 1 }):Play()
				end
			end
		end)
		_ = lethal
	elseif phase == "ClipEnd" then
		local target, lethal = ...
		local victim = target :: Model
		if lethal == true then
			-- the opponent is gone from the presentation: the clip flew away with them; the real character stays hidden
			-- until the server respawns them (restored by the watchdog and on removal)
			if root then
				KaiFx.Play(model, "Celebrate", 1, 0.1)
			end
		else
			-- non-lethal: the floating clip shatters, the opponent is visibly returned
			local r2 = clipRuns[model]
			if r2 and r2.Clone and r2.Clone.PrimaryPart then
				KaiFx.Fragments(
					r2.Clone.PrimaryPart.Position,
					Color3.new(1, 1, 1),
					10,
					8,
					0.5,
					Enum.Material.Glass
				)
				KaiFx.Sound("LapisShatter", r2.Clone.PrimaryPart.Position, 0.8, 1.4, 1.5)
			end
			setVictimHidden(victim, false)
		end
		task.delay(0.35, function()
			setVictimHidden(victim, false) -- lethal too: the dead character may linger until respawn; it is visible again
			clipEndAll(model)
		end)
	elseif phase == "End" then
		task.delay(0.8, function()
			if clipRuns[model] then
				clipEndAll(model)
			end
		end)
	end
end

Fx.OnClientEvent:Connect(function(kind: unknown, ...: any)
	if kind == "Ability" then
		local model, id, phase = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and type(id) == "string"
			and type(phase) == "string"
		then
			local h = handlers[id]
			if h then
				local ok, err = pcall(h, model, phase, select(4, ...))
				if not ok then
					warn("[KaiAwakened]", id, phase, err)
				end
			end
		end
	end
end)

-- death / awakening ends / character switch: remove everything this script owns for that model
local function watch(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function drop()
		stopDancer(model)
		if clipRuns[model] then
			clipEndAll(model)
		end
		KaiFx.Cleanup(model)
	end
	model:GetAttributeChangedSignal("Alive"):Connect(function()
		if model:GetAttribute("Alive") == false then
			drop()
		end
	end)
	model:GetAttributeChangedSignal("Awakened"):Connect(function()
		if model:GetAttribute("Awakened") == false then
			drop()
		end
	end)
	model:GetAttributeChangedSignal("StreamerId"):Connect(drop)
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, m in CollectionService:GetTagged("CombatEntity") do
	watch(m)
end

-- a hidden victim must always come back, whatever happened
RunService.Heartbeat:Connect(function()
	for m in hiddenVictims do
		if not m.Parent then
			hiddenVictims[m] = nil
		end
	end
end)
