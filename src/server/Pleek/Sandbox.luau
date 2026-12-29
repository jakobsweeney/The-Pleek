--!strict
-- Sandbox

--[=[
	Movement test mode. While rounds are disabled in Configs.Round, every player
	spawns as the Pleek, so controls can be tested alone with the Play button.
	Dummies stand in for the survivors.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Log = require(Util.Debug).Log
local RoundConfig = require(Configs.Round)

local Control = require(ServerStorage.Scene.Pleek.Control)
local Dummies = require(ServerStorage.Scene.Pleek.Dummies)
local Grab = require(ServerStorage.Scene.Pleek.Grab)
local Rig = require(ServerStorage.Scene.Pleek.Rig)
local Speed = require(ServerStorage.Scene.Pleek.Speed)
local Suppression = require(ServerStorage.Scene.Pleek.Suppression)

local logger = Log:ForContext("PleekSandbox")

-- Lets Roblox finish spawning the normal character before it is replaced.
local SETTLE_TIME = 0.5

local function onCharacterAdded(player: Player, character: Model)
	if character:GetAttribute("IsPleek") then
		return
	end

	task.wait(SETTLE_TIME)
	if player.Character ~= character or player.Parent ~= Players then
		return
	end

	local rig = Rig.Create()
	if rig then
		Control.Become(player, rig)
		Speed.Start(rig, RoundConfig.TestSpeedUpLength)
		Grab.Equip(rig, Dummies.GetAll)
		Suppression.Equip(rig)
		Dummies.Start(rig.Root.CFrame)
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

if not RoundConfig.Enabled then
	logger:Info("Rounds are disabled; everyone spawns as the Pleek")

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return nil
