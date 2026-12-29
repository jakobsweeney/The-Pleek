--!strict
-- Speed

--[=[
	Decides how fast a Pleek may go.

	It gets faster and faster as the round goes on, from StartSpeed to MaxSpeed in
	Configs.Pleek, and goes at EnragedSpeed while it is enraged. The speed changes gradually, so the Pleek never stops dead.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local Rig = require(ServerStorage.Scene.Pleek.Rig)

-- Studs per second, gained or lost every second.
local CHANGE_RATE = 50

local Speed = {}

-- "progress" goes from 0 to 1.
local function getRoundSpeed(progress: number): number
	local curve = PleekConfig.SpeedCurve
	local share = (math.exp(curve * progress) - 1) / (math.exp(curve) - 1)
	return PleekConfig.StartSpeed + (PleekConfig.MaxSpeed - PleekConfig.StartSpeed) * share
end

--[=[
	Raises the speed from StartSpeed to MaxSpeed. Stops when the Pleek is gone.

	@param rig Rig -- A Pleek that is already in the Workspace.
	@param length number -- Seconds until it reaches MaxSpeed.
]=]
function Speed.Start(rig: Rig.Rig, length: number)
	local startTime = Workspace:GetServerTimeNow()
	local speed = PleekConfig.StartSpeed

	task.spawn(function()
		while rig.Model:IsDescendantOf(Workspace) do
			local progress = math.clamp((Workspace:GetServerTimeNow() - startTime) / length, 0, 1)
			local isEnraged = rig.Model:GetAttribute("Enraged") == true
			local wanted = if isEnraged then PleekConfig.EnragedSpeed else getRoundSpeed(progress)

			local maxChange = CHANGE_RATE * task.wait()
			speed += math.clamp(wanted - speed, -maxChange, maxChange)
			rig.Humanoid.WalkSpeed = speed
		end
	end)
end

return table.freeze(Speed)
