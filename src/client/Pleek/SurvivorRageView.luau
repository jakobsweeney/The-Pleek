--!strict
-- SurvivorRageView

--[=[
	Shows the red, shaking view of the rage to the survivors as well. The Pleek's own
	player gets it from FirstPerson.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Maid = require(ReplicatedStorage.Util.Maid)
local Character = require(ReplicatedStorage.Scene.Core.Player.Character)

local RageView = require("./RageView")

-- Only the position can shake here, because the camera belongs to another script. It
-- is also further away, so it has to move more.
local SHAKE_SCALE = 5

local player = Players.LocalPlayer
local maid = Maid.new()

local function isHunted(): boolean
	if player:GetAttribute("Role") ~= "Survivor" then
		return false
	end
	for _, model in CollectionService:GetTagged("Pleek") do
		if model:GetAttribute("Enraged") then
			return true
		end
	end
	return false
end

Character.BindToCharacter(function(character, robloxHumanoid)
	maid:DoCleaning()
	if character:GetAttribute("IsPleek") then
		return
	end

	local humanoid = (robloxHumanoid :: any) :: Humanoid
	local rageView = RageView.Create()
	local isShaking = false
	maid:Add(function()
		RageView.Destroy(rageView)
	end)
	maid:Add(RunService.PreRender:Connect(function(dt: number)
		local shake = RageView.Update(rageView, isHunted(), dt)
		if rageView.Strength > 0 then
			isShaking = true
			humanoid.CameraOffset = shake.Position * SHAKE_SCALE
		elseif isShaking then
			isShaking = false
			humanoid.CameraOffset = Vector3.zero
		end
	end))
end)

return nil
