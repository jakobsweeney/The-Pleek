--!strict
-- ClearDoorway

--[=[
	Moves everyone out of a doorway who does not fit through what is left of it, to
	the side they are on. Otherwise the door would throw them out to a random side.
	Someone who dives needs less room.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)
local Upright = require(ReplicatedStorage.Util.Upright)

local Doorway = require("./Doorway")

-- Studs left between them and the door.
local MARGIN = 0.1
-- Seconds. A bad connection must not move anyone far.
local MAX_PING = 0.3
-- Studs. The head sticks out above the root by this much.
local HEAD_HEIGHT = 1.2
local LYING_HEIGHT = 2
-- A character that walks is always exactly upright, at 1. Less is a dive.
local MIN_UPRIGHT = 0.95

local function getHeight(character: Model, root: BasePart): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or root.CFrame.UpVector.Y < MIN_UPRIGHT then
		return LYING_HEIGHT
	end
	return Upright.GetRootHeight(character, root, humanoid) + root.Size.Y / 2 + HEAD_HEIGHT
end

local function moveOut(doorway: Doorway.Doorway, gap: number, character: Model, ping: number)
	local root = character:FindFirstChild("HumanoidRootPart")
	-- Someone who is carried moves along with the Pleek.
	if not (root and root:IsA("BasePart")) or character:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE) then
		return
	end

	-- Players are already further on their own screen than the server knows. Without
	-- this, someone who just ran through would be put back on the wrong side.
	local position = root.Position + root.AssemblyLinearVelocity * math.min(ping, MAX_PING)
	local offset = doorway.Box:PointToObjectSpace(position)
	local half = doorway.Size / 2
	-- Only those who are really in it. Someone who pushes against it stays put.
	if math.abs(offset.X) > half.X or math.abs(offset.Y) > half.Y or math.abs(offset.Z) > half.Z then
		return
	end
	if getHeight(character, root) <= gap then
		return
	end

	local side = if offset.Z < 0 then -1 else 1
	local clear = half.Z + math.max(root.Size.X, root.Size.Z) / 2 + MARGIN
	local goal = doorway.Box * Vector3.new(offset.X, offset.Y, side * clear)
	character:PivotTo(character:GetPivot() + (goal - root.Position))
end

--[=[
	@param gap number -- How high the opening still is, in studs.
]=]
return function(doorway: Doorway.Doorway, gap: number)
	for _, player in Players:GetPlayers() do
		if player.Character then
			moveOut(doorway, gap, player.Character, player:GetNetworkPing())
		end
	end
	for _, dummy in CollectionService:GetTagged(GrabTarget.DUMMY_TAG) do
		if dummy:IsA("Model") then
			moveOut(doorway, gap, dummy, 0)
		end
	end
end
