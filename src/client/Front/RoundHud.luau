--!strict
-- RoundHud

--[=[
	Shows the round state, the time left and the player's role.
	Reads the attributes set by the server's Round module.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local RoundConfig = require(ReplicatedStorage.Configs.Round)

local UPDATE_INTERVAL = 0.25

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local screen = Instance.new("ScreenGui")
screen.Name = "RoundHud"
screen.ResetOnSpawn = false

local label = Instance.new("TextLabel")
label.Name = "Status"
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.new(0.5, 0, 0, 12)
label.Size = UDim2.new(0.9, 0, 0, 56)
label.BackgroundTransparency = 1
label.Font = Enum.Font.SpecialElite
label.TextColor3 = Color3.new(1, 1, 1)
label.TextStrokeTransparency = 0.4
label.TextSize = 24
label.TextWrapped = true
label.Text = ""
label.Parent = screen

local function formatTimeLeft(): string
	local endsAt = Workspace:GetAttribute("RoundEndsAt")
	if typeof(endsAt) ~= "number" then
		return ""
	end

	local seconds = math.max(math.ceil(endsAt - Workspace:GetServerTimeNow()), 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function isPleekEnraged(): boolean
	local endsAt = Workspace:GetAttribute("RoundEndsAt")
	return typeof(endsAt) == "number" and endsAt - Workspace:GetServerTimeNow() <= RoundConfig.RageLength
end

local function getStatus(): string
	local phase = Workspace:GetAttribute("RoundPhase")

	if phase == "Waiting" then
		return "Waiting for more players"
	elseif phase == "Intermission" then
		return `Next round in {formatTimeLeft()}`
	elseif phase == "Playing" then
		local role = player:GetAttribute("Role")
		if role == "Pleek" then
			if isPleekEnraged() then
				return `YOU ARE ENRAGED. One throw kills!\n{formatTimeLeft()}`
			end
			return `YOU ARE THE PLEEK. Catch everyone!\n{formatTimeLeft()}`
		elseif role == "Survivor" then
			if isPleekEnraged() then
				return `THE PLEEK IS ENRAGED. RUN!\n{formatTimeLeft()}`
			end
			return `Survive the Pleek\n{formatTimeLeft()}`
		end
		return `Round in progress\n{formatTimeLeft()}`
	elseif phase == "Ended" then
		if Workspace:GetAttribute("RoundWinner") == "Pleek" then
			return "The Pleek got everyone"
		end
		return "The survivors win"
	end
	return ""
end

local function update()
	local status = getStatus()
	if label.Text ~= status then
		label.Text = status
	end
end

Workspace:GetAttributeChangedSignal("RoundPhase"):Connect(update)
player:GetAttributeChangedSignal("Role"):Connect(update)

update()
screen.Parent = playerGui

task.spawn(function()
	while true do
		task.wait(UPDATE_INTERVAL)
		update()
	end
end)

return nil
