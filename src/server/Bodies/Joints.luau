--!strict
-- Joints

--[=[
	Remembers how the parts of a character are connected, and connects them again
	after they broke. Resetting a character kills it by breaking all its joints,
	whatever BreakJointsOnDeath says, so there would be nothing left to hang limp.
]=]

local COLLIDER_NAME = "RagdollCollider"
local RAGDOLL_JOINT_NAME = "RagdollJoint"

type Record = {
	Part0: BasePart,
	Part1: BasePart,
}

-- By the joint, which keeps its offsets even after it was destroyed.
export type Joints = { [Instance]: Record }

local Joints = {}

-- AnimationConstraints connect the parts of current avatars. They have the same
-- properties as a Motor6D, but the types do not know that.
local function isJoint(instance: Instance): boolean
	return instance:IsA("JointInstance") or instance:IsA("AnimationConstraint")
end

local function remember(joints: Joints, instance: Instance)
	if not isJoint(instance) then
		return
	end
	local joint = instance :: any
	local part0: BasePart?, part1: BasePart? = joint.Part0, joint.Part1
	if part0 and part1 and part1.Name ~= COLLIDER_NAME then
		joints[instance] = { Part0 = part0, Part1 = part1 }
	end
end

--[=[
	Keeps up with joints that are added later, like those of hats.
]=]
function Joints.Watch(model: Model): Joints
	local joints: Joints = {}
	model.DescendantAdded:Connect(function(descendant: Instance)
		-- Its parts are often set just after it is added.
		task.defer(remember, joints, descendant)
	end)
	for _, descendant in model:GetDescendants() do
		remember(joints, descendant)
	end
	return joints
end

--[=[
	@return number -- How many joints were broken.
]=]
function Joints.Mend(joints: Joints, model: Model): number
	local mended = 0
	for instance, record in joints do
		local joint = instance :: any
		local part0, part1 = record.Part0, record.Part1
		-- Parts are replaced while an avatar loads, and hats can be taken off.
		if not (part0:IsDescendantOf(model) and part1:IsDescendantOf(model)) then
			continue
		end
		-- This one is loose on purpose.
		if part1:FindFirstChild(RAGDOLL_JOINT_NAME) then
			continue
		end
		if instance:IsDescendantOf(model) and joint.Part0 == part0 and joint.Part1 == part1 and joint.Enabled then
			continue
		end

		local new = Instance.new(if instance:IsA("Weld") then "Weld" else "Motor6D") :: any
		new.Name = instance.Name
		new.C0 = joint.C0
		new.C1 = joint.C1
		new.Part0 = part0
		new.Part1 = part1
		new.Parent = part1
		instance:Destroy()
		mended += 1
	end
	return mended
end

return table.freeze(Joints)
