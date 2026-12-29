--!strict
-- Feet

--[=[
	Walks the legs of every Pleek this client can see.

	- Targets creates the IK targets.
	- Stepping decides where the feet go.
	- Weight moves the hips and the body with the steps.
	- Legs bends the legs to reach the targets.
	- Footsteps plays the sounds.
	- This module finds the Pleeks and runs all of it every frame.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Log = require(ReplicatedStorage.Util.Debug).Log
local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local Footsteps = require("@self/Footsteps")
local Legs = require("@self/Legs")
local Stepping = require("@self/Stepping")
local Targets = require("@self/Targets")
local Weight = require("@self/Weight")

local logger = Log:ForContext("PleekFeet")

type Pleek = {
	Root: BasePart,
	Humanoid: Humanoid,
	Feet: { Targets.Foot },
	-- Empty while the rig's IKControls do the work.
	Legs: { Legs.Leg },
	Gait: Stepping.Gait,
	Footsteps: Footsteps.Footsteps,
	Weight: Weight.Weight?,
	Params: RaycastParams,
}

local TAG = "Pleek"
local FIND_ATTEMPTS = 50
local FIND_INTERVAL = 0.2

local pleeks: { [Model]: Pleek } = {}

local function createPleek(model: Model): Pleek?
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		return nil
	end

	local feet = Targets.Create(model, root)
	if not feet then
		return nil
	end

	local legs: { Legs.Leg } = {}
	if not PleekConfig.UseIKControls then
		for _, foot in feet do
			local leg = Legs.Create(foot, root)
			if leg then
				table.insert(legs, leg)
			else
				logger:Warn("{Leg} is not thigh, shin, ankle, foot; using its IKControl", foot.Control.Name)
				foot.Control.Enabled = true
			end
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.RespectCanCollide = true

	return {
		Root = root,
		Humanoid = humanoid,
		Feet = feet,
		Legs = legs,
		Gait = Stepping.CreateGait(),
		Footsteps = Footsteps.Create(root),
		Weight = Weight.Create(model, root),
		Params = params,
	}
end

local function removePleek(model: Model)
	local pleek = pleeks[model]
	if pleek then
		pleeks[model] = nil
		Targets.Destroy(pleek.Feet)
		Footsteps.Destroy(pleek.Footsteps)
		if pleek.Weight then
			Weight.Destroy(pleek.Weight)
		end
	end
end

local function updatePleek(pleek: Pleek, dt: number)
	local root = pleek.Root
	local velocity = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local floorY = root.Position.Y - root.Size.Y / 2 - pleek.Humanoid.HipHeight

	-- Physics moves the body after the IK is solved. Without allowing for that,
	-- planted feet shake.
	local bodyMove = velocity * dt
	Stepping.Update(pleek.Gait, pleek.Feet, root.CFrame + bodyMove, velocity, floorY, pleek.Params, dt)
	Footsteps.Update(pleek.Footsteps, pleek.Feet, velocity)
	for _, foot in pleek.Feet do
		local heel = CFrame.fromAxisAngle(root.CFrame.RightVector, -foot.Heel)
		foot.Target.WorldCFrame = CFrame.new(foot.Pose.Position - bodyMove) * heel * foot.Pose.Rotation
	end
	if pleek.Weight then
		Weight.Update(pleek.Weight, pleek.Feet, root.CFrame, velocity, dt)
	end
end

local function onPleekAdded(instance: Instance)
	-- A display copy in the map can carry the tag too.
	if not instance:IsA("Model") or not instance:GetAttribute("IsPleek") then
		return
	end

	-- The rig can arrive a moment after the model.
	for _ = 1, FIND_ATTEMPTS do
		if pleeks[instance] or not instance:IsDescendantOf(Workspace) then
			return
		end
		local pleek = createPleek(instance)
		if pleek then
			pleeks[instance] = pleek
			return
		end
		task.wait(FIND_INTERVAL)
	end
	logger:Warn("{Model} has no working leg IKControls; check LegControls in Configs.Pleek", instance.Name)
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(onPleekAdded)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance: Instance)
	removePleek(instance :: Model)
end)
for _, instance in CollectionService:GetTagged(TAG) do
	task.spawn(onPleekAdded, instance)
end

-- Not a Stepper event: PreAnimation is the last event before IK is solved.
RunService.PreAnimation:Connect(function(dt: number)
	for model, pleek in pleeks do
		if model:IsDescendantOf(Workspace) and pleek.Root:IsDescendantOf(model) then
			updatePleek(pleek, dt)
		else
			removePleek(model)
		end
	end
end)

-- After the animation, which would overwrite the legs, and before physics.
RunService.PreSimulation:Connect(function()
	for model, pleek in pleeks do
		if model:IsDescendantOf(Workspace) and pleek.Root:IsDescendantOf(model) then
			for _, leg in pleek.Legs do
				Legs.Update(leg, pleek.Root.CFrame)
			end
		end
	end
end)

return nil
