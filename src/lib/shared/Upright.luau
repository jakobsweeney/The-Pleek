--!strict
-- Upright

--[=[
	Works out where a character stands after lying or tumbling: upright, facing the
	same way, with its feet on the floor when there is one below it.
]=]

local Workspace = game:GetService("Workspace")

local Upright = {}

--[=[
	@return number -- How high the middle of the HumanoidRootPart is above the floor.
]=]
function Upright.GetRootHeight(model: Model, root: BasePart, humanoid: Humanoid): number
	local height = humanoid.HipHeight + root.Size.Y / 2
	-- R6 does not count its legs in HipHeight.
	local leg = model:FindFirstChild("Left Leg")
	if leg and leg:IsA("BasePart") then
		height += leg.Size.Y
	end
	return height
end

--[=[
	@param yaw number? -- The direction to face, in radians. nil keeps the direction.
	@return CFrame -- For the HumanoidRootPart.
]=]
function Upright.GetRootCFrame(model: Model, root: BasePart, humanoid: Humanoid, yaw: number?): CFrame
	local _, currentYaw = root.CFrame:ToOrientation()
	local height = Upright.GetRootHeight(model, root, humanoid)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.RespectCanCollide = true
	local position = root.Position
	local floor = Workspace:Raycast(position, Vector3.new(0, -height, 0), params)
	if floor then
		position = floor.Position + Vector3.new(0, height, 0)
	end
	return CFrame.new(position) * CFrame.Angles(0, yaw or currentYaw, 0)
end

return table.freeze(Upright)
