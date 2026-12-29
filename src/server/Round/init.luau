--!strict
-- Round

--[=[
	Runs the match: wait for players, pick one at random to be the Pleek, and
	play until every survivor is caught, the time runs out or the Pleek is gone.
	Everyone has one life; Revives sells another one.

	Clients read the state from attributes:
	- Workspace.RoundPhase, Workspace.RoundEndsAt, Workspace.RoundWinner
	- Player.Role ("Pleek", "Survivor" or nil when not in the round)
	- Player.CanRevive (true for caught players while the round goes on)

	Caught players and late joiners respawn at the normal SpawnLocations, so
	those should be placed in the lobby.
]=]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Log = require(Util.Debug).Log
local Timer = require(Util.Runtime).Timer
local RoundConfig = require(Configs.Round)

local Bodies = require(ServerStorage.Scene.Bodies)
local Control = require(ServerStorage.Scene.Pleek.Control)
local Grab = require(ServerStorage.Scene.Pleek.Grab)
local Rage = require(ServerStorage.Scene.Pleek.Rage)
local Rig = require(ServerStorage.Scene.Pleek.Rig)
local Shield = require(ServerStorage.Scene.Pleek.Shield)
local Speed = require(ServerStorage.Scene.Pleek.Speed)
local Suppression = require(ServerStorage.Scene.Pleek.Suppression)

local Revives = require(ServerStorage.Scene.Round.Revives)

local logger = Log:ForContext("Round")

type Survivors = { [Player]: Model }
type Caught = { [Player]: true }

local POLL_INTERVAL = 0.25
local RETRY_DELAY = 5

local random = Random.new()

local function setPhase(phase: RoundConfig.Phase, length: number?)
	Workspace:SetAttribute("RoundEndsAt", if length then Workspace:GetServerTimeNow() + length else nil)
	Workspace:SetAttribute("RoundPhase", phase)
end

local function getLivingCharacter(player: Player): Model?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		character
		and humanoid
		and humanoid.Health > 0
		and character:FindFirstChild("HumanoidRootPart")
		and character:IsDescendantOf(Workspace)
	then
		return character
	end
	return nil
end

local function getReadyPlayers(): { Player }
	local ready = {}
	for _, player in Players:GetPlayers() do
		if getLivingCharacter(player) then
			table.insert(ready, player)
		end
	end
	return ready
end

local function getSpawns(tag: string): { BasePart }
	local spawns = {}
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(Workspace) then
			table.insert(spawns, instance)
		end
	end

	if #spawns == 0 then
		logger:Warn("No parts are tagged {Tag}; players start where they stand", tag)
	end
	random:Shuffle(spawns)
	return spawns
end

local function placeSurvivors(survivors: Survivors)
	local spawns = getSpawns(RoundConfig.SurvivorSpawnTag)
	if #spawns == 0 then
		return
	end

	local index = 0
	for _, character in survivors do
		local root = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid then
			Control.PlaceOnSpawn(character, root, humanoid, spawns[index % #spawns + 1])
			index += 1
		end
	end
end

local function shieldSurvivors(survivors: Survivors)
	for _, character in survivors do
		Shield.Give(character, RoundConfig.ShieldTime)
	end
end

-- Drops everyone who died, reset or left. Their new character is not the one
-- that entered the round.
local function removeCaught(survivors: Survivors, caught: Caught)
	for player, character in survivors do
		if getLivingCharacter(player) ~= character then
			survivors[player] = nil
			player:SetAttribute("Role", nil)
			if player.Parent == Players then
				caught[player] = true
				player:SetAttribute("CanRevive", true)
			end
		end
	end
end

-- Puts everyone who bought a revive back into the round, once they have respawned.
local function reviveCaught(survivors: Survivors, caught: Caught)
	local revived: Survivors = {}
	for player in caught do
		local character = getLivingCharacter(player)
		if player.Parent ~= Players then
			caught[player] = nil
		elseif character and Revives.Use(player) then
			caught[player] = nil
			player:SetAttribute("CanRevive", nil)
			player:SetAttribute("Role", "Survivor")
			survivors[player] = character
			revived[player] = character
		end
	end
	if next(revived) then
		placeSurvivors(revived)
		shieldSurvivors(revived)
	end
end

local function isReviveComing(caught: Caught): boolean
	for player in caught do
		if Revives.Has(player) then
			return true
		end
	end
	return false
end

local function waitForWinner(pleek: Player, rig: Rig.Rig, survivors: Survivors): RoundConfig.Role
	local timer = Timer.new(RoundConfig.RoundLength)
	local rageTimer = Timer.new(RoundConfig.RoundLength - RoundConfig.RageLength)
	local isEnraged = false
	local caught: Caught = {}
	local emptySince: number? = nil

	local function decide(winner: RoundConfig.Role): RoundConfig.Role
		for player in caught do
			player:SetAttribute("CanRevive", nil)
		end
		return winner
	end

	while true do
		task.wait(POLL_INTERVAL)
		removeCaught(survivors, caught)
		reviveCaught(survivors, caught)

		if not isEnraged and (rageTimer:Expired() or Rage.IsOn(rig.Model)) then
			isEnraged = true
			if not rageTimer:Expired() then
				-- The test button came first, so skip to the end of the round.
				timer:Reset(RoundConfig.RageLength)
				setPhase("Playing", RoundConfig.RageLength)
			end
			Rage.Begin(rig.Model)
		end

		if next(survivors) then
			emptySince = nil
		else
			-- The last ones get a moment to buy a revive as well.
			local since = emptySince or os.clock()
			emptySince = since
			local canWait = Revives.AreForSale() and next(caught) ~= nil
			local isOver = os.clock() - since > RoundConfig.ReviveTime and not isReviveComing(caught)
			if not canWait or isOver then
				return decide("Pleek")
			end
		end
		if timer:Expired() or getLivingCharacter(pleek) ~= rig.Model then
			return decide(if next(survivors) then "Survivor" else "Pleek")
		end
	end
end

local function returnToLobby(player: Player)
	player:SetAttribute("Role", nil)
	if player.Parent == Players then
		-- LoadCharacter yields and errors if the player leaves meanwhile.
		task.spawn(function()
			local success, message = pcall(player.LoadCharacter, player)
			if not success then
				logger:Warn("Could not respawn {Player}: {Error}", player.Name, message)
			end
		end)
	end
end

local function playRound()
	local ready = getReadyPlayers()
	if #ready < RoundConfig.MinPlayers then
		return
	end

	local rig = Rig.Create()
	if not rig then
		task.wait(RETRY_DELAY)
		return
	end

	Bodies.Clear()
	local pleek = ready[random:NextInteger(1, #ready)]
	local survivors: Survivors = {}
	for _, player in ready do
		local character = getLivingCharacter(player)
		if player ~= pleek and character then
			survivors[player] = character
			player:SetAttribute("Role", "Survivor")
		end
	end
	pleek:SetAttribute("Role", "Pleek")

	placeSurvivors(survivors)
	shieldSurvivors(survivors)
	Control.Become(pleek, rig, getSpawns(RoundConfig.PleekSpawnTag)[1])
	Grab.Equip(rig, function(): { Model }
		local targets = {}
		for _, character in survivors do
			table.insert(targets, character)
		end
		return targets
	end)
	Suppression.Equip(rig)

	logger:Info("{Player} is the Pleek", pleek.Name)
	Workspace:SetAttribute("RoundWinner", nil)
	setPhase("Playing", RoundConfig.RoundLength)
	Speed.Start(rig, RoundConfig.RoundLength - RoundConfig.RageLength)

	local winner = waitForWinner(pleek, rig, survivors)

	Workspace:SetAttribute("RoundWinner", winner)
	setPhase("Ended", RoundConfig.EndedLength)

	-- Nobody can be hit once the round is decided.
	local finishers = table.clone(survivors)
	table.clear(survivors)
	task.wait(RoundConfig.EndedLength)

	returnToLobby(pleek)
	for player in finishers do
		returnToLobby(player)
	end
	-- A Pleek who left takes no LoadCharacter call, so clear the body here.
	if rig.Model.Parent and pleek.Parent ~= Players then
		rig.Model:Destroy()
	end
end

local function runRounds()
	while true do
		setPhase("Waiting")
		while #Players:GetPlayers() < RoundConfig.MinPlayers do
			task.wait(1)
		end

		setPhase("Intermission", RoundConfig.IntermissionLength)
		task.wait(RoundConfig.IntermissionLength)

		-- One broken round must not stop every later one.
		local success, message = xpcall(playRound, debug.traceback)
		if not success then
			logger:Error("Round failed: {Error}", message)
			for _, player in Players:GetPlayers() do
				player:SetAttribute("CanRevive", nil)
				if player:GetAttribute("Role") then
					returnToLobby(player)
				end
			end
			task.wait(RETRY_DELAY)
		end
	end
end

if RoundConfig.Enabled then
	task.spawn(runRounds)
end

return nil
