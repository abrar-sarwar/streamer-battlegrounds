--!strict
-- JUPITER 2011 story cinematics (server side choreography; clients render cameras and subtitles).
--   Victory: Mateo collapses -> CaseOh runs to him -> Mateo writes J O E in the dust -> a key falls, Joe stands on a
--   distant spire -> the world collapses into gold and black -> everyone floats up and lands back on Earth.
--   Defeat: shorter: Mateo stands over the field, keys close in on the ship, a silhouette on the horizon, fade home.
-- Rules honoured: no real player's character is ever controlled for the scene (CaseOh and Joe are dedicated actor
-- models); participants are only held in place (Protected + anchored) and always released by Finish/cleanup.
-- LORE: Boss Mateo has no katana. His "drops" are the floating keys, which fall and go dark.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Jupiter.JupiterEventConfig)
local CombatService = require("../Combat/CombatService")
local Remotes = require("./JupiterRemotes")
local World = require("./JupiterWorldService")
local Boss = require("./MateoBossService")
local Props = require("./Props")

export type Context = {
	Running: () -> boolean,
	Participants: () -> { Player },
}

local StoryService = {}

local Fx = Remotes.Fx
local folder: Folder? = nil
local aMotors: { [Model]: { [string]: Motor6D } } = {}

local function story(...: any)
	Fx:FireAllClients("Story", ...)
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function pause(ctx: Context, seconds: number): boolean
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		if not ctx.Running() then
			return false
		end
		task.wait(0.05)
	end
	return ctx.Running()
end

-- ───────────── actors ─────────────

local function makeActor(
	name: string,
	scaleWidth: number,
	skin: Color3,
	shirt: Color3,
	pants: Color3
): Model?
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
	desc.TorsoColor, desc.LeftLegColor, desc.RightLegColor = shirt, pants, pants
	desc.WidthScale = scaleWidth
	local ok, m = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not m then
		warn("[Jupiter] actor build failed: " .. tostring(m))
		return nil
	end
	m.Name = name
	local hum = m:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.RequiresNeck = false
	local mo: { [string]: Motor6D } = {}
	for _, d in m:GetDescendants() do
		if d:IsA("Motor6D") then
			mo[d.Name] = d
		end
	end
	aMotors[m] = mo
	return m
end

local A = CFrame.Angles
local function rad(x: number): number
	return math.rad(x)
end

-- Smoothly sets actor motor transforms (server side; actors are plain models, not combat entities).
local function actorPose(m: Model, pose: { [string]: CFrame }, seconds: number)
	local mo = aMotors[m]
	if not mo then
		return
	end
	local from: { [string]: CFrame } = {}
	for name, motor in mo do
		from[name] = motor.Transform
	end
	task.spawn(function()
		local t0 = os.clock()
		while true do
			local a = math.clamp((os.clock() - t0) / math.max(seconds, 0.05), 0, 1)
			for name, motor in mo do
				if m.Parent then
					motor.Transform =
						from[name]:Lerp(pose[name] or CFrame.identity, a * a * (3 - 2 * a))
				end
			end
			if a >= 1 or not m.Parent then
				return
			end
			task.wait(1 / 30)
		end
	end)
end

local function ensureFolder(): Folder
	local f = folder
	if f and f.Parent then
		return f
	end
	f = Instance.new("Folder")
	f.Name = "JupiterStory"
	f.Parent = Workspace
	folder = f
	return f
end

-- ───────────── glyphs ─────────────

local GLYPHS: { [string]: { { number } } } = {
	J = { { 4, 2, 6, 10 }, { 0, 0, 6, 2 }, { 0, 2, 2, 4 } },
	O = { { 0, 0, 6, 2 }, { 0, 8, 6, 10 }, { 0, 0, 2, 10 }, { 4, 0, 6, 10 } },
	E = { { 0, 0, 2, 10 }, { 0, 0, 6, 2 }, { 0, 4, 6, 6 }, { 0, 8, 6, 10 } },
}

-- Letters are carved flat into the ground; `up` points away from the viewers, so they read correctly from the side
-- the players stand on. Returns the parts so they can appear one by one.
local function buildLetter(
	parent: Instance,
	ch: string,
	origin: Vector3,
	up: Vector3,
	right: Vector3,
	unit: number
): { Part }
	local parts: { Part } = {}
	for _, r in GLYPHS[ch] do
		local w, h = (r[3] - r[1]) * unit, (r[4] - r[2]) * unit
		local cx, cy = (r[1] + r[3]) / 2 * unit, (r[2] + r[4]) / 2 * unit
		local pos = origin + right * (cx - 3 * unit) + up * cy
		local p = Props.part(
			parent,
			"Letter" .. ch,
			Vector3.new(w, 0.4, h),
			CFrame.fromMatrix(pos, right, Vector3.yAxis, -up),
			Color3.fromRGB(255, 196, 90),
			nil,
			{ Neon = true, Deco = true }
		)
		p.Transparency = 1
		table.insert(parts, p)
	end
	return parts
end

local function reveal(parts: { Part })
	for _, p in parts do
		p.Transparency = 0.1
	end
end

-- ───────────── victory ─────────────

local function holdAll(ctx: Context, on: boolean)
	for _, p in ctx.Participants() do
		local ent = CombatService.ForPlayer(p)
		if ent and ent.Alive then
			if on then
				if not ent.Protected then
					CombatService.Push(ent, Vector3.zero, 0.02, true)
					CombatService.SetState(ent, "Cinematic")
					ent.Protected = true
				end
			else
				ent.Protected = false
				if ent.State == "Cinematic" then
					CombatService.SetState(ent, "Idle")
				end
				CombatService.ReleaseControl(ent)
			end
		end
	end
end

local function dropBossKeys(m: Model)
	for _, d in m:GetDescendants() do
		if d:GetAttribute("Axis") then
			d:SetAttribute("Speed", 0)
		end
		if d:IsA("BasePart") and (d.Name:find("Key") or d.Name == "RingHalo") then
			d.Transparency = 1
		end
		if d:GetAttribute("BossEye") and d:IsA("BasePart") then
			d.Transparency = 0.85
			local l = d:FindFirstChildOfClass("PointLight")
			if l then
				l.Brightness = 0
			end
		end
		if d:GetAttribute("BossCrack") and d:IsA("BasePart") then
			d.Color = Color3.fromRGB(70, 56, 30)
			d.Material = Enum.Material.Metal
		end
	end
	local erupt = m:FindFirstChild("UpperTorso")
		and m.UpperTorso:FindFirstChild("Erupt") :: ParticleEmitter?
	if erupt then
		erupt.Enabled = false
	end
end

-- Returns true when the full scene played (false = cancelled; the caller still cleans up and returns everyone).
function StoryService.RunVictory(ctx: Context): boolean
	local bossModel = Boss.Model()
	local bossEnt = Boss.Entity()
	if not bossModel or not bossEnt then
		return false
	end
	holdAll(ctx, true)
	Boss.Freeze()
	local root = bossEnt.Root
	local floorY = World.ArenaCenter.Y + 2
	local center = Vector3.new(root.Position.X, floorY, root.Position.Z)
	local forward = flat(root.CFrame.LookVector)
	forward = if forward.Magnitude > 0.1 then forward.Unit else Vector3.zAxis
	local f = ensureFolder()
	local mateoRoot = root.CFrame
	Remotes.Folder:SetAttribute("Threat", 0.1)
	Remotes.Folder:SetAttribute("BossHealth", nil)

	-- scene 1: the fallen warrior
	story("Scene", 1, Workspace:GetServerTimeNow(), center, forward)
	Boss.Pose("kneel", 2)
	dropBossKeys(bossModel)
	story("KeysFall", center + Vector3.new(0, 14, 0))
	for i = 1, 20 do
		-- he sinks onto one knee
		root.CFrame = mateoRoot - Vector3.new(0, i * 0.34, 0)
		if not ctx.Running() then
			return false
		end
		task.wait(0.15)
	end
	if not pause(ctx, 3) then
		return false
	end

	-- scene 2: CaseOh approaches (a dedicated actor: never a player's character)
	local c = makeActor(
		"CaseOhActor",
		1.5,
		Color3.fromRGB(232, 188, 152),
		Color3.fromRGB(34, 34, 40),
		Color3.fromRGB(40, 44, 70)
	)
	if not c then
		return false
	end
	local startPos = center + forward * 170
	c:PivotTo(CFrame.lookAt(startPos + Vector3.new(0, 4, 0), center))
	c.Parent = f
	local ch = c:FindFirstChildOfClass("Humanoid") :: Humanoid
	ch.WalkSpeed = 24
	local meet = center + forward * 22
	story("Scene", 2, Workspace:GetServerTimeNow(), center, forward)
	ch:MoveTo(meet)
	local t0 = os.clock()
	while
		os.clock() - t0 < 12 and flat((c.PrimaryPart :: BasePart).Position - meet).Magnitude > 4
	do
		if not ctx.Running() then
			return false
		end
		task.wait(0.1)
	end
	c:PivotTo(CFrame.lookAt((c.PrimaryPart :: BasePart).Position, center + Vector3.new(0, 4, 0)))
	actorPose(c, {
		RightHip = A(rad(82), 0, 0),
		RightKnee = A(rad(-100), 0, 0),
		LeftHip = A(rad(-18), 0, 0),
		LeftKnee = A(rad(-95), 0, 0),
		Waist = A(rad(10), 0, 0),
	}, 0.8)
	if not pause(ctx, 1.2) then
		return false
	end
	story("Line", "CASEOH", "Mateo... why did you do this?", 3.6)
	if not pause(ctx, 4.2) then
		return false
	end
	story("Mateo", "tries to answer")
	Boss.Pose("writeReach", 3)
	if not pause(ctx, 2.5) then
		return false
	end

	-- scene 3: three letters in the dust
	story("Scene", 3, Workspace:GetServerTimeNow(), center, forward)
	local up = -forward -- letters point toward Mateo; readable from where the players stand
	local right = up:Cross(Vector3.yAxis).Unit
	local base = center + forward * 24 + Vector3.new(0, 0.25, 0)
	local unit = 1.6
	local spacing = 6 * unit + 3
	local letters = {}
	for i, chr in { "J", "O", "E" } do
		local pos = base + right * ((i - 2) * spacing)
		table.insert(letters, buildLetter(f, chr, pos - up * 5 * unit, up, right, unit))
	end
	for i, parts in letters do
		reveal(parts)
		story("Letter", i, base + right * ((i - 2) * spacing))
		Fx:FireAllClients("Boss", "Shockwave", base + right * ((i - 2) * spacing), 7, 0.5)
		if not pause(ctx, 2.2) then
			return false
		end
	end
	story("Silence")
	if not pause(ctx, 4.5) then
		return false
	end
	-- Mateo's hand falls, his helmet light is already out
	Boss.Pose("limp", 2.5)
	if not pause(ctx, 3) then
		return false
	end

	-- scene 4: the real Keymaster
	story("Scene", 4, Workspace:GetServerTimeNow(), center, forward)
	local dropAt = base + right * (spacing * 1.7)
	local keyModel = Props.key(
		f,
		"ForgottenKeyFalling",
		CFrame.new(dropAt + Vector3.new(0, 40, 0)) * CFrame.Angles(0, 0, math.rad(70)),
		1.6,
		false
	)
	for i = 1, 14 do
		keyModel:PivotTo(
			CFrame.new(dropAt + Vector3.new(0, 40 - i * 2.85, 0))
				* CFrame.Angles(math.rad(i * 30), 0, math.rad(70))
		)
		task.wait(0.05)
	end
	keyModel:PivotTo(
		CFrame.new(dropAt + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, math.rad(40), math.rad(90))
	)
	story("KeyLanded", dropAt)
	actorPose(c, {
		RightHip = A(rad(82), 0, 0),
		RightKnee = A(rad(-100), 0, 0),
		LeftHip = A(rad(-18), 0, 0),
		LeftKnee = A(rad(-95), 0, 0),
		Neck = A(rad(32), 0, 0),
	}, 1.5)
	if not pause(ctx, 2) then
		return false
	end
	local j = makeActor(
		"JoeActor",
		1,
		Color3.fromRGB(232, 186, 150),
		Color3.fromRGB(232, 232, 228),
		Color3.fromRGB(22, 20, 26)
	)
	if not j then
		return false
	end
	local perch = World.JoePerch
	j:PivotTo(CFrame.lookAt(perch + Vector3.new(0, 4, 0), center + Vector3.new(0, 12, 0)))
	j:SetAttribute("JoeActor", true) -- clients dress him with the existing JoeLook (hair, tank top, cape, key halo)
	j.Parent = f
	Fx:FireAllClients("Story", "JoeAppears", j)
	if not pause(ctx, 4.5) then
		return false
	end
	story("Distort", 12)
	actorPose(j, {
		RightShoulder = A(rad(150), 0, 0),
		RightElbow = A(rad(10), 0, 0),
		Neck = A(rad(-8), 0, 0),
	}, 2.5)
	Remotes.Folder:SetAttribute("Threat", 1)
	if not pause(ctx, 7) then
		return false
	end
	story("Collapse", 6)
	if not pause(ctx, 6) then
		return false
	end
	return true
end

-- Floats everyone up through gold lightning, then lowers them onto the Earth map at their saved positions.
-- `returns`: player -> Earth CFrame. Anchors are always cleared at the end (and by the event's finalize).
function StoryService.ReturnToEarth(ctx: Context, returns: { [Player]: CFrame }, fade: number)
	story("Ascend", Workspace:GetServerTimeNow())
	local roots: { [Player]: BasePart } = {}
	for p in returns do
		local c = p.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if r and r:IsA("BasePart") then
			roots[p] = r
			r.Anchored = true
		end
	end
	-- float up 5 s
	local starts: { [Player]: CFrame } = {}
	for p, r in roots do
		starts[p] = r.CFrame
	end
	for i = 1, 50 do
		if not ctx.Running() then
			break
		end
		local lift = (i / 50) ^ 2 * 90
		for p, r in roots do
			if r.Parent then
				r.CFrame = starts[p] * CFrame.new(0, lift, 0) * CFrame.Angles(0, math.rad(i * 3), 0)
			end
		end
		task.wait(0.1)
	end
	Fx:FireAllClients("Story", "WhiteOut", 1.2)
	task.wait(1.0)
	-- Earth below: arrive 260 studs above the saved position and descend with a controlled ease
	local drop = 260
	for p, r in roots do
		if r.Parent then
			local ent = CombatService.ForPlayer(p)
			if ent then
				ent.InvulnUntil = math.max(ent.InvulnUntil, CombatService.Now() + 12)
			end
			r.CFrame = returns[p] + Vector3.new(0, drop + Config.Safety.ReturnLift, 0)
		end
	end
	story("Fall", Workspace:GetServerTimeNow(), 6)
	for i = 1, 60 do
		local k = 1 - (1 - i / 60) ^ 2
		for p, r in roots do
			if r.Parent then
				r.CFrame = returns[p] + Vector3.new(0, drop * (1 - k) + Config.Safety.ReturnLift, 0)
			end
		end
		task.wait(0.1)
	end
	for p, r in roots do
		if r.Parent then
			r.Anchored = false
			r.AssemblyLinearVelocity = Vector3.zero
			Fx:FireAllClients("Boss", "Shockwave", r.Position - Vector3.new(0, 3, 0), 26, 0.6)
			Fx:FireClient(p, "Shake", 1.2, 0.8, r.Position)
		end
	end
	_ = fade
end

-- ───────────── defeat ─────────────

function StoryService.RunDefeat(ctx: Context): boolean
	local bossModel = Boss.Model()
	holdAll(ctx, true)
	Boss.Freeze()
	story(
		"DefeatScene",
		Workspace:GetServerTimeNow(),
		if bossModel then bossModel:GetPivot().Position else World.ArenaCenter
	)
	Remotes.Folder:SetAttribute("Threat", 1)
	return pause(ctx, 7)
end

function StoryService.Hold(ctx: Context, on: boolean)
	holdAll(ctx, on)
end

function StoryService.Cleanup()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(aMotors)
end

return StoryService
