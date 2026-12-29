--!strict
-- DoorSound

--[=[
	Plays the sounds of a door: a Sound with that name inside its model, or else the
	one in Configs.Doors.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DoorConfig = require(ReplicatedStorage.Configs.Doors)
local DoorKit = require(ReplicatedStorage.Util.DoorKit)

export type SoundName = "Accept" | "Deny" | "Close" | "Open" | "Slam"

-- Studs from which it can be heard.
local MAX_DISTANCE = 120

local DoorSound = {}

local function create(door: Instance, name: SoundName): Sound
	local own = (DoorKit.GetKit(door) or door):FindFirstChild(name, true)
	if own and own:IsA("Sound") then
		return own:Clone()
	end
	local config: DoorConfig.DoorSound = DoorConfig.Sounds[name]
	local sound = Instance.new("Sound")
	sound.SoundId = config.Id
	sound.Volume = config.Volume
	sound.PlaybackSpeed = config.Speed
	sound.RollOffMaxDistance = MAX_DISTANCE
	return sound
end

--[=[
	@param place Instance -- The part it comes from, or a model with parts.
	@param isLooped boolean? -- Then destroy the sound to stop it.
]=]
function DoorSound.Play(door: Instance, name: SoundName, place: Instance, isLooped: boolean?): Sound
	local sound = create(door, name)
	-- Not one of the names above, or it would be found as the door's own next time.
	sound.Name = "DoorSound"
	sound.Looped = isLooped == true
	sound.Parent = if place:IsA("BasePart") then place else place:FindFirstChildWhichIsA("BasePart", true)
	if not isLooped then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	sound:Play()
	return sound
end

return table.freeze(DoorSound)
