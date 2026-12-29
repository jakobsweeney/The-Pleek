--!strict
-- SoundFolders

--[=[
	Finds Sound objects in ReplicatedStorage.Content.Sounds. Rojo does not touch
	that folder, so volume, distance and effects can be set on them in Studio.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundFolders = {}

--[=[
	@param ... string -- Folder names, starting inside Content.Sounds.
]=]
function SoundFolders.Find(...: string): Instance?
	local folder: Instance? = ReplicatedStorage:FindFirstChild("Content")
	folder = folder and folder:FindFirstChild("Sounds")
	for _, name in { ... } do
		folder = folder and folder:FindFirstChild(name)
	end
	return folder
end

--[=[
	The sounds directly inside a folder, in the same order for every player.
]=]
function SoundFolders.GetSounds(folder: Instance?): { Sound }
	local sounds: { Sound } = {}
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Sound") then
				table.insert(sounds, child)
			end
		end
	end
	table.sort(sounds, function(a: Sound, b: Sound): boolean
		return a.Name < b.Name
	end)
	return sounds
end

return table.freeze(SoundFolders)
