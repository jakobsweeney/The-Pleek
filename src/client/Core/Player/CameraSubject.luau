--!strict
-- CameraSubject

--[=[
	Points the camera at the local player's character, every time they get one.

	Roblox does not do this for a character the server sets directly, like the
	Pleek, and the camera then stays where the old character disappeared. The
	first-person views take the camera over from here.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Log = require(ReplicatedStorage.Util.Debug).Log
local PleekConfig = require(ReplicatedStorage.Configs.Pleek)
local Character = require(ReplicatedStorage.Scene.Core.Player.Character)

local logger = Log:ForContext("CameraSubject")

-- Other scripts may still change the camera just after a respawn.
local CHECK_DELAY = 1

local function follow(humanoid: Humanoid)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
	end
end

Character.BindToCharacter(function(character, robloxHumanoid)
	local humanoid = (robloxHumanoid :: any) :: Humanoid
	follow(humanoid)

	if PleekConfig.FirstPerson and character:GetAttribute("IsPleek") then
		return
	end
	task.wait(CHECK_DELAY)
	local camera = Workspace.CurrentCamera
	local isFirstPerson = Players.LocalPlayer:GetAttribute("Role") == "Survivor"
	if not camera or isFirstPerson or Character.GetCharacter() ~= character then
		return
	end
	if camera.CameraSubject ~= humanoid or camera.CameraType ~= Enum.CameraType.Custom then
		logger:Warn("Something else took the camera after the respawn ({Type})", camera.CameraType.Name)
		follow(humanoid)
	end
end)

return nil
