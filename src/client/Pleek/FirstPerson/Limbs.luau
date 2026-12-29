--!strict
-- Limbs

--[=[
	Keeps the loose arms and legs of a carried survivor attached while the script
	moves their torso. The physics only moves them a moment later and would tug them
	back into place every frame, which shakes them.

	Each limb is shifted, not turned, so it still swings behind the movement.
]=]

type Joint = {
	-- On the part it hangs from, and on the limb itself.
	Socket: Attachment,
	Top: Attachment,
	Limb: BasePart,
}

export type Limbs = {
	Survivor: Model?,
	-- From the torso outwards.
	Joints: { Joint },
}

-- Given by the server's Ragdoll.
local JOINT_NAME = "RagdollJoint"
local JOINT_COUNT = 8

local Limbs = {}

local function findJoints(survivor: Model): { Joint }
	local upper: { Joint } = {}
	local lower: { Joint } = {}
	for _, descendant in survivor:GetDescendants() do
		if descendant:IsA("Constraint") and descendant.Name == JOINT_NAME then
			local socket, top = descendant.Attachment0, descendant.Attachment1
			local limb = top and top.Parent
			if socket and top and limb and limb:IsA("BasePart") then
				-- Shoulders and hips are balls, elbows and knees are hinges.
				local list = if descendant:IsA("BallSocketConstraint") then upper else lower
				table.insert(list, { Socket = socket, Top = top, Limb = limb })
			end
		end
	end
	return table.move(lower, 1, #lower, #upper + 1, upper)
end

function Limbs.Create(): Limbs
	return { Survivor = nil, Joints = {} }
end

--[=[
	Call this right after moving the survivor.

	@param survivor Model? -- Who is held now, or nil.
]=]
function Limbs.Update(limbs: Limbs, survivor: Model?)
	if survivor ~= limbs.Survivor then
		limbs.Survivor = survivor
		limbs.Joints = {}
	end
	-- They can arrive a moment after the survivor.
	if survivor and #limbs.Joints < JOINT_COUNT then
		limbs.Joints = findJoints(survivor)
	end

	for _, joint in limbs.Joints do
		joint.Limb.CFrame += joint.Socket.WorldPosition - joint.Top.WorldPosition
	end
end

return table.freeze(Limbs)
