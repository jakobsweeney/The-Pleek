--!strict
-- Injury

--[=[
	Slows survivors down for a few seconds whenever they get hurt. Getting hurt again
	starts the time over.
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoundConfig = require(ReplicatedStorage.Configs.Round)
local SurvivorConfig = require(ReplicatedStorage.Configs.Survivor)

local HUMANOID_TIMEOUT = 10

local function onCharacterAdded(character: Model)
	local humanoid = character:WaitForChild("Humanoid", HUMANOID_TIMEOUT)
	if character:GetAttribute("IsPleek") or not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end

	local lastHealth = humanoid.Health
	-- Goes up with every injury, so an old one does not end a newer one.
	local injuries = 0
	humanoid.HealthChanged:Connect(function(health: number)
		local isHurt = health < lastHealth
		lastHealth = health
		if not isHurt or health <= 0 then
			return
		end
		injuries += 1
		local injury = injuries
		humanoid.WalkSpeed = SurvivorConfig.InjuredSpeed
		task.delay(SurvivorConfig.InjuredTime, function()
			if injuries == injury then
				humanoid.WalkSpeed = RoundConfig.SurvivorSpeed
			end
		end)
	end)
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

return nil
