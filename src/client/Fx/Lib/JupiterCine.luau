--!strict
-- Shared cinematic camera for the Jupiter event (client only). One owner of the camera at a time, blended shots,
-- and three independent ways out so a player can never be left with a locked camera:
--   1. End() (the scene finished), 2. the shot clock (every shot has a hard max length, default 40 s),
--   3. Release() from the event's "Reset" message. Anything throwing inside a shot function also ends it.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local Cine = {}

type ShotFn = (t: number) -> (CFrame, number?)

local active = false
local shotFn: ShotFn? = nil
local shotStart = 0.0
local shotMax = 0.0
local blendFrom: CFrame? = nil
local blendT = 0.0
local blendLen = 0.8
local lastCf: CFrame? = nil
local savedType: Enum.CameraType? = nil
local savedFov = 70
local savedSubject: Instance? = nil
local conn: RBXScriptConnection? = nil

function Cine.IsActive(): boolean
	return active
end

-- the dev/test panels draw over cinematics: hide them for the shot and put them back after
local HIDE = { "DevPanel", "CharacterSelect", "SettingsMenu", "CombatHud", "Chat" }
local hidden: { ScreenGui } = {}
local function hideCharacter(on: boolean)
	if on then
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if not pg then
			return
		end
		for _, name in HIDE do
			local g = pg:FindFirstChild(name)
			if g and g:IsA("ScreenGui") and g.Enabled then
				g.Enabled = false
				table.insert(hidden, g)
			end
		end
	else
		for _, g in hidden do
			if g.Parent then
				g.Enabled = true
			end
		end
		table.clear(hidden)
	end
end

function Cine.End()
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if active then
		active = false
		local cam = Workspace.CurrentCamera
		if cam then
			cam.CameraType = savedType or Enum.CameraType.Custom
			cam.FieldOfView = savedFov
			if savedSubject then
				cam.CameraSubject = savedSubject
			end
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum and cam.CameraType == Enum.CameraType.Custom then
				cam.CameraSubject = hum
			end
		end
	end
	shotFn = nil
	blendFrom = nil
	lastCf = nil
	hideCharacter(false)
end
Cine.Release = Cine.End

-- Starts (or replaces) the current shot. `maxSeconds` is the hard cap for this shot. `blend`: seconds to glide from
-- the previous camera pose.
function Cine.Shot(fn: ShotFn, maxSeconds: number?, blend: number?)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if not active then
		active = true
		savedType = cam.CameraType
		savedFov = cam.FieldOfView
		savedSubject = cam.CameraSubject
		cam.CameraType = Enum.CameraType.Scriptable
		lastCf = cam.CFrame
		hideCharacter(true)
	end
	shotFn = fn
	shotStart = os.clock()
	shotMax = maxSeconds or 40
	blendFrom = lastCf or cam.CFrame
	blendLen = blend or 0.8
	blendT = 0
	if not conn then
		conn = RunService.RenderStepped:Connect(function(dt)
			local c = Workspace.CurrentCamera
			local f = shotFn
			if not c or not f then
				return Cine.End()
			end
			local t = os.clock() - shotStart
			if t > shotMax then
				return Cine.End()
			end
			local ok, cf, fov = pcall(f, t)
			if not ok or typeof(cf) ~= "CFrame" then
				warn("[Jupiter] cinematic shot failed, restoring camera: " .. tostring(cf))
				return Cine.End()
			end
			blendT += dt
			local pose = cf :: CFrame
			local from = blendFrom
			if from and blendT < blendLen then
				local a = blendT / blendLen
				pose = from:Lerp(pose, a * a * (3 - 2 * a))
			end
			c.CFrame = pose
			lastCf = pose
			if type(fov) == "number" then
				c.FieldOfView = fov
			end
		end)
	end
end

-- Convenience: look from `from` at `target`, with an optional tween of the position over `seconds`.
function Cine.LookAt(from: Vector3, target: Vector3): CFrame
	return CFrame.lookAt(from, target)
end

return Cine
