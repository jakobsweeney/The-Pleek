--!strict
-- RageTest

--[=[
	Lets testers enrage the Pleek with a button. In a round that skips to its last
	seconds; with rounds off, a second press ends the rage.

	Only works while TestButtons in Configs.Round is true.

	Testers are everyone in Studio, and the owner of the game. They have the
	attribute "CanTest", which only decides who sees the button.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local RoundConfig = require(ReplicatedStorage.Configs.Round)

local Net = require(ServerStorage.Scene.Net)
local Rage = require(ServerStorage.Scene.Pleek.Rage)

local function canTest(player: Player): boolean
	if not RoundConfig.TestButtons then
		return false
	end
	return RunService:IsStudio()
		or (game.CreatorType == Enum.CreatorType.User and game.CreatorId == player.UserId)
end

local function onPlayerAdded(player: Player)
	if canTest(player) then
		player:SetAttribute("CanTest", true)
	end
end

Net.Pleek.TestRage.On(function(player: Player)
	if not canTest(player) then
		return
	end
	for _, model in CollectionService:GetTagged("Pleek") do
		if not (model:IsA("Model") and model:GetAttribute("IsPleek") and model:IsDescendantOf(Workspace)) then
			continue
		end
		if Rage.IsOn(model) and not RoundConfig.Enabled then
			Rage.Stop(model)
		else
			Rage.Begin(model)
		end
	end
end)

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

return nil
