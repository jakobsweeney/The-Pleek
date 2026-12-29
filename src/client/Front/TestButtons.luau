--!strict
-- TestButtons

--[=[
	Buttons for trying things out, only for testers. The key works as well, because
	the Pleek's mouse is locked.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scene = ReplicatedStorage.Scene

local Keybind = require(Scene.Core.Keybind)
local Net = require(Scene.Net)

local player = Players.LocalPlayer

local screen = Instance.new("ScreenGui")
screen.Name = "TestButtons"
screen.ResetOnSpawn = false

local button = Instance.new("TextButton")
button.Name = "Rage"
button.AnchorPoint = Vector2.new(0, 1)
button.Position = UDim2.new(0, 16, 1, -24)
button.Size = UDim2.fromOffset(150, 40)
button.BackgroundColor3 = Color3.fromRGB(90, 0, 0)
button.BackgroundTransparency = 0.3
button.TextColor3 = Color3.new(1, 1, 1)
button.TextSize = 16
button.Text = "TEST: Rage (K)"
button.Parent = screen

local function enrage()
	if player:GetAttribute("CanTest") then
		Net.Pleek.TestRage.Fire()
	end
end

local function updateVisibility()
	screen.Enabled = player:GetAttribute("CanTest") == true
end

button.Activated:Connect(enrage)
Keybind.Bind("TestRage", { Start = enrage })

player:GetAttributeChangedSignal("CanTest"):Connect(updateVisibility)
updateVisibility()
screen.Parent = player:WaitForChild("PlayerGui")

return nil
