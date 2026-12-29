--!strict
-- Ragdoll

--[=[
	Makes the arms and legs of a character hang loose, and puts them back.

	The torso and head stay in one piece, so whoever holds the body has something
	solid to hold. Works with the AnimationConstraints of current avatars and with
	the Motor6Ds of older ones.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Util.Debug).Log

local logger = Log:ForContext("PleekRagdoll")

-- A ball swings up to Angle degrees away from hanging straight down. A hinge
-- bends from straight to Angle degrees; positive is forward.
type Joint = {
	Kind: "Ball" | "Hinge",
	Angle: number,
}

export type Ragdoll = {
	-- The arms and legs, every part of them that moves by itself.
	Limbs: { BasePart },
	-- Joints and constraints that were on before.
	Disabled: { Instance },
	Added: { Instance },
}

-- By the part that hangs from the joint. The names with a space are R6.
local JOINTS: { [string]: Joint } = {
	LeftUpperArm = { Kind = "Ball", Angle = 100 },
	RightUpperArm = { Kind = "Ball", Angle = 100 },
	LeftLowerArm = { Kind = "Hinge", Angle = 130 },
	RightLowerArm = { Kind = "Hinge", Angle = 130 },
	LeftUpperLeg = { Kind = "Ball", Angle = 75 },
	RightUpperLeg = { Kind = "Ball", Angle = 75 },
	LeftLowerLeg = { Kind = "Hinge", Angle = -130 },
	RightLowerLeg = { Kind = "Hinge", Angle = -130 },
	["Left Arm"] = { Kind = "Ball", Angle = 100 },
	["Right Arm"] = { Kind = "Ball", Angle = 100 },
	["Left Leg"] = { Kind = "Ball", Angle = 75 },
	["Right Leg"] = { Kind = "Ball", Angle = 75 },
}
local TWIST = 40
-- Turns the X axis, which a ball swings around, to point down the limb.
local POINT_DOWN = CFrame.Angles(0, 0, -math.pi / 2)
-- Compared to the limb, so joints do not rub against each other.
local COLLIDER_SCALE = 0.8

local Ragdoll = {}

local function addAttachment(ragdoll: Ragdoll, part: BasePart, cframe: CFrame): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = "RagdollAttachment"
	attachment.CFrame = cframe
	attachment.Parent = part
	table.insert(ragdoll.Added, attachment)
	return attachment
end

local function addConstraint(ragdoll: Ragdoll, joint: Joint, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame)
	-- How the limb is turned in the rest pose, seen from the part it hangs from.
	local limbRest = c0.Rotation * c1.Rotation:Inverse()
	local constraint: Constraint
	local turn0: CFrame
	local turn1: CFrame

	if joint.Kind == "Ball" then
		local ball = Instance.new("BallSocketConstraint")
		ball.LimitsEnabled = true
		ball.UpperAngle = joint.Angle
		ball.TwistLimitsEnabled = true
		ball.TwistLowerAngle = -TWIST
		ball.TwistUpperAngle = TWIST
		constraint = ball
		turn0 = POINT_DOWN
		turn1 = POINT_DOWN
	else
		-- Zero is halfway the bend, which makes both limits the same.
		local half = joint.Angle / 2
		local hinge = Instance.new("HingeConstraint")
		hinge.LimitsEnabled = true
		hinge.LowerAngle = -math.abs(half)
		hinge.UpperAngle = math.abs(half)
		constraint = hinge
		turn0 = CFrame.Angles(math.rad(half), 0, 0)
		turn1 = CFrame.identity
	end

	constraint.Name = "RagdollJoint"
	constraint.Attachment0 = addAttachment(ragdoll, part0, CFrame.new(c0.Position) * turn0)
	constraint.Attachment1 = addAttachment(ragdoll, part1, CFrame.new(c1.Position) * limbRest:Inverse() * turn1)
	constraint.Parent = part1
	table.insert(ragdoll.Added, constraint)
end

-- A Humanoid keeps switching off the collision of its own limbs, which would let
-- them sink into the floor. It leaves other parts alone.
local function addCollider(ragdoll: Ragdoll, limb: BasePart)
	local collider = Instance.new("Part")
	collider.Name = "RagdollCollider"
	collider.Size = limb.Size * COLLIDER_SCALE
	collider.CFrame = limb.CFrame
	collider.Transparency = 1
	collider.CastShadow = false
	collider.Massless = true
	collider.CanQuery = false
	collider.CanTouch = false

	local weld = Instance.new("Weld")
	weld.Part0 = limb
	weld.Part1 = collider
	weld.Parent = collider
	collider.Parent = limb.Parent
	table.insert(ragdoll.Added, collider)
end

--[=[
	The colliders it adds collide with everything, so choose a collision group for
	them right away.
]=]
function Ragdoll.Start(model: Model): Ragdoll
	local ragdoll: Ragdoll = { Limbs = {}, Disabled = {}, Added = {} }

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BallSocketConstraint") then
			-- Current avatars bring their own, with limits we do not choose.
			if descendant.Enabled then
				descendant.Enabled = false
				table.insert(ragdoll.Disabled, descendant)
			end
		elseif descendant:IsA("AnimationConstraint") or descendant:IsA("Motor6D") then
			-- Both have these, but the types do not know that.
			local motor = descendant :: any
			local part0: BasePart?, part1: BasePart? = motor.Part0, motor.Part1
			local joint = if part1 then JOINTS[part1.Name] else nil
			if part0 and part1 and joint and motor.Enabled then
				addConstraint(ragdoll, joint, part0, part1, motor.C0, motor.C1)
				motor.Enabled = false
				table.insert(ragdoll.Disabled, motor)
				table.insert(ragdoll.Limbs, part1)
			end
		end
	end

	for _, limb in ragdoll.Limbs do
		addCollider(ragdoll, limb)
	end
	if #ragdoll.Limbs == 0 then
		logger:Warn("{Model} has no joints to loosen, so it stays stiff", model.Name)
	end
	return ragdoll
end

function Ragdoll.Stop(ragdoll: Ragdoll)
	for _, added in ragdoll.Added do
		added:Destroy()
	end
	for _, disabled in ragdoll.Disabled do
		(disabled :: any).Enabled = true
	end
end

return table.freeze(Ragdoll)
