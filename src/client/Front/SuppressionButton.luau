--!strict
-- SuppressionButton

--[=[
	Shows the Pleek's player whether suppression is ready, on or cooling down. On a
	touch screen it is also the button to hold.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Scene = ReplicatedStorage.Scene

local Character = require(Scene.Core.Player.Character)
local Keybind = require(Scene.Core.Keybind)

local UPDATE_INTERVAL = 0.1

local READY_COLOR = Color3.new(1, 1, 1)
local ACTIVE_COLOR = Color3.fromRGB(255, 70, 50)
local WAITING_COLOR = Color3.fromRGB(130, 130, 130)

local screen = Instance.new("ScreenGui")
screen.Name = "Suppression"
screen.ResetOnSpawn = false
screen.Enabled = false

local button = Instance.new("TextButton")
button.Name = "Suppress"
button.AnchorPoint = Vector2.new(0.5, 1)
button.Position = UDim2.new(0.5, 0, 1, -24)
button.Size = UDim2.fromOffset(220, 56)
button.AutoButtonColor = false
button.BackgroundColor3 = Color3.new(0, 0, 0)
button.BackgroundTransparency = 0.5
button.Font = Enum.Font.SpecialElite
button.TextSize = 20
button.Text = ""
-- Otherwise a click on it would not grab or throw.
button.Active = false
button.Interactable = false
button.Parent = screen

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = button

local function getKeyHint(): string
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Touch then
		return "Hold here"
	elseif input == Enum.PreferredInput.Gamepad then
		return "Hold L2"
	end
	return "Hold Q"
end

local function update(model: Model)
	local readyAt = model:GetAttribute("SuppressionReadyAt")
	local timeLeft = if typeof(readyAt) == "number" then readyAt - Workspace:GetServerTimeNow() else 0

	if model:GetAttribute("Enraged") then
		button.Text = "Enraged"
		button.TextColor3 = ACTIVE_COLOR
	elseif model:GetAttribute("Suppressed") then
		button.Text = "Suppressed"
		button.TextColor3 = ACTIVE_COLOR
	elseif timeLeft > 0 then
		button.Text = `Suppression\n{math.ceil(timeLeft)}`
		button.TextColor3 = WAITING_COLOR
	else
		button.Text = `Suppression\n{getKeyHint()}`
		button.TextColor3 = READY_COLOR
	end
end

local function updateTouch()
	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	button.Active = isTouch
	button.Interactable = isTouch
end

button.InputBegan:Connect(function(input: InputObject)
	-- A finger sliding onto the button is not a new press.
	if input.UserInputType == Enum.UserInputType.Touch and input.UserInputState == Enum.UserInputState.Begin then
		Keybind.Press("Suppress", input)
	end
end)

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateTouch)
updateTouch()
screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

Character.BindToCharacter(function(character)
	local model = (character :: any) :: Model
	local isPleek = model:GetAttribute("IsPleek") == true
	screen.Enabled = isPleek
	while isPleek and Character.GetCharacter() == character do
		update(model)
		task.wait(UPDATE_INTERVAL)
	end
end)

return nil
