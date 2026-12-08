--!strict
-- Cuffem normal-moveset presentation + passive + status visuals (Fear, poison cloud). Purely cosmetic: the server
-- decides damage, timing and positions; this plays clips, props and effects from Fx events. Everything a cast creates
-- lives in a per-model Scope that is destroyed on End, on a new cast, and when the model is removed.
--   Fx "Ability"(model, id, phase, ...)  ids: gangsta_x3, soundboard, deal_with_consequences, gangsta_talking
--   Fx "CuffemProvoke"(model, dur, variant) / "CuffemProvokeDone"(model) / "CuffemProvokeCancel"(model)   passive
--   Fx "CuffemFear"(model, dur, source) / "CuffemCloud"(id, origin, duration, radius, startRadius, owner) /
--      "CuffemCloudEnd"(id) / "CuffemPoisoned"(model, id)
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Combat"):WaitForChild("Config") :: ModuleScript) :: any
local Rules =
	require(Shared:WaitForChild("Combat"):WaitForChild("CuffemRules") :: ModuleScript) :: any
local Remotes = ReplicatedStorage:WaitForChild("CombatRemotes")
local Fx = Remotes:WaitForChild("Fx") :: RemoteEvent
local CuffemFx =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("CuffemFx") :: ModuleScript) :: any
local DebrisPool =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("DebrisPool") :: ModuleScript) :: any
local ImpactFrame =
	require(script.Parent:WaitForChild("Lib"):WaitForChild("ImpactFrame") :: ModuleScript) :: any
ImpactFrame = ImpactFrame.For("cuffem")

local C = Config.Cuffem
local GREEN, DARK, YELLOW, TEAL, BASS =
	CuffemFx.GREEN, CuffemFx.DARK, CuffemFx.YELLOW, CuffemFx.TEAL, CuffemFx.BASS

local function root(model: Model): BasePart?
	return CuffemFx.Root(model)
end
local function at(model: Model): Vector3
	local r = root(model)
	return if r then r.Position else Vector3.zero
end
local function floorPos(model: Model): Vector3
	return at(model) - Vector3.new(0, 2.9, 0)
end
local function front(model: Model, d: number): Vector3
	local r = root(model)
	return if r then r.Position + r.CFrame.LookVector * d else Vector3.zero
end
local function snd(name: string, model: Model, vol: number?, pitch: number?)
	local r = root(model)
	if r then
		CuffemFx.Sound(name, r, vol, pitch)
	end
end
local function dust(pos: Vector3, scale: number, count: number)
	DebrisPool.Dust(pos, scale, count, Color3.fromRGB(190, 180, 160))
end

-- Soundboards audible at once are limited to the nearest few so a pile-up never gets loud.
local boards: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local function audible(model: Model): boolean
	local mine = CuffemFx.Dist(at(model))
	local nearer = 0
	for m, _ in boards do
		if m ~= model and m.Parent and CuffemFx.Dist(at(m)) < mine then
			nearer += 1
		end
	end
	return nearer < C.Soundboard.MaxSimultaneousAudio
end

-- ───────────── soundboard prop ─────────────
local function buildBoard(model: Model): (Model, { Part })
	local hand = model:FindFirstChild("LeftHand") or model:FindFirstChild("Left Arm")
	local board = Instance.new("Model")
	board.Name = "CuffemSoundboard"
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Size = Vector3.new(1.9, 0.22, 1.3)
	base.Color = Color3.fromRGB(30, 30, 36)
	base.Material = Enum.Material.SmoothPlastic
	base.CanCollide, base.CanQuery, base.CanTouch, base.Massless = false, false, false, true
	base.Parent = board
	local buttons: { Part } = {}
	local colors =
		{ GREEN, YELLOW, TEAL, BASS, Color3.fromRGB(255, 90, 140), Color3.fromRGB(120, 140, 255) }
	for i = 1, 6 do
		local b = Instance.new("Part")
		b.Name = "Button" .. i
		b.Size = Vector3.new(0.42, 0.12, 0.42)
		b.Color = colors[i]
		b.Material = Enum.Material.Neon
		b.Transparency = 0.55
		b.CanCollide, b.CanQuery, b.CanTouch, b.Massless = false, false, false, true
		local col, row = (i - 1) % 3, (i - 1) // 3
		b.CFrame = base.CFrame * CFrame.new(-0.6 + col * 0.6, 0.17, -0.3 + row * 0.6)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = base, b
		w.Parent = b
		b.Parent = board
		table.insert(buttons, b)
	end
	board.PrimaryPart = base
	if hand and hand:IsA("BasePart") then
		base.CFrame = hand.CFrame * CFrame.new(0, -0.2, -0.9) * CFrame.Angles(math.rad(-75), 0, 0)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = hand, base
		w.Parent = base
	end
	board.Parent = model
	-- welded buttons need to move with the base: re-weld once they are parented
	for _, b in buttons do
		b.Anchored = false
	end
	base.Anchored = false
	CuffemFx.Own(model, board)
	return board, buttons
end

local function lightButton(buttons: { Part }, i: number, on: boolean)
	local b = buttons[((i - 1) % #buttons) + 1]
	if b and b.Parent then
		TweenService:Create(b, TweenInfo.new(0.12), { Transparency = if on then 0 else 0.55 })
			:Play()
	end
end

local handlers: { [string]: (model: Model, phase: string, ...any) -> () } = {}

-- ───────────── GANGSTA GANGSTA GANGSTA! ─────────────
handlers.gangsta_x3 = function(model, phase, ...)
	local a, b = ...
	if phase == "Windup" then
		CuffemFx.Cleanup(model)
	elseif phase == "Punch" and type(a) == "number" then
		CuffemFx.Play(model, "GangstaP" .. math.clamp(a, 1, 3), 1.0, 0.04)
		snd("Punch", model, 0.8 + 0.15 * a, 0.9 + 0.1 * a)
		snd("VoiceGangsta" .. a, model)
		CuffemFx.Burst(front(model, 3.6), YELLOW, 6 + 3 * a, 14, 0.5 + 0.12 * a, 0.35)
		CuffemFx.Shake(at(model), 0.12 + 0.05 * a, 60)
	elseif phase == "FinalWind" then
		CuffemFx.Play(model, "GangstaWind")
	elseif phase == "Final" and typeof(a) == "Vector3" then
		CuffemFx.Play(model, "GangstaFinal", 1.0, 0.03)
		task.delay(0.1, function()
			ImpactFrame.Hit(1.3, model)
			snd("BassHuge", model, 1.0, 0.9)
			snd("PunchHeavy", model, 1.0)
			CuffemFx.Ring(a - Vector3.new(0, 2.9, 0), 11, YELLOW, 0.45, 0.1, 0.4)
			CuffemFx.Burst(a, BASS, 22, 30, 0.8, 0.5)
			dust(a - Vector3.new(0, 2.8, 0), 1.4, 14)
			CuffemFx.Shake(a, 0.9, 80)
		end)
	elseif phase == "End" then
		task.delay(0.3, function()
			CuffemFx.Cleanup(model)
		end)
	end
	_ = b
end

-- ───────────── SOUNDBOARD ─────────────
local boardButtons: { [Model]: { Part } } = setmetatable({}, { __mode = "k" }) :: any
handlers.soundboard = function(model, phase, ...)
	local a, b = ...
	if phase == "Reveal" then
		CuffemFx.Cleanup(model)
		local _, buttons = buildBoard(model)
		boardButtons[model] = buttons
		boards[model] = os.clock()
		CuffemFx.Play(model, "SbReveal")
		if audible(model) then
			snd("Button3", model, 0.6)
		end
	elseif phase == "Pulse" and type(a) == "number" and type(b) == "number" then
		CuffemFx.Play(model, "SbPress", 1.0, 0.02)
		local buttons = boardButtons[model]
		if buttons then
			lightButton(buttons, a, true)
			task.delay(0.2, function()
				lightButton(buttons, a, false)
			end)
		end
		CuffemFx.Ring(floorPos(model), b, TEAL, 0.5, 0.1, 0.3) -- the ring IS the hitbox radius
		if audible(model) then
			snd("Button" .. ((a - 1) % 4 + 1), model, 0.8, 0.9 + 0.12 * a)
			snd("SonicPulse", model, 0.5 + 0.1 * a, 1 + 0.1 * a)
		end
		CuffemFx.Shake(at(model), 0.15 + 0.1 * a, 40)
	elseif phase == "FinalWind" then
		CuffemFx.Play(model, "SbFinal")
		local buttons = boardButtons[model]
		if buttons then
			for i = 1, #buttons do
				lightButton(buttons, i, true)
			end
		end
	elseif phase == "Final" and type(a) == "number" and typeof(b) == "Vector3" then
		ImpactFrame.Hit(1.2, model)
		CuffemFx.Ring(floorPos(model), a, BASS, 0.6, 0.1, 0.5)
		CuffemFx.Ring(floorPos(model), a * 0.7, YELLOW, 0.45, 0.1, 0.3)
		CuffemFx.Burst(b, BASS, 24, 34, 0.9, 0.6)
		dust(b - Vector3.new(0, 2.8, 0), 2.0, 18)
		CuffemFx.Shake(b, 1.0, 90) -- distance scaled inside Shake
		if audible(model) then
			snd("BassHuge", model, 0.9)
		end
	elseif phase == "Laugh" then
		CuffemFx.Play(model, "SbLaugh")
		snd("VoiceLaugh", model)
	elseif phase == "End" then
		task.delay(0.5, function()
			boards[model] = nil
			boardButtons[model] = nil
			CuffemFx.Cleanup(model)
		end)
	end
end

-- ───────────── DEAL WITH THE CONSEQUENCES ─────────────
handlers.deal_with_consequences = function(model, phase, ...)
	local a = ...
	if phase == "Stance" then
		CuffemFx.Cleanup(model)
		CuffemFx.Play(model, "CsStance")
		snd("VoiceComePunch", model)
	elseif phase == "Fail" then
		CuffemFx.Play(model, "CsFail")
	elseif phase == "Trigger" then
		CuffemFx.Play(model, "CsHit", 1.0, 0.02)
		snd("CounterHit", model, 1.0)
		ImpactFrame.Hit(1.1, model)
		CuffemFx.Burst(at(model) + Vector3.new(0, 1.2, 0), YELLOW, 14, 22, 0.7, 0.4)
		CuffemFx.Shake(at(model), 0.5, 60)
	elseif phase == "Pause" then
		CuffemFx.Play(model, "CsPause")
		snd("VoiceConsequences", model)
	elseif phase == "Hook" then
		CuffemFx.Play(model, "CsHook", 1.0, 0.03)
		snd("PunchHeavy", model, 0.9)
		CuffemFx.Burst(front(model, 3.6), BASS, 10, 18, 0.7, 0.35)
	elseif phase == "Body1" or phase == "Body2" then
		CuffemFx.Play(model, "CsBody", 1.2, 0.03)
		snd("Punch", model, 0.9, 0.8)
		CuffemFx.Burst(front(model, 3.4), YELLOW, 8, 16, 0.6, 0.3)
	elseif phase == "Upper" then
		CuffemFx.Play(model, "CsUpper", 1.0, 0.03)
		task.delay(0.1, function()
			ImpactFrame.Hit(1.4, model)
			snd("BassHuge", model, 1.0, 0.9)
			CuffemFx.Ring(floorPos(model), 12, BASS, 0.5, 0.1, 0.4)
			CuffemFx.Burst(front(model, 3.2) + Vector3.new(0, 2, 0), BASS, 20, 30, 0.9, 0.5)
			dust(floorPos(model), 1.4, 12)
			CuffemFx.Shake(at(model), 0.9, 80)
		end)
	elseif phase == "End" then
		task.delay(0.3, function()
			CuffemFx.Cleanup(model)
		end)
	end
	_ = a
end

-- ───────────── GANGSTA, I'M TALKING! ─────────────
handlers.gangsta_talking = function(model, phase, ...)
	local victim = ...
	if phase == "Point" then
		CuffemFx.Cleanup(model)
		CuffemFx.Play(model, "TkPoint")
		snd("VoiceImTalking", model)
	elseif phase == "Dash" then
		CuffemFx.Play(model, "TkDash")
		dust(floorPos(model), 1.0, 8)
	elseif phase == "Miss" then
		CuffemFx.Play(model, "TkMiss")
	elseif phase == "Grab" then
		CuffemFx.Play(model, "TkGrab")
		snd("Punch", model, 0.6, 0.7)
		CuffemFx.Burst(front(model, 2.4) + Vector3.new(0, 1.5, 0), YELLOW, 8, 12, 0.5, 0.3)
	elseif phase == "Line" then
		CuffemFx.Play(model, "TkGrab", 1.4)
		snd("VoiceImTalking", model)
		CuffemFx.Shake(at(model), 0.12, 40)
	elseif phase == "HeadbuttWind" then
		CuffemFx.Play(model, "TkHeadbutt")
	elseif phase == "Headbutt" then
		snd("Headbutt", model, 1.0)
		ImpactFrame.Hit(1.0, if typeof(victim) == "Instance" then victim else model)
		CuffemFx.Burst(front(model, 2.4) + Vector3.new(0, 2.4, 0), YELLOW, 16, 24, 0.8, 0.4)
		CuffemFx.Shake(at(model), 0.5, 60)
	elseif phase == "Kick" then
		CuffemFx.Play(model, "TkKick", 1.0, 0.02)
		snd("Kick", model, 1.0)
		ImpactFrame.Hit(1.3, model)
		CuffemFx.Burst(front(model, 3.4), BASS, 18, 28, 0.9, 0.5)
		CuffemFx.Ring(floorPos(model), 9, BASS, 0.4, 0.1, 0.3)
		dust(front(model, 5) - Vector3.new(0, 2.8, 0), 1.2, 12)
		CuffemFx.Shake(at(model), 0.7, 70)
	elseif phase == "PointAgain" then
		CuffemFx.Play(model, "TkPoint")
	elseif phase == "End" then
		task.delay(0.4, function()
			CuffemFx.Cleanup(model)
		end)
	end
end

-- ───────────── passive: Running My Mouth ─────────────
local bonusHighlight: { [Model]: Highlight } = setmetatable({}, { __mode = "k" }) :: any
local function setBonus(model: Model, on: boolean)
	local h = bonusHighlight[model]
	if on and not h then
		h = Instance.new("Highlight")
		h.Name = "CuffemBonus"
		h.FillTransparency = 1
		h.OutlineColor = BASS
		h.OutlineTransparency = 0.45 -- subtle: communicates "he is ready to retaliate"
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = model
		bonusHighlight[model] = h
	elseif not on and h then
		h:Destroy()
		bonusHighlight[model] = nil
	end
end
local function watchBonus(model: Model)
	local function sync()
		setBonus(model, model:GetAttribute("CuffemBonus") == true)
	end
	sync()
	local c: RBXScriptConnection
	c = model:GetAttributeChangedSignal("CuffemBonus"):Connect(function()
		if not model.Parent then
			c:Disconnect()
			return
		end
		sync()
	end)
end
local watching: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function onProvoke(model: Model, dur: number, variant: number)
	if not watching[model] then
		watching[model] = true
		watchBonus(model)
	end
	CuffemFx.Play(model, "Provoke" .. math.clamp(variant, 1, 4), 1.1 / math.max(dur, 0.2))
	snd("VoiceProvoke", model)
end

-- ───────────── Fear: a short cartoon recoil + "!" ─────────────
local function onFear(model: Model, dur: number)
	local r = root(model)
	if not r then
		return
	end
	CuffemFx.Play(model, "Flinch")
	CuffemFx.Burst(r.Position + Vector3.new(0, 3, 0), YELLOW, 6, 8, 0.7, 0.5)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(46, 46)
	bb.StudsOffset = Vector3.new(0, 4.4, 0)
	bb.AlwaysOnTop = true
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = "!"
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = YELLOW
	l.TextStrokeTransparency = 0
	l.Parent = bb
	bb.Adornee = r
	bb.Parent = r
	Debris:AddItem(bb, math.min(dur, C.Fear.MaxPerTarget) + 0.1)
	snd("Fear", model, 0.7)
end

-- ───────────── poison cloud (visual only: damage is server ticks) ─────────────
type Cloud = {
	Part: Part,
	Disc: Part,
	Born: number,
	Ends: number,
	Emitters: { ParticleEmitter },
	Dead: boolean,
}
local cloudsById: { [number]: Cloud } = {}
local liveClouds = 0

local function makeEmitter(
	parent: Instance,
	color: Color3,
	size: number,
	rate: number,
	life: number,
	speed: number,
	tex: string?
): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = tex or "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color, DARK)
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.4, speed)
	e.SpreadAngle = Vector2.new(180, 40)
	e.Rate = rate
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-30, 30)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.5),
		NumberSequenceKeypoint.new(0.5, size),
		NumberSequenceKeypoint.new(1, size * 1.3),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.55),
		NumberSequenceKeypoint.new(0.8, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.LightEmission = 0.1
	e.Parent = parent
	return e
end

local function onCloud(
	id: number,
	origin: Vector3,
	duration: number,
	radius: number,
	startRadius: number
)
	if liveClouds >= C.Toxic.MaxActiveClouds + 1 or CuffemFx.Dist(origin) > 320 then
		return
	end
	liveClouds += 1
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(startRadius * 1.6, 1, startRadius * 1.6)
	p.Position = origin + Vector3.new(0, 1.5, 0)
	p.Parent = CuffemFx.Folder
	-- visible boundary: a faint flat disc + thin ring so the edge is readable without hiding the battlefield
	local disc = Instance.new("Part")
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored, disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow =
		true, false, false, false, false
	disc.Material = Enum.Material.Neon
	disc.Color = GREEN
	disc.Transparency = 0.88
	disc.Size = Vector3.new(0.15, startRadius * 2, startRadius * 2)
	disc.CFrame = CFrame.new(origin + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	disc.Parent = CuffemFx.Folder
	local emitters = {
		makeEmitter(p, GREEN, 9, 9, 2.4, 3), -- fog
		makeEmitter(
			p,
			Color3.fromRGB(150, 220, 90),
			1.2,
			4,
			1.8,
			5,
			"rbxasset://textures/particles/sparkles_main.dds"
		), -- bubbles
	}
	local cloud: Cloud = {
		Part = p,
		Disc = disc,
		Born = os.clock(),
		Ends = os.clock() + duration,
		Emitters = emitters,
		Dead = false,
	}
	cloudsById[id] = cloud
	task.spawn(function()
		while not cloud.Dead and p.Parent do
			local age = os.clock() - cloud.Born
			local left = cloud.Ends - os.clock()
			if left <= 0 then
				break
			end
			local rad = Rules.CloudRadius(age)
			local fade = math.clamp(left / 1.2, 0, 1) -- dissipates over the final 1.2 s
			p.Size = Vector3.new(rad * 1.6, 1, rad * 1.6)
			disc.Size = Vector3.new(0.15, rad * 2, rad * 2)
			disc.Transparency = 1 - 0.12 * fade
			for _, e in emitters do
				e.Rate = (if e.Texture:find("sparkles") then 4 else 9) * fade * (rad / radius)
			end
			task.wait(0.1)
		end
		cloud.Dead = true
		for _, e in emitters do
			e.Enabled = false
		end
		TweenService:Create(disc, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		Debris:AddItem(p, 3)
		Debris:AddItem(disc, 0.6)
		liveClouds = math.max(0, liveClouds - 1)
		cloudsById[id] = nil
	end)
end

local poisonShown: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any
local function onPoisoned(model: Model)
	local t = os.clock()
	if (poisonShown[model] or 0) > t - 0.5 then
		return
	end
	poisonShown[model] = t
	CuffemFx.Burst(at(model) + Vector3.new(0, 2, 0), GREEN, 5, 6, 0.6, 0.6)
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
					warn("[CuffemBase]", id, phase, err)
				end
			end
		end
	elseif kind == "CuffemProvoke" then
		local model, dur, variant = ...
		if
			typeof(model) == "Instance"
			and model:IsA("Model")
			and type(dur) == "number"
			and type(variant) == "number"
		then
			onProvoke(model, dur, variant)
		end
	elseif kind == "CuffemProvokeCancel" then
		local model = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			CuffemFx.Stop(model, "Provoke1")
			CuffemFx.Stop(model, "Provoke2")
			CuffemFx.Stop(model, "Provoke3")
			CuffemFx.Stop(model, "Provoke4")
		end
	elseif kind == "CuffemFear" then
		local model, dur = ...
		if typeof(model) == "Instance" and model:IsA("Model") and type(dur) == "number" then
			onFear(model, dur)
		end
	elseif kind == "CuffemCloud" then
		local id, origin, duration, radius, startRadius = ...
		if
			type(id) == "number"
			and typeof(origin) == "Vector3"
			and type(duration) == "number"
			and type(radius) == "number"
			and type(startRadius) == "number"
		then
			onCloud(id, origin, duration, radius, startRadius)
		end
	elseif kind == "CuffemCloudEnd" then
		local id = ...
		local c = if type(id) == "number" then cloudsById[id] else nil
		if c then
			c.Ends = os.clock() -- the loop sees it and winds the cloud down
		end
	elseif kind == "CuffemPoisoned" then
		local model = ...
		if typeof(model) == "Instance" and model:IsA("Model") then
			onPoisoned(model)
		end
	end
end)
