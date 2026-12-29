--!strict
-- FirstPersonView

--[=[
	Locks survivors to first person while they are in a round. In the lobby the
	normal camera is back, because buttons there need a free mouse.

	It takes over the camera completely, like the Pleek's view. The body turns with
	the view, except while it is limp: then only the head's place is followed, so the
	view does not spin along.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Scene = ReplicatedStorage.Scene

local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)
local Maid = require(ReplicatedStorage.Util.Maid)
local Character = require(Scene.Core.Player.Character)
local Look = require(Scene.Core.Player.Look)
local RageView = require(Scene.Pleek.RageView)

local Flinch = require("./Flinch")
local Handheld = require("./Handheld")
local ViewShake = require("./ViewShake")

local BIND_NAME = "SurvivorFirstPerson"
-- After every other camera script, so this one has the last word.
local BIND_PRIORITY = Enum.RenderPriority.Last.Value
-- Takes the bobbing of the animations out of the view.
local HEAD_SMOOTHING = 12
-- Studs the camera stays away from walls and the floor.
local WALL_MARGIN = 0.3
local FLOOR_MARGIN = 0.6

local player = Players.LocalPlayer
-- Of the character, and of the view.
local maid = Maid.new()
local viewMaid = Maid.new()

local function isHunted(): boolean
	for _, model in CollectionService:GetTagged("Pleek") do
		if model:GetAttribute("Enraged") then
			return true
		end
	end
	return false
end

local function hideBody(character: Model)
	local parts: { [BasePart]: true } = {}
	local function add(descendant: Instance)
		-- Something they hold stays visible.
		if descendant:IsA("BasePart") and not descendant:FindFirstAncestorOfClass("Tool") then
			parts[descendant] = true
		end
	end
	for _, descendant in character:GetDescendants() do
		add(descendant)
	end
	viewMaid:Add(character.DescendantAdded:Connect(add))
	viewMaid:Add(character.DescendantRemoving:Connect(function(descendant: Instance)
		parts[descendant :: any] = nil
	end))
	viewMaid:Add(function()
		for part in parts do
			part.LocalTransparencyModifier = 0
		end
	end)
	return parts
end

local function startView(character: Model, humanoid: Humanoid, root: BasePart, head: BasePart)
	local parts = hideBody(character)
	local rageView = RageView.Create()
	local headOffset = root.CFrame:PointToObjectSpace(head.Position)
	local _, yaw = root.CFrame:ToOrientation()
	local look = Look.Create(yaw)
	local handheld = Handheld.Create(look)
	local flinch = Flinch.Create(humanoid)
	ViewShake.Reset()

	local wallParams = RaycastParams.new()
	wallParams.FilterType = Enum.RaycastFilterType.Exclude
	wallParams.FilterDescendantsInstances = { character }
	wallParams.RespectCanCollide = true

	humanoid.AutoRotate = false
	viewMaid:Add(function()
		Look.Destroy(look)
		RageView.Destroy(rageView)
		humanoid.AutoRotate = true
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
		end
	end)

	RunService:BindToRenderStep(BIND_NAME, BIND_PRIORITY, function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera or not character:IsDescendantOf(Workspace) then
			return
		end

		local direction = Look.Update(look, dt)
		local isLimp = humanoid.PlatformStand
			or humanoid.Health <= 0
			or character:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE) == true
		if not isLimp and not humanoid.Sit then
			root.CFrame = CFrame.new(root.Position) * CFrame.fromOrientation(0, look.Yaw, 0)
		end

		local offset = root.CFrame:PointToObjectSpace(head.Position)
		headOffset = headOffset:Lerp(offset, 1 - math.exp(-HEAD_SMOOTHING * dt))
		local velocity = root.AssemblyLinearVelocity
		local isWalking = not isLimp and humanoid.FloorMaterial ~= Enum.Material.Air
		local hand = Handheld.Update(handheld, look, velocity, isWalking, dt)
		Flinch.Update(flinch, humanoid, velocity, isLimp)
		local shake, height = ViewShake.Update(dt)
		local eyes = root.CFrame * headOffset + Vector3.new(0, height, 0)
		local wall = Workspace:Raycast(root.Position, eyes - root.Position, wallParams)
		if wall then
			eyes = wall.Position + wall.Normal * WALL_MARGIN
		end
		local floor = Workspace:Raycast(eyes, Vector3.new(0, -FLOOR_MARGIN, 0), wallParams)
		if floor then
			eyes = floor.Position + Vector3.new(0, FLOOR_MARGIN, 0)
		end

		local view = CFrame.new(eyes) * direction
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = view * RageView.Update(rageView, isHunted(), dt) * hand * shake
		camera.Focus = view * CFrame.new(0, 0, -1)
		for part in parts do
			part.LocalTransparencyModifier = 1
		end
	end)
	viewMaid:Add(function()
		RunService:UnbindFromRenderStep(BIND_NAME)
	end)
end

Character.BindToCharacter(function(robloxCharacter, robloxHumanoid, root, head)
	viewMaid:DoCleaning()
	maid:DoCleaning()
	local character = (robloxCharacter :: any) :: Model
	if character:GetAttribute("IsPleek") then
		return
	end

	local isOn = false
	local function update()
		local wantsOn = player:GetAttribute("Role") == "Survivor"
		if wantsOn == isOn then
			return
		end
		isOn = wantsOn
		if isOn then
			startView(character, (robloxHumanoid :: any) :: Humanoid, root, head)
		else
			viewMaid:DoCleaning()
		end
	end
	maid:Add(player:GetAttributeChangedSignal("Role"):Connect(update))
	update()
end)

return nil
