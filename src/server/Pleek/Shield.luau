--!strict
-- Shield

--[=[
	Protects a survivor for a few seconds: the Pleek cannot grab or hurt them. It is
	an invisible ForceField, which the client can check as well.

	Also hides the ForceField that Roblox gives to players who just spawned.
]=]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")

local NAME = "PleekShield"

local Shield = {}

--[=[
	Starts again when the character already has a shield.
]=]
function Shield.Give(character: Model, seconds: number)
	local old = character:FindFirstChild(NAME)
	if old then
		old:Destroy()
	end

	local forceField = Instance.new("ForceField")
	forceField.Name = NAME
	forceField.Visible = false
	forceField.Parent = character
	Debris:AddItem(forceField, seconds)
end

local function hideForceField(child: Instance)
	if child:IsA("ForceField") then
		child.Visible = false
	end
end

local function onCharacterAdded(character: Model)
	character.ChildAdded:Connect(hideForceField)
	for _, child in character:GetChildren() do
		hideForceField(child)
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

return table.freeze(Shield)
