--!strict
-- Prompts

--[=[
	Shows the prompts of the doors only to survivors. They stay visible while a door
	cannot be used, and then the button says no. The server checks everything again.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DoorConfig = require(ReplicatedStorage.Configs.Doors)
local RoundConfig = require(ReplicatedStorage.Configs.Round)

local player = Players.LocalPlayer

local function update(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.Enabled = not RoundConfig.Enabled or player:GetAttribute("Role") == "Survivor"
	end
end

local function updateAll()
	for _, prompt in CollectionService:GetTagged(DoorConfig.PromptTag) do
		update(prompt)
	end
end

player:GetAttributeChangedSignal("Role"):Connect(updateAll)
CollectionService:GetInstanceAddedSignal(DoorConfig.PromptTag):Connect(update)
updateAll()

return nil
