--!strict
-- SurvivorSpeed

--[=[
	Sets how fast normal characters run. The Pleek has its own speed, in
	Pleek/Speed.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local RoundConfig = require(ReplicatedStorage.Configs.Round)

-- Every character that spawns from now on.
StarterPlayer.CharacterWalkSpeed = RoundConfig.SurvivorSpeed

-- And those that were faster than this script.
for _, player in Players:GetPlayers() do
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character and humanoid and not character:GetAttribute("IsPleek") then
		humanoid.WalkSpeed = RoundConfig.SurvivorSpeed
	end
end

return nil
