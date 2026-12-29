--!strict
-- Thrown

--[=[
	Takes control of a survivor's body while the Pleek carries and throws them,
	hurts them when they hit something, and puts them on their feet right then, with a
	shield.

	A throw hurts once, at its first hit, and always by the same share of their
	health. The attribute "ThrowDamage" on the character adds these up. The server
	moves the body during the flight, so nobody can cheat their way out of it.
]=]

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)
local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)

local Ragdoll = require(ServerStorage.Scene.Pleek.Ragdoll)
local Shield = require(ServerStorage.Scene.Pleek.Shield)

type PartState = {
	Group: string,
	Massless: boolean,
	CanCollide: boolean,
	Physics: PhysicalProperties?,
}

export type Body = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	Ragdoll: Ragdoll.Ragdoll,
	-- What the body was like before.
	BreakJointsOnDeath: boolean,
	Parts: { [BasePart]: PartState },
}

-- A sudden change of speed bigger than this is a hit. Studs per second.
local HIT_CHANGE = 15
-- A hit takes a few frames. Seconds over which its changes are added up.
local HIT_TIME = 0.08

-- Three thirds do not have to add up to exactly 1.
local ALMOST_ALL = 0.999

-- The flight is over at the first hit. If that was too soft to notice: after this
-- long below this speed, or after the longest time.
local REST_SPEED = 6
local REST_TIME = 0.1
local MAX_FLIGHT_TIME = 6
-- Radians per second.
local TUMBLE = 5

-- Loose arms and legs hardly weigh anything while they are carried, or they would
-- drag the Pleek around.
local CARRIED_LIMB = PhysicalProperties.new(0.1, 0.3, 0.5)

local Thrown = {}

-- Thrown bodies pass through the Pleek that threw them.
Thrown.COLLISION_GROUP = "PleekThrown"
if not PhysicsService:IsCollisionGroupRegistered(Thrown.COLLISION_GROUP) then
	PhysicsService:RegisterCollisionGroup(Thrown.COLLISION_GROUP)
end

-- Otherwise its own arms and legs push a body apart.
PhysicsService:CollisionGroupSetCollidable(Thrown.COLLISION_GROUP, Thrown.COLLISION_GROUP, false)

local function setCollisionGroup(body: Body, group: string)
	for part in body.Parts do
		part.CollisionGroup = group
	end
end

-- Counts on top of earlier throws, whatever has healed since.
local function hurt(body: Body, share: number)
	local earlier = body.Model:GetAttribute("ThrowDamage")
	local total = share + (if typeof(earlier) == "number" then earlier else 0)
	body.Model:SetAttribute("ThrowDamage", total)

	local humanoid = body.Humanoid
	local left = if total > ALMOST_ALL then 0 else humanoid.MaxHealth * (1 - total)
	humanoid.Health = math.min(humanoid.Health, left)
end

-- Of the torso, arms and legs together. The parts can only push each other around,
-- so nothing but the world outside changes this.
local function getVelocity(body: Body): Vector3
	local mass = body.Root.AssemblyMass
	local momentum = body.Root.AssemblyLinearVelocity * mass
	for _, limb in body.Ragdoll.Limbs do
		local limbMass = limb.AssemblyMass
		momentum += limb.AssemblyLinearVelocity * limbMass
		mass += limbMass
	end
	return momentum / mass
end

-- Every part gets the speed it would have in one solid body.
local function setVelocity(body: Body, velocity: Vector3, spin: Vector3)
	local root = body.Root
	root.AssemblyLinearVelocity = velocity
	root.AssemblyAngularVelocity = spin
	for _, limb in body.Ragdoll.Limbs do
		limb.AssemblyLinearVelocity = velocity
			+ spin:Cross(limb.AssemblyCenterOfMass - root.AssemblyCenterOfMass)
		limb.AssemblyAngularVelocity = spin
	end
end

-- Turns a body upright, with its feet on the floor when there is one below it.
local function setUpright(body: Body)
	local root = body.Root
	local _, yaw = root.CFrame:ToOrientation()
	local height = body.Humanoid.HipHeight + root.Size.Y / 2
	-- R6 does not count its legs in HipHeight.
	local leg = body.Model:FindFirstChild("Left Leg")
	if leg and leg:IsA("BasePart") then
		height += leg.Size.Y
	end
	local position = root.Position

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { body.Model }
	params.RespectCanCollide = true
	local floor = Workspace:Raycast(position, Vector3.new(0, -height, 0), params)
	if floor then
		position = floor.Position + Vector3.new(0, height, 0)
	end

	local target = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	body.Model:PivotTo(target * root.CFrame:ToObjectSpace(body.Model:GetPivot()))
	setVelocity(body, Vector3.zero, Vector3.zero)
end

local function standUp(body: Body)
	for part, original in body.Parts do
		part.CollisionGroup = original.Group
	end
	body.Model:SetAttribute(GrabTarget.TAKEN_ATTRIBUTE, nil)
	if body.Humanoid.Health <= 0 or not body.Root:IsDescendantOf(Workspace) then
		return
	end

	setUpright(body)
	Ragdoll.Stop(body.Ragdoll)
	body.Humanoid.BreakJointsOnDeath = body.BreakJointsOnDeath
	body.Humanoid.PlatformStand = false
	Shield.Give(body.Model, PleekConfig.ShieldTime)
	local player = Players:GetPlayerFromCharacter(body.Model)
	if player then
		-- GetUp on their client skips the slow getting up of Roblox.
		body.Root:SetNetworkOwner(player)
	else
		body.Humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end
end

--[=[
	Makes a character limp and weightless, ready to be carried. A body that dies
	stays limp.

	@param group string -- Collision group while they are carried.
]=]
function Thrown.TakeControl(model: Model, root: BasePart, humanoid: Humanoid, group: string): Body
	local body: Body = {
		Model = model,
		Root = root,
		Humanoid = humanoid,
		Ragdoll = Ragdoll.Start(model),
		BreakJointsOnDeath = humanoid.BreakJointsOnDeath,
		Parts = {},
	}
	humanoid.BreakJointsOnDeath = false
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			body.Parts[descendant] = {
				Group = descendant.CollisionGroup,
				Massless = descendant.Massless,
				CanCollide = descendant.CanCollide,
				Physics = descendant.CustomPhysicalProperties,
			}
			descendant.Massless = true
			-- The collision group is not enough: a loose leg below the Pleek could
			-- still count as the floor it stands on.
			descendant.CanCollide = false
		end
	end
	for _, limb in body.Ragdoll.Limbs do
		limb.CustomPhysicalProperties = CARRIED_LIMB
	end
	setCollisionGroup(body, group)
	humanoid.Sit = false
	humanoid.PlatformStand = true
	-- One body now has two Humanoids. This one would try to stand on the floor by
	-- itself and push the Pleek up and down.
	humanoid.EvaluateStateMachine = false
	model:SetAttribute(GrabTarget.TAKEN_ATTRIBUTE, true)
	return body
end

--[=[
	Sends a body flying. It is on its feet again as soon as it hits something, or right
	away without a velocity.

	@param damage number -- The share of their health this throw takes, from 0 to 1.
	@param canHurt () -> boolean -- Asked at every hit.
]=]
function Thrown.Launch(body: Body, velocity: Vector3, damage: number, canHurt: () -> boolean)
	local root = body.Root
	for part, original in body.Parts do
		part.Massless = original.Massless
		part.CanCollide = original.CanCollide
		part.CustomPhysicalProperties = original.Physics
	end
	setCollisionGroup(body, Thrown.COLLISION_GROUP)
	-- Without this it could not die either.
	body.Humanoid.EvaluateStateMachine = true
	if body.Humanoid.Health <= 0 then
		return
	end

	root:SetNetworkOwner(nil)
	if velocity.Magnitude == 0 then
		standUp(body)
		return
	end
	setVelocity(body, velocity, root.CFrame.RightVector * TUMBLE)

	local lastVelocity = getVelocity(body)
	-- Changes of speed in the last moments.
	local change = 0
	local flightTime = 0
	local restTime = 0

	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		if body.Humanoid.Health <= 0 or not root:IsDescendantOf(Workspace) then
			connection:Disconnect()
			return
		end

		local now = getVelocity(body)
		local falling = Vector3.new(0, -Workspace.Gravity * dt, 0)
		change = change * math.exp(-dt / HIT_TIME) + (now - lastVelocity - falling).Magnitude
		lastVelocity = now

		local hasHit = change > HIT_CHANGE
		if hasHit and canHurt() then
			hurt(body, damage)
			if body.Humanoid.Health <= 0 then
				connection:Disconnect()
				return
			end
		end

		flightTime += dt
		restTime = if now.Magnitude < REST_SPEED then restTime + dt else 0
		if hasHit or restTime > REST_TIME or flightTime > MAX_FLIGHT_TIME then
			connection:Disconnect()
			standUp(body)
		end
	end)
end

return table.freeze(Thrown)
