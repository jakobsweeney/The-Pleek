--!strict
-- Get Local Gui

local Players = game:GetService("Players")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui", 180)
local Gui = PlayerGui:FindFirstChild("GameGui")

local function GetLocalGui()
	if not Gui then
		Gui = PlayerGui:WaitForChild("GameGui", 180)
	end
	return Gui
end

return GetLocalGui
