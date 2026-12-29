--!strict
-- HoldPose

--[=[
	Bends the arms of every Pleek around the survivor it carries and keeps that
	survivor's loose limbs attached, for the players who see it from outside. FirstPerson does this for the local Pleek.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PleekConfig = require(ReplicatedStorage.Configs.Pleek)

local Grip = require("./Grip")
local Hands = require("./FirstPerson/Hands")
local Limbs = require("./FirstPerson/Limbs")

local TAG = "Pleek"

-- Created when a Pleek first grabs someone; the rig is certainly there by then.
local poses: { [Model]: Hands.Hands } = {}
local carriedLimbs: { [Model]: Limbs.Limbs } = {}

local function update(model: Model, dt: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local victim = Grip.Update(model, root)
	local limbs = carriedLimbs[model]
	if not limbs then
		limbs = Limbs.Create()
		carriedLimbs[model] = limbs
	end
	Limbs.Update(limbs, if victim then Grip.GetSurvivor(model) else nil)

	local hands = poses[model]
	if not hands and victim then
		local created = Hands.Create(model, root)
		if not created then
			return
		end
		poses[model] = created
		hands = created
	end
	if hands then
		Hands.Hold(hands, root.CFrame, victim, dt)
	end
end

CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance: Instance)
	poses[instance :: Model] = nil
	carriedLimbs[instance :: Model] = nil
	Grip.Forget(instance :: Model)
end)

-- After the animation, which would put the arms back down.
RunService.PreSimulation:Connect(function(dt: number)
	local localCharacter = Players.LocalPlayer.Character
	for _, model in CollectionService:GetTagged(TAG) do
		local isFirstPerson = PleekConfig.FirstPerson and model == localCharacter
		if not isFirstPerson and model:IsA("Model") and model:IsDescendantOf(Workspace) then
			update(model, dt)
		end
	end
end)

return nil
