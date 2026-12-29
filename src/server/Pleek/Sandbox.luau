--!strict
-- Sandbox

--[=[
	Test mode. While rounds are disabled in Configs.Round, everyone can try the Pleek
	and the survivor alone, and switch between them with a test button. Dummies stand
	in for other survivors.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Log = require(Util.Debug).Log
local RoundConfig = require(Configs.Round)

local Net = require(ServerStorage.Scene.Net)
local Control = require(ServerStorage.Scene.Pleek.Control)
local Dummies = require(ServerStorage.Scene.Pleek.Dummies)
local Grab = require(ServerStorage.Scene.Pleek.Grab)
local Rig = require(ServerStorage.Scene.Pleek.Rig)
local Speed = require(ServerStorage.Scene.Pleek.Speed)
local Suppression = require(ServerStorage.Scene.Pleek.Suppression)

local logger = Log:ForContext("PleekSandbox")

-- Lets Roblox finish spawning the normal character before it is replaced.
local SETTLE_TIME = 0.5

local roles: { [Player]: RoundConfig.Role } = {}

local function getSpawns(tag: string): { BasePart }
	local spawns: { BasePart } = {}
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(Workspace) then
			table.insert(spawns, instance)
		end
	end
	return spawns
end

-- The dummies, and everyone who tests as a survivor.
local function getTargets(): { Model }
	local targets = Dummies.GetAll()
	for player, role in roles do
		if role == "Survivor" and player.Character then
			table.insert(targets, player.Character)
		end
	end
	return targets
end

local function becomeSurvivor(player: Player, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local spawns = getSpawns(RoundConfig.SurvivorSpawnTag)
	if #spawns > 0 and root and root:IsA("BasePart") and humanoid then
		Control.PlaceOnSpawn(character, root, humanoid, spawns[math.random(#spawns)])
	end
	player:SetAttribute("Role", "Survivor")
end

local function onCharacterAdded(player: Player, character: Model)
	if character:GetAttribute("IsPleek") then
		return
	end

	task.wait(SETTLE_TIME)
	if player.Character ~= character or player.Parent ~= Players then
		return
	end

	if roles[player] == "Survivor" then
		becomeSurvivor(player, character)
		return
	end
	local rig = Rig.Create()
	if rig then
		Control.Become(player, rig, getSpawns(RoundConfig.PleekSpawnTag)[1])
		Speed.Start(rig, RoundConfig.TestSpeedUpLength)
		Grab.Equip(rig, getTargets)
		Suppression.Equip(rig)
		Dummies.Start(rig.Root.CFrame, getSpawns(RoundConfig.SurvivorSpawnTag))
	end
end

local function switchRole(player: Player)
	-- RageTest decides who is a tester.
	if not player:GetAttribute("CanTest") then
		return
	end
	roles[player] = if roles[player] == "Survivor" then "Pleek" else "Survivor"
	player:SetAttribute("Role", nil)
	local success, message = pcall(player.LoadCharacter, player)
	if not success then
		logger:Warn("Could not respawn {Player}: {Error}", player.Name, message)
	end
end

local function onPlayerAdded(player: Player)
	roles[player] = RoundConfig.TestRole
	player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

if not RoundConfig.Enabled then
	logger:Info("Rounds are disabled; everyone spawns as the {Role}", RoundConfig.TestRole)

	Net.Pleek.TestRole.On(switchRole)
	Players.PlayerRemoving:Connect(function(player: Player)
		roles[player] = nil
	end)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return nil
