--!strict
-- Dive

--[=[
	Throws a survivor forward. They land hard on their belly, slide on until they
	come to a stop, and get up. The Pleek can grab them all the while.

	The player's own client moves their body, so this needs no server.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Scene = ReplicatedStorage.Scene

local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)
local Log = require(ReplicatedStorage.Util.Debug).Log
local Upright = require(ReplicatedStorage.Util.Upright)
local SurvivorConfig = require(ReplicatedStorage.Configs.Survivor)
local Character = require(Scene.Core.Player.Character)
local Keybind = require(Scene.Core.Keybind)

local ViewShake = require("./ViewShake")

local logger = Log:ForContext("Dive")

-- How quickly the body tips over. Higher is faster.
local TIP_SPEED = 14
-- How the slide ends. Above 1 it dies out softly.
local SLIDE_EASE = 1.5
-- A body that is slower than this share of its slide has hit something. The landing
-- and the friction at the end slow it down too, so not in the first moment (seconds)
-- or in a slow slide (studs per second).
local BLOCKED_SHARE = 0.4
local BLOCKED_AFTER = 0.1
local BLOCKED_MIN_SPEED = 12
-- How much the view trembles at the start of the slide.
local SLIDE_SHAKE = 0.5
-- Studs below the middle of a lying body where the floor counts as reached.
local FLOOR_DISTANCE = 1.8
-- Arms and legs can hold the body higher than that. So a fall of at least this many
-- studs per second that suddenly loses half its speed is a landing as well.
local MIN_FALL_SPEED = 12
-- Seconds. The dive starts on the floor, so that does not count as landing yet.
local MIN_FLIGHT = 0.2
local MAX_FLIGHT = 3
-- Knocks of the view: pitch, height and roll per second. The landing is for a fall
-- of LAND_SPEED studs per second, and is up to MAX_LANDING times as hard.
local LAUNCH_KNOCK = Vector3.new(0.8, -1.5, 0)
local LAUNCH_SHAKE = 0.2
local LAND_KNOCK = Vector3.new(-1.8, -3, 0.8)
local LAND_SPEED = 45
local MIN_LANDING = 0.6
local MAX_LANDING = 1.2
local GET_UP_KNOCK = Vector3.new(-0.7, 0, -0.5)

local player = Players.LocalPlayer
local isDiving = false

local function dive()
	local character = (Character.GetCharacter() :: any) :: Model?
	if isDiving or not character or player:GetAttribute("Role") ~= "Survivor" then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) then
		return
	end
	if humanoid.Health <= 0 or humanoid.Sit or humanoid.PlatformStand then
		return
	end

	local facing = root.CFrame.LookVector
	local direction = humanoid.MoveDirection
	if direction.Magnitude < 0.1 then
		direction = Vector3.new(facing.X, 0, facing.Z)
	end
	direction = direction.Unit
	-- Belly down, with the head in front.
	local lying = CFrame.lookAlong(Vector3.zero, -Vector3.yAxis, direction)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true

	isDiving = true
	humanoid.PlatformStand = true
	ViewShake.Knock(LAUNCH_KNOCK, LAUNCH_SHAKE)
	root.AssemblyLinearVelocity = direction * SurvivorConfig.DiveSpeed + Vector3.new(0, SurvivorConfig.DiveLift, 0)
	local yaw = math.atan2(-direction.X, -direction.Z)

	local flight = 0
	local fallSpeed = 0
	local lyingTime: number? = nil
	local isBlocked = false
	local slideSpeed = SurvivorConfig.DiveSpeed
	local startPosition = root.Position
	local connection: RBXScriptConnection
	connection = RunService.PreSimulation:Connect(function(dt: number)
		local isTaken = character:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE)
		if isTaken or humanoid.Health <= 0 or not root:IsDescendantOf(Workspace) then
			-- The server has their body now, and lets them stand up again later.
			connection:Disconnect()
			isDiving = false
			return
		end

		flight += dt
		root.CFrame = CFrame.new(root.Position) * root.CFrame.Rotation:Lerp(lying, 1 - math.exp(-TIP_SPEED * dt))
		root.AssemblyAngularVelocity = Vector3.zero

		if not lyingTime then
			local wasStopped = fallSpeed > MIN_FALL_SPEED and -root.AssemblyLinearVelocity.Y < fallSpeed / 2
			root.AssemblyLinearVelocity -= Vector3.new(0, SurvivorConfig.DiveExtraGravity * dt, 0)
			-- The floor stops the body before the landing is noticed, so keep the highest.
			fallSpeed = math.max(fallSpeed, -root.AssemblyLinearVelocity.Y)
			local isOnFloor = Workspace:Raycast(root.Position, Vector3.new(0, -FLOOR_DISTANCE, 0), params) ~= nil
			if ((isOnFloor or wasStopped) and flight > MIN_FLIGHT) or flight > MAX_FLIGHT then
				lyingTime = 0
				local hardness = math.clamp(fallSpeed / LAND_SPEED, MIN_LANDING, MAX_LANDING)
				ViewShake.Knock(LAND_KNOCK * hardness, hardness)
				logger:Debug(
					"Landed after {Time} s and {Distance} studs, falling at {Speed}",
					flight,
					(root.Position - startPosition).Magnitude,
					fallSpeed
				)
			end
			return
		end

		lyingTime += dt
		local velocity = root.AssemblyLinearVelocity
		local canBeBlocked = lyingTime > BLOCKED_AFTER and slideSpeed > BLOCKED_MIN_SPEED
		if canBeBlocked and velocity:Dot(direction) < slideSpeed * BLOCKED_SHARE then
			isBlocked = true
		end
		-- Set every step, because the friction of the floor would stop the body at once.
		local left = if isBlocked then 0 else math.max(1 - lyingTime / SurvivorConfig.DiveSlideTime, 0)
		slideSpeed = SurvivorConfig.DiveSpeed * left ^ SLIDE_EASE
		root.AssemblyLinearVelocity = direction * slideSpeed + Vector3.new(0, velocity.Y, 0)
		ViewShake.Knock(Vector3.zero, SLIDE_SHAKE * left)
		if lyingTime >= SurvivorConfig.DiveSlideTime + SurvivorConfig.DiveDownTime then
			connection:Disconnect()
			isDiving = false
			local standing = Upright.GetRootCFrame(character, root, humanoid, yaw)
			-- The body stands up at once, which physics can handle, and the view follows.
			ViewShake.RiseFrom(standing.Y - root.Position.Y + root.Size.Y / 2, SurvivorConfig.DiveGetUpTime)
			ViewShake.Knock(GET_UP_KNOCK, 0)
			root.CFrame = standing
			root.AssemblyLinearVelocity = Vector3.zero
			-- GetUp skips the slow getting up of Roblox.
			humanoid.PlatformStand = false
			logger:Debug(
				"Got up {Distance} studs from the start, blocked: {IsBlocked}",
				(standing.Position - startPosition).Magnitude,
				isBlocked
			)
		end
	end)
end

Keybind.Bind("Dive", { Start = dive })

return nil
