--!strict
-- GrabTarget

--[=[
	Finds the survivor a Pleek would pick up right now. The server uses it to grab
	and the Pleek's player to highlight, so both always mean the same one.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

export type Target = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
}

local GrabTarget = {}

-- On characters that are carried or flying.
GrabTarget.TAKEN_ATTRIBUTE = "IsTaken"
-- On stand-ins for survivors.
GrabTarget.DUMMY_TAG = "PleekDummy"

-- For a ray that finds the walls between a Pleek and a survivor.
function GrabTarget.GetWallParams(pleek: Model, target: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { pleek, target }
	params.RespectCanCollide = true
	return params
end

--[=[
	@param targets { Model } -- Everyone who is in the game as a survivor.
	@return Target? -- The closest one in reach, in front and not behind a wall.
]=]
function GrabTarget.Find(pleek: Model, pleekRoot: BasePart, targets: { Model }): Target?
	local origin = pleekRoot.Position
	local look = pleekRoot.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	local closest: Target? = nil
	local closestDistance = PleekConfig.GrabRange

	for _, target in targets do
		local root = target:FindFirstChild("HumanoidRootPart")
		local humanoid = target:FindFirstChildOfClass("Humanoid")
		if not (root and root:IsA("BasePart") and humanoid) then
			continue
		end

		local offset = root.Position - origin
		local distance = offset.Magnitude
		if humanoid.Health <= 0 or distance > closestDistance then
			continue
		end
		-- A ForceField is the shield, or the protection of a SpawnLocation.
		if target:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE) or target:FindFirstChildOfClass("ForceField") then
			continue
		end

		local flatOffset = Vector3.new(offset.X, 0, offset.Z)
		-- Too close to have a direction counts as in front.
		if flatOffset.Magnitude > 1 and flatLook.Magnitude > 0 then
			if flatLook.Unit:Dot(flatOffset.Unit) < PleekConfig.GrabMinFacing then
				continue
			end
		end

		if Workspace:Raycast(origin, offset, GrabTarget.GetWallParams(pleek, target)) == nil then
			closest = { Model = target, Root = root, Humanoid = humanoid }
			closestDistance = distance
		end
	end

	return closest
end

return table.freeze(GrabTarget)
