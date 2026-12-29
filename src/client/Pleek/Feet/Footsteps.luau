--!strict
-- Footsteps

--[=[
	Plays a sound at a foot when it lands, which survivors nearby also feel. Silences
	the walking sounds that Roblox gives every character.

	Every step plays one random sound from each folder in
	ReplicatedStorage.Content.Sounds.Pleek. A suppressed Pleek makes none.
]=]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Util = ReplicatedStorage.Util
local Configs = ReplicatedStorage.Configs

local Log = require(Util.Debug).Log
local Maid = require(Util.Maid)
local PleekConfig = require(Configs.Pleek)
local Stepper = require(Util.Runtime).Stepper

local SoundFolders = require(ReplicatedStorage.Scene.Pleek.SoundFolders)
local ViewShake = require(ReplicatedStorage.Scene.Survivor.ViewShake)

local Targets = require("./Targets")

local logger = Log:ForContext("PleekFootsteps")

export type Footsteps = {
	-- The sounds to choose from, one list per folder.
	Layers: { { Sound } },
	Root: BasePart,
	-- The feet that were in the air a frame ago.
	InAir: { [Targets.Foot]: boolean },
	Maid: Maid.Maid,
}

local FOLDER = "Pleek"
-- Loudness of the smallest steps, compared to walking at WalkSpeed.
local MIN_VOLUME = 0.35
-- How much higher or lower each step may sound.
local PITCH_CHANGE = 0.12
-- Seconds until a played sound is removed. Leaves time for echo and reverb.
local SOUND_LIFETIME = 6
-- How hard a step knocks the view of a survivor, and up to how many studs away.
local THUD_STRENGTH = 0.6
local THUD_RANGE = 45

local DEFAULT_SOUNDS: { [string]: boolean } = {
	Running = true,
	Jumping = true,
	Landing = true,
	FreeFalling = true,
	GettingUp = true,
	Climbing = true,
}

local Footsteps = {}

-- Roblox keeps changing the volume of its sounds, but not that of their group.
local silentGroup = Instance.new("SoundGroup")
silentGroup.Name = "SilentPleekSounds"
silentGroup.Volume = 0
silentGroup.Parent = SoundService

local function silenceDefault(child: Instance)
	if not DEFAULT_SOUNDS[child.Name] then
		return
	end
	if child:IsA("Sound") then
		child.SoundGroup = silentGroup
	elseif child:IsA("AudioPlayer") then
		child.Volume = 0
	end
end

local function getLayers(): { { Sound } }
	local layers: { { Sound } } = {}
	local folder = SoundFolders.Find(FOLDER)
	if folder then
		for _, layerFolder in folder:GetChildren() do
			local sounds = SoundFolders.GetSounds(layerFolder)
			if #sounds > 0 then
				table.insert(layers, sounds)
			end
		end
	end

	if #layers == 0 then
		logger:Warn("No footstep sounds in the folders of ReplicatedStorage.Content.Sounds.{Folder}", FOLDER)
	end
	return layers
end

-- A Sound inside an attachment is heard from where the attachment is.
local function playStep(layers: { { Sound } }, place: Attachment, volume: number)
	for _, sounds in layers do
		local sound = sounds[math.random(1, #sounds)]:Clone()
		sound.Volume *= volume
		sound.PlaybackSpeed *= (1 + (math.random() * 2 - 1) * PITCH_CHANGE) * Stepper.GetSpeed()
		sound.Parent = place
		sound:Play()
		Debris:AddItem(sound, SOUND_LIFETIME)
	end
end

function Footsteps.Create(root: BasePart): Footsteps
	local maid = Maid.new()
	maid:Add(root.ChildAdded:Connect(silenceDefault))
	for _, child in root:GetChildren() do
		silenceDefault(child)
	end
	return { Layers = getLayers(), Root = root, InAir = {}, Maid = maid }
end

--[=[
	Call it every frame, after Stepping has moved the feet.
]=]
function Footsteps.Update(footsteps: Footsteps, feet: { Targets.Foot }, velocity: Vector3)
	local model = footsteps.Root.Parent
	local isSilent = model ~= nil and model:GetAttribute("Suppressed") == true
	for _, foot in feet do
		local isInAir = foot.StepProgress ~= nil
		if footsteps.InAir[foot] and not isInAir and not isSilent then
			local volume = math.clamp(velocity.Magnitude / PleekConfig.WalkSpeed, MIN_VOLUME, 1)
			playStep(footsteps.Layers, foot.Target, volume)
			ViewShake.Thud(foot.Target.WorldPosition, THUD_STRENGTH * volume, THUD_RANGE)
		end
		footsteps.InAir[foot] = isInAir
	end
end

function Footsteps.Destroy(footsteps: Footsteps)
	footsteps.Maid:DoCleaning()
end

return table.freeze(Footsteps)
