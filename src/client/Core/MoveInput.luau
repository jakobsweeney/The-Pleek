--!strict
-- MoveInput

--[=[
	Tells which way the local player wants to walk.

	It asks Roblox's PlayerModule, which knows every device. In a place without
	one it reads the keyboard and the gamepad by itself, but not touch.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Log = require(ReplicatedStorage.Util.Debug).Log

local logger = Log:ForContext("MoveInput")

type Controls = { GetMoveVector: (self: Controls) -> Vector3 }

local MODULE_TIMEOUT = 10
-- A stick at rest is never exactly in the middle.
local STICK_DEADZONE = 0.2

-- Forward is negative Z, like everywhere in Roblox.
local KEYS: { [Enum.KeyCode]: Vector3 } = {
	[Enum.KeyCode.W] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.Up] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.S] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.Down] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.A] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.D] = Vector3.new(1, 0, 0),
}

local controls: Controls? = nil

local MoveInput = {}

--[=[
	@return Vector3 -- Seen from the camera, along the ground. Up to 1 long.
]=]
function MoveInput.Get(): Vector3
	if controls then
		return controls:GetMoveVector()
	end

	local move = Vector3.zero
	if not UserInputService:GetFocusedTextBox() then
		for key, direction in KEYS do
			if UserInputService:IsKeyDown(key) then
				move += direction
			end
		end
	end
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick1 and input.Position.Magnitude > STICK_DEADZONE then
			move += Vector3.new(input.Position.X, 0, -input.Position.Y)
		end
	end
	return if move.Magnitude > 1 then move.Unit else move
end

task.spawn(function()
	local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
	local module = playerScripts:WaitForChild("PlayerModule", MODULE_TIMEOUT)
	if not module then
		logger:Warn("This place has no PlayerModule, so touch controls do not work for the Pleek")
		return
	end
	local success, result = pcall(function()
		return (require :: any)(module):GetControls()
	end)
	if success then
		controls = result
	else
		logger:Warn("PlayerModule did not load: {Error}", tostring(result))
	end
end)

return table.freeze(MoveInput)
