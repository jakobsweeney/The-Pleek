--!strict
-- TestButtons

--[=[
	Buttons for trying things out, only for testers. The keys work as well, because
	the mouse is locked in first person.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scene = ReplicatedStorage.Scene

local RoundConfig = require(ReplicatedStorage.Configs.Round)

local Keybind = require(Scene.Core.Keybind)
local Net = require(Scene.Net)

local player = Players.LocalPlayer

local screen = Instance.new("ScreenGui")
screen.Name = "TestButtons"
screen.ResetOnSpawn = false

-- "row" counts up from the bottom of the screen.
local function createButton(name: string, text: string, row: number): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0, 1)
	button.Position = UDim2.new(0, 16, 1, -24 - row * 48)
	button.Size = UDim2.fromOffset(240, 40)
	button.BackgroundColor3 = Color3.fromRGB(90, 0, 0)
	button.BackgroundTransparency = 0.3
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 16
	button.Text = text
	button.Parent = screen
	return button
end

local function enrage()
	if player:GetAttribute("CanTest") then
		Net.Pleek.TestRage.Fire()
	end
end

local function switchRole()
	if player:GetAttribute("CanTest") then
		Net.Pleek.TestRole.Fire()
	end
end

local function updateVisibility()
	screen.Enabled = player:GetAttribute("CanTest") == true
end

createButton("Rage", "TEST: Rage (K)", 0).Activated:Connect(enrage)
Keybind.Bind("TestRage", { Start = enrage })
if not RoundConfig.Enabled then
	createButton("Role", "TEST: Switch Pleek / survivor (J)", 1).Activated:Connect(switchRole)
	Keybind.Bind("TestRole", { Start = switchRole })
end

player:GetAttributeChangedSignal("CanTest"):Connect(updateVisibility)
updateVisibility()
screen.Parent = player:WaitForChild("PlayerGui")

return nil
