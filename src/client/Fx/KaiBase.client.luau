--!strict
-- Kai normal-moveset presentation + passive presentation. Purely cosmetic: the server decides damage, timing and
-- positions; this only plays clips, props and effects from Fx events. Every prop is owned by a per-model Scope that is
-- destroyed on End, on a new cast, on death/awakening change, and when the model is removed.
--   Fx "Ability"(model, id, phase, ...)         ids: just_gimme_my_money, wheres_your_proof, thats_lapis, broken_chair
--   Fx "KaiDance"(model, level, variant, dur, startIn, awakened) / "KaiDanceCancel"(model)   passive dance recovery
-- Hype overlay (HypeBob1-4) plays on upper body over locomotion when idle; a small 4-pip Hype hint sits under the HUD.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local KaiFx =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("KaiFx") :: ModuleScript) :: any
local DebrisPool =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("DebrisPool") :: ModuleScript) :: any
local ImpactFrame =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("kai_cenat")

local player = Players.LocalPlayer
local rng = Random.new()
local PURPLE, BLUE, GOLD = KaiFx.PURPLE, KaiFx.BLUE, KaiFx.GOLD
local crackGroup = DebrisPool.NewGroup(24)

-- ───────────── scopes: everything a cast creates, cleaned together ─────────────
type Scope = { Items: { Instance }, Conns: { RBXScriptConnection }, Dead: boolean }
local scopes: { [Model]: Scope } = setmetatable({}, { __mode = "k" }) :: any

local function cleanup(model: Model)
	local s = scopes[model]
	if not s then
		return
	end
	scopes[model] = nil
	s.Dead = true
	for _, c in s.Conns do
		c:Disconnect()
	end
	for _, i in s.Items do
		if i.Parent then
			i:Destroy()
		end
	end
end

local function scopeOf(model: Model): Scope
	local s = scopes[model]
	if not s then
		s = { Items = {}, Conns = {}, Dead = false }
		scopes[model] = s
		model.Destroying:Once(function()
			cleanup(model)
		end)
	end
	return s
end

local function own(model: Model, i: Instance): Instance
	table.insert(scopeOf(model).Items, i)
	return i
end

local function part(model: Model, name: string): BasePart?
	local p = model:FindFirstChild(name)
	return if p and p:IsA("BasePart") then p else nil
end

local function isMine(model: Model): boolean
	return model == player.Character
end

-- ───────────── fist trails ─────────────
local function setTrails(model: Model, on: boolean)
	local s = scopeOf(model)
	if on then
		for _, side in { "RightHand", "LeftHand" } do
			local hand = part(model, side)
			if hand then
				local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
				a0.Position, a1.Position = Vector3.new(0, 0.3, 0), Vector3.new(0, -0.3, 0)
				a0.Parent, a1.Parent = hand, hand
				local tr = Instance.new("Trail")
				tr.Attachment0, tr.Attachment1 = a0, a1
				tr.Lifetime = 0.18
				tr.LightEmission = 1
				tr.Color = ColorSequence.new(PURPLE, GOLD)
				tr.Transparency = NumberSequence.new(0.2, 1)
				tr.Parent = hand
				table.insert(s.Items, a0)
				table.insert(s.Items, a1)
				table.insert(s.Items, tr)
			end
		end
	end
end

-- ───────────── ground impact (crater, cracks, dust, ring) ─────────────
local function groundImpact(pos: Vector3, scale: number, big: boolean)
	local f = DebrisPool.ViewerFactor(pos, 40, 140, 0.4)
	DebrisPool.Dust(pos, scale * 4 * f, math.floor(14 * f * scale))
	KaiFx.Ring(pos, 8 * scale, PURPLE, 0.45)
	if big then
		KaiFx.Ring(pos, 13 * scale, GOLD, 0.6, 0.2, 0.2)
		DebrisPool.Disc(pos, 5 * scale, 0.12, 6, Color3.fromRGB(40, 28, 60))
	end
	local n = if big then 7 else 3
	for i = 1, math.floor(n * f + 0.5) do
		DebrisPool.Crack(crackGroup, {
			Origin = pos,
			Angle = (i / n) * math.pi * 2 + rng:NextNumber(-0.3, 0.3),
			Length = rng:NextNumber(5, 9) * scale,
			Speed = 50,
			Width = 0.4,
			Life = 4,
		})
	end
	KaiFx.Burst(pos + Vector3.new(0, 1, 0), GOLD, if big then 14 else 6, 24 * scale, 0.7)
	KaiFx.Shake(pos, if big then 2.2 else 1.1, 80)
end

-- ───────────── passive: dance recovery ─────────────
local dancing: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local DANCE_CLIPS = { "Dance1", "Dance2", "Dance3", "Dance4" }

local function stopDance(model: Model)
	dancing[model] = nil
	for _, c in DANCE_CLIPS do
		KaiFx.Stop(model, c, 0.1)
	end
end

local function startDance(
	model: Model,
	level: number,
	variant: number,
	dur: number,
	startIn: number,
	awakened: boolean
)
	if
		KaiFx.Dist(
			part(model, "HumanoidRootPart")
					and (part(model, "HumanoidRootPart") :: BasePart).Position
				or Vector3.zero
		) > 150
	then
		return
	end
	local token = os.clock()
	dancing[model] = token
	task.delay(startIn, function()
		if dancing[model] ~= token or not model.Parent then
			return
		end
		local clip = DANCE_CLIPS[((variant - 1) % #DANCE_CLIPS) + 1]
		-- higher Hype dances bigger/faster; awakened is a notch more exaggerated
		local speed = 1 + 0.08 * level + (if awakened then 0.12 else 0)
		local track = KaiFx.Play(model, clip, speed, 0.08)
		local root = part(model, "HumanoidRootPart")
		if root and level >= 3 and not KaiFx.ReducedMotion() then
			KaiFx.Burst(
				root.Position + Vector3.new(0, 3, 0),
				if awakened then GOLD else PURPLE,
				4 + level * 2,
				14,
				0.5,
				0.6
			)
		end
		if root then
			KaiFx.Sound("DanceStep", root, 0.6, 1 + 0.05 * level, 1.2)
		end
		task.delay(math.max(0.05, dur - startIn), function()
			if dancing[model] == token then
				stopDance(model)
			end
		end)
		_ = track
	end)
end

-- ───────────── hype overlay + HUD hint ─────────────
local overlayOn: { [Model]: string } = setmetatable({}, { __mode = "k" }) :: any
local OVERLAY_ACTIVE_STATES = { Idle = true }

local function updateOverlays()
	for _, model in CollectionService:GetTagged("CombatEntity") do
		if model:IsA("Model") and model:GetAttribute("StreamerId") == "kai_cenat" then
			local root = part(model, "HumanoidRootPart")
			local lvl = (model:GetAttribute("KaiHype") or 0) :: number
			local want = ""
			if
				root
				and KaiFx.Dist(root.Position) < 110
				and OVERLAY_ACTIVE_STATES[model:GetAttribute("State") :: string]
				and model:GetAttribute("Alive") ~= false
				and not dancing[model]
				and not KaiFx.ReducedMotion()
			then
				if model:GetAttribute("Awakened") == true then
					want = "AwakenedBob" -- awakened idle: bigger beat bounce, chain-swing arms
				elseif lvl >= 1 then
					want = "HypeBob" .. lvl
				end
			end
			local cur = overlayOn[model] or ""
			if cur ~= want then
				if cur ~= "" then
					KaiFx.Stop(model, cur, 0.25)
				end
				if want ~= "" then
					KaiFx.Play(model, want, 1, 0.25)
				end
				overlayOn[model] = want
			end
		end
	end
end

local hud = Instance.new("ScreenGui")
hud.Name = "KaiHypeHint"
hud.ResetOnSpawn = false
hud.DisplayOrder = 9
hud.Enabled = false
hud.Parent = player:WaitForChild("PlayerGui")
local pips: { Frame } = {}
do
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.new(0.5, 0, 1, -118)
	holder.Size = UDim2.fromOffset(120, 6)
	holder.BackgroundTransparency = 1
	holder.Parent = hud
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 4)
	layout.Parent = holder
	for i = 1, 4 do
		local pip = Instance.new("Frame")
		pip.Size = UDim2.new(0.25, -3, 1, 0)
		pip.BackgroundColor3 = PURPLE
		pip.BackgroundTransparency = 0.8
		pip.BorderSizePixel = 0
		pip.Parent = holder
		Instance.new("UICorner", pip).CornerRadius = UDim.new(1, 0)
		pips[i] = pip
	end
end

local lastHint = -1
local function updateHint()
	local c = player.Character
	local on = c ~= nil
		and c:GetAttribute("StreamerId") == "kai_cenat"
		and c:GetAttribute("Alive") ~= false
	hud.Enabled = on
	if on and c then
		local lvl = (c:GetAttribute("KaiHype") or 0) :: number
		if lvl ~= lastHint then
			lastHint = lvl
			for i, pip in pips do
				TweenService:Create(pip, TweenInfo.new(0.18), {
					BackgroundTransparency = if i <= lvl then 0.05 else 0.8,
					BackgroundColor3 = if i == 4 then GOLD else PURPLE,
				}):Play()
			end
		end
	end
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc >= 0.1 then
		acc = 0
		updateOverlays()
		updateHint()
	end
end)

-- ───────────── props ─────────────
local function neonPart(parent: Instance, size: Vector3, color: Color3, mat: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		false, false, false, false, false
	p.Size = size
	p.Color = color
	p.Material = mat or Enum.Material.Neon
	p.Parent = parent
	return p
end

-- Original stylised lapis block: a cluster of blue crystal facets (not any game's asset).
local function makeLapis(model: Model): Model?
	local hand = part(model, "RightHand")
	if not hand then
		return nil
	end
	local m = Instance.new("Model")
	m.Name = "KaiLapis"
	local core =
		neonPart(m, Vector3.new(1.3, 1.3, 1.3), Color3.fromRGB(34, 74, 190), Enum.Material.Glass)
	core.Transparency = 0.1
	m.PrimaryPart = core
	for _ = 1, 5 do
		local f = neonPart(
			m,
			Vector3.new(0.5, 0.5, 0.5) * rng:NextNumber(0.8, 1.3),
			BLUE,
			Enum.Material.Neon
		)
		local w = Instance.new("Weld")
		w.Part0, w.Part1 = core, f
		w.C0 = CFrame.new(
			rng:NextNumber(-0.7, 0.7),
			rng:NextNumber(-0.7, 0.7),
			rng:NextNumber(-0.7, 0.7)
		) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0)
		w.Parent = f
	end
	core.CFrame = hand.CFrame * CFrame.new(0, 0.6, -0.5)
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = hand, core
	weld.C0 = CFrame.new(0, 0.4, -0.6)
	weld.Parent = core
	local glow = Instance.new("PointLight")
	glow.Color = BLUE
	glow.Range = 5
	glow.Brightness = 0.6 -- subtle counter-ready cue, not obvious
	glow.Parent = core
	m.Parent = model
	return m
end

-- Original broken gaming chair: seat, tilted/partially detached backrest, base + one missing wheel.
local function makeChair(): Model
	local m = Instance.new("Model")
	m.Name = "KaiBrokenChair"
	local function p(size: Vector3, color: Color3, cf: CFrame, mat: Enum.Material?): Part
		local x = Instance.new("Part")
		x.Anchored, x.CanCollide, x.CanQuery, x.CanTouch, x.CastShadow =
			true, false, false, false, false
		x.Size, x.Color, x.CFrame = size, color, cf
		x.Material = mat or Enum.Material.SmoothPlastic
		x.Parent = m
		return x
	end
	local dark = Color3.fromRGB(28, 28, 34)
	local red = Color3.fromRGB(190, 40, 60)
	local seat = p(Vector3.new(2.4, 0.6, 2.4), red, CFrame.new(0, 0, 0))
	m.PrimaryPart = seat
	p(
		Vector3.new(2.3, 3.4, 0.55),
		red,
		CFrame.new(0.4, 1.9, 1.15) * CFrame.Angles(math.rad(-24), 0, math.rad(14))
	)
	p(
		Vector3.new(1.4, 0.7, 0.5),
		dark,
		CFrame.new(0.3, 3.8, 1.9) * CFrame.Angles(math.rad(-30), 0, math.rad(14))
	) -- headrest, hanging off
	p(Vector3.new(0.4, 0.9, 1.8), dark, CFrame.new(-1.45, 0.6, 0.1))
	p(
		Vector3.new(0.4, 0.9, 1.8),
		dark,
		CFrame.new(1.45, 0.4, 0.2) * CFrame.Angles(0, 0, math.rad(20))
	) -- bent armrest
	p(Vector3.new(0.45, 1.8, 0.45), dark, CFrame.new(0, -1.1, 0), Enum.Material.Metal)
	for i = 0, 3 do -- one wheel arm snapped off
		if i ~= 2 then
			local a = i * math.pi / 2 + 0.4
			p(
				Vector3.new(0.35, 0.35, 1.9),
				dark,
				CFrame.new(0, -2.0, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -1.0),
				Enum.Material.Metal
			)
		end
	end
	return m
end

local function setChairPivot(m: Model, cf: CFrame)
	m:PivotTo(cf)
end

-- ───────────── ability handlers ─────────────
local handlers: { [string]: (model: Model, phase: string, ...any) -> () } = {}

handlers.just_gimme_my_money = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	if phase == "Windup" then
		setTrails(model, true)
		KaiFx.Play(model, "MoneyWind", 1, 0.05)
	elseif phase == "Punch" then
		local i, right = ...
		local speed = 1 + 0.07 * (i :: number)
		KaiFx.Play(model, if right then "MoneyPunchR" else "MoneyPunchL", speed, 0.02)
		local hand = part(model, if right then "RightHand" else "LeftHand")
		if root and hand then
			local at = hand.Position + root.CFrame.LookVector * 2
			KaiFx.Burst(at, GOLD, 4, 14, 0.5, 0.35)
			KaiFx.Sound("Punch", root, 0.8, 1 + 0.04 * (i :: number), 1)
			KaiFx.Shake(root.Position, 0.25 + 0.05 * (i :: number), 60)
		end
	elseif phase == "Crouch" then
		KaiFx.Play(model, "MoneyCrouch", 1, 0.05)
	elseif phase == "Jump" then
		KaiFx.Play(model, "MoneyAir", 1, 0.04)
		if root then
			KaiFx.Sound("Jump", root, 1, 1, 1)
			KaiFx.Sound("VoiceJustGimmeMyMoney", root, 1, 1, 3) -- optional approved line (empty by default)
			if isMine(model) then
				ImpactFrame.FovPunch(8, 0.5) -- camera emphasises the airborne move
			end
		end
	elseif phase == "Land" then
		local pos = (...) :: Vector3
		KaiFx.Play(model, "MoneyLand", 1, 0.03)
		groundImpact(pos, 1.25, false)
		KaiFx.Sound("Stomp", pos, 1, 1, 2)
	end
end

handlers.wheres_your_proof = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	if phase == "Windup" then
		KaiFx.Play(model, "ProofLunge", 1, 0.04)
	elseif phase == "Miss" then
		KaiFx.Play(model, "ProofMiss", 1, 0.05)
	elseif phase == "Grab" then
		KaiFx.Stop(model, "ProofLunge", 0.05)
		KaiFx.Play(model, "ProofHold", 1, 0.08)
		if root then
			KaiFx.Sound("PunchHeavy", root, 0.8, 1.2, 1.5)
		end
	elseif phase == "Rage" then
		if root then
			KaiFx.Sound("VoiceWheresYourProof", root, 1, 1, 3)
		end
	elseif phase == "Slam" then
		local n, pos = ...
		KaiFx.Stop(model, "ProofHold", 0.04)
		KaiFx.Play(model, if n == 3 then "ProofBigSlam" else "ProofSlam", 1, 0.03)
		if pos then
			local p = pos :: Vector3
			groundImpact(p - Vector3.new(0, 2.5, 0), 0.7 + 0.35 * (n :: number), n == 3)
			KaiFx.Sound(if n == 3 then "SlamBig" else "Slam", p, 0.7 + 0.2 * (n :: number), 1, 2)
		end
	elseif phase == "End" then
		KaiFx.Stop(model, "ProofHold", 0.1)
	end
end

handlers.thats_lapis = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	local s = scopeOf(model)
	if phase == "Stance" then
		local lapis = makeLapis(model)
		if lapis then
			own(model, lapis)
		end
		KaiFx.Play(model, "LapisInspect", 1, 0.15)
	elseif phase == "Trigger" then
		KaiFx.Stop(model, "LapisInspect", 0.05)
		KaiFx.Play(model, "LapisTurn", 1, 0.03)
		if root then
			KaiFx.Sound("VoiceThatsLapis", root, 1, 1, 3)
			if isMine(model) then
				ImpactFrame.FovPunch(-8, 0.35) -- brief camera emphasis on the confused look
			end
			KaiFx.Burst(root.Position + Vector3.new(0, 3, 0), BLUE, 6, 10, 0.5, 0.4)
		end
	elseif phase == "Smash" then
		local pos, target = ...
		KaiFx.Play(model, "LapisSmash", 1, 0.03)
		local p = pos :: Vector3
		KaiFx.Fragments(p + Vector3.new(0, 2, 0), BLUE, 10, 8, 0.5, Enum.Material.Glass)
		KaiFx.Burst(p + Vector3.new(0, 2, 0), BLUE, 18, 34, 0.9, 0.6)
		KaiFx.Ring(p, 7, BLUE, 0.4)
		KaiFx.Sound("LapisShatter", p, 1.1, 1, 2)
		ImpactFrame.At(p + Vector3.new(0, 2, 0), 45, 1.3)
		KaiFx.Shake(p, 1.4, 70)
		for i, item in s.Items do -- the block shatters: remove it
			if item.Name == "KaiLapis" then
				item:Destroy()
				table.remove(s.Items, i)
				break
			end
		end
		_ = target
	elseif phase == "Dropkick" then
		KaiFx.Play(model, "LapisDropkick", 1, 0.03)
		if root then
			KaiFx.Sound("PunchHeavy", root, 1, 0.9, 1.5)
		end
	elseif phase == "Fail" then
		KaiFx.Stop(model, "LapisInspect", 0.1)
		KaiFx.Play(model, "LapisFail", 1, 0.1)
	elseif phase == "End" then
		KaiFx.Stop(model, "LapisInspect", 0.1)
		cleanup(model)
	end
end

handlers.broken_chair = function(model, phase, ...)
	local root = part(model, "HumanoidRootPart")
	local s = scopeOf(model)
	if phase == "Reveal" then
		if not root then
			return
		end
		local chair = makeChair()
		chair.Name = "KaiBrokenChair"
		setChairPivot(
			chair,
			root.CFrame * CFrame.new(-4, 0.3, 2.5) * CFrame.Angles(0, math.rad(35), math.rad(8))
		)
		chair.Parent = KaiFx.Folder
		own(model, chair)
		KaiFx.Burst(chair:GetPivot().Position, GOLD, 8, 10, 0.4, 0.4)
		KaiFx.Play(model, "ChairReveal", 1, 0.08)
		KaiFx.Sound("VoiceChairReaction", root, 1, 1, 3)
	elseif phase == "Pickup" then
		KaiFx.Play(model, "ChairPickup", 1, 0.06)
		KaiFx.Sound("ChairPickup", root or model, 1, 1, 1.5)
		-- the chair follows both hands until it is released
		local chair: Instance? = nil
		for _, it in s.Items do
			if it.Name == "KaiBrokenChair" then
				chair = it
			end
		end
		local lh, rh = part(model, "LeftHand"), part(model, "RightHand")
		if chair and chair:IsA("Model") and lh and rh then
			local ch = chair :: Model
			local t0 = os.clock()
			local conn
			conn = RunService.RenderStepped:Connect(function()
				if s.Dead or not ch.Parent or not lh.Parent or not rh.Parent then
					conn:Disconnect()
					return
				end
				local u = math.clamp((os.clock() - t0) / 0.5, 0, 1)
				local mid = (lh.Position + rh.Position) / 2
				local look = (root and root.CFrame.LookVector or Vector3.zAxis)
				local target = CFrame.lookAt(mid, mid + look) * CFrame.new(0, 0.2, -1.2)
				ch:PivotTo(ch:GetPivot():Lerp(target, 0.35 + 0.65 * u))
			end)
			table.insert(s.Conns, conn)
			ch:SetAttribute("Held", true)
		end
	elseif phase == "Release" then
		local origin, dir, speed, range = ...
		KaiFx.Play(model, "ChairThrow", 1, 0.03)
		KaiFx.Sound("ChairThrow", origin :: Vector3, 1, 1, 2)
		-- stop following the hands; fly cosmetically along the server's line
		for _, c in s.Conns do
			c:Disconnect()
		end
		table.clear(s.Conns)
		local chair: Model? = nil
		for _, it in s.Items do
			if it.Name == "KaiBrokenChair" and it:IsA("Model") then
				chair = it
			end
		end
		if chair then
			local ch = chair :: Model
			ch:SetAttribute("Held", false)
			local pos0 = origin :: Vector3
			local d = dir :: Vector3
			local t0 = os.clock()
			local conn
			conn = RunService.RenderStepped:Connect(function()
				local el = os.clock() - t0
				if s.Dead or not ch.Parent or el * (speed :: number) > (range :: number) + 6 then
					conn:Disconnect()
					return
				end
				ch:PivotTo(
					CFrame.lookAt(
						pos0 + d * (speed :: number) * el,
						pos0 + d * (speed :: number) * el + d
					) * CFrame.Angles(el * 14, el * 3, 0)
				)
			end)
			table.insert(s.Conns, conn)
		end
	elseif phase == "Impact" then
		local pos, kind, hit = ...
		local p = pos :: Vector3
		for _, c in s.Conns do
			c:Disconnect()
		end
		table.clear(s.Conns)
		local col = Color3.fromRGB(190, 40, 60)
		KaiFx.Fragments(p, col, 9, 9, 0.9) -- cosmetic only: anchored tweened parts, no collisions, no damage
		KaiFx.Fragments(p, Color3.fromRGB(28, 28, 34), 5, 7, 0.7)
		DebrisPool.Dust(p, 3, 10)
		KaiFx.Burst(p, GOLD, 10, 26, 0.7, 0.4)
		KaiFx.Sound("ChairBreak", p, 1.2, 1, 2)
		KaiFx.Shake(p, if hit == true then 1.6 else 0.9, 80)
		if hit == true then
			ImpactFrame.At(p, 45, 1.4)
		end
		if hit == true and kind == "hit" then
			KaiFx.Flash(GOLD, 0.12, 0.15)
		end
		cleanup(model) -- removes the chair
	elseif phase == "End" then
		cleanup(model)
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
				local rest = { select(4, ...) }
				local ok, err = pcall(h, model, phase, table.unpack(rest))
				if not ok then
					warn("[KaiBase]", id, phase, err)
				end
			end
		end
	elseif kind == "KaiDance" then
		local model, level, variant, dur, startIn, awakened = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and type(level) == "number"
			and type(variant) == "number"
			and type(dur) == "number"
		then
			startDance(
				model,
				level,
				variant,
				dur,
				if type(startIn) == "number" then startIn else 0,
				awakened == true
			)
		end
	elseif kind == "KaiDanceCancel" then
		local model = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			stopDance(model)
		end
	end
end)

-- death / awakening change / switching characters: drop anything a cast left behind
local function watch(model: Instance)
	if model:IsA("Model") then
		model:GetAttributeChangedSignal("Alive"):Connect(function()
			if model:GetAttribute("Alive") == false then
				cleanup(model)
				stopDance(model)
			end
		end)
		model:GetAttributeChangedSignal("StreamerId"):Connect(function()
			cleanup(model)
			stopDance(model)
			for _, n in { "HypeBob1", "HypeBob2", "HypeBob3", "HypeBob4", "AwakenedBob" } do
				KaiFx.Stop(model, n, 0.1)
			end
			overlayOn[model] = ""
		end)
	end
end
CollectionService:GetInstanceAddedSignal("CombatEntity"):Connect(watch)
for _, m in CollectionService:GetTagged("CombatEntity") do
	watch(m)
end
