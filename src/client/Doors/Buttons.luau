--!strict
-- Buttons

--[=[
	Shows what a door is doing on the parts called "Light" around it: green is ready,
	blinking orange is moving, red is shut or not ready yet. Also pushes a button in
	when someone presses it, with a sound for yes or no.
]=]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local DoorKit = require(ReplicatedStorage.Util.DoorKit)
local Maid = require(ReplicatedStorage.Util.Maid)
local DoorConfig = require(ReplicatedStorage.Configs.Doors)

local DoorSound = require("./DoorSound")

local BLINK_TIME = 0.25
-- A light that is off keeps this much of its color.
local OFF_BRIGHTNESS = 0.2
-- In and back out again. The front of a button is its front face.
local PRESS = TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)
local PRESS_DEPTH = 0.12

local maids: { [Instance]: Maid.Maid } = {}

local function showLights(lights: { BasePart }, color: Color3, isOn: boolean)
	for _, part in lights do
		part.Color = if isOn then color else Color3.new():Lerp(color, OFF_BRIGHTNESS)
		for _, light in part:GetDescendants() do
			if light:IsA("Light") then
				light.Color = color
				light.Enabled = isOn
			end
		end
	end
end

local function setUpButton(door: Instance, button: Instance, maid: Maid.Maid)
	local part = DoorKit.GetButtonPart(button)
	local rest = if part then part.CFrame else CFrame.identity
	maid:Add(button:GetAttributeChangedSignal("Presses"):Connect(function()
		local isAccepted = button:GetAttribute("IsAccepted") == true
		DoorSound.Play(door, if isAccepted then "Accept" else "Deny", button)
		-- A door without buttons is pressed itself, and must not move by that.
		if part and button ~= door then
			part.CFrame = rest
			TweenService:Create(part, PRESS, { CFrame = rest * CFrame.new(0, 0, PRESS_DEPTH) }):Play()
		end
	end))
end

local function onDoorAdded(door: Instance)
	if maids[door] or not door:IsDescendantOf(Workspace) then
		return
	end
	local maid = Maid.new()
	maids[door] = maid

	local buttons = DoorKit.GetButtons(door)
	if #buttons == 0 then
		table.insert(buttons, door)
	end
	for _, button in buttons do
		setUpButton(door, button, maid)
	end

	local lights = DoorKit.GetLights(door)
	if #lights == 0 then
		return
	end
	local function update()
		local state = DoorKit.GetState(door)
		if state == "Closing" or state == "Opening" then
			local isOn = true
			while maids[door] == maid and DoorKit.GetState(door) == state do
				showLights(lights, DoorConfig.MovingColor, isOn)
				isOn = not isOn
				task.wait(BLINK_TIME)
			end
			return
		end
		showLights(lights, if state == "Ready" then DoorConfig.ReadyColor else DoorConfig.BusyColor, true)
	end
	maid:Add(door:GetAttributeChangedSignal("State"):Connect(update))
	task.spawn(update)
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
