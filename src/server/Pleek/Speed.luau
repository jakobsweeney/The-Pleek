--!strict
-- Speed

--[=[
	Makes a Pleek faster as the round goes on. It starts slower than the
	survivors and ends up faster than them.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local Rig = require(ServerStorage.Scene.Pleek.Rig)

local UPDATE_INTERVAL = 0.5

local Speed = {}

--[=[
	Raises the speed from WalkSpeed to MaxSpeed. Stops when the Pleek is gone.

	@param rig Rig -- A Pleek that is already in the Workspace.
	@param length number -- Seconds until it reaches MaxSpeed.
]=]
function Speed.Start(rig: Rig.Rig, length: number)
	local startTime = Workspace:GetServerTimeNow()

	task.spawn(function()
		while rig.Model:IsDescendantOf(Workspace) do
			local progress = math.clamp((Workspace:GetServerTimeNow() - startTime) / length, 0, 1)
			rig.Humanoid.WalkSpeed = PleekConfig.WalkSpeed
				+ (PleekConfig.MaxSpeed - PleekConfig.WalkSpeed) * progress
			if progress >= 1 then
				return
			end
			task.wait(UPDATE_INTERVAL)
		end
	end)
end

return table.freeze(Speed)
