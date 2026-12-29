--!strict
-- Control

--[=[
	Puts a player in control of a Pleek, and stands characters on spawn parts.
]=]

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Rig = require(ServerStorage.Scene.Pleek.Rig)

local SPAWN_CLEARANCE = 1

local Control = {}

--[=[
	Stands a character on top of a spawn part, facing the way the part faces.
]=]
function Control.PlaceOnSpawn(character: Model, root: BasePart, humanoid: Humanoid, spawnPart: BasePart)
	local _, yaw = spawnPart.CFrame:ToOrientation()
	local height = spawnPart.Size.Y / 2 + humanoid.HipHeight + root.Size.Y / 2 + SPAWN_CLEARANCE
	local target = CFrame.new(spawnPart.Position + Vector3.new(0, height, 0)) * CFrame.Angles(0, yaw, 0)

	character:PivotTo(target * root.CFrame:ToObjectSpace(character:GetPivot()))
end

--[=[
	Replaces a player's character with the given Pleek.

	@param player Player -- The player who takes control.
	@param rig Rig -- A new rig from Rig.Create.
	@param spawnPart BasePart? -- Where to start. nil keeps the player's position.
]=]
function Control.Become(player: Player, rig: Rig.Rig, spawnPart: BasePart?)
	local oldCharacter = player.Character

	rig.Model.Name = player.Name
	rig.Model:SetAttribute("IsPleek", true)
	-- Lets every client find Pleeks for foot placement.
	rig.Model:AddTag("Pleek")

	if spawnPart then
		Control.PlaceOnSpawn(rig.Model, rig.Root, rig.Humanoid, spawnPart)
	elseif oldCharacter then
		local lift = Vector3.new(0, rig.Humanoid.HipHeight + SPAWN_CLEARANCE, 0)
		rig.Model:PivotTo(oldCharacter:GetPivot() + lift)
	end

	rig.Model.Parent = Workspace
	player.Character = rig.Model
	if oldCharacter then
		oldCharacter:Destroy()
	end
	rig.Root:SetNetworkOwner(player)
end

return table.freeze(Control)
