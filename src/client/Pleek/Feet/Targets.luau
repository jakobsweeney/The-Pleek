--!strict
-- Targets

--[=[
	Creates one IK target per leg in Terrain and gives it to the rig's IKControl.
	Moving a target moves the foot.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

export type Foot = {
	Control: IKControl,
	Bone: Bone,
	-- From the foot to the ankle bone above it.
	ToAnkle: CFrame,
	Target: Attachment,
	-- Where the foot rests, relative to the HumanoidRootPart.
	Rest: CFrame,
	Hip: Bone,
	-- Straight from hip to foot in the resting rig, and along the bones to the ankle.
	LegLength: number,
	BoneLength: number,
	-- How far from under the body the foot can go without straightening the leg.
	MaxReach: number,

	-- Where the foot is in the world.
	Pose: CFrame,
	-- How far the heel is raised, in radians. Applied on top of the pose.
	Heel: number,
	-- The step it is taking: where it began and how far along it is, 0 to 1.
	StepFrom: CFrame,
	-- Where it began seen from the body, relative to the foot's resting place.
	StepOffset: Vector3,
	-- How the foot was turned when it lifted, relative to the body.
	StepTurn: CFrame,
	StepProgress: number?,
}

local Targets = {}

--[=[
	The bone's place in the unanimated rig, relative to the root.
]=]
function Targets.GetRest(root: BasePart, bone: Bone): CFrame
	local cframe = bone.CFrame
	local parent = bone.Parent
	while parent and parent:IsA("Bone") do
		cframe = parent.CFrame * cframe
		parent = parent.Parent
	end
	local base = if parent and parent:IsA("BasePart") then parent.CFrame else root.CFrame
	return root.CFrame:ToObjectSpace(base * cframe)
end

local function getBoneLength(hip: Instance, ankle: Instance?): number
	local length = 0
	local current = ankle
	while current and current ~= hip and current:IsA("Bone") do
		length += current.Position.Magnitude
		current = current.Parent
	end
	return length
end

--[=[
	@return { Foot }? -- nil while the rig's IKControls are missing or unfinished.
]=]
function Targets.Create(model: Model, root: BasePart): { Foot }?
	local controls: { IKControl } = {}
	for _, name in PleekConfig.LegControls do
		local control = model:FindFirstChild(name, true)
		if not (control and control:IsA("IKControl")) then
			return nil
		end
		if not (control.ChainRoot and control.EndEffector) then
			return nil
		end
		table.insert(controls, control)
	end

	local feet: { Foot } = {}
	for _, control in controls do
		local rest = Targets.GetRest(root, control.EndEffector :: Bone)
		local hip = Targets.GetRest(root, control.ChainRoot :: Bone)
		local legLength = (hip.Position - rest.Position).Magnitude
		-- Bring the feet closer together, or further apart.
		rest += Vector3.new(rest.X * (PleekConfig.StanceWidth - 1), 0, 0)

		local target = Instance.new("Attachment")
		target.Name = `{control.Name}_Target`
		target.WorldCFrame = root.CFrame * rest
		target.Parent = Workspace.Terrain

		control.Target = target
		-- Softens the legs when the Pleek changes direction. Higher is softer, but
		-- makes the feet lag behind.
		control.SmoothTime = 0.1
		-- When it is off, Legs poses the leg.
		control.Enabled = PleekConfig.UseIKControls

		local footBone = control.EndEffector :: Bone
		table.insert(feet, {
			Control = control,
			Bone = footBone,
			ToAnkle = footBone.CFrame:Inverse(),
			Target = target,
			Rest = rest,
			Hip = control.ChainRoot :: Bone,
			LegLength = legLength,
			BoneLength = getBoneLength(control.ChainRoot :: Bone, footBone.Parent),
			MaxReach = 0,
			Pose = root.CFrame * rest,
			Heel = 0,
			StepFrom = CFrame.identity,
			StepOffset = Vector3.zero,
			StepTurn = CFrame.identity,
			StepProgress = nil,
		})
	end
	return feet
end

function Targets.Destroy(feet: { Foot })
	for _, foot in feet do
		foot.Target:Destroy()
	end
end

return table.freeze(Targets)
