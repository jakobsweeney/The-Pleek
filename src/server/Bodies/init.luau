--!strict
-- Bodies

--[=[
	Lets survivors fall limp when they die, and leaves their bodies in the map until
	the next round.

	Roblox removes the character of a player who respawns. So a dead player lets go
	of their character, which then belongs to nobody. The Pleek leaves no body.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GrabTarget = require(ReplicatedStorage.Util.GrabTarget)
local Log = require(ReplicatedStorage.Util.Debug).Log
local RoundConfig = require(ReplicatedStorage.Configs.Round)

local Ragdoll = require(ServerStorage.Scene.Pleek.Ragdoll)

local Joints = require("@self/Joints")
local Solid = require("@self/Solid")

local logger = Log:ForContext("Bodies")

local HUMANOID_TIMEOUT = 10
-- Seconds the Pleek gets to let go of someone who dies in its hands.
local LET_GO_TIME = 0.3
-- Seconds after the normal respawn. Then Roblox did not do it.
local RESPAWN_MARGIN = 1.5

-- Oldest first.
local bodies: { Model } = {}

local Bodies = {}

local function keep(model: Model)
	table.insert(bodies, model)
	while #bodies > RoundConfig.MaxBodies do
		local oldest = table.remove(bodies, 1)
		if oldest then
			oldest:Destroy()
		end
	end
end

-- Nothing may heal or animate a body, or show its name.
local function makeLifeless(model: Model, humanoid: Humanoid)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("Animator") then
			descendant:Destroy()
		end
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false
	model:RemoveTag(GrabTarget.DUMMY_TAG)
end

local function becomeBody(model: Model, humanoid: Humanoid, joints: Joints.Joints)
	local mended = Joints.Mend(joints, model)
	if mended > 0 then
		logger:Debug("Mended {Count} joints of {Model}", mended, model.Name)
	end
	if model:GetAttribute(GrabTarget.TAKEN_ATTRIBUTE) then
		-- Already limp, because the Pleek carried or threw them.
		task.wait(LET_GO_TIME)
	else
		Ragdoll.Start(model)
	end
	-- Fallen out of the map, or removed meanwhile.
	if not model:IsDescendantOf(Workspace) or not model:FindFirstChild("HumanoidRootPart") then
		return
	end
	makeLifeless(model, humanoid)
	Solid.Make(model)
	for _, part in model:GetChildren() do
		-- Whoever is close moves it, so that it reacts at once when they touch it.
		if part:IsA("BasePart") and part:CanSetNetworkOwnership() then
			part:SetNetworkOwnershipAuto()
		end
	end
	keep(model)
end

local function respawnLater(player: Player)
	if not Players.CharacterAutoLoads then
		return
	end
	task.wait(Players.RespawnTime + RESPAWN_MARGIN)
	if player.Parent ~= Players or player.Character then
		return
	end
	logger:Debug("Roblox did not respawn {Player}, so this does", player.Name)
	local success, message = pcall(player.LoadCharacter, player)
	if not success then
		logger:Warn("Could not respawn {Player}: {Error}", player.Name, message)
	end
end

local function watch(model: Model)
	local humanoid = model:WaitForChild("Humanoid", HUMANOID_TIMEOUT)
	if model:GetAttribute("IsPleek") or not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	-- Otherwise the body falls apart.
	humanoid.BreakJointsOnDeath = false
	local joints = Joints.Watch(model)
	humanoid.Died:Once(function()
		local player = Players:GetPlayerFromCharacter(model)
		if player then
			player.Character = nil
			task.spawn(respawnLater, player)
		end
		becomeBody(model, humanoid, joints)
	end)
end

--[=[
	Removes every body, for a new round.
]=]
function Bodies.Clear()
	for _, model in bodies do
		model:Destroy()
	end
	table.clear(bodies)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

local function onDummyAdded(dummy: Instance)
	if dummy:IsA("Model") then
		watch(dummy)
	end
end

CollectionService:GetInstanceAddedSignal(GrabTarget.DUMMY_TAG):Connect(onDummyAdded)
for _, dummy in CollectionService:GetTagged(GrabTarget.DUMMY_TAG) do
	task.spawn(onDummyAdded, dummy)
end

return table.freeze(Bodies)
