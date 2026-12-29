--!strict
-- Dummies

--[=[
	Stand-ins for survivors in the movement test mode, so grabbing and throwing can
	be tried alone. They have one life, like survivors in a round.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)

local COUNT = 3
-- Studs in front of the first Pleek, and between the dummies.
local DISTANCE = 25
local SPACING = 8
-- Studs above and below the Pleek to look for a floor.
local FLOOR_SEARCH = 30

local dummies: { [number]: Model } = {}
local hasStarted = false

local Dummies = {}

local function findFloor(position: Vector3): Vector3
	local origin = position + Vector3.new(0, FLOOR_SEARCH / 4, 0)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -FLOOR_SEARCH, 0))
	return if hit then hit.Position else position
end

local function placeDummy(index: number, spot: CFrame)
	local dummy =
		Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	local humanoid = dummy:FindFirstChildOfClass("Humanoid") :: Humanoid
	dummy.Name = `Dummy {index}`
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	dummy:PivotTo(spot + Vector3.new(0, humanoid.HipHeight + 2, 0))
	CollectionService:AddTag(dummy, GrabTarget.DUMMY_TAG)
	dummy.Parent = Workspace
	dummies[index] = dummy
end

function Dummies.GetAll(): { Model }
	local all = {}
	for _, dummy in dummies do
		table.insert(all, dummy)
	end
	return all
end

--[=[
	Places the dummies once. Later calls do nothing.

	@param spawns { BasePart } -- Where to put them. When empty, in front of the Pleek.
]=]
function Dummies.Start(pleek: CFrame, spawns: { BasePart })
	if hasStarted then
		return
	end
	hasStarted = true
	for index = 1, COUNT do
		if #spawns > 0 then
			task.spawn(placeDummy, index, spawns[(index - 1) % #spawns + 1].CFrame)
			continue
		end
		local side = (index - (COUNT + 1) / 2) * SPACING
		local position = findFloor((pleek * CFrame.new(side, 0, -DISTANCE)).Position)
		-- Facing the Pleek.
		task.spawn(placeDummy, index, CFrame.new(position) * pleek.Rotation * CFrame.Angles(0, math.pi, 0))
	end
end

return table.freeze(Dummies)
