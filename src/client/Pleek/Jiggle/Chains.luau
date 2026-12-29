--!strict
-- Chains

--[=[
	Lets SmartBone2 move the Pleek's bones while its animations play.

	SmartBone2 overwrites a bone's rest position with its animated one, which adds
	the animation of the body twice. So it gets an invisible copy of each chain of
	bones instead, and only the bending is copied back, on top of the animation.
]=]

local CollectionService = game:GetService("CollectionService")

export type Settings = {
	Elasticity: number,
	Damping: number,
	Stiffness: number,
}

type Joint = {
	Bone: Bone,
	Copy: Bone,
	-- Undoes the rotation the bone has without any animation.
	RestInverse: CFrame,
	-- Turns the copy, which points at the next joint, into the real bone.
	Align: CFrame,
	Animated: CFrame,
	Written: CFrame,
}

type Chain = {
	Root: Bone,
	Joints: { Joint },
}

export type Group = {
	-- The bone that carries the chains.
	Parent: Bone,
	Part: BasePart,
	Chains: { Chain },
}

local TAG = "SmartBone"
-- SmartBone2 stops when this box is off screen.
local PART_SIZE = Vector3.new(4, 4, 4)
-- Studs from the camera where the jiggle gets less smooth, and where it stops.
local THROTTLE_DISTANCE = 80
local ACTIVATION_DISTANCE = 200

local function createBone(name: string, cframe: CFrame, parent: Instance): Bone
	local bone = Instance.new("Bone")
	bone.Name = name
	bone.CFrame = cframe
	bone.Parent = parent
	return bone
end

local function getBones(first: Bone): { Bone }
	local bones = {}
	local bone: Bone? = first
	while bone do
		table.insert(bones, bone)
		bone = bone:FindFirstChildWhichIsA("Bone")
	end
	return bones
end

local function createChain(first: Bone, part: BasePart): Chain
	local bones = getBones(first)

	-- Where every bone is at rest, seen from the bone that carries the chain.
	local rests: { CFrame } = {}
	local rest = CFrame.identity
	for index, bone in bones do
		rest *= bone.CFrame
		rests[index] = rest
	end
	-- The last bone has no next one, so it gets an end as far as the one before.
	local last = bones[#bones]
	local tail = rest.Position + rest.UpVector * last.CFrame.Position.Magnitude

	-- SmartBone2 bends a bone towards the next one, measured from its UpVector.
	local copies: { CFrame } = {}
	for index, bone in rests do
		local nextPosition = if rests[index + 1] then rests[index + 1].Position else tail
		local turn = CFrame.fromRotationBetweenVectors(bone.UpVector, (nextPosition - bone.Position).Unit)
		copies[index] = CFrame.new(bone.Position) * turn * bone.Rotation
	end

	-- The first bone in SmartBone2 cannot bend properly, so it is an extra one.
	local rootCFrame = copies[1] * CFrame.new(0, -1, 0)
	local root = createBone(`{first.Name}_Root`, rootCFrame, part)

	local joints: { Joint } = {}
	local parent, parentCFrame = root, rootCFrame
	for index, bone in bones do
		local copy = createBone(bone.Name, parentCFrame:ToObjectSpace(copies[index]), parent)
		table.insert(joints, {
			Bone = bone,
			Copy = copy,
			RestInverse = bone.CFrame.Rotation:Inverse(),
			Align = copies[index].Rotation:ToObjectSpace(rests[index].Rotation),
			Animated = bone.Transform,
			Written = bone.Transform,
		})
		parent, parentCFrame = copy, copies[index]
	end
	createBone(`{last.Name}_Tail`, CFrame.new(parentCFrame:PointToObjectSpace(tail)), parent)

	return { Root = root, Joints = joints }
end

local Chains = {}

-- All first bones must hang on the same parent bone.
function Chains.Create(firstBones: { Bone }, settings: Settings, folder: Instance): Group?
	local parent = firstBones[1].Parent
	if not (parent and parent:IsA("Bone")) then
		return nil
	end

	local part = Instance.new("Part")
	part.Name = firstBones[1].Name
	part.Size = PART_SIZE
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CFrame = parent.TransformedWorldCFrame

	local chains: { Chain } = {}
	local roots: { string } = {}
	for _, first in firstBones do
		local chain = createChain(first, part)
		table.insert(chains, chain)
		table.insert(roots, chain.Root.Name)
	end

	part:SetAttribute("Roots", table.concat(roots, ","))
	part:SetAttribute("Elasticity", settings.Elasticity)
	part:SetAttribute("Damping", settings.Damping)
	part:SetAttribute("Stiffness", settings.Stiffness)
	-- The model already hangs the way it should; gravity would make it sag.
	part:SetAttribute("Gravity", Vector3.zero)
	part:SetAttribute("Force", Vector3.zero)
	part:SetAttribute("WindType", "")
	part:SetAttribute("AnchorDepth", 1)
	part:SetAttribute("AnchorsRotate", true)
	part:SetAttribute("ThrottleDistance", THROTTLE_DISTANCE)
	part:SetAttribute("ActivationDistance", ACTIVATION_DISTANCE)
	part.Parent = folder
	-- Last, because SmartBone2 reads everything above when it sees the tag.
	CollectionService:AddTag(part, TAG)

	return { Parent = parent, Part = part, Chains = chains }
end

-- Call this after the animation and before physics.
function Chains.Update(group: Group)
	for _, chain in group.Chains do
		local copyRotation = chain.Root.CFrame.Rotation
		local parentRotation = CFrame.identity
		for _, joint in chain.Joints do
			copyRotation *= joint.Copy.CFrame.Rotation
			local rotation = copyRotation * joint.Align
			local bend = joint.RestInverse * parentRotation:ToObjectSpace(rotation)
			parentRotation = rotation

			-- An animation without this bone leaves the last bend in it, and adding
			-- to that would wind the bone up.
			local bone = joint.Bone
			if bone.Transform ~= joint.Written then
				joint.Animated = bone.Transform
			end
			bone.Transform = joint.Animated * bend
			joint.Written = bone.Transform
		end
	end
	-- After the bending, because some chains hang on bones that move too.
	group.Part.CFrame = group.Parent.TransformedWorldCFrame
end

function Chains.Destroy(group: Group)
	group.Part:Destroy()
end

return Chains
