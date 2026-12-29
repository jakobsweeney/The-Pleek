--!strict
-- FirstPerson

--[=[
	Lets the player who controls the Pleek see through its eyes.

	- Look turns the player's input into a direction.
	- Hands holds the arms up in view.
	- Handover keeps a thrown survivor in the air until the server's throw arrives.
	- Limbs keeps the arms and legs of a carried survivor attached.
	- GrabHighlight outlines the survivor a click would pick up.
	- RageView makes the view red and shaky while the Pleek is enraged.
	- ClearView fades a survivor who comes too close to the camera.
	- This module puts the camera in front of the Pleek's body, turns that body
	  with the view and keeps it visible. It takes over the camera completely, so
	  it works with any other camera script in the place.

	Set FirstPerson in Configs.Pleek to false for the normal camera.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Scene = ReplicatedStorage.Scene

local Log = require(Util.Debug).Log
local Maid = require(Util.Maid)
local PleekConfig = require(ReplicatedStorage.Configs.Pleek)
local Character = require(Scene.Core.Player.Character)
local Look = require(Scene.Core.Player.Look)

local ClearView = require("@self/ClearView")
local GrabHighlight = require("@self/GrabHighlight")
local Handover = require("@self/Handover")
local Hands = require("@self/Hands")
local Limbs = require("@self/Limbs")
local Grip = require("./Grip")
local RageView = require("./RageView")
local Targets = require("./Feet/Targets")

local logger = Log:ForContext("PleekFirstPerson")

local BIND_NAME = "PleekFirstPerson"
-- After every other camera script, so this one has the last word.
local BIND_PRIORITY = Enum.RenderPriority.Last.Value

local CHEST_BONE = "Torso"
local FIND_ATTEMPTS = 50
local FIND_INTERVAL = 0.2
local TOOL_NAME = "PleekGrab"
local TOOL_TIMEOUT = 10

-- Where the eyes are, from the chest bone and measured in arm lengths. Further
-- forward shows less of the body but gets closer to walls.
local EYES = Vector3.new(0, 0.21, -0.28)
-- How much the view moves with the chest. 0 is steady, 1 moves all the way.
local BODY_FOLLOW = 0.5
local BODY_SMOOTHING = 12

local player = Players.LocalPlayer
local maid = Maid.new()

local function waitForBody(model: Model, root: BasePart): (Hands.Hands?, Bone?)
	-- The rig can arrive a moment after the model.
	for _ = 1, FIND_ATTEMPTS do
		local hands = Hands.Create(model, root)
		local chest = model:FindFirstChild(CHEST_BONE, true)
		if hands and chest and chest:IsA("Bone") then
			return hands, chest
		end
		task.wait(FIND_INTERVAL)
		if not model:IsDescendantOf(Workspace) then
			return nil, nil
		end
	end
	logger:Warn("The Pleek has no {Chest} bone or no arm bones, so it keeps the normal camera", CHEST_BONE)
	return nil, nil
end

local function getVisibleParts(model: Model): { BasePart }
	local parts: { BasePart } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			table.insert(parts, descendant)
		end
	end
	return parts
end

-- Shows the lunge at once, without waiting for the server.
local function reachOnClick(model: Model, hands: Hands.Hands, grabHighlight: GrabHighlight.GrabHighlight)
	local tool = model:WaitForChild(TOOL_NAME, TOOL_TIMEOUT)
	if not (tool and tool:IsA("Tool")) then
		return
	end
	local nextReach = 0
	-- Tied to the tool, which is destroyed together with the character.
	tool.Activated:Connect(function()
		local now = os.clock()
		if now >= nextReach and not Grip.IsHolding(model) then
			nextReach = now + PleekConfig.GrabCooldown
			Hands.Reach(hands)
			GrabHighlight.StartCooldown(grabHighlight)
		end
	end)
end

local function controlPleek(model: Model, humanoid: Humanoid, root: BasePart)
	local hands, chest = waitForBody(model, root)
	-- The player may have become someone else while this was waiting.
	if not (hands and chest) or player.Character ~= model then
		return
	end

	local grabHighlight = GrabHighlight.Create()
	task.spawn(reachOnClick, model, hands, grabHighlight)

	local parts = getVisibleParts(model)
	local chestRest = Targets.GetRest(root, chest).Position
	local eyesRest = chestRest + EYES * hands.ArmLength
	local bodyMove = Vector3.zero
	local view: CFrame? = nil
	local speed = 0
	local clearView = ClearView.Create()
	local handover = Handover.Create()
	local limbs = Limbs.Create()
	local rageView = RageView.Create()
	local startCamera = Workspace.CurrentCamera
	local oldFieldOfView = if startCamera then startCamera.FieldOfView else PleekConfig.FieldOfView

	local _, yaw = root.CFrame:ToOrientation()
	local look = Look.Create(yaw)
	-- The body turns with the view below. Humanoid would turn it towards where it
	-- walks.
	humanoid.AutoRotate = false
	maid:Add(function()
		Look.Destroy(look)
		ClearView.Reset(clearView)
		GrabHighlight.Destroy(grabHighlight)
		RageView.Destroy(rageView)
		Grip.Forget(model)
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = oldFieldOfView
		end
	end)

	RunService:BindToRenderStep(BIND_NAME, BIND_PRIORITY, function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera or humanoid.Health <= 0 or not model:IsDescendantOf(Workspace) then
			view = nil
			return
		end

		local direction = Look.Update(look, dt)
		root.CFrame = CFrame.new(root.Position) * CFrame.fromOrientation(0, look.Yaw, 0)

		local chestNow = root.CFrame:PointToObjectSpace(chest.TransformedWorldCFrame.Position)
		bodyMove = bodyMove:Lerp((chestNow - chestRest) * BODY_FOLLOW, 1 - math.exp(-BODY_SMOOTHING * dt))
		local newView = CFrame.new(root.CFrame * (eyesRest + bodyMove)) * direction
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = PleekConfig.FieldOfView
		camera.CFrame = newView * RageView.Update(rageView, model:GetAttribute("Enraged") == true, dt)
		camera.Focus = newView * CFrame.new(0, 0, -1)
		view = newView

		for _, part in parts do
			part.LocalTransparencyModifier = 0
		end

		-- Here as well, so the hands do not lag one frame behind the view.
		speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		local grip = Grip.Update(model, root, { Position = eyesRest, Move = bodyMove, Pitch = look.Pitch })
		local survivor = Grip.GetSurvivor(model)
		Limbs.Update(limbs, survivor)
		GrabHighlight.Update(grabHighlight, model, root, survivor ~= nil)
		Hands.Update(hands, root.CFrame, newView, grip, speed, dt)
		ClearView.Update(clearView, survivor, newView.Position)
	end)
	maid:Add(function()
		RunService:UnbindFromRenderStep(BIND_NAME)
	end)

	-- After the animation, which would put the arms back down.
	maid:Add(RunService.PreSimulation:Connect(function()
		Handover.Update(handover, Grip.GetSurvivor(model), model:GetAttribute("ThrowStart") ~= nil)
		if view then
			Hands.Update(hands, root.CFrame, view, Grip.Get(model, root), speed, 0)
		end
	end))
end

Character.BindToCharacter(function(character, humanoid, root)
	maid:DoCleaning()

	local model = (character :: any) :: Model
	if PleekConfig.FirstPerson and model:GetAttribute("IsPleek") then
		controlPleek(model, (humanoid :: any) :: Humanoid, root)
	end
end)

return nil
