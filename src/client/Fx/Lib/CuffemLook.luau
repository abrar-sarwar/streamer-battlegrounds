--!strict
-- Cuffem's appearance system (client only, purely cosmetic). Every client builds the look for every Cuffem model from
-- replicated data (StreamerId, CuffemForm), so spectators, late joiners and respawns all see the same thing and the
-- authoritative character (rig, hitboxes, collision, animation) is NEVER replaced or resized.
--   * glasses: always on while he is Cuffem (hidden briefly by SMILE IF YOU THINK PAPA HANDSOME)
--   * monster kit: welded non-colliding parts (fists, bulked arms, shoulders, shell with plates, eyes, snout, brow)
--     that scale in during a progress value 0..1, plus a green skin tint. Progress 0 = fully normal and reversible.
-- API: Look.Set / Look.Tween / Look.Lock / Look.Glow / Look.SetGlasses / Look.Progress / Look.Clear.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Look = {}

local GREENSKIN = Color3.fromRGB(104, 168, 76)
local SHELL = Color3.fromRGB(86, 112, 52)
local PLATE = Color3.fromRGB(176, 160, 82)
local DARK = Color3.fromRGB(40, 86, 44)

local TINT_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

type Item = { Part: Part, Weld: Weld, Size: Vector3, From: number, To: number }
type State = {
	Model: Model,
	Items: { Item },
	Glasses: { Part },
	Orig: { [string]: Color3 },
	P: number,
	Target: number,
	Seconds: number,
	Locked: boolean,
	Dirty: boolean,
	Glow: { Instance },
	Conns: { RBXScriptConnection },
}
local states: { [Model]: State } = setmetatable({}, { __mode = "k" }) :: any

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function limb(model: Model, name: string): BasePart?
	local p = model:FindFirstChild(name)
	return if p and p:IsA("BasePart") then p else nil
end

local function addPart(
	st: State,
	onto: string,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	offset: CFrame,
	from: number,
	to: number,
	list: { Item }?
): Part?
	local base = limb(st.Model, onto)
	if not base then
		return nil
	end
	local p = Instance.new("Part")
	p.Name = "CuffemDecor"
	p.Shape = shape
	p.Color = color
	p.Material = material
	p.Size = size
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless =
		false, false, false, false, true
	p.Transparency = if from > 0 then 1 else 0
	local w = Instance.new("Weld")
	w.Part0 = base
	w.Part1 = p
	w.C0 = offset
	w.Parent = p
	p.Parent = base
	table.insert(list or st.Items, { Part = p, Weld = w, Size = size, From = from, To = to })
	return p
end

local function buildGlasses(st: State)
	local black = Color3.fromRGB(18, 18, 22)
	local items: { Item } = {}
	for _, side in { -1, 1 } do
		local frame = addPart(
			st,
			"Head",
			Enum.PartType.Cylinder,
			Vector3.new(0.07, 0.56, 0.56),
			black,
			Enum.Material.SmoothPlastic,
			CFrame.new(side * 0.3, 0.12, -0.62) * CFrame.Angles(0, math.rad(90), 0),
			0,
			0,
			items
		)
		local lens = addPart(
			st,
			"Head",
			Enum.PartType.Cylinder,
			Vector3.new(0.05, 0.42, 0.42),
			Color3.fromRGB(70, 90, 110),
			Enum.Material.Glass,
			CFrame.new(side * 0.3, 0.12, -0.645) * CFrame.Angles(0, math.rad(90), 0),
			0,
			0,
			items
		)
		if lens then
			lens.Transparency = 0.55
		end
		addPart(
			st,
			"Head",
			Enum.PartType.Block,
			Vector3.new(0.05, 0.05, 0.9),
			black,
			Enum.Material.SmoothPlastic,
			CFrame.new(side * 0.6, 0.12, -0.18),
			0,
			0,
			items
		)
		if frame then
			table.insert(st.Glasses, frame)
		end
	end
	addPart(
		st,
		"Head",
		Enum.PartType.Block,
		Vector3.new(0.14, 0.07, 0.07),
		black,
		Enum.Material.SmoothPlastic,
		CFrame.new(0, 0.16, -0.62),
		0,
		0,
		items
	)
	for _, it in items do
		it.Part.Transparency = if it.Part.Material == Enum.Material.Glass then 0.55 else 0
		table.insert(st.Glasses, it.Part)
	end
	-- glasses are not driven by progress: keep them out of st.Items (their Size is final)
end

local function buildMonster(st: State)
	local function ball(onto, size, color, offset, from, to, mat)
		addPart(
			st,
			onto,
			Enum.PartType.Ball,
			size,
			color,
			mat or Enum.Material.SmoothPlastic,
			offset,
			from,
			to
		)
	end
	for _, side in { "Left", "Right" } do
		-- hands first (heavy fists), then arms bulk up, then the shoulders broaden
		ball(
			side .. "Hand",
			Vector3.new(1.7, 1.7, 1.7),
			GREENSKIN,
			CFrame.new(0, -0.35, 0),
			0.0,
			0.22
		)
		ball(
			side .. "LowerArm",
			Vector3.new(1.45, 1.9, 1.45),
			GREENSKIN,
			CFrame.new(0, 0, 0),
			0.15,
			0.4
		)
		ball(
			side .. "UpperArm",
			Vector3.new(1.75, 1.95, 1.75),
			GREENSKIN,
			CFrame.new(0, 0, 0),
			0.25,
			0.46
		)
		ball(
			side .. "UpperArm",
			Vector3.new(2.0, 1.5, 2.0),
			DARK,
			CFrame.new(0, 0.55, 0),
			0.4,
			0.58
		)
	end
	-- shell: one big dome on the back + muted-yellow plates laid on its surface
	local rx, ry, rz = 1.75, 1.85, 0.95
	local cz = 1.05
	ball(
		"UpperTorso",
		Vector3.new(rx * 2, ry * 2, rz * 2),
		SHELL,
		CFrame.new(0, 0.1, cz),
		0.55,
		0.85,
		Enum.Material.Slate
	)
	local spots = {
		{ 0, 0.3 },
		{ 0, 1.2 },
		{ 0, -0.7 },
		{ 1.05, 0.35 },
		{ -1.05, 0.35 },
		{ 0.85, -0.5 },
		{ -0.85, -0.5 },
	}
	for i, s in spots do
		local x, y = s[1], s[2]
		local z = cz + rz * math.sqrt(math.max(0, 1 - (x / rx) ^ 2 - (y / ry) ^ 2))
		local pos = Vector3.new(x, y + 0.1, z)
		local n = Vector3.new(x / rx ^ 2, y / ry ^ 2, (z - cz) / rz ^ 2).Unit
		local cf = CFrame.lookAt(pos, pos + n) * CFrame.Angles(0, math.rad(90), 0)
		addPart(
			st,
			"UpperTorso",
			Enum.PartType.Cylinder,
			Vector3.new(0.28, 1.05, 1.05),
			PLATE,
			Enum.Material.Slate,
			cf,
			0.7 + 0.03 * i,
			0.9 + 0.01 * i
		)
	end
	-- face: big eyes, blunt snout, heavy brow (glasses stay on top of it all)
	for _, side in { -1, 1 } do
		ball(
			"Head",
			Vector3.new(0.62, 0.62, 0.62),
			Color3.fromRGB(245, 245, 235),
			CFrame.new(side * 0.29, 0.14, -0.4),
			0.72,
			0.88
		)
		ball(
			"Head",
			Vector3.new(0.26, 0.26, 0.26),
			Color3.fromRGB(10, 10, 10),
			CFrame.new(side * 0.29, 0.14, -0.7),
			0.72,
			0.88
		)
	end
	ball("Head", Vector3.new(0.85, 0.5, 0.6), GREENSKIN, CFrame.new(0, -0.22, -0.55), 0.78, 0.92)
	addPart(
		st,
		"Head",
		Enum.PartType.Block,
		Vector3.new(1.05, 0.16, 0.34),
		DARK,
		Enum.Material.SmoothPlastic,
		CFrame.new(0, 0.43, -0.5),
		0.82,
		0.96
	)
end

local function applyProgress(st: State)
	local p = st.P
	for _, it in st.Items do
		local s = smooth((p - it.From) / math.max(it.To - it.From, 1e-3))
		if s <= 0.002 then
			it.Part.Transparency = 1
		else
			it.Part.Transparency = 0
			it.Part.Size = it.Size * math.max(s, 0.02)
		end
	end
	local k = math.clamp(p * 1.35, 0, 1)
	for _, n in TINT_PARTS do
		local part = limb(st.Model, n)
		local o = st.Orig[n]
		if part and not o then
			o = part.Color
			st.Orig[n] = o
		end
		if part and o then
			part.Color = o:Lerp(GREENSKIN, k)
		end
	end
end

local function ensure(model: Model): State?
	local st = states[model]
	if st then
		return st
	end
	if not limb(model, "Head") or not limb(model, "UpperTorso") then
		return nil
	end
	st = {
		Model = model,
		Items = {},
		Glasses = {},
		Orig = {},
		P = 0,
		Target = 0,
		Seconds = 0.6,
		Locked = false,
		Dirty = true,
		Glow = {},
		Conns = {},
	}
	states[model] = st :: State
	buildGlasses(st :: State)
	buildMonster(st :: State)
	applyProgress(st :: State)
	return st :: State
end

-- ───────────── public API ─────────────
function Look.Progress(model: Model): number
	local st = states[model]
	return if st then st.P else 0
end

function Look.Set(model: Model, p: number)
	local st = ensure(model)
	if st then
		st.P, st.Target = math.clamp(p, 0, 1), math.clamp(p, 0, 1)
		applyProgress(st)
	end
end

function Look.Tween(model: Model, target: number, seconds: number?)
	local st = ensure(model)
	if st then
		st.Target = math.clamp(target, 0, 1)
		st.Seconds = math.max(seconds or 0.6, 0.05)
		st.Dirty = true
	end
end

-- While locked (the awakening cinematic drives progress itself) the form attribute is ignored.
function Look.Lock(model: Model, locked: boolean)
	local st = ensure(model)
	if st then
		st.Locked = locked
		if not locked then
			local want = if model:GetAttribute("CuffemForm") == "Monster" then 1 else 0
			st.Target, st.Seconds, st.Dirty = want, 0.6, true
		end
	end
end

function Look.SetGlasses(model: Model, on: boolean)
	local st = ensure(model)
	if st then
		for _, p in st.Glasses do
			p.Transparency = if on
				then (if p.Material == Enum.Material.Glass then 0.55 else 0)
				else 1
		end
	end
end

-- Green glow around the hands (the first hint that something is wrong).
function Look.Glow(model: Model, on: boolean)
	local st = ensure(model)
	if not st then
		return
	end
	for _, i in st.Glow do
		i:Destroy()
	end
	table.clear(st.Glow)
	if not on then
		return
	end
	for _, n in { "LeftHand", "RightHand" } do
		local h = limb(model, n)
		if h then
			local l = Instance.new("PointLight")
			l.Color = GREENSKIN
			l.Range = 7
			l.Brightness = 1.2
			l.Parent = h
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			e.Color = ColorSequence.new(GREENSKIN)
			e.Lifetime = NumberRange.new(0.5, 0.9)
			e.Speed = NumberRange.new(1, 3)
			e.Rate = 14
			e.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.4),
				NumberSequenceKeypoint.new(1, 0),
			})
			e.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			})
			e.LightEmission = 0.8
			e.Parent = h
			table.insert(st.Glow, l)
			table.insert(st.Glow, e)
		end
	end
end

-- Removes everything (character switched away, or the model is going away).
function Look.Clear(model: Model)
	local st = states[model]
	if not st then
		return
	end
	states[model] = nil
	for _, c in st.Conns do
		c:Disconnect()
	end
	for _, it in st.Items do
		it.Part:Destroy()
	end
	for _, p in st.Glasses do
		p:Destroy()
	end
	for _, i in st.Glow do
		i:Destroy()
	end
	for n, c in st.Orig do
		local part = limb(model, n)
		if part then
			part.Color = c
		end
	end
end

-- ───────────── watching characters ─────────────
local function watch(model: Model)
	local function sync()
		local isC = model:GetAttribute("StreamerId") == "cuffem"
		if isC then
			local st = ensure(model)
			if st and #st.Conns == 0 then
				table.insert(
					st.Conns,
					model:GetAttributeChangedSignal("CuffemForm"):Connect(function()
						local s = states[model]
						if s and not s.Locked then
							s.Target = if model:GetAttribute("CuffemForm") == "Monster"
								then 1
								else 0
							s.Dirty = true
						end
					end)
				)
				local want = if model:GetAttribute("CuffemForm") == "Monster" then 1 else 0
				st.P, st.Target = want, want
				applyProgress(st)
			end
		else
			Look.Clear(model)
		end
	end
	model:GetAttributeChangedSignal("StreamerId"):Connect(sync)
	task.spawn(function()
		-- the rig can still be assembling when the attribute arrives
		for _ = 1, 40 do
			if model.Parent == nil then
				return
			end
			if limb(model, "UpperTorso") and limb(model, "Head") and limb(model, "RightHand") then
				break
			end
			task.wait(0.25)
		end
		sync()
	end)
end

local function watchPlayer(p: Player)
	if p.Character then
		watch(p.Character)
	end
	p.CharacterAdded:Connect(watch)
end
for _, p in Players:GetPlayers() do
	watchPlayer(p)
end
Players.PlayerAdded:Connect(watchPlayer)

RunService.Heartbeat:Connect(function(dt: number)
	for model, st in states do
		if model.Parent == nil then
			Look.Clear(model)
		elseif st.Dirty or st.P ~= st.Target then
			if st.P ~= st.Target then
				local step = dt / st.Seconds
				st.P = if st.P < st.Target
					then math.min(st.Target, st.P + step)
					else math.max(st.Target, st.P - step)
				applyProgress(st)
			end
			if st.P == st.Target then
				st.Dirty = false
			end
		end
	end
end)

return Look
