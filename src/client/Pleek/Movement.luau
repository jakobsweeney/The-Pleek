--!strict
-- Movement

--[=[
	Gives the local Pleek weight: it builds up speed, coasts to a stop and swings
	round instead of turning on the spot.

	The server decides the top speed through Humanoid.WalkSpeed. This module only
	asks for a share of it, so the two never overwrite each other.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs
local Scene = ReplicatedStorage.Scene

local Maid = require(Util.Maid)
local PleekConfig = require(Configs.Pleek)

local Character = require(Scene.Core.Player.Character)

local BIND_NAME = "PleekMovement"
-- Right after Roblox's own controls, which would otherwise have the last word.
local BIND_PRIORITY = Enum.RenderPriority.Input.Value + 1
-- Studs per second the momentum may be ahead of the body, so that pushing
-- against a wall does not store up speed.
local MAX_LEAD = 4

local maid = Maid.new()

-- The direction the player asks for, on the ground. Up to 1 long.
local function getInput(controls: any): Vector3
	local camera = Workspace.CurrentCamera
	if not camera then
		return Vector3.zero
	end

	local move: Vector3 = controls:GetMoveVector()
	local _, yaw = camera.CFrame:ToOrientation()
	local direction = CFrame.Angles(0, yaw, 0) * Vector3.new(move.X, 0, move.Z)
	return if direction.Magnitude > 1 then direction.Unit else direction
end

local function controlPleek(humanoid: Humanoid, root: BasePart)
	-- Only the player who controls the character can switch this off.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)

	local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
	local controls = (require :: any)(playerScripts:WaitForChild("PlayerModule")):GetControls()
	if not humanoid:IsDescendantOf(Workspace) then
		return
	end
	local momentum = Vector3.zero

	RunService:BindToRenderStep(BIND_NAME, BIND_PRIORITY, function(dt: number)
		local topSpeed = humanoid.WalkSpeed
		if humanoid.Health <= 0 or topSpeed <= 0 then
			momentum = Vector3.zero
			return
		end

		local wanted = getInput(controls) * topSpeed
		local isSlowing = wanted.Magnitude < momentum.Magnitude
		local time = if isSlowing then PleekConfig.StopTime else PleekConfig.StartTime
		local change = wanted - momentum
		local maxChange = topSpeed / time * dt
		if change.Magnitude > maxChange then
			change = change.Unit * maxChange
		end
		momentum += change

		if momentum.Magnitude > 0 then
			local direction = momentum.Unit
			local actual = math.max(root.AssemblyLinearVelocity:Dot(direction), 0)
			momentum = direction * math.min(momentum.Magnitude, actual + MAX_LEAD, topSpeed)
		end
		humanoid:Move(momentum / topSpeed, false)
	end)
	maid:Add(function()
		RunService:UnbindFromRenderStep(BIND_NAME)
	end)
end

Character.BindToCharacter(function(character, humanoid, root)
	maid:DoCleaning()

	local model = (character :: any) :: Model
	if model:GetAttribute("IsPleek") then
		controlPleek((humanoid :: any) :: Humanoid, root)
	end
end)

return nil
