--!strict
-- Solid

--[=[
	Gives every part of a limp body its own collision, down to the hands and feet.

	A Humanoid keeps changing the collision of its own parts. So those stop colliding
	altogether, and an invisible part inside each of them does it instead. Bodies
	collide with the map, with players and with each other, but not with the Pleek,
	which could get stuck on them.
]=]

local PhysicsService = game:GetService("PhysicsService")

local COLLIDER_NAME = "RagdollCollider"
local JOINT_NAME = "RagdollJoint"
local ROOT_NAME = "HumanoidRootPart"
-- Compared to the part, so that neighbours do not rub against each other.
local COLLIDER_SCALE = 0.85

local Solid = {}

Solid.COLLISION_GROUP = "Body"
-- For the parts that stopped colliding.
local SHELL_GROUP = "BodyShell"

for _, group in { Solid.COLLISION_GROUP, SHELL_GROUP } do
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
end
-- What makes them solid is the group Body, so this one passes through everything.
for _, group in PhysicsService:GetRegisteredCollisionGroups() do
	PhysicsService:CollisionGroupSetCollidable(SHELL_GROUP, group.name, false)
end

local function addCollider(part: BasePart): BasePart
	local collider = Instance.new("Part")
	collider.Name = COLLIDER_NAME
	collider.Size = part.Size * COLLIDER_SCALE
	collider.CFrame = part.CFrame
	collider.Transparency = 1
	collider.CastShadow = false
	collider.Massless = true
	collider.CanQuery = false
	collider.CanTouch = false
	collider.CollisionGroup = Solid.COLLISION_GROUP

	local weld = Instance.new("Weld")
	weld.Part0 = part
	weld.Part1 = collider
	weld.Parent = collider
	collider.Parent = part.Parent
	return collider
end

local function ignoreEachOther(part0: BasePart, part1: BasePart)
	local constraint = Instance.new("NoCollisionConstraint")
	constraint.Part0 = part0
	constraint.Part1 = part1
	constraint.Parent = part1
end

--[=[
	Call this after Ragdoll.Start.
]=]
function Solid.Make(model: Model)
	-- Those of the ragdoll are only for its arms and legs.
	for _, child in model:GetDescendants() do
		if child.Name == COLLIDER_NAME then
			child:Destroy()
		end
	end

	local colliders: { [Instance]: BasePart } = {}
	for _, part in model:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		part.CollisionGroup = SHELL_GROUP
		part.CanCollide = false
		-- Hats and tools are deeper in the model and stay soft.
		if part.Parent == model and part.Name ~= ROOT_NAME then
			colliders[part] = addCollider(part)
		end
	end

	-- Parts that share a joint overlap there and would push each other away.
	for _, joint in model:GetDescendants() do
		if joint.Name == JOINT_NAME and joint:IsA("Constraint") then
			local attachment0, attachment1 = joint.Attachment0, joint.Attachment1
			local collider0 = if attachment0 and attachment0.Parent then colliders[attachment0.Parent] else nil
			local collider1 = if attachment1 and attachment1.Parent then colliders[attachment1.Parent] else nil
			if collider0 and collider1 then
				ignoreEachOther(collider0, collider1)
			end
		end
	end
end

return table.freeze(Solid)
