--!strict
-- Slide

--[=[
	Moves the doors on this screen, with their sounds. The server decides when, with
	the attribute "State", and does the blocking itself.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DoorKit = require(ReplicatedStorage.Util.DoorKit)
local Maid = require(ReplicatedStorage.Util.Maid)
local DoorConfig = require(ReplicatedStorage.Configs.Doors)
local ViewShake = require(ReplicatedStorage.Scene.Survivor.ViewShake)

local DoorSound = require("./DoorSound")

-- How hard a slam knocks the view of a survivor, and up to how many studs away.
local SLAM_STRENGTH = 0.8
local SLAM_RANGE = 40

local maids: { [Instance]: Maid.Maid } = {}

local function place(door: PVInstance)
	local shutCFrame = door:GetAttribute("ShutCFrame")
	local travel = door:GetAttribute("Travel")
	if typeof(shutCFrame) == "CFrame" and typeof(travel) == "number" then
		door:PivotTo(shutCFrame + Vector3.new(0, travel * DoorKit.GetOpenness(door), 0))
	end
end

local function onDoorAdded(instance: Instance)
	if maids[instance] or not instance:IsDescendantOf(Workspace) or not instance:IsA("PVInstance") then
		return
	end
	local door: PVInstance = instance
	local maid = Maid.new()
	maids[door] = maid
	-- What goes on only while it moves.
	local moveMaid = Maid.new()
	maid:Add(moveMaid)

	local function update()
		moveMaid:DoCleaning()
		place(door)
		local state = DoorKit.GetState(door)
		if state == "Closing" or state == "Opening" then
			moveMaid:Add(DoorSound.Play(door, if state == "Closing" then "Close" else "Open", door, true))
			moveMaid:Add(RunService.PreRender:Connect(function()
				place(door)
			end))
		end
	end

	maid:Add(door:GetAttributeChangedSignal("State"):Connect(function()
		update()
		if DoorKit.GetState(door) == "Shut" then
			DoorSound.Play(door, "Slam", door)
			ViewShake.Thud(door:GetPivot().Position, SLAM_STRENGTH, SLAM_RANGE)
		end
	end))
	update()
end

local function onDoorRemoved(door: Instance)
	local maid = maids[door]
	if maid then
		maids[door] = nil
		maid:DoCleaning()
	end
end

CollectionService:GetInstanceAddedSignal(DoorConfig.Tag):Connect(onDoorAdded)
CollectionService:GetInstanceRemovedSignal(DoorConfig.Tag):Connect(onDoorRemoved)
for _, door in CollectionService:GetTagged(DoorConfig.Tag) do
	onDoorAdded(door)
end

return nil
