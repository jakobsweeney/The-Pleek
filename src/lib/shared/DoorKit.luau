--!strict
-- DoorKit

--[=[
	What the server and the clients both need to know about a door.

	A kit is the model around a door, with its buttons and lights. The server sets the
	attributes "State" and "StateStart" on the door. From those everyone works out how
	far it is open, so its movement needs no network traffic.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DoorConfig = require(ReplicatedStorage.Configs.Doors)

export type State = "Ready" | "Closing" | "Shut" | "Opening" | "Cooldown"

local LIGHT_NAME = "Light"
local BUTTON_NAME = "Button"

local DoorKit = {}

--[=[
	@return Model? -- nil for a door that stands alone, or shares its model with
	other doors.
]=]
function DoorKit.GetKit(door: Instance): Model?
	local parent = door.Parent
	if not (parent and parent:IsA("Model")) or parent == Workspace then
		return nil
	end
	for _, descendant in parent:GetDescendants() do
		if descendant ~= door and descendant:HasTag(DoorConfig.Tag) then
			return nil
		end
	end
	return parent
end

function DoorKit.GetButtons(door: Instance): { Instance }
	local buttons: { Instance } = {}
	local kit = DoorKit.GetKit(door)
	if kit then
		for _, descendant in kit:GetDescendants() do
			if CollectionService:HasTag(descendant, DoorConfig.ButtonTag) then
				table.insert(buttons, descendant)
			end
		end
	end
	return buttons
end

--[=[
	@return BasePart? -- The part of a button that is pressed.
]=]
function DoorKit.GetButtonPart(button: Instance): BasePart?
	if button:IsA("BasePart") then
		return button
	end
	local named = button:FindFirstChild(BUTTON_NAME, true)
	if named and named:IsA("BasePart") then
		return named
	end
	return button:FindFirstChildWhichIsA("BasePart", true)
end

function DoorKit.GetLights(door: Instance): { BasePart }
	local lights: { BasePart } = {}
	local kit = DoorKit.GetKit(door)
	if kit then
		for _, descendant in kit:GetDescendants() do
			if descendant.Name == LIGHT_NAME and descendant:IsA("BasePart") then
				table.insert(lights, descendant)
			end
		end
	end
	return lights
end

function DoorKit.GetState(door: Instance): State
	return (door:GetAttribute("State") or "Ready") :: State
end

--[=[
	@return number -- 0 is shut and 1 is open.
]=]
function DoorKit.GetOpenness(door: Instance): number
	local state = DoorKit.GetState(door)
	if state == "Shut" then
		return 0
	elseif state ~= "Closing" and state ~= "Opening" then
		return 1
	end

	local start = door:GetAttribute("StateStart")
	local elapsed = if typeof(start) == "number" then Workspace:GetServerTimeNow() - start else 0
	local length = if state == "Closing" then DoorConfig.ShutTime else DoorConfig.OpenTime
	local progress = math.clamp(elapsed / length, 0, 1)
	-- Starts and stops softly, like something heavy.
	local eased = progress * progress * (3 - 2 * progress)
	return if state == "Closing" then 1 - eased else eased
end

return table.freeze(DoorKit)
