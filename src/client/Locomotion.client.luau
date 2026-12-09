--!strict
-- Movement feel: battlegrounds-style combat camera lock (Shift toggles, default ON), sprint
-- (double-tap W, or hold Left Ctrl / R3), and the always-on fight stance / sprint pose.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Clips = require(ReplicatedStorage:WaitForChild("Shared").Animation.Clips)
local Action = ReplicatedStorage:WaitForChild("CombatRemotes"):WaitForChild("Action") :: RemoteEvent
local player = Players.LocalPlayer

-- ───────────── combat camera lock ─────────────
local lockOn = true
player:SetAttribute("CombatLock", true)
player:GetAttributeChangedSignal("CombatLock"):Connect(function()
	lockOn = player:GetAttribute("CombatLock") == true
end)
local mouseWasSet = false
player.CameraMinZoomDistance = 14 -- battlegrounds-style distance so the whole fight is readable
player.CameraMaxZoomDistance = 24

ContextActionService:BindAction("CombatLockToggle", function(_, state)
	if state == Enum.UserInputState.Begin then
		lockOn = not lockOn
		player:SetAttribute("CombatLock", lockOn)
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)

local NO_TURN: { [string]: boolean } = {
	Stunned = true,
	Ragdolled = true,
	Grabbed = true,
	Awakening = true,
	Cinematic = true,
	Dead = true,
	Casting = true,
	Dashing = true,
}

-- ───────────── sprint ─────────────
local sprinting = false
local function setSprint(on: boolean)
	if sprinting ~= on then
		sprinting = on
		Action:FireServer("Sprint", on)
	end
end

local lastW = 0
UserInputService.InputBegan:Connect(function(input)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.W then
		local t = os.clock()
		if t - lastW < 0.35 then
			setSprint(true)
		end
		lastW = t
	elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.ButtonR3 then
		setSprint(true)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if
		input.KeyCode == Enum.KeyCode.W
		or input.KeyCode == Enum.KeyCode.LeftControl
		or input.KeyCode == Enum.KeyCode.ButtonR3
	then
		setSprint(false)
	end
end)

-- ───────────── animation: idle stance / walk / strafe / backpedal / sprint ─────────────
-- Full-body Movement-priority clips from Clips.luau. Playback speed follows real horizontal speed so the feet
-- slide as little as possible; weights follow the movement direction relative to the facing (strafing under
-- the combat camera lock). Works for the local player and for other players' ishow_speed characters.
local WALK_SET = {
	{ name = "Walk", design = 11, axis = "F" },
	{ name = "WalkBack", design = 9, axis = "B" },
	{ name = "StrafeL", design = 9, axis = "L" },
	{ name = "StrafeR", design = 9, axis = "R" },
}
local FADE = 0.18
local MOVE_ON, MOVE_OFF = 2.5, 1.5
local SPRINT_WALKSPEED = 28

type Ctl = {
	tracks: { [string]: AnimationTrack },
	moving: boolean,
	weights: { [string]: number },
	rates: { [string]: number },
	resolved: { [string]: string }, -- base clip name -> the clip actually used (form variants)
}
local frameDt = 1 / 60
local BLEND_RATE = 9 -- weight chase speed (1/s): ~0.25s to settle, so changing speed/direction never pops
local controllers: { [Humanoid]: Ctl } = setmetatable({}, { __mode = "k" }) :: any

local function getCtl(hum: Humanoid): Ctl
	local c = controllers[hum]
	if not c then
		c = { tracks = {}, moving = false, weights = {}, rates = {}, resolved = {} }
		controllers[hum] = c
	end
	return c :: Ctl
end

local function getTrack(hum: Humanoid, name: string): AnimationTrack?
	local ctl = getCtl(hum)
	local base = name
	name = Clips.ForStreamer(hum.Parent and hum.Parent:GetAttribute("StreamerId"), name)
	-- form variants (Cuffem's monster form): "<clip>_Monster" is used while CuffemForm == "Monster"
	if
		hum.Parent
		and hum.Parent:GetAttribute("CuffemForm") == "Monster"
		and Clips.Defs[name .. "_Monster"]
	then
		name ..= "_Monster"
	end
	local prev = ctl.resolved[base]
	if prev and prev ~= name then
		local pt = ctl.tracks[prev]
		if pt and pt.IsPlaying then
			pt:Stop(0.2)
		end
	end
	ctl.resolved[base] = name
	local t = ctl.tracks[name]
	if t then
		return t
	end
	local id = Clips.GetId(name)
	local animator = hum:FindFirstChildOfClass("Animator")
	if not id or not animator then
		return nil
	end
	local a = Instance.new("Animation")
	a.AnimationId = id
	t = animator:LoadAnimation(a)
	t.Priority = Clips.Defs[name].Priority or Enum.AnimationPriority.Movement
	t.Looped = true
	ctl.tracks[name] = t
	return t
end

-- Drive one track toward a target weight (0 = stopped). Weight and playback rate are low-passed per frame
-- (exponential chase) instead of jumping, so speed/direction changes blend instead of popping.
local function setTrack(hum: Humanoid, name: string, weight: number, rate: number?)
	local ctl = getCtl(hum)
	local t = getTrack(hum, name)
	if not t then
		return
	end
	local k = math.min(1, frameDt * BLEND_RATE)
	local cur = ctl.weights[name] or 0
	if weight <= 0.001 and cur <= 0.03 then
		if t.IsPlaying then
			t:Stop(0.12)
		end
		ctl.weights[name] = 0
		return
	end
	local nextW = cur + (weight - cur) * k
	if nextW < 0.03 and weight <= 0.001 then
		nextW = 0
	end
	local r = ctl.rates[name] or rate or 1
	if rate then
		r += (rate - r) * math.min(1, frameDt * 7)
		ctl.rates[name] = r
	end
	if not t.IsPlaying then
		t:Play(FADE, math.max(nextW, 0.01), r)
	else
		if rate then
			t:AdjustSpeed(r)
		end
		if math.abs(nextW - cur) > 0.003 then
			t:AdjustWeight(math.max(nextW, 0.01), 0)
		end
	end
	ctl.weights[name] = nextW
end

local ALL_LOCO = { "Walk", "WalkBack", "StrafeL", "StrafeR", "Run", "FightStance", "AwakenedIdle" }
local function stopAll(hum: Humanoid)
	for _, n in ALL_LOCO do
		setTrack(hum, n, 0)
	end
end

local function animate(hum: Humanoid, root: BasePart, stateName: string?)
	if stateName ~= "Idle" and stateName ~= "Attacking" and stateName ~= "Casting" then
		stopAll(hum)
		return
	end
	-- Airborne: hand the legs back to the default jump/fall animations.
	if hum.FloorMaterial == Enum.Material.Air then
		stopAll(hum)
		return
	end
	local ctl = getCtl(hum)
	local vel = root.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local speed = flat.Magnitude
	if ctl.moving then
		ctl.moving = speed > MOVE_OFF
	else
		ctl.moving = speed > MOVE_ON
	end
	if not ctl.moving then
		for _, n in { "Walk", "WalkBack", "StrafeL", "StrafeR", "Run" } do
			setTrack(hum, n, 0)
		end
		-- Streamers with their own awakened idle (Joe) swap it in while the model is Awakened.
		local model = hum.Parent
		local awakened = model ~= nil
			and model:GetAttribute("Awakened") == true
			and Clips.Defs[Clips.ForStreamer(model:GetAttribute("StreamerId"), "AwakenedIdle")]
				~= nil
		setTrack(hum, "FightStance", if awakened then 0 else 1)
		setTrack(hum, "AwakenedIdle", if awakened then 1 else 0)
		return
	end
	setTrack(hum, "FightStance", 0)
	setTrack(hum, "AwakenedIdle", 0)
	-- direction of travel in the character's own frame (-Z is forward)
	local lv = root.CFrame:VectorToObjectSpace(flat / speed)
	local dirs: { [string]: number } = {
		F = math.max(0, -lv.Z),
		B = math.max(0, lv.Z),
		L = math.max(0, -lv.X),
		R = math.max(0, lv.X),
	}
	local fastRun = hum.WalkSpeed >= SPRINT_WALKSPEED and dirs.F > 0.5 and speed > 12
	if fastRun then
		setTrack(hum, "Run", 1, math.clamp(speed / 20, 0.7, 1.9))
		for _, w in WALK_SET do
			setTrack(hum, w.name, 0)
		end
		return
	end
	setTrack(hum, "Run", 0)
	local sum = 0
	for k, v in dirs do
		local sharp = v * v
		dirs[k] = sharp
		sum += sharp
	end
	for _, w in WALK_SET do
		local weight = if sum > 0 then dirs[w.axis] / sum else 0
		setTrack(hum, w.name, weight, math.clamp(speed / w.design, 0.5, 2.3))
	end
end

-- bound just after the camera update, so he faces where the camera points this frame and not the one before
RunService:BindToRenderStep("CombatLock", Enum.RenderPriority.Camera.Value + 1, function(dt)
	frameDt = math.clamp(dt, 1 / 240, 0.1)
	local c = player.Character
	local hum = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not c or not hum or not root or hum.Health <= 0 then
		return
	end
	local state = c:GetAttribute("State")
	local mine = (c:GetAttribute("StreamerId") or "") ~= ""

	local freeAim = state == "Casting" and c:GetAttribute("FreeAim") == true -- minigun: he aims with the camera
	local turn = lockOn
		and (freeAim or not NO_TURN[state :: string])
		and player:GetAttribute("DevPanelOpen") ~= true
		and c:GetAttribute("LocalDash") ~= true
		and state ~= nil
	if turn then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		mouseWasSet = true
		hum.AutoRotate = false
		local look = Workspace.CurrentCamera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
		end
	else
		hum.AutoRotate = true
		if mouseWasSet then
			mouseWasSet = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end

	if mine then
		animate(hum, root, state :: string?)
	end
end)

-- Other players running ishow_speed: same animation logic (their facing/turning is handled by their own client).
RunService.RenderStepped:Connect(function()
	for _, other in Players:GetPlayers() do
		local c = other ~= player and other.Character
		if c and (c:GetAttribute("StreamerId") or "") ~= "" then
			local hum = c:FindFirstChildOfClass("Humanoid")
			local root = c:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum and root and hum.Health > 0 then
				animate(hum, root, c:GetAttribute("State") :: string?)
			end
		end
	end
end)

-- Camera watchdog: if the camera is left Scriptable without a cinematic owning it (script error, interrupted
-- sequence, respawn mid-cinematic), hand it back to the player's character after a short grace period.
local scriptableSince: number? = nil
RunService.RenderStepped:Connect(function()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if
		cam.CameraType == Enum.CameraType.Scriptable
		and player:GetAttribute("CinematicCamera") ~= true
	then
		local now = os.clock()
		scriptableSince = scriptableSince or now
		if now - scriptableSince > 0.6 then
			scriptableSince = nil
			local c = player.Character
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			cam.CameraType = Enum.CameraType.Custom
			if hum then
				cam.CameraSubject = hum
			end
			cam.FieldOfView = 70
		end
	else
		scriptableSince = nil
	end
end)

-- Speed Blitz camera lock. The server sets Model attribute "BlitzCam": "turn" during the skid + 180 spin, "follow"
-- for the run back and the punch, nil otherwise. The default camera re-reads Camera.CFrame every frame, so rotating
-- it about his root persists and nothing has to be released (no jump at the end).
--   turn:   the server rotates his root along a trapezoid-eased yaw (attribute BlitzTurnInfo = unused,
--           duration, total yaw). The camera applies the SAME curve locally every frame (not the replicated root,
--           which arrives in network steps), so the camera orbits with him: constant angle, max ~10 deg/frame.
--   follow: the camera gets his root's per-frame yaw delta plus a gentle pull toward "behind him".
local lastAngle = 0
local turnStart = 0
local lastYaw: number? = nil
local lastMode: string? = nil
local function yawOf(v: Vector3): number
	return math.atan2(-v.X, -v.Z)
end
local function wrapPi(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end
local function trapezoid(u: number): number
	local r = 0.25
	if u < r then
		return u * u / (2 * r * (1 - r))
	elseif u <= 1 - r then
		return r / (2 * (1 - r)) + (u - r) / (1 - r)
	end
	return 1 - (1 - u) * (1 - u) / (2 * r * (1 - r))
end
RunService:BindToRenderStep("BlitzCamFollow", Enum.RenderPriority.Camera.Value + 2, function(dt)
	local c = player.Character
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = Workspace.CurrentCamera
	local mode = c and c:GetAttribute("BlitzCam")
	if not c or not root or not cam or (mode ~= "turn" and mode ~= "follow") then
		lastYaw, lastMode = nil, nil
		lastAngle = 0
		return
	end
	if cam.CameraType == Enum.CameraType.Scriptable then
		return
	end
	local step = 0
	if mode == "turn" then
		local info = c:GetAttribute("BlitzTurnInfo")
		if typeof(info) ~= "Vector3" then
			return
		end
		if lastMode ~= "turn" then
			lastMode = "turn"
			lastAngle = 0
			turnStart = os.clock() -- local clock: server and client clocks are not comparable in every environment
		end
		local u = math.clamp((os.clock() - turnStart) / info.Y, 0, 1)
		local angle = info.Z * trapezoid(u)
		step = angle - lastAngle
		lastAngle = angle
	else
		local yaw = yawOf(root.CFrame.LookVector)
		if lastYaw == nil or lastMode ~= "follow" then
			lastYaw, lastMode = yaw, "follow"
			return
		end
		step = wrapPi(yaw - lastYaw)
		lastYaw = yaw
		local camYaw = yawOf(cam.CFrame.LookVector)
		step += wrapPi(yaw - camYaw) * (1 - math.exp(-1.5 * math.min(dt, 0.1)))
	end
	local pivot = CFrame.new(root.Position)
	cam.CFrame = pivot * CFrame.Angles(0, step, 0) * pivot:Inverse() * cam.CFrame
end)
