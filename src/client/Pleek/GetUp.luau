--!strict
-- GetUp

--[=[
	Puts the local player back on their feet the moment a throw is over. Otherwise
	Roblox first plays its own falling down and getting up, which takes seconds.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Maid = require(ReplicatedStorage.Util.Maid)
local Character = require(ReplicatedStorage.Scene.Core.Player.Character)

-- Seconds. The server hands control back at about the same time, not exactly.
local WATCH_TIME = 0.6

local SLOW_STATES: { [Enum.HumanoidStateType]: true } = {
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.Physics] = true,
}

local maid = Maid.new()

Character.BindToCharacter(function(_character, robloxHumanoid)
	maid:DoCleaning()
	local humanoid = (robloxHumanoid :: any) :: Humanoid
	local watchUntil = 0

	maid:Add(humanoid:GetPropertyChangedSignal("PlatformStand"):Connect(function()
		watchUntil = if humanoid.PlatformStand then 0 else os.clock() + WATCH_TIME
	end))
	maid:Add(RunService.PreSimulation:Connect(function()
		if os.clock() < watchUntil and humanoid.Health > 0 and SLOW_STATES[humanoid:GetState()] then
			humanoid:ChangeState(Enum.HumanoidStateType.Running)
		end
	end))
end)

return nil
