--!strict
-- Sandbox

--[=[
	Movement test mode. While rounds are disabled in Configs.Round, every player
	spawns as the Pleek, so controls can be tested alone with the Play button.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Log = require(Util.Debug).Log
local RoundConfig = require(Configs.Round)

local Attack = require(ServerStorage.Scene.Pleek.Attack)
local Control = require(ServerStorage.Scene.Pleek.Control)
local Rig = require(ServerStorage.Scene.Pleek.Rig)
local Speed = require(ServerStorage.Scene.Pleek.Speed)

local logger = Log:ForContext("PleekSandbox")

-- Lets Roblox finish spawning the normal character before it is replaced.
local SETTLE_TIME = 0.5

local function getNoTargets(): { Model }
	return {}
end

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
		Attack.Equip(rig, getNoTargets)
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
