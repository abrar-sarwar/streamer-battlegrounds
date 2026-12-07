--!strict
-- Client-only stretchy "rubber" arm visual. Hides the real arm and draws a shaft (cylinder) from the
-- shoulder to a fist, so punches can extend any distance. Purely cosmetic; damage is server-side.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RubberArm = {}
RubberArm.__index = RubberArm

export type Arm = typeof(setmetatable(
	{} :: {
		Model: Model,
		Side: number,
		Folder: Folder,
		Shaft: Part,
		Fist: Part,
		Hidden: { BasePart },
		Thickness: number,
		FistSize: number,
		Dead: boolean,
		Conn: RBXScriptConnection?,
	},
	RubberArm
))

local function mk(parent: Instance, shape: Enum.PartType, color: Color3): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Parent = parent
	return p
end

-- side: "Right" or "Left". opts.Thickness (default 1), opts.FistSize (default 1.7), opts.Color override.
function RubberArm.new(
	model: Model,
	sideName: string,
	opts: { Thickness: number?, FistSize: number?, Color: Color3? }?
): Arm
	local o = opts or {}
	local upper = model:FindFirstChild(sideName .. "UpperArm") :: BasePart?
	local hidden: { BasePart } = {}
	for _, n in { "UpperArm", "LowerArm", "Hand" } do
		local part = model:FindFirstChild(sideName .. n)
		if part and part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
			table.insert(hidden, part)
		end
	end
	local color = o.Color or (if upper then upper.Color else Color3.fromRGB(240, 190, 150))
	local folder = Instance.new("Folder")
	folder.Name = "RubberArm"
	folder.Parent = Workspace
	local self = setmetatable({
		Model = model,
		Side = if sideName == "Right" then 1 else -1,
		Folder = folder,
		Shaft = mk(folder, Enum.PartType.Cylinder, color),
		Fist = mk(folder, Enum.PartType.Ball, color),
		Hidden = hidden,
		Thickness = o.Thickness or 1,
		FistSize = o.FistSize or 1.7,
		Dead = false,
		Conn = nil,
	}, RubberArm)
	self.Fist.Size = Vector3.one * self.FistSize
	return self
end

function RubberArm.Shoulder(self: Arm): Vector3
	local torso = self.Model:FindFirstChild("UpperTorso") :: BasePart?
	if torso then
		return torso.CFrame:PointToWorldSpace(Vector3.new(1.5 * self.Side, 0.6, 0))
	end
	local root = self.Model:FindFirstChild("HumanoidRootPart") :: BasePart
	return root.Position + Vector3.new(0, 1, 0)
end

-- Draw the arm reaching to `pos` right now. fistScale multiplies the fist (giant punches).
function RubberArm.SetTarget(self: Arm, pos: Vector3, fistScale: number?)
	if self.Dead then
		return
	end
	local from = self:Shoulder()
	local delta = pos - from
	local len = math.max(delta.Magnitude, 0.2)
	local dir = delta / len
	local thin = math.clamp(10 / len, 0.45, 1) * self.Thickness
	local mid = from + dir * (len / 2)
	self.Shaft.Size = Vector3.new(len, thin, thin)
	self.Shaft.CFrame = CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.pi / 2, 0)
	local s = self.FistSize * (fistScale or 1)
	self.Fist.Size = Vector3.one * s
	self.Fist.CFrame = CFrame.lookAt(pos, pos + dir)
end

-- Extend to `target` (Vector3 or a function returning one, so it can track a moving victim), hold, retract,
-- then destroy itself. onImpact fires once when the fist arrives. Returns immediately.
function RubberArm.Punch(
	self: Arm,
	target: Vector3 | () -> Vector3,
	outTime: number,
	holdTime: number,
	backTime: number,
	onImpact: (() -> ())?,
	fistScale: number?
)
	local t0 = os.clock()
	local impacted = false
	local function tgt(): Vector3
		if typeof(target) == "function" then
			return (target :: () -> Vector3)()
		end
		return target :: Vector3
	end
	self.Conn = RunService.RenderStepped:Connect(function()
		if self.Dead then
			return
		end
		local t = os.clock() - t0
		local from = self:Shoulder()
		local goal = tgt()
		if t < outTime then
			local a = t / outTime
			a = 1 - (1 - a) ^ 3 -- ease-out: fast launch
			self:SetTarget(from:Lerp(goal, a), fistScale)
		elseif t < outTime + holdTime then
			if not impacted then
				impacted = true
				if onImpact then
					task.spawn(onImpact)
				end
			end
			self:SetTarget(goal, fistScale)
		elseif t < outTime + holdTime + backTime then
			local a = (t - outTime - holdTime) / backTime
			self:SetTarget(goal:Lerp(from, a * a), fistScale)
		else
			self:Destroy()
		end
	end)
end

function RubberArm.Destroy(self: Arm)
	if self.Dead then
		return
	end
	self.Dead = true
	if self.Conn then
		self.Conn:Disconnect()
	end
	for _, p in self.Hidden do
		if p.Parent then
			p.LocalTransparencyModifier = 0
		end
	end
	self.Folder:Destroy()
end

return RubberArm
