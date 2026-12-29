--!strict
-- Doors

--[=[
	Doors that survivors can shut to send the Pleek another way. A door slides up or
	down, stays shut for a while, opens by itself and then has to stay open.

	The server never moves the door itself. It sets the attribute "State" and lets an
	invisible wall grow along with the door; Slide on the clients shows the movement.
	A pressed button gets the attributes "IsAccepted" and "Presses", which Buttons on
	the clients shows. See Util.DoorKit for how a door and its buttons belong together.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local DoorKit = require(Util.DoorKit)
local GrabTarget = require(Util.GrabTarget)
local Log = require(Util.Debug).Log
local DoorConfig = require(Configs.Doors)
local RoundConfig = require(Configs.Round)

local ClearDoorway = require("@self/ClearDoorway")
local Doorway = require("@self/Doorway")

local logger = Log:ForContext("Doors")

-- Studs. Players move on a little before the server hears about the key.
local DISTANCE_MARGIN = 6
-- Seconds between two steps of the wall, and between two presses that count.
local WALL_INTERVAL = 0.1
local PRESS_INTERVAL = 0.4

local knownDoors: { [Instance]: true } = {}

local function canUse(player: Player, place: BasePart, distance: number): boolean
	-- With rounds off everyone can try the doors.
	if RoundConfig.Enabled and player:GetAttribute("Role") ~= "Survivor" then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart")) then
		return false
	end
	-- Not while they are carried or thrown.
	if character:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE) then
		return false
	end
	return (root.Position - place.Position).Magnitude <= distance + DISTANCE_MARGIN
end

local function createPrompt(place: BasePart, distance: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Shut"
	prompt.ObjectText = "Door"
	prompt.MaxActivationDistance = distance
	-- The casing of a button or a wall would often be in the way.
	prompt.RequiresLineOfSight = false
	prompt:AddTag(DoorConfig.PromptTag)
	prompt.Parent = place
	return prompt
end

-- The wall does all the blocking, so the door itself never gets stuck on anyone.
local function makeHarmless(door: PVInstance)
	local parts = door:GetDescendants()
	table.insert(parts, door)
	for _, part in parts do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
		end
	end
end

-- Clients move these, so none of their parts may load in later than the rest.
local function loadWhole(instance: Instance?)
	if instance and instance:IsA("Model") then
		instance.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end
end

local function setState(door: Instance, state: DoorKit.State)
	door:SetAttribute("StateStart", Workspace:GetServerTimeNow())
	door:SetAttribute("State", state)
end

-- Lets the wall follow the door until it has arrived.
local function move(door: Instance, doorway: Doorway.Doorway, wall: Part, travel: number)
	local goal = if DoorKit.GetState(door) == "Closing" then 0 else 1
	while true do
		local openness = DoorKit.GetOpenness(door)
		local gap = math.abs(travel) * openness
		if goal == 0 then
			ClearDoorway(doorway, gap)
		end
		Doorway.SetGap(doorway, wall, gap, travel > 0)
		if openness == goal then
			return
		end
		task.wait(WALL_INTERVAL)
	end
end

local function setUpDoor(door: Instance)
	if knownDoors[door] or not door:IsDescendantOf(Workspace) then
		return
	end
	if not (door:IsA("Model") or door:IsA("BasePart")) then
		logger:Warn("{Door} is tagged as a door, but is not a part or a model", door:GetFullName())
		return
	end
	knownDoors[door] = true

	local kit = DoorKit.GetKit(door)
	local opensDown = door:GetAttribute("OpensDown") or (kit and kit:GetAttribute("OpensDown"))
	local doorway = Doorway.Measure(door)
	local distance = math.max(doorway.Size.Y - DoorConfig.OpenHeight, 0)
	-- Studs it moves up to open. Negative is down.
	local travel = if opensDown then -distance else distance
	door:SetAttribute("ShutCFrame", door:GetPivot())
	door:SetAttribute("Travel", travel)
	setState(door, "Ready")
	makeHarmless(door)
	loadWhole(door)
	loadWhole(kit)
	for _, light in DoorKit.GetLights(door) do
		light:AddTag(DoorConfig.StaysLitTag)
	end

	local wall = Doorway.CreateWall(doorway)

	local function shut()
		setState(door, "Closing")
		move(door, doorway, wall, travel)
		setState(door, "Shut")
		task.wait(DoorConfig.ShutLength)
		setState(door, "Opening")
		move(door, doorway, wall, travel)
		wall.CanCollide = false
		setState(door, "Cooldown")
		task.wait(DoorConfig.CooldownLength)
		setState(door, "Ready")
	end

	local nextPress = 0
	-- "button" shows the press: a real one, or the wall of a door without buttons.
	local function addPrompt(button: Instance, place: BasePart, useDistance: number)
		createPrompt(place, useDistance).Triggered:Connect(function(player: Player)
			local now = os.clock()
			if now < nextPress or not canUse(player, place, useDistance) then
				return
			end
			nextPress = now + PRESS_INTERVAL
			local isAccepted = DoorKit.GetState(door) == "Ready"
			button:SetAttribute("IsAccepted", isAccepted)
			button:SetAttribute("Presses", (button:GetAttribute("Presses") or 0) + 1)
			if isAccepted then
				shut()
			end
		end)
	end

	local hasButton = false
	for _, button in DoorKit.GetButtons(door) do
		local part = DoorKit.GetButtonPart(button)
		if part then
			hasButton = true
			addPrompt(button, part, DoorConfig.ButtonDistance)
		end
	end
	if not hasButton then
		addPrompt(door, wall, DoorConfig.UseDistance)
	end

	door.Destroying:Once(function()
		knownDoors[door] = nil
		wall:Destroy()
	end)
end

CollectionService:GetInstanceAddedSignal(DoorConfig.Tag):Connect(setUpDoor)
for _, door in CollectionService:GetTagged(DoorConfig.Tag) do
	setUpDoor(door)
end
if next(knownDoors) == nil then
	logger:Warn("Nothing in the map is tagged {Tag}, so there are no doors to shut", DoorConfig.Tag)
end

return nil
