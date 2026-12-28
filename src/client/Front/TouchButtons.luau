--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Actions = require(ReplicatedStorage.Configs.Actions)
local Keybind = require(ReplicatedStorage.Scene.Core.Keybind)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local screen = Instance.new("ScreenGui")
screen.Name = "TouchButtons"
screen.ResetOnSpawn = false

for name, action in Actions do
	local config = action.Touch
	if not config then
		continue
	end

	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = config.Text
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = config.Position
	button.Size = UDim2.fromOffset(config.Size, config.Size)
	button.BackgroundColor3 = Color3.new(0, 0, 0)
	button.BackgroundTransparency = 0.4
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 18

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button

	button.InputBegan:Connect(function(input)
		-- A finger sliding onto the button is not a new press
		if input.UserInputType == Enum.UserInputType.Touch and input.UserInputState == Enum.UserInputState.Begin then
			Keybind.Press(name, input)
		end
	end)

	button.Parent = screen
end

local function UpdateVisibility()
	screen.Enabled = UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(UpdateVisibility)
UpdateVisibility()
screen.Parent = playerGui

return {}